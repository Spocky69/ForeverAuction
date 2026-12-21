-- Forever Auction : la spécialisation du personnage et le rôle qu'elle donne
-- (tank, mêlée, distance, sorts, soins), pour l'équipement (poids des
-- stats du rôle, data/Rules.lua) et les listes de donjon et de raid.
--
-- Chaque classe a ses spécialisations, sous leur nom du jeu (chasseur :
-- Maîtrise des bêtes, Précision, Survie) ; le druide farouche en a deux,
-- tank et DPS. Chacune donne un rôle : les trois du chasseur la distance.
--
-- La spécialisation est l'arbre de talents où le personnage a mis le plus de
-- points : lu dans les talents du jeu (C_ClassTalents et C_Traits, comme
-- l'addon NaowhForever), sinon dans les onglets de talents. Sans point (avant
-- le niveau 10), pas de spécialisation : l'équipement garde les poids de la
-- classe, faits pour la montée en niveau, comme l'app.
--
-- Le joueur peut choisir une autre spécialisation que celle de ses talents
-- (un druide farouche qui tank) : ce choix est gardé pour la spécialisation
-- des talents, dans ForeverAuctionCharDB.specs = { [arbre, 0 sans] = clé }.
-- Émet ROLE_CHANGED quand le choix change (les améliorations sont à refaire).
local _, ns = ...

local T = ns.T

local Spec = {}
ns.Spec = Spec

-- Nom d'un rôle.
function Spec.Name(role)
    if role == "tank" then
        return T("Tank", "Tank", "Tank", "Tanque", "Tanque", "Tank")
    elseif role == "melee" then
        return T("Mêlée", "Melee", "Nahkampf", "Cuerpo a cuerpo", "Corpo a corpo", "Mischia")
    elseif role == "ranged" then
        return T("Distance", "Ranged", "Fernkampf", "A distancia", "À distância", "Distanza")
    elseif role == "caster" then
        return T("Sorts", "Caster", "Zauber", "Hechizos", "Feitiços", "Incantatore")
    end
    return T("Soins", "Healer", "Heiler", "Sanador", "Curandeiro", "Guaritore")
end

-- Sans talent ni choix : les stats de la classe, faites pour la montée en niveau.
function Spec.LevelingName()
    return T("Montée", "Leveling", "Leveln", "Subida", "Evolução", "Livellamento")
end

-- Noms des spécialisations, comme dans le jeu (français, anglais, allemand,
-- espagnol, portugais, italien).
local NAMES = {
    arms = { "Armes", "Arms", "Waffen", "Armas", "Armas", "Armi" },
    fury = { "Fureur", "Fury", "Furor", "Furia", "Fúria", "Furia" },
    protection = { "Protection", "Protection", "Schutz", "Protección", "Proteção", "Protezione" },
    holy = { "Sacré", "Holy", "Heilig", "Sagrado", "Sagrado", "Sacro" },
    retribution = { "Vindicte", "Retribution", "Vergeltung", "Reprensión", "Retribuição", "Castigo" },
    beastMastery = { "Maîtrise des bêtes", "Beast Mastery", "Tierherrschaft", "Dominio de bestias",
        "Domínio das Feras", "Affinità animale" },
    marksmanship = { "Précision", "Marksmanship", "Treffsicherheit", "Puntería", "Precisão", "Precisione" },
    survival = { "Survie", "Survival", "Überleben", "Supervivencia", "Sobrevivência", "Sopravvivenza" },
    assassination = { "Assassinat", "Assassination", "Meucheln", "Asesinato", "Assassinato", "Assassinio" },
    combat = { "Combat", "Combat", "Kampf", "Combate", "Combate", "Combattimento" },
    subtlety = { "Finesse", "Subtlety", "Täuschung", "Sutileza", "Subterfúgio", "Scaltrezza" },
    discipline = { "Discipline", "Discipline", "Disziplin", "Disciplina", "Disciplina", "Disciplina" },
    shadow = { "Ombre", "Shadow", "Schatten", "Sombra", "Sombra", "Ombra" },
    elemental = { "Élémentaire", "Elemental", "Elementar", "Elemental", "Elemental", "Elementale" },
    enhancement = { "Amélioration", "Enhancement", "Verstärkung", "Mejora", "Aperfeiçoamento", "Potenziamento" },
    restoration = { "Restauration", "Restoration", "Wiederherstellung", "Restauración", "Restauração",
        "Rigenerazione" },
    arcane = { "Arcanes", "Arcane", "Arkan", "Arcano", "Arcano", "Arcano" },
    fire = { "Feu", "Fire", "Feuer", "Fuego", "Fogo", "Fuoco" },
    frost = { "Givre", "Frost", "Frost", "Escarcha", "Gelo", "Gelo" },
    affliction = { "Affliction", "Affliction", "Gebrechen", "Aflicción", "Suplício", "Afflizione" },
    demonology = { "Démonologie", "Demonology", "Dämonologie", "Demonología", "Demonologia", "Demonologia" },
    destruction = { "Destruction", "Destruction", "Zerstörung", "Destrucción", "Destruição", "Distruzione" },
    balance = { "Équilibre", "Balance", "Gleichgewicht", "Equilibrio", "Equilíbrio", "Equilibrio" },
    feralDps = { "Farouche (DPS)", "Feral (DPS)", "Wilder Kampf (DPS)", "Feral (DPS)", "Feral (DPS)",
        "Ferino (DPS)" },
    feralTank = { "Farouche (tank)", "Feral (tank)", "Wilder Kampf (Tank)", "Feral (tanque)", "Feral (tanque)",
        "Ferino (tank)" },
}

-- Spécialisations de chaque classe, dans l'ordre des arbres de talents :
-- { arbre, rôle, clé du nom }. La première d'un arbre est celle de ses
-- talents (le druide farouche en DPS d'office).
local CLASSES = {
    [1] = { { 1, "melee", "arms" }, { 2, "melee", "fury" }, { 3, "tank", "protection" } },
    [2] = { { 1, "healer", "holy" }, { 2, "tank", "protection" }, { 3, "melee", "retribution" } },
    [3] = { { 1, "ranged", "beastMastery" }, { 2, "ranged", "marksmanship" }, { 3, "ranged", "survival" } },
    [4] = { { 1, "melee", "assassination" }, { 2, "melee", "combat" }, { 3, "melee", "subtlety" } },
    [5] = { { 1, "healer", "discipline" }, { 2, "healer", "holy" }, { 3, "caster", "shadow" } },
    [7] = { { 1, "caster", "elemental" }, { 2, "melee", "enhancement" }, { 3, "healer", "restoration" } },
    [8] = { { 1, "caster", "arcane" }, { 2, "caster", "fire" }, { 3, "caster", "frost" } },
    [9] = { { 1, "caster", "affliction" }, { 2, "caster", "demonology" }, { 3, "caster", "destruction" } },
    [11] = { { 1, "caster", "balance" }, { 2, "melee", "feralDps" }, { 2, "tank", "feralTank" },
        { 3, "healer", "restoration" } },
}

local index, read = nil, false   -- spécialisation lue, jusqu'au prochain changement

-- Arbre de talents qui a le plus de points (au moins un) ; nil sinon.
local function Most(spent)
    local best, most = nil, 0
    for i = 1, 3 do
        if (spent[i] or 0) > most then
            best, most = i, spent[i]
        end
    end
    return best
end

-- Talents du jeu : les groupes de l'arbre de la classe, dans l'ordre des spécialisations.
local function FromTraits()
    if not (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo
        and C_Traits.GetGroupDisplayInfoByTreeID and C_Traits.GetGroupCurrencyInfo) then
        return nil
    end
    local configID = C_ClassTalents.GetActiveConfigID()
    local config = configID and C_Traits.GetConfigInfo(configID)
    local treeID = config and config.treeIDs and config.treeIDs[1]
    local groups = treeID and C_Traits.GetGroupDisplayInfoByTreeID(treeID)
    if not groups or #groups == 0 then
        return nil
    end
    local ids, position = {}, {}
    for i, group in ipairs(groups) do
        ids[i], position[group.groupID] = group.groupID, i
    end
    local spent = {}
    for _, info in ipairs(C_Traits.GetGroupCurrencyInfo(configID, ids) or {}) do
        local currency = info.currencyInfos and info.currencyInfos[1]
        local i = position[info.traitNodeGroupID]
        if i then
            spent[i] = currency and currency.spent or 0
        end
    end
    return Most(spent)
end

-- Onglets de talents : points dépensés en 3e valeur (Classic) ou en 5e.
local function FromTabs()
    if not (GetNumTalentTabs and GetTalentTabInfo) then
        return nil
    end
    local spent = {}
    for i = 1, math.min(3, GetNumTalentTabs() or 0) do
        local values = { GetTalentTabInfo(i) }
        spent[i] = type(values[3]) == "number" and values[3] or type(values[5]) == "number" and values[5] or 0
    end
    return Most(spent)
end

-- Arbre de la spécialisation des talents (1 à 3), nil sans talent.
function Spec.Index()
    if not read then
        local ok, found = pcall(FromTraits)
        index = ok and found or nil
        if not index then
            ok, found = pcall(FromTabs)
            index = ok and found or nil
        end
        read = true
    end
    return index
end

-- Choix gardés : ForeverAuctionCharDB.specs. Les rôles choisis avant la
-- 0.10.10 (ForeverAuctionCharDB.roles, et celui de l'onglet Donjon / Raid
-- avant la 0.10.2) y sont repris : un rôle désigne la spécialisation de ce rôle.
local function Saved()
    ForeverAuctionCharDB = ForeverAuctionCharDB or {}
    local db = ForeverAuctionCharDB
    if not db.specs then
        db.specs = {}
        for tree, role in pairs(db.roles or {}) do
            db.specs[tree] = role
        end
        db.roles = nil
        if db.prep and db.prep.role then
            if db.specs[0] == nil then
                db.specs[0] = db.prep.role
            end
            db.prep.role = nil
        end
    end
    return db.specs
end

local function PlayerClass()
    return select(3, UnitClass("player"))
end

-- Spécialisations de la classe : { { key, tree, role, name } } dans l'ordre du jeu.
function Spec.List(classId)
    local out = {}
    for _, entry in ipairs(CLASSES[classId] or {}) do
        out[#out + 1] = { tree = entry[1], role = entry[2], key = entry[3], name = T(unpack(NAMES[entry[3]])) }
    end
    return out
end

local function Find(classId, test)
    for _, spec in ipairs(Spec.List(classId)) do
        if test(spec) then
            return spec
        end
    end
end

-- Spécialisation des talents (sans choix du joueur), nil sans talent.
function Spec.Default(classId)
    local tree = Spec.Index()
    return tree and Find(classId or PlayerClass(), function(spec) return spec.tree == tree end)
end

-- Spécialisation choisie pour celle des talents, nil sans choix. Un rôle
-- gardé par une version plus ancienne désigne la spécialisation de ce rôle,
-- celle des talents d'abord.
local function Chosen(classId)
    local tree = Spec.Index()
    local value = Saved()[tree or 0]
    if not value then
        return nil
    end
    return Find(classId, function(spec) return spec.key == value end)
        or Find(classId, function(spec) return spec.role == value and spec.tree == tree end)
        or Find(classId, function(spec) return spec.role == value end)
end

-- Spécialisation du personnage : celle choisie, sinon celle des talents ;
-- nil sans talent ni choix (montée en niveau).
function Spec.Current(classId)
    classId = classId or PlayerClass()
    return Chosen(classId) or Spec.Default(classId)
end

-- Rôle du personnage, nil sans spécialisation (montée en niveau).
function Spec.Role(classId)
    local spec = Spec.Current(classId)
    return spec and spec.role
end

-- Choisit la spécialisation [key] (nil : aucune, les stats de la classe) ;
-- celle des talents efface le choix.
function Spec.Choose(key)
    local default = Spec.Default(PlayerClass())
    if default and key == default.key then
        key = nil
    end
    Saved()[Spec.Index() or 0] = key
    ns.Emit("ROLE_CHANGED")
end

-- Ce que le jeu dit des talents, pour /fah sonde.
function Spec.Probe()
    local out = {
        traits = (C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits) and true or false,
        tabs = (GetNumTalentTabs and GetTalentTabInfo) and true or false,
        specialization = GetSpecialization and true or false,
    }
    local ok, found = pcall(FromTraits)
    out.fromTraits = ok and found or (not ok and tostring(found)) or nil
    ok, found = pcall(FromTabs)
    out.fromTabs = ok and found or (not ok and tostring(found)) or nil
    if GetSpecialization then
        local okSpec, value = pcall(GetSpecialization)
        out.getSpecialization = okSpec and value or nil
    end
    local spec = Spec.Current()
    out.index, out.role, out.spec = Spec.Index(), Spec.Role(), spec and spec.key
    return out
end

local function CurrentKey()
    local spec = Spec.Current()
    return spec and spec.key
end

-- Talents changés : relus, et la spécialisation annoncée si elle change.
local function Changed()
    local before = CurrentKey()
    read = false
    if CurrentKey() ~= before then
        ns.Emit("ROLE_CHANGED")
    end
end

for _, event in ipairs({ "TRAIT_CONFIG_UPDATED", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE",
    "CHARACTER_POINTS_CHANGED", "PLAYER_LEVEL_UP" }) do
    -- Un événement que ce client ne connaît pas est ignoré.
    pcall(ns.On, event, Changed)
end
ns.On("PLAYER_LOGIN", function() read = false end)
