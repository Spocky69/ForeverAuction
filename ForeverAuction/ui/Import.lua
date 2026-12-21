-- Forever Auction : fenêtre d'import du texte copié dans l'app
-- (Suivi > Envoyer vers l'addon), ouverte par /fah import ou l'icône
-- d'import de la vue Liste. Le plus simple : l'app donne un code, que l'on
-- tape sur la page foreverauction.web.app/addon du PC, qui copie le texte ;
-- le jeu ne sait pas ouvrir un navigateur, l'adresse est dans un champ où on
-- la copie avec Ctrl+C.
local _, ns = ...
local T = ns.T

local format = string.format
local PAGE = "foreverauction.web.app/addon"
local frame, box, status, replace, merge, address
local pending  -- plan lu, prêt à importer

local function Preview(text)
    pending = nil
    replace:Disable()
    merge:Disable()
    if strtrim(text or "") == "" then
        status:SetText(T("Collez ici le texte copié dans l'app (Suivi > Envoyer vers l'addon) avec Ctrl+V.",
            "Paste here the text copied in the app (Planner > Send to the addon) with Ctrl+V.",
            "Fügen Sie hier den in der App kopierten Text ein (Planer > An das Addon senden), mit Strg+V.",
            "Pega aquí el texto copiado en la app (Plan > Enviar al addon) con Ctrl+V.",
            "Cole aqui o texto copiado no app (Plano > Enviar para o addon) com Ctrl+V.",
            "Incolla qui il testo copiato nell'app (Piano > Invia all'addon) con Ctrl+V."))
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

local function Button(label, x, onClick)
    local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    button:SetSize(130, 22)
    button:SetPoint("BOTTOM", frame, "BOTTOM", x, 14)
    button:SetText(label)
    button:SetScript("OnClick", onClick)
    return button
end

local function Build()
    frame = CreateFrame("Frame", "ForeverAuctionImport", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(480, 250)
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

    box = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    box:SetSize(430, 24)
    box:SetPoint("TOP", frame, "TOP", 0, -44)
    box:SetAutoFocus(true)
    box:SetMaxLetters(20000)
    box:SetScript("OnTextChanged", function(self) Preview(self:GetText()) end)
    box:SetScript("OnEscapePressed", function() frame:Hide() end)
    box:SetScript("OnEnterPressed", function() Apply("replace") end)

    status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("TOP", box, "BOTTOM", 0, -12)
    status:SetWidth(430)
    status:SetJustifyH("LEFT")

    -- L'adresse de la page, à copier (Ctrl+C) : le champ revient toujours à elle.
    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 26, 72)
    hint:SetWidth(430)
    hint:SetJustifyH("LEFT")
    hint:SetText(T("Un code de l'app ? Tapez-le sur cette page, depuis votre PC (Ctrl+C pour copier l'adresse) :",
        "A code from the app? Type it on this page, from your PC (Ctrl+C to copy the address):",
        "Ein Code aus der App? Geben Sie ihn auf dieser Seite am PC ein (Strg+C kopiert die Adresse):",
        "¿Un código de la app? Escríbelo en esta página desde tu PC (Ctrl+C para copiar la dirección):",
        "Um código do app? Digite-o nesta página, no seu PC (Ctrl+C para copiar o endereço):",
        "Un codice dell'app? Scrivilo su questa pagina dal tuo PC (Ctrl+C per copiare l'indirizzo):"))
    address = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    address:SetSize(300, 22)
    address:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 32, 44)
    address:SetAutoFocus(false)
    address:SetText(PAGE)
    address:SetScript("OnTextChanged", function(self, userInput)
        if userInput and self:GetText() ~= PAGE then
            self:SetText(PAGE)
            self:HighlightText()
        end
    end)
    address:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    address:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    replace = Button(T("Remplacer", "Replace", "Ersetzen", "Reemplazar", "Substituir", "Sostituisci"), -70,
        function() Apply("replace") end)
    merge = Button(T("Fusionner", "Merge", "Zusammenführen", "Combinar", "Mesclar", "Unisci"), 70,
        function() Apply("merge") end)

    ns.importFrame, ns.importBox, ns.importStatus, ns.importAddress = frame, box, status, address
    ns.importButtons = { replace = replace, merge = merge }
end

function ns.ShowImport()
    if not frame then
        Build()
    end
    box:SetText("")
    Preview("")
    frame:Show()
    box:SetFocus()
end
