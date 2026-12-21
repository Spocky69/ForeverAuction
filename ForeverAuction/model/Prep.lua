-- Forever Auction : préparation de donjon et de raid, le calcul de l'app
-- (packages/wow_data/lib/domain/dungeon.dart) porté à la main. Les tables
-- (potions, élixirs, parchemins, plats, flacons, poids par rôle) sont dans
-- data/PrepData.lua, générées depuis l'app ; addon/tests/prep_cases.lua,
-- écrit par le moteur de l'app (tool/addon_prep.dart), vérifie que les
-- listes sont les mêmes.
--
-- Un bonus est { objet, niveau requis, bonus = { [stat] = valeur }, minutes }.
-- Une ligne de liste : { item, quantity, bonus, kind, minutes }, kind
-- « elixir », « scroll », « wellFed » ou nil (potion, nourriture...).
local _, ns = ...

local ceil = math.ceil

local Prep = {}
ns.Prep = Prep

local WARRIOR, ROGUE, DRUID = 1, 4, 11

local function Data()
    return ns.PrepData
end

local function PerHour(buff)
    return ceil(60 / buff[4])
end

-- Valeur d'un bonus pour des poids de caractéristiques.
local function Score(bonus, weights)
    local score = 0.0
    for stat, value in pairs(bonus) do
        score = score + (weights[stat] or 0) * value
    end
    return score
end

-- Caractéristique d'un bonus, Endurance et points de vie confondus.
local function Family(stat)
    return stat == "HEALTH" and "STAMINA" or stat
end

function Prep.Weights(role, classId)
    local byClass = Data().weights[role]
    return byClass and byClass[classId] or {}
end

-- Le plus rentable de [items] à [level] : parmi ceux que l'hôtel connaît et
-- qui apportent au moins les trois quarts du meilleur bonus, celui qui
-- apporte le plus pour le prix d'une heure ; sans prix connu, le plus fort.
local function MostCostEffective(items, weights, level, known, price)
    local usable, scores = {}, {}
    for _, buff in ipairs(items) do
        local score = Score(buff[3], weights)
        if buff[2] <= level and known(buff[1]) and score > 0 then
            usable[#usable + 1] = buff
            scores[buff] = score
        end
    end
    if #usable == 0 then
        return nil
    end
    local best
    for _, buff in ipairs(usable) do
        if not best or scores[buff] > best then
            best = scores[buff]
        end
    end
    local strong = {}
    for _, buff in ipairs(usable) do
        if scores[buff] >= best * Data().buffMinShare then
            strong[#strong + 1] = buff
        end
    end
    local chosen, chosenValue
    for _, buff in ipairs(strong) do
        local p = price and price(buff[1])
        if p and p > 0 then
            local value = scores[buff] / (p * PerHour(buff))
            if not chosenValue or value > chosenValue then
                chosen, chosenValue = buff, value
            end
        end
    end
    if chosen then
        return chosen
    end
    for _, buff in ipairs(strong) do
        if scores[buff] == best then
            return buff
        end
    end
end

-- Élixirs ou parchemins du rôle : pour chaque caractéristique renforcée, le
-- plus rentable des deux (un élixir qui en renforce deux compte pour les deux).
local function BoostsFor(role, classId, level, known, price)
    local weights = Prep.Weights(role, classId)
    local boosted = Data().boosted[role] and Data().boosted[role][classId] or {}
    local chosen, covered = {}, {}
    for _, stats in ipairs(boosted) do
        local wanted, already = {}, false
        for _, stat in ipairs(stats) do
            wanted[stat] = true
            already = already or covered[stat]
        end
        if not already then
            local candidates = {}
            for _, list in ipairs({ Data().statElixirs, Data().statScrolls }) do
                for _, buff in ipairs(list) do
                    for stat in pairs(buff[3]) do
                        if wanted[stat] then
                            candidates[#candidates + 1] = buff
                            break
                        end
                    end
                end
            end
            local pick = MostCostEffective(candidates, weights, level, known, price)
            if pick then
                chosen[#chosen + 1] = pick
                for stat in pairs(pick[3]) do
                    covered[stat] = true
                end
            end
        end
    end
    return chosen
end

-- Plat « Bien nourri » qui ajoute une autre caractéristique utile que
-- [covered] ; sinon, quand l'expérience compte ([forXp]), le plus rentable
-- des plats utiles, ou à défaut le moins cher (pour ses 5 % d'expérience).
local function WellFedFor(role, classId, level, covered, known, price, forXp)
    local weights = Prep.Weights(role, classId)
    local families = {}
    for stat in pairs(covered) do
        families[Family(stat)] = true
    end
    local other = {}
    for _, buff in ipairs(Data().wellFedFoods) do
        local overlaps = false
        for stat in pairs(buff[3]) do
            overlaps = overlaps or families[Family(stat)] == true
        end
        if not overlaps then
            other[#other + 1] = buff
        end
    end
    local complement = MostCostEffective(other, weights, level, known, price)
    if complement or not forXp then
        return complement
    end
    local useful = MostCostEffective(Data().wellFedFoods, weights, level, known, price)
    if useful then
        return useful
    end
    local cheapest, cheapestPrice
    for _, buff in ipairs(Data().wellFedFoods) do
        if buff[2] <= level and known(buff[1]) then
            local p = price and price(buff[1])
            if p and (not cheapestPrice or p < cheapestPrice) then
                cheapest, cheapestPrice = buff, p
            end
        end
    end
    return cheapest
end

-- Le plus fort de [family] utilisable à [value] (niveau ou compétence) et
-- connu de l'hôtel ; nil si aucun.
local function BestOf(family, value, known)
    for i = #family, 1, -1 do
        local item, need = family[i][1], family[i][2]
        if need <= value and known(item) then
            return item
        end
    end
end

local function KindOf(buff)
    for _, scroll in ipairs(Data().statScrolls) do
        if scroll == buff then
            return "scroll"
        end
    end
    return "elixir"
end

local function Supply(buff, kind, quantity)
    return { item = buff[1], quantity = quantity or PerHour(buff), bonus = buff[3], kind = kind, minutes = buff[4] }
end

-- Le rôle se sert du mana : pas les guerriers ni les voleurs, ni un druide
-- tank ou mêlée (il se bat en forme animale).
function Prep.UsesMana(role, classId)
    return not (classId == WARRIOR or classId == ROGUE or (classId == DRUID and (role == "tank" or role == "melee")))
end

-- Rôles que la classe peut tenir, celui de l'app d'abord.
function Prep.Roles(classId)
    return Data().roles[classId] or { "melee" }
end

local function Always()
    return true
end

-- Consommables d'un donjon (environ une heure) pour [role] à [level]
-- (bandages selon [firstAid], la compétence de Secourisme, nil : non apprise).
-- [known](objet) écarte ce que l'hôtel ne connaît pas ; [price](objet) fait
-- les choix les plus rentables.
function Prep.Dungeon(role, level, classId, firstAid, known, price)
    known = known or Always
    local D = Data()
    local supplies = {}
    local function Add(family, quantity, value)
        local item = BestOf(family, value or level, known)
        if item then
            supplies[#supplies + 1] = { item = item, quantity = quantity }
        end
    end
    local mana = Prep.UsesMana(role, classId)
    Add(D.healingPotions, 3)
    if mana then
        Add(D.manaPotions, (role == "caster" or role == "healer") and 3 or 2)
    end
    if firstAid then
        Add(D.bandages, 5, firstAid)
    end
    -- Nourriture : le moins cher du pain et de la viande du palier.
    local bread, meat = BestOf(D.breads, level, known), BestOf(D.meats, level, known)
    local breadPrice = bread and price and price(bread)
    local meatPrice = meat and price and price(meat)
    local food = bread
    if meat and (not bread or (meatPrice and (not breadPrice or meatPrice < breadPrice))) then
        food = meat
    end
    if food then
        supplies[#supplies + 1] = { item = food, quantity = 10 }
    end
    if mana then
        Add(D.drinks, 10)
    end
    -- Un élixir ou un parchemin par caractéristique, puis un plat qui en
    -- ajoute une autre (sinon, avant le niveau 60, pour l'expérience).
    local boosts = BoostsFor(role, classId, level, known, price)
    local covered = {}
    for _, buff in ipairs(boosts) do
        for stat in pairs(buff[3]) do
            covered[stat] = true
        end
    end
    local wellFed = WellFedFor(role, classId, level, covered, known, price, level < D.maxLevel)
    if wellFed then
        supplies[#supplies + 1] = Supply(wellFed, "wellFed")
    end
    for _, buff in ipairs(boosts) do
        supplies[#supplies + 1] = Supply(buff, KindOf(buff))
    end
    return supplies
end

-- Consommables d'une soirée de raid (niveau 60) pour [role] : potions,
-- flacon du rôle, un élixir ou parchemin par caractéristique, élixir de
-- l'école de magie, pierre à aiguiser (mêlée), plat s'il ajoute une autre
-- caractéristique.
function Prep.Raid(role, classId, known, price)
    known = known or Always
    local D = Data()
    local hours = D.raidHours
    local function RaidSupply(buff, kind)
        return Supply(buff, kind, ceil(hours * 60 / buff[4]))
    end
    local mana = Prep.UsesMana(role, classId)
    local caster = role == "caster" or role == "healer"
    local flask = D.raidFlasks[role]
    local boosts = BoostsFor(role, classId, D.maxLevel, known, price)
    local school = role == "caster" and D.schoolElixirs[classId] or nil
    local covered = {}
    for stat in pairs(flask and flask[3] or {}) do
        covered[stat] = true
    end
    for _, buff in ipairs(boosts) do
        for stat in pairs(buff[3]) do
            covered[stat] = true
        end
    end
    local wellFed = WellFedFor(role, classId, D.maxLevel, covered, known, price, false)
    local out = { { item = D.raid.majorHealing, quantity = 5 } }
    if mana then
        out[#out + 1] = { item = D.raid.majorMana, quantity = caster and 5 or 3 }
    end
    out[#out + 1] = { item = D.raid.fireProtection, quantity = 2 }
    if flask and known(flask[1]) then
        out[#out + 1] = RaidSupply(flask, "elixir")
    end
    if wellFed then
        out[#out + 1] = RaidSupply(wellFed, "wellFed")
    end
    for _, buff in ipairs(boosts) do
        out[#out + 1] = RaidSupply(buff, KindOf(buff))
    end
    if school and known(school[1]) then
        out[#out + 1] = RaidSupply(school, "elixir")
    end
    -- Armes tranchantes : pas pour un druide (formes animales).
    if role == "melee" and classId ~= DRUID then
        out[#out + 1] = { item = D.raid.denseSharpening, quantity = hours * 2 }
    end
    return out
end
