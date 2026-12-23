-- Forever Auction : fenêtre d'import de la liste de l'app (Suivi > Envoyer au
-- jeu), ouverte par /fah import ou l'icône d'import de la vue Liste. Trois
-- étapes, l'étape en cours en clair :
--   1. taper le code de l'app ;
--   2. Ctrl+C sur l'adresse foreverauction.web.app/addon#CODE, à ouvrir dans
--      le navigateur du PC (un addon ne peut pas l'ouvrir lui-même) : la page
--      lit le code et copie le texte. Un addon ne peut pas non plus copier à
--      la place du joueur (CopyToClipboard est réservé au code de Blizzard) :
--      l'adresse est déjà sélectionnée, et le repère à sa droite passe de
--      « Ctrl+C » à « Copiée ». Pas de bouton : il ne copierait rien ;
--   3. revenir coller le texte (Ctrl+V).
-- Le curseur passe d'un champ au suivant tout seul. Un texte copié ou reçu
-- par mail se colle directement, dans le champ du code ou dans le dernier.
-- Au pied, où trouver l'app : une aide de cette fenêtre, que le joueur ouvre
-- lui-même, sans réclame (règle 4 des addons, docs/PLAN_ADDON.md section 4).
local _, ns = ...
local T = ns.T

local format = string.format
local PAGE = "foreverauction.web.app/addon"
local APP_PAGE = "foreverauction.web.app"
-- Signes d'un code, comme le relais : sans 0, O, 1, I ni L.
local CODE_LENGTH, CODE_SIGNS = 6, "^[2-9A-HJKMNP-Z]+$"

local frame, code, address, mark, box, status, replace, merge
local steps = {}  -- { number, label } de chaque étape
local pending     -- plan lu, prêt à importer
local copied      -- Ctrl+C fait sur l'adresse

-- L'étape [current] en clair, les autres en gris.
local function SetStep(current)
    local Kit = ns.Kit
    ns.importStep = current
    for i, step in ipairs(steps) do
        step.number:SetTextColor(unpack(i == current and Kit.GOLD or Kit.DIM))
        step.label:SetTextColor(unpack(i == current and Kit.WHITE or Kit.DIM))
    end
    local ready = address.address ~= ""
    address:SetAlpha(ready and 1 or 0.4)
    if current == 2 then
        copied = false
    end
    if not ready then
        mark:SetText("")
    elseif copied then
        mark:SetText(Kit.Inline("check", 16, Kit.GREEN) .. " " .. ns.GREEN
            .. T("Copiée", "Copied", "Kopiert", "Copiada", "Copiado", "Copiato") .. "|r")
    else
        mark:SetText(T("Ctrl+C", "Ctrl+C", "Strg+C", "Ctrl+C", "Ctrl+C", "Ctrl+C"))
    end
end

local function Preview(text)
    pending = nil
    replace:Disable()
    merge:Disable()
    if strtrim(text or "") == "" then
        status:SetText(ns.GREY .. T("Texte copié dans l'app ou reçu par mail ? Collez-le directement en 3.",
            "Text copied in the app or received by email? Paste it directly in 3.",
            "Text in der App kopiert oder per E-Mail erhalten? Fügen Sie ihn direkt bei 3 ein.",
            "¿Texto copiado en la app o recibido por correo? Pégalo directamente en 3.",
            "Texto copiado no app ou recebido por e-mail? Cole direto em 3.",
            "Testo copiato nell'app o ricevuto per e-mail? Incollalo direttamente in 3.") .. "|r")
        return
    end
    local plan, problem = ns.ParseTransfer(text)
    problem = problem or ns.TransferProblem(plan)
    if problem then
        status:SetText(ns.RED .. problem .. "|r")
        return
    end
    pending = plan
    status:SetText(ns.PlanSummary(plan))
    replace:Enable()
    merge:Enable()
end

-- Le code tapé (minuscules, tiret et espaces acceptés) donne l'adresse, tout
-- de suite sélectionnée : il ne reste que Ctrl+C.
local function ReadCode(text)
    if text:find("FA1/", 1, true) then
        -- Le texte lui-même, collé dans le premier champ.
        code:SetText("")
        address:SetAddress("")
        box:SetText(text)
        Preview(text)
        box:SetFocus()
        return
    end
    local typed = text:upper():gsub("[%s%-]", "")
    local wrong = #typed > CODE_LENGTH or (typed ~= "" and not typed:find(CODE_SIGNS))
    local ready = not wrong and #typed == CODE_LENGTH
    copied = false
    address:SetAddress(ready and (PAGE .. "#" .. typed) or "")
    Preview("")
    if wrong then
        status:SetText(ns.RED .. T("Un code a 6 signes, sans 0, O, 1, I ni L.",
            "A code has 6 signs, without 0, O, 1, I or L.",
            "Ein Code hat 6 Zeichen, ohne 0, O, 1, I und L.",
            "Un código tiene 6 signos, sin 0, O, 1, I ni L.",
            "Um código tem 6 sinais, sem 0, O, 1, I nem L.",
            "Un codice ha 6 segni, senza 0, O, 1, I né L.") .. "|r")
    end
    if ready then
        address:SetFocus()
    else
        SetStep(1)
    end
end

local function SayCopied()
    status:SetText(ns.GREEN .. T("Adresse copiée : collez-la dans votre navigateur.",
        "Address copied: paste it in your browser.",
        "Adresse kopiert: Fügen Sie sie in Ihren Browser ein.",
        "Dirección copiada: pégala en tu navegador.",
        "Endereço copiado: cole-o no seu navegador.",
        "Indirizzo copiato: incollalo nel browser.") .. "|r")
end

-- L'adresse au code copiée : le curseur attend déjà le texte.
local function CodeAddressCopied()
    SayCopied()
    copied = true
    box:SetFocus()
end

local function Apply(mode)
    if not pending then
        return
    end
    ns.List.Import(pending, mode)
    ns.Print(format("%s %s.", T("Liste importée :", "List imported:", "Liste importiert:", "Lista importada:",
        "Lista importada:", "Lista importata:"), ns.PlanSummary(pending)))
    pending = nil
    frame:Hide()
end

local function Button(label, x, tip, onClick)
    local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    button:SetSize(130, 22)
    button:SetPoint("BOTTOM", frame, "BOTTOM", x, 54)
    button:SetText(label)
    button:SetScript("OnClick", onClick)
    button:SetScript("OnEnter", function(self) ns.Kit.ShowTip(self, tip) end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return button
end

-- Une étape : son numéro, sa consigne et son champ [field], sous [above].
local function Step(number, above, gap, text, field)
    local digit = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    local label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    if above then
        label:SetPoint("TOPLEFT", above, "BOTTOMLEFT", -6, -gap)
    else
        label:SetPoint("TOPLEFT", frame, "TOPLEFT", 48, -gap)
    end
    label:SetWidth(410)
    label:SetJustifyH("LEFT")
    label:SetText(text)
    digit:SetPoint("TOPRIGHT", label, "TOPLEFT", -12, 2)
    digit:SetText(tostring(number))
    steps[number] = { number = digit, label = label }

    field:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 6, -6)
    field:SetScript("OnEscapePressed", function() frame:Hide() end)
    -- L'étape en clair suit le curseur.
    field:SetScript("OnEditFocusGained", function(self)
        SetStep(number)
        self:HighlightText()
    end)
end

local function Field(width)
    local field = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    field:SetSize(width, 24)
    field:SetAutoFocus(false)
    -- Assez long pour qu'un texte de l'app arrive entier.
    field:SetMaxLetters(20000)
    return field
end

local function Build()
    frame = CreateFrame("Frame", "ForeverAuctionImport", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(480, 372)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    -- Échap ferme la fenêtre, comme celles du jeu.
    tinsert(UISpecialFrames, "ForeverAuctionImport")

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", frame, "TOP", 0, -5)
    title:SetText(T("Forever Auction · importer depuis l'app", "Forever Auction · import from the app",
        "Forever Auction · aus der App importieren", "Forever Auction · importar desde la app",
        "Forever Auction · importar do app", "Forever Auction · importa dall'app"))

    -- L'icône est celle du bouton de l'app (lib/ui/game_steps.dart).
    code = Field(120)
    Step(1, nil, 36, format(T("Tapez le code de l'app (Suivi > %s Envoyer au jeu > Obtenir un code) :",
        "Type the app's code (Planner > %s Send to the game > Get a code):",
        "Geben Sie den Code der App ein (Planer > %s Ans Spiel senden > Code anfordern):",
        "Escribe el código de la app (Plan > %s Enviar al juego > Obtener un código):",
        "Digite o código do app (Plano > %s Enviar para o jogo > Obter um código):",
        "Scrivi il codice dell'app (Piano > %s Invia al gioco > Ottieni un codice):"),
        ns.Kit.Inline("import", 16, ns.Kit.GOLD)), code)
    code:SetFontObject("GameFontNormalLarge")
    code:SetJustifyH("CENTER")
    code:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            ReadCode(self:GetText())
        end
    end)

    address = ns.Kit.CopyField(frame, 300, CodeAddressCopied)
    Step(2, code, 14, T("Au clavier, Ctrl+C, puis collez l'adresse dans votre navigateur :",
        "On your keyboard, Ctrl+C, then paste the address in your browser:",
        "Auf der Tastatur Strg+C, dann die Adresse in den Browser einfügen:",
        "En el teclado, Ctrl+C, y pega la dirección en tu navegador:",
        "No teclado, Ctrl+C, e cole o endereço no seu navegador:",
        "Sulla tastiera, Ctrl+C, poi incolla l'indirizzo nel browser:"), address)
    address:SetScript("OnEditFocusGained", function(self)
        if self.address == "" then
            code:SetFocus()  -- pas encore de code : c'est lui qu'il faut taper
            return
        end
        SetStep(2)
        self:HighlightText()
    end)
    mark = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    mark:SetPoint("LEFT", address, "RIGHT", 12, 0)

    box = Field(400)
    Step(3, address, 14, T("La page copie votre liste : revenez ici et faites Ctrl+V :",
        "The page copies your list: come back here and press Ctrl+V:",
        "Die Seite kopiert Ihre Liste: Kommen Sie hierher zurück und drücken Sie Strg+V:",
        "La página copia tu lista: vuelve aquí y pulsa Ctrl+V:",
        "A página copia sua lista: volte aqui e pressione Ctrl+V:",
        "La pagina copia la tua lista: torna qui e premi Ctrl+V:"), box)
    box:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            Preview(self:GetText())
        end
    end)
    box:SetScript("OnEnterPressed", function() Apply("replace") end)

    status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, -12)
    status:SetWidth(410)
    status:SetJustifyH("LEFT")

    replace = Button(T("Remplacer", "Replace", "Ersetzen", "Reemplazar", "Substituir", "Sostituisci"), -70,
        T("Refait la liste des personnages reçus, ajouts en jeu compris. Les ajouts en jeu des autres personnages restent.",
            "Redoes the list of the characters received, in-game additions included. In-game additions of other characters stay.",
            "Erstellt die Liste der empfangenen Charaktere neu, auch im Spiel Hinzugefügtes. Im Spiel Hinzugefügtes anderer Charaktere bleibt.",
            "Rehace la lista de los personajes recibidos, incluido lo añadido en el juego. Lo añadido en el juego de otros personajes se queda.",
            "Refaz a lista dos personagens recebidos, incluindo o que foi adicionado no jogo. O que foi adicionado no jogo para outros personagens fica.",
            "Rifà la lista dei personaggi ricevuti, comprese le aggiunte fatte in gioco. Le aggiunte in gioco degli altri personaggi restano."),
        function() Apply("replace") end)
    merge = Button(T("Fusionner", "Merge", "Zusammenführen", "Combinar", "Mesclar", "Unisci"), 70,
        T("Garde toute la liste du jeu, ajoute ce qui manque et met à jour les quantités.",
            "Keeps the whole in-game list, adds what is missing and updates quantities.",
            "Behält die ganze Liste im Spiel, ergänzt Fehlendes und aktualisiert die Mengen.",
            "Conserva toda la lista del juego, añade lo que falta y actualiza las cantidades.",
            "Mantém toda a lista do jogo, adiciona o que falta e atualiza as quantidades.",
            "Mantiene tutta la lista del gioco, aggiunge ciò che manca e aggiorna le quantità."),
        function() Apply("merge") end)

    -- Au pied : où trouver l'app.
    local line = frame:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 0.82, 0, 0.25)
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 16, 44)
    line:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -16, 44)
    local where = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    where:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 20, 20)
    where:SetText(T("Pas encore l'app Forever Auction (Android) ?", "Don't have the Forever Auction app (Android)?",
        "Noch keine Forever-Auction-App (Android)?", "¿Aún no tienes la app Forever Auction (Android)?",
        "Ainda não tem o app Forever Auction (Android)?", "Non hai ancora l'app Forever Auction (Android)?"))
    local app = ns.Kit.CopyField(frame, 160, SayCopied)
    app:SetPoint("LEFT", where, "RIGHT", 14, 0)
    app:SetScript("OnEscapePressed", function() frame:Hide() end)
    app:SetAddress(APP_PAGE)

    ns.importAppAddress = app
    ns.importFrame, ns.importCode, ns.importAddress, ns.importMark = frame, code, address, mark
    ns.importBox, ns.importStatus = box, status
    ns.importButtons = { replace = replace, merge = merge }
end

function ns.ShowImport()
    if not frame then
        Build()
    end
    code:SetText("")
    address:SetAddress("")
    box:SetText("")
    Preview("")
    SetStep(1)
    frame:Show()
    code:SetFocus()
end
