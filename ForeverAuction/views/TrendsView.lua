-- Forever Auction : vue Tendances. Les alertes atteintes, puis les bons
-- moments qui concernent le joueur : acheter ce qui reste dans sa liste,
-- vendre ce qu'il a dans ses sacs, l'un ou l'autre pour ses suivis. Le calcul
-- est ns.TrendRows (model/Market.lua).
local _, ns = ...
local T = ns.T
local Kit = ns.Kit

-- Écart avec le prix habituel, en vert : dans cette vue, il n'y a que de bons moments.
local function ChangeText(price, usual)
    return ns.GREEN .. ns.Change(price, usual):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "|r"
end

local function Rows(context)
    local out = {}
    for _, row in ipairs(ns.TrendRows()) do
        local item = row.item
        local entry = { item = item, trend = row, text = ns.ItemLabel(item), amount = ns.Money(row.price),
            actions = { ns.StarAction(item) },
            onClick = context.search and function() context.search(item) end }
        if row.alert then
            entry.tag, entry.tagColor = "bell", Kit.GREEN
        else
            entry.tag, entry.tagColor = row.moment == "buy" and "list" or "sell", Kit.GREEN
            entry.count = ChangeText(row.price, row.usual)
        end
        out[#out + 1] = entry
    end
    return out
end

ns.Views.trends = {
    icon = "trends",
    Title = function()
        return T("Tendances", "Trends", "Trends", "Tendencias", "Tendências", "Tendenze")
    end,
    events = { "LIST_CHANGED", "PRICES_CHANGED", "INVENTORY_CHANGED" },
    Rows = Rows,
    Empty = function()
        return T("Pas de bon moment en ce moment pour votre liste, vos sacs ou vos suivis.",
            "No good moment right now for your list, bags or followed items.",
            "Derzeit kein guter Moment für Ihre Liste, Taschen oder verfolgten Gegenstände.",
            "Ningún buen momento ahora para tu lista, tus bolsas o tus seguidos.",
            "Nenhum bom momento agora para sua lista, bolsas ou seguidos.",
            "Nessun buon momento ora per la tua lista, le borse o i seguiti.")
    end,
}
