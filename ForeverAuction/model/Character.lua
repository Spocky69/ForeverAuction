-- Forever Auction : le personnage connecté tel que l'équipement le voit :
-- classe, niveau et objets portés avec leurs stats, comme la fiche du
-- personnage dans l'app (CharacterSheet).
--
-- Les stats d'un objet porté viennent de la table des équipements en vente
-- quand il y est (les mêmes que celles de l'app), sinon du jeu
-- (C_Item.GetItemStats, suffixe compris). Émet GEAR_CHANGED quand
-- l'équipement, le niveau ou une stat lue change.
local _, ns = ...

local Character = {}
ns.Character = Character

-- Emplacements de l'API (ceux de l'app) et numéros d'emplacement du jeu.
Character.SLOT_IDS = {
    HEAD = 1, NECK = 2, SHOULDER = 3, SHIRT = 4, CHEST = 5, WAIST = 6, LEGS = 7, FEET = 8, WRIST = 9, HANDS = 10,
    FINGER_1 = 11, FINGER_2 = 12, TRINKET_1 = 13, TRINKET_2 = 14, BACK = 15, MAIN_HAND = 16, OFF_HAND = 17,
    RANGED = 18, TABARD = 19,
}

local sheet          -- fiche lue, jusqu'au prochain changement
local fromGame = {}  -- [lien] = stats lues dans le jeu (gardées si le jeu les masque ensuite)

local function Changed()
    sheet = nil
    ns.Emit("GEAR_CHANGED")
end

-- Stats d'un objet porté.
local function WornGear(item, link)
    local catalog = ns.Gear.Catalog()
    local known = catalog and catalog[item]
    if known and not known.randomSuffix then
        return known
    end
    local gear = ns.Gear.FromGame(link)
    if gear then
        fromGame[link] = gear
    end
    return fromGame[link]
end

-- La fiche du personnage connecté : { classId, level, role (celui de sa
-- spécialisation, model/Spec.lua ; nil sans), worn = { [emplacement]
-- = { item, link, gear } } } ; gear est nil tant que le jeu n'a pas chargé
-- l'objet (l'emplacement compte alors comme inconnu, comme dans l'app).
function Character.Sheet()
    if sheet then
        return sheet
    end
    local _, _, classId = UnitClass("player")
    local out = { classId = classId, level = UnitLevel("player") or 1, role = ns.Spec.Role(classId), worn = {} }
    for slot, id in pairs(Character.SLOT_IDS) do
        local link = GetInventoryItemLink("player", id)
        if link then
            local item = (GetInventoryItemID and GetInventoryItemID("player", id)) or tonumber(link:match("item:(%d+)"))
            out.worn[slot] = { item = item, link = link, gear = WornGear(item, link) }
        end
    end
    sheet = out
    return sheet
end

-- Un objet porté n'a pas encore ses stats (le jeu le charge).
local function Missing()
    for slot, worn in pairs(sheet and sheet.worn or {}) do
        if not worn.gear and slot ~= "SHIRT" and slot ~= "TABARD" then
            return true
        end
    end
    return false
end

ns.On("PLAYER_EQUIPMENT_CHANGED", Changed)
ns.On("PLAYER_LEVEL_UP", Changed)
ns.Listen("ROLE_CHANGED", Changed)
ns.On("GET_ITEM_INFO_RECEIVED", function()
    if Missing() then
        Changed()
    end
end)
