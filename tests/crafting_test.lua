-- Tests du lot 4 : valeur des recettes, montée en compétence, panneau des
-- métiers, ajout à la liste et métiers notés.

-- Prix de l'hôtel 111 pour les recettes de test, prix d'une fiole chez le
-- marchand, seuils de la potion 858 (jaune 55, gris 95).
local function Data()
    local data = Europe()
    data.houses[111].items = EncodeItems({
        { 2589, 37, 1200, nil, 50 }, { 858, 150, 30, nil, 140 }, { 765, 100, 10 }, { 2453, 10, 100 },
    })
    data.vendor = Base36(3371) .. ":" .. Base36(4)
    data.skill = Base36(858) .. ":" .. Base36(55) .. ":" .. Base36(95)
    return data
end

local function Start()
    local game = Game.start({ now = NOW, addons = { ForeverAuction_PrixEU = Data() } })
    game.itemNames[2589], game.itemNames[3371], game.itemNames[858] = "Étoffe de lin", "Fiole vide",
        "Potion de soins inférieure"
    game.recipes = {
        -- 2 étoffes (74 pc) et une fiole du marchand (4 pc) : potion vendue 1 pa 50.
        [3447] = { name = "Potion de soins inférieure", difficulty = 0, output = 858, reagents = { { 2589, 2 }, { 3371, 1 } } },
        -- Jaune, produit sans prix ni seuils : chance estimée.
        [2330] = { name = "Potion de soins mineure", difficulty = 1, output = 118, reagents = { { 765, 1 }, { 3371, 1 } } },
        -- Verte : pas proposée pour monter.
        [7836] = { name = "Huile", difficulty = 2, output = 2455, reagents = { { 2453, 3 } } },
        -- Pas apprise.
        [9999] = { name = "Inconnue", difficulty = 0, learned = false, output = 1, reagents = { { 2589, 1 } } },
        -- Composant sans prix.
        [8888] = { name = "Sans prix", difficulty = 0, output = 2, reagents = { { 4444, 1 } } },
    }
    game:login()
    return game
end

-- ---------------------------------------------------------------------------
-- Valeur d'une recette

test("une recette : composants à l'hôtel ou chez le marchand, vente nette, gain et économie", function()
    Start()
    local value = ForeverAuction.CraftValue(ForeverAuction.RecipeParts(3447))
    expectEqual(value.reagents[2].source, "vendor")
    expectEqual(value.cost, 2 * 37 + 4)
    expectEqual(value.product, 150)
    expectEqual(value.saleNet, 142, "commission de 5 % déduite")
    expectEqual(value.gain, 142 - 78)
    expectEqual(value.saving, 150 - 78)
end)

test("à un hôtel neutre, la vente nette déduit 15 %", function()
    local game = Start()
    game:openAuctionHouse(nil)
    -- L'hôtel neutre 117 n'a que l'étoffe : la potion n'y a pas de prix.
    local value = ForeverAuction.CraftValue(ForeverAuction.RecipeParts(3447))
    expectEqual(value.cut, 0.15)
    expectEqual(value.product, nil)
    expectEqual(value.gain, nil)
end)

test("un composant sans prix rend le coût incomplet, sans gain", function()
    Start()
    local value = ForeverAuction.CraftValue(ForeverAuction.RecipeParts(8888))
    expectEqual(value.costKnown, false)
    expectEqual(value.gain, nil)
end)

-- ---------------------------------------------------------------------------
-- Montée en compétence

test("la chance de monter suit les seuils de la recette, comme dans l'app", function()
    Start()
    expectEqual(ForeverAuction.SkillUpChance(858, 50, 1), 1)
    expectEqual(ForeverAuction.SkillUpChance(858, 75, 0), 0.5)
    expectEqual(ForeverAuction.SkillUpChance(858, 95, 0), 0)
    local chance, estimated = ForeverAuction.SkillUpChance(118, 60, 1)
    expectEqual(chance, 0.75)
    expectEqual(estimated, true)
end)

-- ---------------------------------------------------------------------------
-- Les trois modes (métier noté à l'ouverture de la fenêtre)

local function Recipes(list)
    local out = {}
    for _, row in ipairs(list.rows) do
        out[#out + 1] = row.recipe
    end
    return table.concat(out, ",")
end

test("Progression : les recettes qui donnent encore des points, la moins chère par point d'abord", function()
    local game = Start()
    game:openProfession()
    local list = ForeverAuction.CraftList("Alchimie", "progress")
    -- 3447 : 78 pc, chance (95 - 60) / 40 = 0,875 : 89 pc par point ; 7836 (verte) : 30 pc à 0,25 :
    -- 120 ; 2330 (jaune, sans seuils) : 104 pc à 0,75 estimée : 139.
    expectEqual(Recipes(list), "3447,7836,2330")
    expectEqual(list.rows[1].perPoint, 89)
    expectEqual(list.rows[1].estimated, false)
    expectEqual(list.rows[3].estimated, true)
    expectEqual(list.hidden, 1, "8888 : un composant sans prix")
end)

test("Rentabilité : le bénéfice net d'abord, puis les recettes qui n'ont qu'une partie des prix", function()
    local game = Start()
    game:openProfession()
    local list = ForeverAuction.CraftList("Alchimie", "profit")
    -- 3447 : 142 - 78 = 64 pc ; 2330 et 7836 : pas de prix pour ce qu'elles fabriquent.
    expectEqual(Recipes(list), "3447,2330,7836")
    expectEqual(list.rows[1].value.gain, 64)
    expectEqual(list.hidden, 1)
end)

test("Vente : seuls les objets en vente à l'hôtel, le produit net d'abord", function()
    local game = Start()
    game:openProfession()
    local list = ForeverAuction.CraftList("Alchimie", "sale")
    expectEqual(Recipes(list), "3447")
    expectEqual(list.rows[1].value.saleNet, 142)
    expectEqual(list.hidden, 3)
end)

test("compétence au maximum : Progression le dit", function()
    local game = Start()
    game.profession.skillLevel = 150
    game:openProfession()
    expectEqual(ForeverAuction.CraftList("Alchimie", "progress").capped, true)
    expectEqual(ForeverAuction.CraftList("Alchimie", "resale").capped, true, "la montée avec revente aussi")
    expectEqual(ForeverAuction.CraftList("Alchimie", "profit").capped, false)
end)

test("Coût avec revente : le gain d'une fabrication d'abord, puis les pertes par point", function()
    local game = Start()
    game:openProfession()
    local list = ForeverAuction.CraftList("Alchimie", "resale")
    -- 3447 : 78 pc - 142 pc de vente nette = 64 pc gagnés, la chance (88 %) non comptée ;
    -- 7836 (verte, 25 %) : 30 pc, 120 par point ; 2330 (75 %) : 104 pc, 139 par point.
    -- Ces deux-là n'ont pas de prix à l'hôtel : comptées sans revente.
    expectEqual(Recipes(list), "3447,7836,2330")
    expectEqual(list.rows[1].net, -64)
    expectEqual(list.rows[1].netPerPoint, nil, "un gain n'est pas ramené au point")
    expectEqual(list.rows[2].netPerPoint, 120)
    expectEqual(list.rows[3].netPerPoint, 139)
    expectEqual(list.hidden, 1, "8888 : un composant sans prix")
end)

test("Coût avec revente : le plus gros gain en tête, même s'il monte moins ; la perte la moins chère par point ensuite", function()
    local game = Start()
    game.recipes = {
        -- Orange : 142 - 78 = 64 pc gagnés.
        [3447] = game.recipes[3447],
        -- Verte (seuils de la potion) mais une étoffe de moins : 142 - 41 = 101 pc gagnés.
        [4001] = { name = "Gain", difficulty = 2, output = 858, reagents = { { 2589, 1 }, { 3371, 1 } } },
        -- 104 pc à 100 % : 104 par point, devant 30 pc à 25 % (120 par point).
        [2330] = { name = "Orange", difficulty = 0, output = 118, reagents = { { 765, 1 }, { 3371, 1 } } },
        [7836] = game.recipes[7836],
        -- Perte malgré la vente : 200 - 142 = 58 pc à 87,5 % : 66 par point.
        [4002] = { name = "Perte", difficulty = 0, output = 858, reagents = { { 765, 2 } } },
    }
    game:openProfession()
    local list = ForeverAuction.CraftList("Alchimie", "resale")
    expectEqual(Recipes(list), "4001,3447,4002,2330,7836")
    expectEqual(list.rows[3].netPerPoint, 66)
    local view = game:dock().customs.craft
    game:click(view.modes.resale)
    local amounts = {}
    for _, row in ipairs(view.list.entries) do
        if row.key then
            amounts[#amounts + 1] = row.amount
        end
    end
    expectEqual(amounts[1], "|cff40ff40+ 1s 1c|r")
    expectEqual(amounts[3], "|cffff6060- 66c|r|cff9d9d9d / pt|r")
end)

-- ---------------------------------------------------------------------------
-- Volet de la fenêtre des métiers

local function CraftView(game)
    return game:dock().customs.craft
end

local function Texts(view)
    local out = {}
    for _, row in ipairs(view.list.entries) do
        out[#out + 1] = row.text
    end
    return out
end

test("le volet s'ouvre avec la fenêtre des métiers, en Progression, la meilleure recette dépliée", function()
    local game = Start()
    game:openProfession()
    local dock = game:dock()
    expectEqual(dock:IsShown(), true)
    expectEqual(dock.tabs.buttons.craft.selected, true)
    local view = CraftView(game)
    expectEqual(view.profession.text:GetText(), "Alchimie  |cff9d9d9d60 / 150|r")
    expectEqual(view.modes.progress.selected, true)
    local rows = view.list.entries
    expectEqual(rows[1].text, "|cffff8040Potion de soins inférieure|r")
    expectEqual(rows[1].fold, true)
    expectEqual(rows[1].count, "|cffffff0088 %|r", "jaune sous 100 %, comme dans l'app")
    expectEqual(rows[1].amount, "89c|cff9d9d9d / pt|r")
    -- Composants : possédé / besoin, en rouge s'il en manque ; la fiole au prix du marchand.
    expectEqual(rows[2].item, 2589)
    expectEqual(rows[2].count, "|cffff60600 / 2|r")
    expectEqual(rows[2].amount, "74c|r")
    expectEqual(rows[3].item, 3371)
    expectEqual(rows[3].amount, "|cff9d9d9d4c|r")
    -- Revente, puis le nombre de fabrications.
    expectEqual(rows[4].amount, "|cff40ff40+ 64c|r")
    expectEqual(rows[5].amount, "× 1")
    -- Les autres recettes, repliées ; puis celles sans chiffre.
    expectEqual(rows[6].text, "|cff40c040Huile|r")
    expectEqual(rows[6].fold, false)
    expectEqual(rows[7].amount, "~ 1s 39c|cff9d9d9d / pt|r")
    expectEqual(rows[8].text, "|cff9d9d9d1 recettes grises ou sans prix|r")
end)

test("ce que le personnage a dans ses sacs compte pour les composants", function()
    local game = Start()
    game.bags[0] = { { 2589, 5 } }
    game:fire("BAG_UPDATE_DELAYED")
    game:openProfession()
    expectEqual(CraftView(game).list.entries[2].count, "|cff40ff405 / 2|r")
end)

test("la recette choisie dans la fenêtre du jeu se déplie à sa place, sans remonter en tête", function()
    local game = Start()
    game:openProfession()
    game:selectRecipe(2330)
    local rows = CraftView(game).list.entries
    -- L'ordre du mode reste : 3447 (dépliée d'office, lignes 1 à 5), 7836, puis 2330, dépliée et cochée.
    expectEqual(rows[1].text, "|cffff8040Potion de soins inférieure|r")
    expectEqual(rows[1].fold, true)
    expectEqual(rows[6].text, "|cff40c040Huile|r")
    expectEqual(rows[7].text, "|cffffff00Potion de soins mineure|r")
    expectEqual(rows[7].tag, "check")
    expectEqual(rows[7].fold, true)
    expectEqual(rows[8].item, 765, "ses composants suivent")
end)

test("cliquer une recette la déplie sur place ; cliquer de nouveau la garde, la flèche la replie", function()
    local game = Start()
    game:openProfession()
    local view = CraftView(game)
    -- 3447 dépliée d'office (lignes 1 à 5), puis 7836 en ligne 6.
    game:click(view.list.rows[6])
    local rows = view.list.entries
    expectEqual(rows[6].text, "|cff40c040Huile|r", "toujours à sa place")
    expectEqual(rows[6].fold, true)
    expectEqual(rows[1].text, "|cffff8040Potion de soins inférieure|r")
    game:click(view.list.rows[6])
    expectEqual(view.list.entries[6].fold, true)
    expectEqual(view.list.entries[6].tag, "check")
    expectEqual(view.list.rows[6].toggle.shown, true)
    expectEqual(view.list.rows[7].toggle.shown, false, "un composant n'a pas de flèche")
    game:click(view.list.rows[6].toggle)
    expectEqual(view.list.entries[6].fold, false)
    expectEqual(view.list.entries[6].tag, "check", "repliée, toujours choisie")
end)

test("une longue liste a une barre de défilement, qui fait défiler", function()
    local game = Start()
    game.recipes = {}
    for i = 1, 70 do
        game.recipes[5000 + i] = { name = "Recette " .. i, difficulty = 0, output = 858, reagents = { { 2589, 1 } } }
    end
    game:openProfession()
    local list = CraftView(game).list
    expectEqual(list.bar.shown, true)
    list.bar.scripts.OnValueChanged(list.bar, 10)
    expectEqual(list.offset, 10)
    expectEqual(list.rows[1].entry, list.entries[11])
    -- Une liste courte n'en a pas.
    game.recipes = { [3447] = game.recipes[5001] }
    game:fire("TRADE_SKILL_LIST_UPDATE")
    game:runTimers()
    expectEqual(list.bar.shown, false)
end)

test("cliquer une recette la choisit aussi dans la fenêtre du jeu", function()
    local game = Start()
    game:openProfession()
    local view = CraftView(game)
    game:click(view.list.rows[6])
    expectEqual(game.openedRecipe, 7836)
end)

test("les modes changent le chiffre de chaque recette, et le mode est gardé", function()
    local game = Start()
    game:openProfession()
    local view = CraftView(game)
    game:click(view.modes.profit)
    expectEqual(view.list.entries[1].amount, "|cff40ff40+ 64c|r")
    expectContains(game:dock().total:GetText(), "Commission de l'HV : 5 % déduite")
    game:click(view.modes.sale)
    -- Rien en sac : la vente moins tous les composants, comme la rentabilité.
    expectEqual(view.list.entries[1].amount, "|cff40ff40+ 64c|r")
    game:fire("TRADE_SKILL_CLOSE")
    game:openProfession()
    expectEqual(CraftView(game).modes.sale.selected, true)
end)

test("vente : les composants en sac ne coûtent rien, seuls ceux qui manquent sont déduits", function()
    local game = Start()
    ForeverAuctionCharDB = { craft = { mode = "sale" } }
    game.bags[0] = { { 2589, 2 } }
    game:fire("BAG_UPDATE_DELAYED")
    game:openProfession()
    local view = CraftView(game)
    -- Les 2 étoffes sont là, il manque la fiole (4 pc) : 142 - 4.
    expectEqual(view.list.entries[1].amount, "|cff40ff40+ 1s 38c|r")
end)

test("« Ajouter à ma liste » ajoute les composants de N fabrications, puis remplace la même recette", function()
    local game = Start()
    game:openProfession()
    local view = CraftView(game)
    -- Deux fabrications de plus sur la ligne « Fabrications ».
    game:click(view.list.rows[5].actions[1])
    game:click(view.list.rows[5].actions[1])
    expectEqual(view.list.entries[5].amount, "× 3")
    expectEqual(view.list.entries[2].count, "|cffff60600 / 6|r")
    game:click(view.list.rows[1].actions[1])
    local list = ForeverAuctionDB.list
    expectEqual(#list.groups, 1)
    local group = list.groups[1]
    expectEqual(group.character, "Halariel")
    expectEqual(group.origin, "game")
    expectEqual(group.crafted, 858)
    expectEqual(group.crafts, 3)
    expectEqual(group.items[1].quantity, 6)
    expectEqual(group.items[2].quantity, 3)
    expectContains(game:lastChat(), "ajouté à votre liste : 3 × Potion de soins inférieure (2 composants).")
    expectContains(Plain(game:hover(2589)), "Prix HV (1200 en vente)  [panier]6 | 37c", "le panier et la quantité de la liste")
    -- Une de moins, puis de nouveau dans la liste : la même recette prend la nouvelle quantité.
    game:click(view.list.rows[5].actions[2])
    game:click(view.list.rows[1].actions[1])
    expectEqual(#ForeverAuctionDB.list.groups, 1)
    expectEqual(ForeverAuctionDB.list.groups[1].items[1].quantity, 4)
end)

test("une recette ajoutée en jeu : « Fusionner » la garde, « Remplacer » refait la liste du personnage", function()
    local game = Start()
    game:openProfession()
    game:click(CraftView(game).list.rows[1].actions[1])
    game:slash("import")
    game:paste(WithCheck("FA1/eu/111/p1=Halariel;l1.g=1zx*k"))
    game:click(ForeverAuction.importButtons.merge)
    local groups = ForeverAuctionDB.list.groups
    expectEqual(#groups, 2)
    expectEqual(groups[1].crafted, 858)
    expectEqual(groups[2].goal, "g")
    expectEqual(groups[2].origin, "app")
    game:slash("import")
    game:paste(WithCheck("FA1/eu/111/p1=Halariel;l1.g=1zx*k"))
    game:click(ForeverAuction.importButtons.replace)
    groups = ForeverAuctionDB.list.groups
    expectEqual(#groups, 1)
    expectEqual(groups[1].goal, "g")
end)

test("à l'hôtel des ventes, l'onglet Métiers sert les recettes notées, fenêtre des métiers fermée", function()
    local game = Start()
    game:openProfession()
    game:fire("TRADE_SKILL_CLOSE")
    ProfessionsFrame.shown = false
    game:openAuctionHouse("Alliance")
    local dock = game:dock()
    game:click(dock.tabs.buttons.craft)
    local view = CraftView(game)
    expectEqual(view.list.entries[1].text, "|cffff8040Potion de soins inférieure|r")
    -- Cliquer un composant le propose à l'achat.
    game:click(view.list.rows[2])
    expectEqual(game.offer.item, 2589)
    expectEqual(game.offer.quantity, 2)
    -- Ajouter à la liste depuis l'hôtel, sans la fenêtre des métiers.
    game:click(view.list.rows[1].actions[1])
    game:click(dock.tabs.buttons.list)
    local rows = game:entries()
    expectEqual(rows[2].icon, "craft")
    expectEqual(rows[3].item, 2589)
    -- La fiole prend le prix du marchand.
    expectEqual(ForeverAuction.ShoppingModel()[1].groups[1].lines[2].vendor, true)
end)

test("plusieurs métiers notés : un menu choisit celui qu'on regarde", function()
    local game = Start()
    game:openProfession()
    game:fire("TRADE_SKILL_CLOSE")
    game.profession = { professionName = "Couture", skillLevel = 10, maxSkillLevel = 75, skillModifier = 0 }
    game.recipes = { [100] = { name = "Chemise", difficulty = 0, output = 765, reagents = { { 2589, 1 } } } }
    game:openProfession()
    game:fire("TRADE_SKILL_CLOSE")
    ProfessionsFrame.shown = false
    game:openAuctionHouse("Alliance")
    game:click(game:dock().tabs.buttons.craft)
    local view = CraftView(game)
    expectContains(view.profession.text:GetText(), "Couture", "le dernier métier ouvert")
    game:click(view.profession)
    expectEqual(#view.menu.list.entries, 2)
    game:click(view.menu.list.rows[1])
    game:runTimers()
    expectContains(view.profession.text:GetText(), "Alchimie")
    expectEqual(view.list.entries[1].text, "|cffff8040Potion de soins inférieure|r")
end)

test("un métier noté par la version 0.6 demande de rouvrir sa fenêtre", function()
    local game = Start()
    ForeverAuctionDB.characters["3/Player-1"] = { name = "Halariel", region = 3, bags = {}, bank = {}, mail = {},
        bought = {}, professions = { Alchimie = { level = 60, max = 150, recipes = { 3447, 2330 }, at = NOW } } }
    game:openAuctionHouse("Alliance")
    game:click(game:dock().tabs.buttons.craft)
    expectContains(CraftView(game).empty:GetText(), "Ouvrez une fois la fenêtre de ce métier")
end)

test("fermer le volet le garde fermé ; /fah metiers le rouvre", function()
    local game = Start()
    game:openProfession()
    local dock = game:dock()
    game:click(game:ear("professions"))
    expectEqual(dock:IsShown(), false)
    game:fire("TRADE_SKILL_CLOSE")
    game:openProfession()
    expectEqual(dock:IsShown(), false)
    game:slash("metiers")
    expectEqual(dock:IsShown(), true)
end)

test("le panneau des métiers fermé en 0.6 donne un volet fermé", function()
    local game = Game.start({ now = NOW, addons = { ForeverAuction_PrixEU = Data() }, db = { crafting = { hidden = true } } })
    game.recipes = {}
    game:login()
    game:openProfession()
    expectEqual(game:dock():IsShown(), false)
    expectEqual(ForeverAuctionDB.crafting, nil)
end)

-- ---------------------------------------------------------------------------
-- Métiers notés

test("le métier ouvert et ses recettes apprises sont notés pour le personnage, composants compris", function()
    local game = Start()
    game:openProfession()
    local me = ForeverAuctionDB.characters["3/Player-1"]
    local alchemy = me.professions["Alchimie"]
    expectEqual(alchemy.level, 60)
    expectEqual(alchemy.max, 150)
    expectEqual(alchemy.format, 2)
    expectEqual(alchemy.recipes[9999], nil, "pas apprise")
    local potion = alchemy.recipes[3447]
    expectEqual(potion.name, "Potion de soins inférieure")
    expectEqual(potion.output, 858)
    expectEqual(potion.reagents[1].item, 2589)
    expectEqual(potion.reagents[1].quantity, 2)
end)

test("changement de langue du jeu : le même métier n'a qu'une entrée, la plus récente", function()
    local game = Start()
    -- Noté hier, jeu en anglais.
    local me = ForeverAuction.MyCharacter()
    me.professions = { Alchemy = { id = 171, level = 50, max = 150, format = 2, at = NOW - 86400,
        recipes = { [3447] = { name = "Lesser Healing Potion", difficulty = 0, output = 858, quantity = 1,
            reagents = { { item = 2589, quantity = 2 } } } } } }
    -- Rouvert aujourd'hui, jeu en français.
    game.profession = { professionID = 171, professionName = "Alchimie", skillLevel = 60, maxSkillLevel = 150, skillModifier = 0 }
    game:openProfession()
    expectEqual(me.professions.Alchemy, nil, "l'entrée anglaise part")
    expectEqual(me.professions.Alchimie.level, 60)
    local view = CraftView(game)
    game:click(view.profession)
    expectEqual(#view.menu.list.entries, 1, "un seul métier dans le menu")
end)

test("un métier noté dans l'autre langue prend le nom de son onglet ; le métier choisi le suit", function()
    local game = Start()
    local me = ForeverAuction.MyCharacter()
    me.professions = { Cooking = { id = 185, level = 207, max = 225, format = 2, at = NOW - 86400,
        recipes = { [2545] = { name = "Stew", difficulty = 0, output = 2684, quantity = 1, reagents = {} } } },
        Cuisine = { id = 185, level = 150, max = 225, format = 2, at = NOW - 2 * 86400, recipes = {} } }
    ForeverAuctionCharDB.craft = { mode = "progress", profession = "Cooking" }
    -- Les noms du jeu : la plus récente des deux entrées gagne, le métier choisi du volet suit.
    ForeverAuction.RenameProfessions({ [185] = "Cuisine" })
    expectEqual(me.professions.Cooking, nil)
    expectEqual(me.professions.Cuisine.level, 207, "la plus récente des deux gagne")
    expectEqual(ForeverAuctionCharDB.craft.profession, "Cuisine")
    -- Fenêtre ouverte : les onglets donnent les noms.
    me.professions.Fishing = { id = 356, level = 150, max = 225, format = 2, at = NOW - 86400, recipes = {} }
    local tab = CreateFrame("Frame", nil, ProfessionsFrame)
    tab.tooltipText, tab.skillLine, tab.shown = "Pêche", 356, true
    ProfessionsFrame.rightProfessionTabs = { tab }
    game.profession = { professionID = 171, professionName = "Alchimie", skillLevel = 60, maxSkillLevel = 150, skillModifier = 0 }
    game:openProfession()
    expectEqual(me.professions.Fishing, nil)
    expectEqual(me.professions["Pêche"].level, 150)
    ProfessionsFrame.rightProfessionTabs = nil
end)

test("les recettes prennent leur nom dans la langue du jeu, sinon celui noté", function()
    local game = Start()
    game:openProfession()
    C_Spell = { GetSpellName = function(id) return id == 3447 and "Lesser Healing Potion" or nil end }
    local list = ForeverAuction.CraftList("Alchimie", "profit")
    local names = {}
    for _, row in pairs(list.all) do
        names[row.recipe] = row.name
    end
    expectEqual(names[3447], "Lesser Healing Potion")
    expectEqual(names[2330], "Potion de soins mineure", "le nom noté quand le jeu n'en donne pas")
    C_Spell = nil
end)

test("le métier d'un autre joueur n'est pas noté", function()
    local game = Start()
    game.linked = true
    game:openProfession()
    expectEqual(ForeverAuctionDB.characters["3/Player-1"].professions, nil)
end)

-- Alchimie ouverte ; Cuisine et Pêche notées ; à droite de la fenêtre du
-- jeu, l'onglet de chaque métier (ceux de Forever).
local function WithTabs(game)
    game.profession = { professionID = 171, professionName = "Alchimie", skillLevel = 60, maxSkillLevel = 150,
        skillModifier = 0 }
    game:openProfession()
    local me = ForeverAuctionDB.characters["3/Player-1"]
    me.professions["Cuisine"] = { id = 185, level = 207, max = 225, format = 2, at = NOW,
        recipes = { [2545] = { name = "Ragoût", difficulty = 0, output = 2684, quantity = 1, reagents = {} } } }
    me.professions["Pêche"] = { id = 356, level = 150, max = 225, format = 2, at = NOW,
        recipes = { [7620] = { name = "Leurre", difficulty = 0, output = 6529, quantity = 1, reagents = {} } } }
    -- La récolte sans recette et un métier sans nom ne sont pas proposés.
    me.professions["Dépeçage"] = { id = 393, level = 250, max = 300, format = 2, at = NOW, recipes = {} }
    me.professions[""] = { level = 0, max = 0, format = 2, at = NOW, recipes = {} }
    -- Comme ceux de Forever : des cadres (pas des boutons), posés à droite de la fenêtre.
    local tabs = {}
    for i, name in ipairs({ "Alchimie", "Cuisine", "Pêche" }) do
        local tab = CreateFrame("Frame", nil, ProfessionsFrame)
        tab.tooltipText, tab.shown = name, true
        tab:SetPoint("TOPLEFT", ProfessionsFrame, "TOPRIGHT", 0, -60 * i)
        tabs[name] = tab
    end
    ProfessionsFrame.rightProfessionTabs = { tabs.Alchimie, tabs.Cuisine, tabs["Pêche"] }
    return CraftView(game), tabs
end

-- L'onglet [tab] est-il posé, invisible, sur la ligne [row] du menu, dont il est l'enfant ?
local function OnRow(tab, row)
    local point = tab.points[1]
    return point ~= nil and point[2] == row and tab:GetAlpha() == 0 and tab:GetParent() == row
end

-- L'onglet est-il revenu à sa place, visible ?
local function Back(tab, i)
    local point = tab.points[1]
    return #tab.points == 1 and point[2] == ProfessionsFrame and point[5] == -60 * i and tab:GetAlpha() == 1
        and tab:GetParent() == ProfessionsFrame
end

test("fenêtre des métiers ouverte, l'onglet du jeu de chaque autre métier est posé, invisible, sur sa ligne", function()
    local game = Start()
    local view, tabs = WithTabs(game)
    game:click(view.profession)
    local texts = {}
    for _, entry in ipairs(view.menu.list.entries) do
        texts[#texts + 1] = entry.text:match("^(.-)  ")
    end
    expectEqual(table.concat(texts, ","), "Alchimie,Cuisine,Pêche")
    local rows = view.menu.list.rows
    expectEqual(OnRow(tabs.Cuisine, rows[2]), true, "la cuisine sur sa ligne")
    expectEqual(OnRow(tabs["Pêche"], rows[3]), true, "la récolte aussi")
    expectEqual(tabs.Cuisine.points[2][1], "BOTTOMRIGHT")
    expectEqual(tabs.Cuisine.level, 6, "au-dessus de la ligne")
    expectEqual(ForeverAuctionDB.trace.host[1].tab, "Cuisine", "diagnostic : l'onglet posé est relevé")
    expectEqual(Back(tabs.Alchimie, 1), true, "le métier ouvert ne bouge pas")
    -- Le joueur clique : l'onglet du jeu reçoit le clic, puis le menu se ferme et rend les onglets.
    tabs.Cuisine.scripts.OnMouseUp(tabs.Cuisine)
    game:runTimers()
    expectEqual(view.menu.frame.shown, false)
    expectEqual(Back(tabs.Cuisine, 2), true, "la cuisine à sa place")
    expectEqual(Back(tabs["Pêche"], 3), true)
    expectEqual(ForeverAuctionCharDB.craft.profession, "Cuisine", "le volet suivra la cuisine")
    expectNotContains(game:allChat(), "cliquez son onglet")
    expectEqual(game.openedTradeSkill, nil, "le jeu refuse qu'un addon ouvre un métier lui-même")
    -- Diagnostic : la fenêtre du jeu a-t-elle changé une seconde après ?
    game:runTimers(2)
    expectEqual(ForeverAuctionDB.trace.switch[1].wanted, "Cuisine")
    ProfessionsFrame.rightProfessionTabs = nil
end)

-- Les onglets ont une place à l'écran et une icône ; un cadre suit l'onglet de la pêche (colonne).
local function WithPlaces(game, tabs)
    ProfessionsFrame.GetRect = function() return 100, 100, 600, 500 end
    for i, name in ipairs({ "Alchimie", "Cuisine", "Pêche" }) do
        local tab, icon = tabs[name], CreateFrame("Frame")
        icon.GetObjectType = function() return "Texture" end
        icon.IsShown = function() return true end
        icon.GetDrawLayer = function() return "ARTWORK", 0 end
        icon:SetTexture("icon-" .. name)
        icon.GetTexture = function() return "icon-" .. name end
        icon.GetRect = function() return 704, 604 - 60 * i, 32, 32 end
        tab.GetRect = function() return 700, 600 - 60 * i, 40, 50 end
        tab.GetRegions = function() return icon end
    end
    local follower = CreateFrame("Frame", nil, ProfessionsFrame)
    follower:SetPoint("TOPLEFT", tabs["Pêche"], "BOTTOMLEFT", 0, -4)
    follower.GetRect = function() return 700, 366, 40, 50 end
    ProfessionsFrame.GetChildren = function() return tabs.Alchimie, tabs.Cuisine, tabs["Pêche"], follower end
    return follower
end

-- La copie visible de l'onglet [name], laissée à sa place, et l'icône copiée dedans.
local function Ghost(game, name)
    for _, frame in ipairs(game.frames) do
        if rawget(frame, "parentFrame") == ProfessionsFrame and rawget(frame, "text") == name and rawget(frame, "close") then
            for _, region in ipairs(game.frames) do
                local point = rawget(region, "points")[1]
                if point and point[2] == frame and rawget(region, "file") then
                    return frame, region
                end
            end
            return frame
        end
    end
end

test("menu ouvert, une copie de chaque onglet posé reste à sa place, et ceux qui le suivent ne bougent pas", function()
    local game = Start()
    local view, tabs = WithTabs(game)
    local follower = WithPlaces(game, tabs)
    game:click(view.profession)
    expectEqual(OnRow(tabs.Cuisine, view.menu.list.rows[2]), true)
    local ghost, icon = Ghost(game, "Cuisine")
    expectEqual(ghost.shown, true, "la copie de la cuisine se voit")
    expectEqual(table.concat({ unpack(ghost.points[1], 3, 5) }, ","), "BOTTOMLEFT,600,380", "à la place de l'onglet")
    expectEqual(icon and icon.file, "icon-Cuisine", "avec son icône")
    expectEqual(table.concat({ unpack(icon.points[1], 3, 5) }, ","), "BOTTOMLEFT,4,4")
    expectEqual(Ghost(game, "Alchimie"), nil, "le métier ouvert n'a pas besoin de copie")
    -- Le cadre posé sous l'onglet de la pêche reste où il était.
    expectEqual(#follower.points, 1)
    expectEqual(follower.points[1][2], ProfessionsFrame)
    expectEqual(table.concat({ unpack(follower.points[1], 3, 5) }, ","), "BOTTOMLEFT,600,266")
    -- Menu fermé : copies cachées, tout rendu.
    game:click(view.profession)
    expectEqual(ghost.shown, false)
    expectEqual(Back(tabs.Cuisine, 2), true)
    expectEqual(follower.points[1][2], tabs["Pêche"], "il suit de nouveau l'onglet")
    -- Rouvert : la même copie ; un clic dessus ferme le menu (l'onglet revient, prêt à cliquer).
    game:click(view.profession)
    expectEqual((Ghost(game, "Cuisine")), ghost)
    expectEqual(ghost.shown, true)
    ghost.scripts.OnMouseUp(ghost)
    expectEqual(view.menu.frame.shown, false)
    expectEqual(Back(tabs.Cuisine, 2), true)
    ProfessionsFrame.rightProfessionTabs, ProfessionsFrame.GetRect, ProfessionsFrame.GetChildren = nil, nil, nil
end)

test("en combat, rien n'est posé : le chat dit que c'est hors combat ; fermer le menu ou le volet rend les onglets", function()
    local game = Start()
    local view, tabs = WithTabs(game)
    InCombatLockdown = function() return true end
    game:click(view.profession)
    expectEqual(Back(tabs.Cuisine, 2), true)
    game:click(view.menu.list.rows[2])
    expectContains(game:lastChat(), "hors combat")
    expectEqual((ForeverAuctionDB.trace or {}).row, nil, "rien n'était posé sur la ligne")
    InCombatLockdown = nil
    -- Diagnostic : la ligne a le clic alors que l'onglet est posé dessus.
    game:click(view.profession)
    game:click(view.menu.list.rows[2])
    expectEqual(ForeverAuctionDB.trace.row[1].wanted, "Cuisine")
    expectEqual(Back(tabs.Cuisine, 2), true, "le menu fermé rend l'onglet")
    -- Le même bouton referme le menu.
    game:click(view.profession)
    expectEqual(OnRow(tabs.Cuisine, view.menu.list.rows[2]), true)
    game:click(view.profession)
    expectEqual(Back(tabs.Cuisine, 2), true)
    -- Le volet se ferme, menu ouvert (le menu caché avec lui).
    game:click(view.profession)
    view.menu.frame.scripts.OnHide(view.menu.frame)
    expectEqual(Back(tabs.Cuisine, 2), true)
    ProfessionsFrame.rightProfessionTabs = nil
end)

test("sans onglet pour ce métier, le chat dit de cliquer son onglet ; fenêtre fermée, le menu montre ce qui est noté", function()
    local game = Start()
    local view, tabs = WithTabs(game)
    ProfessionsFrame.rightProfessionTabs = nil
    game:click(view.profession)
    expectEqual(Back(tabs.Cuisine, 2), true, "rien n'est posé")
    game:click(view.menu.list.rows[2])
    expectContains(game:lastChat(), "Cuisine : cliquez son onglet à droite de la fenêtre des métiers.")
    -- À l'hôtel des ventes (fenêtre des métiers fermée), un clic montre le métier noté.
    ProfessionsFrame.shown = false
    game:fire("TRADE_SKILL_CLOSE")
    game:openAuctionHouse("Alliance")
    local dock = game:dock()
    game:click(dock.tabs.buttons.craft)
    game:runTimers()
    local craft = dock.customs.craft
    game:click(craft.profession)
    game:click(craft.menu.list.rows[2])
    game:runTimers()
    expectContains(craft.profession.text:GetText(), "Cuisine")
end)

test("un métier sans nom (le jeu en donne pendant un changement) n'est pas noté", function()
    local game = Start()
    game.profession = { professionName = "", skillLevel = 0, maxSkillLevel = 0, skillModifier = 0 }
    game:openProfession()
    expectEqual(ForeverAuctionDB.characters["3/Player-1"].professions, nil)
end)

-- ---------------------------------------------------------------------------
-- Ce que le client de Forever fait autrement

test("le niveau vient du métier de base quand la partie du métier dit 0/0, comme dans Forever", function()
    local game = Start()
    game.childProfession = { professionName = "Alchimie de Kalimdor", skillLevel = 0, maxSkillLevel = 0 }
    game:openProfession()
    expectEqual(CraftView(game).profession.text:GetText(), "Alchimie  |cff9d9d9d60 / 150|r")
    expectEqual(ForeverAuctionDB.characters["3/Player-1"].professions["Alchimie"].max, 150)
end)

test("la partie du métier sert quand elle a son niveau", function()
    local game = Start()
    game.childProfession = { professionName = "Alchimie de Kalimdor", skillLevel = 80, maxSkillLevel = 225 }
    game:openProfession()
    expectEqual(CraftView(game).profession.text:GetText(), "Alchimie  |cff9d9d9d80 / 225|r")
end)

test("le volet se pose après les onglets des métiers qui dépassent de la fenêtre", function()
    local game = Start()
    ProfessionsFrame.GetRight = function() return 800 end
    ProfessionsFrame.GetEffectiveScale = function() return 1 end
    local function Tab(right)
        return { IsShown = function() return true end, GetRight = function() return right end,
            GetEffectiveScale = function() return 1 end }
    end
    ProfessionsFrame.ProfessionsOverviewTab = Tab(850)
    ProfessionsFrame.rightProfessionTabs = { Tab(862), Tab(858) }
    game:openProfession()
    local point = game:dock().panel.points[1]
    expectEqual(point[1], "TOPLEFT")
    expectEqual(point[3], "TOPRIGHT")
    expectEqual(point[4], 64, "2 + 62 qui dépassent")
end)

test("les montants prennent les icônes de pièces du jeu (C_CurrencyInfo dans Forever)", function()
    Start()
    C_CurrencyInfo = { GetCoinTextureString = function(copper) return "pièces:" .. copper end }
    expectEqual(ForeverAuction.Money(150), "pièces:150")
end)

test("les fenêtres de l'addon arrêtent la souris : les clics ne passent pas derrière", function()
    local game = Start()
    game:openProfession()
    game:openAuctionHouse("Alliance")
    game:slash("import")
    expectEqual(game:dock().panel.mouse, true, "volet des métiers")
    expectEqual(game:dock().panel.mouse, true, "volet de l'hôtel des ventes")
    expectEqual(ForeverAuction.importFrame.mouse, true, "fenêtre d'import")
end)


-- ---------------------------------------------------------------------------
-- Modes en onglets nommés, titres des colonnes

test("chaque mode a son onglet nommé et ses titres de colonnes ; Coût avec revente montre un gain ou un coût par point", function()
    local game = Start()
    game:openProfession()
    local view = CraftView(game)
    expectEqual(view.modes.progress.label:GetText(), "Coût par point", "l'onglet choisi montre son nom")
    expectEqual(view.countHead:GetText(), "Chance")
    expectEqual(view.amountHead:GetText(), "Coût / point")
    game:click(view.modes.resale)
    expectEqual(view.modes.resale.selected, true)
    expectEqual(view.modes.resale.label:GetText(), "Coût avec revente")
    expectEqual(view.amountHead:GetText(), "Gain ou coût")
    local rows = view.list.entries
    expectEqual(rows[1].amount, "|cff40ff40+ 64c|r", "la fabrication rapporte")
    expectEqual(rows[1].count, "|cffffff0088 %|r", "la chance reste affichée")
    -- 3447 dépliée (lignes 1 à 5), puis 7836 : sans prix à l'hôtel, comptée sans revente, en gris.
    expectEqual(rows[6].amount, "|cff9d9d9d- 1s 20c|r|cff9d9d9d / pt|r")
    rows[6].tooltip(GameTooltip)
    expectContains(GameTooltip.lines[#GameTooltip.lines], "compté sans revente")
    expectContains(game:dock().total:GetText(), "Commission de l'HV : 5 % déduite")
    -- Rentable, composants achetés : la vente nette, puis le gain.
    game:click(view.modes.profit)
    expectEqual(view.countHead:GetText(), "Vente nette")
    expectEqual(view.list.entries[1].count, "1s 42c")
    -- Rentable avec vos composants : ce qui manque, puis le gain ; tout en sac, une coche verte.
    game:click(view.modes.sale)
    expectEqual(view.countHead:GetText(), "À acheter")
    expectEqual(view.list.entries[1].count, "78c")
    game.bags[0] = { { 2589, 2 }, { 3371, 1 } }
    game:fire("BAG_UPDATE_DELAYED")
    game:runTimers()
    expectContains(view.list.entries[1].count, "|T", "une coche")
    expectEqual(view.list.entries[1].amount, "|cff40ff40+ 1s 42c|r")
end)

test("un mode inconnu (enregistré par une autre version) redevient Coût par point", function()
    local game = Start()
    ForeverAuctionCharDB = { craft = { mode = "ancien" } }
    game:openProfession()
    expectEqual(CraftView(game).modes.progress.selected, true)
end)

-- ---------------------------------------------------------------------------
-- Métiers jamais ouverts : un bouton ouvre leur fenêtre dans le jeu

-- Alchimie et Cuisine ont une fenêtre de fabrication ; l'herboristerie
-- (récolte) n'en a pas. Le sort de l'alchimie ouvre sa fenêtre.
local function WithBook(game)
    game:learnProfessions({
        { slot = 1, name = "Alchimie", icon = 136240, rank = 60, max = 150, id = 171, spell = 2259 },
        { slot = 2, name = "Herboristerie", rank = 70, max = 150, id = 182, spell = 2383, crafting = false },
        { slot = 5, name = "Cuisine", icon = 133971, rank = 1, max = 75, id = 185, spell = 2550 },
    })
    game.spellOpens[2259] = { professionID = 171, professionName = "Alchimie", skillLevel = 60, maxSkillLevel = 150,
        skillModifier = 0 }
end

-- Une place à l'écran pour [frame] (le bouton sûr s'y pose).
local function Place(frame)
    frame.GetRect = function() return 40, 300, 220, 24 end
    return frame
end

local function AuctionCraft(game)
    game:openAuctionHouse("Alliance")
    game:click(game:dock().tabs.buttons.craft)
    game:runTimers()
    return CraftView(game)
end

test("les métiers du personnage viennent du livre des sorts, fenêtre fermée ; la récolte n'en fait pas partie", function()
    local game = Start()
    WithBook(game)
    local professions = ForeverAuction.CharacterProfessions()
    expectEqual(#professions, 2)
    expectEqual(professions[1].name, "Alchimie")
    expectEqual(professions[1].spell, 2259)
    expectEqual(professions[1].id, 171)
    expectEqual(professions[2].name, "Cuisine", "après les trous de GetProfessions")
    -- Un jeu qui ne dit pas quel sort ouvre une fenêtre : la récolte est écartée par son numéro.
    C_TradeSkillUI.CanTradeSkillShowCraftingUI = nil
    expectEqual(#ForeverAuction.CharacterProfessions(), 2)
end)

test("rien de noté, à l'hôtel : un bouton par métier ; survolé, le bouton sûr du jeu lance le sort qui l'ouvre", function()
    local game = Start()
    WithBook(game)
    local view = AuctionCraft(game)
    expectContains(view.empty:GetText(), "que sa fenêtre ouverte")
    expectEqual(view.opens[1].shown, true)
    expectContains(view.opens[1]:GetText(), "Ouvrir Alchimie")
    expectContains(view.opens[1]:GetText(), "|T136240:16|t")
    expectContains(view.opens[2]:GetText(), "Ouvrir Cuisine")
    expectEqual(view.opens[3].shown, false, "pas l'herboristerie")
    -- Survol : le bouton sûr se pose à la place du bouton, à l'écran, avec le sort du métier.
    local button = Place(view.opens[1])
    button.scripts.OnEnter(button)
    local secure = ForeverAuction.Kit.Secure()
    expectEqual(secure.shown, true)
    expectEqual(secure:GetAttribute("type"), "spell")
    expectEqual(secure:GetAttribute("spell"), 2259)
    expectEqual(secure.points[1][2], UIParent, "accroché à l'écran, pas au volet")
    expectEqual(secure.points[1][4], 40)
    expectEqual(secure.points[1][5], 300)
    -- Le clic du joueur ouvre l'alchimie dans le jeu : ses recettes sont notées, la vue les montre.
    game:click(secure)
    game:runTimers()
    expectEqual(game.secureActions[1].spell, 2259)
    expectEqual(game.openedTradeSkill, nil, "rien d'appelé que le jeu refuse")
    expectEqual(view.list.entries[1].text, "|cffff8040Potion de soins inférieure|r")
    expectEqual(view.opens[1].shown, false)
    -- Quitter le bouton sûr le retire.
    secure.scripts.OnLeave(secure)
    expectEqual(secure.shown, false)
end)

test("en combat, le bouton sûr ne se pose pas : le chat le dit ; il part à l'entrée en combat", function()
    local game = Start()
    WithBook(game)
    local view = AuctionCraft(game)
    local button = Place(view.opens[1])
    button.scripts.OnEnter(button)
    local secure = ForeverAuction.Kit.Secure()
    expectEqual(secure.shown, true)
    -- L'entrée en combat (encore permise à cet instant) le retire.
    game:fire("PLAYER_REGEN_DISABLED")
    expectEqual(secure.shown, false)
    InCombatLockdown = function() return true end
    button.scripts.OnEnter(button)
    expectEqual(secure.shown, false)
    game:click(button)
    expectContains(game:lastChat(), "ouvrir un métier : hors combat seulement.")
    InCombatLockdown = nil
end)

test("sans métier dans le livre des sorts, le bouton ouvre les métiers du jeu (micro-menu)", function()
    local game = Start()
    ProfessionMicroButton = CreateFrame("Button")
    local view = AuctionCraft(game)
    expectContains(view.opens[1]:GetText(), "Ouvrir les métiers du jeu")
    expectEqual(view.opens[2].shown, false)
    local button = Place(view.opens[1])
    button.scripts.OnEnter(button)
    local secure = ForeverAuction.Kit.Secure()
    expectEqual(secure:GetAttribute("type"), "click")
    expectEqual(secure:GetAttribute("clickbutton"), ProfessionMicroButton)
    expectEqual(secure:GetAttribute("spell"), nil, "le sort d'avant est effacé")
end)

test("un métier jamais ouvert est dans le menu : à l'hôtel, sa ligne ouvre sa fenêtre par le bouton sûr", function()
    local game = Start()
    WithBook(game)
    game:openProfession()
    game:fire("TRADE_SKILL_CLOSE")
    ProfessionsFrame.shown = false
    local view = AuctionCraft(game)
    expectEqual(view.opens[1].shown, false, "un métier noté : pas de bouton")
    game:click(view.profession)
    local entries = view.menu.list.entries
    expectEqual(#entries, 2)
    expectEqual(entries[2].text, "Cuisine  |cff9d9d9dà ouvrir une fois|r")
    local row = Place(view.menu.list.rows[2])
    row.scripts.OnEnter(row)
    local secure = ForeverAuction.Kit.Secure()
    expectEqual(secure:GetAttribute("spell"), 2550)
    game:click(secure)
    game:runTimers()
    expectEqual(view.menu.frame.shown, false, "le menu se ferme")
    expectEqual(ForeverAuctionCharDB.craft.profession, "Cuisine", "le volet suivra la cuisine")
end)

test("fenêtre des métiers ouverte, un métier jamais ouvert est dans le menu, sans bouton sûr", function()
    local game = Start()
    WithBook(game)
    game.profession = { professionID = 171, professionName = "Alchimie", skillLevel = 60, maxSkillLevel = 150,
        skillModifier = 0 }
    game:openProfession()
    local view = CraftView(game)
    expectEqual(view.opens[1].shown, false)
    game:click(view.profession)
    local row = Place(view.menu.list.rows[2])
    expectEqual(view.menu.list.entries[2].secure, nil, "aux métiers, l'onglet du jeu sert")
    game:click(row)
    expectContains(game:lastChat(), "Cuisine : cliquez son onglet")
end)
