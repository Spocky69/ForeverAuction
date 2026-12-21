-- Prix de test au format de Prix.lua (format 2), chargés par harness.lua.

NOW = 1797000000
HOUR, DAY = 3600, 24 * 3600

-- Objets 1001 à 1030 : prix qui distinguent les hôtels 110 et 111 (reconnaissance).
local function Series(base)
    local items = {}
    for i = 1, 30 do
        items[#items + 1] = { 1000 + i, base + i, 20 }
    end
    return items
end

local function With(items, more)
    for _, item in ipairs(more) do
        items[#items + 1] = item
    end
    return items
end

-- Équipements en vente (format 3), pour un guerrier de niveau 30 : un casque
-- de mailles, un casque de tissu moins bon que le porté, un plastron de
-- plaques (niveau 40), deux bagues, une épée à deux mains, une à une main,
-- un pantalon.
GEAR = {
    [6100] = { type = "HEAD", classId = 4, subclassId = 3, itemLevel = 30, requiredLevel = 25, armor = 150,
        stats = { STRENGTH = 6, STAMINA = 4 } },
    [6101] = { type = "HEAD", classId = 4, subclassId = 1, itemLevel = 15, requiredLevel = 10, armor = 20,
        stats = { AGILITY = 2 } },
    [6102] = { type = "CHEST", classId = 4, subclassId = 4, itemLevel = 45, requiredLevel = 40, armor = 400 },
    [6103] = { type = "FINGER", classId = 4, subclassId = 0, itemLevel = 25, requiredLevel = 20,
        stats = { STRENGTH = 4 } },
    [6104] = { type = "FINGER", classId = 4, subclassId = 0, itemLevel = 25, requiredLevel = 20,
        stats = { STAMINA = 6 } },
    [6105] = { type = "TWOHWEAPON", classId = 2, subclassId = 8, itemLevel = 33, requiredLevel = 28, dps = 35,
        stats = { STRENGTH = 10 } },
    [6106] = { type = "WEAPON", classId = 2, subclassId = 7, itemLevel = 35, requiredLevel = 30, dps = 30,
        stats = { STRENGTH = 5 } },
    [6107] = { type = "LEGS", classId = 4, subclassId = 2, itemLevel = 25, requiredLevel = 20, armor = 80,
        stats = { STRENGTH = 3 } },
}

-- Prix européens tels que le générateur les écrit, réduits à six hôtels.
function Europe()
    local gear, gearTypes, gearStats = EncodeGear(GEAR)
    return {
        format = 3,
        gear = gear,
        gearTypes = gearTypes,
        gearStats = gearStats,
        region = "eu",
        regionId = 3,
        generatedAt = NOW - HOUR,
        rules = { minChange = 0.1, maxDrop = 0.6, maxRise = 1.0, minQuantity = 10 },
        houses = {
            [110] = { faction = "Alliance", ruleset = "JcJ", asOf = NOW - HOUR, items = EncodeItems(Series(100)) },
            [111] = { faction = "Alliance", ruleset = "Normal", asOf = NOW - HOUR, items = EncodeItems(With(Series(200), {
                -- Étoffe de lin : 37 pc, 1 200 en vente, 40 pc il y a 24 h, habituellement 50 pc.
                { 2589, 37, 1200, 40, 50 },
                -- Au-dessus de son habitude.
                { 765, 100, 10, nil, 60 },
                -- Marché trop petit : 5 en vente.
                { 2770, 30, 5, nil, 50 },
                -- Écart anormal : -80 %.
                { 2772, 10, 50, nil, 50 },
                -- Écart trop faible : -4 %.
                { 118, 25, 40, 25, 26 },
                -- Équipements (GEAR), une annonce chacun.
                { 6100, 20000, 1 }, { 6101, 900, 1 }, { 6102, 50000, 1 }, { 6103, 5000, 1 }, { 6104, 3000, 1 },
                { 6105, 80000, 1 }, { 6106, 60000, 1 }, { 6107, 4000, 1 },
            })) },
            [114] = { faction = "Horde", ruleset = "Normal", asOf = NOW - HOUR, items = EncodeItems({ { 2589, 45, 300 } }) },
            -- Relevé de plus de 30 jours : masqué.
            [116] = { faction = "Neutral", ruleset = "JcJ", asOf = NOW - 31 * DAY, items = EncodeItems({ { 2589, 30, 5 } }) },
            [117] = { faction = "Neutral", ruleset = "Normal", asOf = NOW - HOUR, items = EncodeItems({ { 2589, 60, 100 } }) },
        },
        defaults = { Alliance = 111, Horde = 114, Neutral = 117 },
    }
end

function Americas()
    local data = Europe()
    data.region, data.regionId = "us", 1
    return data
end

-- Ce que porte le guerrier de test : un casque de cuir et une masse, absents
-- de la table des équipements (lus dans le jeu).
function WearTestGear(game)
    game.worn[1] = "|Hitem:6200::::::|h[Casque]|h"
    game.itemData[game.worn[1]] = { equipLoc = "INVTYPE_HEAD", classId = 4, subclassId = 2, itemLevel = 20,
        requiredLevel = 15, stats = { RESISTANCE0_NAME = 50, ITEM_MOD_STAMINA_SHORT = 2 } }
    game.worn[16] = "|Hitem:6201::::::|h[Masse]|h"
    game.itemData[game.worn[16]] = { equipLoc = "INVTYPE_WEAPON", classId = 2, subclassId = 4, itemLevel = 20,
        requiredLevel = 15, stats = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 12, ITEM_MOD_STRENGTH_SHORT = 1 } }
end

-- Infobulle lisible : les icônes de la liste deviennent [panier], [étoile],
-- [cloche] et [cloche verte] (alerte atteinte).
function Plain(text)
    local Kit = ForeverAuction.Kit
    local marks = { { "list", Kit.GOLD, "[panier]" }, { "star", Kit.GOLD, "[étoile]" }, { "bell", Kit.GOLD, "[cloche]" },
        { "bell", Kit.GREEN, "[cloche verte]" } }
    for _, mark in ipairs(marks) do
        local icon = Kit.Inline(mark[1], 0, mark[2])
        local at = text:find(icon, 1, true)
        while at do
            text = text:sub(1, at - 1) .. mark[3] .. text:sub(at + #icon)
            at = text:find(icon, 1, true)
        end
    end
    return text
end

-- Partie en Europe connectée, prix de Europe() sauf options.addons.
function StartInEurope(options)
    options = options or {}
    options.now = options.now or NOW
    options.addons = options.addons or { ForeverAuction_PrixEU = Europe() }
    local game = Game.start(options)
    game:login()
    return game
end

-- Texte FA1 complet : [body] suivi de son contrôle Adler-32, comme l'app l'écrit.
function WithCheck(body)
    local a, b = 1, 0
    for i = 1, #body do
        a = (a + body:byte(i)) % 65521
        b = (b + a) % 65521
    end
    return body .. "/" .. Base36(b * 65536 + a)
end
