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

test("la case « Prix dans l'infobulle » est cochée d'office ; décochée, l'infobulle n'a plus de ligne de l'addon", function()
    local game = StartInEurope()
    game:slash("options")
    local check = ForeverAuction.optionsPage.tooltipPrice
    expectEqual(check:GetChecked(), true, "montrée d'office")
    expectContains(check.label:GetText(), "Prix dans l'infobulle des objets")
    expectContains(game:hover(2589), "Prix HV (1200 en vente)")
    check:SetChecked(false)
    game:click(check)
    expectEqual(ForeverAuctionDB.options.hideTooltip, true)
    expectEqual(game:hover(2589), "", "plus de ligne")
    -- Rouverte, la page montre la case décochée ; recochée, la ligne revient.
    game:slash("options")
    expectEqual(check:GetChecked(), false)
    check:SetChecked(true)
    game:click(check)
    expectEqual(ForeverAuctionDB.options.hideTooltip, nil)
    expectContains(game:hover(2589), "Prix HV (1200 en vente)")
end)

-- Décoche (ou recoche) la case [check] de la page d'options.
local function Toggle(game, check)
    check:SetChecked(not check:GetChecked())
    game:click(check)
end

test("quatre cases choisissent ce que montre la ligne, et l'aperçu suit", function()
    local game = StartInEurope()
    game:slash("options")
    local page = ForeverAuction.optionsPage
    for _, key in ipairs({ "hideQuantity", "hideAge", "hideChange", "hideGain" }) do
        expectEqual(page[key]:GetChecked(), true, key .. " coché d'office")
    end
    -- L'aperçu : une pile de 20 Étoffes de soie à 1s 90c, habituel 1s 79c, marchand 38c.
    expectEqual(page.previewText, "Prix HV (1684 en vente) | 38s 0c|cff9d9d9d x20 (il y a 2 h)|r  "
        .. "|cffff6060+6 %|r|cff9d9d9d sur 7 j|r  |cff40ff40gain 28s 50c|r")
    expectEqual(page.preview.shown, true)
    Toggle(game, page.hideGain)
    expectEqual(ForeverAuctionDB.options.hideGain, true)
    expectNotContains(page.previewText, "gain")
    expectNotContains(game:hover(2589), "gain")
    Toggle(game, page.hideQuantity)
    expectEqual(page.previewText:match("^(.-) |"), "Prix HV")
    expectContains(game:hover(2589), "Prix HV | 37c")
    Toggle(game, page.hideChange)
    expectNotContains(page.previewText, "sur 7 j")
    expectNotContains(game:hover(2589), "sur 7 j")
    Toggle(game, page.hideAge)
    expectEqual(page.previewText, "Prix HV | 38s 0c|cff9d9d9d x20|r")
    expectEqual(game:hover(2589), "Prix HV | 37c")
    -- Tout recoché : la ligne complète revient.
    for _, key in ipairs({ "hideQuantity", "hideAge", "hideChange", "hideGain" }) do
        Toggle(game, page[key])
    end
    expectEqual(game:hover(2589), "Prix HV (1200 en vente) | 37c|cff9d9d9d (il y a 1 h)|r  |cff40ff40-26 %|r"
        .. "|cff9d9d9d sur 7 j|r  |cff40ff40gain 35c|r")
end)

test("sans la ligne, les quatre cases sont grisées et l'aperçu le dit", function()
    local game = StartInEurope()
    game:slash("options")
    local page = ForeverAuction.optionsPage
    Toggle(game, page.tooltipPrice)
    expectEqual(page.hideGain.enabled, false)
    expectEqual(page.preview.shown, false)
    expectEqual(rawget(page, "previewText"), nil)
    expectContains(page.previewEmpty:GetText(), "aucune ligne")
    -- La page fermée emporte l'aperçu.
    Toggle(game, page.tooltipPrice)
    expectEqual(page.preview.shown, true)
    page.scripts.OnHide(page)
    expectEqual(page.preview.shown, false)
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
