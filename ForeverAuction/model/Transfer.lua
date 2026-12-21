-- Forever Auction : le pont avec l'app. Le texte FA1 qu'elle envoie (liste de
-- courses, objets suivis, alertes) est lu ici sans jamais l'exécuter ;
-- List.Import le range dans la liste. Format : lib/data/addon_transfer.dart
-- dans l'app. Sans ce fichier, tout le reste de l'addon marche.
local _, ns = ...
local T = ns.T

local format, tonumber = string.format, tonumber

-- Bornes : un texte plus long ou plus chargé n'est pas un texte de l'app.
local MAX_LENGTH, MAX_LINES, MAX_QUANTITY, MAX_NAME = 20000, 1000, 1000000, 24
local REGION_IDS = { eu = 3, us = 1 }

local function Adler32(text)
    local a, b = 1, 0
    for i = 1, #text do
        a = (a + text:byte(i)) % 65521
        b = (b + a) % 65521
    end
    return b * 65536 + a
end

local function Number36(text)
    local n = text ~= "" and tonumber(text, 36) or nil
    if n and n > 0 and n == math.floor(n) then
        return n
    end
    return nil
end

local function RegionName(region)
    if region == "us" then
        return T("Amériques", "Americas", "Amerika", "América", "Américas", "Americhe")
    end
    return T("Europe", "Europe", "Europa", "Europa", "Europa", "Europa")
end

local MESSAGES = {
    notForever = function()
        return T("Ce n'est pas un texte de Forever Auction.", "This is not a Forever Auction text.",
            "Das ist kein Forever-Auction-Text.", "No es un texto de Forever Auction.",
            "Não é um texto do Forever Auction.", "Non è un testo di Forever Auction.")
    end,
    otherVersion = function()
        return T("Texte d'une autre version : mettez l'app et l'addon à jour.",
            "Text from another version: update the app and the addon.",
            "Text einer anderen Version: Aktualisieren Sie App und Addon.",
            "Texto de otra versión: actualiza la app y el addon.",
            "Texto de outra versão: atualize o app e o addon.",
            "Testo di un'altra versione: aggiorna l'app e l'addon.")
    end,
    damaged = function()
        return T("Texte incomplet ou modifié : copiez-le à nouveau dans l'app.",
            "Incomplete or changed text: copy it again in the app.",
            "Unvollständiger oder geänderter Text: Kopieren Sie ihn erneut in der App.",
            "Texto incompleto o modificado: cópialo de nuevo en la app.",
            "Texto incompleto ou alterado: copie-o de novo no app.",
            "Testo incompleto o modificato: copialo di nuovo nell'app.")
    end,
}

-- Lit un texte FA1 ; renvoie le plan, ou nil et la raison du refus.
function ns.ParseTransfer(text)
    text = strtrim(text or "")
    if #text > MAX_LENGTH then
        return nil, MESSAGES.notForever()
    end
    local body, check = text:match("^(FA%d+/.*)/(%w+)$")
    if not body then
        return nil, MESSAGES.notForever()
    end
    if not body:match("^FA1/") then
        return nil, MESSAGES.otherVersion()
    end
    if tonumber(check, 36) ~= Adler32(body) then
        return nil, MESSAGES.damaged()
    end
    local region, house, content = body:match("^FA1/(%l%l)/(%d+)/(.*)$")
    if not region then
        return nil, MESSAGES.damaged()
    end
    local plan = { region = region, house = tonumber(house), groups = {}, followed = {}, alerts = {},
        lines = 0, followedCount = 0, alertCount = 0 }
    local characters, pending = {}, {}

    local function Items(list)
        local items = {}
        for entry in list:gmatch("[^,]+") do
            local id, quantity = entry:match("^(%w+)%*?(%w*)$")
            local item = id and Number36(id)
            quantity = quantity == "" and 1 or Number36(quantity or "")
            if not (item and quantity and quantity <= MAX_QUANTITY) then
                return nil
            end
            items[#items + 1] = { item = item, quantity = quantity }
        end
        return items
    end

    for section in content:gmatch("[^;]+") do
        local kind = section:sub(1, 1)
        if kind == "p" then
            local n, name = section:match("^p(%d+)=([^/;=,.:|]+)$")
            if not n or #name > MAX_NAME * 4 then
                return nil, MESSAGES.damaged()
            end
            characters[tonumber(n)] = name
        elseif kind == "l" then
            local n, goal, list = section:match("^l(%d+)%.(%w[%w%*]*)=(.+)$")
            local items = list and Items(list)
            if not items then
                return nil, MESSAGES.damaged()
            end
            local group = { owner = tonumber(n), items = items }
            if goal == "g" or goal == "d" or goal == "r" or goal == "o" then
                group.goal = goal
            else
                local crafted, times = goal:match("^c(%w*)%*?(%w*)$")
                if not crafted then
                    return nil, MESSAGES.damaged()
                end
                group.goal, group.crafted, group.crafts = "c", Number36(crafted), Number36(times)
            end
            plan.lines = plan.lines + #items
            pending[#pending + 1] = group
        elseif kind == "s" then
            local items = section:match("^s=(.+)$") and Items(section:sub(3))
            if not items then
                return nil, MESSAGES.damaged()
            end
            for _, entry in ipairs(items) do
                plan.followed[entry.item] = true
                plan.followedCount = plan.followedCount + 1
            end
        elseif kind == "a" then
            for entry in (section:match("^a=(.+)$") or ""):gmatch("[^,]+") do
                local id, sign, threshold = entry:match("^(%w+)([%-%+])(%w+)$")
                local item, copper = id and Number36(id), threshold and Number36(threshold)
                if not (item and copper) then
                    return nil, MESSAGES.damaged()
                end
                plan.alerts[item] = { below = sign == "-", threshold = copper }
                plan.alertCount = plan.alertCount + 1
            end
        end
        -- Une section inconnue vient d'une version plus récente de l'app : ignorée.
    end
    if plan.lines > MAX_LINES then
        return nil, MESSAGES.notForever()
    end
    for _, group in ipairs(pending) do
        group.character = characters[group.owner]
        group.owner = nil
        plan.groups[#plan.groups + 1] = group
    end
    return plan
end

-- Raison de refuser un plan dans cette partie (autre région), ou nil.
function ns.TransferProblem(plan)
    local region = GetCurrentRegion and GetCurrentRegion()
    if REGION_IDS[plan.region] and region and REGION_IDS[plan.region] ~= region then
        local mine = region == 1 and "us" or "eu"
        return format(T("Ce texte vient de l'app réglée sur %s ; vous jouez en %s.",
            "This text comes from the app set to %s; you are playing in %s.",
            "Dieser Text stammt aus der App mit Region %s; Sie spielen in %s.",
            "Este texto viene de la app configurada en %s; juegas en %s.",
            "Este texto vem do app configurado para %s; você joga em %s.",
            "Questo testo viene dall'app impostata su %s; giochi in %s."), RegionName(plan.region), RegionName(mine))
    end
    return nil
end

-- Résumé d'un plan, en une ligne.
function ns.PlanSummary(plan)
    local names = {}
    for _, group in ipairs(plan.groups) do
        if group.character and not names[group.character] then
            names[group.character] = true
            names[#names + 1] = group.character
        end
    end
    local text = format(T("Lignes à acheter : %d · Suivis : %d · Alertes : %d",
        "Lines to buy: %d · Followed: %d · Alerts: %d",
        "Zu kaufende Zeilen: %d · Verfolgt: %d · Alarme: %d",
        "Líneas por comprar: %d · Seguidos: %d · Alertas: %d",
        "Linhas a comprar: %d · Seguidos: %d · Alertas: %d",
        "Righe da comprare: %d · Seguiti: %d · Avvisi: %d"), plan.lines, plan.followedCount, plan.alertCount)
    if #names > 0 then
        text = text .. " (" .. table.concat(names, ", ") .. ")"
    end
    return text
end
