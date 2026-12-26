-- Tests de ForeverAuction : langue, chargement des prix de la région,
-- décodage, infobulle et choix de l'hôtel.

-- ---------------------------------------------------------------------------
-- Langue

test("chaque langue du jeu prend sa traduction, l'anglais sinon", function()
    local expected = {
        frFR = "fr", enUS = "en", enGB = "en", deDE = "de", esES = "es", esMX = "es",
        ptBR = "pt", itIT = "it", koKR = "en", ruRU = "en",
    }
    for locale, text in pairs(expected) do
        Game.start({ locale = locale })
        expectEqual(ForeverAuction.T("fr", "en", "de", "es", "pt", "it"), text, locale)
    end
end)

test("une traduction manquante tombe sur l'anglais", function()
    Game.start({ locale = "deDE" })
    expectEqual(ForeverAuction.T("fr", "en"), "en")
end)

-- ---------------------------------------------------------------------------
-- Chargement des prix

test("en Europe, la connexion charge les prix européens et l'hôtel de la faction", function()
    local game = StartInEurope()
    expectEqual(game.loadRequests[1], "ForeverAuction_PrixEU")
    expectEqual(game:lastChat(), "|cffe6cc80Forever Auction|r : HV 111 · Alliance · Normal (par défaut) : "
        .. "43 objets, prix du serveur il y a 1 h.")
end)

test("en Amériques, la connexion demande l'addon de prix US", function()
    local game = Game.start({ region = 1, now = NOW, addons = { ForeverAuction_PrixUS = Americas() } })
    game:login()
    expectEqual(game.loadRequests[1], "ForeverAuction_PrixUS")
    expectContains(game:lastChat(), "HV 111")
end)

test("une région du jeu sans addon de prix le dit", function()
    local game = Game.start({ region = 2, now = NOW })
    game:login()
    expectEqual(#game.loadRequests, 0)
    expectContains(game:lastChat(), "pas de prix pour cette région du jeu.")
end)

test("un addon de prix désactivé est nommé, avec la raison du jeu", function()
    local game = StartInEurope({ addons = { ForeverAuction_PrixEU = "DISABLED" } })
    expectContains(game:lastChat(), "activez l'addon ForeverAuction_PrixEU (Désactivé).")
    expectEqual(game:hover(2589), "")
end)

test("des prix d'une autre région ne sont pas affichés", function()
    local game = StartInEurope({ addons = { ForeverAuction_PrixEU = Americas() } })
    expectContains(game:lastChat(), "ceux d'une autre région (us).")
    expectEqual(game:hover(2589), "")
end)

test("des prix d'un autre format demandent une mise à jour", function()
    local data = Europe()
    data.format = 1
    local game = StartInEurope({ addons = { ForeverAuction_PrixEU = data } })
    expectContains(game:lastChat(), "prix d'un autre format : mettez Forever Auction à jour.")
end)

-- ---------------------------------------------------------------------------
-- Décodage

test("un grand hôtel se décode par tranches, sans figer le jeu", function()
    local items = {}
    for i = 1, 2500 do
        items[i] = { i * 3, i, 1 }
    end
    local data = Europe()
    data.houses[111].items = EncodeItems(items)
    local game = Game.start({ now = NOW, addons = { ForeverAuction_PrixEU = data } })
    game:fire("PLAYER_LOGIN")
    expectEqual(ForeverAuction.Decoded(111), nil, "pas fini à la première image")
    game:runTimers()
    local house = ForeverAuction.Decoded(111)
    expectEqual(house.count, 2500)
    expectEqual(house.low[7500], 2500)
    expectContains(game:lastChat(), "2500 objets")
end)

-- ---------------------------------------------------------------------------
-- Infobulle

test("une seule ligne : le prix, l'âge du relevé et l'écart au prix habituel des 7 jours, sans « achetez »", function()
    local game = StartInEurope()
    expectEqual(game:hover(2589), "Prix HV (1200 en vente) | 37c|cff9d9d9d (il y a 1 h)|r  |cff40ff40-26 %|r|cff9d9d9d sur 7 j|r  |cff40ff40gain 35c|r")
end)

test("une pile des sacs a le prix de la pile, avec « x » et le nombre ; une seule, le prix de l'objet", function()
    local game = StartInEurope()
    game.bags[0] = { { 2589, 20 }, { 2589, 1 } }
    expectEqual(game:hoverBag(0, 1),
        "Prix HV (1200 en vente) | 7s 40c|cff9d9d9d x20 (il y a 1 h)|r  |cff40ff40-26 %|r|cff9d9d9d sur 7 j|r  |cff40ff40gain 7s 3c|r")
    expectEqual(game:hoverBag(0, 2), "Prix HV (1200 en vente) | 37c|cff9d9d9d (il y a 1 h)|r  |cff40ff40-26 %|r|cff9d9d9d sur 7 j|r  |cff40ff40gain 35c|r")
    -- Un sac qui regroupe les piles (EllesmereUI) : le total montré sur l'icône (34), pas la pile de l'infobulle (14).
    game.bags[0][3] = { 2589, 14 }
    expectContains(game:hoverBag(0, 3, 34), "| 12s 58c|cff9d9d9d x34 (il y a 1 h)|r")
    expectContains(game:hoverBag(0, 3, 14), "| 5s 18c|cff9d9d9d x14 (il y a 1 h)|r")
    -- Un lien (chat, liste) : le prix de l'objet.
    expectContains(game:hover(2589), "| 37c|cff9d9d9d (il y a 1 h)|r")
end)

test("gain ou perte d'une vente à l'hôtel plutôt qu'au marchand, commission de l'hôtel affiché déduite", function()
    local game = StartInEurope()
    -- 37c à l'hôtel, 5 % de commission : 35c ; le marchand en donne 40c : perte de 5c.
    game.sellPrices = { [2589] = 40 }
    expectContains(game:hover(2589), "  |cffff6060perte 5c|r")
    -- Une pile de 20 : 7s 3c contre 8s 0c.
    game.bags[0] = { { 2589, 20 } }
    expectContains(game:hoverBag(0, 1), "  |cffff6060perte 97c|r")
    -- À l'hôtel neutre : 60c, 15 % de commission, 51c ; sans prix du marchand, tout est gain.
    game.sellPrices = nil
    game:openAuctionHouse(nil)
    expectContains(game:hover(2589), "| 60c")
    expectContains(game:hover(2589), "  |cff40ff40gain 51c|r")
end)

test("un exemplaire lié garde son prix, sans gain ni perte : il ne se vend plus", function()
    local game = StartInEurope()
    local bindings = Enum.TooltipDataItemBinding
    local function Hover(bonding, text)
        return game:hover(2589, { { leftText = "Étoffe de lin" }, { leftText = text or "liaison", bonding = bonding } })
    end
    local price = "Prix HV (1200 en vente) | 37c|cff9d9d9d (il y a 1 h)|r  |cff40ff40-26 %|r|cff9d9d9d sur 7 j|r"
    local gain = price .. "  |cff40ff40gain 35c|r"
    for _, name in ipairs({ "Soulbound", "BindOnPickup", "Quest", "Account", "BnetAccount", "BindToAccount" }) do
        expectEqual(Hover(bindings[name]), price, name)
    end
    -- Pas encore lié : il se vend.
    expectEqual(Hover(bindings.BindOnEquip), gain, "BindOnEquip")
    expectEqual(Hover(bindings.BindOnUse), gain, "BindOnUse")
    expectEqual(Hover(nil), gain, "sans liaison")
    -- Une perte est masquée aussi.
    game.sellPrices = { [2589] = 40 }
    expectEqual(Hover(bindings.Soulbound), price, "perte")
end)

test("un client qui ne donne pas la liaison : le texte « Lié » du jeu suffit", function()
    local game = StartInEurope()
    Enum.TooltipDataItemBinding = nil
    expectNotContains(game:hover(2589, { { leftText = "Étoffe de lin" }, { leftText = "Lié" } }), "gain")
    expectContains(game:hover(2589, { { leftText = "Étoffe de lin" }, { leftText = "Lié quand équipé" } }), "gain 35c")
end)

test("une recette qui se vend garde son gain, même quand l'objet qu'elle fabrique est lié", function()
    local game = StartInEurope()
    expectContains(game:hover(2589, { { leftText = "Recette" }, { leftText = "Alchimie (225) requis" },
        { leftText = "Utiliser : vous apprend une recette." }, { leftText = "Objet fabriqué" },
        { leftText = "Lié quand ramassé", bonding = Enum.TooltipDataItemBinding.BindOnPickup } }), "gain 35c")
end)

test("un prix haut est en rouge, sans « vendez »", function()
    local game = StartInEurope()
    expectEqual(game:hover(765), "Prix HV (10 en vente) | 1s 0c|cff9d9d9d (il y a 1 h)|r  |cffff6060+67 %|r|cff9d9d9d sur 7 j|r  |cff40ff40gain 95c|r")
end)

test("un marché trop petit, un écart anormal ou trop faible gardent leur ligne unique", function()
    local game = StartInEurope()
    for _, item in ipairs({ 2770, 2772, 118 }) do
        local tooltip = game:hover(item)
        expectContains(tooltip, "Prix HV", tostring(item))
        expectNotContains(tooltip, "\n", tostring(item))
    end
end)

test("l'infobulle suit la langue du jeu", function()
    local game = StartInEurope({ locale = "deDE" })
    expectEqual(game:hover(765), "AH-Preis (10 im Angebot) | 1s 0c|cff9d9d9d (vor 1 Std.)|r  |cffff6060+67 %|r|cff9d9d9d ggü. 7 T.|r  |cff40ff40Gewinn 95c|r")
end)

test("un objet sans prix ne change pas l'infobulle", function()
    local game = StartInEurope()
    expectEqual(game:hover(999999), "")
end)

-- ---------------------------------------------------------------------------
-- Choix de l'hôtel

test("/fah hv <numéro> choisit un hôtel et le garde pour le personnage", function()
    local game = StartInEurope()
    game:slash("hv 110")
    expectContains(game:lastChat(), "HV 110 · Alliance · JcJ (choisi par vous) : 30 objets")
    expectEqual(ForeverAuctionCharDB.houses.Alliance, 110)
    expectContains(game:hover(1001), "Prix HV (20 en vente) | 1s 1c")
end)

test("l'hôtel choisi revient à la connexion suivante", function()
    local game = StartInEurope({ charDB = { houses = { Alliance = 110 }, forced = { Alliance = true } } })
    expectContains(game:lastChat(), "HV 110 · Alliance · JcJ (choisi par vous)")
end)

test("le choix d'une version 0.2 est repris", function()
    local game = StartInEurope({ charDB = { house = 110 } })
    expectContains(game:lastChat(), "HV 110 · Alliance · JcJ (choisi par vous)")
    expectEqual(ForeverAuctionCharDB.house, nil)
end)

test("/fah hv auto revient à l'hôtel par défaut", function()
    local game = StartInEurope({ charDB = { houses = { Alliance = 110 }, forced = { Alliance = true } } })
    game:slash("hv auto")
    expectEqual(ForeverAuctionCharDB.houses.Alliance, nil)
    expectContains(game:lastChat(), "HV 111 · Alliance · Normal (par défaut)")
end)

test("des prix du serveur de plus de 30 jours sont masqués", function()
    local game = StartInEurope()
    game:slash("hv 116")
    expectContains(game:lastChat(), "HV 116 · Neutre · JcJ (choisi par vous) : prix du serveur de plus de 30 jours, masqués")
    game:openAuctionHouse(nil)
    expectEqual(game:hover(2589), "")
end)

test("un hôtel inconnu est signalé", function()
    local game = StartInEurope()
    game:slash("ah 999")
    expectContains(game:lastChat(), "hôtel inconnu : 999.")
end)

test("/fah hv liste les hôtels et marque ceux du personnage", function()
    local game = StartInEurope()
    game:slash("hv")
    local list = game:allChat()
    expectContains(list, "HV 111 · Alliance · Normal|cff40ff40  < votre hôtel|r")
    expectContains(list, "HV 117 · Neutre · Normal|cff40ff40  < votre hôtel|r")
    expectContains(list, "HV 110 · Alliance · JcJ\n")
end)

test("/fah donne l'état des deux côtés et l'aide", function()
    local game = StartInEurope()
    game:slash("")
    local all = game:allChat()
    expectContains(all, "HV 117 · Neutre · Normal (par défaut) : ... objets")
    expectContains(game:lastChat(), "/fah releve : relevé complet")
end)

-- ---------------------------------------------------------------------------
-- Fichiers générés

for _, region in ipairs({ { id = 3, addon = "ForeverAuction_PrixEU" }, { id = 1, addon = "ForeverAuction_PrixUS" } }) do
    test(region.addon .. " : le Prix.lua généré se charge et se décode", function()
        local file = io.open(ADDON_ROOT .. "/" .. region.addon .. "/Prix.lua")
        if not file then
            return -- pas encore généré : tool\build_addon_data.cmd
        end
        file:close()
        local game = Game.start({ region = region.id })
        game:login()
        expectEqual(ForeverAuction.data.regionId, region.id)
        expectNotContains(game:allChat(), "prix introuvables")
        local houses = 0
        for id in pairs(ForeverAuction.data.houses) do
            houses = houses + 1
            ForeverAuction.Ensure(id)
            game:runTimers()
            expectEqual(ForeverAuction.Decoded(id).count > 0, true, "objets décodés de " .. id)
        end
        expectEqual(houses > 0, true, "hôtels")
        -- Fiole vide (3371) : vendue par les marchands ; 2 300 seuils de compétence.
        expectEqual(ForeverAuction.VendorPrice(3371) ~= nil, true, "prix du marchand")
        local skills = 0
        for _ in ForeverAuction.data.skill:gmatch("[^,]+") do
            skills = skills + 1
        end
        expectEqual(skills > 1000, true, "seuils de compétence")
    end)
end
