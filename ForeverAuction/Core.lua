-- Forever Auction : socle partagé par les autres fichiers (mise en forme,
-- messages, événements).
--
-- Un addon n'a pas accès à Internet : les prix voyagent dans l'addon de prix
-- de la région (ForeverAuction_PrixEU ou ForeverAuction_PrixUS), chargé à la
-- demande à la connexion, et dans les relevés faits en jeu à l'hôtel des
-- ventes (Scan.lua).
local _, ns = ...
local T = ns.T

-- Table publique : l'addon de prix y range ses données (ForeverAuction.data).
ForeverAuction = ns

local floor, format, max = math.floor, string.format, math.max

ns.TITLE = "|cffe6cc80Forever Auction|r"

-- Lien avec l'app dans les deux sens : /fah import et l'import de la liste
-- (app vers jeu), /fah app et le QR de la liste (jeu vers app). Coupé pour la
-- première sortie, rétabli le 21 décembre 2026 ; le reste de l'addon n'en
-- dépend pas, false le coupe à nouveau.
ns.APP_LINK = true
ns.GREEN, ns.RED, ns.GREY = "|cff40ff40", "|cffff6060", "|cff9d9d9d"

function ns.Print(message)
    DEFAULT_CHAT_FRAME:AddMessage(ns.TITLE .. T(" : ", ": ") .. message)
end

-- Le client de Forever range ces fonctions dans C_Item et C_CurrencyInfo :
-- les anciennes globales GetItemInfo et GetCoinTextureString n'y existent pas.
function ns.ItemInfo(item)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if get and item then
        return get(item)
    end
end

-- Nom de l'objet [item], ou nil s'il n'est pas encore connu du jeu.
function ns.ItemName(item)
    return (ns.ItemInfo(item))
end

-- Montant en pièces d'or, d'argent et de cuivre, avec leurs icônes.
function ns.Money(copper)
    local coins = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
    if coins then
        return coins(copper)
    end
    local gold, silver = floor(copper / 10000), floor(copper / 100) % 100
    if gold > 0 then
        return format("%dg %ds %dc", gold, silver, copper % 100)
    elseif silver > 0 then
        return format("%ds %dc", silver, copper % 100)
    end
    return format("%dc", copper)
end

function ns.Count(n)
    return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

function ns.Age(seconds)
    local minutes = floor(max(0, seconds) / 60)
    if minutes < 60 then
        return format(T("il y a %d min", "%d min ago", "vor %d Min.", "hace %d min", "há %d min", "%d min fa"),
            minutes)
    end
    local hours = floor(minutes / 60)
    if hours < 48 then
        return format(T("il y a %d h", "%d h ago", "vor %d Std.", "hace %d h", "há %d h", "%d h fa"), hours)
    end
    return format(T("il y a %d j", "%d days ago", "vor %d Tagen", "hace %d días", "há %d dias", "%d giorni fa"),
        floor(hours / 24))
end

-- Écart en pour cent avec la référence : vert si moins cher, rouge si plus cher.
function ns.Change(price, reference)
    local percent = floor((price - reference) * 100 / reference + 0.5)
    local text = format(T("%s %%", "%s%%", "%s %%", "%s %%", "%s%%", "%s%%"),
        percent == 0 and "0" or format("%+d", percent))
    if percent == 0 then
        return text
    end
    return (percent < 0 and ns.GREEN or ns.RED) .. text .. "|r"
end

function ns.FactionName(faction)
    if faction == "Alliance" then
        return T("Alliance", "Alliance", "Allianz", "Alianza", "Aliança", "Alleanza")
    elseif faction == "Horde" then
        return T("Horde", "Horde", "Horde", "Horda", "Horda", "Orda")
    end
    return T("Neutre", "Neutral", "Neutral", "Neutral", "Neutro", "Neutrale")
end

-- Montant signé : vert « + » pour un gain, rouge « - » pour une perte.
function ns.Signed(copper)
    if copper >= 0 then
        return ns.GREEN .. "+ " .. ns.Money(copper) .. "|r"
    end
    return ns.RED .. "- " .. ns.Money(-copper) .. "|r"
end

-- Nom de l'objet, ou son numéro tant que le jeu ne l'a pas chargé.
function ns.ItemLabel(item)
    return ns.ItemName(item) or ("#" .. item)
end

-- Vues du volet (views/*.lua), par nom.
ns.Views = {}

-- ---------------------------------------------------------------------------
-- Événements de l'addon : un modèle (model/*.lua) émet LIST_CHANGED,
-- PRICES_CHANGED ou INVENTORY_CHANGED quand il change ; les vues et les
-- fenêtres les écoutent. Les écouteurs sont appelés tout de suite, dans
-- l'ordre où ils se sont inscrits.
local subscribers = {}

function ns.Listen(name, handler)
    subscribers[name] = subscribers[name] or {}
    table.insert(subscribers[name], handler)
end

function ns.Emit(name, ...)
    for _, handler in ipairs(subscribers[name] or {}) do
        handler(...)
    end
end

-- [fn] appelé une seule fois à l'image suivante, quel que soit le nombre de
-- demandes d'ici là : un relevé change des centaines de prix d'un coup.
function ns.Once(fn)
    local queued = false
    return function()
        if queued then
            return
        end
        queued = true
        C_Timer.After(0, function()
            queued = false
            fn()
        end)
    end
end

-- ---------------------------------------------------------------------------
-- Options du joueur (page d'options, ui/Options.lua), pour tout le compte :
-- ForeverAuctionDB.options[clé]. autoScan : relevé complet à l'ouverture de
-- l'hôtel des ventes (non d'office) ; hideTooltip : pas de ligne dans
-- l'infobulle des objets (montrée d'office).
function ns.Option(key)
    local options = ForeverAuctionDB and ForeverAuctionDB.options
    return options and options[key] or false
end

function ns.SetOption(key, value)
    ForeverAuctionDB = ForeverAuctionDB or {}
    ForeverAuctionDB.options = ForeverAuctionDB.options or {}
    ForeverAuctionDB.options[key] = value and true or nil
end

-- ---------------------------------------------------------------------------
-- Événements du jeu : un seul cadre, plusieurs écouteurs par événement.
local events = CreateFrame("Frame")
local listeners = {}

-- Relevé de diagnostic : les [kind] (« blocked », « clicks »…) les plus
-- récents, dix au plus, dans ForeverAuctionDB.trace ; /fah sonde le joint.
function ns.Trace(kind, record)
    ForeverAuctionDB = ForeverAuctionDB or {}
    ForeverAuctionDB.trace = ForeverAuctionDB.trace or {}
    local list = ForeverAuctionDB.trace[kind] or {}
    ForeverAuctionDB.trace[kind] = list
    record.at = record.at or time()
    list[#list + 1] = record
    while #list > 10 do
        table.remove(list, 1)
    end
end

function ns.On(event, handler)
    if not listeners[event] then
        listeners[event] = {}
        events:RegisterEvent(event)
    end
    table.insert(listeners[event], handler)
end

events:SetScript("OnEvent", function(_, event, ...)
    for _, handler in ipairs(listeners[event]) do
        handler(...)
    end
end)
