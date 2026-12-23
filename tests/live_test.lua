-- Tests de model/Live.lua : les prix que l'app Windows écrit dans
-- ForeverAuction_Live1 à 8.

-- Ce que l'app écrit : l'hôtel 111, une étoffe de lin à [price].
local function Live(price, asOf, change)
    local live = {
        format = 3, region = "eu", regionId = 3,
        houses = { [111] = { faction = "Alliance", ruleset = "Normal", asOf = asOf,
            items = EncodeItems({ { 2589, price, 900, 40, 50 } }) } },
    }
    for key, value in pairs(change or {}) do
        live[key] = value
    end
    return live
end

local function Start(addons, options)
    addons.ForeverAuction_PrixEU = Europe()
    options = options or {}
    options.addons = addons
    return StartInEurope(options)
end

local function Price()
    return ForeverAuction.PriceOf(2589).price
end

-- NOW tombe à la 40e minute d'une heure : la suite se compte depuis là.
local PUBLISHED = math.floor((NOW - 2400) / 3600) * 3600 + 2400

test("sans l'app Windows, les prix de l'addon et aucune autre recherche", function()
    local game = Start({})
    expectEqual(Price(), 37)
    expectEqual(#game.loadRequests, 2)
    game:runTimers(5 * HOUR)
    expectEqual(#game.loadRequests, 2)
end)

test("à la connexion, les prix de l'app remplacent ceux de l'addon", function()
    local game = Start({ ForeverAuction_Live1 = Live(33, NOW - 600) })
    expectEqual(Price(), 33)
    expectContains(game:lastChat(), "1 objets, prix du serveur il y a 10 min.")
    -- Les autres hôtels gardent les prix de l'addon.
    expectEqual(ForeverAuction.Houses()[114].asOf, NOW - HOUR)
end)

test("des prix de l'app plus vieux que ceux de l'addon ne servent pas", function()
    Start({ ForeverAuction_Live1 = Live(33, NOW - 2 * HOUR) })
    expectEqual(Price(), 37)
end)

test("un prix relevé en jeu après l'app l'emporte", function()
    Start({ ForeverAuction_Live1 = Live(33, NOW - 600) })
    ForeverAuction.Record(111, 2589, 29, 100, NOW)
    expectEqual(Price(), 29)
end)

test("un autre format ou une autre région sont ignorés", function()
    for _, change in ipairs({ { format = 4 }, { regionId = 1 }, { houses = false } }) do
        Start({ ForeverAuction_Live1 = Live(33, NOW - 600, change) })
        expectEqual(Price(), 37)
    end
end)

test("en jeu, un addon de plus par relevé du serveur, sans /reload", function()
    local addons = { ForeverAuction_Live1 = Live(33, PUBLISHED - 1200) }
    for slot = 2, 8 do
        addons["ForeverAuction_Live" .. slot] = Live(33 + slot, PUBLISHED - 1200 + (slot - 1) * HOUR)
    end
    local game = Start(addons, { now = PUBLISHED + 60 })
    expectEqual(Price(), 33)
    local loads = #game.loadRequests
    game:runTimers(50 * 60)
    expectEqual(#game.loadRequests, loads, "rien avant le relevé suivant")
    game:runTimers(15 * 60)
    expectEqual(#game.loadRequests, loads + 1)
    expectEqual(Price(), 35)
    game:runTimers(12 * HOUR)
    expectEqual(#game.loadRequests, loads + 7, "huit au plus")
    expectEqual(Price(), 41)
end)

test("pendant un décodage, l'ancien prix reste affiché", function()
    local game = Start({ ForeverAuction_Live1 = Live(33, PUBLISHED - 1200) }, { now = PUBLISHED + 60 })
    ForeverAuction.UseHouses(Live(34, PUBLISHED).houses)
    expectEqual(Price() ~= nil, true)
    game:runTimers()
    expectEqual(Price(), 34)
end)

test("en combat, le chargement attend", function()
    local game = Start({ ForeverAuction_Live1 = Live(33, PUBLISHED - 1200), ForeverAuction_Live2 = Live(35, PUBLISHED + 2400) },
        { now = PUBLISHED + 60 })
    local before = InCombatLockdown
    InCombatLockdown = function() return true end
    game:runTimers(70 * 60)
    expectEqual(Price(), 33)
    InCombatLockdown = function() return false end
    game:runTimers(5 * 60)
    InCombatLockdown = before
    expectEqual(Price(), 35)
end)
