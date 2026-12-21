-- Tests du calcul de préparation de donjon et de raid : mêmes listes que
-- l'app sur les cas communs (prep_cases.lua, écrit par le moteur de l'app).

dofile(ADDON_ROOT .. "/tests/prep_cases.lua")

local function Text(list)
    local out = {}
    for _, s in ipairs(list) do
        out[#out + 1] = (s.item or s[1]) .. "x" .. (s.quantity or s[2]) .. (s.kind or s[3] or "")
    end
    return table.concat(out, " ")
end

test("mêmes listes de donjon et de raid que l'app, pour chaque classe et chaque rôle", function()
    Game.start({ now = NOW })
    local Prep = ForeverAuction.Prep
    expectEqual(#PREP_CASES > 80, true, "assez de cas")
    for _, case in ipairs(PREP_CASES) do
        local market = PREP_MARKETS[case.market]
        local function Known(item) return market.known[item] == true end
        local function Price(item) return market.prices[item] end
        local got
        if case.kind == "dungeon" then
            got = Prep.Dungeon(case.role, case.level, case.classId, case.firstAid, Known, Price)
        else
            got = Prep.Raid(case.role, case.classId, Known, Price)
        end
        expectEqual(Text(got), Text(case.expected),
            case.kind .. " classe " .. case.classId .. " " .. case.role .. " niveau " .. tostring(case.level))
    end
end)

test("les rôles d'une classe, celui de l'app d'abord", function()
    Game.start({ now = NOW })
    local roles = ForeverAuction.Prep.Roles(11)
    expectEqual(roles[1], "healer")
    expectEqual(#roles, 4)
    expectEqual(ForeverAuction.Prep.Roles(4)[1], "melee")
end)
