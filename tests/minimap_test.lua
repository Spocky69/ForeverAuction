-- Tests du bouton de la minimap : il ouvre partout un volet libre aux
-- onglets du volet de l'hôtel des ventes.

-- Halariel : 20 étoffes de lin pour l'équipement.
local LIST = "FA1/eu/111/p1=Halariel;l1.g=1zx*k"

local function Start(options)
    options = options or {}
    local game = Game.start({ now = NOW, db = options.db, addons = { ForeverAuction_PrixEU = Europe() } })
    game.itemNames[2589] = "Étoffe de lin"
    game:login()
    return game
end

local function StartWithList()
    local game = Start()
    game:slash("import")
    game:paste(WithCheck(LIST))
    game:click(ForeverAuction.importButtons.replace)
    return game
end

local function Texts(rows)
    local texts = {}
    for _, row in ipairs(rows) do
        texts[#texts + 1] = row.text
    end
    return table.concat(texts, " | ")
end

local function Round(value)
    return math.floor(value + 0.5)
end

test("le bouton est posé sur le bord de la minimap, en bas à gauche d'office", function()
    Start()
    local button = ForeverAuctionMinimapButton
    expectEqual(button.shown, true)
    local point = button.points[1]
    expectEqual(point[1], "CENTER")
    expectEqual(point[2], Minimap)
    -- Minimap de 140 : le centre du bouton à 75 du sien, à 200 degrés.
    expectEqual(Round(point[4]), -70)
    expectEqual(Round(point[5]), -26)
    -- Un nom sans chiffre à la fin : EllesmereUI le range avec les autres boutons.
    expectEqual(button:GetName():match("%d$"), nil)
    expectContains(ForeverAuction.minimapButton == button and "oui" or "non", "oui")
end)

test("le bouton montre l'icône de l'oreille, entière : ni recadrée ni découpée en rond", function()
    local game = Start()
    local icon = ForeverAuctionMinimapButton.icon
    expectEqual(icon.file, "Interface\\AddOns\\ForeverAuction\\Icon")
    expectEqual(rawget(icon, "texCoord"), nil)
    expectEqual(rawget(icon, "mask"), nil)
    -- La même que l'oreille, dans la barre de titre de l'hôtel des ventes.
    game:openAuctionHouse("Alliance")
    expectEqual(game:dock("auction").ear.texture.file, icon.file)
    -- Cliquée ou tirée, l'icône ne change pas (EllesmereUI la recadre dans son tiroir).
    local button = ForeverAuctionMinimapButton
    for _, script in ipairs({ "OnMouseDown", "OnMouseUp", "OnDragStart", "OnDragStop" }) do
        if button.scripts[script] then
            button.scripts[script](button)
        end
    end
    button:SetScript("OnUpdate", nil)
    expectEqual(rawget(icon, "texCoord"), nil)
end)

test("sur une minimap carrée, le bouton longe le bord du carré", function()
    GetMinimapShape = function() return "SQUARE" end
    Start()
    local point = ForeverAuctionMinimapButton.points[1]
    GetMinimapShape = nil
    expectEqual(point[4], -75)
    expectEqual(Round(point[5]), -27)
end)

test("tiré, le bouton suit la souris autour de la minimap ; sa place est gardée", function()
    Start()
    local button = ForeverAuctionMinimapButton
    Minimap.GetCenter = function() return 500, 400 end
    Minimap.GetEffectiveScale = function() return 2 end
    -- En pixels d'écran : (500, 500) en unités de la minimap, juste au-dessus d'elle.
    GetCursorPosition = function() return 1000, 1000 end
    button.scripts.OnDragStart(button)
    button.scripts.OnUpdate(button)
    GetCursorPosition = nil
    expectEqual(Round(ForeverAuctionDB.minimap.angle), 90)
    expectEqual(Round(button.points[1][4]), 0)
    expectEqual(button.points[1][5], 75)
    button.scripts.OnDragStop(button)
    expectEqual(button.scripts.OnUpdate, nil, "relâché : le bouton ne suit plus la souris")
    Start({ db = ForeverAuctionDB })
    expectEqual(ForeverAuctionMinimapButton.points[1][5], 75, "à la connexion suivante, il revient là")
end)

test("un clic ouvre partout le volet aux onglets de l'hôtel des ventes ; un autre clic ou Échap le ferme", function()
    local game = Start()
    local button = ForeverAuctionMinimapButton
    game:click(button)
    local dock = game:dock("minimap")
    expectEqual(dock:IsShown(), true)
    local auction = game:dock("auction")
    expectEqual(table.concat(dock.spec.views, ","), table.concat(auction.spec.views, ","))
    for _, name in ipairs({ "list", "gear", "craft", "prep", "trends" }) do
        expectEqual(dock.tabs.buttons[name] ~= nil, true, name)
    end
    expectEqual(dock.tabs.buttons.list.selected, true)
    -- Seul à l'écran : au milieu, à l'échelle de l'interface, sans oreille.
    local point = dock.panel.points[1]
    expectEqual(point[1], "CENTER")
    expectEqual(point[2], UIParent)
    expectEqual(dock.ear, nil)
    local escape = false
    for _, name in ipairs(UISpecialFrames) do
        escape = escape or name == "ForeverAuctionDock_minimap"
    end
    expectEqual(escape, true, "Échap le ferme")
    game:click(button)
    expectEqual(dock:IsShown(), false)
    -- Ouvert, puis fermé à la connexion suivante, comme les fenêtres du jeu.
    game:click(button)
    Start({ db = ForeverAuctionDB })
    expectEqual(ForeverAuction.Dock.Get("minimap"):IsShown(), false)
end)

test("la liste du volet libre est celle de l'hôtel des ventes ; loin de lui, cliquer un objet ne cherche rien", function()
    local game = StartWithList()
    game:openAuctionHouse("Alliance")
    local atAuction = game:entries("auction")
    local texts = Texts(atAuction)
    expectContains(texts, "Étoffe de lin")
    expectEqual(type(atAuction[3].onClick), "function", "à l'hôtel, un clic cherche l'objet")
    game:closeAuctionHouse()
    game:click(ForeverAuctionMinimapButton)
    local rows = game:entries("minimap")
    expectEqual(Texts(rows), texts)
    expectEqual(rows[3].onClick, nil)
end)

test("dans le volet libre, chaque onglet se dessine, et l'onglet choisi est gardé", function()
    local game = StartWithList()
    WearTestGear(game)
    game:click(ForeverAuctionMinimapButton)
    local dock = game:dock("minimap")
    for _, name in ipairs(dock.spec.views) do
        game:click(dock.tabs.buttons[name])
        game:runTimers()
        expectEqual(dock.tabs.buttons[name].selected, true, name)
    end
    expectEqual(dock.customs.gear ~= nil, true, "la poupée de l'équipement")
    expectEqual(ForeverAuctionDB.dock.hosts.minimap.view, "trends")
end)

test("le volet libre se pose à la souris, garde sa place ; Maj+clic sur le bouton le remet au milieu", function()
    local game = Start()
    local button = ForeverAuctionMinimapButton
    game:click(button)
    local dock = game:dock("minimap")
    local panel = dock.panel
    panel.GetLeft = function() return 120.4 end
    panel.GetTop = function() return 700 end
    panel.scripts.OnDragStop(panel)
    local saved = ForeverAuctionDB.dock.hosts.minimap.point
    expectEqual(saved[1], 120)
    expectEqual(saved[2], 700)
    local point = panel.points[1]
    expectEqual(point[1], "TOPLEFT")
    expectEqual(point[2], UIParent)
    expectEqual(point[3], "BOTTOMLEFT")
    expectEqual(point[4], 120)
    expectEqual(point[5], 700)
    -- Fermé puis rouvert : à la même place.
    game:click(button)
    game:click(button)
    expectEqual(panel.points[1][1], "TOPLEFT")
    -- Volet fermé, Maj+clic : rouvert, au milieu.
    game:click(button)
    IsShiftKeyDown = function() return true end
    game:click(button)
    IsShiftKeyDown = nil
    expectEqual(dock:IsShown(), true)
    expectEqual(panel.points[1][1], "CENTER")
    expectEqual(ForeverAuctionDB.dock.hosts.minimap.point, nil)
end)

test("la poignée agrandit aussi le volet libre, qui garde sa taille", function()
    local game = Start()
    game:click(ForeverAuctionMinimapButton)
    local dock = game:dock("minimap")
    local panel, grip = dock.panel, dock.grip
    local w, h = 400, 600
    panel.GetWidth = function() return w end
    panel.GetHeight = function() return h end
    panel.SetSize = function(_, width, height) w, h = width, height end
    local x, y = 100, 600
    GetCursorPosition = function() return x, y end
    IsMouseButtonDown = function() return true end
    grip.scripts.OnMouseDown(grip, "LeftButton")
    x, y = 200, 500
    grip.scripts.OnUpdate(grip)
    grip.scripts.OnMouseUp(grip)
    GetCursorPosition, IsMouseButtonDown = nil, nil
    expectEqual(ForeverAuctionDB.dock.hosts.minimap.size[1], 500)
    expectEqual(ForeverAuctionDB.dock.hosts.minimap.size[2], 700)
    expectEqual(panel.points[1][1], "CENTER", "toujours au milieu")
end)
