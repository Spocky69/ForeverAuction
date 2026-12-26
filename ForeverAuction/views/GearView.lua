-- Forever Auction : vue Équipement. Le meilleur équipement en vente, avec les
-- choix de l'app : profils Porté, Au mieux, Rentable, À sauvegarder et
-- profils enregistrés, budget. Une poupée comme celle de la fenêtre du
-- personnage : un emplacement que le profil change montre l'objet de
-- l'hôtel, bordé d'or avec une flèche verte ; « + » doré quand mieux existe
-- en vente. Au milieu, le personnage en 3D porte la tenue (clic gauche
-- tiré : il tourne ; molette : zoom). Dessous, la zone des améliorations,
-- qui défile : ce que la tenue change (stats, armure, DPS), puis les objets
-- à acheter ; au pied du volet, son prix et « Ajouter à ma liste ». La
-- poupée suit la largeur du volet, la zone des améliorations sa hauteur.
--
-- Cliquer un emplacement liste ses choix (l'objet porté d'abord) ; le survol
-- montre l'objet, ce qu'il change et d'où vient son prix. Les calculs sont
-- dans model/GearPlan.lua et model/Outfit.lua.
local _, ns = ...
local T = ns.T
local Kit = ns.Kit
local Outfit = ns.Outfit

local format, floor, abs = string.format, math.floor, math.abs

local SLOT, STEP, TOP = 32, 35, -26
-- Cadrage du personnage en 3D : 0 en pied, 1 le visage ; un cran de molette.
local ZOOM_START, ZOOM_STEP = 0.35, 0.1
local TURN_SPEED = 0.012   -- radians par point de souris

-- Cadrage gardé d'une session à l'autre ; [delta] le change.
function ns.ModelZoom(delta)
    ForeverAuctionDB = ForeverAuctionDB or {}
    local zoom = ForeverAuctionDB.modelZoom or ZOOM_START
    if delta then
        zoom = math.max(0, math.min(1, zoom + delta))
        ForeverAuctionDB.modelZoom = zoom
    end
    return zoom
end
local LEFT_SLOTS = { "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "SHIRT", "TABARD", "WRIST" }
local RIGHT_SLOTS = { "HANDS", "WAIST", "LEGS", "FEET", "FINGER_1", "FINGER_2", "TRINKET_1", "TRINKET_2" }
local WEAPON_SLOTS = { "MAIN_HAND", "OFF_HAND", "RANGED" }
-- Nom des emplacements : les textes du jeu, déjà traduits.
local SLOT_NAMES = {
    HEAD = "HEADSLOT", NECK = "NECKSLOT", SHOULDER = "SHOULDERSLOT", BACK = "BACKSLOT", CHEST = "CHESTSLOT",
    SHIRT = "SHIRTSLOT", TABARD = "TABARDSLOT", WRIST = "WRISTSLOT", HANDS = "HANDSSLOT", WAIST = "WAISTSLOT",
    LEGS = "LEGSSLOT", FEET = "FEETSLOT", FINGER_1 = "FINGER0SLOT", FINGER_2 = "FINGER1SLOT",
    TRINKET_1 = "TRINKET0SLOT", TRINKET_2 = "TRINKET1SLOT", MAIN_HAND = "MAINHANDSLOT",
    OFF_HAND = "SECONDARYHANDSLOT", RANGED = "RANGEDSLOT",
}
-- Fond de l'emplacement vide : nom de l'emplacement pour GetInventorySlotInfo.
local SLOT_FRAMES = {
    HEAD = "HeadSlot", NECK = "NeckSlot", SHOULDER = "ShoulderSlot", BACK = "BackSlot", CHEST = "ChestSlot",
    SHIRT = "ShirtSlot", TABARD = "TabardSlot", WRIST = "WristSlot", HANDS = "HandsSlot", WAIST = "WaistSlot",
    LEGS = "LegsSlot", FEET = "FeetSlot", FINGER_1 = "Finger0Slot", FINGER_2 = "Finger1Slot",
    TRINKET_1 = "Trinket0Slot", TRINKET_2 = "Trinket1Slot", MAIN_HAND = "MainHandSlot",
    OFF_HAND = "SecondaryHandSlot", RANGED = "RangedSlot",
}
-- Emplacement du modèle 3D pour les armes.
local HANDS = { MAIN_HAND = "MAINHANDSLOT", OFF_HAND = "SECONDARYHANDSLOT" }
-- Montants du budget proposés (cuivre) : 50 pa, puis de 1 à 1 000 po, comme l'app.
local BUDGETS = { 5000, 10000, 50000, 100000, 500000, 1000000, 2500000, 5000000, 10000000 }

local function SlotName(slot)
    return _G[SLOT_NAMES[slot]] or slot
end

-- ---------------------------------------------------------------------------
-- Stats, en clair

local STAT_ORDER = { "STRENGTH", "AGILITY", "STAMINA", "INTELLECT", "SPIRIT", "ARMOR", "EXTRA_ARMOR", "DPS",
    "DPS_RANGED", "ATTACK_POWER", "RANGED_ATTACK_POWER", "SPELL_POWER", "SPELL_DAMAGE_DONE", "SPELL_HEALING_DONE",
    "BONUS_STAT_ARCANE_DAMAGE_DONE", "BONUS_STAT_FIRE_DAMAGE_DONE", "BONUS_STAT_FROST_DAMAGE_DONE",
    "BONUS_STAT_HOLY_DAMAGE_DONE", "BONUS_STAT_NATURE_DAMAGE_DONE", "BONUS_STAT_SHADOW_DAMAGE_DONE",
    "HIT_RATING", "CRIT_RATING", "SPELL_HIT_RATING", "SPELL_CRIT_RATING", "DEFENSE_SKILL_RATING", "DODGE_RATING",
    "PARRY_RATING", "BLOCK_RATING", "BLOCK_VALUE", "MANA_REGENERATION", "HEALTH_REGENERATION", "HOLY_RESISTANCE",
    "FIRE_RESISTANCE", "FROST_RESISTANCE", "NATURE_RESISTANCE", "SHADOW_RESISTANCE", "ARCANE_RESISTANCE" }

-- Libellé court d'une stat de l'API, comme statLabel dans l'app ; une stat,
-- un nom : SPELL_POWER est la « Puissance des sorts » du jeu (dégâts et
-- soins), SPELL_DAMAGE_DONE les seuls dégâts des sorts, et les bonus d'une
-- école (BONUS_STAT_NATURE_DAMAGE_DONE) ses « Dégâts de nature », comme les
-- nomme l'infobulle du jeu.
function ns.StatLabel(stat)
    local labels = {
        STRENGTH = { "Force", "Strength", "Stärke", "Fuerza", "Força", "Forza" },
        AGILITY = { "Agilité", "Agility", "Beweglichkeit", "Agilidad", "Agilidade", "Agilità" },
        STAMINA = { "Endurance", "Stamina", "Ausdauer", "Aguante", "Vigor", "Tempra" },
        INTELLECT = { "Intelligence", "Intellect", "Intelligenz", "Intelecto", "Intelecto", "Intelletto" },
        SPIRIT = { "Esprit", "Spirit", "Willenskraft", "Espíritu", "Espírito", "Spirito" },
        ARMOR = { "Armure", "Armor", "Rüstung", "Armadura", "Armadura", "Armatura" },
        DPS = { "DPS", "DPS", "DPS", "DPS", "DPS", "DPS" },
        DPS_RANGED = { "DPS à distance", "Ranged DPS", "Distanz-DPS", "DPS a distancia", "DPS à distância",
            "DPS a distanza" },
        ATTACK_POWER = { "Puissance d'attaque", "Attack power", "Angriffskraft", "Poder de ataque",
            "Poder de ataque", "Potenza d'attacco" },
        RANGED_ATTACK_POWER = { "Puissance d'attaque à distance", "Ranged attack power", "Distanzangriffskraft",
            "Poder de ataque a distancia", "Poder de ataque à distância", "Potenza d'attacco a distanza" },
        HIT_RATING = { "Toucher", "Hit", "Trefferchance", "Golpe", "Acerto", "Colpire" },
        CRIT_RATING = { "Critique", "Crit", "Kritisch", "Crítico", "Crítico", "Critico" },
        SPELL_HIT_RATING = { "Toucher des sorts", "Spell hit", "Zaubertrefferchance", "Golpe con hechizos",
            "Acerto mágico", "Colpire magico" },
        SPELL_CRIT_RATING = { "Critique des sorts", "Spell crit", "Zauberkritisch", "Crítico con hechizos",
            "Crítico mágico", "Critico magico" },
        DEFENSE_SKILL_RATING = { "Défense", "Defense", "Verteidigung", "Defensa", "Defesa", "Difesa" },
        DODGE_RATING = { "Esquive", "Dodge", "Ausweichen", "Esquivar", "Esquiva", "Schivata" },
        PARRY_RATING = { "Parade", "Parry", "Parieren", "Parada", "Aparo", "Parata" },
        BLOCK_RATING = { "Blocage", "Block", "Blocken", "Bloqueo", "Bloqueio", "Blocco" },
        MANA_REGENERATION = { "Mana/5 s", "Mana/5 s", "Mana/5 Sek.", "Maná/5 s", "Mana/5 s", "Mana/5 s" },
        HEALTH_REGENERATION = { "Vie/5 s", "Health/5 s", "Gesundheit/5 Sek.", "Salud/5 s", "Vida/5 s",
            "Salute/5 s" },
        SPELL_DAMAGE_DONE = { "Dégâts des sorts", "Spell damage", "Zauberschaden", "Daño con hechizos",
            "Dano mágico", "Danni magici" },
        SPELL_POWER = { "Puissance des sorts", "Spell power", "Zaubermacht", "Poder con hechizos", "Poder mágico",
            "Potere magico" },
        SPELL_HEALING_DONE = { "Soins", "Healing", "Heilung", "Sanación", "Cura", "Cure" },
        BLOCK_VALUE = { "Valeur de blocage", "Block value", "Blockwert", "Valor de bloqueo", "Valor de bloqueio",
            "Valore di blocco" },
        EXTRA_ARMOR = { "Armure bonus", "Bonus armor", "Bonusrüstung", "Armadura adicional", "Armadura bônus",
            "Armatura bonus" },
        HOLY_RESISTANCE = { "Rés. sacré", "Holy res.", "Heiligwid.", "Res. sagrado", "Res. sagrado", "Res. sacro" },
        BONUS_STAT_SPELL_RESISTANCE_ALL_SCHOOLS = { "Toutes les rés.", "All res.", "Alle Widerst.", "Todas las res.",
            "Todas as res.", "Tutte le res." },
        BONUS_STAT_ATTACK_POWER_VS_MECHANICAL = { "Puissance d'attaque (mécaniques)", "Attack power (mechanical)",
            "Angriffskraft (mechanisch)", "Poder de ataque (mecánicos)", "Poder de ataque (mecânicos)",
            "Potenza d'attacco (meccanici)" },
        BONUS_STAT_HERBALISM_SKILL = { "Herboristerie", "Herbalism", "Kräuterkunde", "Herboristería", "Herborismo",
            "Erbalismo" },
        BONUS_STAT_TWOHANDED_AXES_SKILL = { "Haches à deux mains", "Two-handed axes", "Zweihandäxte",
            "Hachas de dos manos", "Machados de duas mãos", "Asce a due mani" },
        FIRE_RESISTANCE = { "Rés. feu", "Fire res.", "Feuerwid.", "Res. fuego", "Res. fogo", "Res. fuoco" },
        FROST_RESISTANCE = { "Rés. givre", "Frost res.", "Frostwid.", "Res. escarcha", "Res. gelo", "Res. gelo" },
        NATURE_RESISTANCE = { "Rés. nature", "Nature res.", "Naturwid.", "Res. naturaleza", "Res. natureza",
            "Res. natura" },
        SHADOW_RESISTANCE = { "Rés. ombre", "Shadow res.", "Schattenwid.", "Res. sombras", "Res. sombra",
            "Res. ombra" },
        ARCANE_RESISTANCE = { "Rés. arcanes", "Arcane res.", "Arkanwid.", "Res. arcana", "Res. arcana",
            "Res. arcano" },
    }
    -- Bonus des consommables (donjon, raid), et dégâts d'une école sur l'équipement.
    labels.HEALTH = { "Points de vie", "Health", "Gesundheit", "Salud", "Vida", "Salute" }
    labels.MANA = { "Mana", "Mana", "Mana", "Maná", "Mana", "Mana" }
    labels.SHADOW_DAMAGE = { "Dégâts d'ombre", "Shadow damage", "Schattenschaden", "Daño de sombras",
        "Dano de sombra", "Danni da ombra" }
    labels.NATURE_DAMAGE = { "Dégâts de nature", "Nature damage", "Naturschaden", "Daño de naturaleza",
        "Dano de natureza", "Danni da natura" }
    labels.FIRE_DAMAGE = { "Dégâts de feu", "Fire damage", "Feuerschaden", "Daño de fuego", "Dano de fogo",
        "Danni da fuoco" }
    labels.FROST_DAMAGE = { "Dégâts de givre", "Frost damage", "Frostschaden", "Daño de escarcha", "Dano de gelo",
        "Danni da gelo" }
    labels.ARCANE_DAMAGE = { "Dégâts des arcanes", "Arcane damage", "Arkanschaden", "Daño arcano", "Dano arcano",
        "Danni arcani" }
    labels.HOLY_DAMAGE = { "Dégâts du Sacré", "Holy damage", "Heiligschaden", "Daño sagrado", "Dano sagrado",
        "Danni sacri" }
    -- Quelques noms des données de Blizzard finissent par une virgule.
    local key = stat:gsub(",+$", "")
    local school = key:match("^BONUS_STAT_(%u+)_DAMAGE_DONE$")
    local texts = labels[school and (school .. "_DAMAGE") or key]
    if texts then
        return T(unpack(texts))
    end
    -- Inconnue : son nom de l'API, lisible (« BONUS_STAT_MINING_SKILL » : « Mining skill »).
    local text = key:gsub("^BONUS_STAT_", ""):lower():gsub("_", " ")
    return (text:gsub("^%l", string.upper))
end

local function Number(value)
    local size = abs(value)
    local text
    if size ~= floor(size) then
        text = format("%.1f", size):gsub("%.", T(",", ".", ",", ",", ",", ","))
    else
        text = format("%d", size)
    end
    return (value > 0 and "+" or "-") .. text
end

-- Stats d'un écart, gains d'abord, chacun dans l'ordre de la fiche.
local function SortedStats(diff)
    local rank = {}
    for i, stat in ipairs(STAT_ORDER) do
        rank[stat] = i
    end
    local stats = {}
    for stat in pairs(diff) do
        stats[#stats + 1] = stat
    end
    table.sort(stats, function(a, b)
        if (diff[a] > 0) ~= (diff[b] > 0) then
            return diff[a] > 0
        end
        local i, j = rank[a] or 99, rank[b] or 99
        if i ~= j then
            return i < j
        end
        return a < b
    end)
    return stats
end

-- « +3 Agilité  -1 Esprit  +40 Armure » : gains en vert d'abord, pertes en rouge.
function ns.StatDiffText(diff, separator)
    local stats = SortedStats(diff)
    local parts = {}
    for _, stat in ipairs(stats) do
        parts[#parts + 1] = (diff[stat] > 0 and ns.GREEN or ns.RED) .. Number(diff[stat]) .. " " .. ns.StatLabel(stat)
            .. "|r"
    end
    return table.concat(parts, separator or "  ")
end

-- Gains sur une ligne, pertes sur la suivante : plus lisible qu'une seule
-- ligne qui mélange le vert et le rouge.
function ns.GainsText(diff)
    local up, down = {}, {}
    for stat, value in pairs(diff) do
        if value > 0 then
            up[stat] = value
        else
            down[stat] = value
        end
    end
    local lines = {}
    if next(up) then
        lines[#lines + 1] = ns.StatDiffText(up)
    end
    if next(down) then
        lines[#lines + 1] = ns.StatDiffText(down)
    end
    return table.concat(lines, "\n")
end

-- ---------------------------------------------------------------------------
-- Infobulles

-- D'où vient le prix d'un objet : relevé en jeu, ou serveur (grisé, avec son âge).
local function PriceLine(item)
    local info = ns.PriceOf(item)
    if not info then
        return nil
    end
    local text = ns.Money(info.price)
    if info.inGame then
        return text .. "  " .. ns.GREY .. format(T("vu en jeu %s", "seen in game %s", "im Spiel gesehen %s",
            "visto en el juego %s", "visto no jogo %s", "visto in gioco %s"), ns.Age(time() - info.at)) .. "|r"
    end
    return ns.GREY .. text .. "  " .. format(T("serveur, %s : vérifiez à l'hôtel", "server, %s: check at the AH",
        "Server, %s: im AH prüfen", "servidor, %s: compruébalo en la casa de subastas",
        "servidor, %s: confira na casa de leilões", "server, %s: verifica all'asta"), ns.Age(time() - info.at)) .. "|r"
end

local function SuffixNote()
    return T("Suffixe aléatoire (« de l'ours »...) : stats en plus selon l'exemplaire, vérifiez à l'hôtel.",
        "Random suffix (\"of the Bear\"...): extra stats depend on the copy, check at the AH.",
        "Zufallssuffix (\"des Bären\"...): Zusatzwerte je nach Exemplar, im AH prüfen.",
        "Sufijo aleatorio («del oso»...): estadísticas extra según el ejemplar, compruébalo en la casa de subastas.",
        "Sufixo aleatório (\"do Urso\"...): atributos extras conforme o exemplar, confira na casa de leilões.",
        "Suffisso casuale («dell'orso»...): statistiche extra secondo l'esemplare, verifica all'asta.")
end

-- Lignes d'une amélioration dans l'infobulle : ce qu'elle change, son prix.
local function UpgradeLines(tooltip, upgrade)
    local diff = ns.StatDiffText(upgrade.diff, "\n")
    for line in diff:gmatch("[^\n]+") do
        tooltip:AddLine(line)
    end
    local price = PriceLine(upgrade.itemId)
    if price then
        tooltip:AddLine(price, 1, 1, 1)
    end
    if upgrade.gear.randomSuffix then
        tooltip:AddLine(SuffixNote(), Kit.GOLD[1], Kit.GOLD[2], Kit.GOLD[3], true)
    end
end

-- ---------------------------------------------------------------------------
-- Construction

-- Couleur de la qualité d'un objet (r, g, b), comme le jeu la dessine ; nil
-- tant que le jeu ne connaît pas l'objet.
local function QualityColor(item)
    local quality = item and select(3, ns.ItemInfo(item))
    local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if color then
        return color.r, color.g, color.b
    end
end

-- Un emplacement, comme ceux de la fenêtre du personnage : l'icône dans la
-- bordure de sa qualité, son niveau d'objet à côté (du côté du personnage :
-- [side] « left », « right » ou « bottom »), et une marque bien visible dans
-- son coin : « + » doré quand mieux existe en vente, flèche verte (avec une
-- lueur verte autour de l'emplacement) quand le profil prend un objet de l'hôtel.
local function SlotButton(frame, slot, point, x, y, side)
    local button = CreateFrame("Button", nil, frame.doll)
    button:SetSize(SLOT, SLOT)
    button:SetPoint(point, frame, point, x, y)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    button.quality = button:CreateTexture(nil, "OVERLAY")
    button.quality:SetAllPoints()
    button.quality:SetTexture("Interface\\Common\\WhiteIconFrame")
    button.glow = button:CreateTexture(nil, "OVERLAY")
    button.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    button.glow:SetBlendMode("ADD")
    button.glow:SetSize(SLOT * 1.9, SLOT * 1.9)
    button.glow:SetPoint("CENTER", button, "CENTER", 0, 0)
    button.glow:SetVertexColor(Kit.GREEN[1], Kit.GREEN[2], Kit.GREEN[3])
    button.glow:Hide()
    button.badgeBack = button:CreateTexture(nil, "OVERLAY", nil, 6)
    button.badgeBack:SetSize(17, 17)
    button.badgeBack:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 5, -5)
    button.badgeBack:SetColorTexture(0, 0, 0, 0.9)
    button.badge = button:CreateTexture(nil, "OVERLAY", nil, 7)
    button.badge:SetSize(15, 15)
    button.badge:SetPoint("CENTER", button.badgeBack, "CENTER", 0, 0)
    button.level = frame.doll:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    if side == "left" then
        button.level:SetPoint("LEFT", button, "RIGHT", 4, 0)
    elseif side == "right" then
        button.level:SetPoint("RIGHT", button, "LEFT", -4, 0)
    else
        button.level:SetPoint("BOTTOM", button, "TOP", 0, 2)
    end
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button.slot = slot
    button:SetScript("OnClick", function(self)
        if frame.options[self.slot] then
            frame.OpenChoices(self.slot)
        end
    end)
    button:SetScript("OnEnter", function(self)
        Kit.HoverItem(self, frame.SlotTooltip, frame.SlotTip)
    end)
    button:SetScript("OnLeave", Kit.HideTip)
    frame.slots[slot] = button
    return button
end

local function Build(parent, context)
    local width = parent.width or 336
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints()
    -- Boutons, choix et objet affiché, par emplacement.
    frame.slots, frame.options, frame.items = {}, {}, {}

    -- En haut : profil, spécialisation, budget, disquette (« À
    -- sauvegarder »), poubelle (profil enregistré). La spécialisation prend
    -- la place qui reste (« Maîtrise des bêtes ») et grandit avec le volet.
    frame.profile = Kit.MenuButton(frame, 104, "gear")
    frame.profile:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    frame.save = Kit.IconButton(frame, 18)
    frame.save:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -22, -1)
    frame.delete = Kit.IconButton(frame, 18)
    frame.delete:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -1)
    frame.budget = Kit.MenuButton(frame, 96, "budget")
    frame.budget:SetPoint("TOPRIGHT", frame.save, "TOPLEFT", -6, 1)
    frame.role = Kit.MenuButton(frame, 120, "raid")
    frame.role:SetPoint("TOPLEFT", frame.profile, "TOPRIGHT", 6, 0)
    frame.role:SetPoint("TOPRIGHT", frame.budget, "TOPLEFT", -6, 0)

    -- La poupée : emplacements, niveaux, personnage en 3D et gains, dans un
    -- cadre à part, masqué pendant la liste des choix d'un emplacement (le
    -- modèle 3D se dessine sinon par-dessus).
    frame.doll = CreateFrame("Frame", nil, frame)
    frame.doll:SetAllPoints()
    -- À gauche et à droite, contre les bords ; les armes au milieu.
    for i, slot in ipairs(LEFT_SLOTS) do
        SlotButton(frame, slot, "TOPLEFT", 0, TOP - (i - 1) * STEP, "left")
    end
    for i, slot in ipairs(RIGHT_SLOTS) do
        SlotButton(frame, slot, "TOPRIGHT", 0, TOP - (i - 1) * STEP, "right")
    end
    local weaponsY = TOP - #LEFT_SLOTS * STEP - 14
    for i, slot in ipairs(WEAPON_SLOTS) do
        SlotButton(frame, slot, "TOP", (i - 2) * (SLOT + 6), weaponsY, "bottom")
    end

    -- Le personnage en 3D, avec la tenue du profil, entre les deux colonnes.
    local ok, model = pcall(CreateFrame, "DressUpModel", nil, frame.doll)
    if ok and model then
        model:SetPoint("TOPLEFT", frame, "TOPLEFT", SLOT + 2, TOP)
        model:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(SLOT + 2), TOP)
        model:SetHeight(#LEFT_SLOTS * STEP - 3)
        model:SetScript("OnShow", function() frame.outfit = nil end)
        -- Cadré du buste aux genoux d'office ; la molette rapproche ou éloigne (gardé).
        function frame.Zoom()
            if model.SetPortraitZoom then
                model:SetPortraitZoom(ns.ModelZoom())
            end
        end
        -- Le modèle se charge un peu après SetUnit et perd alors son cadrage.
        model:SetScript("OnModelLoaded", function()
            if model.RefreshCamera then
                model:RefreshCamera()
            end
            frame.Zoom()
        end)
        -- La souris passe par un cadre posé sur le modèle (comme EllesmereUI
        -- sur Forever) : clic gauche tiré, il tourne ; molette, zoom.
        local mouse = CreateFrame("Frame", nil, model)
        mouse:SetAllPoints(model)
        mouse:SetFrameLevel((model:GetFrameLevel() or 1) + 5)
        mouse:EnableMouse(true)
        mouse:EnableMouseWheel(true)
        mouse:SetScript("OnMouseWheel", function(_, delta)
            ns.ModelZoom(delta * ZOOM_STEP)
            frame.Zoom()
        end)
        local lastX
        local function CursorX()
            return GetCursorPosition() / (mouse:GetEffectiveScale() or 1)
        end
        local function Turn()
            if not IsMouseButtonDown("LeftButton") then
                mouse:SetScript("OnUpdate", nil)
                return
            end
            local x = CursorX()
            model:SetFacing((model:GetFacing() or 0) + (x - lastX) * TURN_SPEED)
            lastX = x
        end
        mouse:SetScript("OnMouseDown", function(_, button)
            if button == "LeftButton" then
                lastX = CursorX()
                mouse:SetScript("OnUpdate", Turn)
            end
        end)
        mouse:SetScript("OnMouseUp", function() mouse:SetScript("OnUpdate", nil) end)
        mouse:SetScript("OnHide", function() mouse:SetScript("OnUpdate", nil) end)
        mouse:SetScript("OnEnter", function()
            Kit.ShowTip(mouse, ns.GREY .. T("Clic gauche tiré : tourner · molette : zoom",
                "Left-drag: turn · wheel: zoom", "Linksziehen: drehen · Mausrad: Zoom",
                "Arrastrar con clic izquierdo: girar · rueda: zoom", "Arrastar com clique esquerdo: girar · roda: zoom",
                "Trascina col tasto sinistro: ruota · rotella: zoom") .. "|r")
        end)
        mouse:SetScript("OnLeave", function() GameTooltip:Hide() end)
        model.mouse = mouse
        frame.model = model
    end
    frame.notice = frame.doll:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.notice:SetPoint("TOP", frame, "TOP", 0, TOP - 60)
    frame.notice:SetWidth(width - 2 * SLOT - 30)

    -- La zone des améliorations, sous les armes jusqu'au pied : ce que la
    -- tenue change, puis les objets à acheter ; elle défile.
    local upgrades = CreateFrame("Frame", nil, frame.doll)
    upgrades:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, weaponsY - SLOT - 6)
    upgrades:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    upgrades.width = width
    upgrades.line = upgrades:CreateTexture(nil, "ARTWORK")
    upgrades.line:SetPoint("TOPLEFT", upgrades, "TOPLEFT", 0, 0)
    upgrades.line:SetPoint("TOPRIGHT", upgrades, "TOPRIGHT", 0, 0)
    upgrades.line:SetHeight(1)
    upgrades.line:SetColorTexture(Kit.GOLD[1], Kit.GOLD[2], Kit.GOLD[3], 0.35)
    upgrades.list = Kit.Rows(upgrades, 40, width, 0, -4)
    upgrades.note = upgrades:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    upgrades.note:SetPoint("TOPLEFT", upgrades, "TOPLEFT", 4, -8)
    upgrades.note:SetPoint("TOPRIGHT", upgrades, "TOPRIGHT", -4, -8)
    upgrades.note:SetJustifyH("CENTER")
    frame.upgrades = upgrades

    -- Choix d'un emplacement, à la place de la poupée : elle disparaît tant
    -- que la liste est ouverte, et revient quelle que soit la façon de la fermer.
    local choices = CreateFrame("Frame", nil, frame)
    choices:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, TOP + 2)
    choices:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    choices:SetFrameLevel((frame:GetFrameLevel() or 0) + 20)
    choices:Hide()
    choices:SetScript("OnShow", function() frame.doll:Hide() end)
    choices:SetScript("OnHide", function() frame.doll:Show() end)
    function frame.CloseChoices()
        choices:Hide()
        frame.doll:Show()
        -- Le personnage en 3D se rhabille en revenant.
        frame.outfit = nil
        if frame.context and frame.context.Refresh then
            frame.context.Refresh()
        end
    end
    local back = choices:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.05, 0.04, 0.03, 0.97)
    choices:EnableMouse(true)
    choices.back = Kit.IconButton(choices, 18)
    choices.back:SetPoint("TOPLEFT", choices, "TOPLEFT", 2, -2)
    Kit.SetAction(choices.back, { icon = "back", color = Kit.GOLD, tip = BACK or T("Retour", "Back", "Zurück",
        "Volver", "Voltar", "Indietro"), onClick = function() frame.CloseChoices() end })
    choices.title = choices:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    choices.title:SetPoint("LEFT", choices.back, "RIGHT", 6, 0)
    choices.width = width
    choices.list = Kit.Rows(choices, 40, width, 0, -24)
    frame.choices = choices

    frame.menu = Kit.Menu(frame, 200)
    frame.prompt = Kit.Prompt(frame, 240)
    frame.context = context

    local function ChoicesLine(slot)
        local options = frame.options[slot]
        if options then
            GameTooltip:AddLine(format(T("Clic : %d choix en vente", "Click: %d choices on sale", "Klick: %d im Angebot",
                "Clic: %d opciones a la venta", "Clique: %d opções à venda", "Clic: %d scelte in vendita"), #options),
                Kit.GOLD[1], Kit.GOLD[2], Kit.GOLD[3])
        end
    end

    -- Infobulle courte d'un emplacement : son nom, et comment en voir plus.
    function frame.SlotTip(button)
        local slot = button.slot
        GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
        GameTooltip:SetText(SlotName(slot), 1, 1, 1)
        ChoicesLine(slot)
        if frame.items[slot] then
            GameTooltip:AddLine(T("Maj : détails de l'objet", "Shift: item details", "Umschalt: Details des Gegenstands",
                "Mayús: detalles del objeto", "Shift: detalhes do item", "Maiusc: dettagli dell'oggetto"),
                0.6, 0.6, 0.6)
        end
        GameTooltip:Show()
    end

    -- Avec Maj : l'objet affiché, ce qu'il change, son prix.
    function frame.SlotTooltip(button)
        local current, slot = frame.current, button.slot
        GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
        local chosen = current and current.selection and current.selection[slot]
        local worn = current and current.sheet and current.sheet.worn[slot]
        if chosen then
            GameTooltip:SetItemByID(chosen.itemId)
            UpgradeLines(GameTooltip, chosen)
        elseif worn then
            GameTooltip:SetInventoryItem("player", ns.Character.SLOT_IDS[slot])
        else
            GameTooltip:SetText(SlotName(slot), 1, 1, 1)
        end
        ChoicesLine(slot)
        GameTooltip:Show()
    end

    -- Liste des choix d'un emplacement : garder l'objet porté, ou une amélioration.
    function frame.OpenChoices(slot)
        frame.choicesSlot = slot
        choices:Show()
        frame.doll:Hide()
        frame.DrawChoices()
    end

    function frame.DrawChoices()
        local slot, current = frame.choicesSlot, frame.current
        if not (slot and current and current.report) then
            return frame.CloseChoices()
        end
        choices.title:SetText(SlotName(slot))
        local chosen = current.selection[slot]
        local worn = current.sheet.worn[slot]
        local rows = { {
            item = worn and worn.item, icon = not worn and "radio_off" or nil, iconColor = Kit.DIM,
            text = worn and (ns.GREY .. T("Porté :", "Equipped:", "Angelegt:", "Equipado:", "Equipado:",
                "Equipaggiato:") .. "|r " .. ns.ItemLabel(worn.item))
                or T("Laisser vide", "Leave empty", "Leer lassen", "Dejar vacío", "Deixar vazio", "Lascia vuoto"),
            tag = not chosen and "check" or nil, tagColor = Kit.GOLD,
            onClick = function()
                frame.CloseChoices()
                Outfit.Choose(slot, nil)
            end,
        } }
        local search = frame.context.search
        for _, option in ipairs(frame.options[slot] or {}) do
            local item = option.itemId
            local info = ns.PriceOf(item)
            rows[#rows + 1] = {
                item = item, upgrade = option, text = ns.ItemLabel(item),
                tag = chosen and chosen.itemId == item and "check" or nil, tagColor = Kit.GOLD,
                amount = (info and not info.inGame) and (ns.GREY .. ns.Money(option.price) .. "|r")
                    or ns.Money(option.price),
                tooltip = function(tooltip) UpgradeLines(tooltip, option) end,
                actions = search and { { icon = "search", color = Kit.DIM,
                    tip = T("Chercher à l'hôtel des ventes", "Search the auction house", "Im Auktionshaus suchen",
                        "Buscar en la casa de subastas", "Buscar na casa de leilões", "Cerca nella casa d'aste"),
                    onClick = function() search(item) end } } or nil,
                onClick = function()
                    frame.CloseChoices()
                    Outfit.Choose(slot, item)
                end,
            }
        end
        choices.list:Set(rows)
    end

    return frame
end

-- ---------------------------------------------------------------------------
-- Dessin

local function DrawSlot(frame, button, current)
    local slot = button.slot
    local chosen = current.selection and current.selection[slot]
    local worn = current.sheet and current.sheet.worn[slot]
    local main = current.selection and current.selection.MAIN_HAND
    local freed = slot == "OFF_HAND" and main and ns.Gear.IsTwoHand(main.gear)
    local item = chosen and chosen.itemId or (not freed and worn and worn.item) or nil
    frame.items[slot] = item
    if item then
        button.icon:SetTexture(C_Item.GetItemIconByID(item))
    else
        local ok, _, texture = pcall(GetInventorySlotInfo, SLOT_FRAMES[slot])
        button.icon:SetTexture(ok and texture or nil)
    end
    -- La qualité de l'objet, toujours : un objet choisi garde la sienne ; un
    -- objet porté est lu par son lien (suffixe compris).
    local known = chosen and chosen.itemId or (not freed and worn and (worn.link or worn.item)) or nil
    local r, g, b = QualityColor(known)
    if r then
        button.quality:SetVertexColor(r, g, b)
        button.quality:Show()
        button.qualityColor = { r, g, b }
    else
        button.quality:Hide()
        button.qualityColor = false
    end
    -- Niveau d'objet, de la couleur de sa qualité, comme la fenêtre du personnage.
    local gear = chosen and chosen.gear or (not freed and worn and worn.gear) or nil
    local level = gear and gear.itemLevel or (known and select(4, ns.ItemInfo(known))) or nil
    local text = ""
    if level then
        text = (r and format("|cff%02x%02x%02x", r * 255, g * 255, b * 255) or "|cffffffff") .. level .. "|r"
        if chosen then
            text = Kit.Inline("up", 14, Kit.GREEN) .. text
        end
    end
    button.level:SetText(text)
    button:SetAlpha(freed and 0.3 or 1)
    button.glow:SetShown(chosen ~= nil)
    if chosen then
        Kit.SetIcon(button.badge, "up", Kit.GREEN)
        button.badge:Show()
        button.badgeBack:Show()
    elseif frame.options[slot] and not freed then
        Kit.SetIcon(button.badge, "plus", Kit.GOLD)
        button.badge:Show()
        button.badgeBack:Show()
    else
        button.badge.icon = nil
        button.badge:Hide()
        button.badgeBack:Hide()
    end
end

-- Le modèle 3D porte la tenue : objets choisis, sinon portés (l'arme à
-- distance n'est pas montrée, elle prendrait la place de l'arme).
local function DrawModel(frame, current)
    local model = frame.model
    if not model then
        return
    end
    local outfit, key = {}, {}
    for slot in pairs(frame.slots) do
        if frame.items[slot] and slot ~= "RANGED" then
            local chosen = current.selection and current.selection[slot]
            local worn = current.sheet.worn[slot]
            outfit[#outfit + 1] = { slot = slot, link = chosen and ("item:" .. chosen.itemId) or worn.link }
        end
    end
    table.sort(outfit, function(a, b) return a.slot < b.slot end)
    for _, piece in ipairs(outfit) do
        key[#key + 1] = piece.slot .. "=" .. piece.link
    end
    key = table.concat(key, ",")
    if frame.outfit == key then
        return
    end
    frame.outfit = key
    model:SetUnit("player")
    model:Undress()
    for _, piece in ipairs(outfit) do
        pcall(model.TryOn, model, piece.link, HANDS[piece.slot])
    end
    model.outfit = outfit
    -- Le cadrage, tout de suite et une fois le modèle chargé (le jeu le remet en pied).
    frame.Zoom()
    C_Timer.After(0.2, frame.Zoom)
end

local function Notice(state)
    if state == "missing" then
        return T("Ces prix n'ont pas la table des équipements : mettez Forever Auction à jour.",
            "These prices have no equipment table: update Forever Auction.",
            "Diese Preise haben keine Ausrüstungstabelle: Aktualisieren Sie Forever Auction.",
            "Estos precios no tienen la tabla de equipo: actualiza Forever Auction.",
            "Estes preços não têm a tabela de equipamentos: atualize o Forever Auction.",
            "Questi prezzi non hanno la tabella dell'equipaggiamento: aggiorna Forever Auction.")
    elseif state == "decoding" or state == "computing" then
        return T("Calcul...", "Computing...", "Berechnung...", "Calculando...", "Calculando...", "Calcolo...")
    elseif state == "noclass" then
        return T("Classe du personnage inconnue.", "Unknown character class.", "Unbekannte Charakterklasse.",
            "Clase del personaje desconocida.", "Classe do personagem desconhecida.", "Classe del personaggio sconosciuta.")
    end
    return ""
end

local function BudgetText(budget)
    if not budget then
        return T("Budget", "Budget", "Budget", "Presupuesto", "Orçamento", "Budget")
    end
    return ns.Money(budget)
end

local function ProfileMenu(frame, current)
    local entries = {}
    for _, id in ipairs(Outfit.Profiles()) do
        entries[#entries + 1] = {
            icon = id == current.profile and "radio_on" or "radio_off", iconColor = Kit.GOLD,
            text = Outfit.Name(id), onClick = function() Outfit.Select(id) end,
            actions = not Outfit.IsBuiltIn(id) and { { icon = "trash", color = Kit.DIM,
                tip = T("Supprimer ce profil", "Delete this profile", "Dieses Profil löschen", "Eliminar este perfil",
                    "Excluir este perfil", "Elimina questo profilo"),
                onClick = function() frame.AskDelete(id) end } } or nil,
        }
    end
    entries[#entries + 1] = {
        icon = "plus", iconColor = Kit.GOLD,
        text = T("Nouveau...", "New...", "Neu...", "Nuevo...", "Novo...", "Nuovo..."),
        onClick = function()
            frame.prompt:Open(T("Nouveau profil : il part du profil affiché.", "New profile: it starts from the profile shown.",
                "Neues Profil: Es übernimmt das angezeigte Profil.", "Nuevo perfil: parte del perfil mostrado.",
                "Novo perfil: ele parte do perfil exibido.", "Nuovo profilo: parte dal profilo mostrato."),
                Outfit.NextName(), function(name) Outfit.New(name, Outfit.Current().items) end)
        end,
    }
    return entries
end

local function BudgetMenu(frame, current)
    local entries = { {
        icon = current.budget == nil and "radio_on" or "radio_off", iconColor = Kit.GOLD,
        text = T("Sans limite", "No limit", "Ohne Limit", "Sin límite", "Sem limite", "Senza limite"),
        onClick = function() Outfit.SetBudget(nil) end,
    } }
    for _, copper in ipairs(BUDGETS) do
        entries[#entries + 1] = { icon = current.budget == copper and "radio_on" or "radio_off", iconColor = Kit.GOLD,
            text = ns.Money(copper), onClick = function() Outfit.SetBudget(copper) end }
    end
    entries[#entries + 1] = {
        icon = "plus", iconColor = Kit.GOLD,
        text = T("Autre montant...", "Other amount...", "Anderer Betrag...", "Otro importe...", "Outro valor...",
            "Altro importo..."),
        onClick = function()
            frame.prompt:Open(T("Budget en pièces d'or", "Budget in gold", "Budget in Gold", "Presupuesto en oro",
                "Orçamento em ouro", "Budget in oro"), tostring(floor((current.budget or 0) / 10000)),
                function(text) Outfit.SetBudget((tonumber(text) or 0) * 10000) end, true)
        end,
    }
    return entries
end

-- La zone des améliorations : ce que la tenue change (une stat par ligne,
-- gains en vert puis pertes en rouge), puis les objets à acheter, dans
-- l'ordre de la poupée (clic : ses choix). Sans changement, une phrase.
local ORDER = {}
for _, slots in ipairs({ LEFT_SLOTS, RIGHT_SLOTS, WEAPON_SLOTS }) do
    for _, slot in ipairs(slots) do
        ORDER[#ORDER + 1] = slot
    end
end

local function DrawUpgrades(frame, current)
    local upgrades, rows, note = frame.upgrades, {}, ""
    if current.state == "ready" then
        local chosen = {}
        for slot, upgrade in pairs(current.selection) do
            chosen[slot] = upgrade.gear
        end
        local gains = next(chosen) and ns.GearPlan.PlanGains(current.sheet, chosen) or {}
        if next(gains) then
            rows[#rows + 1] = { text = ns.GREY .. T("Ce que la tenue change", "What the outfit changes",
                "Was die Ausrüstung ändert", "Lo que cambia el equipo", "O que o equipamento muda",
                "Cosa cambia l'equipaggiamento") .. "|r" }
            for _, stat in ipairs(SortedStats(gains)) do
                local up = gains[stat] > 0
                rows[#rows + 1] = { indent = 1, icon = up and "up" or "minus", iconColor = up and Kit.GREEN or Kit.RED,
                    text = ns.StatLabel(stat), amount = (up and ns.GREEN or ns.RED) .. Number(gains[stat]) .. "|r" }
            end
            rows[#rows + 1] = { text = ns.GREY .. T("À acheter", "To buy", "Zu kaufen", "Para comprar", "Para comprar",
                "Da comprare") .. "|r" }
            for _, slot in ipairs(ORDER) do
                local option = current.selection[slot]
                if option then
                    local item = option.itemId
                    local info = ns.PriceOf(item)
                    rows[#rows + 1] = {
                        indent = 1, item = item, text = ns.ItemLabel(item),
                        amount = (info and not info.inGame) and (ns.GREY .. ns.Money(option.price) .. "|r")
                            or ns.Money(option.price),
                        tooltip = function(tooltip) UpgradeLines(tooltip, option) end,
                        -- À l'hôtel, un clic cherche l'objet (comme la vue Liste ; demandé le
                        -- 21 décembre 2026) ; ailleurs, il ouvre les choix de l'emplacement, que
                        -- la case de la poupée ouvre aussi.
                        onClick = function()
                            if frame.context.search then
                                frame.context.search(item)
                            else
                                frame.OpenChoices(slot)
                            end
                        end,
                    }
                end
            end
        elseif #current.report.slots == 0 then
            note = ns.GREY .. T("Rien de mieux en vente pour vous en ce moment.",
                "Nothing better on sale for you right now.", "Derzeit nichts Besseres für Sie im Angebot.",
                "Nada mejor a la venta para ti ahora.", "Nada melhor à venda para você agora.",
                "Niente di meglio in vendita per te ora.") .. "|r"
        else
            note = ns.GREY .. T("Cliquez un emplacement marqué « + » pour choisir, ou prenez un profil.",
                "Click a slot marked \"+\" to choose, or pick a profile.",
                "Klicken Sie auf ein mit \"+\" markiertes Feld oder wählen Sie ein Profil.",
                "Haz clic en una ranura marcada «+» para elegir, o elige un perfil.",
                "Clique num espaço marcado \"+\" para escolher, ou escolha um perfil.",
                "Clicca uno slot segnato «+» per scegliere, o scegli un profilo.") .. "|r"
        end
    end
    upgrades.list:Set(rows)
    upgrades.note:SetText(note)
end

local function Draw(frame, context)
    local current = Outfit.Current()
    frame.current = current
    frame.options = {}
    for _, s in ipairs(current.report and current.report.slots or {}) do
        frame.options[s.slot] = s.options
    end

    frame.profile.text:SetText(Outfit.Name(current.profile or Outfit.Selected()))
    frame.profile:SetScript("OnClick", function(button) frame.menu:Toggle(button, ProfileMenu(frame, current)) end)
    -- La spécialisation pèse les stats de son rôle ; même menu que l'onglet Donjon / Raid.
    local classId = current.sheet and current.sheet.classId
    frame.role.text:SetText(Kit.SpecLabel(classId))
    frame.role:SetScript("OnClick", function(button) frame.menu:Toggle(button, Kit.SpecMenu(classId)) end)
    frame.budget.text:SetText(BudgetText(current.budget))
    frame.budget:SetScript("OnClick", function(button) frame.menu:Toggle(button, BudgetMenu(frame, current)) end)
    if current.profile == Outfit.MODIFIED then
        Kit.SetAction(frame.save, { icon = "save", color = Kit.GOLD,
            tip = T("Sauvegarder ce profil", "Save this profile", "Dieses Profil speichern", "Guardar este perfil",
                "Salvar este perfil", "Salva questo profilo"),
            onClick = function()
                frame.prompt:Open(T("Sauvegarder le profil sous ce nom", "Save the profile under this name",
                    "Profil unter diesem Namen speichern", "Guardar el perfil con este nombre",
                    "Salvar o perfil com este nome", "Salva il profilo con questo nome"), Outfit.NextName(),
                    function(name) Outfit.SaveModified(name) end)
            end })
    else
        frame.save:Hide()
    end
    if current.profile and not Outfit.IsBuiltIn(current.profile) then
        Kit.SetAction(frame.delete, { icon = "trash", color = Kit.DIM,
            tip = T("Supprimer ce profil", "Delete this profile", "Dieses Profil löschen", "Eliminar este perfil",
                "Excluir este perfil", "Elimina questo profilo"),
            onClick = function() frame.AskDelete(current.profile) end })
    else
        frame.delete:Hide()
    end
    frame.AskDelete = function(id)
        frame.prompt:Open(format(T("Supprimer « %s » ?", "Delete \"%s\"?", "\"%s\" löschen?", "¿Eliminar «%s»?",
            "Excluir \"%s\"?", "Eliminare «%s»?"), Outfit.Name(id)), nil, function() Outfit.Delete(id) end)
    end

    for _, button in pairs(frame.slots) do
        DrawSlot(frame, button, current)
    end
    if current.sheet and current.sheet.worn then
        DrawModel(frame, current)
    end
    frame.notice:SetText(Notice(current.state))

    DrawUpgrades(frame, current)
    if frame.choices:IsShown() then
        frame.DrawChoices()
    end
end

-- Pied du volet : nombre d'objets, total (rouge au-delà du budget), et
-- « Ajouter à ma liste ».
local function Footer()
    local current = Outfit.Current()
    if current.state ~= "ready" then
        return nil
    end
    local count = 0
    for _ in pairs(current.selection) do
        count = count + 1
    end
    local parts = {}
    if count > 0 then
        local total = ns.Money(current.total)
        if current.budget then
            total = (current.total > current.budget and ns.RED or "") .. total .. "|r" .. ns.GREY .. " / "
                .. ns.Money(current.budget) .. "|r"
        end
        parts[#parts + 1] = format(T("%d objet(s) · %s", "%d item(s) · %s", "%d Gegenstand/-stände · %s",
            "%d objeto(s) · %s", "%d item(ns) · %s", "%d oggetto/i · %s"), count, total)
    end
    if current.missing > 0 then
        parts[#parts + 1] = ns.RED .. format(T("%d plus en vente", "%d no longer on sale", "%d nicht mehr im Angebot",
            "%d ya no a la venta", "%d não mais à venda", "%d non più in vendita"), current.missing) .. "|r"
    end
    local actions = count > 0 and { { icon = "add",
        tip = T("Ajouter à ma liste", "Add to my list", "Zu meiner Liste", "Añadir a mi lista",
            "Adicionar à minha lista", "Aggiungi alla mia lista"),
        onClick = Outfit.AddToList } } or {}
    return #parts > 0 and table.concat(parts, "  ") or nil, actions
end

ns.Views.gear = {
    icon = "gear",
    Title = function()
        return T("Équipement", "Gear", "Ausrüstung", "Equipo", "Equipamento", "Equipaggiamento")
    end,
    events = { "GEAR_CHANGED", "PLAN_CHANGED", "PRICES_CHANGED" },
    Build = Build,
    Draw = Draw,
    Footer = Footer,
}
