-- Forever Auction : ce que l'hôtel des ventes dit de la liste et des sacs
-- (sans interface, testé hors du jeu) : bons moments, alertes atteintes,
-- aide à la vente.
local _, ns = ...
local T = ns.T

local format, floor, min = string.format, math.floor, math.min

-- Commission de l'hôtel des ventes, comme dans l'app : 5 % à celui de sa
-- faction, 15 % à un hôtel neutre.
local FACTION_CUT, NEUTRAL_CUT = 0.05, 0.15
-- Bons moments montrés au plus.
local MAX_TRENDS = 40

function ns.AuctionCut()
    return ns.atNeutral and NEUTRAL_CUT or FACTION_CUT
end

-- ---------------------------------------------------------------------------
-- Bons moments et alertes

local function Reached(alert, price)
    return price ~= nil and ((alert.below and price <= alert.threshold) or (not alert.below and price >= alert.threshold))
end

-- Lignes de la vue Tendances : alertes atteintes d'abord, puis les bons
-- moments, limités à ce qui concerne le joueur : acheter ce qui reste dans
-- sa liste, vendre ce qu'il a dans ses sacs, l'un ou l'autre pour ses suivis.
function ns.TrendRows()
    local list = ns.List.Get()
    local rows, seen = {}, {}
    for item, alert in pairs(list.alerts) do
        local info = ns.PriceOf(item)
        if info and Reached(alert, info.price) then
            rows[#rows + 1] = { item = item, alert = alert, price = info.price }
            seen[item] = true
        end
    end
    table.sort(rows, function(a, b) return a.item < b.item end)

    local wanted = {}
    for _, section in ipairs(ns.ShoppingModel()) do
        for _, group in ipairs(section.groups) do
            for _, line in ipairs(group.lines) do
                if line.remaining > 0 then
                    wanted[line.item] = "buy"
                end
            end
        end
    end
    for item in pairs(ns.InBags()) do
        wanted[item] = wanted[item] or "sell"
    end
    for item in pairs(list.followed) do
        wanted[item] = wanted[item] or "any"
    end
    local moments = {}
    for item, side in pairs(wanted) do
        local info = not seen[item] and ns.PriceOf(item)
        if info and info.moment and (side == "any" or side == info.moment) then
            moments[#moments + 1] = { item = item, moment = info.moment, price = info.price, usual = info.usual,
                change = info.price / info.usual - 1 }
        end
    end
    table.sort(moments, function(a, b)
        if math.abs(a.change) ~= math.abs(b.change) then
            return math.abs(a.change) > math.abs(b.change)
        end
        return a.item < b.item
    end)
    for i = 1, min(#moments, MAX_TRENDS) do
        rows[#rows + 1] = moments[i]
    end
    return rows
end

-- Signale une fois chaque alerte atteinte par un prix relevé en jeu (l'app
-- prévient déjà pour les prix du serveur) ; une alerte qui n'est plus atteinte
-- pourra être signalée de nouveau.
function ns.CheckAlerts()
    local list = ns.List.Get()
    ForeverAuctionDB.alertsShown = ForeverAuctionDB.alertsShown or {}
    local shown = ForeverAuctionDB.alertsShown
    for item, alert in pairs(list.alerts) do
        local info = ns.PriceOf(item)
        if info and info.inGame then
            local key = tostring(info.house) .. ":" .. item
            if Reached(alert, info.price) then
                if not shown[key] then
                    shown[key] = true
                    local name, link = ns.ItemInfo(item)
                    link = link or name or ("#" .. item)
                    ns.Print(format(alert.below
                        and T("alerte atteinte : %s à %s (sous %s).", "alert reached: %s at %s (below %s).",
                            "Alarm erreicht: %s für %s (unter %s).", "alerta alcanzada: %s a %s (por debajo de %s).",
                            "alerta atingido: %s a %s (abaixo de %s).", "avviso raggiunto: %s a %s (sotto %s).")
                        or T("alerte atteinte : %s à %s (au-dessus de %s).", "alert reached: %s at %s (above %s).",
                            "Alarm erreicht: %s für %s (über %s).", "alerta alcanzada: %s a %s (por encima de %s).",
                            "alerta atingido: %s a %s (acima de %s).", "avviso raggiunto: %s a %s (sopra %s)."),
                        link, ns.Money(info.price), ns.Money(alert.threshold)))
                end
            else
                shown[key] = nil
            end
        end
    end
end

ns.Listen("PRICES_CHANGED", ns.Once(ns.CheckAlerts))

-- Aide à la vente en une ligne, pour [item] posé dans le cadre de vente :
-- prix actuel, ce qu'il rapporte après la commission, prix habituel. La
-- phrase complète (ns.SellText) est dans l'infobulle.
function ns.SellLine(item)
    local info = ns.PriceOf(item)
    if not info then
        return T("Vente : pas de prix connu", "Selling: no known price", "Verkauf: kein Preis bekannt",
            "Venta: sin precio conocido", "Venda: nenhum preço conhecido", "Vendita: nessun prezzo noto")
    end
    local text = format(T("Vente : %s, net %s", "Selling: %s, net %s", "Verkauf: %s, netto %s", "Venta: %s, neto %s",
        "Venda: %s, líquido %s", "Vendita: %s, netto %s"), ns.Money(info.price),
        ns.Money(floor(info.price * (1 - ns.AuctionCut()))))
    if info.usual then
        text = text .. "  " .. ns.GREY .. format(T("habituel %s", "usual %s", "üblich %s", "habitual %s", "habitual %s",
            "abituale %s"), ns.Money(info.usual)) .. "|r"
    end
    if info.moment == "sell" then
        text = text .. "  " .. ns.GREEN .. ns.Change(info.price, info.usual):gsub("|c%x%x%x%x%x%x%x%x", "")
            :gsub("|r", "") .. "|r"
    end
    return text
end

-- Texte de l'aide à la vente pour [item] posé dans le cadre de vente.
function ns.SellText(item)
    local name = ns.ItemName(item) or ("#" .. item)
    local info = ns.PriceOf(item)
    if not info then
        return format(T("Vente · %s : pas de prix connu, faites un relevé complet.",
            "Selling · %s: no known price, run a full scan.",
            "Verkauf · %s: kein Preis bekannt, führen Sie einen vollständigen Scan durch.",
            "Venta · %s: sin precio conocido, haz un escaneo completo.",
            "Venda · %s: nenhum preço conhecido, faça uma varredura completa.",
            "Vendita · %s: nessun prezzo noto, fai una scansione completa."), name)
    end
    local cut = ns.AuctionCut()
    local text = format(T("Vente · %s : %s l'unité au prix actuel, vous recevez %s après la commission de %d %%.",
        "Selling · %s: %s each at the current price, you get %s after the %d%% cut.",
        "Verkauf · %s: %s pro Stück zum aktuellen Preis, Sie erhalten %s nach %d %% Gebühr.",
        "Venta · %s: %s la unidad al precio actual, recibes %s tras la comisión del %d %%.",
        "Venda · %s: %s a unidade ao preço atual, você recebe %s após a comissão de %d%%.",
        "Vendita · %s: %s l'una al prezzo attuale, ricevi %s dopo la commissione del %d%%."),
        name, ns.Money(info.price), ns.Money(floor(info.price * (1 - cut))), floor(cut * 100 + 0.5))
    if info.usual then
        text = text .. " " .. format(T("Habituel : %s.", "Usual: %s.", "Üblich: %s.", "Habitual: %s.", "Habitual: %s.",
            "Abituale: %s."), ns.Money(info.usual))
        if info.moment == "sell" then
            text = text .. " " .. ns.GREEN .. T("Bon moment pour vendre.", "A good time to sell.",
                "Guter Moment zum Verkaufen.", "Buen momento para vender.", "Bom momento para vender.",
                "Buon momento per vendere.") .. "|r"
        end
    end
    return text
end
