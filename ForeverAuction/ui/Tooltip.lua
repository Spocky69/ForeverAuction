-- Forever Auction : prix dans l'infobulle des objets.
local _, ns = ...
local T = ns.T

local format, tonumber = string.format, tonumber
local LABEL_R, LABEL_G, LABEL_B = 1, 0.82, 0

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

-- Taille de la pile que l'infobulle montre, selon d'où vient l'objet (comme
-- Auctionator) : sac, banque, courrier, marchand, rachat, banque de guilde ;
-- 1 ailleurs (lien du chat, liste…).
local STACKS = {
    GetBagItem = function(bag, slot)
        local info = C_Container.GetContainerItemInfo(bag, slot)
        return info and info.stackCount
    end,
    GetInventoryItem = function(unit, slot)
        return GetInventoryItemCount(unit, slot)
    end,
    GetInboxItem = function(index, attachment)
        return (select(4, GetInboxItem(index, attachment or 1)))
    end,
    GetMerchantItem = function(index)
        if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
            local info = C_MerchantFrame.GetItemInfo(index)
            return info and info.stackCount
        end
        return (select(4, GetMerchantItemInfo(index)))
    end,
    GetBuybackItem = function(index)
        return (select(4, GetBuybackItemInfo(index)))
    end,
    GetGuildBankItem = function(tab, slot)
        return (select(2, GetGuildBankItemInfo(tab, slot)))
    end,
}

-- Les sacs qui regroupent les piles d'un objet en une icône (EllesmereUI)
-- montrent leur total sur l'icône (le champ count des boutons d'objet du jeu),
-- alors que l'infobulle est celle d'une seule pile : le plus grand des deux.
local OWNER_COUNTED = { GetBagItem = true, GetInventoryItem = true }

local function StackOf(tooltip)
    local info = tooltip.info or tooltip.processingInfo
    local getter = type(info) == "table" and info.getterName and STACKS[info.getterName]
    if not getter then
        return 1
    end
    local ok, count = pcall(getter, unpack(info.getterArgs or {}))
    count = ok and tonumber(count) or 1
    if OWNER_COUNTED[info.getterName] and tooltip.GetOwner then
        local owner = tooltip:GetOwner()
        local shown = type(owner) == "table" and tonumber(owner.count)
        if shown and shown > count then
            count = shown
        end
    end
    return count > 1 and math.floor(count) or 1
end

-- L'exemplaire de l'infobulle est-il lié, donc invendable à l'hôtel ? Lié, à la
-- quête ou au compte compris ; « Lié quand équipé » et « quand utilisé » se
-- vendent encore. La liaison est dans les premières lignes : au-delà, c'est
-- celle de l'objet fabriqué, que l'infobulle d'une recette montre à la suite.
local BINDING_LINES = 4

local function IsBound(tooltipData)
    local lines = tooltipData and tooltipData.lines
    if type(lines) ~= "table" then
        return false
    end
    local bindings = Enum and Enum.TooltipDataItemBinding
    for index = 1, math.min(#lines, BINDING_LINES) do
        local bonding, text = lines[index].bonding, lines[index].leftText
        if bindings and bonding then
            return bonding ~= bindings.BindOnEquip and bonding ~= bindings.BindOnUse
        elseif text and (text == ITEM_SOULBOUND or text == ITEM_BIND_ON_PICKUP or text == ITEM_BIND_QUEST) then
            return true
        end
    end
    return false
end

-- Gain (vert) ou perte (rouge) à vendre [count] objets à l'hôtel plutôt
-- qu'au marchand (demandé le 21 décembre 2026) : la vente à l'hôtel,
-- commission de l'hôtel affiché déduite, moins ce que le marchand donne
-- ([merchant] l'unité, rien pour un objet qu'il n'achète pas).
local function SaleResult(price, count, merchant)
    local net = math.floor(price * count * (1 - ns.AuctionCut()))
    local result = net - (merchant or 0) * count
    if result < 0 then
        return ns.RED .. T("perte", "loss", "Verlust", "pérdida", "perda", "perdita") .. " " .. ns.Money(-result) .. "|r"
    end
    return ns.GREEN .. T("gain", "gain", "Gewinn", "ganancia", "ganho", "guadagno") .. " " .. ns.Money(result) .. "|r"
end

-- La ligne de l'infobulle (demandée sur une seule ligne le 20 décembre
-- 2026), en deux moitiés, pour l'infobulle et l'aperçu des options :
--   à gauche « Prix HV », la quantité en vente et [marks] (icônes de la liste) ;
--   à droite le prix de la pile [count] (« x20 »), l'âge de son relevé,
--   l'écart au prix habituel des 7 jours et le gain ou la perte d'une vente
--   à l'hôtel ([merchant] : prix du marchand à l'unité), sauf pour un
--   exemplaire lié ([bound], demandé le 23 décembre 2026) : il ne se vend plus.
-- Les options (page d'options) cachent la quantité, l'âge, l'écart et le
-- gain. Le reste (24 h, hôtel, lignes de la liste, bon moment) est dans le
-- volet ; le joueur ne veut pas du bon moment ici.
function ns.TooltipLine(info, count, marks, merchant, bound)
    local label = info and info.quantity and not ns.Option("hideQuantity")
        and format(T("Prix HV (%s en vente)", "AH price (%s listed)", "AH-Preis (%s im Angebot)",
            "Precio en subasta (%s en venta)", "Preço no leilão (%s à venda)", "Prezzo all'asta (%s in vendita)"),
            ns.Count(info.quantity))
        or T("Prix HV", "AH price", "AH-Preis", "Precio en subasta", "Preço no leilão", "Prezzo all'asta")
    if marks and #marks > 0 then
        label = label .. "  " .. table.concat(marks, " ")
    end
    if not info then
        return label, ns.GREY .. T("pas de prix", "no price", "kein Preis", "sin precio", "sem preço", "nessun prezzo") .. "|r"
    end
    count = count or 1
    local value = ns.Money(info.price * count)
    local grey = count > 1 and format(" x%d", count) or ""
    if not ns.Option("hideAge") then
        grey = grey .. " (" .. ns.Age(time() - info.at) .. ")"
    end
    if grey ~= "" then
        value = value .. ns.GREY .. grey .. "|r"
    end
    local usual = info.usual
    if not ns.Option("hideChange") and usual and usual > 0
        and math.floor((info.price - usual) * 100 / usual + 0.5) ~= 0 then
        value = value .. "  " .. ns.Change(info.price, usual) .. ns.GREY
            .. T(" sur 7 j", " vs 7 d", " ggü. 7 T.", " vs 7 d", " vs 7 d", " vs 7 g") .. "|r"
    end
    if not bound and not ns.Option("hideGain") then
        value = value .. "  " .. SaleResult(info.price, count, merchant)
    end
    return label, value
end
ns.TOOLTIP_LABEL_COLOR = { LABEL_R, LABEL_G, LABEL_B }

function ns.AddLines(tooltip, item, count, bound)
    -- Option : pas de ligne du tout (case « Prix dans l'infobulle » décochée).
    if ns.Option("hideTooltip") then
        return
    end
    local info = ns.PriceOf(item)
    local marks = Marks(item, info)
    if not info and #marks == 0 then
        return
    end
    local merchant = tonumber((select(11, ns.ItemInfo(item))))
    local label, value = ns.TooltipLine(info, count, marks, merchant, bound)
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
        ns.AddLines(tooltip, item, StackOf(tooltip), IsBound(tooltipData))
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
