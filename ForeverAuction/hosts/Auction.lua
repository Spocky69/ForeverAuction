-- Forever Auction : l'hôtel des ventes. Ouvert, il apporte aux vues l'achat
-- (cliquer un objet dont on connaît le besoin le propose à l'achat, avec la
-- quantité), la recherche, l'aide à la vente et le relevé complet.
--
-- Seul fichier, avec Scan.lua, qui touche à AuctionHouseFrame : il y pose
-- l'oreille, se branche sur ses cadres de vente et se sert de son écran
-- d'achat comme un clic du joueur, sans rien y modifier.
local _, ns = ...
local T = ns.T

local selling   -- objet posé dans un cadre de vente
local hookedSell = {}
local hookedBuy = false
local offered   -- marchandise que l'addon propose dans l'écran d'achat, tant qu'il est ouvert
local waiting   -- { item, clicks = { { need, own } } } : clics faits avant que le jeu connaisse l'objet

local function Frame()
    return _G.AuctionHouseFrame
end

-- Cherche [item] avec la barre de recherche de l'hôtel des ventes, en vue
-- Achat : l'achat se fait ensuite dans la fenêtre de Blizzard, jamais
-- automatiquement.
function ns.SearchItem(item)
    local frame = Frame()
    if not (frame and frame.SearchBar) then
        return
    end
    local name = ns.ItemName(item)
    if not name then
        return ns.Print(T("nom de l'objet pas encore chargé : cliquez de nouveau dans un instant.",
            "item name not loaded yet: click again in a moment.",
            "Gegenstandsname noch nicht geladen: Klicken Sie gleich noch einmal.",
            "nombre del objeto aún no cargado: haz clic de nuevo en un momento.",
            "nome do item ainda não carregado: clique de novo em instantes.",
            "nome dell'oggetto non ancora caricato: clicca di nuovo tra un attimo."))
    end
    if frame.SetDisplayMode and AuctionHouseFrameDisplayMode then
        pcall(frame.SetDisplayMode, frame, AuctionHouseFrameDisplayMode.Buy)
    end
    frame.SearchBar:SetSearchText(name)
    frame.SearchBar:StartSearch()
end

-- Première quantité proposée : ce qui manque pour [need] quand on en a [own] ;
-- quand on a déjà tout, ce qui manque pour une fois de plus.
local function Missing(need, own)
    need = math.max(1, need)
    return (math.floor(own / need) + 1) * need - own
end

-- Propose [item] dans l'écran d'achat de Blizzard, avec la quantité qui manque
-- pour [need] (on en a [own]) ; chaque clic de plus en ajoute [need]. Rien
-- n'est acheté : le joueur clique « Acheter » lui-même. Un objet vendu à la
-- pièce (équipement) n'a pas de quantité : il est cherché.
function ns.BuyItem(item, need, own)
    local frame, api = Frame(), C_AuctionHouse
    local screen = frame and frame.CommoditiesBuyFrame
    if not (screen and screen.BuyDisplay and frame.SelectBrowseResult and frame.TriggerEvent
        and AuctionHouseFrameMixin and api.MakeItemKey and api.GetItemKeyInfo) then
        return ns.SearchItem(item)
    end
    local key = api.MakeItemKey(item)
    local info = api.GetItemKeyInfo(key)
    if not info then
        -- Le jeu le demande à son serveur : ITEM_KEY_ITEM_INFO_RECEIVED refait les clics.
        if not (waiting and waiting.item == item) then
            waiting = { item = item, clicks = {} }
        end
        table.insert(waiting.clicks, { need, own })
        return
    end
    waiting = nil   -- un autre objet a été cliqué depuis : c'est lui qu'on veut
    if not info.isCommodity then
        return ns.SearchItem(item)
    end
    local quantity
    if offered == item and screen:GetItemID() == item then
        quantity = (screen.BuyDisplay:GetQuantitySelected() or 0) + need
    else
        quantity = Missing(need, own)
        -- D'abord la vue Achat : l'écran d'achat ne cherche les annonces d'un objet qu'en s'ouvrant.
        frame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
        local known = ns.PriceOf(item)
        frame:SelectBrowseResult({ itemKey = key, minPrice = known and known.price or 0 })
        offered = item
    end
    -- L'écran d'achat et sa liste d'annonces prennent la quantité (le jeu la
    -- limite à ce qui est en vente).
    frame:TriggerEvent(AuctionHouseFrameMixin.Event.CommoditiesQuantitySelectionChanged, quantity)
end

-- Écran d'achat quitté : le prochain clic repart de ce qui manque.
local function HookBuyFrame(frame)
    local screen = frame.CommoditiesBuyFrame
    if screen and screen.HookScript and not hookedBuy then
        hookedBuy = true
        screen:HookScript("OnHide", function() offered = nil end)
    end
end

local function ScanAction()
    local wait = ns.FullScanWait()
    local tip = T("Relevé complet de l'hôtel des ventes", "Full scan of the auction house",
        "Vollständiger Scan des Auktionshauses", "Escaneo completo de la casa de subastas",
        "Varredura completa da casa de leilões", "Scansione completa della casa d'aste")
    if wait > 0 then
        tip = tip .. "\n" .. ns.GREY .. string.format(T("possible dans %d min (le jeu le permet toutes les 15 min)",
            "possible in %d min (the game allows one every 15 min)",
            "in %d Min. möglich (das Spiel erlaubt einen alle 15 Min.)",
            "posible en %d min (el juego lo permite cada 15 min)",
            "possível em %d min (o jogo permite uma a cada 15 min)",
            "possibile tra %d min (il gioco ne permette una ogni 15 min)"), math.ceil(wait / 60)) .. "|r"
    end
    return { icon = "scan", tip = tip, onClick = ns.FullScan }
end

local host = ns.Dock.Create("auction", {
    frame = Frame,
    shown = true,
    context = { search = ns.SearchItem, buy = ns.BuyItem },
    extra = function()
        return selling and { text = ns.SellLine(selling), tip = ns.SellText(selling) } or nil
    end,
    actions = function()
        return { ScanAction() }
    end,
})

-- Aide à la vente : un objet posé dans le cadre de vente des marchandises
-- ou des objets.
local function HookSellFrames(frame)
    for _, key in ipairs({ "CommoditiesSellFrame", "ItemSellFrame" }) do
        local sell = frame[key]
        if sell and sell.SetItem and not hookedSell[key] then
            hookedSell[key] = true
            hooksecurefunc(sell, "SetItem", function(_, location)
                local ok, item = pcall(C_Item.GetItemID, location)
                selling = ok and item or nil
                ns.Dock:Refresh()
            end)
        end
    end
end

local function Open(retried)
    -- À la première ouverture, le jeu charge l'interface de l'hôtel des ventes
    -- après avoir envoyé l'événement : on réessaie à l'image suivante.
    if not host:Attach() then
        if not retried then
            C_Timer.After(0, function() Open(true) end)
        end
        return
    end
    HookSellFrames(Frame())
    HookBuyFrame(Frame())
end

ns.On("AUCTION_HOUSE_SHOW", function()
    Open(false)
end)

ns.On("AUCTION_HOUSE_CLOSED", function()
    selling, offered, waiting = nil, nil, nil
    host:Detach()
end)

-- Achat fait : le jeu remet la quantité à 1, et le personnage a les objets.
ns.On("COMMODITY_PURCHASE_SUCCEEDED", function()
    offered = nil
end)

ns.On("ITEM_KEY_ITEM_INFO_RECEIVED", function(item)
    if waiting and waiting.item == item then
        local clicks = waiting.clicks
        waiting = nil
        for _, click in ipairs(clicks) do
            ns.BuyItem(item, click[1], click[2])
        end
    end
end)
