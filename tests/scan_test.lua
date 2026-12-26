-- Tests des relevés faits en jeu : navigation, recherches, relevé complet,
-- hôtel neutre et reconnaissance de l'hôtel.

-- Relevé complet aux prix de l'hôtel 110 (objets 1001 à 1030 à 101..130 pc).
local function ScanOf110(game)
    for i = 1, 30 do
        game.ah.replicate[i] = { 1000 + i, 2, (100 + i) * 2 }
    end
end

local function FullScan(game)
    game:slash("releve")
    game:fire("REPLICATE_ITEM_LIST_UPDATE")
    game:runTimers()
end

-- ---------------------------------------------------------------------------
-- Navigation et recherches

test("un prix vu en naviguant, plus récent que le serveur, passe devant", function()
    local game = StartInEurope()
    game:openAuctionHouse("Alliance")
    game.now = NOW + 60
    game.ah.browse = {
        { itemKey = { itemID = 2589, itemLevel = 5 }, minPrice = 41, totalQuantity = 700 },
        { itemKey = { itemID = 2589, itemLevel = 7 }, minPrice = 39, totalQuantity = 100 },
    }
    game:fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    local tooltip = game:hover(2589)
    expectEqual(tooltip,
        "Prix HV (800 en vente) | 39c|cff9d9d9d (il y a 0 min)|r  |cff40ff40-22 %|r|cff9d9d9d sur 7 j|r  |cff40ff40gain 37c|r")
    -- L'âge du relevé suit : heures, puis jours.
    game.now = game.now + 5 * 3600
    expectContains(game:hover(2589), "39c|cff9d9d9d (il y a 5 h)|r")
    game.now = game.now + 3 * 24 * 3600
    expectContains(game:hover(2589), "39c|cff9d9d9d (il y a 3 j)|r")
end)

test("les lignes ajoutées en naviguant sont notées aussi", function()
    local game = StartInEurope()
    game:openAuctionHouse("Alliance")
    game:fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", { { itemKey = { itemID = 4306 }, minPrice = 900, totalQuantity = 12 } })
    expectContains(game:hover(4306), "Prix HV (12 en vente) | 9s 0c")
end)

test("un prix vu en jeu plus ancien que le serveur ne passe pas devant", function()
    local game = StartInEurope({ db = { scans = { eu111 = { low = { [2589] = 99 }, quantity = { [2589] = 1 },
        seen = { [2589] = NOW - 2 * HOUR } } } } })
    expectContains(game:hover(2589), "Prix HV (1200 en vente) | 37c")
end)

test("une recherche de marchandise note son prix unitaire et sa quantité", function()
    local game = StartInEurope()
    game:openAuctionHouse("Alliance")
    game.ah.commodity[2589] = { 35, 950 }
    game:fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
    expectContains(game:hover(2589), "Prix HV (950 en vente) | 35c")
end)

test("une recherche d'objet note le plus bas prix unitaire", function()
    local game = StartInEurope()
    game:openAuctionHouse("Alliance")
    game.ah.items[9999] = { { 5000, 1 }, { 6000, 2 }, { 7000, 1 } }
    game:fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 9999 })
    expectContains(game:hover(9999), "Prix HV (4 en vente) | 30s 0c")
end)

-- ---------------------------------------------------------------------------
-- Hôtel neutre

test("à un hôtel neutre, l'infobulle et les relevés passent à l'hôtel neutre", function()
    local game = StartInEurope()
    game:openAuctionHouse(nil)
    expectContains(game:hover(2589), "Prix HV (100 en vente) | 60c")
    expectEqual(ForeverAuction.ActiveHouse(), 117)
    game.ah.commodity[2589] = { 55, 80 }
    game:fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
    expectEqual(ForeverAuctionDB.scans.eu117.low[2589], 55)
    game:closeAuctionHouse()
    expectEqual(ForeverAuction.ActiveHouse(), 111)
    expectContains(game:hover(2589), "Prix HV (1200 en vente) | 37c")
end)

test("le commissaire-priseur de sa faction donne l'hôtel de la faction", function()
    local game = StartInEurope()
    game:openAuctionHouse("Alliance")
    expectEqual(ForeverAuction.ActiveHouse(), 111)
    expectContains(game:hover(2589), "Prix HV (1200 en vente) | 37c")
end)

-- ---------------------------------------------------------------------------
-- Relevé complet

test("le relevé complet lit toutes les annonces par tranches et remplace les prix vus", function()
    local game = StartInEurope()
    game:openAuctionHouse("Alliance")
    for i = 1, 4500 do
        game.ah.replicate[i] = { 50000 + (i % 3000), 4, 400 + i }
    end
    game.ah.replicate[4501] = { 2589, 20, 600 }
    FullScan(game)
    local all = game:allChat()
    expectContains(all, "relevé complet demandé")
    expectContains(game:lastChat(), "relevé complet : 3001 objets.")
    -- 2589 : pile de 20 à 600 pc, soit 30 pc l'unité.
    expectContains(game:hover(2589), "Prix HV (20 en vente) | 30c")
    -- 50001 : piles de 4 à 401 et 3401 pc ; la moins chère donne 100 pc l'unité.
    expectContains(game:hover(50001), "Prix HV (8 en vente) | 1s 0c")
    expectEqual(ForeverAuctionDB.scans.eu111.full, NOW)
end)

test("un second relevé complet attend 15 minutes", function()
    local game = StartInEurope()
    game:openAuctionHouse("Alliance")
    game.ah.replicate[1] = { 2589, 1, 30 }
    FullScan(game)
    game.now = game.now + 5 * 60
    game:slash("releve")
    expectContains(game:lastChat(), "relevé complet possible dans 10 min")
    expectEqual(game.replicateCalls, 1)
end)

test("un relevé complet demandé par un autre addon est lu sans message", function()
    local game = StartInEurope()
    game:openAuctionHouse("Alliance")
    game.ah.replicate[1] = { 2589, 1, 33 }
    local before = #game.chat
    C_AuctionHouse.ReplicateItems()
    game:fire("REPLICATE_ITEM_LIST_UPDATE")
    game:runTimers()
    expectEqual(#game.chat, before)
    expectContains(game:hover(2589), "33c")
end)

test("sans réponse au relevé complet, il est abandonné au bout d'une minute", function()
    local game = StartInEurope()
    game:openAuctionHouse("Alliance")
    game:slash("releve")
    game:runTimers(60)
    expectContains(game:lastChat(), "pas de réponse de l'hôtel des ventes au relevé complet")
end)

test("fermer l'hôtel arrête le relevé complet", function()
    local game = StartInEurope()
    game:openAuctionHouse("Alliance")
    game:slash("releve")
    game:closeAuctionHouse()
    expectContains(game:lastChat(), "relevé complet arrêté")
end)

test("le relevé complet demande l'hôtel des ventes ouvert", function()
    local game = StartInEurope()
    game:slash("releve")
    expectContains(game:lastChat(), "ouvrez d'abord l'hôtel des ventes.")
    expectEqual(game.replicateCalls, 0)
end)

-- ---------------------------------------------------------------------------
-- Reconnaissance de l'hôtel

test("un relevé complet reconnaît l'hôtel du personnage et y range ses prix", function()
    local game = StartInEurope()
    game:openAuctionHouse("Alliance")
    ScanOf110(game)
    FullScan(game)
    expectContains(game:allChat(), "hôtel reconnu par votre relevé : HV 110 · Alliance · JcJ.")
    expectEqual(ForeverAuction.ActiveHouse(), 110)
    expectEqual(ForeverAuction.HowChosen("Alliance"), "detected")
    expectEqual(ForeverAuctionDB.scans.eu110.low[1001], 101)
    expectContains(game:hover(1001), "Prix HV (2 en vente) | 1s 1c", "le prix de son relevé")
end)

test("un hôtel choisi par le joueur n'est pas changé par la reconnaissance", function()
    local game = StartInEurope({ charDB = { houses = { Alliance = 111 }, forced = { Alliance = true } } })
    game:openAuctionHouse("Alliance")
    ScanOf110(game)
    FullScan(game)
    expectNotContains(game:allChat(), "hôtel reconnu")
    expectEqual(ForeverAuction.ActiveHouse(), 111)
    expectEqual(ForeverAuctionDB.scans.eu111.low[1001], 101)
end)

test("trop peu d'objets pareils : l'hôtel ne change pas", function()
    local game = StartInEurope()
    game:openAuctionHouse("Alliance")
    for i = 1, 10 do
        game.ah.replicate[i] = { 1000 + i, 1, 100 + i }
    end
    FullScan(game)
    expectNotContains(game:allChat(), "hôtel reconnu")
    expectEqual(ForeverAuction.ActiveHouse(), 111)
end)

test("à la première ouverture, le volet attend que l'interface de l'hôtel soit chargée", function()
    local game = StartInEurope()
    local frame = AuctionHouseFrame
    AuctionHouseFrame = nil
    game.npcPresent, game.npcFaction = true, "Alliance"
    game:fire("AUCTION_HOUSE_SHOW")
    AuctionHouseFrame = frame
    expectEqual(game:dock():IsShown(), false, "pas encore d'interface")
    game:runTimers()
    expectEqual(game:dock():IsShown(), true, "volet ouvert à l'image suivante")
    expectEqual(game:ear("auction").shown, true, "l'oreille aussi")
end)

test("le bouton de relevé complet est dans le pied du volet, et dit quand le jeu le permettra", function()
    local game = StartInEurope()
    game:openAuctionHouse("Alliance")
    local scan = game:dock().footerActions[1]
    expectEqual(scan.texture.icon, "scan")
    game:click(scan)
    expectEqual(game.replicateCalls, 1)
    game:fire("BAG_UPDATE_DELAYED")
    game:runTimers()
    expectContains(game:dock().footerActions[1].tip, "possible dans 15 min")
end)
