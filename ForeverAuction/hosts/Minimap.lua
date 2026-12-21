-- Forever Auction : le bouton de la minimap. Un clic ouvre ou ferme, partout,
-- un volet libre aux onglets du volet de l'hôtel des ventes (Liste,
-- Équipement, Métiers, Donjon / Raid, Tendances). Loin de l'hôtel des
-- ventes, cliquer un objet ne le cherche pas et le relevé complet n'est pas
-- là : ils demandent la fenêtre de l'hôtel.
--
-- Le bouton a la forme de ceux de la minimap du jeu (bordure ronde, fond
-- sombre), avec l'icône de l'oreille, entière : ni recadrée ni découpée en
-- rond (EllesmereUI recadre lui-même l'icône dans son tiroir, et la découpe
-- en rond la déformait). On le tire le long du bord de la minimap ; sa place est gardée
-- (ForeverAuctionDB.minimap.angle). Son nom, sans chiffre à la fin, laisse
-- les addons qui rangent les boutons de la minimap (EllesmereUI) le prendre.
--
-- Seul fichier qui touche à Minimap : il y pose son bouton, sans rien y modifier.
local _, ns = ...
local T = ns.T
local Kit = ns.Kit

local ICON = "Interface\\AddOns\\ForeverAuction\\Icon"
local ANGLE = 200      -- place d'office, en degrés (0 : à droite, 90 : en haut) : en bas à gauche
local OUTSIDE = 5      -- le centre du bouton, au-delà du bord de la minimap
local MINIMAP_SIZE = 140

local button

local dock = ns.Dock.Create("minimap", {
    free = true,
    -- Les onglets de l'hôtel des ventes, dans le même ordre.
    views = ns.Dock.Get("auction").spec.views,
})

local function Settings()
    ForeverAuctionDB = ForeverAuctionDB or {}
    ForeverAuctionDB.minimap = ForeverAuctionDB.minimap or {}
    return ForeverAuctionDB.minimap
end

local function Number(value, default)
    return type(value) == "number" and value or default
end

-- Pose le bouton sur le bord de la minimap, à [angle] degrés : sur le
-- cercle d'une minimap ronde, sur le bord du carré sinon.
local function Place(angle)
    local radians = math.rad(angle)
    local x, y = math.cos(radians), math.sin(radians)
    local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
    if shape ~= "ROUND" then
        local far = math.max(math.abs(x), math.abs(y))
        x, y = x / far, y / far
    end
    local width = Number(Minimap:GetWidth(), MINIMAP_SIZE)
    local height = Number(Minimap:GetHeight(), MINIMAP_SIZE)
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x * (width / 2 + OUTSIDE), y * (height / 2 + OUTSIDE))
end

-- Le bouton tiré : il suit la souris autour de la minimap.
local function Follow()
    local centerX, centerY = Minimap:GetCenter()
    local x, y = GetCursorPosition()
    local scale = Number(Minimap:GetEffectiveScale(), 1)
    if type(centerX) ~= "number" or type(centerY) ~= "number" or type(x) ~= "number" or scale <= 0 then
        return
    end
    local angle = math.deg(math.atan2(y / scale - centerY, x / scale - centerX)) % 360
    Settings().angle = angle
    Place(angle)
end

local function Tip()
    return "Forever Auction\n"
        .. T("Clic : ouvrir ou fermer le volet", "Click: open or close the panel",
            "Klick: Seitenleiste öffnen oder schließen", "Clic: abrir o cerrar el panel",
            "Clique: abrir ou fechar o painel", "Clic: apri o chiudi il pannello")
        .. "\n" .. ns.GREY
        .. T("Maj+clic : le remettre au milieu de l'écran", "Shift+click: put it back in the middle of the screen",
            "Umschalt+Klick: wieder in die Bildschirmmitte setzen", "Mayús+clic: volver a ponerlo en el centro de la pantalla",
            "Shift+clique: recolocá-lo no centro da tela", "Maiusc+clic: rimetterlo al centro dello schermo")
        .. "\n"
        .. T("Tirer : déplacer ce bouton autour de la minimap", "Drag: move this button around the minimap",
            "Ziehen: diese Schaltfläche um die Minikarte verschieben", "Arrastrar: mover este botón alrededor del minimapa",
            "Arrastar: mover este botão em volta do minimapa", "Trascina: sposta questo pulsante attorno alla minimappa")
        .. "|r"
end

local function Build()
    button = CreateFrame("Button", "ForeverAuctionMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    -- Mesures des boutons de la minimap du jeu : le client qui a le menu des
    -- addons (AddonCompartmentFrame) les centre, avec une bordure plus petite.
    if AddonCompartmentFrame then
        background:SetSize(24, 24)
        background:SetPoint("CENTER", button, "CENTER", 0, 0)
        icon:SetSize(18, 18)
        icon:SetPoint("CENTER", button, "CENTER", 0, 0)
        border:SetSize(50, 50)
    else
        background:SetSize(20, 20)
        background:SetPoint("TOPLEFT", button, "TOPLEFT", 7, -5)
        icon:SetSize(17, 17)
        icon:SetPoint("TOPLEFT", button, "TOPLEFT", 7, -6)
        border:SetSize(53, 53)
    end
    button.icon = icon

    button:SetScript("OnClick", function()
        if IsShiftKeyDown and IsShiftKeyDown() then
            dock:ResetPlace()
            if not dock:IsShown() then
                dock:Toggle()
            end
            return
        end
        dock:Toggle()
    end)
    button:SetScript("OnDragStart", function(self)
        self:LockHighlight()
        GameTooltip:Hide()
        self:SetScript("OnUpdate", Follow)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        self:UnlockHighlight()
    end)
    -- La minimap est près du bord droit de l'écran : l'infobulle à gauche.
    button:SetScript("OnEnter", function(self) Kit.ShowTip(self, Tip(), "ANCHOR_LEFT") end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ns.minimapButton = button
end

ns.On("PLAYER_LOGIN", function()
    if not Minimap or button then
        return
    end
    Build()
    Place(Number(Settings().angle, ANGLE))
    button:Show()
end)
