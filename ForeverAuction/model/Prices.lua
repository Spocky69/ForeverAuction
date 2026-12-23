-- Forever Auction : prix des hôtels des ventes.
--
-- Deux sources : les prix du serveur, embarqués dans l'addon de prix de la
-- région (avec le minimum 24 h plus tôt et le prix habituel des 7 derniers
-- jours) ou apportés par l'app Windows (Live.lua), et les relevés faits en jeu
-- (Scan.lua), rangés dans ForeverAuctionDB. Pour un objet, le prix le plus
-- récent l'emporte.
local _, ns = ...
local T = ns.T

local format, tonumber = string.format, tonumber

-- Formats de Prix.lua que ce code sait lire (addonDataFormat du générateur) :
-- le format 3 ajoute la table des équipements (model/Gear.lua).
local FORMATS = { [2] = true, [3] = true }
-- Addon de prix de chaque région, par numéro de GetCurrentRegion().
local PRICE_ADDONS = { [1] = "ForeverAuction_PrixUS", [3] = "ForeverAuction_PrixEU" }
-- Les conditions de l'API Blizzard interdisent de garder ses données plus de
-- 30 jours : au-delà, les prix du serveur ne sont plus affichés.
local MAX_AGE = 30 * 24 * 3600
-- Objets décodés par image : un hôtel en compte jusqu'à 7 500.
local DECODE_SLICE = 1000
-- Un objet : écart d'id, minimum, quantité, minimum 24 h plus tôt, habituel.
local ITEM_PATTERN = "(%w+):(%w+):(%w+):?(%w*):?(%w*)"

local data          -- prix de la région, chargés à la connexion
local decoded = {}  -- [hôtel] = { low, quantity, dayAgo, usual, count } ou false pendant le décodage
local waiting = {}  -- [hôtel] = fonctions à appeler une fois décodé

ns.atNeutral = false  -- vrai quand l'hôtel des ventes ouvert est neutre (Scan.lua)

-- ---------------------------------------------------------------------------
-- Chargement

-- Charge l'addon de prix de la région du jeu ; renvoie le problème rencontré,
-- ou nil quand les prix sont là.
function ns.LoadPrices()
    local region = GetCurrentRegion and GetCurrentRegion()
    local priceAddon = PRICE_ADDONS[region]
    if not priceAddon then
        return T("pas de prix pour cette région du jeu.", "no prices for this game region.",
            "keine Preise für diese Spielregion.", "no hay precios para esta región del juego.",
            "não há preços para esta região do jogo.", "nessun prezzo per questa regione di gioco.")
    end
    local loadAddOn = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
    local loaded, reason = loadAddOn(priceAddon)
    if not loaded then
        return format(T("prix introuvables : activez l'addon %s (%s).", "prices not found: enable the %s addon (%s).",
            "Preise nicht gefunden: Aktivieren Sie das Addon %s (%s).", "precios no encontrados: activa el addon %s (%s).",
            "preços não encontrados: ative o addon %s (%s).", "prezzi non trovati: attiva l'addon %s (%s)."),
            priceAddon, _G["ADDON_" .. tostring(reason)] or tostring(reason))
    end
    local found = ns.data
    if not found or not found.houses then
        return T("fichier de prix vide : réinstallez Forever Auction.", "empty price file: reinstall Forever Auction.",
            "Leere Preisdatei: Installieren Sie Forever Auction neu.", "archivo de precios vacío: reinstala Forever Auction.",
            "arquivo de preços vazio: reinstale o Forever Auction.", "file dei prezzi vuoto: reinstalla Forever Auction.")
    end
    if not FORMATS[found.format] then
        return T("prix d'un autre format : mettez Forever Auction à jour.",
            "prices in another format: update Forever Auction.",
            "Preise in einem anderen Format: Aktualisieren Sie Forever Auction.",
            "precios en otro formato: actualiza Forever Auction.",
            "preços em outro formato: atualize o Forever Auction.",
            "prezzi in un altro formato: aggiorna Forever Auction.")
    end
    if found.regionId ~= region then
        return format(T("les prix chargés sont ceux d'une autre région (%s).", "the loaded prices belong to another region (%s).",
            "Die geladenen Preise gehören zu einer anderen Region (%s).", "los precios cargados son de otra región (%s).",
            "os preços carregados são de outra região (%s).", "i prezzi caricati sono di un'altra regione (%s)."),
            found.region)
    end
    data = found
    return nil
end

function ns.Houses()
    return data and data.houses or {}
end

-- Prix de la région chargés et vérifiés, ou nil.
function ns.PriceData()
    return data
end

function ns.HouseAge(id)
    return time() - data.houses[id].asOf
end

-- Prix du serveur affichables : 30 jours au plus.
function ns.Fresh(id)
    return data ~= nil and data.houses[id] ~= nil and ns.HouseAge(id) <= MAX_AGE
end

function ns.HouseLabel(id)
    local house = data.houses[id]
    return format(T("HV %d · %s · %s", "AH %d · %s · %s", "AH %d · %s · %s", "Subastas %d · %s · %s",
        "Leilões %d · %s · %s", "Aste %d · %s · %s"), id, ns.FactionName(house.faction), house.ruleset or "?")
end

-- ---------------------------------------------------------------------------
-- Décodage, par tranches pour ne pas figer le jeu

-- Prévient le volet et les alertes qu'un prix a changé.
local function Changed()
    ns.Emit("PRICES_CHANGED")
end

local Decode

-- [items] : ce qui vient d'être décodé ; des prix plus récents ont pu arriver
-- entre-temps (ns.UseHouses).
local function Finish(id, house, items)
    decoded[id] = house
    if data.houses[id].items ~= items then
        Decode(id)
    end
    Changed()
    local calls = waiting[id]
    waiting[id] = nil
    for _, call in ipairs(calls or {}) do
        call(house)
    end
end

-- Décode l'hôtel [id] si besoin, puis appelle [done] (facultatif) avec ses
-- prix ; rien pour un hôtel inconnu ou trop vieux.
function ns.Ensure(id, done)
    if not ns.Fresh(id) then
        return
    end
    if decoded[id] then
        if done then done(decoded[id]) end
        return
    end
    if done then
        waiting[id] = waiting[id] or {}
        table.insert(waiting[id], done)
    end
    if decoded[id] == false then
        return -- déjà en cours
    end
    decoded[id] = false
    Decode(id)
end

function Decode(id)
    local items = data.houses[id].items
    local work = coroutine.create(function()
        local low, quantity, dayAgo, usual = {}, {}, {}, {}
        local item, count = 0, 0
        for step, l, q, d, u in items:gmatch(ITEM_PATTERN) do
            item = item + tonumber(step, 36)
            low[item], quantity[item] = tonumber(l, 36), tonumber(q, 36)
            if d ~= "" then dayAgo[item] = tonumber(d, 36) end
            if u ~= "" then usual[item] = tonumber(u, 36) end
            count = count + 1
            if count % DECODE_SLICE == 0 then
                coroutine.yield()
            end
        end
        return { low = low, quantity = quantity, dayAgo = dayAgo, usual = usual, count = count }
    end)
    local function Step()
        local ok, house = coroutine.resume(work)
        if not ok then
            decoded[id], waiting[id] = nil, nil
            error(house)
        elseif coroutine.status(work) == "dead" then
            Finish(id, house, items)
        else
            C_Timer.After(0, Step)
        end
    end
    Step()
end

-- Adopte les hôtels de [houses] plus récents que ceux déjà là ; vrai s'il y en
-- a. Un hôtel affiché garde ses prix le temps de décoder les nouveaux.
function ns.UseHouses(houses)
    local newer = false
    for id, house in pairs(houses) do
        local known = data.houses[id]
        if not known or house.asOf > known.asOf then
            data.houses[id] = house
            newer = true
            if decoded[id] then
                Decode(id)
            end
        end
    end
    return newer
end

-- Libère les hôtels décodés qui ne servent plus (après une reconnaissance).
function ns.Forget(keep)
    for id, house in pairs(decoded) do
        if house and not keep[id] then
            decoded[id] = nil
        end
    end
end

function ns.Decoded(id)
    return decoded[id] or nil
end

-- ---------------------------------------------------------------------------
-- Hôtel du personnage, par côté : sa faction ou « Neutral »

local function CharDB()
    ForeverAuctionCharDB = ForeverAuctionCharDB or {}
    local db = ForeverAuctionCharDB
    db.houses = db.houses or {}
    db.forced = db.forced or {}
    -- Version 0.2 : un seul hôtel choisi, celui de la faction.
    if db.house then
        local house = data and data.houses[db.house]
        if house then
            db.houses[house.faction], db.forced[house.faction] = db.house, true
        end
        db.house = nil
    end
    return db
end

-- Côté de l'hôtel des ventes en cours : neutre quand l'hôtel ouvert l'est.
function ns.Side()
    if ns.atNeutral then
        return "Neutral"
    end
    return UnitFactionGroup("player")
end

-- Hôtel d'un côté : choisi ou reconnu, sinon celui du ruleset Normal.
function ns.HouseFor(side)
    if not data or not side then
        return nil
    end
    local chosen = CharDB().houses[side]
    if chosen and data.houses[chosen] then
        return chosen
    end
    return data.defaults[side]
end

-- Hôtel dont l'infobulle montre les prix.
function ns.ActiveHouse()
    return ns.HouseFor(ns.Side())
end

-- Comment l'hôtel d'un côté a été choisi : "forced", "detected" ou "default".
function ns.HowChosen(side)
    local db = CharDB()
    if db.houses[side] and data and data.houses[db.houses[side]] then
        return db.forced[side] and "forced" or "detected"
    end
    return "default"
end

-- Retient [id] pour son côté ; [forced] : choisi par le joueur, qu'une
-- reconnaissance ne change plus.
function ns.SetHouse(id, forced)
    local house = data.houses[id]
    local db = CharDB()
    db.houses[house.faction] = id
    db.forced[house.faction] = forced or nil
    ns.Ensure(id)
    Changed()
end

function ns.IsForced(side)
    return CharDB().forced[side] == true
end

-- Oublie les choix : retour aux hôtels du ruleset Normal et à la reconnaissance.
function ns.ResetHouses()
    local db = CharDB()
    db.houses, db.forced = {}, {}
end

-- ---------------------------------------------------------------------------
-- Relevés faits en jeu

-- Relevés d'un hôtel (les numéros d'hôtels se répètent d'une région à l'autre).
function ns.Scans(id, create)
    ForeverAuctionDB = ForeverAuctionDB or {}
    ForeverAuctionDB.scans = ForeverAuctionDB.scans or {}
    local key = data.region .. id
    local scans = ForeverAuctionDB.scans[key]
    if not scans and create then
        scans = { low = {}, quantity = {}, seen = {} }
        ForeverAuctionDB.scans[key] = scans
    end
    return scans
end

-- Date des prix les plus récents de l'hôtel [id] : le fichier du serveur ou
-- le dernier relevé complet fait en jeu ; nil si l'hôtel est inconnu.
function ns.PricesAt(id)
    local house = data and id and data.houses[id]
    if not house then
        return nil
    end
    local scans = ns.Scans(id)
    return math.max(house.asOf, scans and scans.full or 0)
end

-- Prix d'un objet vu en jeu (recherche, navigation).
function ns.Record(id, item, price, quantity, at)
    if not (data and id and item and price and price > 0) then
        return
    end
    local scans = ns.Scans(id, true)
    scans.low[item], scans.quantity[item], scans.seen[item] = price, quantity, at
    Changed()
end

-- Relevé complet : il remplace les prix vus avant lui (un objet absent n'était
-- plus en vente). Ses objets sont datés par scans.full, sans date chacun.
function ns.RecordFull(id, low, quantity, at)
    local scans = ns.Scans(id, true)
    scans.low, scans.quantity, scans.seen, scans.full = low, quantity, {}, at
    Changed()
end

-- ---------------------------------------------------------------------------
-- Prix d'un objet

-- "buy" ou "sell" quand le prix s'écarte assez de l'habitude, avec les règles
-- des Tendances de l'app (Prix.lua) ; nil sinon (écart faible ou anormal,
-- marché trop petit).
function ns.Moment(price, quantity, usual)
    local rules = data and data.rules
    if not (rules and usual and usual > 0 and quantity and quantity >= rules.minQuantity) then
        return nil
    end
    local change = price / usual - 1
    if change < -rules.maxDrop or change > rules.maxRise or math.abs(change) < rules.minChange then
        return nil
    end
    return change < 0 and "buy" or "sell"
end

-- Prix d'un objet à l'hôtel affiché : { house, price, quantity, at, inGame,
-- dayAgo, usual, moment }, ou nil s'il n'a pas de prix.
function ns.PriceOf(item)
    local id = ns.ActiveHouse()
    if not id then
        return nil
    end
    local server = ns.Fresh(id) and decoded[id] or nil
    local scans = ns.Scans(id)
    local seen = scans and (scans.seen[item] or (scans.low[item] and scans.full))
    local info = { house = id }
    if server then
        info.dayAgo, info.usual = server.dayAgo[item], server.usual[item]
    end
    local serverAt = data.houses[id].asOf
    if seen and not (server and server.low[item] and serverAt >= seen) then
        info.price, info.quantity, info.at, info.inGame = scans.low[item], scans.quantity[item], seen, true
    elseif server and server.low[item] then
        info.price, info.quantity, info.at = server.low[item], server.quantity[item], serverAt
    else
        return nil
    end
    info.moment = ns.Moment(info.price, info.quantity, info.usual)
    return info
end
