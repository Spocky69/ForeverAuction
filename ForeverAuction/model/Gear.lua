-- Forever Auction : équipement, avec les règles de l'app (packages/wow_data/
-- lib/domain/gear.dart) : qui peut porter quoi, dans quel emplacement, et ce
-- que vaut un objet pour une classe. Les tables (règles de port, poids des
-- stats) sont dans data/Rules.lua, généré depuis le code de l'app ; la table
-- des équipements en vente est dans Prix.lua (format 3).
--
-- Un équipement : { type, classId, subclassId, itemLevel, requiredLevel,
-- armor, dps, stats = { [stat de l'API] = valeur }, classes = { ... },
-- randomSuffix }, comme GearStats dans l'app.
local _, ns = ...

local floor, tonumber = math.floor, tonumber

local Gear = {}
ns.Gear = Gear

local WEAPON_CLASS, ARMOR_CLASS = 2, 4
local MISC, CLOTH = 0, 1
local FISHING_POLE, WEAPON_MISC = 20, 14
-- Décodage de la table des équipements : entrées par image.
local DECODE_SLICE = 500

local function Rules()
    return ns.GearRules
end

-- Arrondi de Dart (round) : à l'entier le plus proche, moitiés loin de zéro.
local function Round(x)
    if x >= 0 then
        return floor(x + 0.5)
    end
    return -floor(-x + 0.5)
end
Gear.Round = Round

function Gear.IsWeapon(gear)
    return gear.classId == WEAPON_CLASS
end

function Gear.IsTwoHand(gear)
    return gear.type == "TWOHWEAPON"
end

function Gear.CanDualWield(classId, level)
    local rules = Rules().classes[classId]
    return rules ~= nil and rules.dualWield and level >= rules.dualWieldLevel
end

-- La classe [classId] au niveau [level] peut-elle porter l'objet ?
function Gear.CanEquip(classId, level, gear)
    local rules = Rules().classes[classId]
    if not rules or gear.requiredLevel > level then
        return false
    end
    if #gear.classes > 0 then
        local allowed = false
        for _, class in ipairs(gear.classes) do
            allowed = allowed or class == classId
        end
        if not allowed then
            return false
        end
    end
    if gear.classId == WEAPON_CLASS then
        if not rules.weapons[gear.subclassId] then
            return false
        end
        return gear.type ~= "WEAPONOFFHAND" or Gear.CanDualWield(classId, level)
    end
    if gear.classId ~= ARMOR_CLASS then
        return false
    end
    -- Capes, bagues, colliers, bijoux, objets tenus en main gauche : pour tous.
    if gear.type == "CLOAK" or gear.subclassId == MISC then
        return true
    end
    if rules.armor[gear.subclassId] then
        return true
    end
    return gear.subclassId == rules.armorAt40 and level >= 40
end

local SLOTS = {
    HEAD = { "HEAD" }, NECK = { "NECK" }, SHOULDER = { "SHOULDER" }, CLOAK = { "BACK" }, CHEST = { "CHEST" },
    ROBE = { "CHEST" }, WRIST = { "WRIST" }, HAND = { "HANDS" }, WAIST = { "WAIST" }, LEGS = { "LEGS" },
    FEET = { "FEET" }, FINGER = { "FINGER_1", "FINGER_2" }, TRINKET = { "TRINKET_1", "TRINKET_2" },
    TWOHWEAPON = { "MAIN_HAND" }, WEAPONMAINHAND = { "MAIN_HAND" }, WEAPONOFFHAND = { "OFF_HAND" },
    SHIELD = { "OFF_HAND" }, HOLDABLE = { "OFF_HAND" }, RANGED = { "RANGED" }, RANGEDRIGHT = { "RANGED" },
    THROWN = { "RANGED" }, RELIC = { "RANGED" },
}

-- Emplacements du personnage où l'objet peut aller.
function Gear.SlotsFor(gear, dualWield)
    if gear.type == "WEAPON" then
        return dualWield and { "MAIN_HAND", "OFF_HAND" } or { "MAIN_HAND" }
    end
    return SLOTS[gear.type] or {}
end

-- Valeur de l'objet pour la classe (et le rôle [role] de sa spécialisation,
-- s'il change ses poids) : stats pondérées, armure et DPS ; [offHand] : arme
-- portée en main gauche (DPS compté à moitié).
function Gear.Score(gear, classId, offHand, role)
    local classes = Rules().classes
    local rules = classes[classId] or classes[1]
    local weights = role and rules.roles and rules.roles[role] or rules.weights
    local score = gear.armor * weights.armor
    for stat, value in pairs(gear.stats) do
        score = score + value * (weights.stats[stat] or 0)
    end
    if gear.classId == WEAPON_CLASS and gear.dps > 0 then
        local ranged = Rules().rangedWeapons[gear.subclassId]
        score = score + gear.dps * (ranged and weights.rangedDps or weights.meleeDps) * (offHand and 0.5 or 1)
    end
    return score
end

-- Écart lisible entre deux objets : stats, armure (ARMOR) et DPS (DPS, au
-- dixième), sans les valeurs nulles.
function Gear.Diff(candidate, current)
    local out = {}
    local keys = {}
    for stat in pairs(candidate.stats) do
        keys[stat] = true
    end
    for stat in pairs(current and current.stats or {}) do
        keys[stat] = true
    end
    for stat in pairs(keys) do
        local delta = (candidate.stats[stat] or 0) - (current and current.stats[stat] or 0)
        if delta ~= 0 then
            out[stat] = delta
        end
    end
    local armor = candidate.armor - (current and current.armor or 0)
    if armor ~= 0 then
        out.ARMOR = armor
    end
    local dps = Round((candidate.dps - (current and current.dps or 0)) * 10) / 10
    if dps ~= 0 and (Gear.IsWeapon(candidate) or (current ~= nil and Gear.IsWeapon(current))) then
        out.DPS = dps
    end
    return out
end

-- ---------------------------------------------------------------------------
-- Objets portés, lus dans le jeu

local EQUIP_LOCS = {
    INVTYPE_HEAD = "HEAD", INVTYPE_NECK = "NECK", INVTYPE_SHOULDER = "SHOULDER", INVTYPE_CLOAK = "CLOAK",
    INVTYPE_CHEST = "CHEST", INVTYPE_ROBE = "ROBE", INVTYPE_WRIST = "WRIST", INVTYPE_HAND = "HAND",
    INVTYPE_WAIST = "WAIST", INVTYPE_LEGS = "LEGS", INVTYPE_FEET = "FEET", INVTYPE_FINGER = "FINGER",
    INVTYPE_TRINKET = "TRINKET", INVTYPE_WEAPON = "WEAPON", INVTYPE_2HWEAPON = "TWOHWEAPON",
    INVTYPE_WEAPONMAINHAND = "WEAPONMAINHAND", INVTYPE_WEAPONOFFHAND = "WEAPONOFFHAND", INVTYPE_SHIELD = "SHIELD",
    INVTYPE_HOLDABLE = "HOLDABLE", INVTYPE_RANGED = "RANGED", INVTYPE_RANGEDRIGHT = "RANGEDRIGHT",
    INVTYPE_THROWN = "THROWN", INVTYPE_RELIC = "RELIC",
}
local RESISTANCES = { "HOLY_RESISTANCE", "FIRE_RESISTANCE", "NATURE_RESISTANCE", "FROST_RESISTANCE",
    "SHADOW_RESISTANCE", "ARCANE_RESISTANCE" }

-- Nom de l'API (celui de l'app) d'une clé de C_Item.GetItemStats :
-- ITEM_MOD_STRENGTH_SHORT donne STRENGTH, RESISTANCE2_NAME FIRE_RESISTANCE.
function Gear.StatName(key)
    local name = key:match("^ITEM_MOD_(.+)_SHORT$")
    if name then
        return name
    end
    local school = tonumber(key:match("^RESISTANCE(%d)_NAME$") or "")
    return school and RESISTANCES[school] or nil
end

-- Équipement d'un objet d'après ce que le jeu en dit ([link] : lien de
-- l'objet porté, suffixe compris), ou nil si le jeu ne l'a pas encore chargé
-- ou s'il ne compte pas (chemise, tabard, canne à pêche).
function Gear.FromGame(link)
    local _, _, _, equipLoc, _, classId, subclassId = C_Item.GetItemInfoInstant(link)
    local type = EQUIP_LOCS[equipLoc]
    if not type or (classId == WEAPON_CLASS and (subclassId == FISHING_POLE or subclassId == WEAPON_MISC)) then
        return nil
    end
    local raw = C_Item.GetItemStats(link)
    if not raw then
        return nil
    end
    local _, _, _, itemLevel, requiredLevel = ns.ItemInfo(link)
    local gear = { type = type, classId = classId, subclassId = subclassId, itemLevel = itemLevel,
        requiredLevel = requiredLevel or 0, armor = 0, dps = 0, stats = {}, classes = {}, randomSuffix = false }
    for key, value in pairs(raw) do
        -- Valeur masquée par le jeu (restrictions des addons) : illisible.
        if issecretvalue and issecretvalue(value) then
            return nil
        end
        if key == "RESISTANCE0_NAME" then
            gear.armor = value
        elseif key == "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" then
            gear.dps = Round(value * 10) / 10
        else
            local name = Gear.StatName(key)
            if name then
                gear.stats[name] = (gear.stats[name] or 0) + value
            end
        end
    end
    return gear
end

-- ---------------------------------------------------------------------------
-- Équipements en vente (Prix.lua, format 3)

local catalog       -- [objet] = équipement, une fois décodé
local decoding      -- vrai pendant le décodage
local waiting = {}  -- fonctions à appeler une fois décodé

local function Number(text)
    if text == nil or text == "" then
        return nil
    end
    if text:sub(1, 1) == "-" then
        return -tonumber(text:sub(2), 36)
    end
    return tonumber(text, 36)
end

-- Un équipement de la table : voir addonGearEntry dans server/lib/addon_data.dart.
local function Decode(fields, types, stats)
    local gear = { type = types[Number(fields[2]) + 1], classId = Number(fields[3]),
        subclassId = Number(fields[4]), itemLevel = Number(fields[5]), requiredLevel = Number(fields[6]) or 0,
        armor = Number(fields[7]) or 0, dps = (Number(fields[8]) or 0) / 10, stats = {}, classes = {},
        randomSuffix = fields[11] == "1" }
    for pair in (fields[9] or ""):gmatch("[^.]+") do
        local stat, value = pair:match("^(%w+)=(%-?%w+)$")
        if stat then
            gear.stats[stats[Number(stat) + 1]] = Number(value)
        end
    end
    for class in (fields[10] or ""):gmatch("[^.]+") do
        gear.classes[#gear.classes + 1] = Number(class)
    end
    return gear
end

-- Décode la table [text] tout de suite (tests) ; renvoie [objet] = équipement.
function Gear.DecodeTable(text, types, stats)
    local out, item = {}, 0
    for entry in text:gmatch("[^,]+") do
        local fields = {}
        for field in (entry .. ":"):gmatch("([^:]*):") do
            fields[#fields + 1] = field
        end
        item = item + Number(fields[1])
        out[item] = Decode(fields, types, stats)
    end
    return out
end

-- La table des équipements en vente, décodée, ou nil : elle se décode alors
-- par tranches, puis [done] est appelé avec elle (rien si les prix n'ont pas
-- de table : Prix.lua d'un format plus ancien). Le second résultat dit
-- pourquoi elle manque : "missing" ou "decoding".
function Gear.Catalog(done)
    if catalog then
        if done then
            done(catalog)
        end
        return catalog
    end
    local data = ns.PriceData()
    if not (data and data.gear and data.gearTypes and data.gearStats) then
        return nil, "missing"
    end
    if done then
        waiting[#waiting + 1] = done
    end
    if decoding then
        return nil, "decoding"
    end
    decoding = true
    local work = coroutine.create(function()
        local out, item, count = {}, 0, 0
        for entry in data.gear:gmatch("[^,]+") do
            local fields = {}
            for field in (entry .. ":"):gmatch("([^:]*):") do
                fields[#fields + 1] = field
            end
            item = item + Number(fields[1])
            out[item] = Decode(fields, data.gearTypes, data.gearStats)
            count = count + 1
            if count % DECODE_SLICE == 0 then
                coroutine.yield()
            end
        end
        return out
    end)
    local function Step()
        local ok, result = coroutine.resume(work)
        if not ok then
            decoding = false
            error(result)
        elseif coroutine.status(work) == "dead" then
            catalog, decoding = result, false
            local calls = waiting
            waiting = {}
            for _, call in ipairs(calls) do
                call(catalog)
            end
            ns.Emit("GEAR_CHANGED")
        else
            C_Timer.After(0, Step)
        end
    end
    Step()
    return nil, "decoding"
end
