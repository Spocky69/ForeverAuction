-- Forever Auction : prix dans l'infobulle des objets.
local _, ns = ...
local T = ns.T

local format, tonumber = string.format, tonumber
local LABEL_R, LABEL_G, LABEL_B = 1, 0.82, 0

-- Le bon moment, en un mot : « achetez » ou « vendez ».
local function MomentWord(moment)
    if moment == "buy" then
        return T("achetez", "buy", "kaufen", "compra", "compre", "compra")
    end
    return T("vendez", "sell", "verkaufen", "vende", "venda", "vendi")
end

-- Marques de la liste, en icônes : panier et quantité (dans la liste),
-- étoile (suivi), cloche (alerte, verte une fois atteinte).
local function Marks(item, info)
    local Kit, marks, quantity = ns.Kit, {}, 0
    for _, line in ipairs(ns.ListLines(item)) do
        quantity = quantity + (line.quantity or 0)
    end
    if quantity > 0 then
        marks[#marks + 1] = Kit.Inline("list", 0, Kit.GOLD) .. ns.Count(quantity)
    end
    if ns.IsFollowed(item) then
        marks[#marks + 1] = Kit.Inline("star", 0, Kit.GOLD)
    end
    local alert = ns.AlertOf(item)
    if alert then
        local price = info and info.price
        local reached = price and ((alert.below and price <= alert.threshold) or (not alert.below and price >= alert.threshold))
        marks[#marks + 1] = Kit.Inline("bell", 0, reached and Kit.GREEN or Kit.GOLD)
    end
    return marks
end

-- Une seule ligne par objet (demandé le 20 décembre 2026) : à gauche le prix
-- HV, ce qui est en vente et les marques de la liste ; à droite le prix,
-- l'écart au prix habituel des 7 jours et le bon moment. Le reste (24 h,
-- hôtel, âge du prix, lignes de la liste) est dans le volet.
function ns.AddLines(tooltip, item)
    local info = ns.PriceOf(item)
    local marks = Marks(item, info)
    if not info and #marks == 0 then
        return
    end
    local label = info and info.quantity
        and format(T("Prix HV (%s en vente)", "AH price (%s listed)", "AH-Preis (%s im Angebot)",
            "Precio en subasta (%s en venta)", "Preço no leilão (%s à venda)", "Prezzo all'asta (%s in vendita)"),
            ns.Count(info.quantity))
        or T("Prix HV", "AH price", "AH-Preis", "Precio en subasta", "Preço no leilão", "Prezzo all'asta")
    if #marks > 0 then
        label = label .. "  " .. table.concat(marks, " ")
    end
    local value
    if info then
        value = ns.Money(info.price)
        local usual = info.usual
        if usual and usual > 0 and math.floor((info.price - usual) * 100 / usual + 0.5) ~= 0 then
            value = value .. "  " .. ns.Change(info.price, usual) .. ns.GREY
                .. T(" sur 7 j", " vs 7 d", " ggü. 7 T.", " vs 7 d", " vs 7 d", " vs 7 g") .. "|r"
        end
        if info.moment then
            value = value .. "  " .. ns.GREEN .. MomentWord(info.moment) .. "|r"
        end
    else
        value = ns.GREY .. T("pas de prix", "no price", "kein Preis", "sin precio", "sem preço", "nessun prezzo") .. "|r"
    end
    tooltip:AddDoubleLine(label, value, LABEL_R, LABEL_G, LABEL_B, 1, 1, 1)
    tooltip:Show()
end

function ns.HouseShortLabel(id)
    return format(T("HV %d", "AH %d", "AH %d", "Subastas %d", "Leilões %d", "Aste %d"), id)
end

local function ItemIdOf(tooltip, tooltipData)
    if tooltipData and tooltipData.id then
        return tooltipData.id
    end
    local _, link = tooltip:GetItem()
    return link and tonumber(link:match("item:(%d+)"))
end

local function OnItemTooltip(tooltip, tooltipData)
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then
        return
    end
    if tooltip.IsForbidden and tooltip:IsForbidden() then
        return
    end
    local item = ItemIdOf(tooltip, tooltipData)
    if item then
        ns.AddLines(tooltip, item)
    end
end

-- Client moderne : processeur de données d'infobulle ; sinon ancien script.
if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItemTooltip)
else
    for _, tooltip in ipairs({ GameTooltip, ItemRefTooltip }) do
        if tooltip:HasScript("OnTooltipSetItem") then
            tooltip:HookScript("OnTooltipSetItem", OnItemTooltip)
        end
    end
end
