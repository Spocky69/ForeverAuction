-- Forever Auction : le volet à côté de l'hôtel des ventes, avec les vues
-- Liste et Tendances. La fenêtre apporte aux vues la recherche (cliquer un
-- objet le cherche en vue Achat), l'aide à la vente et le relevé complet.
--
-- Seul fichier, avec Scan.lua, qui touche à AuctionHouseFrame : il y pose
-- l'oreille et se branche sur ses cadres de vente, sans rien y modifier.
local _, ns = ...
local T = ns.T

local selling   -- objet posé dans un cadre de vente
local hookedSell = {}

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

local dock = ns.Dock.Create("auction", {
    frame = Frame,
    views = { "list", "gear", "craft", "prep", "trends" },
    shown = true,
    context = { search = ns.SearchItem },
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
                dock:Refresh()
            end)
        end
    end
end

local function Open(retried)
    -- À la première ouverture, le jeu charge l'interface de l'hôtel des ventes
    -- après avoir envoyé l'événement : on réessaie à l'image suivante.
    if not dock:Attach() then
        if not retried then
            C_Timer.After(0, function() Open(true) end)
        end
        return
    end
    HookSellFrames(Frame())
end

ns.On("AUCTION_HOUSE_SHOW", function()
    Open(false)
end)

ns.On("AUCTION_HOUSE_CLOSED", function()
    selling = nil
    dock:Detach()
end)
