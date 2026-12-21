-- Tests de /fah sonde : ce que le client expose, noté dans les SavedVariables.

test("/fah sonde note les fenêtres ouvertes et l'équipement, sans rien casser", function()
    local game = StartInEurope()
    GetInventoryItemLink = function(_, slot)
        return slot == 1 and "|Hitem:12345::::::1197:|h[Heaume]|h" or nil
    end
    C_Item.GetItemStats = function(link)
        return { ITEM_MOD_STRENGTH_SHORT = 5, RESISTANCE0_NAME = 120 }
    end
    game:openAuctionHouse("Alliance")
    game:slash("sonde")
    local probe = ForeverAuctionDB.sonde
    expectEqual(probe.runs, 1)
    expectEqual(probe.windows.AuctionHouseFrame ~= nil, true, "hôtel des ventes ouvert")
    expectEqual(probe.windows.CharacterFrame, nil, "fenêtre fermée : rien")
    expectEqual(probe.gear[1].link, "|Hitem:12345::::::1197:|h[Heaume]|h")
    expectEqual(probe.gear[1].stats.ITEM_MOD_STRENGTH_SHORT, 5)
    expectEqual(probe.suffixes.replicate, 0)
    expectEqual(probe.talents.tabs, true)
    expectEqual(probe.talents.fromTabs, nil, "pas de talent")
    expectContains(game:lastChat(), "sonde notée (hôtel des ventes)")
    GetInventoryItemLink = nil
end)

test("fenêtre des métiers ouverte, la sonde note ses onglets et ce qu'ils ouvrent", function()
    local game = StartInEurope()
    game.profession = { professionID = 185, professionName = "Cuisine", skillLevel = 207, maxSkillLevel = 225,
        skillModifier = 0 }
    game.childProfession = { professionID = 2548, professionName = "Cuisine classique", skillLevel = 0,
        maxSkillLevel = 0 }
    game:openProfession()
    ProfessionsFrame.rightProfessionTabs = { { tooltipText = "Cuisine", skillLine = 2548 } }
    game:slash("sonde")
    local probe = ForeverAuctionDB.sonde.professionTabs
    expectEqual(probe.baseID, 185)
    expectEqual(probe.childID, 2548)
    expectEqual(probe.tabs[1].name, "Cuisine")
    expectEqual(probe.tabs[1].skillLine, 2548)
end)

test("les actions que le jeu refuse à un addon sont relevées, avec la fonction, et jointes à la sonde", function()
    local game = StartInEurope()
    game:fire("ADDON_ACTION_BLOCKED", "ForeverAuction", "C_TradeSkillUI.OpenTradeSkill()")
    local blocked = ForeverAuctionDB.trace.blocked[1]
    expectEqual(blocked.event, "ADDON_ACTION_BLOCKED")
    expectEqual(blocked.addon, "ForeverAuction")
    expectEqual(blocked.func, "C_TradeSkillUI.OpenTradeSkill()")
    game:slash("sonde")
    expectEqual(ForeverAuctionDB.sonde.trace.blocked[1].func, "C_TradeSkillUI.OpenTradeSkill()")
    for i = 1, 12 do
        game:fire("ADDON_ACTION_FORBIDDEN", "ForeverAuction", "f" .. i)
    end
    expectEqual(#ForeverAuctionDB.trace.blocked, 10, "les dix plus récents")
    expectEqual(ForeverAuctionDB.trace.blocked[10].func, "f12")
end)

test("une seconde sonde complète la première", function()
    local game = StartInEurope()
    game:openAuctionHouse("Alliance")
    game:slash("sonde")
    game:closeAuctionHouse()
    game:openProfession()
    game:slash("probe")
    local probe = ForeverAuctionDB.sonde
    expectEqual(probe.runs, 2)
    expectEqual(probe.windows.AuctionHouseFrame ~= nil, true, "gardée de la première")
    expectEqual(probe.windows.ProfessionsFrame ~= nil, true)
    expectEqual(probe.recipes["Alchimie"].level, 60)
end)
