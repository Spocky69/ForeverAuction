-- Forever Auction : la fenêtre de l'addon. Il n'y en a qu'une à l'écran, avec
-- tous les onglets (demandé le 26 décembre 2026 : chaque fenêtre du jeu avait
-- la sienne, et elles se recouvraient).
--
-- En haut, un onglet en icône par vue ; au milieu, les lignes de la vue
-- choisie ; en bas, son total, ses actions, l'hôtel utilisé et l'âge des prix.
--
-- Une fenêtre du jeu (hôtel des ventes, métiers, personnage, recherche de
-- groupe, carte) s'inscrit avec ns.Dock.Create (hosts/*.lua) et prévient quand
-- elle s'ouvre et se ferme. La fenêtre de l'addon se pose à droite d'elle ;
-- quand plusieurs sont ouvertes, à droite de celle qui est le plus à droite,
-- pour n'en recouvrir aucune, et elle suit si on les déplace. Elle s'ouvre avec
-- les fenêtres du jeu qui la veulent :
-- l'oreille, un bouton à l'icône de l'addon dans leur barre de titre, l'ouvre
-- et la ferme, et le choix est gardé par fenêtre. Ce que les fenêtres ouvertes
-- apportent aux vues (acheter, choisir une recette…) vaut quel que soit
-- l'endroit où elle est posée.
--
-- Ouverte par le bouton de la minimap sans fenêtre du jeu à côté, elle est
-- libre : au milieu de l'écran d'office, à l'échelle de l'interface, et Échap
-- la ferme comme une fenêtre du jeu.
--
-- C'est un cadre à part : aucun cadre de Blizzard n'est modifié ni ancré à lui.
-- On l'attrape par sa barre de titre (ou un bord) pour le poser ailleurs : sa
-- place est gardée par rapport à la fenêtre du jeu, qu'il suit toujours ;
-- Maj+clic sur l'oreille le remet contre elle. Un clic le passe devant les
-- autres fenêtres. Sa taille est la même partout (400 x 600 d'office, plus
-- haut si la fenêtre du jeu l'est) ; la poignée en bas à droite l'agrandit, un
-- double-clic sur elle rend la taille d'office.
--
-- Une vue (views/*.lua) est une table de ns.Views : { icon, Title(), events,
-- Rows(context), Empty(context), Footer(context) }. Footer renvoie le total,
-- les actions et, à leur gauche, ce qu'elles font : des textes du plus long au
-- plus court, le premier qui tient est affiché. Rows renvoie des lignes au
-- format de Kit. Une vue qui a sa propre mise en page (la poupée de
-- l'équipement) donne Build(parent, context), appelé une fois, et Draw(frame,
-- context) à la place de Rows.
local _, ns = ...
local T = ns.T
local Kit = ns.Kit

local format = string.format

local VIEWS = { "list", "gear", "craft", "prep", "trends" }   -- les onglets, dans l'ordre
local WIDTH, GAP = 400, 2
local HEIGHT = 600          -- hauteur d'office (celle de la fenêtre du jeu si elle est plus haute)
local MIN_WIDTH, MIN_HEIGHT = 360, 540
local MAX_WIDTH, MAX_HEIGHT = 900, 1200
local INSIDE_TOP = 28       -- dans une fenêtre qui prend l'écran : sous sa barre de titre
local SNAP = 24             -- lâchée à moins que ça de sa place d'office, elle s'y remet
local FOLLOW = 0.2          -- secondes entre deux vérifications de sa place
local MAX_ROWS = 60
local ROWS_TOP = -58        -- première ligne, sous les onglets
local FOOTER_HEIGHT = 66    -- total, aide de la fenêtre du jeu, état
local FOOTER_SHORT = 46     -- total et état seuls : sans aide, les lignes descendent
local ICON = "Interface\\AddOns\\ForeverAuction\\Icon"
local NAME = "ForeverAuctionDock"
-- Couches d'affichage du jeu, de bas en haut.
local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7,
    TOOLTIP = 8 }

-- La fenêtre : panel (son cadre), host (la fenêtre du jeu contre laquelle elle
-- est, ou nil), pinned (ouverte par la minimap : elle reste sans fenêtre du
-- jeu), view (l'onglet affiché, s'il n'est pas le dernier choisi).
local Dock = { context = {} }
ns.Dock = Dock

local hosts, byName = {}, {}   -- fenêtres du jeu inscrites
local openings = 0             -- numéro de la dernière ouverte

-- Jusqu'à la 1.2.0, chaque fenêtre du jeu avait son volet, avec son onglet, sa
-- taille et sa place : la fenêtre unique prend l'onglet et la taille de l'hôtel
-- des ventes d'abord, et repart contre les fenêtres du jeu (les places, choisies
-- pour des volets séparés et d'une autre taille, la posaient sur l'hôtel).
local MERGED = 3   -- à augmenter pour repartir une fois des places d'office

local function Merge(db)
    for _, name in ipairs({ "auction", "professions", "minimap", "character", "groupfinder", "worldmap" }) do
        local old = db.hosts[name]
        if old then
            db.view = db.view or old.view
            db.size = db.size or old.size
            old.view, old.size, old.side, old.offset = nil, nil, nil, nil
        end
    end
    if db.hosts.minimap then
        db.point = db.hosts.minimap.point
        db.hosts.minimap = nil
    end
    db.single = MERGED
end

-- Réglages : ForeverAuctionDB.dock = { view, size = { largeur, hauteur },
-- point = { x, y }, hosts = { [fenêtre du jeu] = { shown, offset = { x, y } } },
-- folds = { [clé] = ouvert } } ; size : taille choisie à la poignée ; point :
-- coin haut gauche de la fenêtre libre à l'écran ; offset : celui de la fenêtre
-- déplacée, par rapport au coin haut droit de la fenêtre du jeu.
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
    if db.dock.single ~= MERGED then
        Merge(db.dock)
    end
    return db.dock
end

-- ---------------------------------------------------------------------------
-- Ce que les vues reçoivent

function Dock.context.IsOpen(key, default)
    local value = DB().folds[key]
    if value == nil then
        return default
    end
    return value
end

-- Fixe un pli sans redessiner (une recette dépliée d'office le reste).
function Dock.context.SetOpen(key, open)
    DB().folds[key] = open
end

function Dock.context.ToggleFold(key, open)
    DB().folds[key] = not open
    Dock:Refresh()
end

Dock.Refresh = ns.Once(function() Dock:Draw() end)

-- Une vue qui change son propre état (mode, fabrications) redessine toute la
-- fenêtre, pied compris.
function Dock.context.Refresh()
    Dock:Refresh()
end

-- Ce que les fenêtres du jeu ouvertes apportent aux vues (leurs noms sont
-- différents d'une fenêtre à l'autre) ; rien de celles qui sont fermées.
local function Gather()
    for _, host in ipairs(hosts) do
        for key, value in pairs(host.spec.context or {}) do
            Dock.context[key] = host.open and value or nil
        end
    end
end

-- ---------------------------------------------------------------------------
-- La fenêtre

-- Onglet affiché : celui de la fenêtre du jeu qui vient de s'ouvrir, sinon le
-- dernier choisi.
function Dock:View()
    local name = self.view or DB().view
    if not (name and ns.Views[name]) then
        name = VIEWS[1]
    end
    return name, ns.Views[name]
end

function Dock:Build()
    local panel = CreateFrame("Frame", NAME, UIParent, "BasicFrameTemplateWithInset")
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
        panel.CloseButton:HookScript("OnClick", function() self:Leave() end)
    end
    -- On l'attrape là où il n'y a pas de bouton (barre de titre, bords).
    panel:SetMovable(true)
    panel:SetClampedToScreen(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function()
        self.moving = true
        panel:StartMoving()
    end)
    panel:SetScript("OnDragStop", function()
        panel:StopMovingOrSizing()
        self.moving = nil
        self:SavePlace()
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
    for _, name in ipairs(VIEWS) do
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
    -- Un clic la passe devant les autres fenêtres, comme celles du jeu.
    panel:SetToplevel(true)
    local since = 0
    panel:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since >= FOLLOW then
            since = 0
            self:Follow()
        end
    end)
    -- Fermée, y compris par Échap (pas cachée avec toute l'interface).
    panel:HookScript("OnHide", function()
        if not panel:IsShown() then
            self:Forget()
        end
    end)
end

function Dock:IsShown()
    return self.panel ~= nil and self.panel:IsShown()
end

-- La fenêtre du jeu [host] compte pour la place : ouverte, qu'elle ouvre ou non
-- celle de l'addon d'office (sinon elle serait recouverte). La carte, qui prend
-- l'écran, ne compte que si le joueur l'y a appelée.
local function Counts(host)
    return host.open and (not host.spec.apart or host:IsWanted())
end

-- Une fenêtre du jeu qui la veut est ouverte.
local function AnyWanted()
    for _, host in ipairs(hosts) do
        if host.open and host:IsWanted() then
            return true
        end
    end
    return false
end

-- Bord d'un cadre en pixels de l'écran ; nil si on ne le lit pas.
local function Edge(frame, side)
    local at, scale = frame[side](frame), frame:GetEffectiveScale()
    return type(at) == "number" and type(scale) == "number" and at * scale or nil
end

-- La fenêtre du jeu contre laquelle se poser : la plus à droite de l'écran ;
-- sans leurs places, la dernière ouverte.
local function BestHost()
    local best, bestRight
    for _, host in ipairs(hosts) do
        if Counts(host) then
            local right = Edge(host.frame, "GetRight") or 0
            if not best or right > bestRight or (right == bestRight and host.opening > best.opening) then
                best, bestRight = host, right
            end
        end
    end
    return best
end

-- L'ouvre (ou la garde ouverte) à sa place, devant.
function Dock:Open()
    if not self.panel then
        self:Build()
    end
    self.panel:Show()
    self.host = BestHost()
    self:Place()
    self:ToFront()
    self:Draw()
    self:Settle()
end

-- Le jeu place ses fenêtres après avoir dit qu'elles s'ouvrent, et déplace
-- celles qui le sont déjà : à l'image suivante, elle se pose pour de bon.
Dock.Settle = ns.Once(function()
    if Dock:IsShown() and not Dock.moving then
        local host = BestHost()
        if host ~= Dock.host then
            Dock.host = host
            Dock:ToFront()
        end
        Dock:Place()
    end
end)

-- Les fenêtres du jeu bougent sans prévenir (déplacées par le joueur ou par un
-- autre addon) : si la plus à droite n'est plus la même, ou si la place
-- d'office a changé de côté, elle se repose. Rien à faire sinon : ancrée à la
-- fenêtre du jeu, elle la suit.
function Dock:Follow()
    if not self:IsShown() or self.moving or self.sizing then
        return
    end
    local host = BestHost()
    if host ~= self.host then
        self.host = host
        self:Place()
        self:ToFront()
        self:Draw()
    elseif host and not host:Settings().offset and self:Home() ~= self.placed then
        self:Place()
    end
end

function Dock:Forget()
    self.view, self.pinned, self.moving = nil, nil, nil
end

function Dock:Close()
    self.panel:Hide()
    self:Forget()
end

-- Fermée par le joueur (croix, oreille) : elle ne s'ouvrira plus avec la
-- fenêtre du jeu à côté de laquelle elle était.
function Dock:Leave()
    if self.host then
        self.host:Settings().shown = false
    end
    self:Close()
end

-- Bouton de la minimap : l'ouvre partout, ou la ferme. Fermée à chaque
-- connexion, comme les fenêtres du jeu.
function Dock:Toggle()
    if self:IsShown() then
        return self:Close()
    end
    self.pinned = true
    self:Open()
end

-- Un onglet choisi par le joueur : il est gardé.
function Dock:Select(name)
    DB().view = name
    self.view = name
    self.list.offset = 0
    self:Draw()
end

-- Montre l'onglet [name] si elle est ouverte, sans changer celui qui est gardé.
function Dock:Bring(name)
    if self:IsShown() and self:View() ~= name then
        self.view = name
        self.list.offset = 0
    end
    self:Refresh()
end

-- ---------------------------------------------------------------------------
-- Les fenêtres du jeu et leur oreille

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

local Host = {}
Host.__index = Host

-- Inscrit la fenêtre du jeu [name]. [spec] :
--   frame()      la fenêtre du jeu, ou nil tant qu'elle n'est pas chargée
--   home         l'onglet montré quand elle s'ouvre ; nil : il ne change pas
--   shown        ouvre la fenêtre de l'addon d'office (sinon, son oreille le fait)
--   apart        prend l'écran (la carte) : ne compte pour la place que si elle la veut
--   ear          { point, x, y } de l'oreille dans la fenêtre du jeu
--   gap(frame, panel)  ce qui dépasse à droite d'elle, en unités du panneau
--   context      ce qu'elle apporte aux vues (search…)
--   extra()      sa ligne d'aide au-dessus de l'état : { text, tip }, ou nil
--   actions()    ses actions dans le pied : { { icon, tip, onClick } }
function Dock.Create(name, spec)
    local host = setmetatable({ name = name, spec = spec, open = false, opening = 0 }, Host)
    hosts[#hosts + 1] = host
    byName[name] = host
    return host
end

function Dock.Get(name)
    return byName[name]
end

function Host:Settings()
    local db = DB()
    db.hosts[self.name] = db.hosts[self.name] or {}
    return db.hosts[self.name]
end

function Host:IsWanted()
    local shown = self:Settings().shown
    if shown == nil then
        return self.spec.shown == true
    end
    return shown
end

-- La fenêtre de l'addon vient contre celle-ci, sur son onglet.
function Host:Call()
    if self.spec.home then
        Dock.view = self.spec.home
    end
    Dock:Open()
end

-- La fenêtre du jeu s'ouvre : l'oreille, et la fenêtre de l'addon si elle la
-- veut. Renvoie faux tant que la fenêtre du jeu n'est pas chargée.
function Host:Attach()
    local frame = self.spec.frame()
    if not frame then
        return false
    end
    local arriving = not self.open
    self.frame, self.open = frame, true
    if not self.ear then
        self:BuildEar()
    end
    self:PlaceEar()
    self.ear:Show()
    if arriving then
        openings = openings + 1
        self.opening = openings
        if self:IsWanted() then
            self:Call()
        elseif Dock:IsShown() then
            Dock:Draw()
            Dock:Settle()   -- à droite de celle-ci aussi
        end
    end
    return true
end

-- La fenêtre du jeu se ferme : celle de l'addon va contre une autre qui est
-- ouverte, redevient libre si la minimap l'a ouverte, ou se ferme avec la
-- dernière qui la voulait.
function Host:Detach()
    self.open = false
    if not Dock:IsShown() then
        return
    end
    if not Dock.pinned and not AnyWanted() then
        return Dock:Close()
    end
    if Dock.host == self then
        Dock.host = BestHost()
        Dock:Place()
        Dock:ToFront()
    end
    Dock:Draw()
end

-- L'oreille : ferme la fenêtre de l'addon, ou l'amène ici.
function Host:Toggle()
    local settings = self:Settings()
    -- Fenêtre du jeu pas encore ouverte : le choix vaudra à sa prochaine ouverture.
    if not self.open then
        settings.shown = not self:IsWanted()
        return
    end
    if Dock:IsShown() and self:IsWanted() then
        -- Seul le choix de cette fenêtre du jeu change, pas celui d'une autre ouverte.
        settings.shown = false
        Dock:Close()
    else
        settings.shown = true
        self:Call()
    end
end

-- Maj+clic sur l'oreille : de nouveau contre la fenêtre du jeu.
function Host:ResetPlace()
    self:Settings().offset = nil
    if Dock:IsShown() then
        Dock:Place()
    end
end

function Host:BuildEar()
    local ear = CreateFrame("Button", nil, self.frame)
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

-- Pose l'oreille, au-dessus des boutons de la barre de titre (sous le cadre
-- de la carte, elle se voyait sans recevoir les clics). Refait à chaque
-- ouverture : la carte change de cadre en changeant de taille.
function Host:PlaceEar()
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

-- ---------------------------------------------------------------------------
-- Place et taille

-- Taille : celle choisie à la poignée, sinon 400 de large et 600 de haut, ou
-- la hauteur de la fenêtre du jeu si elle est plus haute (même échelle, donc
-- mêmes unités).
function Dock:Size()
    local size = DB().size
    if size then
        return size[1], size[2]
    end
    local height = self.host and self.host.frame:GetHeight()
    return WIDTH, math.max(HEIGHT, type(height) == "number" and height or 0)
end

-- Libre, elle est de celles qu'Échap ferme ; contre une fenêtre du jeu, elle
-- se ferme avec elle.
local function SetEscape(on)
    for i = #UISpecialFrames, 1, -1 do
        if UISpecialFrames[i] == NAME then
            if on then
                return
            end
            table.remove(UISpecialFrames, i)
        end
    end
    if on then
        tinsert(UISpecialFrames, NAME)
    end
end

-- Devant les fenêtres du jeu ouvertes : dans la plus haute de leurs couches,
-- au-dessus d'elles et de leur cadre (la carte agrandie la recouvrirait).
-- Seulement quand elle arrive : ensuite, la fenêtre cliquée passe devant.
function Dock:ToFront()
    local strata, level = "MEDIUM", 1
    for _, host in ipairs(hosts) do
        if host.open then
            local own = host.frame:GetFrameStrata()
            if (STRATA[own] or 0) > STRATA[strata] then
                strata = own
            end
            local _, close = TitleButtons(host.frame)
            level = math.max(level, Level(host.frame), Level(close))
        end
    end
    self.panel:SetFrameStrata(strata)
    self.panel:SetFrameLevel(math.min(9000, level + 10))
    self.panel:Raise()
end

-- Décalage d'office à droite de la fenêtre du jeu (les onglets des métiers).
local function Gap(host, panel)
    return GAP + (host.spec.gap and host.spec.gap(host.frame, panel) or 0)
end

-- Côté d'office contre la fenêtre du jeu [host], pour une largeur [width] : à
-- droite ("right") ; quand l'écran n'y a plus de place, à gauche ("left"), sauf
-- sur une autre fenêtre ouverte : alors au bord droit de l'écran, par-dessus
-- [host] le moins possible ("over") ; sans place à gauche non plus (carte
-- agrandie), dans la fenêtre ("inside").
local function Side(host, width)
    local right, left, screen = Edge(host.frame, "GetRight"), Edge(host.frame, "GetLeft"), Edge(UIParent, "GetRight")
    if not (right and screen) then
        return "right"
    end
    local scale = host.frame:GetEffectiveScale()
    local room = width * scale
    if right + Gap(host, Dock.panel) * scale + room <= screen then
        return "right"
    end
    for _, other in ipairs(hosts) do
        if other ~= host and Counts(other) then
            local edge = Edge(other.frame, "GetRight")
            if not left or not edge or edge > left - room then
                return "over"
            end
        end
    end
    return left and left < room and "inside" or "left"
end

-- Sa place d'office, en un texte : elle a changé quand le texte change.
function Dock:Home()
    local width = self:Size()
    return format("%s %d", Side(self.host, width), Gap(self.host, self.panel) + 0.5)
end

-- La pose : là où le joueur l'a déplacée, sinon contre le bord droit de la
-- fenêtre du jeu (ou l'autre, voir Side), en haut alignée sur elle, à la même
-- échelle.
function Dock:Place()
    local host, panel = self.host, self.panel
    SetEscape(host == nil)
    if not host then
        return self:PlaceFree()
    end
    local frame = host.frame
    local parentScale = UIParent:GetEffectiveScale()
    local frameScale = frame:GetEffectiveScale()
    if parentScale and frameScale and parentScale > 0 then
        panel:SetScale(frameScale / parentScale)
    end
    panel:ClearAllPoints()
    local width, height = self:Size()
    panel:SetSize(width, height)
    local offset = host:Settings().offset
    if offset then
        panel:SetPoint("TOPLEFT", frame, "TOPRIGHT", offset[1], offset[2])
        return
    end
    self.placed = self:Home()
    local side = Side(host, width)
    if side == "inside" then
        panel:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -GAP, -INSIDE_TOP)
        local frameHeight = frame:GetHeight()
        if type(frameHeight) == "number" and frameHeight > 0 then
            panel:SetHeight(math.min(height, frameHeight - INSIDE_TOP - GAP))
        end
    elseif side == "left" then
        panel:SetPoint("TOPRIGHT", frame, "TOPLEFT", -GAP, 0)
    elseif side == "over" then
        -- Le jeu la garde dans l'écran (SetClampedToScreen) ; la croix de la fenêtre reste libre.
        panel:SetPoint("TOPLEFT", frame, "TOPRIGHT", Gap(host, panel), -INSIDE_TOP)
    else
        panel:SetPoint("TOPLEFT", frame, "TOPRIGHT", Gap(host, panel), 0)
    end
end

-- Libre : là où le joueur l'a posée (coin haut gauche, en unités de
-- l'interface), sinon au milieu de l'écran.
function Dock:PlaceFree()
    local panel = self.panel
    panel:SetScale(1)
    panel:ClearAllPoints()
    panel:SetSize(self:Size())
    local point = DB().point
    if point then
        panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", point[1], point[2])
    else
        panel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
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

-- La poignée relâchée : la taille est gardée.
function Dock:SaveSize()
    local width, height = self.panel:GetWidth(), self.panel:GetHeight()
    if type(width) == "number" and type(height) == "number" and width > 0 and height > 0 then
        DB().size = { math.floor(width + 0.5), math.floor(height + 0.5) }
    end
    self:Place()
    self:Draw()
end

-- Double-clic sur la poignée : la taille d'office.
function Dock:ResetSize()
    DB().size = nil
    self:Place()
    self:Draw()
end

-- Sa place d'office, comme un décalage gardé (son coin haut gauche par rapport
-- au coin haut droit de la fenêtre du jeu, à la même échelle).
local function HomeOffset(host, panel, width)
    local side = Side(host, width)
    if side == "inside" then
        return -GAP - width, -INSIDE_TOP
    elseif side == "left" then
        local frameWidth = host.frame:GetWidth()
        return type(frameWidth) == "number" and -frameWidth - GAP - width or nil, 0
    elseif side == "over" then
        return nil
    end
    return Gap(host, panel), 0
end

-- Elle vient d'être posée à la souris : sa place est gardée par rapport au
-- coin haut droit de la fenêtre du jeu, pour qu'elle la suive ; libre, son
-- coin haut gauche à l'écran (elle est à l'échelle de l'interface).
function Dock:SavePlace()
    local panel, host = self.panel, self.host
    local left, top, scale = panel:GetLeft(), panel:GetTop(), panel:GetEffectiveScale()
    if type(left) ~= "number" or type(top) ~= "number" then
        return
    end
    if not host then
        DB().point = { math.floor(left + 0.5), math.floor(top + 0.5) }
    else
        local frame = host.frame
        local frameScale, right, frameTop = frame:GetEffectiveScale(), frame:GetRight(), frame:GetTop()
        if not (frameScale and scale and scale > 0 and right and frameTop) then
            return
        end
        local x, y = (left * scale - right * frameScale) / scale, (top * scale - frameTop * frameScale) / scale
        -- Lâchée tout près de sa place d'office : bien calée contre la fenêtre.
        local homeX, homeY = HomeOffset(host, panel, (self:Size()))
        local home = homeX and math.abs(x - homeX) <= SNAP and math.abs(y - homeY) <= SNAP
        host:Settings().offset = not home and { x, y } or nil
    end
    -- Le jeu ne garde pas la place lui-même : c'est la nôtre qui compte.
    if panel.SetUserPlaced then
        panel:SetUserPlaced(false)
    end
    self:Place()
end

-- Maj+clic sur le bouton de la minimap : de nouveau au milieu de l'écran, ou
-- contre la fenêtre du jeu à côté de laquelle elle est.
function Dock:ResetPlace()
    DB().point = nil
    if self:IsShown() then
        if self.host then
            self.host:Settings().offset = nil
        end
        self:Place()
    end
end

-- ---------------------------------------------------------------------------
-- Dessin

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
    Gather()
    local name, view = self:View()
    self.tabs:Select(name)
    -- Ce qui dépasse de la fenêtre du jeu (onglets des métiers) se place après
    -- son ouverture ; pas pendant qu'on agrandit ou qu'on déplace la nôtre.
    if self.host and self.host.spec.gap and not self.sizing and not self.moving then
        self:Place()
    end
    -- L'aide et les actions des fenêtres du jeu ouvertes (vente et relevé à
    -- l'hôtel) ; sans aide, le pied est plus bas et les lignes prennent sa place.
    local extra, all = nil, {}
    for _, host in ipairs(hosts) do
        if host.open then
            extra = extra or (host.spec.extra and host.spec.extra())
            for _, action in ipairs(host.spec.actions and host.spec.actions() or {}) do
                all[#all + 1] = action
            end
        end
    end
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

-- Redessine la fenêtre si la vue affichée écoute [event].
local function Changed(event)
    if not Dock:IsShown() then
        return
    end
    local _, view = Dock:View()
    for _, wanted in ipairs(view.events or {}) do
        if wanted == event then
            return Dock:Refresh()
        end
    end
end

for _, event in ipairs({ "LIST_CHANGED", "PRICES_CHANGED", "INVENTORY_CHANGED", "GEAR_CHANGED", "PLAN_CHANGED",
    "PROFESSION_CHANGED" }) do
    ns.Listen(event, function() Changed(event) end)
end

-- Un nom ou une icône d'objet arrive du serveur du jeu.
ns.On("GET_ITEM_INFO_RECEIVED", function() Dock:Refresh() end)
