-- Tests de la page d'options et du relevé complet automatique à l'ouverture
-- de l'hôtel des ventes.

test("la page d'options est dans les options du jeu, /fah options l'ouvre, la case garde le choix", function()
    local game = StartInEurope()
    expectEqual(game.settingsCategory.name, "Forever Auction")
    game:slash("options")
    expectEqual(game.openedSettings, "Forever Auction")
    local check = ForeverAuction.optionsPage.autoScan
    expectEqual(check:GetChecked(), false, "non d'office")
    expectContains(check.label:GetText(), "Relevé complet automatique à l'ouverture de l'hôtel des ventes")
    expectContains(check.note:GetText(), "15 minutes")
    check:SetChecked(true)
    game:click(check)
    expectEqual(ForeverAuctionDB.options.autoScan, true)
    check:SetChecked(false)
    game:click(check)
    expectEqual(ForeverAuctionDB.options.autoScan, nil)
    -- L'aide la cite.
    game:slash("")
    expectContains(game:lastChat(), "/fah options : options")
end)

test("case décochée : ouvrir l'hôtel ne lance pas de relevé complet", function()
    local game = StartInEurope()
    game:openAuctionHouse("Alliance")
    game:runTimers(5)
    expectEqual(game.replicateCalls, 0)
end)

test("case cochée : un relevé à l'ouverture, puis rien avant 15 minutes, sans message ; ensuite un autre", function()
    local game = StartInEurope({ db = { options = { autoScan = true } } })
    game.ah.replicate[1] = { 2589, 1, 30 }
    game:openAuctionHouse("Alliance")
    expectEqual(game.replicateCalls, 0, "pas tout de suite : un autre addon peut passer avant")
    game:runTimers(5)
    expectEqual(game.replicateCalls, 1)
    expectContains(game:lastChat(), "relevé complet automatique (options)")
    game:fire("REPLICATE_ITEM_LIST_UPDATE")
    game:runTimers()
    expectEqual(ForeverAuctionDB.scans.eu111.full, NOW + 2)
    -- Rouvert 5 minutes plus tard : rien, et pas de « possible dans 10 min ».
    game:closeAuctionHouse()
    game.now = game.now + 5 * 60
    local said = #game.chat
    game:openAuctionHouse("Alliance")
    game:runTimers(5)
    expectEqual(game.replicateCalls, 1)
    expectEqual(#game.chat, said, "rien dans le chat")
    -- 15 minutes après le premier : un autre.
    game:closeAuctionHouse()
    game.now = game.now + 10 * 60
    game:openAuctionHouse("Alliance")
    game:runTimers(5)
    expectEqual(game.replicateCalls, 2)
end)

test("case cochée : un relevé lancé par un autre addon à l'ouverture suffit, et l'hôtel fermé tout de suite n'en lance pas", function()
    local game = StartInEurope({ db = { options = { autoScan = true } } })
    game:openAuctionHouse("Alliance")
    C_AuctionHouse.ReplicateItems()   -- Auctionator, à l'ouverture
    game:runTimers(5)
    expectEqual(game.replicateCalls, 1, "pas un second")
    -- Hôtel fermé avant le délai : rien.
    game:closeAuctionHouse()
    game.now = game.now + 20 * 60
    game:openAuctionHouse("Alliance")
    game:closeAuctionHouse()
    game:runTimers(5)
    expectEqual(game.replicateCalls, 1)
end)
