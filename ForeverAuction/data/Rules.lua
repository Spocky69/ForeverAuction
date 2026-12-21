-- Forever Auction : règles d'équipement de l'app (packages/wow_data/lib/domain/gear.dart
-- et gear_upgrades.dart), pour model/Gear.lua et model/GearPlan.lua.
-- Généré par tool/addon_gear.dart : ne pas modifier à la main.
local _, ns = ...

ns.GearRules = {
    minGain = 0.3,
    maxPerSlot = 12,
    maxStates = 3000,
    slotOrder = { "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "SHIRT", "TABARD", "WRIST", "HANDS", "WAIST", "LEGS", "FEET", "FINGER_1", "FINGER_2", "TRINKET_1", "TRINKET_2", "MAIN_HAND", "OFF_HAND", "RANGED", "AMMO" },
    rangedWeapons = { [2] = true, [3] = true, [16] = true, [18] = true, [19] = true },
    classes = {
        [1] = {
            armor = { [1] = true, [2] = true, [3] = true, [6] = true }, armorAt40 = 4,
            weapons = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [10] = true, [13] = true, [15] = true, [16] = true, [18] = true },
            dualWield = true, dualWieldLevel = 1,
            weights = { stats = { AGILITY = 0.7, ATTACK_POWER = 0.5, STAMINA = 0.6, STRENGTH = 1 }, armor = 0.03, meleeDps = 7, rangedDps = 0.5 },
            roles = {
                tank = { stats = { AGILITY = 0.5, ATTACK_POWER = 0.2, STAMINA = 1, STRENGTH = 0.6 }, armor = 0.06, meleeDps = 4, rangedDps = 0.3 },
            },
        },
        [2] = {
            armor = { [1] = true, [2] = true, [3] = true, [6] = true, [7] = true }, armorAt40 = 4,
            weapons = { [0] = true, [1] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true },
            dualWield = false, dualWieldLevel = 1,
            weights = { stats = { AGILITY = 0.4, ATTACK_POWER = 0.5, INTELLECT = 0.5, SPELL_DAMAGE_DONE = 0.3, SPELL_HEALING_DONE = 0.3, SPIRIT = 0.3, STAMINA = 0.6, STRENGTH = 1 }, armor = 0.03, meleeDps = 7, rangedDps = 0 },
            roles = {
                healer = { stats = { INTELLECT = 1, SPELL_HEALING_DONE = 0.8, SPELL_POWER = 0.8, SPIRIT = 0.7, STAMINA = 0.4 }, armor = 0.01, meleeDps = 0.2, rangedDps = 1.5 },
                tank = { stats = { AGILITY = 0.5, ATTACK_POWER = 0.2, INTELLECT = 0.3, STAMINA = 1, STRENGTH = 0.6 }, armor = 0.06, meleeDps = 4, rangedDps = 0.3 },
                melee = { stats = { AGILITY = 0.6, ATTACK_POWER = 0.5, INTELLECT = 0.2, STAMINA = 0.5, STRENGTH = 1 }, armor = 0.03, meleeDps = 7, rangedDps = 0 },
            },
        },
        [3] = {
            armor = { [1] = true, [2] = true }, armorAt40 = 3,
            weapons = { [0] = true, [1] = true, [2] = true, [3] = true, [6] = true, [7] = true, [8] = true, [10] = true, [13] = true, [15] = true, [16] = true, [18] = true },
            dualWield = true, dualWieldLevel = 20,
            weights = { stats = { AGILITY = 1, ATTACK_POWER = 0.5, INTELLECT = 0.35, RANGED_ATTACK_POWER = 0.5, SPIRIT = 0.1, STAMINA = 0.5, STRENGTH = 0.1 }, armor = 0.02, meleeDps = 1.5, rangedDps = 7 },
        },
        [4] = {
            armor = { [1] = true, [2] = true }, armorAt40 = nil,
            weapons = { [2] = true, [3] = true, [4] = true, [7] = true, [13] = true, [15] = true, [16] = true, [18] = true },
            dualWield = true, dualWieldLevel = 1,
            weights = { stats = { AGILITY = 1, ATTACK_POWER = 0.5, STAMINA = 0.5, STRENGTH = 0.5 }, armor = 0.02, meleeDps = 7, rangedDps = 0.5 },
        },
        [5] = {
            armor = { [1] = true }, armorAt40 = nil,
            weapons = { [4] = true, [10] = true, [15] = true, [19] = true },
            dualWield = false, dualWieldLevel = 1,
            weights = { stats = { INTELLECT = 1, SPELL_DAMAGE_DONE = 0.8, SPELL_HEALING_DONE = 0.6, SPELL_POWER = 0.8, SPIRIT = 0.8, STAMINA = 0.6 }, armor = 0.01, meleeDps = 0.2, rangedDps = 1.5 },
            roles = {
                healer = { stats = { INTELLECT = 1, SPELL_HEALING_DONE = 0.8, SPELL_POWER = 0.8, SPIRIT = 0.7, STAMINA = 0.4 }, armor = 0.01, meleeDps = 0.2, rangedDps = 1.5 },
                caster = { stats = { INTELLECT = 1, SPELL_DAMAGE_DONE = 1, SPELL_POWER = 1, SPIRIT = 0.4, STAMINA = 0.5 }, armor = 0.01, meleeDps = 0.2, rangedDps = 1.5 },
            },
        },
        [7] = {
            armor = { [1] = true, [2] = true, [6] = true, [9] = true }, armorAt40 = 3,
            weapons = { [0] = true, [1] = true, [4] = true, [5] = true, [10] = true, [13] = true, [15] = true },
            dualWield = false, dualWieldLevel = 1,
            weights = { stats = { AGILITY = 0.5, ATTACK_POWER = 0.4, INTELLECT = 0.8, SPELL_DAMAGE_DONE = 0.5, SPELL_HEALING_DONE = 0.3, SPIRIT = 0.3, STAMINA = 0.6, STRENGTH = 0.8 }, armor = 0.02, meleeDps = 5, rangedDps = 0 },
            roles = {
                healer = { stats = { INTELLECT = 1, SPELL_HEALING_DONE = 0.8, SPELL_POWER = 0.8, SPIRIT = 0.7, STAMINA = 0.4 }, armor = 0.01, meleeDps = 0.2, rangedDps = 1.5 },
                melee = { stats = { AGILITY = 0.6, ATTACK_POWER = 0.5, INTELLECT = 0.2, STAMINA = 0.5, STRENGTH = 1 }, armor = 0.02, meleeDps = 7, rangedDps = 0 },
                caster = { stats = { INTELLECT = 1, SPELL_DAMAGE_DONE = 1, SPELL_POWER = 1, SPIRIT = 0.2, STAMINA = 0.5 }, armor = 0.01, meleeDps = 0.2, rangedDps = 1.5 },
            },
        },
        [8] = {
            armor = { [1] = true }, armorAt40 = nil,
            weapons = { [7] = true, [10] = true, [15] = true, [19] = true },
            dualWield = false, dualWieldLevel = 1,
            weights = { stats = { INTELLECT = 1, SPELL_DAMAGE_DONE = 0.8, SPELL_HEALING_DONE = 0.4, SPELL_POWER = 0.8, SPIRIT = 0.5, STAMINA = 0.6 }, armor = 0.01, meleeDps = 0.2, rangedDps = 1.5 },
        },
        [9] = {
            armor = { [1] = true }, armorAt40 = nil,
            weapons = { [7] = true, [10] = true, [15] = true, [19] = true },
            dualWield = false, dualWieldLevel = 1,
            weights = { stats = { INTELLECT = 1, SPELL_DAMAGE_DONE = 0.8, SPELL_HEALING_DONE = 0.4, SPELL_POWER = 0.8, SPIRIT = 0.4, STAMINA = 0.8 }, armor = 0.01, meleeDps = 0.2, rangedDps = 1.5 },
        },
        [11] = {
            armor = { [1] = true, [2] = true, [8] = true }, armorAt40 = nil,
            weapons = { [4] = true, [5] = true, [10] = true, [13] = true, [15] = true },
            dualWield = false, dualWieldLevel = 1,
            weights = { stats = { AGILITY = 0.7, ATTACK_POWER = 0.4, INTELLECT = 0.8, SPELL_DAMAGE_DONE = 0.5, SPELL_HEALING_DONE = 0.4, SPIRIT = 0.5, STAMINA = 0.6, STRENGTH = 0.8 }, armor = 0.02, meleeDps = 2, rangedDps = 0 },
            roles = {
                healer = { stats = { INTELLECT = 1, SPELL_HEALING_DONE = 0.8, SPELL_POWER = 0.8, SPIRIT = 0.7, STAMINA = 0.4 }, armor = 0.01, meleeDps = 0.2, rangedDps = 1.5 },
                tank = { stats = { AGILITY = 0.8, ATTACK_POWER = 0.2, STAMINA = 1, STRENGTH = 0.4 }, armor = 0.06, meleeDps = 0, rangedDps = 0 },
                melee = { stats = { AGILITY = 1, ATTACK_POWER = 0.5, STAMINA = 0.5, STRENGTH = 0.8 }, armor = 0.02, meleeDps = 0, rangedDps = 0 },
                caster = { stats = { INTELLECT = 1, SPELL_DAMAGE_DONE = 1, SPELL_POWER = 1, SPIRIT = 0.2, STAMINA = 0.5 }, armor = 0.01, meleeDps = 0.2, rangedDps = 1.5 },
            },
        },
    },
}
