-- Forever Auction : commande /fah et connexion.
local _, ns = ...
local T = ns.T

local format, tonumber = string.format, tonumber

local problem  -- pourquoi aucun prix du serveur n'est affiché, ou nil

local function HowText(side)
    local how = ns.HowChosen(side)
    if how == "forced" then
        return T("choisi par vous", "chosen by you", "von Ihnen gewählt", "elegida por ti", "escolhida por você",
            "scelta da te")
    elseif how == "detected" then
        return T("reconnu par votre relevé", "recognized from your scan", "an Ihrem Scan erkannt",
            "reconocida por tu escaneo", "reconhecida pela sua varredura", "riconosciuta dalla tua scansione")
    end
    return T("par défaut", "default", "Standard", "por defecto", "padrão", "predefinita")
end

-- Une ligne sur l'hôtel d'un côté (faction du personnage ou « Neutral »).
local function Status(side)
    if problem then
        return ns.Print(problem)
    end
    local id = ns.HouseFor(side)
    if not id then
        return ns.Print(T("aucun hôtel connu pour ce côté : choisissez-en un avec /fah hv <numéro>.",
            "no auction house known for this side: pick one with /fah ah <number>.",
            "Kein Auktionshaus für diese Seite bekannt: Wählen Sie eines mit /fah ah <Nummer>.",
            "ninguna casa de subastas conocida para este lado: elige una con /fah ah <número>.",
            "nenhuma casa de leilões conhecida para este lado: escolha uma com /fah ah <número>.",
            "nessuna casa d'aste nota per questo lato: scegline una con /fah ah <numero>."))
    end
    local text = ns.HouseLabel(id) .. " (" .. HowText(side) .. ")" .. T(" : ", ": ")
    if not ns.Fresh(id) then
        text = text .. T("prix du serveur de plus de 30 jours, masqués. Mettez Forever Auction à jour.",
            "server prices older than 30 days are hidden. Update Forever Auction.",
            "Serverpreise, die älter als 30 Tage sind, werden ausgeblendet. Aktualisieren Sie Forever Auction.",
            "los precios del servidor de más de 30 días están ocultos. Actualiza Forever Auction.",
            "preços do servidor com mais de 30 dias ficam ocultos. Atualize o Forever Auction.",
            "i prezzi del server più vecchi di 30 giorni sono nascosti. Aggiorna Forever Auction.")
    else
        local house = ns.Decoded(id)
        local count = house and ns.Count(house.count) or "..."
        text = text .. format(T("%s objets, prix du serveur %s.", "%s items, server prices %s.",
            "%s Gegenstände, Serverpreise %s.", "%s objetos, precios del servidor %s.",
            "%s itens, preços do servidor %s.", "%s oggetti, prezzi del server %s."), count, ns.Age(ns.HouseAge(id)))
    end
    local scans = ns.Scans(id)
    if scans and scans.full then
        text = text .. " " .. format(T("Relevé complet %s.", "Full scan %s.", "Vollständiger Scan %s.",
            "Escaneo completo %s.", "Varredura completa %s.", "Scansione completa %s."), ns.Age(time() - scans.full))
    end
    ns.Print(text)
end

-- Ligne d'état une fois l'hôtel du côté décodé (le nombre d'objets est connu).
local function StatusWhenReady(side)
    local id = ns.HouseFor(side)
    if id and ns.Fresh(id) and not ns.Decoded(id) then
        ns.Ensure(id, function() Status(side) end)
    else
        Status(side)
    end
end

local function ListHouses()
    local ids = {}
    for id in pairs(ns.Houses()) do
        ids[#ids + 1] = id
    end
    table.sort(ids)
    local mine = { [ns.HouseFor(UnitFactionGroup("player")) or 0] = true, [ns.HouseFor("Neutral") or 0] = true }
    for _, id in ipairs(ids) do
        local mark = mine[id] and (ns.GREEN .. T("  < votre hôtel", "  < yours", "  < Ihres", "  < la tuya",
            "  < a sua", "  < la tua") .. "|r") or ""
        DEFAULT_CHAT_FRAME:AddMessage("  " .. ns.HouseLabel(id) .. mark)
    end
end

local function Help()
    -- L'import n'est cité que si le lien avec l'app est ouvert (ns.APP_LINK).
    local import = ns.APP_LINK and T("/fah import : importer la liste de l'app · /fah app : envoyer à l'app · ",
        "/fah import: import the app's list · /fah app: send to the app · ",
        "/fah import: Liste der App importieren · /fah app: an die App senden · ",
        "/fah import: importar la lista de la app · /fah app: enviar a la app · ",
        "/fah import: importar a lista do app · /fah app: enviar para o app · ",
        "/fah import: importa la lista dell'app · /fah app: invia all'app · ") or ""
    ns.Print(T("/fah : état · ", "/fah: status · ", "/fah: Status · ", "/fah: estado · ", "/fah: estado · ", "/fah: stato · ")
        .. T("/fah options : options · ", "/fah options: options · ", "/fah optionen: Optionen · ", "/fah opciones: opciones · ",
            "/fah opcoes: opções · ", "/fah opzioni: opzioni · ")
        .. import
        .. T("/fah metiers : panneau des métiers · /fah releve : relevé complet "
        .. "(hôtel des ventes ouvert) · /fah hv : hôtels · /fah hv <numéro> : en choisir un · /fah hv auto : les reconnaître",
        "/fah crafting: professions panel · /fah scan: full scan (auction house open) · "
        .. "/fah ah: houses · /fah ah <number>: pick one · /fah ah auto: recognize them",
        "/fah berufe: Berufsfenster · /fah scan: vollständiger Scan (Auktionshaus geöffnet) · "
        .. "/fah ah: Auktionshäuser · /fah ah <Nummer>: eines wählen · /fah ah auto: erkennen lassen",
        "/fah profesiones: panel de profesiones · /fah scan: escaneo completo (casa de subastas abierta) · "
        .. "/fah ah: casas · /fah ah <número>: elegir una · /fah ah auto: reconocerlas",
        "/fah profissoes: painel de profissões · /fah scan: varredura completa (casa de leilões aberta) · "
        .. "/fah ah: casas · /fah ah <número>: escolher uma · /fah ah auto: reconhecê-las",
        "/fah professioni: pannello delle professioni · /fah scan: scansione completa (casa d'aste aperta) · "
        .. "/fah ah: case · /fah ah <numero>: sceglierne una · /fah ah auto: riconoscerle"))
end

local SCAN_WORDS = { releve = true, ["relevé"] = true, scan = true }
local PROBE_WORDS = { sonde = true, probe = true, sonda = true }
local IMPORT_WORDS = { import = true, importer = true, importar = true, importa = true, importieren = true }
local APP_WORDS = { app = true, qr = true }
local OPTIONS_WORDS = { options = true, optionen = true, opciones = true, opcoes = true, ["opções"] = true, opzioni = true }
local CRAFTING_WORDS = { metiers = true, ["métiers"] = true, crafting = true, berufe = true, profesiones = true,
    profissoes = true, professioni = true }

SLASH_FOREVERAUCTION1 = "/fah"
SlashCmdList.FOREVERAUCTION = function(message)
    local command, argument = strtrim(message or ""):lower():match("^(%S*)%s*(.-)$")
    local faction = UnitFactionGroup("player")
    if ns.APP_LINK and IMPORT_WORDS[command] then
        return ns.ShowImport()
    elseif ns.APP_LINK and APP_WORDS[command] then
        return ns.ShowAppLink()
    elseif OPTIONS_WORDS[command] then
        return ns.ShowOptions()
    elseif CRAFTING_WORDS[command] then
        return ns.ToggleCrafting()
    elseif PROBE_WORDS[command] then
        return ns.Probe()
    elseif SCAN_WORDS[command] then
        if problem then
            return ns.Print(problem)
        end
        return ns.FullScan()
    elseif command ~= "hv" and command ~= "ah" then
        Status(faction)
        if ns.HouseFor("Neutral") then
            Status("Neutral")
        end
        return Help()
    elseif problem then
        return ns.Print(problem)
    elseif argument == "" then
        return ListHouses()
    elseif argument == "auto" then
        ns.ResetHouses()
        return StatusWhenReady(faction)
    end
    local id = tonumber(argument)
    local house = id and ns.Houses()[id]
    if not house then
        return ns.Print(format(T("hôtel inconnu : %s. Liste : /fah hv", "unknown auction house: %s. List: /fah ah",
            "Unbekanntes Auktionshaus: %s. Liste: /fah ah", "casa de subastas desconocida: %s. Lista: /fah ah",
            "casa de leilões desconhecida: %s. Lista: /fah ah", "casa d'aste sconosciuta: %s. Elenco: /fah ah"), argument))
    end
    ns.SetHouse(id, true)
    StatusWhenReady(house.faction)
end

ns.On("PLAYER_LOGIN", function()
    problem = ns.LoadPrices()
    if not problem then
        ns.StartLive()
    end
    StatusWhenReady(UnitFactionGroup("player"))
end)
