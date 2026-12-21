-- Forever Auction : relevés faits en jeu à l'hôtel des ventes.
--
-- Chaque navigation et chaque recherche du joueur est notée au passage (aucune
-- requête en plus). Le relevé complet (C_AuctionHouse.ReplicateItems, permis
-- une fois toutes les 15 minutes) lit tout l'hôtel ; il est lu aussi quand un
-- autre addon le demande. Un relevé complet sert à reconnaître l'hôtel du
-- personnage parmi ceux de son côté.
local _, ns = ...
local T = ns.T

local format, floor, min = string.format, math.floor, math.min

-- Délai entre deux relevés complets, imposé par le jeu.
local FULL_SCAN_GAP = 15 * 60
-- Relevé automatique (option) : lancé ce délai après l'ouverture, pour
-- laisser passer celui qu'un autre addon lancerait (Auctionator).
local AUTO_SCAN_DELAY = 2
-- Sans réponse du jeu après ce délai, le relevé complet est abandonné.
local FULL_SCAN_TIMEOUT = 60
-- Annonces lues par image pendant un relevé complet.
local READ_SLICE = 2000
-- Reconnaissance de l'hôtel : un prix « pareil » à 5 % près ; au moins 20
-- objets pareils, et 1,5 fois plus que l'hôtel suivant.
local MATCH_SPREAD, MATCH_MIN, MATCH_LEAD = 0.05, 20, 1.5

local open = false      -- hôtel des ventes ouvert
local armed = false     -- relevé complet demandé (par nous ou un autre addon)
local reading = false   -- relevé complet en cours de lecture
local ours = false      -- relevé complet demandé par le joueur avec Forever Auction
local generation = 0    -- numéro du relevé en cours (les délais d'un ancien relevé l'ignorent)

-- ---------------------------------------------------------------------------
-- Reconnaissance de l'hôtel

local function Matches(low, server)
    local count = 0
    for item, price in pairs(low) do
        local other = server.low[item]
        if other and math.abs(other - price) <= other * MATCH_SPREAD then
            count = count + 1
        end
    end
    return count
end

-- Compare le relevé [low] aux hôtels de [side] ; appelle [done] avec l'hôtel
-- reconnu, ou nil quand aucun ne se détache.
local function Recognize(side, low, done)
    local candidates = {}
    for id, house in pairs(ns.Houses()) do
        if house.faction == side and ns.Fresh(id) then
            candidates[#candidates + 1] = id
        end
    end
    if #candidates == 0 then
        return done(nil)
    end
    local left = #candidates
    local counts = {}
    for _, id in ipairs(candidates) do
        ns.Ensure(id, function(server)
            counts[id] = Matches(low, server)
            left = left - 1
            if left > 0 then
                return
            end
            local best, first, second = nil, 0, 0
            for candidate, count in pairs(counts) do
                if count > first then
                    best, first, second = candidate, count, first
                elseif count > second then
                    second = count
                end
            end
            if first >= MATCH_MIN and first >= second * MATCH_LEAD then
                done(best)
            else
                done(nil)
            end
        end)
    end
end

-- ---------------------------------------------------------------------------
-- Relevé complet

local function Stop(message)
    generation = generation + 1
    reading, armed = false, false
    if message and ours then
        ns.Print(message)
    end
    ours = false
end

-- Range le relevé sous l'hôtel reconnu (ou celui en cours) et le dit.
local function Store(side, low, quantity, at, count)
    local wasOurs = ours
    Recognize(side, low, function(recognized)
        local current = ns.HouseFor(side)
        if recognized and recognized ~= current and not ns.IsForced(side) then
            ns.SetHouse(recognized, false)
            ns.Print(format(T("hôtel reconnu par votre relevé : %s.", "auction house recognized from your scan: %s.",
                "Auktionshaus an Ihrem Scan erkannt: %s.", "casa de subastas reconocida por tu escaneo: %s.",
                "casa de leilões reconhecida pela sua varredura: %s.", "casa d'aste riconosciuta dalla tua scansione: %s."),
                ns.HouseLabel(recognized)))
        end
        local id = ns.HouseFor(side)
        if id then
            ns.RecordFull(id, low, quantity, at)
            ns.Forget({ [ns.HouseFor(UnitFactionGroup("player")) or 0] = true, [ns.HouseFor("Neutral") or 0] = true })
        end
        if wasOurs then
            ns.Print(format(T("relevé complet : %s objets.", "full scan: %s items.", "Vollständiger Scan: %s Gegenstände.",
                "escaneo completo: %s objetos.", "varredura completa: %s itens.", "scansione completa: %s oggetti."),
                ns.Count(count)))
        end
    end)
    ours = false
end

local function ReadFullScan()
    reading, armed = true, false
    generation = generation + 1
    local current = generation
    local side, at = ns.Side(), time()
    local total = C_AuctionHouse.GetNumReplicateItems()
    if total == 0 then
        return Stop(T("l'hôtel des ventes n'a renvoyé aucune annonce : réessayez dans un moment.",
            "the auction house returned no listings: try again in a moment.",
            "Das Auktionshaus hat keine Angebote geliefert: Versuchen Sie es gleich noch einmal.",
            "la casa de subastas no devolvió ninguna subasta: inténtalo de nuevo en un momento.",
            "a casa de leilões não retornou nenhum anúncio: tente de novo em instantes.",
            "la casa d'aste non ha restituito nessuna inserzione: riprova tra poco."))
    end
    local low, quantity, count, index = {}, {}, 0, 0
    local function Step()
        if current ~= generation then
            return
        end
        local last = min(index + READ_SLICE, total) - 1
        for i = index, last do
            local _, _, stack, _, _, _, _, _, _, buyout, _, _, _, _, _, _, item = C_AuctionHouse.GetReplicateItemInfo(i)
            if item and buyout and buyout > 0 and stack and stack > 0 then
                local each = floor(buyout / stack)
                if not low[item] then
                    count = count + 1
                end
                if not low[item] or each < low[item] then
                    low[item] = each
                end
                quantity[item] = (quantity[item] or 0) + stack
            end
        end
        index = last + 1
        if index < total then
            C_Timer.After(0, Step)
        else
            reading = false
            Store(side, low, quantity, at, count)
        end
    end
    Step()
end

-- Secondes avant le prochain relevé complet permis, 0 si tout de suite.
local function Wait()
    local last = ForeverAuctionDB and ForeverAuctionDB.lastFullScan or 0
    return math.max(0, last + FULL_SCAN_GAP - time())
end
ns.FullScanWait = Wait

-- [auto] : lancé par l'option à l'ouverture de l'hôtel (le message le dit).
function ns.FullScan(auto)
    if not open then
        return ns.Print(T("ouvrez d'abord l'hôtel des ventes.", "open the auction house first.",
            "Öffnen Sie zuerst das Auktionshaus.", "abre primero la casa de subastas.",
            "abra primeiro a casa de leilões.", "apri prima la casa d'aste."))
    end
    if armed or reading then
        return ns.Print(T("relevé complet déjà en cours.", "full scan already running.", "Vollständiger Scan läuft bereits.",
            "escaneo completo ya en curso.", "varredura completa já em andamento.", "scansione completa già in corso."))
    end
    local wait = Wait()
    if wait > 0 then
        return ns.Print(format(T("relevé complet possible dans %d min (le jeu le permet toutes les 15 min).",
            "full scan possible in %d min (the game allows one every 15 min).",
            "Vollständiger Scan in %d Min. möglich (das Spiel erlaubt einen alle 15 Min.).",
            "escaneo completo posible en %d min (el juego lo permite cada 15 min).",
            "varredura completa possível em %d min (o jogo permite uma a cada 15 min).",
            "scansione completa possibile tra %d min (il gioco ne permette una ogni 15 min)."), math.ceil(wait / 60)))
    end
    ours = true
    if auto then
        ns.Print(T("relevé complet automatique (options), quelques secondes...",
            "automatic full scan (options), a few seconds...",
            "Automatischer vollständiger Scan (Optionen), einige Sekunden ...",
            "escaneo completo automático (opciones), unos segundos...",
            "varredura completa automática (opções), alguns segundos...",
            "scansione completa automatica (opzioni), qualche secondo..."))
    else
        ns.Print(T("relevé complet demandé, quelques secondes...", "full scan requested, a few seconds...",
            "Vollständiger Scan angefordert, einige Sekunden ...", "escaneo completo solicitado, unos segundos...",
            "varredura completa solicitada, alguns segundos...", "scansione completa richiesta, qualche secondo..."))
    end
    C_AuctionHouse.ReplicateItems()
end

-- Relevé complet à l'ouverture de l'hôtel, si l'option est cochée et que le
-- jeu le permet ; rien n'est dit sinon (pas de « possible dans N min » à
-- chaque ouverture). Un relevé déjà lancé, par un autre addon, suffit.
local function AutoScan()
    if ns.Option("autoScan") and open and not (armed or reading) and Wait() == 0 then
        ns.FullScan(true)
    end
end

-- Tout relevé complet demandé, par Forever Auction ou un autre addon, est lu.
local function OnReplicateAsked()
    ForeverAuctionDB = ForeverAuctionDB or {}
    ForeverAuctionDB.lastFullScan = time()
    if reading then
        return
    end
    armed = true
    generation = generation + 1
    local current = generation
    C_Timer.After(FULL_SCAN_TIMEOUT, function()
        if current == generation and armed then
            Stop(T("pas de réponse de l'hôtel des ventes au relevé complet : réessayez plus tard.",
                "no answer from the auction house to the full scan: try again later.",
                "Keine Antwort des Auktionshauses auf den Scan: Versuchen Sie es später erneut.",
                "sin respuesta de la casa de subastas al escaneo completo: inténtalo más tarde.",
                "sem resposta da casa de leilões à varredura completa: tente mais tarde.",
                "nessuna risposta della casa d'aste alla scansione completa: riprova più tardi."))
        end
    end)
end

ns.On("REPLICATE_ITEM_LIST_UPDATE", function()
    if armed and open and not reading then
        ReadFullScan()
    end
end)

-- ---------------------------------------------------------------------------
-- Prix vus en naviguant et en cherchant

local function RecordRows(rows)
    local id, at = ns.ActiveHouse(), time()
    local low, quantity = {}, {}
    for _, row in ipairs(rows or {}) do
        local item = row.itemKey and row.itemKey.itemID
        if item and row.minPrice and row.minPrice > 0 then
            if not low[item] or row.minPrice < low[item] then
                low[item] = row.minPrice
            end
            quantity[item] = (quantity[item] or 0) + (row.totalQuantity or 0)
        end
    end
    for item, price in pairs(low) do
        ns.Record(id, item, price, quantity[item], at)
    end
end

ns.On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function()
    RecordRows(C_AuctionHouse.GetBrowseResults())
end)

ns.On("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", function(added)
    RecordRows(added)
end)

ns.On("COMMODITY_SEARCH_RESULTS_UPDATED", function(item)
    local first = C_AuctionHouse.GetCommoditySearchResultInfo(item, 1)
    if first and first.unitPrice then
        ns.Record(ns.ActiveHouse(), item, first.unitPrice, C_AuctionHouse.GetCommoditySearchResultsQuantity(item), time())
    end
end)

ns.On("ITEM_SEARCH_RESULTS_UPDATED", function(itemKey)
    local item = itemKey and itemKey.itemID
    if not item then
        return
    end
    local low, quantity = nil, 0
    for i = 1, C_AuctionHouse.GetNumItemSearchResults(itemKey) do
        local result = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
        if result and result.buyoutAmount and result.buyoutAmount > 0 then
            local each = floor(result.buyoutAmount / math.max(1, result.quantity or 1))
            if not low or each < low then
                low = each
            end
            quantity = quantity + (result.quantity or 1)
        end
    end
    if low then
        ns.Record(ns.ActiveHouse(), item, low, quantity, time())
    end
end)

-- ---------------------------------------------------------------------------
-- Ouverture et fermeture de l'hôtel des ventes

-- Hôtel neutre : le commissaire-priseur n'est pas de la faction du joueur.
local function AtNeutral()
    return UnitExists("npc") and UnitFactionGroup("npc") ~= UnitFactionGroup("player")
end

ns.On("AUCTION_HOUSE_SHOW", function()
    open = true
    ns.atNeutral = AtNeutral() and true or false
    ns.Ensure(ns.ActiveHouse())
    C_Timer.After(AUTO_SCAN_DELAY, AutoScan)
end)

ns.On("AUCTION_HOUSE_CLOSED", function()
    open = false
    ns.atNeutral = false
    if armed or reading then
        Stop(T("relevé complet arrêté : l'hôtel des ventes a été fermé.", "full scan stopped: the auction house was closed.",
            "Vollständiger Scan abgebrochen: Das Auktionshaus wurde geschlossen.",
            "escaneo completo detenido: se cerró la casa de subastas.",
            "varredura completa interrompida: a casa de leilões foi fechada.",
            "scansione completa interrotta: la casa d'aste è stata chiusa."))
    end
end)

ns.On("PLAYER_LOGIN", function()
    if C_AuctionHouse and C_AuctionHouse.ReplicateItems then
        hooksecurefunc(C_AuctionHouse, "ReplicateItems", OnReplicateAsked)
    end
end)
