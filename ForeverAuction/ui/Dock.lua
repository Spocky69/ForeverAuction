-- Forever Auction : le volet, posé contre une fenêtre du jeu (hôtel des
-- ventes ; personnage, métiers, donjons aux lots suivants).
--
-- En haut, un onglet en icône par vue ; au milieu, les lignes de la vue
-- choisie ; en bas, son total, ses actions, l'hôtel utilisé et l'âge des prix.
-- L'oreille, un bouton à l'icône de l'addon dans la barre de titre de la
-- fenêtre, ouvre et ferme le volet ; l'état et l'onglet sont gardés par
-- fenêtre. Le volet est un cadre à part : aucun cadre de Blizzard n'est
-- modifié ni ancré à lui, et il suit la fenêtre là où le jeu la place. On
-- l'attrape par sa barre de titre (ou un bord) pour le poser ailleurs : sa
-- place est gardée par rapport à la fenêtre, qu'il suit toujours ; Maj+clic
-- sur l'oreille le remet contre elle. Sa taille est la sienne (400 x 600
-- d'office, plus haut si la fenêtre l'est) ; la poignée en bas à droite
-- l'agrandit, un double-clic sur elle rend la taille d'office.
--
-- Un volet libre (spec.free, ouvert par le bouton de la minimap) n'a pas de
-- fenêtre : il est seul à l'écran, au milieu d'office, à l'échelle de
-- l'interface, sans oreille ; sa place est gardée par rapport à l'écran et
-- Échap le ferme comme une fenêtre du jeu.
--
-- Une fenêtre d'accueil (hosts/*.lua) crée son volet avec ns.Dock.Create et
-- l'attache quand la fenêtre s'ouvre. Une vue (views/*.lua) est une table de
-- ns.Views : { icon, Title(), events, Rows(context), Empty(context),
-- Footer(context) }. Footer renvoie le total, les actions et, à leur gauche,
-- ce qu'elles font : des textes du plus long au plus court, le premier qui
-- tient est affiché. Rows renvoie des lignes au format de Kit. Une vue qui a
-- sa propre mise en page (la poupée de l'équipement) donne Build(parent,
-- context), appelé une fois, et Draw(frame, context) à la place de Rows.
local _, ns = ...
local T = ns.T
local Kit = ns.Kit

local format = string.format

local WIDTH, GAP = 400, 2
local HEIGHT = 600          -- hauteur d'office (celle de la fenêtre si elle est plus haute)
local MIN_WIDTH, MIN_HEIGHT = 360, 540
local MAX_WIDTH, MAX_HEIGHT = 900, 1200
local INSIDE_TOP = 28       -- volet dans une fenêtre qui prend l'écran : sous sa barre de titre
local MAX_ROWS = 60
local ROWS_TOP = -58        -- première ligne, sous les onglets
local FOOTER_HEIGHT = 66    -- total, aide de la fenêtre, état
local FOOTER_SHORT = 46     -- total et état seuls : sans aide de la fenêtre, les lignes descendent
local ICON = "Interface\\AddOns\\ForeverAuction\\Icon"

local docks = {}
ns.Dock = {}

-- Réglages : ForeverAuctionDB.dock = { hosts = { [fenêtre] = { shown, view,
-- offset = { x, y }, size = { largeur, hauteur } } }, folds = { [clé] =
-- ouvert } } ; offset : coin haut gauche du volet déplacé, par rapport au
-- coin haut droit de la fenêtre ; size : taille choisie à la poignée.
local function DB()
    ForeverAuctionDB = ForeverAuctionDB or {}
    local db = ForeverAuctionDB
    if not db.dock then
        db.dock = { hosts = {}, folds = {} }
        -- Panneau des versions 0.5 et 0.6 : ses plis, et s'il était fermé.
        local old = db.panel
        if old then
            db.dock.folds = old.open or {}
            db.dock.hosts.auction = { shown = not old.hidden }
            db.panel = nil
        end
    end
    return db.dock
end

local function HostSettings(host)
    local db = DB()
    db.hosts[host] = db.hosts[host] or {}
    return db.hosts[host]
end

local Dock = {}
Dock.__index = Dock

-- Volet de la fenêtre [host]. [spec] :
--   frame()      la fenêtre du jeu, ou nil tant qu'elle n'est pas chargée
--   free         volet libre, sans fenêtre (frame, shown et ear inutiles)
--   views        noms des vues, dans l'ordre des onglets
--   shown        ouvert d'office (sinon fermé tant qu'on ne clique pas l'oreille)
--   ear          { point, x, y } de l'oreille dans la fenêtre
--   context      ce que la fenêtre apporte aux vues (search…)
--   extra()      ligne d'aide de la fenêtre au-dessus de l'état : { text, tip }, ou nil
--   actions()    actions de la fenêtre dans le pied : { { icon, tip, onClick } }
function ns.Dock.Create(host, spec)
    local dock = setmetatable({ host = host, spec = spec }, Dock)
    dock.context = spec.context or {}
    dock.context.host = host
    dock.context.IsOpen = function(key, default)
        local value = DB().folds[key]
        if value == nil then
            return default
        end
        return value
    end
    -- Fixe un pli sans redessiner (une recette dépliée d'office le reste).
    dock.context.SetOpen = function(key, open)
        DB().folds[key] = open
    end
    dock.context.ToggleFold = function(key, open)
        DB().folds[key] = not open
        dock:Refresh()
    end
    dock.Refresh = ns.Once(function() dock:Draw() end)
    -- Une vue qui change son propre état (mode, fabrications) redessine tout
    -- le volet, pied compris.
    dock.context.Refresh = function() dock:Refresh() end
    docks[host] = dock
    return dock
end

function ns.Dock.Get(host)
    return docks[host]
end

function Dock:Settings()
    return HostSettings(self.host)
end

function Dock:IsWanted()
    local shown = self:Settings().shown
    if shown == nil then
        return self.spec.shown == true
    end
    return shown
end

function Dock:View()
    local name = self:Settings().view
    for _, candidate in ipairs(self.spec.views) do
        if candidate == name then
            return name, ns.Views[name]
        end
    end
    name = self.spec.views[1]
    return name, ns.Views[name]
end

function Dock:Build(frame)
    local panel = CreateFrame("Frame", "ForeverAuctionDock_" .. self.host, UIParent, "BasicFrameTemplateWithInset")
    panel:SetSize(WIDTH, HEIGHT)
    -- Largeur de départ des vues : leurs listes suivent ensuite celle du volet.
    panel.width = WIDTH
    panel:Hide()
    -- Un cadre n'arrête pas la souris tant qu'on ne le lui demande pas : sans
    -- ça, les clics passent au monde derrière le volet.
    panel:EnableMouse(true)
    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    title:SetPoint("TOP", panel, "TOP", 0, -5)
    title:SetText("Forever Auction")
    if panel.CloseButton then
        panel.CloseButton:HookScript("OnClick", function() self:Settings().shown = false end)
    end
    -- On l'attrape là où il n'y a pas de bouton (barre de titre, bords).
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function() panel:StartMoving() end)
    panel:SetScript("OnDragStop", function()
        panel:StopMovingOrSizing()
        self:SaveOffset()
    end)
    -- La poignée en bas à droite l'agrandit en suivant la souris depuis le
    -- point cliqué (pas StartSizing du jeu : le volet a l'échelle de la
    -- fenêtre, pas celle de l'interface, et il grandissait dès le clic) ;
    -- un double-clic rend la taille d'office.
    local grip = CreateFrame("Button", nil, panel)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, 4)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then
            self:StartResize()
        end
    end)
    grip:SetScript("OnMouseUp", function() self:EndResize() end)
    grip:SetScript("OnHide", function() self:EndResize() end)
    grip:SetScript("OnDoubleClick", function() self:ResetSize() end)
    grip:SetScript("OnEnter", function(button)
        Kit.ShowTip(button, T("Tirer pour agrandir le volet", "Drag to resize the panel",
            "Ziehen, um die Größe zu ändern", "Arrastra para cambiar el tamaño", "Arraste para redimensionar",
            "Trascina per ridimensionare") .. "\n" .. ns.GREY .. T("Double-clic : taille d'origine",
            "Double-click: original size", "Doppelklick: ursprüngliche Größe", "Doble clic: tamaño original",
            "Clique duplo: tamanho original", "Doppio clic: dimensione originale") .. "|r")
    end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.grip = grip
    -- Pendant qu'on l'agrandit, les vues remplissent la place.
    panel:SetScript("OnSizeChanged", function()
        if self:IsShown() then
            self:Refresh()
        end
    end)

    local tabs = {}
    for _, name in ipairs(self.spec.views) do
        local view = ns.Views[name]
        tabs[#tabs + 1] = { name = name, icon = view.icon, title = view.Title }
    end
    self.tabs = Kit.Tabs(panel, tabs, function(name) self:Select(name) end, 10, -26)
    self.list = Kit.Rows(panel, MAX_ROWS, WIDTH - 24, 12, ROWS_TOP)
    -- Zone des vues qui ont leur propre mise en page.
    self.content = CreateFrame("Frame", nil, panel)
    self.content:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, ROWS_TOP)
    self.content:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -12, FOOTER_HEIGHT)
    self.content.width = WIDTH - 24
    self.customs = {}

    self.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    self.empty:SetPoint("TOPLEFT", panel, "TOPLEFT", 24, ROWS_TOP - 20)
    self.empty:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -24, ROWS_TOP - 20)

    -- Pied : la ligne d'aide de la fenêtre, le total de la vue, l'état ; les
    -- actions à droite.
    self.extra = CreateFrame("Button", nil, panel)
    self.extra:SetHeight(16)
    self.extra:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 14, 46)
    self.extra:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -14, 46)
    self.extra.text = self.extra:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    self.extra.text:SetAllPoints()
    self.extra.text:SetJustifyH("LEFT")
    self.extra:SetScript("OnEnter", function(button) Kit.ShowTip(button, button.tip) end)
    self.extra:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.total = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    self.total:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 14, 28)
    self.total:SetJustifyH("LEFT")
    self.status = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    self.status:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 14, 11)
    self.status:SetJustifyH("LEFT")
    self.footerActions = {}
    for i = 1, 3 do
        local button = Kit.IconButton(panel, 18)
        button:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -26 - (i - 1) * 24, 10)
        button:Hide()
        self.footerActions[i] = button
    end
    self.note = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    self.note:SetJustifyH("RIGHT")
    self.panel = panel

    if self.spec.free then
        -- Seul à l'écran : Échap le ferme, un clic le passe devant les fenêtres du jeu.
        tinsert(UISpecialFrames, panel:GetName())
        panel:SetToplevel(true)
        return
    end

    -- L'oreille, dans la barre de titre de la fenêtre du jeu (posée par PlaceEar).
    local ear = CreateFrame("Button", nil, frame)
    ear:SetSize(20, 20)
    ear.texture = ear:CreateTexture(nil, "ARTWORK")
    ear.texture:SetAllPoints()
    ear.texture:SetTexture(ICON)
    ear:SetHighlightTexture(ICON, "ADD")
    ear:SetScript("OnClick", function()
        if IsShiftKeyDown and IsShiftKeyDown() then
            return self:ResetPlace()
        end
        self:Toggle()
    end)
    ear:SetScript("OnEnter", function(button)
        Kit.ShowTip(button, T("Forever Auction : ouvrir ou fermer le volet", "Forever Auction: open or close the panel",
            "Forever Auction: Seitenleiste öffnen oder schließen", "Forever Auction: abrir o cerrar el panel",
            "Forever Auction: abrir ou fechar o painel", "Forever Auction: apri o chiudi il pannello")
            .. "\n" .. ns.GREY .. T("Maj+clic : le remettre contre la fenêtre", "Shift+click: put it back beside the window",
            "Umschalt+Klick: wieder neben das Fenster setzen", "Mayús+clic: volver a ponerlo junto a la ventana",
            "Shift+clique: recolocá-lo ao lado da janela", "Maiusc+clic: rimetterlo accanto alla finestra") .. "|r")
    end)
    ear:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.ear = ear
end

-- Bouton de la barre de titre à gauche duquel va l'oreille, et la croix :
-- celle de la fenêtre, sinon celle de son cadre (la carte du monde la met
-- dans BorderFrame, ou MiniBorderFrame en petite carte) ; le bouton
-- agrandir / réduire de la carte est à gauche de sa croix, l'oreille va à
-- gauche de lui.
local function Shown(part)
    return type(part) == "table" and type(part.IsShown) == "function" and part:IsShown()
end

-- Couche d'un cadre du jeu (1 si on ne la lit pas).
local function Level(part)
    local level = type(part) == "table" and type(part.GetFrameLevel) == "function" and part:GetFrameLevel()
    return type(level) == "number" and level or 1
end

local function TitleButtons(frame)
    for _, border in ipairs({ frame, frame.BorderFrame or false, frame.MiniBorderFrame or false }) do
        local close = Shown(border) and border.CloseButton
        if Shown(close) then
            local fold = border.MaximizeMinimizeFrame
            if Shown(fold) then
                return fold, close
            end
            return close, close
        end
    end
end

-- Pose l'oreille, au-dessus des boutons de la barre de titre (sous le cadre
-- de la carte, elle se voyait sans recevoir les clics). Refait à chaque
-- ouverture : la carte change de cadre en changeant de taille.
function Dock:PlaceEar()
    local frame, ear = self.frame, self.ear
    ear:ClearAllPoints()
    local point = self.spec.ear
    local left, close = TitleButtons(frame)
    if point then
        ear:SetPoint(point[1], frame, point[1], point[2], point[3])
    elseif left then
        ear:SetPoint("RIGHT", left, "LEFT", -2, 0)
    else
        ear:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -28, -1)
    end
    if close then
        ear:SetFrameLevel(Level(close) + 2)
    end
end

-- Taille du volet : celle choisie à la poignée, sinon 400 de large et 600
-- de haut, ou la hauteur de la fenêtre si elle est plus haute (le volet a
-- l'échelle de la fenêtre : mêmes unités).
function Dock:Size()
    local size = self:Settings().size
    if size then
        return size[1], size[2]
    end
    local height = self.frame and self.frame:GetHeight()
    return WIDTH, math.max(HEIGHT, type(height) == "number" and height or 0)
end

-- Pose le volet : là où le joueur l'a déplacé, sinon contre le bord droit de
-- la fenêtre (le gauche quand l'écran n'a plus de place à droite), en haut
-- aligné sur elle. Même échelle et même couche que la fenêtre.
function Dock:Place()
    if self.spec.free then
        return self:PlaceFree()
    end
    local frame, panel = self.frame, self.panel
    local parentScale = UIParent:GetEffectiveScale()
    local frameScale = frame:GetEffectiveScale()
    if parentScale and frameScale and parentScale > 0 then
        panel:SetScale(frameScale / parentScale)
    end
    local strata = frame:GetFrameStrata()
    if strata then
        panel:SetFrameStrata(strata)
    end
    -- Au-dessus de la fenêtre et de son cadre (la carte agrandie le recouvrirait).
    local _, close = TitleButtons(frame)
    panel:SetFrameLevel(math.min(9000, math.max(Level(frame), Level(close)) + 10))
    panel:ClearAllPoints()
    local width, height = self:Size()
    panel:SetSize(width, height)
    local offset = self:Settings().offset
    if offset then
        panel:SetPoint("TOPLEFT", frame, "TOPRIGHT", offset[1], offset[2])
        self.side = "moved"
        return
    end
    local side = "right"
    local right, screen = frame:GetRight(), UIParent:GetRight()
    if right and screen and frameScale and parentScale
        and right * frameScale + width * frameScale > screen * parentScale then
        side = "left"
    end
    -- Pas de place à gauche non plus (carte agrandie) : dans la fenêtre, contre son bord droit.
    local left = frame:GetLeft()
    if side == "left" and left and frameScale and left * frameScale < width * frameScale then
        side = "inside"
    end
    local gap = GAP + (self.spec.gap and self.spec.gap(frame, panel) or 0)
    if side == "inside" then
        panel:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -GAP, -INSIDE_TOP)
        local frameHeight = frame:GetHeight()
        if type(frameHeight) == "number" and frameHeight > 0 then
            panel:SetHeight(math.min(height, frameHeight - INSIDE_TOP - GAP))
        end
    elseif side == "left" then
        panel:SetPoint("TOPRIGHT", frame, "TOPLEFT", -GAP, 0)
    else
        panel:SetPoint("TOPLEFT", frame, "TOPRIGHT", gap, 0)
    end
    self.side = side
end

-- Volet libre : là où le joueur l'a posé (coin haut gauche, en unités de
-- l'interface), sinon au milieu de l'écran.
function Dock:PlaceFree()
    local panel = self.panel
    panel:SetScale(1)
    panel:ClearAllPoints()
    panel:SetSize(self:Size())
    local point = self:Settings().point
    if point then
        panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", point[1], point[2])
        self.side = "moved"
    else
        panel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        self.side = "center"
    end
end

-- Curseur dans les unités du volet.
local function Cursor(panel)
    local x, y = GetCursorPosition()
    local scale = panel:GetEffectiveScale()
    scale = type(scale) == "number" and scale > 0 and scale or 1
    return x / scale, y / scale
end

local function Clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

-- La poignée prise : le volet suit la souris, de ce qu'elle a bougé depuis le clic.
function Dock:StartResize()
    local panel = self.panel
    local x, y = Cursor(panel)
    local width, height = panel:GetWidth(), panel:GetHeight()
    if type(width) ~= "number" or type(height) ~= "number" then
        width, height = self:Size()
    end
    self.sizing = { x = x, y = y, width = width, height = height }
    self.grip:SetScript("OnUpdate", function() self:Resize() end)
end

function Dock:Resize()
    local sizing = self.sizing
    if not sizing then
        return
    end
    -- Bouton relâché hors de la poignée : fini.
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
        return self:EndResize()
    end
    local x, y = Cursor(self.panel)
    -- Vers la droite, plus large ; vers le bas (y décroît), plus haut.
    self.panel:SetSize(Clamp(sizing.width + x - sizing.x, MIN_WIDTH, MAX_WIDTH),
        Clamp(sizing.height + sizing.y - y, MIN_HEIGHT, MAX_HEIGHT))
end

function Dock:EndResize()
    if not self.sizing then
        return
    end
    self.sizing = nil
    self.grip:SetScript("OnUpdate", nil)
    self:SaveSize()
end

-- La poignée relâchée : la taille est gardée pour cette fenêtre.
function Dock:SaveSize()
    local width, height = self.panel:GetWidth(), self.panel:GetHeight()
    if type(width) == "number" and type(height) == "number" and width > 0 and height > 0 then
        self:Settings().size = { math.floor(width + 0.5), math.floor(height + 0.5) }
    end
    if self:HasPlace() then
        self:Place()
    end
    self:Draw()
end

-- Le volet a de quoi se poser : sa fenêtre, ou l'écran pour un volet libre.
function Dock:HasPlace()
    return self.panel ~= nil and (self.frame ~= nil or self.spec.free == true)
end

-- Double-clic sur la poignée : la taille d'office.
function Dock:ResetSize()
    self:Settings().size = nil
    if self:HasPlace() then
        self:Place()
        self:Draw()
    end
end

-- La fenêtre du jeu s'ouvre : l'oreille, et le volet s'il est voulu.
-- Renvoie faux tant que la fenêtre n'est pas chargée.
function Dock:Attach()
    local frame = self.spec.frame()
    if not frame then
        return false
    end
    self.frame = frame
    if not self.panel then
        self:Build(frame)
    end
    self:PlaceEar()
    self.ear:Show()
    if self:IsWanted() then
        self.panel:Show()
        self:Place()
        self:Draw()
    end
    return true
end

function Dock:Detach()
    if self.panel then
        self.panel:Hide()
    end
end

function Dock:IsShown()
    return self.panel ~= nil and self.panel:IsShown()
end

function Dock:Toggle()
    if self.spec.free then
        return self:ToggleFree()
    end
    local settings = self:Settings()
    -- Fenêtre pas encore ouverte : le choix vaudra à sa prochaine ouverture.
    if not (self.panel and self.frame and self.frame:IsShown()) then
        settings.shown = not self:IsWanted()
        return
    end
    if self:IsShown() then
        settings.shown = false
        self.panel:Hide()
    else
        settings.shown = true
        self.panel:Show()
        self:Place()
        self:Draw()
    end
end

-- Volet libre : il s'ouvre devant les fenêtres du jeu, ou se ferme. Fermé à
-- chaque connexion, comme les fenêtres du jeu.
function Dock:ToggleFree()
    if self:IsShown() then
        self.panel:Hide()
        return
    end
    if not self.panel then
        self:Build(nil)
    end
    self.panel:Show()
    self.panel:Raise()
    self:Place()
    self:Draw()
end

function Dock:Select(name)
    self:Settings().view = name
    self.list.offset = 0
    self:Draw()
end

-- Le volet vient d'être posé à la souris : sa place est gardée par rapport
-- au coin haut droit de la fenêtre, pour qu'il la suive.
function Dock:SaveOffset()
    if self.spec.free then
        return self:SaveFreePoint()
    end
    local frame, panel = self.frame, self.panel
    local frameScale, scale = frame:GetEffectiveScale(), panel:GetEffectiveScale()
    local left, top, right, frameTop = panel:GetLeft(), panel:GetTop(), frame:GetRight(), frame:GetTop()
    if not (frameScale and scale and scale > 0 and left and top and right and frameTop) then
        return
    end
    self:Settings().offset = { (left * scale - right * frameScale) / scale, (top * scale - frameTop * frameScale) / scale }
    -- Le jeu ne garde pas la place lui-même : c'est la nôtre qui compte.
    if panel.SetUserPlaced then
        panel:SetUserPlaced(false)
    end
    self:Place()
end

-- Volet libre posé à la souris : son coin haut gauche est gardé (il est à
-- l'échelle de l'interface, ses unités sont celles de l'écran de l'interface).
function Dock:SaveFreePoint()
    local panel = self.panel
    local left, top = panel:GetLeft(), panel:GetTop()
    if type(left) == "number" and type(top) == "number" then
        self:Settings().point = { math.floor(left + 0.5), math.floor(top + 0.5) }
    end
    if panel.SetUserPlaced then
        panel:SetUserPlaced(false)
    end
    self:Place()
end

-- Maj+clic sur l'oreille : le volet revient contre la fenêtre (au milieu
-- de l'écran pour un volet libre).
function Dock:ResetPlace()
    local settings = self:Settings()
    settings.offset, settings.point = nil, nil
    if self:HasPlace() then
        self:Place()
    end
end

local function SetActions(buttons, actions)
    for i, button in ipairs(buttons) do
        local action = actions[i]
        if action then
            Kit.SetAction(button, { icon = action.icon, color = action.color or Kit.GOLD, tip = action.tip,
                onClick = action.onClick })
        else
            button.onClick = nil
            button:Hide()
        end
    end
end

-- À gauche des [count] actions du pied, le premier des textes [notes] qui
-- tient entre l'état et elles ; aucun si le volet est trop étroit. Sur deux
-- lignes, il reste sous le total.
function Dock:SetNote(notes, count)
    local note = self.note
    note:SetText("")
    if not notes or count == 0 then
        return
    end
    local width = self.panel:GetWidth()
    if type(width) ~= "number" or width <= 0 then
        width = self:Size()
    end
    local right = 26 + (count - 1) * 24 + 18 + 8
    local room = width - right - 14 - (self.status:GetStringWidth() or 0) - 12
    for _, text in ipairs(notes) do
        note:SetText(text)
        if (note:GetStringWidth() or 0) <= room then
            note:ClearAllPoints()
            note:SetPoint("BOTTOMRIGHT", self.panel, "BOTTOMRIGHT", -right, text:find("\n", 1, true) and 6 or 14)
            return
        end
    end
    note:SetText("")
end

-- Hôtel utilisé et âge de ses prix les plus récents.
local function StatusText()
    local house = ns.ActiveHouse and ns.ActiveHouse()
    if not house then
        return ""
    end
    local text = ns.HouseShortLabel(house)
    local at = ns.PricesAt(house)
    if at then
        text = text .. " · " .. format(T("prix %s", "prices %s", "Preise %s", "precios %s", "preços %s", "prezzi %s"),
            ns.Age(time() - at))
    end
    return text
end

-- Lignes qui tiennent dans la hauteur du volet, au-dessus du pied haut de [footer].
local function VisibleRows(panel, footer)
    local height = panel:GetHeight()
    if not height or height <= 0 then
        return MAX_ROWS
    end
    return math.max(1, math.floor((height + ROWS_TOP - footer) / Kit.ROW_HEIGHT))
end

function Dock:Draw()
    if not self:IsShown() then
        return
    end
    local name, view = self:View()
    self.tabs:Select(name)
    -- Ce qui dépasse de la fenêtre (onglets des métiers) se place après son
    -- ouverture ; pas pendant qu'on agrandit le volet.
    if self.spec.gap and not self.sizing then
        self:Place()
    end
    -- La ligne d'aide de la fenêtre (vente à l'hôtel) ; sans elle, le pied
    -- est plus bas et les lignes de la vue prennent sa place.
    local extra = self.spec.extra and self.spec.extra()
    local footer = extra and extra.text and extra.text ~= "" and FOOTER_HEIGHT or FOOTER_SHORT
    self.footer = footer
    self.content:SetPoint("BOTTOMRIGHT", self.panel, "BOTTOMRIGHT", -12, footer)
    if view.Build and not self.customs[name] then
        self.customs[name] = view.Build(self.content, self.context)
    end
    for other, frame in pairs(self.customs) do
        frame:SetShown(other == name)
    end
    if view.Build then
        self.list:Set({}, 0)
        self.empty:SetText("")
        view.Draw(self.customs[name], self.context)
    else
        local entries = view.Rows(self.context)
        self.list:Set(entries, VisibleRows(self.panel, footer))
        self.empty:SetText(#entries == 0 and view.Empty and view.Empty(self.context) or "")
    end
    local total, actions, notes = nil, {}, nil
    if view.Footer then
        total, actions, notes = view.Footer(self.context)
    end
    self.total:SetText(total or "")
    local all = {}
    for _, action in ipairs(self.spec.actions and self.spec.actions() or {}) do
        all[#all + 1] = action
    end
    for _, action in ipairs(actions or {}) do
        all[#all + 1] = action
    end
    SetActions(self.footerActions, all)
    -- Vide, la ligne d'aide est cachée : elle prendrait les clics de la dernière ligne de la vue.
    self.extra:SetShown(footer == FOOTER_HEIGHT)
    self.extra.text:SetText(extra and extra.text or "")
    self.extra.tip = extra and extra.tip
    self.status:SetText(StatusText())
    self:SetNote(notes, math.min(#all, #self.footerActions))
end

-- Redessine les volets ouverts dont la vue écoute [event].
local function Changed(event)
    for _, dock in pairs(docks) do
        if dock:IsShown() then
            local _, view = dock:View()
            for _, wanted in ipairs(view.events or {}) do
                if wanted == event then
                    dock:Refresh()
                    break
                end
            end
        end
    end
end

for _, event in ipairs({ "LIST_CHANGED", "PRICES_CHANGED", "INVENTORY_CHANGED", "GEAR_CHANGED", "PLAN_CHANGED",
    "PROFESSION_CHANGED" }) do
    ns.Listen(event, function() Changed(event) end)
end

-- Un nom ou une icône d'objet arrive du serveur du jeu.
ns.On("GET_ITEM_INFO_RECEIVED", function()
    for _, dock in pairs(docks) do
        if dock:IsShown() then
            dock:Refresh()
        end
    end
end)

-- Tous les volets ouverts se redessinent (aide à la vente, relevé…).
function ns.RefreshDocks()
    for _, dock in pairs(docks) do
        if dock:IsShown() then
            dock:Refresh()
        end
    end
end
