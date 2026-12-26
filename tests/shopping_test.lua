-- Tests du lot 3 : inventaire des personnages, liste de courses à l'hôtel
-- des ventes, achats, recherche, tendances, aide à la vente et alertes.

-- Halariel : 20 étoffes de lin pour l'équipement, 6 et 3 objets 3371 pour
-- 3 potions ; Brumelin : 5 objets 118 ; sans personnage : 2 objets 765.
-- Objet 765 suivi ; alerte sous 37 pc pour l'étoffe de lin.
local LIST = "FA1/eu/111/p1=Halariel;p2=Brumelin;l1.g=1zx*k;l1.cnu*3=1zx*6,2ln*3;l2.d=3a*5;l0.o=l9*2;s=l9;a=1zx-11"

-- Brumelin, autre personnage du compte, avec 2 objets 118 dans ses sacs.
local function WithBrumelin()
    return { characters = { ["3/Player-2"] = { name = "Brumelin", region = 3, bags = { [118] = 2 }, bank = {},
        mail = {}, bought = {} } } }
end

local function Start(options)
    options = options or {}
    options.db = options.db or WithBrumelin()
    local game = Game.start({ now = NOW, db = options.db, addons = { ForeverAuction_PrixEU = Europe() },
        locale = options.locale })
    game.bags[0] = { { 2589, 8 } }
    game.itemNames[2589], game.itemNames[765], game.itemNames[858] = "Étoffe de lin", "Objet 765", "Potion"
    game:login()
    game:slash("import")
    game:paste(WithCheck(LIST))
    game:click(ForeverAuction.importButtons.replace)
    return game
end

local function Line(sections, character, goalIndex, lineIndex)
    for _, section in ipairs(sections) do
        if section.character == character then
            return section.groups[goalIndex].lines[lineIndex], section
        end
    end
end

-- ---------------------------------------------------------------------------
-- Inventaire et reste à acheter

test("le reste à acheter déduit ce que le personnage a, une seule fois pour deux buts", function()
    local game = Start()
    local model = ForeverAuction.ShoppingModel()
    expectEqual(model[1].character, "Halariel", "le personnage connecté d'abord")
    expectEqual(model[2].character, "Brumelin")
    expectEqual(model[3].character, nil, "« Autres » à la fin")
    local gear, halariel = Line(model, "Halariel", 1, 1)
    expectEqual(gear.need, 20)
    expectEqual(gear.own, 8)
    expectEqual(gear.remaining, 12)
    expectEqual(gear.total, 12 * 37)
    local craft = Line(model, "Halariel", 2, 1)
    expectEqual(craft.remaining, 6, "les 8 étoffes servent déjà à l'équipement")
    local unpriced = Line(model, "Halariel", 2, 2)
    expectEqual(unpriced.total, nil)
    expectEqual(halariel.total, 18 * 37)
    expectEqual(Line(model, "Brumelin", 1, 1).remaining, 3, "les sacs de Brumelin comptent pour lui")
    expectEqual(ForeverAuction.ShoppingTotal(), 18 * 37 + 3 * 25 + 2 * 100)
end)

test("la banque, lue à son ouverture, et le courrier comptent aussi", function()
    local game = Start()
    game.bags[6] = { { 2589, 5 } }
    game:fire("BANKFRAME_OPENED")
    game.mail = { { { 2589, 4 } } }
    game:fire("MAIL_INBOX_UPDATE")
    expectEqual(Line(ForeverAuction.ShoppingModel(), "Halariel", 1, 1).remaining, 20 - 8 - 5 - 4)
end)

test("un achat de marchandise compte tout de suite, jusqu'à la lecture du courrier", function()
    local game = Start()
    C_AuctionHouse.ConfirmCommoditiesPurchase(2589, 10)
    game:fire("COMMODITY_PURCHASE_SUCCEEDED")
    expectEqual(Line(ForeverAuction.ShoppingModel(), "Halariel", 1, 1).remaining, 2)
    -- Le courrier lu contient les 10 étoffes : elles ne comptent pas deux fois.
    game.mail = { { { 2589, 10 } } }
    game:fire("MAIL_INBOX_UPDATE")
    expectEqual(Line(ForeverAuction.ShoppingModel(), "Halariel", 1, 1).remaining, 2)
end)

test("un achat refusé ne compte pas", function()
    local game = Start()
    C_AuctionHouse.ConfirmCommoditiesPurchase(2589, 10)
    game:fire("COMMODITY_PURCHASE_FAILED")
    game:fire("COMMODITY_PURCHASE_SUCCEEDED")
    expectEqual(Line(ForeverAuction.ShoppingModel(), "Halariel", 1, 1).remaining, 12)
end)

test("un objet acheté (non marchandise) compte d'après sa recherche", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    game.ah.items[765] = { { 9000, 1, 501 }, { 9500, 1, 502 } }
    game:fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 765 })
    game:fire("AUCTION_HOUSE_PURCHASE_COMPLETED", 502)
    expectEqual(Line(ForeverAuction.ShoppingModel(), nil, 1, 1).remaining, 1)
end)

-- ---------------------------------------------------------------------------
-- Volet de l'hôtel des ventes, vue Liste

test("à l'ouverture de l'hôtel, le volet montre la liste, le personnage connecté déplié", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    local dock = game:dock()
    expectEqual(dock:IsShown(), true)
    local rows = dock.list.entries
    expectEqual(rows[1].text, "|cffffd100Halariel|r")
    expectEqual(rows[1].fold, true)
    expectEqual(rows[2].text, "|cffe6cc80équipement|r")
    expectEqual(rows[2].icon, "gear", "l'icône du but, comme dans l'app")
    expectEqual(rows[3].text, "Étoffe de lin")
    expectEqual(rows[3].count, "× 12", "12 à acheter sur 20")
    expectEqual(rows[3].tag, "list")
    GameTooltip.lines = {}
    rows[3].tooltip(GameTooltip)
    expectEqual(GameTooltip.lines[1], "À acheter : 12 (il en faut 20, vous en avez 8).")
    expectEqual(rows[3].amount, "4s 44c")
    expectEqual(rows[4].text, "|cffe6cc803 × Potion|r")
    expectEqual(rows[4].icon, "craft")
    -- Brumelin replié, « Autres » déplié.
    expectEqual(rows[7].text, "|cffffd100Brumelin|r")
    expectEqual(rows[7].fold, false)
    expectEqual(rows[8].text, "|cffffd100Autres|r")
    expectEqual(rows[9].text, "|cffe6cc80autre|r")
    expectEqual(rows[10].item, 765)
    expectEqual(dock.total:GetText(), "À acheter : 9s 41c")
    expectEqual(dock.status:GetText(), "HV 111 · prix il y a 1 h")
    -- Ce que le jeu affiche.
    local row = dock.list.rows[3]
    expectEqual(row.text:GetText(), "Étoffe de lin")
    expectEqual(row.count:GetText(), "× 12")
    expectEqual(row.actions[1].texture.icon, "trash")
    expectEqual(row.actions[2].texture.icon, "star_off")
    expectEqual(dock.tabs.buttons.list.selected, true)
end)

test("un en-tête se replie au clic, et le reste replié", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    game:click(game:dock().list.rows[1])
    local rows = game:entries()
    expectEqual(rows[1].fold, false)
    expectEqual(rows[2].text, "|cffffd100Brumelin|r")
    game:closeAuctionHouse()
    game:openAuctionHouse("Alliance")
    expectEqual(game:entries()[1].fold, false)
end)

test("une ligne complète a une coche verte, sans prix, et la liste suit les sacs", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    game.bags[1] = { { 2589, 30 } }
    game:fire("BAG_UPDATE_DELAYED")
    local row = game:entries()[3]
    expectEqual(row.tag, "check")
    expectEqual(row.count, nil)
    expectEqual(row.amount, nil)
    expectEqual(row.text, "|cff9d9d9dÉtoffe de lin|r")
    -- L'infobulle dit pourquoi.
    GameTooltip.lines = {}
    row.tooltip(GameTooltip)
    expectEqual(GameTooltip.lines[1], "Vous avez tout : 20 sur 20.")
end)

test("cliquer un objet de la liste propose d'acheter ce qui manque, puis le besoin de plus à chaque clic", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    game:click(game:dock().list.rows[3])
    expectEqual(game.displayMode, "CommoditiesBuy")
    expectEqual(game.offer.item, 2589)
    expectEqual(game.offer.quantity, 12, "il en faut 20, le personnage en a 8")
    game:click(game:dock().list.rows[3])
    expectEqual(game.offer.quantity, 32)
end)

test("un objet vendu à la pièce est cherché, en vue Achat", function()
    local game = Start()
    game.itemKeys[2589] = "item"
    game:openAuctionHouse("Alliance")
    game:click(game:dock().list.rows[3])
    expectEqual(game.searches[1], "Étoffe de lin")
    expectEqual(game.displayMode, "Buy")
end)

test("un objet dont le nom n'est pas encore chargé n'est pas cherché", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    ForeverAuction.SearchItem(3371)
    expectEqual(#game.searches, 0)
    expectContains(game:lastChat(), "nom de l'objet pas encore chargé")
end)

test("l'étoile suit un objet, comme dans l'app ; l'infobulle le dit", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    game:click(game:dock().list.rows[3].actions[2])
    expectEqual(ForeverAuction.List.IsFollowed(2589), true)
    expectEqual(ForeverAuctionDB.list.followed[2589], "game")
    expectEqual(game:entries()[3].actions[2].icon, "star")
    expectContains(Plain(game:hover(2589)), "[étoile]")
    game:click(game:dock().list.rows[3].actions[2])
    expectEqual(ForeverAuction.List.IsFollowed(2589), false)
end)

test("la poubelle retire un objet, ou tout un but depuis son en-tête", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    game:click(game:dock().list.rows[3].actions[1])
    -- L'étoffe était seule dans le but équipement : le but, vide, disparaît.
    expectEqual(game:entries()[2].text, "|cffe6cc803 × Potion|r")
    game:click(game:dock().list.rows[2].actions[1])
    -- Halariel n'a plus rien dans la liste.
    expectEqual(game:entries()[1].text, "|cffffd100Brumelin|r")
    expectEqual(#ForeverAuctionDB.list.groups, 2)
end)

test("l'oreille ferme le volet, qui reste fermé, puis le rouvre", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    local dock = game:dock()
    game:click(game:ear("auction"))
    expectEqual(dock:IsShown(), false)
    game:closeAuctionHouse()
    game:openAuctionHouse("Alliance")
    expectEqual(dock:IsShown(), false)
    expectEqual(game:ear("auction").shown, true, "l'oreille reste là")
    game:click(game:ear("auction"))
    expectEqual(dock:IsShown(), true)
end)

test("le panneau fermé de la version 0.6 donne un volet fermé, avec ses plis", function()
    local db = WithBrumelin()
    db.panel = { hidden = true, open = { ["c:Halariel"] = false } }
    local game = Start({ db = db })
    game:openAuctionHouse("Alliance")
    expectEqual(game:dock():IsShown(), false)
    game:click(game:ear("auction"))
    expectEqual(game:entries()[1].fold, false)
    expectEqual(ForeverAuctionDB.panel, nil)
end)

test("on attrape le volet pour le poser ailleurs : il garde sa place près de la fenêtre et la suit", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    local dock = game:dock()
    expectEqual(dock.panel.points[1][3], "TOPRIGHT", "contre la fenêtre d'office")
    -- La fenêtre a son bord droit à x = 800 et son haut à y = 700 ; le volet est lâché à (900, 650).
    AuctionHouseFrame.GetRight = function() return 800 end
    AuctionHouseFrame.GetTop = function() return 700 end
    AuctionHouseFrame.GetHeight = function() return 540 end
    AuctionHouseFrame.GetEffectiveScale = function() return 1 end
    dock.panel.GetLeft = function() return 900 end
    dock.panel.GetTop = function() return 650 end
    dock.panel.GetEffectiveScale = function() return 1 end
    dock.panel.scripts.OnDragStart(dock.panel)
    dock.panel.scripts.OnDragStop(dock.panel)
    local point = dock.panel.points[1]
    expectEqual(point[1], "TOPLEFT")
    expectEqual(point[2], AuctionHouseFrame, "ancré à la fenêtre : il la suit")
    expectEqual(point[3], "TOPRIGHT")
    expectEqual(point[4], 100)
    expectEqual(point[5], -50)
    -- Gardé d'une ouverture à l'autre.
    game:closeAuctionHouse()
    game:openAuctionHouse("Alliance")
    expectEqual(dock.panel.points[1][4], 100)
    -- Maj+clic sur l'oreille : de nouveau contre la fenêtre.
    IsShiftKeyDown = function() return true end
    game:click(game:ear("auction"))
    IsShiftKeyDown = nil
    expectEqual(dock.panel.points[1][4], 2)
    expectEqual(dock:IsShown(), true, "Maj+clic ne ferme pas le volet")
end)

test("le volet passe à gauche de lui-même quand l'écran n'a plus de place à droite", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    local dock = game:dock()
    AuctionHouseFrame.GetRight = function() return 1800 end
    AuctionHouseFrame.GetEffectiveScale = function() return 1 end
    UIParent.GetRight = function() return 1920 end
    UIParent.GetEffectiveScale = function() return 1 end
    dock:Place()
    expectEqual(dock.panel.points[1][1], "TOPRIGHT")
    expectEqual(dock.panel.points[1][3], "TOPLEFT", "pas de place à droite")
end)

test("sans liste, le volet le dit, et l'import est dans son pied", function()
    local game = Game.start({ now = NOW, addons = { ForeverAuction_PrixEU = Europe() } })
    game:login()
    game:openAuctionHouse("Alliance")
    local dock = game:dock()
    expectContains(dock.empty:GetText(), "Liste vide")
    expectEqual(dock.total:GetText(), "")
    local import = dock.footerActions[2]
    expectEqual(import.texture.icon, "import")
    game:click(import)
    expectEqual(ForeverAuction.importFrame.shown, true)
end)

test("à gauche des icônes de l'app, le pied dit à quoi elles servent, sans recouvrir l'état", function()
    local game = Game.start({ now = NOW, addons = { ForeverAuction_PrixEU = Europe() } })
    game:login()
    game:openAuctionHouse("Alliance")
    local dock = game:dock()
    local function NoteAt(width)
        dock.panel.GetWidth = function() return width end
        dock:Draw()
        local text = dock.note:GetText()
        if text ~= "" then
            -- De son bord gauche au bout de l'état.
            local left = width + dock.note.points[1][4] - dock.note:GetStringWidth()
            expectEqual(left > 14 + dock.status:GetStringWidth(), true, "sans recouvrir l'état à " .. width)
        end
        return text
    end
    expectEqual(NoteAt(543), "Communique avec l'app Forever Auction (Android)")
    expectEqual(NoteAt(400), "Communique avec l'app\nForever Auction (Android)", "taille d'office : deux lignes")
    expectEqual(NoteAt(360), "Forever Auction\n(Android)", "volet étroit : le nom seul")
    expectEqual(NoteAt(250), "")
    NoteAt(543)
    dock:Select("trends")
    dock:Draw()
    expectEqual(dock.note:GetText(), "", "les autres onglets n'ont pas ces icônes")
end)

test("lien avec l'app coupé, comme dans l'addon publié : ni import au pied du volet, ni /fah import, ni dans l'aide", function()
    local game = Game.start({ now = NOW, addons = { ForeverAuction_PrixEU = Europe() }, appLink = false })
    game:login()
    game:openAuctionHouse("Alliance")
    local dock = game:dock()
    expectEqual(dock.empty:GetText(), "Liste vide : ajoutez une recette depuis la fenêtre des métiers.")
    for _, button in ipairs(dock.footerActions) do
        expectEqual(button.shown == true and button.texture.icon == "import", false, "pas de bouton d'import")
    end
    expectEqual(dock.note:GetText(), "", "ni le nom de l'app")
    game:slash("import")
    expectEqual(rawget(ForeverAuction, "importFrame"), nil, "pas de fenêtre d'import")
    expectNotContains(game:allChat(), "import")
    expectContains(game:lastChat(), "/fah : état · /fah options : options · /fah metiers : panneau des métiers")
end)

-- ---------------------------------------------------------------------------
-- Vue Tendances

test("la vue Tendances : alertes atteintes, puis acheter la liste, vendre les sacs, les suivis", function()
    local game = Start()
    game.bags[1] = { { 765, 3 }, { 2772, 50 } }
    game:fire("BAG_UPDATE_DELAYED")
    game:openAuctionHouse("Alliance")
    game:click(game:dock().tabs.buttons.trends)
    local rows = game:entries()
    -- 2589 : 37 pc, alerte sous 37 pc atteinte ; 765 : +67 %, dans les sacs.
    expectEqual(rows[1].item, 2589)
    expectEqual(rows[1].tag, "bell")
    expectEqual(rows[2].item, 765)
    expectEqual(rows[2].tag, "sell")
    expectEqual(rows[2].count, "|cff40ff40+67 %|r")
    expectEqual(rows[2].amount, "1s 0c")
    expectEqual(#rows, 2, "2772 : écart anormal, pas un bon moment")
    expectEqual(game:dock().tabs.buttons.trends.selected, true)
    expectEqual(game:dock().tabs.buttons.list.selected, false)
    -- L'onglet choisi est gardé.
    game:closeAuctionHouse()
    game:openAuctionHouse("Alliance")
    expectEqual(game:dock().tabs.buttons.trends.selected, true)
end)

test("un objet de la liste au-dessus de l'habitude n'est pas un bon moment pour acheter", function()
    local game = Start()
    local rows = ForeverAuction.TrendRows()
    for _, row in ipairs(rows) do
        expectEqual(row.moment ~= "buy" or row.item ~= 765, true)
    end
end)

-- ---------------------------------------------------------------------------
-- Aide à la vente

test("poser un objet en vente montre ce qu'il rapporte après la commission, la phrase en infobulle", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    AuctionHouseFrame.CommoditiesSellFrame:SetItem({ item = 2589 })
    game:runTimers()
    expectEqual(game:dock().extra.text:GetText(), "Vente : 37c, net 35c  |cff9d9d9dhabituel 50c|r")
    expectEqual(game:dock().extra.tip, "Vente · Étoffe de lin : 37c l'unité au prix actuel, "
        .. "vous recevez 35c après la commission de 5 %. Habituel : 50c.")
end)

test("sans ligne de vente, le pied du volet descend et les lignes prennent sa place", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    game:runTimers()
    local dock = game:dock()
    local function Bottom()
        local last
        for _, point in ipairs(dock.content.points) do
            if point[1] == "BOTTOMRIGHT" then
                last = point[5]
            end
        end
        return last
    end
    expectEqual(dock.footer, 46)
    expectEqual(Bottom(), 46)
    expectEqual(dock.extra.shown, false, "vide, elle ne prend pas les clics de la dernière ligne")
    -- Une ligne de vente : le pied remonte pour elle.
    AuctionHouseFrame.CommoditiesSellFrame:SetItem({ item = 2589 })
    game:runTimers()
    expectEqual(dock.footer, 66)
    expectEqual(Bottom(), 66)
    expectEqual(dock.extra.shown, true)
end)

test("à un hôtel neutre, la commission est de 15 %", function()
    local game = Start()
    game:openAuctionHouse(nil)
    AuctionHouseFrame.ItemSellFrame:SetItem({ item = 2589 })
    game:runTimers()
    expectContains(game:dock().extra.text:GetText(), "Vente : 60c, net 51c")
    expectContains(game:dock().extra.tip, "vous recevez 51c après la commission de 15 %.")
end)

test("un objet au-dessus de l'habitude en vente : l'écart en vert", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    AuctionHouseFrame.CommoditiesSellFrame:SetItem({ item = 765 })
    game:runTimers()
    expectContains(game:dock().extra.text:GetText(), "|cff40ff40+67 %|r")
    expectContains(game:dock().extra.tip, "Bon moment pour vendre.")
end)

test("l'aide à la vente disparaît à la fermeture de l'hôtel", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    AuctionHouseFrame.CommoditiesSellFrame:SetItem({ item = 2589 })
    game:closeAuctionHouse()
    game:openAuctionHouse("Alliance")
    expectEqual(game:dock().extra.text:GetText(), "")
end)

-- ---------------------------------------------------------------------------
-- Alertes

test("une alerte atteinte par un prix vu en jeu est signalée une fois, puis de nouveau après", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    local function See(price)
        game.now = game.now + 60
        game.ah.commodity[2589] = { price, 100 }
        game:fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
        game:runTimers()
    end
    local function Count()
        local n = 0
        for _, line in ipairs(game.chat) do
            if line:find("alerte atteinte", 1, true) then
                n = n + 1
            end
        end
        return n
    end
    See(35)
    expectContains(game:lastChat(), "alerte atteinte : Étoffe de lin à 35c (sous 37c).")
    See(34)
    expectEqual(Count(), 1)
    See(45)
    See(36)
    expectEqual(Count(), 2)
end)

test("un prix du serveur seul ne déclenche pas d'alerte (l'app le fait déjà)", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    game:runTimers()
    expectNotContains(game:allChat(), "alerte atteinte")
end)
