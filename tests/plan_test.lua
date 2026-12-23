-- Tests de l'import du texte FA1 de l'app : lecture, refus, fenêtre,
-- remplacement et fusion, lignes de l'infobulle.

-- Même exemple que test/addon_transfer_test.dart dans l'app : l'addon lit
-- exactement ce que l'app écrit.
local EXAMPLE = "FA1/eu/111/p1=Halariel;p2=Brumelin;l1.g=eob,1zx*k;l1.cnu*3=1zx*6,2ln*3;"
    .. "l0.o=l9*2;l2.d=3a*5;s=l9,1zx;a=l9+2s,1zx-11/1p4sun9"

local function Import(game, text, mode)
    game:slash("import")
    local status = game:paste(text)
    game:click(ForeverAuction.importButtons[mode or "replace"])
    return status
end

-- ---------------------------------------------------------------------------
-- Lecture

test("le texte de l'app est lu : personnages, buts, quantités, suivis et alertes", function()
    Game.start({ now = NOW })
    local plan = ForeverAuction.ParseTransfer(EXAMPLE)
    expectEqual(plan.region, "eu")
    expectEqual(plan.house, 111)
    expectEqual(#plan.groups, 4)
    local gear, craft, other, dungeon = plan.groups[1], plan.groups[2], plan.groups[3], plan.groups[4]
    expectEqual(gear.character, "Halariel")
    expectEqual(gear.goal, "g")
    expectEqual(gear.items[1].item, 19019)
    expectEqual(gear.items[1].quantity, 1)
    expectEqual(gear.items[2].item, 2589)
    expectEqual(gear.items[2].quantity, 20)
    expectEqual(craft.goal, "c")
    expectEqual(craft.crafted, 858)
    expectEqual(craft.crafts, 3)
    expectEqual(other.character, nil)
    expectEqual(dungeon.character, "Brumelin")
    expectEqual(plan.lines, 6)
    expectEqual(plan.followed[765], true)
    expectEqual(plan.alerts[2589].below, true)
    expectEqual(plan.alerts[2589].threshold, 37)
    expectEqual(plan.alerts[765].below, false)
end)

test("un texte tronqué, modifié ou étranger est refusé, sans rien exécuter", function()
    Game.start({ now = NOW })
    local cases = {
        { EXAMPLE:sub(1, -3), "incomplet ou modifié" },
        { EXAMPLE:gsub("Halariel", "Halariem"), "incomplet ou modifié" },
        { "print('pirate')", "pas un texte de Forever Auction" },
        { "FA2/eu/111/s=1/abc", "autre version" },
    }
    for _, case in ipairs(cases) do
        local plan, problem = ForeverAuction.ParseTransfer(case[1])
        expectEqual(plan, nil, case[1])
        expectContains(problem, case[2], case[1])
    end
end)

test("un texte de l'autre région est refusé à l'import", function()
    local game = StartInEurope()
    game:slash("import")
    local status = game:paste(WithCheck("FA1/us/111/s=1zx"))
    expectContains(status, "vient de l'app réglée sur Amériques ; vous jouez en Europe.")
    expectEqual(ForeverAuction.importButtons.replace.enabled, false)
end)

-- ---------------------------------------------------------------------------
-- Fenêtre d'import

test("/fah import guide en trois étapes : le code, l'adresse qui le contient, puis le texte", function()
    local game = StartInEurope()
    game:slash("import")
    local FA = ForeverAuction
    expectEqual(FA.importFrame.shown, true)
    expectEqual(game.focus, FA.importCode, "le curseur attend le code")
    expectEqual(FA.importStep, 1)
    expectEqual(FA.importAddress:GetText(), "", "pas d'adresse sans code")

    game:type(FA.importCode, "h2z-4da")
    expectEqual(FA.importAddress:GetText(), "foreverauction.web.app/addon#H2Z4DA")
    expectEqual(game.focus, FA.importAddress, "l'adresse est prête à copier")
    expectEqual(FA.importStep, 2)

    expectEqual(game:copy(), "foreverauction.web.app/addon#H2Z4DA")
    expectContains(FA.importStatus:GetText(), "Adresse copiée")
    expectEqual(game.focus, FA.importBox, "le curseur attend le texte")
    expectEqual(FA.importStep, 3)
    expectEqual(FA.importButtons.replace.enabled, false)

    expectEqual(game:paste("  " .. EXAMPLE .. "\n"), "Lignes à acheter : 6 · Suivis : 2 · Alertes : 2 (Halariel, Brumelin)")
    expectEqual(FA.importButtons.replace.enabled, true)
end)

test("un code incomplet ou impossible ne donne pas d'adresse, et un signe exclu est expliqué", function()
    local game = StartInEurope()
    game:slash("import")
    local FA = ForeverAuction
    game:type(FA.importCode, "H2Z")
    expectEqual(FA.importAddress:GetText(), "")
    expectContains(FA.importStatus:GetText(), "Collez-le directement en 3", "pas d'erreur pendant la frappe")
    for _, wrong in ipairs({ "H2Z40A", "H2Z4L", "H2Z4DAB" }) do
        game:type(FA.importCode, wrong)
        expectEqual(FA.importAddress:GetText(), "", wrong)
        expectContains(FA.importStatus:GetText(), "Un code a 6 signes", wrong)
        expectEqual(FA.importStep, 1, wrong)
    end
    game:type(FA.importCode, "H2Z4DA")
    game:type(FA.importCode, "H2Z4D")
    expectEqual(FA.importAddress:GetText(), "", "code effacé : adresse aussi")
    FA.importAddress:SetFocus()
    expectEqual(game.focus, FA.importCode, "sans code, le curseur revient au code")
end)

test("à droite de l'adresse, le repère passe de Ctrl+C à Copiée, et revient si on recommence", function()
    local game = StartInEurope()
    game:slash("import")
    local FA = ForeverAuction
    expectEqual(FA.importMark:GetText(), "", "rien à copier sans code")
    game:type(FA.importCode, "H2Z4DA")
    expectEqual(FA.importMark:GetText(), "Ctrl+C")
    game:copy()
    expectContains(FA.importMark:GetText(), "Copiée")
    expectEqual(FA.importStep, 3)
    FA.importAddress:SetFocus()
    expectEqual(FA.importMark:GetText(), "Ctrl+C", "de retour à l'étape 2")
    game:copy()
    game:type(FA.importCode, "H2Z4DB")
    expectEqual(FA.importMark:GetText(), "Ctrl+C", "nouvelle adresse, pas encore copiée")
    game:copy()
    game:type(FA.importCode, "H2Z4D")
    expectEqual(FA.importMark:GetText(), "", "code effacé")
end)

test("l'adresse à copier revient si on la modifie", function()
    local game = StartInEurope()
    game:slash("import")
    game:type(ForeverAuction.importCode, "H2Z4DA")
    game:type(ForeverAuction.importAddress, "autre chose")
    expectEqual(ForeverAuction.importAddress:GetText(), "foreverauction.web.app/addon#H2Z4DA")
end)

test("le texte de l'app collé dans le champ du code est lu quand même", function()
    local game = StartInEurope()
    game:slash("import")
    local FA = ForeverAuction
    game:type(FA.importCode, EXAMPLE)
    expectEqual(FA.importCode:GetText(), "")
    expectEqual(FA.importBox:GetText(), EXAMPLE)
    expectContains(FA.importStatus:GetText(), "Lignes à acheter : 6")
    expectEqual(FA.importStep, 3)
    expectEqual(FA.importButtons.replace.enabled, true)
end)

test("la fenêtre d'import rouverte repart du code, tout est vide", function()
    local game = StartInEurope()
    game:slash("import")
    local FA = ForeverAuction
    game:type(FA.importCode, "H2Z4DA")
    game:paste(EXAMPLE)
    game:slash("import")
    expectEqual(FA.importCode:GetText() .. FA.importAddress:GetText() .. FA.importBox:GetText(), "")
    expectEqual(FA.importStep, 1)
    expectEqual(game.focus, FA.importCode)
    expectEqual(FA.importButtons.replace.enabled, false)
end)

test("la fenêtre d'import dit où trouver l'app, sans changer d'étape", function()
    local game = StartInEurope()
    game:slash("import")
    local app = ForeverAuction.importAppAddress
    app:SetFocus()
    expectEqual(game:copy(), "foreverauction.web.app")
    expectContains(ForeverAuction.importStatus:GetText(), "Adresse copiée")
    expectEqual(game.focus, app)
    game:type(app, "autre")
    expectEqual(app:GetText(), "foreverauction.web.app")
end)

test("Remplacer range la liste, le dit et ferme la fenêtre", function()
    local game = StartInEurope()
    Import(game, EXAMPLE)
    expectEqual(ForeverAuctionDB.list.region, "eu")
    expectEqual(#ForeverAuctionDB.list.groups, 4)
    expectEqual(ForeverAuctionDB.list.groups[1].origin, "app")
    expectContains(game:lastChat(), "Liste importée : Lignes à acheter : 6")
    expectEqual(ForeverAuction.importFrame.shown, false)
end)

test("Remplacer efface l'ancienne liste ; Fusionner la garde et met à jour les mêmes lignes", function()
    local game = StartInEurope()
    Import(game, EXAMPLE)
    -- Halariel, équipement : 2589 passe à 30, 4306 s'ajoute ; un nouveau suivi.
    local update = WithCheck("FA1/eu/111/p1=Halariel;l1.g=1zx*u,3bm;s=3bm")
    Import(game, update, "merge")
    local list = ForeverAuctionDB.list
    expectEqual(#list.groups, 4)
    local gear = list.groups[1]
    expectEqual(gear.items[2].quantity, 30)
    expectEqual(gear.items[3].item, 4306)
    expectEqual(list.followed[765], "app")
    expectEqual(list.followed[4306], "app")
    expectEqual(list.alerts[2589].threshold, 37)
    Import(game, update, "replace")
    expectEqual(#ForeverAuctionDB.list.groups, 1)
    expectEqual(ForeverAuctionDB.list.followed[765], nil)
end)

-- La liste du jeu, revenue de l'app où 19019 a été retiré et 118 acheté : même
-- texte que test/addon_transfer_test.dart dans l'app.
local RETURNED = "p1=Halariel;l1.g=1zx*k;l1.c1w6*6=l9*6,1w1*6"

local function FillGameList()
    local List = ForeverAuction.List
    List.Add({ goal = "g", items = { { item = 19019, quantity = 1 }, { item = 2589, quantity = 20 } } })
    List.Add({ goal = "c", crafted = 2454, crafts = 6, items = { { item = 765, quantity = 6 }, { item = 2449, quantity = 6 } } })
    List.Add({ goal = "d", items = { { item = 118, quantity = 5 } } })
    List.Add({ character = "Brumelin", goal = "g", items = { { item = 2589, quantity = 2 } } })
end

test("aller-retour par l'app : Remplacer retire du jeu ce que l'app a retiré ou acheté, pas les autres personnages", function()
    local game = StartInEurope()
    FillGameList()
    Import(game, WithCheck("FA1/eu/111/" .. RETURNED), "replace")
    local groups = ForeverAuctionDB.list.groups
    expectEqual(#groups, 3)
    expectEqual(groups[1].character, "Brumelin")
    expectEqual(groups[1].origin, "game")
    expectEqual(groups[2].goal, "g")
    expectEqual(#groups[2].items, 1, "19019 retiré")
    expectEqual(groups[2].items[1].item, 2589)
    expectEqual(groups[3].crafted, 2454)
    expectEqual(groups[3].crafts, 6)
end)

test("aller-retour par l'app : Fusionner garde toute la liste du jeu", function()
    local game = StartInEurope()
    FillGameList()
    Import(game, WithCheck("FA1/eu/111/" .. RETURNED), "merge")
    local groups = ForeverAuctionDB.list.groups
    expectEqual(#groups, 4)
    expectEqual(#groups[1].items, 2)
end)

test("un personnage reçu sans objets (tout acheté dans l'app) : Remplacer vide sa liste", function()
    local game = StartInEurope()
    FillGameList()
    local status = Import(game, WithCheck("FA1/eu/111/p1=Halariel"), "replace")
    expectEqual(status, "Lignes à acheter : 0 · Suivis : 0 · Alertes : 0 (Halariel)")
    expectEqual(#ForeverAuctionDB.list.groups, 1)
    expectEqual(ForeverAuctionDB.list.groups[1].character, "Brumelin")
end)

test("Remplacer garde les étoiles mises en jeu", function()
    local game = StartInEurope()
    Import(game, EXAMPLE)
    ForeverAuction.List.SetFollowed(4306, true)
    Import(game, WithCheck("FA1/eu/111/p1=Halariel;l1.g=1zx"), "replace")
    expectEqual(ForeverAuctionDB.list.followed[4306], "game")
    expectEqual(ForeverAuctionDB.list.followed[765], nil, "celle de l'app est remplacée")
end)

test("la liste importée des versions 0.4 à 0.6 devient la liste, venue de l'app", function()
    local game = StartInEurope({ db = { plan = { region = "eu", house = 111, importedAt = NOW - DAY,
        groups = { { character = "Halariel", goal = "g", items = { { item = 2589, quantity = 20 } } } },
        followed = { [765] = true }, alerts = { [2589] = { below = true, threshold = 37 } } } } })
    expectContains(Plain(game:hover(2589)), "[panier]20 [cloche verte] |")
    local list = ForeverAuctionDB.list
    expectEqual(list.groups[1].origin, "app")
    expectEqual(list.followed[765], "app")
    expectEqual(list.alerts[2589].threshold, 37)
    expectEqual(ForeverAuctionDB.plan, nil)
end)

test("un texte de l'autre région remplace toute la liste, même à la fusion", function()
    local game = StartInEurope()
    ForeverAuction.List.Add({ goal = "o", items = { { item = 2589, quantity = 1 } } })
    ForeverAuctionDB.list.region = "us"
    Import(game, EXAMPLE, "merge")
    expectEqual(#ForeverAuctionDB.list.groups, 4)
    expectEqual(ForeverAuctionDB.list.region, "eu")
end)

-- ---------------------------------------------------------------------------
-- Infobulle

test("l'infobulle marque d'icônes la liste (quantité totale), le suivi et l'alerte atteinte, sur la même ligne", function()
    local game = StartInEurope()
    game.itemNames[858] = "Potion de soins inférieure"
    Import(game, EXAMPLE)
    -- 20 pour l'équipement et 6 pour la potion ; 37 pc au serveur, seuil 37 pc : atteinte.
    expectEqual(Plain(game:hover(2589)), "Prix HV (1200 en vente)  [panier]26 [étoile] [cloche verte] | "
        .. "37c|cff9d9d9d (il y a 1 h)|r  |cff40ff40-26 %|r|cff9d9d9d sur 7 j|r  |cff40ff40gain 35c|r")
end)

test("un objet sans prix mais dans la liste a quand même sa ligne", function()
    local game = StartInEurope()
    Import(game, EXAMPLE)
    expectEqual(Plain(game:hover(19019)), "Prix HV  [panier]1 | |cff9d9d9dpas de prix|r")
end)

test("une alerte pas encore atteinte garde sa cloche dorée", function()
    local game = StartInEurope()
    Import(game, EXAMPLE)
    -- 100 pc au serveur, seuil 1 pa au-dessus : atteinte ; sous un seuil plus haut, non.
    expectContains(Plain(game:hover(765)), "[panier]2 [étoile] [cloche verte] |")
    ForeverAuctionDB.list.alerts[765].threshold = 200
    expectContains(Plain(game:hover(765)), "[panier]2 [étoile] [cloche] |")
end)
