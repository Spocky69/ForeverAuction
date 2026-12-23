-- Forever Auction : fenêtre « Envoyer à l'app ». Un QR code du personnage connecté et
-- de sa liste de courses (model/AppLink.lua), que l'app lit avec la caméra du
-- téléphone (Personnages ou Suivi > Importer du jeu) : elle ajoute le personnage
-- s'il lui manque, et sa liste. Ouverte par l'icône de la vue Liste ou
-- /fah app. Rien ne part sur le réseau : l'image reste à l'écran.
local _, ns = ...
local T = ns.T
local Kit = ns.Kit

local format, floor, max = string.format, math.floor, math.max

-- Côté du carré blanc du QR (zone calme comprise), en points de l'interface.
local SIZE = 340

local frame, square, who, summary
local modules = {}   -- textures noires, une par suite de modules sombres d'une ligne

-- Taille d'un pixel de l'écran dans les unités du carré : des modules de
-- pixels entiers se lisent mieux. Sans l'information, pas d'arrondi.
local function PixelSize()
    if not GetPhysicalScreenSize then
        return nil
    end
    local _, height = GetPhysicalScreenSize()
    local scale = square:GetEffectiveScale()
    if not (height and height > 0 and scale and scale > 0) then
        return nil
    end
    return 768 / height / scale
end

local function DrawCode(qr)
    local count = qr.size + 8  -- 4 modules de zone calme de chaque côté
    local cell = SIZE / count
    local pixel = PixelSize()
    if pixel then
        cell = max(1, floor(cell / pixel)) * pixel
    end
    square:SetSize(cell * count, cell * count)
    local used = 0
    for y = 0, qr.size - 1 do
        local row, x = qr.dark[y], 0
        while x < qr.size do
            if row[x] then
                local start = x
                while x < qr.size and row[x] do
                    x = x + 1
                end
                used = used + 1
                local texture = modules[used]
                if not texture then
                    texture = square:CreateTexture(nil, "ARTWORK")
                    texture:SetColorTexture(0, 0, 0, 1)
                    modules[used] = texture
                end
                texture:ClearAllPoints()
                texture:SetPoint("TOPLEFT", square, "TOPLEFT", (start + 4) * cell, -(y + 4) * cell)
                texture:SetSize((x - start) * cell, cell)
                texture:Show()
            else
                x = x + 1
            end
        end
    end
    for i = used + 1, #modules do
        modules[i]:Hide()
    end
    ns.appLinkModules = used
end

local function FullName(character)
    return character.surname and (character.name .. " " .. character.surname) or (character.name or "?")
end

local function Draw()
    local me = ns.MyCharacter()
    local link = ns.AppLink(me)
    ns.appLinkShown = link
    DrawCode(link.qr)
    who:SetText(FullName(me))
    local text
    if link.lines == 0 then
        text = T("Liste vide : l'app ajoutera seulement le personnage.",
            "Empty list: the app will only add the character.",
            "Leere Liste: Die App fügt nur den Charakter hinzu.",
            "Lista vacía: la app solo añadirá el personaje.",
            "Lista vazia: o app só vai adicionar o personagem.",
            "Lista vuota: l'app aggiungerà solo il personaggio.")
    else
        text = format(T("%d objets à acheter", "%d items to buy", "%d Gegenstände zu kaufen", "%d objetos por comprar",
            "%d itens a comprar", "%d oggetti da comprare"), link.lines)
    end
    if not me.surname then
        text = text .. "\n" .. ns.RED .. T("Nom de famille inconnu : reconnectez ce personnage.",
            "Surname unknown: log this character in again.",
            "Nachname unbekannt: Melden Sie diesen Charakter erneut an.",
            "Apellido desconocido: vuelve a conectar este personaje.",
            "Sobrenome desconhecido: entre de novo com este personagem.",
            "Cognome sconosciuto: ricollega questo personaggio.") .. "|r"
    end
    if link.dropped > 0 then
        text = text .. "\n" .. ns.GREY .. format(T("Liste trop longue pour un QR : %d objets restent dans le jeu.",
            "List too long for a QR code: %d items stay in the game.",
            "Liste zu lang für einen QR-Code: %d Gegenstände bleiben im Spiel.",
            "Lista demasiado larga para un QR: %d objetos se quedan en el juego.",
            "Lista longa demais para um QR: %d itens ficam no jogo.",
            "Lista troppo lunga per un QR: %d oggetti restano nel gioco."), link.dropped) .. "|r"
    end
    summary:SetText(text)
end

local function Build()
    frame = CreateFrame("Frame", "ForeverAuctionToApp", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(SIZE + 40, SIZE + 150)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    tinsert(UISpecialFrames, "ForeverAuctionToApp")

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", frame, "TOP", 0, -5)
    title:SetText(T("Forever Auction · envoyer à l'app", "Forever Auction · send to the app",
        "Forever Auction · an die App senden", "Forever Auction · enviar a la app",
        "Forever Auction · enviar para o app", "Forever Auction · invia all'app"))

    who = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    who:SetPoint("TOP", frame, "TOP", 0, -35)

    square = CreateFrame("Frame", nil, frame)
    square:SetPoint("TOP", frame, "TOP", 0, -58)
    square:SetSize(SIZE, SIZE)
    local white = square:CreateTexture(nil, "BACKGROUND")
    white:SetAllPoints()
    white:SetColorTexture(1, 1, 1, 1)

    summary = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summary:SetPoint("TOP", square, "BOTTOM", 0, -8)
    summary:SetWidth(SIZE)

    -- Le même code, lu sans l'app, ouvre la page qui dit où la trouver (/j).
    local where = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    where:SetPoint("BOTTOM", frame, "BOTTOM", 0, 12)
    where:SetWidth(SIZE)
    where:SetText(T("Pas encore l'app Forever Auction (Android) ? Visez ce code avec l'appareil photo du téléphone.",
        "Don't have the Forever Auction app (Android)? Aim at this code with the phone's camera.",
        "Noch keine Forever-Auction-App (Android)? Zielen Sie mit der Kamera des Telefons auf diesen Code.",
        "¿Aún no tienes la app Forever Auction (Android)? Apunta a este código con la cámara del teléfono.",
        "Ainda não tem o app Forever Auction (Android)? Aponte a câmera do telefone para este código.",
        "Non hai ancora l'app Forever Auction (Android)? Inquadra questo codice con la fotocamera del telefono."))

    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("BOTTOM", where, "TOP", 0, 8)
    hint:SetWidth(SIZE)
    -- L'icône est celle du bouton de l'app (lib/ui/game_steps.dart).
    hint:SetText(format(T("Dans l'app : Personnages ou Suivi > %s Importer du jeu, puis visez ce code.",
        "In the app: Characters or Planner > %s Import from the game, then aim at this code.",
        "In der App: Charaktere oder Planer > %s Aus dem Spiel laden, dann auf diesen Code zielen.",
        "En la app: Personajes o Plan > %s Importar del juego y apunta a este código.",
        "No app: Personagens ou Plano > %s Importar do jogo e aponte para este código.",
        "Nell'app: Personaggi o Piano > %s Importa dal gioco, poi inquadra questo codice."),
        Kit.Inline("phone", 16, Kit.GOLD)))

    ns.appLinkFrame, ns.appLinkName, ns.appLinkSummary, ns.appLinkHint = frame, who, summary, hint
    ns.appLinkWhere = where
end

function ns.ShowAppLink()
    if not frame then
        Build()
    end
    Draw()
    frame:Show()
end

-- Liste changée pendant que le code est à l'écran : redessiné.
ns.Listen("LIST_CHANGED", function()
    if frame and frame:IsShown() then
        Draw()
    end
end)
