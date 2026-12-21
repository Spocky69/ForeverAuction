-- Forever Auction : objets de l'hôtel des ventes meilleurs que l'équipement
-- porté, la meilleure combinaison, la plus rentable, et les mêmes sous un
-- budget : le calcul de l'app (packages/wow_data/lib/domain/
-- gear_upgrades.dart), porté à la main. addon/tests/gear_cases.lua, écrit par
-- le moteur de l'app (tool/addon_gear.dart), vérifie qu'ils choisissent pareil.
--
-- Un personnage : { classId, level, worn = { [emplacement] = { item, gear } } }
-- (model/Character.lua) ; un emplacement porté sans gear est inconnu.
local _, ns = ...

local floor, max = math.floor, math.max

local GearPlan = {}
ns.GearPlan = GearPlan

-- Calcul sous budget : combinaisons essayées entre deux pauses.
GearPlan.PAUSE_EVERY = 20000

local Gear = ns.Gear

local function Rules()
    return ns.GearRules
end

local function Compare(a, b)
    if a < b then
        return -1
    elseif a > b then
        return 1
    end
    return 0
end

-- Tri stable par insertion, comme List.sort de Dart sur une petite liste
-- (32 éléments au plus) : à égalité, l'ordre d'origine reste.
local function StableSort(list, compare)
    for i = 2, #list do
        local element, j = list[i], i
        while j > 1 and compare(list[j - 1], element) > 0 do
            list[j] = list[j - 1]
            j = j - 1
        end
        list[j] = element
    end
    return list
end

local function Copy(list)
    local out = {}
    for i, v in ipairs(list) do
        out[i] = v
    end
    return out
end

-- Gain pour une pièce d'or.
function GearPlan.GainPerGold(upgrade)
    return upgrade.gain / max(upgrade.price / 10000, 0.01)
end

local function ByGain(a, b)
    local g = Compare(b.gain, a.gain)
    if g ~= 0 then
        return g
    end
    return Compare(a.price, b.price)
end

local function ByValue(a, b)
    return Compare(GearPlan.GainPerGold(b), GearPlan.GainPerGold(a))
end

-- Un plan : [emplacement] = amélioration, avec order = les emplacements dans
-- l'ordre où ils ont été choisis (celui des cartes de Dart).
local function NewPlan()
    return { order = {}, slots = {} }
end

local function PlanSet(plan, slot, upgrade)
    if not plan.slots[slot] then
        plan.order[#plan.order + 1] = slot
    end
    plan.slots[slot] = upgrade
end

local function PlanRemove(plan, slot)
    if plan.slots[slot] then
        plan.slots[slot] = nil
        for i, s in ipairs(plan.order) do
            if s == slot then
                table.remove(plan.order, i)
                break
            end
        end
    end
end

-- Améliorations proposées au personnage [sheet] (et le rôle sheet.role de sa
-- spécialisation, nil : les poids de la classe) parmi [candidates] ([objet] =
-- équipement), au prix [priceOf](objet) (nil : pas en vente). Renvoie
-- { slots = { { slot, current, currentScore, options } }, best, value,
-- unknownSlots, randomSuffixSkipped } ; best et value sont des plans.
function GearPlan.FindUpgrades(sheet, candidates, priceOf, includeRandomSuffix, maxPerSlot)
    maxPerSlot = maxPerSlot or Rules().maxPerSlot
    local classId, level, role = sheet.classId, sheet.level, sheet.role
    local report = { slots = {}, best = NewPlan(), value = NewPlan(), unknownSlots = {}, randomSuffixSkipped = 0 }
    if not classId then
        return report
    end
    local dual = Gear.CanDualWield(classId, level)
    local currentScore = {}
    for _, slot in ipairs(Rules().slotOrder) do
        local worn = sheet.worn[slot]
        if not worn then
            currentScore[slot] = 0
        elseif not worn.gear then
            if slot ~= "SHIRT" and slot ~= "TABARD" and slot ~= "AMMO" then
                report.unknownSlots[#report.unknownSlots + 1] = slot
            end
        else
            currentScore[slot] = Gear.Score(worn.gear, classId, slot == "OFF_HAND", role)
        end
    end
    local mainWorn = sheet.worn.MAIN_HAND
    local mainIsTwoHand = mainWorn ~= nil and mainWorn.gear ~= nil and Gear.IsTwoHand(mainWorn.gear)

    local options = {}
    for item, gear in pairs(candidates) do
        if Gear.CanEquip(classId, level, gear) then
            local price = priceOf(item)
            if price and price > 0 then
                if gear.randomSuffix and not includeRandomSuffix then
                    report.randomSuffixSkipped = report.randomSuffixSkipped + 1
                else
                    for _, slot in ipairs(Gear.SlotsFor(gear, dual)) do
                        local base = currentScore[slot]
                        if base ~= nil and not (slot == "OFF_HAND" and mainIsTwoHand) then
                            local score = Gear.Score(gear, classId, slot == "OFF_HAND", role)
                            -- Une arme à deux mains remplace aussi la main gauche.
                            local replaced = base
                            if Gear.IsTwoHand(gear) then
                                local off = currentScore.OFF_HAND
                                replaced = off ~= nil and replaced + off or nil
                            end
                            local gain = replaced and score - replaced
                            if gain and gain >= Rules().minGain then
                                local worn = sheet.worn[slot]
                                options[slot] = options[slot] or {}
                                table.insert(options[slot], { itemId = item, slot = slot, gear = gear, score = score,
                                    gain = gain, price = price, diff = Gear.Diff(gear, worn and worn.gear) })
                            end
                        end
                    end
                end
            end
        end
    end

    for _, slot in ipairs(Rules().slotOrder) do
        local list = options[slot]
        if list then
            table.sort(list, function(a, b) return ByGain(a, b) < 0 end)
            for i = #list, maxPerSlot + 1, -1 do
                list[i] = nil
            end
            report.slots[#report.slots + 1] = { slot = slot, current = sheet.worn[slot],
                currentScore = currentScore[slot] or 0, options = list }
        end
    end

    -- Meilleure combinaison : un objet au plus une fois (bagues, bijoux, armes
    -- à une main pour qui en porte deux) ; pour une paire, l'emplacement le
    -- plus faible choisit d'abord.
    local order = {}
    for i, slot in ipairs(Rules().slotOrder) do
        order[slot] = i
    end
    local function Rank(slot)
        local pair = slot:gsub("_[12]$", "")
        return order[pair == slot and slot or pair .. "_1"]
    end
    local ordered = StableSort(Copy(report.slots), function(a, b)
        local i, j = Rank(a.slot), Rank(b.slot)
        if i ~= j then
            return Compare(i, j)
        end
        return Compare(a.currentScore, b.currentScore)
    end)
    local function Choose(better)
        local plan, used = NewPlan(), {}
        for _, s in ipairs(ordered) do
            for _, option in ipairs(StableSort(Copy(s.options), better)) do
                if not used[option.itemId] then
                    PlanSet(plan, s.slot, option)
                    used[option.itemId] = true
                    break
                end
            end
        end
        local main = plan.slots.MAIN_HAND
        if main and Gear.IsTwoHand(main.gear) then
            PlanRemove(plan, "OFF_HAND")
        end
        return plan
    end
    report.best, report.value = Choose(ByGain), Choose(ByValue)
    return report
end

-- Prix total d'un plan.
function GearPlan.Total(plan)
    local total = 0
    for _, upgrade in pairs(plan.slots) do
        total = total + upgrade.price
    end
    return total
end

-- Ce que change le plan [chosen] ([emplacement] = équipement) par rapport à
-- l'équipement porté : stats, armure, DPS de l'arme en main droite (DPS) et
-- de l'arme à distance (DPS_RANGED). Une arme à deux mains retire ce
-- qu'apportait la main gauche.
function GearPlan.PlanGains(sheet, chosen)
    local worn = {}
    for slot, item in pairs(sheet.worn) do
        if item.gear then
            worn[slot] = item.gear
        end
    end
    local after = {}
    for slot, gear in pairs(worn) do
        after[slot] = gear
    end
    for slot, gear in pairs(chosen) do
        after[slot] = gear
    end
    if chosen.MAIN_HAND and Gear.IsTwoHand(chosen.MAIN_HAND) then
        after.OFF_HAND = nil
    end
    local function Totals(gears)
        local out = {}
        local function Add(key, value)
            out[key] = (out[key] or 0) + value
        end
        for _, gear in pairs(gears) do
            for stat, value in pairs(gear.stats) do
                Add(stat, value)
            end
            Add("ARMOR", gear.armor)
        end
        Add("DPS", gears.MAIN_HAND and gears.MAIN_HAND.dps or 0)
        Add("DPS_RANGED", gears.RANGED and Gear.IsWeapon(gears.RANGED) and gears.RANGED.dps or 0)
        return out
    end
    local before, now = Totals(worn), Totals(after)
    local out = {}
    for _, totals in ipairs({ before, now }) do
        for key in pairs(totals) do
            local delta = (now[key] or 0) - (before[key] or 0)
            if key:find("^DPS") then
                delta = Gear.Round(delta * 10) / 10
            end
            out[key] = delta ~= 0 and delta or nil
        end
    end
    return out
end

-- ---------------------------------------------------------------------------
-- Budget en or

-- Choix possibles d'un groupe d'emplacements : rien, un objet, ou pour une
-- paire (bagues, bijoux, deux armes) deux objets différents.
local function Combos(group)
    local out = { {} }
    if #group == 1 then
        local s = group[1]
        for _, option in ipairs(s.options) do
            out[#out + 1] = { { s.slot, option } }
        end
        return out
    end
    local a, b = group[1], group[2]
    for _, x in ipairs(a.options) do
        out[#out + 1] = { { a.slot, x } }
    end
    for _, y in ipairs(b.options) do
        out[#out + 1] = { { b.slot, y } }
    end
    for _, x in ipairs(a.options) do
        -- Une arme à deux mains occupe aussi la main gauche.
        if not Gear.IsTwoHand(x.gear) then
            for _, y in ipairs(b.options) do
                if x.itemId ~= y.itemId then
                    out[#out + 1] = { { a.slot, x }, { b.slot, y } }
                end
            end
        end
    end
    return out
end

-- Garde les états qui ne sont battus par aucun autre (moins cher et au moins
-- aussi bon) ; au-delà de maxStates, le meilleur de chaque tranche de prix.
local function Frontier(states, budget)
    table.sort(states, function(a, b)
        if a.cost ~= b.cost then
            return a.cost < b.cost
        end
        return a.gain > b.gain
    end)
    local out = {}
    for _, s in ipairs(states) do
        if #out == 0 or s.gain > out[#out].gain + 1e-9 then
            out[#out + 1] = s
        end
    end
    local limit = Rules().maxStates
    if #out > limit then
        local step = budget / limit
        local byBucket, buckets = {}, {}
        for _, s in ipairs(out) do
            local k = floor(s.cost / step)
            local known = byBucket[k]
            if not known then
                buckets[#buckets + 1] = k
            end
            if not known or s.gain > known.gain then
                byBucket[k] = s
            end
        end
        out = {}
        for _, k in ipairs(buckets) do
            out[#out + 1] = byBucket[k]
        end
        table.sort(out, function(a, b) return a.cost < b.cost end)
    end
    return out
end

-- Meilleure combinaison qui coûte au plus [budget] (cuivre) : le gain total
-- le plus haut, puis le prix le plus bas. [pause], facultatif, est appelé de
-- temps en temps pendant le calcul (coroutine.yield dans le jeu).
function GearPlan.BestWithinBudget(report, budget, pause)
    local plan = NewPlan()
    if budget <= 0 then
        return plan
    end
    local bySlot = {}
    for _, s in ipairs(report.slots) do
        bySlot[s.slot] = s
    end
    local groups, done = {}, {}
    for _, pair in ipairs({ { "FINGER_1", "FINGER_2" }, { "TRINKET_1", "TRINKET_2" }, { "MAIN_HAND", "OFF_HAND" } }) do
        local present = {}
        for _, slot in ipairs(pair) do
            if bySlot[slot] then
                present[#present + 1] = bySlot[slot]
            end
            done[slot] = true
        end
        if #present > 0 then
            groups[#groups + 1] = present
        end
    end
    for _, s in ipairs(report.slots) do
        if not done[s.slot] then
            groups[#groups + 1] = { s }
        end
    end

    local states = { { cost = 0, gain = 0 } }
    local work = 0
    for _, group in ipairs(groups) do
        local combos = {}
        for _, picks in ipairs(Combos(group)) do
            local cost, gain = 0, 0.0
            for _, pick in ipairs(picks) do
                cost, gain = cost + pick[2].price, gain + pick[2].gain
            end
            combos[#combos + 1] = { picks = picks, cost = cost, gain = gain }
        end
        local nextStates = {}
        for _, s in ipairs(states) do
            for _, combo in ipairs(combos) do
                local total = s.cost + combo.cost
                if total <= budget then
                    nextStates[#nextStates + 1] = #combo.picks == 0 and s
                        or { cost = total, gain = s.gain + combo.gain, parent = s, picks = combo.picks }
                end
            end
            work = work + #combos
            if pause and work >= GearPlan.PAUSE_EVERY then
                work = 0
                pause()
            end
        end
        states = Frontier(nextStates, budget)
    end

    local best = states[1]
    for _, s in ipairs(states) do
        if s.gain > best.gain + 1e-9 then
            best = s
        end
    end
    local s = best
    while s do
        for _, pick in ipairs(s.picks or {}) do
            PlanSet(plan, pick[1], pick[2])
        end
        s = s.parent
    end
    return plan
end

-- Combinaison « Rentable » ramenée à [budget] : les objets qui rapportent le
-- plus par pièce d'or d'abord, tant que le total tient dans le budget.
function GearPlan.ValueWithinBudget(report, budget)
    local entries = {}
    for _, slot in ipairs(report.value.order) do
        entries[#entries + 1] = report.value.slots[slot]
    end
    StableSort(entries, ByValue)
    local plan, spent = NewPlan(), 0
    for _, upgrade in ipairs(entries) do
        if spent + upgrade.price <= budget then
            PlanSet(plan, upgrade.slot, upgrade)
            spent = spent + upgrade.price
        end
    end
    return plan
end
