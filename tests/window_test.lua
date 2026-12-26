-- Tests de la fenêtre unique de l'addon : une seule à l'écran quelles que
-- soient les fenêtres du jeu ouvertes, l'achat des composants à la quantité de
-- la recette, et la recette choisie des deux côtés.

-- 3447 : 18 étoffes et une fiole pour une potion ; 7836 : 3 objets 2453, plus
-- chère par point, donc après elle ; 7000 : grise.
local function Start(options)
    options = options or {}
    local data = Europe()
    data.houses[111].items = EncodeItems({
        { 2589, 37, 1200, nil, 50 }, { 858, 150, 30, nil, 140 }, { 2453, 1000, 100 },
    })
    data.vendor = Base36(3371) .. ":" .. Base36(4)
    local game = Game.start({ now = NOW, db = options.db, addons = { ForeverAuction_PrixEU = data } })
    game.itemNames[2589], game.itemNames[3371], game.itemNames[858] = "Étoffe de lin", "Fiole vide", "Potion"
    game.recipes = {
        [3447] = { name = "Potion", difficulty = 0, output = 858, reagents = { { 2589, 18 }, { 3371, 1 } } },
        [7836] = { name = "Huile", difficulty = 2, output = 2455, reagents = { { 2453, 3 } } },
        [7000] = { name = "Grise", difficulty = 3, output = 858, reagents = { { 2589, 1 } } },
    }
    game.bags[0] = { { 2589, 6 } }
    game:login()
    return game
end

-- Une fenêtre du jeu dont le bord droit est à [right].
local function At(frame, right)
    frame.GetRight = function() return right end
    frame.GetEffectiveScale = function() return 1 end
    -- Sans onglets de métiers qui dépassent.
    frame.ProfessionsOverviewTab, frame.rightProfessionTabs = false, {}
end

local function CloseProfession(game)
    ProfessionsFrame.shown = false
    game:fire("TRADE_SKILL_CLOSE")
    game:runTimers()
end

-- L'hôtel des ventes et les métiers ouverts ; la vue Métiers.
local function OpenBoth(game)
    At(AuctionHouseFrame, 800)
    At(ProfessionsFrame, 1500)
    game:openAuctionHouse("Alliance")
    game:openProfession()
    return game:dock().customs.craft
end

-- ---------------------------------------------------------------------------
-- Une seule fenêtre

test("hôtel des ventes, métiers et minimap : une seule fenêtre, avec tous les onglets", function()
    local built = 0
    local game = Start()
    local create = CreateFrame
    CreateFrame = function(kind, name, ...)
        if name and name:find("^ForeverAuctionDock") then
            built = built + 1
        end
        return create(kind, name, ...)
    end
    OpenBoth(game)
    CreateFrame = create
    expectEqual(built, 1)
    local dock = game:dock()
    for _, name in ipairs({ "list", "gear", "craft", "prep", "trends" }) do
        expectEqual(dock.tabs.buttons[name] ~= nil, true, name)
    end
    -- La minimap ferme la même.
    game:click(ForeverAuctionMinimapButton)
    expectEqual(dock:IsShown(), false)
end)

test("elle se pose contre la fenêtre du jeu la plus à droite, quel que soit l'ordre d'ouverture", function()
    local game = Start()
    OpenBoth(game)
    expectEqual(game:dock().panel.points[1][2], ProfessionsFrame)
    CloseProfession(game)
    expectEqual(game:dock():IsShown(), true, "l'hôtel est encore ouvert")
    expectEqual(game:dock().panel.points[1][2], AuctionHouseFrame)
    game:closeAuctionHouse()
    expectEqual(game:dock():IsShown(), false)
    -- Les métiers d'abord, puis l'hôtel : toujours contre les métiers.
    game:openProfession()
    game:openAuctionHouse("Alliance")
    expectEqual(game:dock().panel.points[1][2], ProfessionsFrame)
end)

test("le jeu qui range ses fenêtres après coup : elle se pose de nouveau à l'image suivante", function()
    local game = Start()
    At(AuctionHouseFrame, 800)
    At(ProfessionsFrame, 700)
    game:openAuctionHouse("Alliance")
    ProfessionsFrame.shown = true
    game:fire("TRADE_SKILL_SHOW")
    expectEqual(game:dock().panel.points[1][2], AuctionHouseFrame)
    At(ProfessionsFrame, 1500)
    game:runTimers()
    expectEqual(game:dock().panel.points[1][2], ProfessionsFrame)
end)

test("fermée un jour à côté des métiers : à l'hôtel, elle se pose quand même à droite des métiers ouverts", function()
    local game = Start({ db = { dock = { single = 3, folds = {}, hosts = { professions = { shown = false } } } } })
    At(AuctionHouseFrame, 800)
    At(ProfessionsFrame, 1500)
    game:openAuctionHouse("Alliance")
    local dock = game:dock()
    expectEqual(dock.panel.points[1][2], AuctionHouseFrame)
    game:openProfession()
    expectEqual(dock.panel.points[1][2], ProfessionsFrame)
    expectEqual(dock.panel.points[1][3], "TOPRIGHT")
    -- Les métiers fermés, elle revient à droite de l'hôtel.
    CloseProfession(game)
    expectEqual(dock.panel.points[1][2], AuctionHouseFrame)
    -- L'hôtel fermé, les métiers seuls ne la gardent pas ouverte, et ne l'ouvrent pas.
    game:openProfession()
    game:closeAuctionHouse()
    expectEqual(dock:IsShown(), false)
    CloseProfession(game)
    game:openProfession()
    expectEqual(dock:IsShown(), false)
end)

test("les fenêtres du jeu bougent sans prévenir : elle se repose à droite de la plus à droite", function()
    local game = Start()
    OpenBoth(game)
    local panel = game:dock().panel
    expectEqual(panel.points[1][2], ProfessionsFrame)
    At(ProfessionsFrame, 700)
    panel.scripts.OnUpdate(panel, 0.1)
    expectEqual(panel.points[1][2], ProfessionsFrame, "pas à chaque image")
    panel.scripts.OnUpdate(panel, 0.1)
    expectEqual(panel.points[1][2], AuctionHouseFrame)
    At(ProfessionsFrame, 1500)
    -- Pas pendant que le joueur la déplace.
    panel.scripts.OnDragStart(panel)
    panel.scripts.OnUpdate(panel, 0.3)
    expectEqual(panel.points[1][2], AuctionHouseFrame)
    panel.scripts.OnDragStop(panel)
    panel.scripts.OnUpdate(panel, 0.3)
    expectEqual(panel.points[1][2], ProfessionsFrame)
end)

test("plus de place à droite : à gauche si c'est libre, sinon au bord de l'écran sans couvrir l'hôtel", function()
    local game = Start()
    UIParent.GetRight = function() return 1700 end
    UIParent.GetEffectiveScale = function() return 1 end
    ProfessionsFrame.GetLeft = function() return 820 end
    At(AuctionHouseFrame, 800)
    At(ProfessionsFrame, 1500)
    game:openProfession()
    local panel = game:dock().panel
    expectEqual(panel.points[1][1], "TOPRIGHT")
    expectEqual(panel.points[1][3], "TOPLEFT")
    -- L'hôtel s'ouvre à gauche : elle ne va plus sur lui.
    game:openAuctionHouse("Alliance")
    expectEqual(panel.points[1][1], "TOPLEFT")
    expectEqual(panel.points[1][2], ProfessionsFrame)
    expectEqual(panel.points[1][3], "TOPRIGHT")
    expectEqual(panel.points[1][5], -28, "la croix des métiers reste libre")
end)

test("ouvrir la carte ne la déplace pas, sauf si le joueur l'y appelle", function()
    WorldMapFrame = nil
    local game = Start()
    WorldMapFrame = CreateFrame("Frame", "WorldMapFrame")
    WorldMapFrame.shown = false
    game:fire("ADDON_LOADED", "Blizzard_WorldMap")
    At(AuctionHouseFrame, 800)
    At(WorldMapFrame, 1600)
    game:openAuctionHouse("Alliance")
    WorldMapFrame.shown = true
    WorldMapFrame.scripts.OnShow(WorldMapFrame)
    game:runTimers()
    local panel = game:dock().panel
    panel.scripts.OnUpdate(panel, 0.3)
    expectEqual(panel.points[1][2], AuctionHouseFrame)
    game:click(game:ear("worldmap"))
    expectEqual(panel.points[1][2], WorldMapFrame)
end)

test("ouvrir les métiers montre l'onglet Métiers ; ouvrir l'hôtel ne change pas d'onglet", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    local buttons = game:dock().tabs.buttons
    expectEqual(buttons.list.selected, true)
    game:openProfession()
    expectEqual(buttons.craft.selected, true)
    CloseProfession(game)
    game:closeAuctionHouse()
    game:openProfession()
    game:openAuctionHouse("Alliance")
    expectEqual(buttons.craft.selected, true)
    -- L'onglet choisi par le joueur reste celui de l'hôtel.
    CloseProfession(game)
    game:closeAuctionHouse()
    game:openAuctionHouse("Alliance")
    expectEqual(buttons.list.selected, true)
end)

test("ouverte par la minimap, elle rejoint l'hôtel des ventes, puis reprend sa place quand il se ferme", function()
    local game = Start()
    game:click(ForeverAuctionMinimapButton)
    local panel = game:dock().panel
    expectEqual(panel.points[1][1], "CENTER")
    game:openAuctionHouse("Alliance")
    expectEqual(panel.points[1][2], AuctionHouseFrame)
    expectEqual(#UISpecialFrames, 0, "contre l'hôtel, Échap ne la ferme pas seule")
    game:closeAuctionHouse()
    expectEqual(game:dock():IsShown(), true)
    expectEqual(panel.points[1][1], "CENTER")
    expectEqual(UISpecialFrames[1], "ForeverAuctionDock")
end)

test("l'oreille d'une fenêtre qui ne l'ouvre pas d'office l'amène à elle, puis la ferme", function()
    local game = Start()
    At(AuctionHouseFrame, 800)
    At(CharacterFrame, 1200)
    game:openAuctionHouse("Alliance")
    game:openCharacter()
    local dock = game:dock()
    expectEqual(dock.panel.points[1][2], CharacterFrame, "à droite d'elle, pour ne pas la recouvrir")
    expectEqual(dock.tabs.buttons.list.selected, true, "sans changer d'onglet")
    game:click(game:ear("character"))
    expectEqual(dock.panel.points[1][2], CharacterFrame)
    expectEqual(dock.tabs.buttons.gear.selected, true)
    game:click(game:ear("character"))
    expectEqual(dock:IsShown(), false)
end)

test("l'oreille de l'hôtel la ferme sans changer le choix fait aux métiers", function()
    local game = Start()
    OpenBoth(game)
    game:click(game:ear("auction"))
    expectEqual(game:dock():IsShown(), false)
    expectEqual(ForeverAuctionDB.dock.hosts.auction.shown, false)
    CloseProfession(game)
    game:openProfession()
    expectEqual(game:dock():IsShown(), true, "les métiers l'ouvrent toujours")
end)

test("elle passe devant au clic, comme les fenêtres du jeu ; se redessiner ne change pas sa hauteur", function()
    local game = Start()
    local create, toplevel = CreateFrame, nil
    CreateFrame = function(kind, name, ...)
        local frame = create(kind, name, ...)
        if name == "ForeverAuctionDock" then
            frame.SetToplevel = function(_, on) toplevel = on end
        end
        return frame
    end
    OpenBoth(game)
    CreateFrame = create
    expectEqual(toplevel, true)
    -- Passée devant par un clic : le redessin ne la renvoie pas derrière.
    local dock = game:dock()
    dock.panel:SetFrameLevel(777)
    dock:Draw()
    expectEqual(dock.panel:GetFrameLevel(), 777)
end)

test("les réglages des volets séparés de la 1.2.0 : onglet et taille de l'hôtel, place de la minimap", function()
    for _, single in ipairs({ false, true, 2 }) do
        local game = Start({ db = { dock = { single = single or nil, folds = {}, hosts = {
            auction = { view = "craft", size = { 481, 890 }, offset = { -16.3, 42.5 } },
            professions = { view = "craft", size = { 375, 575 }, shown = false, offset = { 58.6, -11.6 } },
            minimap = { view = "trends", size = { 621, 540 }, point = { 335, 1117 } },
        } } } })
        game:openAuctionHouse("Alliance")
        local dock = game:dock()
        expectEqual(dock.tabs.buttons.craft.selected, true)
        expectEqual(dock:Size(), 481)
        -- Les places des anciens volets la posaient sur l'hôtel : elle est calée contre lui.
        local point = dock.panel.points[1]
        expectEqual(point[3], "TOPRIGHT")
        expectEqual(point[4], 2)
        expectEqual(point[5], 0)
        local db = ForeverAuctionDB.dock
        expectEqual(db.point[1], 335)
        expectEqual(db.hosts.minimap, nil)
        expectEqual(db.hosts.professions.offset, nil)
        expectEqual(db.hosts.professions.shown, false, "fermée aux métiers : elle le reste")
    end
end)

test("lâchée tout près de la fenêtre du jeu, elle se cale contre elle ; plus loin, elle reste là", function()
    local game = Start()
    At(AuctionHouseFrame, 800)
    AuctionHouseFrame.GetTop = function() return 700 end
    game:openAuctionHouse("Alliance")
    local dock = game:dock()
    local panel = dock.panel
    panel.GetEffectiveScale = function() return 1 end
    local function Drop(left, top)
        panel.GetLeft, panel.GetTop = function() return left end, function() return top end
        panel.scripts.OnDragStart(panel)
        panel.scripts.OnDragStop(panel)
        return panel.points[1][4], panel.points[1][5]
    end
    local x, y = Drop(784, 720)
    expectEqual(x, 2)
    expectEqual(y, 0)
    expectEqual(ForeverAuctionDB.dock.hosts.auction.offset, nil)
    x, y = Drop(900, 650)
    expectEqual(x, 100)
    expectEqual(y, -50)
    -- Gardée à la prochaine ouverture ; ramenée tout près, calée de nouveau.
    game:closeAuctionHouse()
    game:openAuctionHouse("Alliance")
    expectEqual(panel.points[1][4], 100)
    Drop(815, 690)
    expectEqual(ForeverAuctionDB.dock.hosts.auction.offset, nil)
end)

-- ---------------------------------------------------------------------------
-- Acheter un composant

test("cliquer un composant propose ce qui manque, puis le besoin de la recette à chaque clic", function()
    local game = Start()
    local view = OpenBoth(game)
    expectEqual(view.list.entries[2].count, "|cffff60606 / 18|r")
    game:click(view.list.rows[2])
    expectEqual(game.offer.item, 2589)
    expectEqual(game.offer.quantity, 12, "6 sur 18")
    game:click(view.list.rows[2])
    expectEqual(game.offer.quantity, 30, "12 + 18")
    game:click(view.list.rows[2])
    expectEqual(game.offer.quantity, 48)
    expectEqual(game.queries, 1, "les annonces ne sont pas redemandées à chaque clic")
end)

test("les fabrications comptent dans la quantité proposée", function()
    local game = Start()
    local view = OpenBoth(game)
    game:click(view.list.rows[5].actions[1])
    expectEqual(view.list.entries[2].count, "|cffff60606 / 36|r")
    game:click(view.list.rows[2])
    expectEqual(game.offer.quantity, 30)
end)

test("tout est déjà là : le premier clic propose de quoi en faire une de plus", function()
    local game = Start()
    game.bags[0] = { { 2589, 20 } }
    game:fire("BAG_UPDATE_DELAYED")
    local view = OpenBoth(game)
    game:click(view.list.rows[2])
    expectEqual(game.offer.quantity, 16, "36 - 20")
end)

test("un autre composant, un achat fait ou l'écran quitté : on repart de ce qui manque", function()
    local game = Start()
    local view = OpenBoth(game)
    game:click(view.list.rows[2])
    game:click(view.list.rows[3])
    expectEqual(game.offer.item, 3371)
    expectEqual(game.offer.quantity, 1)
    expectEqual(game.queries, 2, "les annonces du nouvel objet sont demandées")
    -- Retour à la liste des objets de l'hôtel, puis un clic.
    AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
    game:click(view.list.rows[2])
    expectEqual(game.offer.quantity, 12)
    -- Les 12 achetées : la recette est complète, le clic suivant vise la suivante.
    C_AuctionHouse.ConfirmCommoditiesPurchase(2589, 12)
    game.offer.quantity = 1
    game:fire("COMMODITY_PURCHASE_SUCCEEDED")
    game:runTimers()
    expectEqual(view.list.entries[2].count, "|cff40ff4018 / 18|r")
    game:click(view.list.rows[2])
    expectEqual(game.offer.quantity, 18)
end)

test("un objet que le jeu ne connaît pas encore : les clics sont faits quand il arrive", function()
    local game = Start()
    game.itemKeys[2589] = "unknown"
    local view = OpenBoth(game)
    game:click(view.list.rows[2])
    game:click(view.list.rows[2])
    expectEqual(game.offer, nil)
    game.itemKeys[2589] = nil
    game:fire("ITEM_KEY_ITEM_INFO_RECEIVED", 2589)
    expectEqual(game.offer.quantity, 30)
end)

test("un objet pas encore connu n'est plus proposé si un autre a été cliqué depuis", function()
    local game = Start()
    game.itemKeys[2589] = "unknown"
    local view = OpenBoth(game)
    game:click(view.list.rows[2])
    game:click(view.list.rows[3])
    expectEqual(game.offer.item, 3371)
    game.itemKeys[2589] = nil
    game:fire("ITEM_KEY_ITEM_INFO_RECEIVED", 2589)
    expectEqual(game.offer.item, 3371)
end)

test("hôtel fermé, un composant ne se clique pas", function()
    local game = Start()
    game:openProfession()
    expectEqual(game:dock().customs.craft.list.entries[2].onClick, nil)
    game:openAuctionHouse("Alliance")
    expectEqual(type(game:dock().customs.craft.list.entries[2].onClick), "function")
    game:closeAuctionHouse()
    game:runTimers()
    expectEqual(game:dock().customs.craft.list.entries[2].onClick, nil)
end)

-- ---------------------------------------------------------------------------
-- La recette choisie des deux côtés

test("à l'hôtel aussi, cliquer une recette la choisit dans la fenêtre des métiers ouverte", function()
    local game = Start()
    local view = OpenBoth(game)
    game:click(view.list.rows[6])
    expectEqual(game.openedRecipe, 7836)
end)

test("chaque clic sur une recette la choisit, dépliée ou non ; la flèche plie sans choisir", function()
    local game = Start()
    local view = OpenBoth(game)
    local list = view.list
    -- 3447 (dépliée, ligne 1) et 7836 (ligne 6), l'une après l'autre, plusieurs fois.
    for i = 1, 3 do
        game:click(list.rows[6])
        expectEqual(game.openedRecipe, 7836, "tour " .. i)
        expectEqual(list.entries[6].tag, "check")
        expectEqual(list.entries[6].fold, true)
        game:click(list.rows[1])
        expectEqual(game.openedRecipe, 3447, "tour " .. i)
        expectEqual(list.entries[1].tag, "check")
        expectEqual(list.entries[1].fold, true)
        expectEqual(list.entries[6].tag, nil)
        expectEqual(list.entries[6].fold, true, "l'autre reste dépliée")
    end
    -- Déjà choisie : rien ne change, le jeu n'est pas dérangé.
    local calls = game.openCalls
    game:click(list.rows[1])
    expectEqual(game.openCalls, calls)
    expectEqual(list.entries[1].fold, true)
    -- La flèche de l'autre la replie, le choix reste.
    game:click(list.rows[6].toggle)
    expectEqual(list.entries[6].fold, false)
    expectEqual(list.entries[1].tag, "check")
    expectEqual(game.openCalls, calls)
end)

test("une recette cachée par un filtre ou la recherche du jeu : sa liste la montre, et elle est choisie", function()
    local game = Start()
    local view = OpenBoth(game)
    game:click(view.list.rows[1])
    -- Cachée par la recherche seule : les filtres ne bougent pas.
    game.recipeSearch = "Potion"
    game.filtered = { [7000] = true }
    game:click(view.list.rows[6])
    expectEqual(view.list.entries[6].tag, "check")
    expectEqual(game.searchBox, "")
    expectEqual(game.filterResets, nil)
    -- Cachée par un filtre.
    game.filtered = { [3447] = true }
    game:click(view.list.rows[1])
    expectEqual(view.list.entries[1].tag, "check")
    expectEqual(game.filterResets, 1)
    -- Visible : le filtre du joueur reste.
    game.filtered = { [7000] = true }
    game:click(view.list.rows[6])
    expectEqual(view.list.entries[6].tag, "check")
    expectEqual(game.filterResets, 1)
end)

test("premier clic après l'ouverture : coché tout de suite, choisi dans le jeu à l'image suivante", function()
    local game = Start()
    local view = OpenBoth(game)
    expectEqual(game.skillLine, 0, "WoW Forever ouvre la fenêtre sans ligne de compétence")
    local shown
    hooksecurefunc(ProfessionsFrame.CraftingPage.SchematicForm, "Init", function(_, info) shown = info.recipeID end)
    -- Le clic seul, sans laisser passer d'image : le jeu garde la demande.
    local row = view.list.rows[6]
    row.scripts.OnClick(row)
    expectEqual(shown, nil)
    ForeverAuction.Dock:Draw()
    expectEqual(view.list.entries[6].tag, "check", "la coche n'attend pas le jeu")
    game:runTimers()
    expectEqual(shown, 7836)
    expectEqual(game.showUnlearned, true, "les filtres du jeu n'ont pas changé")
    expectEqual(game.openCalls, 1)
    expectEqual(ForeverAuctionDB.trace.recipe[1].how, "update")
    -- Ensuite, le jeu répond pendant le clic.
    row = view.list.rows[1]
    row.scripts.OnClick(row)
    expectEqual(shown, 3447)
    game:runTimers(2)
    expectEqual(game.openCalls, 2)
    expectEqual(view.list.entries[1].tag, "check")
end)

test("le jeu qui ne met pas sa liste à jour : second essai, avec la ligne de compétence de la recette", function()
    local game = Start()
    local view = OpenBoth(game)
    C_TradeSkillUI.SetShowUnlearned = nil
    local shown
    hooksecurefunc(ProfessionsFrame.CraftingPage.SchematicForm, "Init", function(_, info) shown = info.recipeID end)
    game:click(view.list.rows[6])
    expectEqual(shown, nil)
    game:runTimers(0.5)
    expectEqual(shown, 7836)
    expectEqual(game.skillLine, 2550)
    expectEqual(view.list.entries[6].tag, "check")
end)

test("le jeu qui ne répond pas : la coche revient à sa recette ; un nouveau clic redemande", function()
    local game = Start()
    local view = OpenBoth(game)
    game:selectRecipe(3447)
    local open = C_TradeSkillUI.OpenRecipe
    C_TradeSkillUI.OpenRecipe = function() end
    game:click(view.list.rows[6])
    expectEqual(view.list.entries[6].tag, "check")
    game:runTimers(1)
    expectEqual(view.list.entries[6].tag, nil)
    expectEqual(view.list.entries[1].tag, "check")
    C_TradeSkillUI.OpenRecipe = open
    game:click(view.list.rows[6])
    expectEqual(view.list.entries[6].tag, "check")
    game:runTimers(2)
    expectEqual(view.list.entries[6].tag, "check")
end)

test("une recette cliquée dans le jeu pendant l'attente l'emporte", function()
    local game = Start()
    local view = OpenBoth(game)
    game:selectRecipe(3447)
    local calls = 0
    C_TradeSkillUI.OpenRecipe = function() calls = calls + 1 end
    game:click(view.list.rows[6])
    game:selectRecipe(7000)
    game:runTimers(2)
    expectEqual(calls, 1, "pas redemandée")
    expectEqual(view.list.entries[6].tag, nil)
end)

-- ---------------------------------------------------------------------------
-- Détails d'un objet : avec Maj

test("survoler un objet ne montre ses détails que tant que Maj est enfoncée", function()
    local game = Start()
    local view = OpenBoth(game)
    local row = view.list.rows[2]
    GameTooltip.shown = false
    row.scripts.OnEnter(row)
    expectEqual(GameTooltip.shown, false)
    game:holdShift(true)
    expectEqual(GameTooltip.shown, true)
    expectEqual(GameTooltip.item, 2589)
    game:holdShift(false)
    expectEqual(GameTooltip.shown, false)
    -- Maj déjà enfoncée en arrivant sur la ligne ; plus rien une fois partie.
    game:holdShift(true)
    row = view.list.rows[1]
    row.scripts.OnEnter(row)
    expectEqual(GameTooltip.shown, true)
    expectEqual(GameTooltip.item, 858)
    row.scripts.OnLeave(row)
    expectEqual(GameTooltip.shown, false)
    game:holdShift(false)
    game:holdShift(true)
    expectEqual(GameTooltip.shown, false)
end)

test("les explications courtes (icônes, revente) restent au simple survol", function()
    local game = Start()
    local view = OpenBoth(game)
    GameTooltip.shown = false
    local row = view.list.rows[4]
    expectContains(row.entry.text, "Revente")
    row.scripts.OnEnter(row)
    expectEqual(GameTooltip.shown, true)
    row.scripts.OnLeave(row)
    local basket = view.list.rows[1].actions[1]
    basket.scripts.OnEnter(basket)
    expectEqual(GameTooltip.shown, true)
end)

test("cliquer une recette dans la fenêtre du jeu la montre dans l'onglet Métiers", function()
    local game = Start()
    local view = OpenBoth(game)
    game:selectRecipe(3447)
    local dock = game:dock()
    game:click(dock.tabs.buttons.list)
    -- Le jeu redessine la même recette (une fabrication) : l'onglet reste.
    game:selectRecipe(3447)
    expectEqual(dock.tabs.buttons.list.selected, true)
    game:selectRecipe(7836)
    expectEqual(dock.tabs.buttons.craft.selected, true)
    expectEqual(view.list.entries[6].tag, "check")
    expectEqual(view.list.entries[6].fold, true)
end)

test("une recette grise choisie dans le jeu est montrée aussi, après celles du mode", function()
    local game = Start()
    local view = OpenBoth(game)
    game:selectRecipe(3447)
    game:selectRecipe(7000)
    local found
    for _, row in ipairs(view.list.entries) do
        if row.key == "r:7000" then
            found = row
        end
    end
    expectEqual(found ~= nil and found.tag, "check")
    expectEqual(found.fold, true)
end)
