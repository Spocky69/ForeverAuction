-- Forever Auction : page d'options, dans les options du jeu (Échap >
-- Options > AddOns > Forever Auction), comme Auctionator ou EllesmereUI sur
-- Forever : une page à nous (Settings.RegisterCanvasLayoutCategory), aux
-- polices, cases et infobulles du jeu. /fah options l'ouvre.
local _, ns = ...
local T = ns.T

local category      -- catégorie des options du jeu, une fois créée
local page          -- la page, pour les tests (ns.optionsPage)

-- Une case à cocher du jeu, son texte à droite et, s'il y en a une, une
-- explication dessous. spec : anchor, x, y (sous anchor), key (l'option),
-- label, help, inverted (cochée = option à faux : une case cochée d'office,
-- gardée comme « hideTooltip » absent), onChange.
local function Checkbox(parent, spec)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(26, 26)
    check:SetPoint("TOPLEFT", spec.anchor, "BOTTOMLEFT", spec.x or 0, spec.y or -12)
    local text = check:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("LEFT", check, "RIGHT", 4, 1)
    text:SetText(spec.label)
    check.label = text
    if spec.help then
        local note = check:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        note:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -4)
        note:SetWidth(560)
        note:SetJustifyH("LEFT")
        note:SetTextColor(0.7, 0.7, 0.7)
        note:SetText(spec.help)
        check.note = note
    end
    local inverted = spec.inverted or false
    check:SetScript("OnClick", function(self)
        ns.SetOption(spec.key, (self:GetChecked() and true or false) ~= inverted)
        if spec.onChange then
            spec.onChange()
        end
    end)
    check.Refresh = function(self)
        self:SetChecked(ns.Option(spec.key) ~= inverted)
    end
    return check
end

-- Aperçu : la ligne d'une pile de 20 Étoffes de soie, telle que l'infobulle
-- la montrerait avec les cases du moment (mêmes calculs, ns.TooltipLine).
local SAMPLE_ITEM, SAMPLE_COUNT, SAMPLE_MERCHANT = 4306, 20, 38
local SAMPLE = { price = 190, quantity = 1684, usual = 179, age = 2 * 3600 }

local function SampleName()
    local name = ns.ItemInfo(SAMPLE_ITEM)
    return type(name) == "string" and name
        or T("Étoffe de soie", "Silk Cloth", "Seidenstoff", "Paño de seda", "Tecido de Seda", "Stoffa di seta")
end

local function UpdatePreview(frame)
    local shown = not ns.Option("hideTooltip")
    for _, check in ipairs(frame.parts) do
        check:SetEnabled(shown)
        check.label:SetTextColor(shown and 1 or 0.5, shown and 1 or 0.5, shown and 1 or 0.5)
    end
    local tip = frame.preview
    if not shown then
        tip:Hide()
        frame.previewEmpty:SetText(T("(aucune ligne dans l'infobulle)", "(no line in tooltips)", "(keine Zeile im Tooltip)",
            "(ninguna línea en la descripción)", "(nenhuma linha na descrição)", "(nessuna riga nella descrizione)"))
        frame.previewText = nil
        return
    end
    frame.previewEmpty:SetText("")
    local info = { price = SAMPLE.price, quantity = SAMPLE.quantity, usual = SAMPLE.usual, at = time() - SAMPLE.age }
    local left, right = ns.TooltipLine(info, SAMPLE_COUNT, nil, SAMPLE_MERCHANT)
    frame.previewText = left .. " | " .. right
    local color = ns.TOOLTIP_LABEL_COLOR
    tip:SetOwner(frame, "ANCHOR_NONE")
    tip:ClearAllPoints()
    tip:SetPoint("TOPLEFT", frame.previewBox, "TOPLEFT", 0, 0)
    tip:AddLine(SampleName(), 1, 1, 1)
    tip:AddDoubleLine(left, right, color[1], color[2], color[3], 1, 1, 1)
    tip:Show()
end

local function Build()
    local frame = CreateFrame("Frame")
    frame:Hide()
    local function Changed()
        UpdatePreview(frame)
    end
    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Forever Auction")
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("ForeverAuction", "Version")
    local subtitle = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    subtitle:SetText(version and string.format("%s %s", T("Version", "Version", "Version", "Versión", "Versão", "Versione"), version)
        or "")

    -- Infobulle des objets : la ligne, puis ce qu'elle montre, et son aperçu.
    local tooltip = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    tooltip:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 0, -20)
    tooltip:SetText(T("Infobulle des objets", "Item tooltip", "Gegenstands-Tooltip", "Descripción de los objetos",
        "Descrição dos itens", "Descrizione degli oggetti"))
    frame.tooltipPrice = Checkbox(frame, { anchor = tooltip, key = "hideTooltip", inverted = true, onChange = Changed,
        label = T("Prix dans l'infobulle des objets", "Price in item tooltips", "Preis im Tooltip der Gegenstände",
            "Precio en la descripción de los objetos", "Preço na descrição dos itens", "Prezzo nella descrizione degli oggetti"),
        help = T("Une ligne de Forever Auction : le prix de la pile et, au choix, ce qui suit. Décochée, l'infobulle n'en a plus.",
            "One Forever Auction line: the price of the stack and, as you choose, what follows. Unticked, tooltips no longer show it.",
            "Eine Zeile von Forever Auction: der Preis des Stapels und, nach Wahl, das Folgende. Abgewählt zeigt der Tooltip sie nicht mehr.",
            "Una línea de Forever Auction: el precio del montón y, a tu elección, lo que sigue. Desmarcada, la descripción ya no la muestra.",
            "Uma linha do Forever Auction: o preço da pilha e, à sua escolha, o que segue. Desmarcada, a descrição não a mostra mais.",
            "Una riga di Forever Auction: il prezzo della pila e, a scelta, ciò che segue. Deselezionata, la descrizione non la mostra più.") })
    local parts = {
        { "hideQuantity", T("Nombre en vente", "Number listed", "Anzahl im Angebot", "Cantidad en venta", "Quantidade à venda",
            "Quantità in vendita") },
        { "hideAge", T("Date du relevé (il y a 2 h)", "Scan date (2 h ago)", "Datum des Scans (vor 2 Std.)",
            "Fecha del escaneo (hace 2 h)", "Data da varredura (há 2 h)", "Data della scansione (2 h fa)") },
        { "hideChange", T("Évolution sur 7 jours", "Change over 7 days", "Entwicklung über 7 Tage", "Evolución en 7 días",
            "Variação em 7 dias", "Andamento su 7 giorni") },
        { "hideGain", T("Gain ou perte à la vente (commission déduite, face au marchand)",
            "Gain or loss when selling (cut deducted, against the merchant)",
            "Gewinn oder Verlust beim Verkauf (abzüglich Gebühr, gegenüber dem Händler)",
            "Ganancia o pérdida al vender (descontada la comisión, frente al mercader)",
            "Ganho ou perda ao vender (descontada a comissão, frente ao mercador)",
            "Guadagno o perdita alla vendita (tolta la commissione, rispetto al mercante)") },
    }
    frame.parts = {}
    local anchor, x, y = frame.tooltipPrice, 24, -30
    for _, part in ipairs(parts) do
        local check = Checkbox(frame, { anchor = anchor, x = x, y = y, key = part[1], label = part[2], inverted = true,
            onChange = Changed })
        frame.parts[#frame.parts + 1] = check
        frame[part[1]] = check
        anchor, x, y = check, 0, -2
    end
    local previewLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    previewLabel:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -10)
    previewLabel:SetText(T("Aperçu", "Preview", "Vorschau", "Vista previa", "Prévia", "Anteprima"))
    frame.previewBox = CreateFrame("Frame", nil, frame)
    frame.previewBox:SetSize(560, 48)
    frame.previewBox:SetPoint("TOPLEFT", previewLabel, "BOTTOMLEFT", 0, -6)
    frame.previewEmpty = frame.previewBox:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    frame.previewEmpty:SetPoint("TOPLEFT")
    frame.preview = CreateFrame("GameTooltip", "ForeverAuctionOptionsPreview", frame, "GameTooltipTemplate")

    -- Hôtel des ventes.
    local section = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    section:SetPoint("TOPLEFT", frame.previewBox, "BOTTOMLEFT", -24, -16)
    section:SetText(T("Hôtel des ventes", "Auction house", "Auktionshaus", "Casa de subastas", "Casa de leilões",
        "Casa d'aste"))
    frame.autoScan = Checkbox(frame, { anchor = section, key = "autoScan",
        label = T("Relevé complet automatique à l'ouverture de l'hôtel des ventes",
            "Automatic full scan when the auction house opens",
            "Automatischer vollständiger Scan beim Öffnen des Auktionshauses",
            "Escaneo completo automático al abrir la casa de subastas",
            "Varredura completa automática ao abrir a casa de leilões",
            "Scansione completa automatica all'apertura della casa d'aste"),
        help = T("Au plus un toutes les 15 minutes : le jeu n'en permet pas plus. Un relevé lancé par un autre addon compte aussi.",
            "At most one every 15 minutes: the game allows no more. A scan started by another addon counts too.",
            "Höchstens einer alle 15 Minuten: Das Spiel erlaubt nicht mehr. Ein von einem anderen Addon gestarteter Scan zählt auch.",
            "Como mucho uno cada 15 minutos: el juego no permite más. Un escaneo lanzado por otro addon también cuenta.",
            "No máximo uma a cada 15 minutos: o jogo não permite mais. Uma varredura iniciada por outro addon também conta.",
            "Al massimo una ogni 15 minuti: il gioco non ne permette di più. Conta anche una scansione avviata da un altro addon.") })

    frame:SetScript("OnShow", function(self)
        self.tooltipPrice:Refresh()
        for _, check in ipairs(self.parts) do
            check:Refresh()
        end
        self.autoScan:Refresh()
        UpdatePreview(self)
    end)
    -- L'aperçu est une infobulle (au-dessus de tout) : il part avec la page.
    frame:SetScript("OnHide", function(self)
        self.preview:Hide()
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
