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

test("/fah import ouvre la fenêtre, qui guide puis résume le texte collé", function()
    local game = StartInEurope()
    game:slash("import")
    expectEqual(ForeverAuction.importFrame.shown, true)
    expectContains(ForeverAuction.importStatus:GetText(), "Collez ici le texte copié dans l'app")
    expectEqual(ForeverAuction.importButtons.replace.enabled, false)
    local status = game:paste("  " .. EXAMPLE .. "\n")
    expectEqual(status, "Lignes à acheter : 6 · Suivis : 2 · Alertes : 2 (Halariel, Brumelin)")
    expectEqual(ForeverAuction.importButtons.replace.enabled, true)
end)

test("la fenêtre d'import montre l'adresse de la page des codes, qui revient si on la modifie", function()
    local game = StartInEurope()
    game:slash("import")
    local address = ForeverAuction.importAddress
    expectEqual(address:GetText(), "foreverauction.web.app/addon")
    address:SetText("autre chose")
    address.scripts.OnTextChanged(address, true)
    expectEqual(address:GetText(), "foreverauction.web.app/addon")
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
