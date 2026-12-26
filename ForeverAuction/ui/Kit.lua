-- Forever Auction : briques d'interface partagées par les vues.
--
-- Une vue décrit ses lignes par des tables (testées hors du jeu) ; Kit les
-- dessine. Une ligne tient en une rangée, de gauche à droite : flèche de pli,
-- icône, texte, petite icône d'état, quantité, montant, actions en icônes
-- (étoile, poubelle…). Ce qui demande une phrase va dans l'infobulle.
--
-- Champs d'une ligne :
--   indent (0, 1, 2)      retrait
--   fold (true / false)   flèche de pli, ouverte ou repliée ; nil : pas de flèche
--   onFold                clic sur la flèche seule, quand la ligne fait autre chose
--   check (true / false)  case à cocher, au clic onCheck() ; nil : pas de case
--   item                  objet : son icône, et son infobulle au survol avec Maj
--   icon, iconColor       icône de l'atlas (ns.ICONS) à la place de celle d'un objet
--   texture               texture du jeu à la place de l'icône (l'alerte des dialogues)
--   text                  texte (avec ses couleurs)
--   tag, tagColor         petite icône juste avant la quantité (acheter, vendre…)
--   count, amount         quantité, montant (textes)
--   actions               { { icon, color, tip, onClick } }, de droite à gauche
--   onClick, tooltip      clic sur la ligne ; lignes en plus dans l'infobulle
--   secure, onSecureClick action du jeu d'un bouton sûr posé sur la ligne au
--                         survol, hors combat (Kit.SecureOver) ; après son clic
--                         (en combat, la ligne garde son onClick)
local _, ns = ...

local format = string.format

local Kit = {}
ns.Kit = Kit

local ARROW = "Interface\\ChatFrame\\ChatFrameExpandArrow"
local HIGHLIGHT = "Interface\\QuestFrame\\UI-QuestTitleHighlight"

Kit.ROW_HEIGHT = 18
local ACTION = 16          -- taille d'une icône d'action
local ACTIONS_WIDTH = 2 * (ACTION + 2)
local AMOUNT_RIGHT = -(ACTIONS_WIDTH + 4)
-- Un montant avec ses pièces (« 12 po 34 pa 56 pc » en icônes) prend jusqu'à 90 px.
local COUNT_RIGHT = AMOUNT_RIGHT - 96
-- Bords droits des colonnes quantité et montant, depuis le bord droit d'une ligne (titres de colonnes).
Kit.COUNT_RIGHT, Kit.AMOUNT_RIGHT = COUNT_RIGHT, AMOUNT_RIGHT

-- Teintes des icônes (r, g, b).
Kit.WHITE = { 1, 1, 1 }
Kit.GOLD = { 1, 0.82, 0 }
Kit.DIM = { 0.55, 0.55, 0.55 }
Kit.GREEN = { 0.25, 1, 0.25 }
Kit.RED = { 1, 0.38, 0.38 }

-- Pose l'icône [name] de l'atlas sur [texture], teinte [color] (blanc par défaut).
function Kit.SetIcon(texture, name, color)
    local coords = ns.ICONS[name]
    texture:SetTexture(ns.ICON_FILE)
    texture:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    color = color or Kit.WHITE
    texture:SetVertexColor(color[1], color[2], color[3])
    texture.icon, texture.color = name, color
end

-- L'icône [name] dans un texte (|T...|t), de [size] pixels, teinte [color].
function Kit.Inline(name, size, color)
    local c = ns.ICONS[name]
    color = color or Kit.WHITE
    return format("|T%s:%d:%d:0:0:256:128:%d:%d:%d:%d:%d:%d:%d|t", ns.ICON_FILE, size, size, c[1] * 256, c[2] * 256,
        c[3] * 128, c[4] * 128, color[1] * 255, color[2] * 255, color[3] * 255)
end

-- [anchor] : côté de l'infobulle (à droite d'office ; à gauche près du bord droit de l'écran).
local function ShowTip(owner, text, anchor)
    if not text then
        return
    end
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    GameTooltip:SetText(text, 1, 1, 1, 1, true)
    GameTooltip:Show()
end
Kit.ShowTip = ShowTip

-- Les détails d'un objet survolé ne se montrent que Maj enfoncée (demandé le
-- 26 décembre 2026 : l'infobulle du jeu couvrait la fenêtre d'à côté), dès
-- qu'on l'enfonce et jusqu'à ce qu'on la relâche. Full(owner) remplit et
-- montre l'infobulle ; brief(owner), en option, la courte sans Maj.
local hover   -- { owner, full, brief } sous la souris

local function ShowHover()
    if IsShiftKeyDown and IsShiftKeyDown() then
        hover.full(hover.owner)
    elseif hover.brief then
        hover.brief(hover.owner)
    else
        GameTooltip:Hide()
    end
end

function Kit.HoverItem(owner, full, brief)
    hover = { owner = owner, full = full, brief = brief }
    ShowHover()
end

local function HideTip()
    hover = nil
    GameTooltip:Hide()
end
Kit.HideTip = HideTip

ns.On("MODIFIER_STATE_CHANGED", function(key)
    if hover and (key == "LSHIFT" or key == "RSHIFT") then
        ShowHover()
    end
end)

-- Bouton-icône (étoile, poubelle…) : son infobulle dit ce qu'il fait.
function Kit.IconButton(parent, size)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(size, size)
    button.texture = button:CreateTexture(nil, "ARTWORK")
    button.texture:SetAllPoints()
    button:SetScript("OnEnter", function(self)
        self.texture:SetVertexColor(1, 1, 1)
        ShowTip(self, self.tip)
    end)
    button:SetScript("OnLeave", function(self)
        local color = self.texture.color or Kit.WHITE
        self.texture:SetVertexColor(color[1], color[2], color[3])
        HideTip()
    end)
    button:SetScript("OnClick", function(self)
        if self.onClick then
            self.onClick()
        end
    end)
    return button
end

-- Donne au bouton [button] l'action { icon, color, tip, onClick }.
function Kit.SetAction(button, action)
    Kit.SetIcon(button.texture, action.icon, action.color)
    button.tip, button.onClick = action.tip, action.onClick
    button:Show()
end

-- ---------------------------------------------------------------------------
-- Lignes

local function RowClick(row)
    local entry = row.entry
    if entry and entry.onClick then
        entry.onClick()
    end
end

-- Clic sur la flèche d'une ligne qui a son propre clic : seulement plier.
local function FoldClick(button)
    local entry = button.row.entry
    if entry and entry.onFold then
        entry.onFold()
    end
end

local function RowItemTip(row)
    local entry = row.entry
    if not (entry and entry.item) then
        return GameTooltip:Hide()
    end
    GameTooltip:SetOwner(row, "ANCHOR_LEFT")
    GameTooltip:SetItemByID(entry.item)
    if entry.tooltip then
        entry.tooltip(GameTooltip)
    end
    GameTooltip:Show()
end

local function RowEnter(row)
    local entry = row.entry
    if not entry then
        return
    end
    -- Une ligne qui ouvre une fenêtre du jeu : le bouton sûr se pose sur elle.
    if entry.secure and Kit.SecureOver(row, entry.secure, entry.tip, entry.onSecureClick) then
        return
    end
    if entry.item then
        Kit.HoverItem(row, RowItemTip)
    elseif entry.tip then
        ShowTip(row, entry.tip)
    end
end

local function NewRow(parent, width)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(width, Kit.ROW_HEIGHT)
    row:SetHighlightTexture(HIGHLIGHT, "ADD")
    row.arrow = row:CreateTexture(nil, "ARTWORK")
    row.arrow:SetSize(12, 12)
    row.arrow:SetTexture(ARROW)
    row.toggle = CreateFrame("Button", nil, row)
    row.toggle.row = row
    row.toggle:SetSize(16, Kit.ROW_HEIGHT)
    row.toggle:SetHighlightTexture(HIGHLIGHT, "ADD")
    row.toggle:SetScript("OnClick", FoldClick)
    row.toggle:Hide()
    row.box = Kit.IconButton(row, 14)
    row.box:Hide()
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)
    row.tag = row:CreateTexture(nil, "ARTWORK")
    row.tag:SetSize(12, 12)
    row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.count:SetPoint("RIGHT", row, "RIGHT", COUNT_RIGHT, 0)
    row.amount = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.amount:SetPoint("RIGHT", row, "RIGHT", AMOUNT_RIGHT, 0)
    row.actions = {}
    for i = 1, 2 do
        local button = Kit.IconButton(row, ACTION)
        button:SetPoint("RIGHT", row, "RIGHT", -(i - 1) * (ACTION + 2), 0)
        row.actions[i] = button
    end
    row:SetScript("OnClick", RowClick)
    row:SetScript("OnEnter", RowEnter)
    row:SetScript("OnLeave", HideTip)
    return row
end

local function FillRow(row, entry)
    row.entry = entry
    local x = (entry.indent or 0) * 12
    local left = row
    local leftPoint = "LEFT"
    if entry.fold ~= nil then
        row.arrow:ClearAllPoints()
        row.arrow:SetPoint("LEFT", row, "LEFT", x, 0)
        -- Flèche à gauche : vers l'intérieur repliée, vers le bas dépliée.
        row.arrow:SetRotation(entry.fold and -math.pi / 2 or 0)
        row.arrow:Show()
        row.toggle:ClearAllPoints()
        row.toggle:SetPoint("CENTER", row.arrow, "CENTER", 0, 0)
        row.toggle:SetShown(entry.onFold ~= nil)
        left, leftPoint, x = row.arrow, "RIGHT", 2
    else
        row.arrow:Hide()
        row.toggle:Hide()
    end
    if entry.check ~= nil then
        row.box:ClearAllPoints()
        row.box:SetPoint("LEFT", left, leftPoint, x, 0)
        Kit.SetAction(row.box, { icon = entry.check and "box_on" or "box_off",
            color = entry.check and Kit.GOLD or Kit.DIM, tip = entry.checkTip, onClick = entry.onCheck })
        left, leftPoint, x = row.box, "RIGHT", 4
    else
        row.box.onClick = nil
        row.box:Hide()
    end
    row.icon:ClearAllPoints()
    if entry.item or entry.icon or entry.texture then
        row.icon:SetPoint("LEFT", left, leftPoint, x, 0)
        if entry.item or entry.texture then
            -- Icône d'objet, ou texture du jeu (l'alerte des fenêtres de dialogue…).
            row.icon:SetTexCoord(0, 1, 0, 1)
            row.icon:SetVertexColor(1, 1, 1)
            row.icon:SetTexture(entry.texture
                or C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(entry.item) or nil)
            row.icon.icon = nil
        else
            Kit.SetIcon(row.icon, entry.icon, entry.iconColor)
        end
        row.icon:Show()
        left, leftPoint, x = row.icon, "RIGHT", 4
    else
        row.icon:Hide()
    end
    row.text:ClearAllPoints()
    row.text:SetPoint("LEFT", left, leftPoint, x, 0)
    -- Le texte va jusqu'à la première colonne remplie à sa droite : sans
    -- quantité ni montant (un menu), il prend toute la largeur.
    if entry.tag then
        Kit.SetIcon(row.tag, entry.tag, entry.tagColor)
        row.tag:ClearAllPoints()
        row.tag:SetPoint("RIGHT", row.count, "LEFT", -2, 0)
        row.tag:Show()
        row.text:SetPoint("RIGHT", row.tag, "LEFT", -4, 0)
    else
        row.tag:Hide()
        row.tag.icon = nil
        if entry.count and entry.count ~= "" then
            row.text:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
        elseif entry.amount and entry.amount ~= "" then
            row.text:SetPoint("RIGHT", row.amount, "LEFT", -6, 0)
        else
            local actions = entry.actions and #entry.actions or 0
            row.text:SetPoint("RIGHT", row, "RIGHT", actions > 0 and -(actions * (ACTION + 2) + 4) or 0, 0)
        end
    end
    row.text:SetText(entry.text or "")
    row.count:SetText(entry.count or "")
    row.amount:SetText(entry.amount or "")
    for i, button in ipairs(row.actions) do
        local action = entry.actions and entry.actions[i]
        if action then
            Kit.SetAction(button, action)
        else
            button.onClick = nil
            button:Hide()
        end
    end
end

-- Liste défilante de [count] lignes réutilisées, à la molette et par une
-- barre de défilement à droite (visible quand tout ne tient pas). La
-- première ligne est posée en [x], [y] de [parent] ; le nombre de lignes qui
-- tiennent vient de la hauteur de [parent] (celle de la fenêtre d'accueil
-- varie), sauf si Set le donne. Quand [parent] dit sa largeur de départ
-- (parent.width), les lignes gardent leur marge à droite et suivent sa
-- largeur (le volet s'agrandit).
local BAR = 8          -- largeur de la barre de défilement
local BAR_GAP = 4      -- entre les lignes et la barre

function Kit.Rows(parent, count, width, x, y)
    local inset = type(parent.width) == "number" and (parent.width - x - width) or nil
    local list = { rows = {}, entries = {}, offset = 0, shown = count }
    for i = 1, count do
        local row = NewRow(parent, width)
        row:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - (i - 1) * Kit.ROW_HEIGHT)
        list.rows[i] = row
    end

    local bar = CreateFrame("Slider", nil, parent)
    bar:SetOrientation("VERTICAL")
    bar:SetWidth(BAR)
    if inset then
        bar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -inset, y)
    else
        bar:SetPoint("TOPLEFT", parent, "TOPLEFT", x + width - BAR, y)
    end
    bar.track = bar:CreateTexture(nil, "BACKGROUND")
    bar.track:SetAllPoints()
    bar.track:SetColorTexture(1, 1, 1, 0.08)
    bar.thumb = bar:CreateTexture(nil, "OVERLAY")
    bar.thumb:SetColorTexture(Kit.GOLD[1], Kit.GOLD[2], Kit.GOLD[3], 0.8)
    bar.thumb:SetSize(BAR, 24)
    bar:SetThumbTexture(bar.thumb)
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    if bar.SetObeyStepOnDrag then
        bar:SetObeyStepOnDrag(true)
    end
    bar:Hide()
    -- La barre déplacée (tirée ou cliquée) fait défiler la liste.
    bar:SetScript("OnValueChanged", function(_, value)
        if list.updating then
            return
        end
        value = math.floor(value + 0.5)
        if value ~= list.offset then
            list.offset = value
            list:Draw()
        end
    end)
    list.bar = bar

    -- Lignes qui tiennent dans la hauteur de [parent], sous la première.
    local function Fit()
        local height = parent:GetHeight()
        if not height or height <= 0 then
            return count
        end
        return math.max(1, math.min(count, math.floor((height + y) / Kit.ROW_HEIGHT)))
    end

    function list:Draw()
        local last = math.max(0, #self.entries - self.shown)
        self.offset = math.max(0, math.min(self.offset, last))
        -- Les lignes laissent la place de la barre seulement quand elle est là.
        local room = last > 0 and BAR + BAR_GAP or 0
        local relayout = room ~= self.room
        self.room = room
        for i, row in ipairs(self.rows) do
            if not inset then
                row:SetWidth(width - room)
            elseif relayout then
                local rowY = y - (i - 1) * Kit.ROW_HEIGHT
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", parent, "TOPLEFT", x, rowY)
                row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -(inset + room), rowY)
            end
            local entry = i <= self.shown and self.entries[self.offset + i]
            if entry then
                FillRow(row, entry)
                row:Show()
            else
                row.entry = nil
                row:Hide()
            end
        end
        -- La barre suit la liste ; son curseur dit quelle part est visible.
        self.updating = true
        bar:SetHeight(self.shown * Kit.ROW_HEIGHT)
        bar:SetMinMaxValues(0, last)
        bar:SetValue(self.offset)
        bar.thumb:SetHeight(math.max(16, self.shown * Kit.ROW_HEIGHT * self.shown / math.max(1, #self.entries)))
        bar:SetShown(last > 0)
        self.updating = false
    end

    -- Lignes à afficher ; [shown] : combien en tiennent (d'office, selon la hauteur).
    function list:Set(entries, shown)
        self.entries, self.shown = entries, math.min(count, shown or Fit())
        self:Draw()
    end

    function list:Scroll(delta)
        self.offset = math.max(0, self.offset - delta * 3)
        self:Draw()
    end

    parent:EnableMouseWheel(true)
    parent:SetScript("OnMouseWheel", function(_, delta) list:Scroll(delta) end)
    bar:EnableMouseWheel(true)
    bar:SetScript("OnMouseWheel", function(_, delta) list:Scroll(delta) end)
    return list
end

-- ---------------------------------------------------------------------------
-- Fond et bordure dorée d'un cadre flottant (menu, saisie).

-- Un menu ou une boîte de saisie passe au-dessus du reste du volet (les
-- lignes de la liste, à la même couche, se dessinaient par-dessus).
local function OnTop(frame)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:Raise()
end

local function Panel(frame)
    local background = frame:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.05, 0.04, 0.03, 0.95)
    for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 },
        { "TOPLEFT", "BOTTOMLEFT", 1, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 1, nil } }) do
        local line = frame:CreateTexture(nil, "BORDER")
        line:SetPoint(side[1], frame, side[1])
        line:SetPoint(side[2], frame, side[2])
        if side[3] then
            line:SetWidth(side[3])
        else
            line:SetHeight(side[4])
        end
        line:SetColorTexture(Kit.GOLD[1], Kit.GOLD[2], Kit.GOLD[3], 0.6)
    end
    frame:EnableMouse(true)
    frame:SetFrameStrata("DIALOG")
end

-- Bouton à icône, texte et flèche, qui ouvre un menu (profil, budget, métier).
function Kit.MenuButton(parent, width, icon)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 20)
    button:SetHighlightTexture(HIGHLIGHT, "ADD")
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(14, 14)
    button.icon:SetPoint("LEFT", button, "LEFT", 2, 0)
    Kit.SetIcon(button.icon, icon, Kit.GOLD)
    button.drop = button:CreateTexture(nil, "ARTWORK")
    button.drop:SetSize(14, 14)
    button.drop:SetPoint("RIGHT", button, "RIGHT", -2, 0)
    Kit.SetIcon(button.drop, "drop", Kit.DIM)
    button.text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.text:SetPoint("LEFT", button.icon, "RIGHT", 4, 0)
    button.text:SetPoint("RIGHT", button.drop, "LEFT", -2, 0)
    button.text:SetJustifyH("LEFT")
    button.text:SetWordWrap(false)
    return button
end

-- Menu des spécialisations de la classe, le même dans les vues Équipement
-- et Donjon / Raid : « Montée » d'abord sans talent (les stats de la
-- classe), puis les spécialisations ; le choix vaut pour les deux.
function Kit.SpecMenu(classId)
    local current = ns.Spec.Current(classId)
    local entries = {}
    if not ns.Spec.Index() then
        entries[1] = { icon = current == nil and "radio_on" or "radio_off", iconColor = Kit.GOLD,
            text = ns.Spec.LevelingName(), onClick = function() ns.Spec.Choose(nil) end }
    end
    for _, spec in ipairs(ns.Spec.List(classId)) do
        entries[#entries + 1] = { icon = current and current.key == spec.key and "radio_on" or "radio_off",
            iconColor = Kit.GOLD, text = spec.name, onClick = function() ns.Spec.Choose(spec.key) end }
    end
    return entries
end

-- Texte du bouton de ce menu : la spécialisation, ou « Montée ».
function Kit.SpecLabel(classId)
    local current = ns.Spec.Current(classId)
    return current and current.name or ns.Spec.LevelingName()
end

-- ---------------------------------------------------------------------------
-- Cadres du jeu posés sur des lignes de menu
--
-- Le jeu refuse qu'un addon ouvre un métier lui-même (« Échec d'une action
-- d'interface »), et ses onglets de métier (Forever) sont des cadres qui
-- réagissent à l'appui et au relâché de la souris : ni un appel ni un
-- bouton sûr ne les déclenchent (relevé en jeu, 0.10.15). Une ligne de menu
-- qui a clickFrame (un cadre du jeu) le reçoit donc posé sur elle,
-- invisible, au-dessus d'elle : le clic du joueur est le sien, comme
-- EllesmereUI le fait pour l'onglet d'aperçu des métiers. Le cadre devient
-- l'enfant de la ligne : resté l'enfant de la fenêtre des métiers, il
-- restait sous la ligne pour la souris, même dans une couche plus haute
-- (relevé en jeu, 0.10.17). Son parent, sa place, sa taille, sa couche et
-- sa transparence lui sont rendus à la fermeture du menu. Hors combat
-- seulement.
local hosted = {}   -- [cadre du jeu] = ce qu'il faut lui rendre, et sa ligne
local hooked = {}

local function InCombat()
    return InCombatLockdown and InCombatLockdown() or false
end

local function Number(value)
    return type(value) == "number" and value or nil
end

-- Diagnostic : ce que vaut [fn] sur [frame], ou nil.
local function Read(frame, fn, ...)
    if type(frame[fn]) ~= "function" then
        return nil
    end
    local ok, value = pcall(frame[fn], frame, ...)
    if ok and type(value) ~= "function" then
        return value
    end
end

-- Diagnostic : nom lisible d'un cadre.
local function DebugName(frame)
    if type(frame) ~= "table" then
        return nil
    end
    return Read(frame, "GetDebugName") or Read(frame, "GetName") or Read(frame, "GetObjectType")
end

-- Diagnostic : les cadres sous la souris, du plus haut au plus bas (quatre au plus).
local function MouseFoci()
    local foci = GetMouseFoci and GetMouseFoci()
    if type(foci) ~= "table" then
        foci = { GetMouseFocus and GetMouseFocus() }
    end
    local names = {}
    for i = 1, math.min(#foci, 4) do
        names[#names + 1] = DebugName(foci[i]) or "?"
    end
    return #names > 0 and table.concat(names, " / ") or nil
end

-- Diagnostic : l'état d'un cadre du jeu posé sur [row] (couche, souris, place).
local function Snapshot(frame, row)
    local frameScale, rowScale = Number(Read(frame, "GetEffectiveScale")) or 1, Number(Read(row, "GetEffectiveScale")) or 1
    local function At(region, scale, fn)
        local value = Number(Read(region, fn))
        return value and math.floor(value * scale + 0.5) or nil
    end
    return { tab = frame.tooltipText, parent = DebugName(Read(frame, "GetParent")), mouse = Read(frame, "IsMouseEnabled"),
        visible = Read(frame, "IsVisible"), over = Read(frame, "IsMouseOver"), alpha = Read(frame, "GetEffectiveAlpha"),
        strata = Read(frame, "GetFrameStrata"), level = Read(frame, "GetFrameLevel"),
        rowStrata = Read(row, "GetFrameStrata"), rowLevel = Read(row, "GetFrameLevel"),
        left = At(frame, frameScale, "GetLeft"), top = At(frame, frameScale, "GetTop"),
        rowLeft = At(row, rowScale, "GetLeft"), rowTop = At(row, rowScale, "GetTop"),
        width = At(frame, frameScale, "GetWidth"), rowWidth = At(row, rowScale, "GetWidth"), foci = MouseFoci() }
end

-- Rectangle d'une région (gauche, bas, largeur, hauteur, échelle), ou nil.
local function Capture(region)
    local ok, left, bottom, width, height = pcall(region.GetRect, region)
    if ok and Number(left) and Number(bottom) and Number(width) and Number(height) then
        return { left = left, bottom = bottom, width = width, height = height,
            scale = Number(Read(region, "GetEffectiveScale")) or 1 }
    end
end

-- Pose [region], enfant de [parent], sur le rectangle [rect] relevé avant.
local function PlaceAt(region, parent, rect)
    local origin = Capture(parent)
    if not origin then
        return false
    end
    local scale = Number(Read(region, "GetEffectiveScale")) or 1
    region:ClearAllPoints()
    region:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", (rect.left * rect.scale - origin.left * origin.scale) / scale,
        (rect.bottom * rect.scale - origin.bottom * origin.scale) / scale)
    region:SetSize(rect.width * rect.scale / scale, rect.height * rect.scale / scale)
    return true
end

-- Copie visible d'un cadre du jeu, laissée à sa place le temps qu'il est
-- posé sur une ligne : ses textures et ses textes visibles (pas ceux du
-- survol), à la même place, ceux de ses enfants au-dessus. Faite une fois
-- par cadre ; si elle échoue, le cadre est posé quand même, sans copie.
local ghosts = {}   -- [cadre du jeu] = sa copie, ou false

local function CopyAt(copy, region, host, origin)
    local rect = Capture(region)
    if not rect then
        copy:Hide()
        return false
    end
    copy:SetSize(rect.width, rect.height)
    copy:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", rect.left - origin.left, rect.bottom - origin.bottom)
    return true
end

local function CopyTexture(region, host, origin, masks)
    local layer, sublevel = region:GetDrawLayer()
    if layer == "HIGHLIGHT" then
        return
    end
    local copy = host:CreateTexture(nil, layer, nil, sublevel)
    if not CopyAt(copy, region, host, origin) then
        return
    end
    local atlas = Read(region, "GetAtlas")
    if type(atlas) == "string" and atlas ~= "" then
        copy:SetAtlas(atlas)
    else
        copy:SetTexture(region:GetTexture())
    end
    copy:SetTexCoord(region:GetTexCoord())
    copy:SetVertexColor(region:GetVertexColor())
    copy:SetAlpha(region:GetAlpha())
    copy:SetDesaturated(region:IsDesaturated() and true or false)
    copy:SetBlendMode(region:GetBlendMode() or "BLEND")
    -- Ses masques (l'icône ronde d'un onglet) ; un masque qui ne se copie pas est laissé.
    for i = 1, Number(Read(region, "GetNumMaskTextures")) or 0 do
        local mask = region:GetMaskTexture(i)
        if mask and masks[mask] == nil then
            masks[mask] = select(2, pcall(function()
                local maskCopy = host:CreateMaskTexture()
                CopyAt(maskCopy, mask, host, origin)
                local maskAtlas = Read(mask, "GetAtlas")
                if type(maskAtlas) == "string" and maskAtlas ~= "" then
                    maskCopy:SetAtlas(maskAtlas)
                else
                    maskCopy:SetTexture(mask:GetTexture(), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
                end
                return maskCopy
            end)) or false
        end
        if masks[mask] and type(masks[mask]) == "table" then
            copy:AddMaskTexture(masks[mask])
        end
    end
end

local function CopyText(region, host, origin)
    local copy = host:CreateFontString(nil, (region:GetDrawLayer()))
    if not CopyAt(copy, region, host, origin) then
        return
    end
    local font, size, flags = region:GetFont()
    if font then
        copy:SetFont(font, size, flags or "")
    end
    copy:SetText(region:GetText() or "")
    copy:SetTextColor(region:GetTextColor())
    copy:SetJustifyH(region:GetJustifyH())
end

local function CopyFrame(frame, host, origin, depth)
    local masks = {}
    for _, region in ipairs({ frame:GetRegions() }) do
        if Read(region, "IsShown") then
            local kind = Read(region, "GetObjectType")
            if kind == "Texture" then
                CopyTexture(region, host, origin, masks)
            elseif kind == "FontString" then
                CopyText(region, host, origin)
            end
        end
    end
    if depth >= 3 then
        return
    end
    for _, child in ipairs({ frame:GetChildren() }) do
        local rect = Read(child, "IsShown") and Capture(child)
        if rect then
            local inner = CreateFrame("Frame", nil, host)
            inner:SetFrameLevel((Number(host:GetFrameLevel()) or 1) + 1)
            CopyAt(inner, child, host, origin)
            CopyFrame(child, inner, rect, depth + 1)
        end
    end
end

-- La copie de [frame] à sa place relevée [rect] ; son clic ferme le menu (close).
local function ShowGhost(frame, saved, rect, close)
    local ghost = ghosts[frame]
    if ghost == nil and saved.parent then
        ghost = CreateFrame("Frame", nil, saved.parent)
        ghost:Hide()
        -- Ses régions comptées depuis sa place du moment (un onglet qui suit un autre a pu bouger avec lui).
        local ok, err = pcall(CopyFrame, frame, ghost, Capture(frame) or rect, 1)
        if ok then
            ghost:EnableMouse(true)
            ghost:SetScript("OnEnter", function(self) ShowTip(self, self.text) end)
            ghost:SetScript("OnLeave", HideTip)
            ghost:SetScript("OnMouseUp", function(self)
                if self.close then
                    self.close()
                end
            end)
        else
            ns.Trace("ghost", { tab = frame.tooltipText, error = tostring(err) })
            ghost = false
        end
        ghosts[frame] = ghost
    end
    if not ghost or not PlaceAt(ghost, saved.parent, rect) then
        return
    end
    if saved.strata then
        ghost:SetFrameStrata(saved.strata)
    end
    if saved.level then
        ghost:SetFrameLevel(saved.level)
    end
    ghost:SetAlpha(saved.alpha or 1)
    ghost.text, ghost.close = frame.tooltipText, close
    ghost:Show()
    saved.ghost = ghost
end
Kit.Ghost = function(frame) return ghosts[frame] or nil end

-- Les cadres posés à côté d'un cadre déplacé (les onglets du jeu se
-- suivent en colonne) restent où ils sont : posés à leur rectangle relevé,
-- leur place rendue à la fermeture du menu.
local pinned = {}   -- [cadre] = { points, largeur, hauteur }

local function PinFollowers(moving)
    for frame, rect in pairs(moving) do
        local parent = Read(frame, "GetParent")
        local children = type(parent) == "table" and { parent:GetChildren() } or {}
        for _, sibling in ipairs(children) do
            if not moving[sibling] and not pinned[sibling] and not Read(sibling, "IsForbidden") then
                local follows = false
                for i = 1, Number(Read(sibling, "GetNumPoints")) or 0 do
                    local _, relative = sibling:GetPoint(i)
                    follows = follows or moving[relative] ~= nil
                end
                local rect = follows and Capture(sibling)
                if rect then
                    local points = {}
                    for i = 1, sibling:GetNumPoints() do
                        points[i] = { sibling:GetPoint(i) }
                    end
                    local width, height = sibling:GetSize()
                    pinned[sibling] = { points = points, width = Number(width), height = Number(height) }
                    PlaceAt(sibling, parent, rect)
                end
            end
        end
    end
end

local function Unpin()
    for frame, saved in pairs(pinned) do
        pinned[frame] = nil
        frame:ClearAllPoints()
        for _, point in ipairs(saved.points) do
            frame:SetPoint(unpack(point))
        end
        if saved.width and saved.height then
            frame:SetSize(saved.width, saved.height)
        end
    end
end

-- Rend aux cadres du jeu leur parent, leur place et leur aspect.
local function Release()
    for frame, saved in pairs(hosted) do
        hosted[frame] = nil
        if saved.ghost then
            saved.ghost:Hide()
        end
        if saved.parent then
            frame:SetParent(saved.parent)
        end
        frame:ClearAllPoints()
        for _, point in ipairs(saved.points) do
            frame:SetPoint(unpack(point))
        end
        if saved.width and saved.height then
            frame:SetSize(saved.width, saved.height)
        end
        if saved.strata then
            frame:SetFrameStrata(saved.strata)
        end
        if saved.level then
            frame:SetFrameLevel(saved.level)
        end
        frame:SetAlpha(saved.alpha or 1)
        saved.row:UnlockHighlight()
    end
    Unpin()
end
Kit.ReleaseHosted = Release

-- La ligne sous le cadre du jeu s'éclaire quand la souris passe ; le
-- relâché (le cadre a fait son travail) ferme le menu, à l'image suivante.
local function Hook(frame)
    if hooked[frame] then
        return
    end
    hooked[frame] = true
    frame:HookScript("OnEnter", function(self)
        local saved = hosted[self]
        if saved then
            saved.row:LockHighlight()
        end
    end)
    frame:HookScript("OnLeave", function(self)
        local saved = hosted[self]
        if saved then
            saved.row:UnlockHighlight()
        end
    end)
    frame:HookScript("OnMouseUp", function(self, button)
        local saved = hosted[self]
        if saved then
            C_Timer.After(0, saved.entry.onFrameClick)
        end
    end)
end

-- [rect] : sa place relevée avant de déplacer quoi que ce soit (pour sa copie).
local function Host(frame, row, entry, rect, close)
    if hosted[frame] then
        return
    end
    local points = {}
    for i = 1, Number(frame:GetNumPoints()) or 0 do
        points[i] = { frame:GetPoint(i) }
    end
    local width, height = frame:GetSize()
    local parent = Read(frame, "GetParent")
    hosted[frame] = { parent = type(parent) == "table" and parent or nil, points = points, width = Number(width),
        height = Number(height), strata = frame:GetFrameStrata(), level = Number(frame:GetFrameLevel()),
        alpha = Number(frame:GetAlpha()), row = row, entry = entry }
    if rect then
        ShowGhost(frame, hosted[frame], rect, close)
    end
    Hook(frame)
    frame:SetParent(row)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    frame:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    local strata = Read(row, "GetFrameStrata")
    if type(strata) == "string" then
        frame:SetFrameStrata(strata)
    end
    frame:SetFrameLevel((Number(row:GetFrameLevel()) or 1) + 5)
    frame:SetAlpha(0)
    -- Diagnostic : l'onglet est-il bien sur la ligne, au-dessus, et prend-il la souris ?
    -- (flatten : la fenêtre des métiers range-t-elle ses enfants dans sa propre couche ?)
    local state = Snapshot(frame, row)
    state.flatten = Read(parent or {}, "GetFlattensRenderLayers")
    state.foci = nil
    ns.Trace("host", state)
end

-- Menu déroulant posé sous un bouton de [parent] : des lignes au format de
-- Kit ; un clic sur une ligne ou une action ferme le menu puis agit. Une
-- ligne avec clickFrame (un cadre du jeu) le reçoit posé sur elle, hors
-- combat (ci-dessus) : le clic est le sien, puis onFrameClick() ; en
-- combat, son onClick() habituel.
function Kit.Menu(parent, width)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetWidth(width)
    frame:Hide()
    Panel(frame)
    -- Fermé avec le volet (ou sa fenêtre) : les cadres du jeu retrouvent leur place.
    frame:SetScript("OnHide", Release)
    local menu = { frame = frame, list = Kit.Rows(frame, 16, width - 8, 4, -4) }

    function menu:Open(anchor, entries)
        local wrapped = {}
        for i, entry in ipairs(entries) do
            local copy = {}
            for key, value in pairs(entry) do
                copy[key] = value
            end
            local onClick = entry.onClick
            copy.onClick = function()
                -- Diagnostic : la ligne a eu le clic alors qu'un cadre du jeu était posé dessus ?
                if entry.clickFrame and hosted[entry.clickFrame] then
                    local state = Snapshot(entry.clickFrame, hosted[entry.clickFrame].row)
                    state.wanted = entry.clickFrame.tooltipText
                    ns.Trace("row", state)
                end
                self:Close()
                if onClick then
                    onClick()
                end
            end
            local onFrameClick = entry.onFrameClick
            copy.onFrameClick = function()
                self:Close()
                if onFrameClick then
                    onFrameClick()
                end
            end
            local onSecureClick = entry.onSecureClick
            copy.onSecureClick = function()
                self:Close()
                if onSecureClick then
                    onSecureClick()
                end
            end
            if entry.actions then
                copy.actions = {}
                for j, action in ipairs(entry.actions) do
                    copy.actions[j] = { icon = action.icon, color = action.color, tip = action.tip,
                        onClick = function()
                            self:Close()
                            action.onClick()
                        end }
                end
            end
            wrapped[i] = copy
        end
        self.anchor = anchor
        OnTop(frame)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
        frame:SetHeight(math.min(#wrapped, 16) * Kit.ROW_HEIGHT + 8)
        self.list.offset = 0
        self.list:Set(wrapped)
        frame:Show()
        Release()
        if InCombat() then
            return
        end
        -- Les places d'abord, avant de rien déplacer ; puis ceux qui suivent restent où ils sont.
        local moving = {}
        for i, entry in ipairs(wrapped) do
            if entry.clickFrame and self.list.rows[i] then
                moving[entry.clickFrame] = Capture(entry.clickFrame) or false
            end
        end
        PinFollowers(moving)
        local close = function() self:Close() end
        for i, entry in ipairs(wrapped) do
            local row = self.list.rows[i]
            if entry.clickFrame and row then
                Host(entry.clickFrame, row, entry, moving[entry.clickFrame] or nil, close)
            end
        end
    end

    function menu:Close()
        frame:Hide()
        Release()
    end

    -- Le même bouton ouvre et ferme.
    function menu:Toggle(anchor, entries)
        if frame:IsShown() and self.anchor == anchor then
            return self:Close()
        end
        self:Open(anchor, entries)
    end

    return menu
end

-- Petite fenêtre de saisie au milieu de [parent] : un titre, un champ (sauf
-- [question]) et OK. Entrée vaut OK, Échap ferme.
function Kit.Prompt(parent, width)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(width, 96)
    frame:SetPoint("CENTER", parent, "CENTER", 0, 20)
    frame:Hide()
    Panel(frame)
    local prompt = { frame = frame }
    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.title:SetPoint("TOP", frame, "TOP", 0, -10)
    frame.title:SetWidth(width - 20)
    frame.box = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    frame.box:SetSize(width - 40, 20)
    frame.box:SetPoint("TOP", frame.title, "BOTTOM", 0, -10)
    frame.box:SetAutoFocus(false)
    frame.ok = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.ok:SetSize(90, 22)
    frame.ok:SetPoint("BOTTOM", frame, "BOTTOM", 0, 10)
    frame.ok:SetText(OKAY or "OK")
    local function Done()
        local text = strtrim(frame.box:GetText() or "")
        local onOk = prompt.onOk
        frame:Hide()
        if onOk and (prompt.question or text ~= "") then
            onOk(text)
        end
    end
    frame.ok:SetScript("OnClick", Done)
    frame.box:SetScript("OnEnterPressed", Done)
    frame.box:SetScript("OnEscapePressed", function() frame:Hide() end)

    -- [initial] nil : une question sans champ (« Supprimer ? »).
    function prompt:Open(title, initial, onOk, numeric)
        self.onOk, self.question = onOk, initial == nil
        frame.title:SetText(title)
        frame.box:SetNumeric(numeric == true)
        frame.box:SetText(initial or "")
        frame.box:SetShown(initial ~= nil)
        OnTop(frame)
        frame:Show()
        if initial ~= nil then
            frame.box:SetFocus()
            frame.box:HighlightText()
        end
    end

    return prompt
end

-- ---------------------------------------------------------------------------
-- Adresse à copier
--
-- Un addon ne peut pas ouvrir un navigateur : l'adresse est dans un champ, un
-- clic la sélectionne, Ctrl+C la copie. Le champ revient toujours à elle.
-- [onCopied] est appelé juste après la copie.
function Kit.CopyField(parent, width, onCopied)
    local field = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    field:SetSize(width, 24)
    field:SetAutoFocus(false)
    field:SetTextColor(0.35, 0.78, 1)
    field.address = ""
    function field:SetAddress(address)
        self.address = address
        self:SetText(address)
    end
    field:SetScript("OnTextChanged", function(self, userInput)
        if userInput and self:GetText() ~= self.address then
            self:SetText(self.address)
            self:HighlightText()
        end
    end)
    field:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    field:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    field:SetScript("OnKeyDown", function(self, key)
        if key == "C" and self.address ~= "" and (IsControlKeyDown() or IsMetaKeyDown()) then
            -- Un instant : le jeu copie d'abord.
            C_Timer.After(0.1, function()
                if parent:IsShown() then
                    onCopied(self)
                end
            end)
        end
    end)
    return field
end

-- ---------------------------------------------------------------------------
-- Bouton sûr posé sur un bouton de l'addon
--
-- Le jeu refuse qu'un addon ouvre un métier lui-même (OpenTradeSkill dans
-- Forever : « Échec d'une action d'interface ») ; un bouton sûr du jeu
-- (SecureActionButtonTemplate) le peut, au clic du joueur, comme un sort
-- d'une barre d'action. Un seul pour tout l'addon, invisible, enfant
-- d'UIParent et accroché à aucun cadre de l'addon : un cadre auquel un
-- bouton sûr est accroché devient protégé, et le volet ne pourrait plus
-- bouger ni se fermer en combat. Au survol d'un bouton de l'addon, hors
-- combat, il se pose à la même place de l'écran et prend le clic ; il s'en
-- va quand la souris le quitte, quand le bouton disparaît et à l'entrée en
-- combat (encore permis à cet instant).
local secure   -- le bouton sûr, créé au premier survol

local function SecureHide()
    if not (secure and secure:IsShown()) or InCombat() then
        return
    end
    local target = secure.target
    secure.target, secure.onDone = nil, nil
    secure:Hide()
    secure:ClearAllPoints()
    if target and target.UnlockHighlight then
        target:UnlockHighlight()
    end
end

local function SecureButton()
    if secure then
        return secure
    end
    secure = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    secure:SetFrameStrata("TOOLTIP")
    secure:RegisterForClicks("AnyUp")
    secure:SetAttribute("useOnKeyDown", false)
    secure:Hide()
    secure:SetScript("OnEnter", function(self)
        if self.target and self.target.LockHighlight then
            self.target:LockHighlight()
        end
        ShowTip(self, self.tip)
    end)
    secure:SetScript("OnLeave", function()
        HideTip()
        SecureHide()
    end)
    -- Après l'action du jeu (son propre OnClick, intact) : ce que le bouton visé fait de plus.
    secure:SetScript("PostClick", function(self)
        local done = self.onDone
        if done then
            C_Timer.After(0, done)
        end
    end)
    -- Le bouton visé a disparu (menu fermé, volet caché) : il s'en va aussi.
    secure:SetScript("OnUpdate", function(self)
        if not (self.target and self.target:IsVisible()) then
            SecureHide()
        end
    end)
    secure:RegisterEvent("PLAYER_REGEN_DISABLED")
    secure:SetScript("OnEvent", SecureHide)
    return secure
end

-- Pose le bouton sûr sur [target] (un bouton de l'addon), avec l'action du
-- jeu [action] : { type = "spell", spell } ou { type = "click", clickbutton } ;
-- [tip] : son infobulle ; [onDone]() après le clic. Faux en combat, ou si la
-- place de [target] est inconnue : [target] garde alors son propre clic.
function Kit.SecureOver(target, action, tip, onDone)
    if InCombat() or type(action) ~= "table" then
        return false
    end
    local rect = Capture(target)
    if not rect then
        return false
    end
    local button = SecureButton()
    local scale = Number(Read(button, "GetEffectiveScale")) or 1
    button:ClearAllPoints()
    button:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", rect.left * rect.scale / scale,
        rect.bottom * rect.scale / scale)
    button:SetSize(rect.width * rect.scale / scale, rect.height * rect.scale / scale)
    button:SetAttribute("type", action.type)
    button:SetAttribute("spell", action.spell)
    button:SetAttribute("clickbutton", action.clickbutton)
    button.target, button.tip, button.onDone = target, tip, onDone
    button:Show()
    return true
end

-- Le bouton sûr, s'il a été créé (tests).
Kit.Secure = function() return secure end

-- ---------------------------------------------------------------------------
-- Onglets en icônes : l'onglet choisi montre aussi son nom.

-- [tabs] = { { name, icon, title, tip } } ; [onSelect](name) au clic. L'infobulle
-- dit tip() s'il est donné, sinon title().
function Kit.Tabs(parent, tabs, onSelect, x, y)
    local bar = { buttons = {} }
    local previous
    for _, tab in ipairs(tabs) do
        local button = CreateFrame("Button", nil, parent)
        button:SetHeight(22)
        button:SetHighlightTexture(HIGHLIGHT, "ADD")
        button.texture = button:CreateTexture(nil, "ARTWORK")
        button.texture:SetSize(18, 18)
        button.texture:SetPoint("LEFT", button, "LEFT", 4, 0)
        button.label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        button.label:SetPoint("LEFT", button.texture, "RIGHT", 4, 0)
        button.underline = button:CreateTexture(nil, "ARTWORK")
        button.underline:SetHeight(2)
        button.underline:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 2, 0)
        button.underline:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 0)
        button.underline:SetColorTexture(Kit.GOLD[1], Kit.GOLD[2], Kit.GOLD[3], 0.9)
        if previous then
            button:SetPoint("LEFT", previous, "RIGHT", 4, 0)
        else
            button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        end
        button.tab = tab
        button:SetScript("OnClick", function() onSelect(tab.name) end)
        button:SetScript("OnEnter", function(self) ShowTip(self, (self.tab.tip or self.tab.title)()) end)
        button:SetScript("OnLeave", HideTip)
        bar.buttons[tab.name] = button
        bar[#bar + 1] = button
        previous = button
    end

    function bar:Select(name)
        for _, button in ipairs(self) do
            local on = button.tab.name == name
            Kit.SetIcon(button.texture, button.tab.icon, on and Kit.GOLD or Kit.DIM)
            button.selected = on
            if on then
                button.label:SetText(button.tab.title())
                button.label:Show()
                button.underline:Show()
                button:SetWidth(30 + (button.label:GetStringWidth() or 60))
            else
                button.label:SetText("")
                button.label:Hide()
                button.underline:Hide()
                button:SetWidth(26)
            end
        end
    end
    return bar
end
