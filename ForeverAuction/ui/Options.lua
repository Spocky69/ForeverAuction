-- Forever Auction : page d'options, dans les options du jeu (Échap >
-- Options > AddOns > Forever Auction), comme Auctionator ou EllesmereUI sur
-- Forever : une page à nous (Settings.RegisterCanvasLayoutCategory), aux
-- polices et cases du jeu. /fah options l'ouvre.
local _, ns = ...
local T = ns.T

local category      -- catégorie des options du jeu, une fois créée
local page          -- la page, pour les tests (ns.optionsPage)

-- Une case à cocher du jeu, son texte à droite et une explication dessous.
local function Checkbox(parent, anchor, key, label, help)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(26, 26)
    check:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -12)
    local text = check:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("LEFT", check, "RIGHT", 4, 1)
    text:SetText(label)
    check.label = text
    local note = check:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -4)
    note:SetWidth(560)
    note:SetJustifyH("LEFT")
    note:SetTextColor(0.7, 0.7, 0.7)
    note:SetText(help)
    check.note = note
    check:SetScript("OnClick", function(self)
        ns.SetOption(key, self:GetChecked())
    end)
    check.Refresh = function(self)
        self:SetChecked(ns.Option(key))
    end
    return check
end

local function Build()
    local frame = CreateFrame("Frame")
    frame:Hide()
    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Forever Auction")
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("ForeverAuction", "Version")
    local subtitle = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    subtitle:SetText(version and string.format("%s %s", T("Version", "Version", "Version", "Versión", "Versão", "Versione"), version)
        or "")
    local section = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    section:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 0, -20)
    section:SetText(T("Hôtel des ventes", "Auction house", "Auktionshaus", "Casa de subastas", "Casa de leilões",
        "Casa d'aste"))
    frame.autoScan = Checkbox(frame, section, "autoScan",
        T("Relevé complet automatique à l'ouverture de l'hôtel des ventes",
            "Automatic full scan when the auction house opens",
            "Automatischer vollständiger Scan beim Öffnen des Auktionshauses",
            "Escaneo completo automático al abrir la casa de subastas",
            "Varredura completa automática ao abrir a casa de leilões",
            "Scansione completa automatica all'apertura della casa d'aste"),
        T("Au plus un toutes les 15 minutes : le jeu n'en permet pas plus. Un relevé lancé par un autre addon compte aussi.",
            "At most one every 15 minutes: the game allows no more. A scan started by another addon counts too.",
            "Höchstens einer alle 15 Minuten: Das Spiel erlaubt nicht mehr. Ein von einem anderen Addon gestarteter Scan zählt auch.",
            "Como mucho uno cada 15 minutos: el juego no permite más. Un escaneo lanzado por otro addon también cuenta.",
            "No máximo uma a cada 15 minutos: o jogo não permite mais. Uma varredura iniciada por outro addon também conta.",
            "Al massimo una ogni 15 minuti: il gioco non ne permette di più. Conta anche una scansione avviata da un altro addon."))
    frame:SetScript("OnShow", function(self)
        self.autoScan:Refresh()
    end)
    return frame
end

ns.On("PLAYER_LOGIN", function()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then
        return
    end
    page = Build()
    category = Settings.RegisterCanvasLayoutCategory(page, "Forever Auction")
    Settings.RegisterAddOnCategory(category)
    ns.optionsPage = page
end)

-- /fah options : ouvre la page dans les options du jeu.
function ns.ShowOptions()
    if not (category and Settings.OpenToCategory) then
        return ns.Print(T("les options s'ouvrent par Échap > Options > AddOns.",
            "options open from Esc > Options > AddOns.", "Optionen öffnen über Esc > Optionen > AddOns.",
            "las opciones se abren desde Esc > Opciones > AddOns.", "as opções abrem por Esc > Opções > AddOns.",
            "le opzioni si aprono da Esc > Opzioni > AddOns."))
    end
    Settings.OpenToCategory(category:GetID())
end
