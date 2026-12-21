-- Tests du moteur d'équipement : mêmes choix que l'app sur les cas communs
-- (gear_cases.lua, écrit par le moteur de l'app), table des équipements de
-- Prix.lua, stats lues dans le jeu.

dofile(ADDON_ROOT .. "/tests/gear_cases.lua")

-- Équipement d'un cas : { type, classe, sous-classe, niveau d'objet, niveau
-- requis, armure, DPS en dixièmes, stats, classes, suffixe }.
local function GearOf(row)
    return { type = row[1], classId = row[2], subclassId = row[3], itemLevel = row[4], requiredLevel = row[5],
        armor = row[6], dps = row[7] / 10, stats = row[8], classes = row[9], randomSuffix = row[10] }
end

local function Sheet(case)
    local sheet = { classId = case.classId, level = case.level, role = case.role, worn = {} }
    for slot, worn in pairs(case.worn) do
        sheet.worn[slot] = { item = worn.item, gear = worn.gear and GearOf(worn.gear) }
    end
    return sheet
end

local function Report(case)
    local candidates = {}
    for item, row in pairs(case.candidates) do
        candidates[item] = GearOf(row)
    end
    return ForeverAuction.GearPlan.FindUpgrades(Sheet(case), candidates, function(item) return case.prices[item] end,
        case.includeRandomSuffix)
end

local function PlanText(plan)
    local slots = {}
    for slot in pairs(plan.slots or plan) do
        slots[#slots + 1] = slot
    end
    table.sort(slots)
    local out = {}
    for _, slot in ipairs(slots) do
        local value = (plan.slots or plan)[slot]
        out[#out + 1] = slot .. "=" .. (type(value) == "table" and value.itemId or value)
    end
    return table.concat(out, " ")
end

-- Sous budget, deux bagues (ou deux bijoux) de même prix et de même gain
-- peuvent aller à l'un ou l'autre doigt : l'ordre de tri de Dart n'est pas
-- stable sur une longue liste. Le choix est le même, la paire est comparée
-- sans ordre.
local function BudgetText(plan)
    local slots = {}
    for slot, value in pairs(plan.slots or plan) do
        slots[slot] = type(value) == "table" and value.itemId or value
    end
    for _, pair in ipairs({ { "FINGER_1", "FINGER_2" }, { "TRINKET_1", "TRINKET_2" } }) do
        local a, b = slots[pair[1]], slots[pair[2]]
        if a and b and a > b then
            slots[pair[1]], slots[pair[2]] = b, a
        end
    end
    return PlanText(slots)
end

local function Near(a, b)
    return math.abs(a - b) < 1e-6
end

test("mêmes améliorations par emplacement que l'app, dans le même ordre", function()
    Game.start({ now = NOW })
    for _, case in ipairs(GEAR_CASES) do
        local report = Report(case)
        local expected = case.expected
        expectEqual(#report.slots, #expected.slots, case.name .. " : emplacements")
        for i, slot in ipairs(expected.slots) do
            local got = report.slots[i]
            expectEqual(got.slot, slot.slot, case.name)
            expectEqual(Near(got.currentScore, slot.currentScore), true, case.name .. " " .. slot.slot .. " : porté")
            expectEqual(#got.options, #slot.options, case.name .. " " .. slot.slot .. " : options")
            for j, option in ipairs(slot.options) do
                local mine = got.options[j]
                local what = case.name .. " " .. slot.slot .. " #" .. j
                expectEqual(mine.itemId, option[1], what)
                expectEqual(Near(mine.gain, option[2]), true, what .. " : gain")
                expectEqual(mine.price, option[3], what .. " : prix")
            end
        end
        expectEqual(table.concat(report.unknownSlots, " "), table.concat(expected.unknownSlots, " "), case.name)
        expectEqual(report.randomSuffixSkipped, expected.randomSuffixSkipped, case.name)
    end
end)

test("mêmes combinaisons « Au mieux » et « Rentable » que l'app", function()
    Game.start({ now = NOW })
    for _, case in ipairs(GEAR_CASES) do
        local report = Report(case)
        expectEqual(PlanText(report.best), PlanText(case.expected.best), case.name .. " : au mieux")
        expectEqual(PlanText(report.value), PlanText(case.expected.value), case.name .. " : rentable")
    end
end)

test("mêmes combinaisons sous budget que l'app", function()
    Game.start({ now = NOW })
    local GearPlan = ForeverAuction.GearPlan
    for _, case in ipairs(GEAR_CASES) do
        local report = Report(case)
        for _, b in ipairs(case.expected.budgets) do
            local what = case.name .. " budget " .. b.budget
            expectEqual(BudgetText(GearPlan.BestWithinBudget(report, b.budget)), BudgetText(b.best), what .. " : au mieux")
            expectEqual(PlanText(GearPlan.ValueWithinBudget(report, b.budget)), PlanText(b.value), what .. " : rentable")
        end
    end
end)

test("mêmes gains de stats que l'app pour la combinaison « Au mieux »", function()
    Game.start({ now = NOW })
    for _, case in ipairs(GEAR_CASES) do
        local report = Report(case)
        local chosen = {}
        for slot, upgrade in pairs(report.best.slots) do
            chosen[slot] = upgrade.gear
        end
        local gains = ForeverAuction.GearPlan.PlanGains(Sheet(case), chosen)
        local expected = case.expected.gains
        for key, value in pairs(expected) do
            expectEqual(gains[key] ~= nil and Near(gains[key], value), true, case.name .. " " .. key)
        end
        for key in pairs(gains) do
            expectEqual(expected[key] ~= nil, true, case.name .. " : " .. key .. " en trop")
        end
    end
end)

test("le calcul sous budget peut s'interrompre et reprendre sans changer le résultat", function()
    Game.start({ now = NOW })
    local case = GEAR_CASES[1]
    local report = Report(case)
    local budget = case.expected.budgets[#case.expected.budgets]
    local pauses = 0
    ForeverAuction.GearPlan.PAUSE_EVERY = 50
    local work = coroutine.create(function()
        return ForeverAuction.GearPlan.BestWithinBudget(report, budget.budget, coroutine.yield)
    end)
    local ok, plan = coroutine.resume(work)
    while coroutine.status(work) ~= "dead" do
        pauses = pauses + 1
        ok, plan = coroutine.resume(work)
    end
    expectEqual(ok, true)
    expectEqual(pauses > 0, true, "le calcul a rendu la main")
    expectEqual(BudgetText(plan), BudgetText(budget.best))
end)

-- ---------------------------------------------------------------------------
-- Table des équipements de Prix.lua

test("la table des équipements se lit comme le serveur l'écrit", function()
    Game.start({ now = NOW })
    -- Mêmes entrées que server/test/addon_data_test.dart.
    local items = ForeverAuction.Gear.DecodeTable("668:0:4:2:::3c,rs:1:2:7:::::0=8", { "HEAD", "WEAPON" },
        { "STRENGTH" })
    expectEqual(items[8000].type, "HEAD")
    expectEqual(items[8000].armor, 120)
    expectEqual(items[8000].requiredLevel, 0)
    expectEqual(items[9000].type, "WEAPON")
    expectEqual(items[9000].subclassId, 7)
    expectEqual(items[9000].stats.STRENGTH, 8)
    local other = ForeverAuction.Gear.DecodeTable("f:1:2:7:14:z::8q:2=8.1=-2,1:0:4:2:::3c:::4.b:1",
        { "HEAD", "WEAPON" }, { "AGILITY", "SPIRIT", "STRENGTH" })
    expectEqual(other[15].itemLevel, 40)
    expectEqual(other[15].requiredLevel, 35)
    expectEqual(other[15].dps, 31.4)
    expectEqual(other[15].stats.SPIRIT, -2)
    expectEqual(other[16].randomSuffix, true)
    expectEqual(table.concat(other[16].classes, ","), "4,11")
end)

test("la table de Prix.lua se décode par tranches à la première demande", function()
    local game = StartInEurope()
    local catalog, why = ForeverAuction.Gear.Catalog()
    expectEqual(catalog, nil)
    expectEqual(why, "decoding")
    game:runTimers()
    expectEqual(ForeverAuction.Gear.Catalog()[6106].type, "WEAPON")
end)

test("des prix d'un format plus ancien n'ont pas de table d'équipement", function()
    local data = Europe()
    data.format, data.gear = 2, nil
    StartInEurope({ addons = { ForeverAuction_PrixEU = data } })
    local catalog, why = ForeverAuction.Gear.Catalog()
    expectEqual(catalog, nil)
    expectEqual(why, "missing")
end)

-- ---------------------------------------------------------------------------
-- Stats lues dans le jeu

test("les stats du jeu prennent les noms de l'app", function()
    Game.start({ now = NOW })
    local Gear = ForeverAuction.Gear
    expectEqual(Gear.StatName("ITEM_MOD_STRENGTH_SHORT"), "STRENGTH")
    expectEqual(Gear.StatName("ITEM_MOD_SPELL_DAMAGE_DONE_SHORT"), "SPELL_DAMAGE_DONE")
    expectEqual(Gear.StatName("RESISTANCE2_NAME"), "FIRE_RESISTANCE")
    expectEqual(Gear.StatName("EMPTY_SOCKET_RED"), nil)
end)

test("un objet porté à suffixe se lit dans le jeu, armure et DPS compris", function()
    local game = StartInEurope()
    game.itemData["|Hitem:4000::::::1197|h"] = { equipLoc = "INVTYPE_2HWEAPON", classId = 2, subclassId = 8,
        itemLevel = 30, requiredLevel = 25, stats = { ITEM_MOD_STRENGTH_SHORT = 7, ITEM_MOD_STAMINA_SHORT = 6,
        ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 18.333, RESISTANCE0_NAME = 0 } }
    local gear = ForeverAuction.Gear.FromGame("|Hitem:4000::::::1197|h")
    expectEqual(gear.type, "TWOHWEAPON")
    expectEqual(gear.dps, 18.3)
    expectEqual(gear.stats.STRENGTH, 7)
    expectEqual(gear.requiredLevel, 25)
end)
