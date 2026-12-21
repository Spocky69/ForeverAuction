-- Forever Auction : /fah sonde. Note dans ForeverAuctionDB.sonde ce que le
-- client de Forever expose et que les addons installés ne prouvent pas : les
-- stats que le jeu donne des objets portés, les boutons de la barre de titre
-- des fenêtres qui recevront un volet, les liens des objets à suffixe
-- aléatoire à l'hôtel, les composants des recettes apprises, la
-- spécialisation lue dans les talents.
--
-- Rien n'est envoyé nulle part : le jeu écrit la sonde dans le fichier des
-- SavedVariables au prochain /reload. Chaque appel complète la sonde avec
-- les fenêtres ouvertes à ce moment-là.
local _, ns = ...
local T = ns.T

local format = string.format

local WINDOWS = { "CharacterFrame", "AuctionHouseFrame", "ProfessionsFrame", "LFGParentFrame", "WorldMapFrame" }
-- Parties des fenêtres déjà repérées dans les addons installés.
local KEYS = { "CloseButton", "RightPaneToggleButton", "RightPaneHost", "LeftPaneHost", "ModeTabs",
    "MaximizeMinimizeFrame", "TitleContainer", "ProfessionsOverviewTab", "BorderFrame" }
local MAX_CHILDREN, MAX_LINKS, MAX_REPLICATE = 40, 12, 20000
local TITLE_BAR = 40    -- un enfant dont le haut est à moins de 40 px du haut : barre de titre

-- Copie lisible d'une valeur du jeu ; une valeur secrète (restrictions des
-- addons) n'est pas lue.
local function Copy(value, depth)
    if issecretvalue and issecretvalue(value) then
        return "secret"
    end
    local kind = type(value)
    if kind == "table" then
        if (depth or 0) >= 3 then
            return "table"
        end
        local out = {}
        for key, inner in pairs(value) do
            out[type(key) == "number" and key or tostring(key)] = Copy(inner, (depth or 0) + 1)
        end
        return out
    elseif kind == "function" or kind == "userdata" or kind == "thread" then
        return kind
    end
    return value
end

-- Appelle [fn] sans laisser une erreur arrêter la sonde.
local function Try(fn, ...)
    local results = { pcall(fn, ...) }
    if results[1] then
        table.remove(results, 1)
        return Copy(results)
    end
    return { erreur = tostring(results[2]) }
end

local function Describe(frame)
    local out = {}
    for _, method in ipairs({ "GetName", "GetObjectType", "IsShown", "GetWidth", "GetHeight", "GetScale",
        "GetFrameStrata", "GetLeft", "GetRight", "GetTop", "GetBottom" }) do
        if frame[method] then
            local ok, value = pcall(frame[method], frame)
            out[method:gsub("^Get", ""):gsub("^Is", "")] = ok and Copy(value) or "erreur"
        end
    end
    if frame.GetPoint then
        out.point = Try(frame.GetPoint, frame, 1)
    end
    return out
end

local function Window(name)
    local frame = _G[name]
    if type(frame) ~= "table" or not frame.GetObjectType then
        return nil
    end
    local info = Describe(frame)
    info.keys = {}
    for _, key in ipairs(KEYS) do
        local part = frame[key]
        if type(part) == "table" and part.GetObjectType then
            info.keys[key] = Describe(part)
        end
    end
    info.titleBar = {}
    local top = frame.GetTop and frame:GetTop()
    local ok, children = pcall(function() return { frame:GetChildren() } end)
    for _, child in ipairs(ok and children or {}) do
        if #info.titleBar >= MAX_CHILDREN then
            break
        end
        local childTop = child.GetTop and child:GetTop()
        if top and childTop and top - childTop < TITLE_BAR then
            local described = Describe(child)
            described.parentKey = child.GetParentKey and Copy(child:GetParentKey()) or nil
            info.titleBar[#info.titleBar + 1] = described
        end
    end
    return info
end

-- Équipement porté : lien, stats données par le jeu, informations de l'objet.
local function Gear()
    if not GetInventoryItemLink then
        return nil
    end
    local gear = {}
    for slot = 1, 19 do
        local link = GetInventoryItemLink("player", slot)
        if link then
            gear[slot] = {
                link = link,
                stats = C_Item.GetItemStats and Try(C_Item.GetItemStats, link)[1] or nil,
                instant = C_Item.GetItemInfoInstant and Try(C_Item.GetItemInfoInstant, link) or nil,
                info = Try(ns.ItemInfo, link),
            }
        end
    end
    return gear
end

local function SameStats(a, b)
    for key, value in pairs(a or {}) do
        if (b or {})[key] ~= value then
            return false
        end
    end
    for key in pairs(b or {}) do
        if (a or {})[key] == nil then
            return false
        end
    end
    return true
end

-- Objets d'équipement du dernier relevé complet dont le lien donne d'autres
-- stats que l'objet de base : le lien porte-t-il le suffixe ?
local function Suffixes()
    local count = C_AuctionHouse and C_AuctionHouse.GetNumReplicateItems and C_AuctionHouse.GetNumReplicateItems() or 0
    if count == 0 or not (C_AuctionHouse.GetReplicateItemLink and C_Item.GetItemStats) then
        return { replicate = count }
    end
    local out = { replicate = count, links = {} }
    for index = 0, math.min(count, MAX_REPLICATE) - 1 do
        if #out.links >= MAX_LINKS then
            break
        end
        local link = C_AuctionHouse.GetReplicateItemLink(index)
        local item = link and tonumber(link:match("item:(%d+)"))
        local equip = item and C_Item.GetItemInfoInstant and select(4, C_Item.GetItemInfoInstant(item))
        if equip and equip ~= "" and equip ~= "INVTYPE_NON_EQUIP_IGNORE" then
            local own, base = C_Item.GetItemStats(link), C_Item.GetItemStats("item:" .. item)
            if own and not SameStats(own, base) then
                out.links[#out.links + 1] = { link = link, stats = Copy(own), base = Copy(base) }
            end
        end
    end
    return out
end

-- Recettes apprises du métier ouvert, et combien ont leurs composants lisibles.
local function Recipes()
    local profession = ns.Profession and ns.Profession()
    if not (profession and C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs) then
        return nil
    end
    local learned, readable, sample = 0, 0, {}
    for _, recipe in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
        local info = C_TradeSkillUI.GetRecipeInfo(recipe)
        if info and info.learned then
            learned = learned + 1
            local parts = ns.RecipeParts(recipe)
            if parts and #parts.reagents > 0 then
                readable = readable + 1
                if #sample < 3 then
                    sample[#sample + 1] = Copy(parts)
                end
            end
        end
    end
    return profession.name, { level = profession.level, learned = learned, readable = readable, sample = sample }
end

-- Fenêtres ouvertes notées par cet appel, en clair.
local WINDOW_NAMES = {
    CharacterFrame = function() return T("personnage", "character", "Charakter", "personaje", "personagem", "personaggio") end,
    AuctionHouseFrame = function() return T("hôtel des ventes", "auction house", "Auktionshaus", "casa de subastas",
        "casa de leilões", "casa d'aste") end,
    ProfessionsFrame = function() return T("métiers", "professions", "Berufe", "profesiones", "profissões",
        "professioni") end,
    LFGParentFrame = function() return T("recherche de groupe", "group finder", "Gruppensuche", "buscador de grupo",
        "localizador de grupo", "cerca gruppo") end,
    WorldMapFrame = function() return T("carte", "map", "Karte", "mapa", "mapa", "mappa") end,
}

-- Métier ouvert et onglets de la fenêtre des métiers : le numéro de base,
-- celui de la partie du métier, et ce que porte chaque onglet (nom, skillLine)
-- et comment il réagit (le menu du volet le pose sur ses lignes, Kit.Menu).
local function ProfessionTabs()
    local out = { tabs = {} }
    local base = C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
    local child = C_TradeSkillUI.GetChildProfessionInfo and C_TradeSkillUI.GetChildProfessionInfo()
    out.baseID = type(base) == "table" and base.professionID or nil
    out.childID = type(child) == "table" and child.professionID or nil
    local tabs = rawget(_G.ProfessionsFrame, "rightProfessionTabs")
    for i, tab in ipairs(type(tabs) == "table" and tabs or {}) do
        local line = type(tab) == "table" and tab.skillLine
        local entry = { name = type(tab.tooltipText) == "string" and tab.tooltipText or nil,
            skillLine = type(line) == "number" and not (issecretvalue and issecretvalue(line)) and line or nil }
        -- Comment l'onglet réagit : au clic (OnClick, que Click() déclenche) ou à l'appui de la souris.
        local function Script(name)
            local ok, script = pcall(tab.GetScript, tab, name)
            return ok and script ~= nil or false
        end
        if type(tab.GetScript) == "function" then
            entry.onClick, entry.onMouseDown, entry.onMouseUp = Script("OnClick"), Script("OnMouseDown"),
                Script("OnMouseUp")
        end
        entry.type = Try(tab.GetObjectType, tab)
        entry.protected = Try(tab.IsProtected, tab)
        entry.shown = Try(tab.IsShown, tab)
        out.tabs[i] = entry
    end
    return out
end

-- Actions que le jeu a refusées à un addon (« Échec d'une action
-- d'interface ») : quel addon, quelle fonction.
for _, event in ipairs({ "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do
    pcall(ns.On, event, function(addon, func)
        ns.Trace("blocked", { event = event, addon = addon, func = func })
    end)
end

function ns.Probe()
    ForeverAuctionDB = ForeverAuctionDB or {}
    local probe = ForeverAuctionDB.sonde or { windows = {}, recipes = {} }
    ForeverAuctionDB.sonde = probe
    probe.runs = (probe.runs or 0) + 1
    probe.at = time()
    probe.build = GetBuildInfo and Copy({ GetBuildInfo() }) or nil
    probe.locale = GetLocale()
    probe.version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("ForeverAuction", "Version")
    probe.inCombat = InCombatLockdown and InCombatLockdown() or false
    probe.player = { class = UnitClass and Copy({ UnitClass("player") }) or nil,
        level = UnitLevel and UnitLevel("player") or nil }
    probe.neighbors = {}
    for _, addon in ipairs({ "NaowhForever_Market", "NaowhForever_BiS", "NaowhForever_DungeonJournal",
        "NaowhForever_Utilities", "Auctionator", "EllesmereUIBlizzardSkin" }) do
        probe.neighbors[addon] = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(addon) or false
    end
    -- Le personnage en 3D de la vue Équipement : ce que le modèle sait faire.
    local okModel, model = pcall(CreateFrame, "DressUpModel")
    probe.dressUpModel = okModel and type(model) == "table" and {
        portraitZoom = type(model.SetPortraitZoom) == "function",
        camDistance = type(model.SetCamDistanceScale) == "function",
        refreshCamera = type(model.RefreshCamera) == "function",
        facing = type(model.SetFacing) == "function",
        modelLoaded = type(model.HasScript) == "function" and model:HasScript("OnModelLoaded") or false,
    } or false
    -- Talents : quelle lecture trouve la spécialisation (model/Spec.lua).
    probe.talents = Copy(ns.Spec.Probe())
    probe.gear = Gear() or probe.gear
    local seen = {}
    for _, name in ipairs(WINDOWS) do
        local frame = _G[name]
        if type(frame) == "table" and frame.IsShown and frame:IsShown() then
            probe.windows[name] = Window(name)
            seen[#seen + 1] = WINDOW_NAMES[name]()
        end
    end
    if _G.AuctionHouseFrame and _G.AuctionHouseFrame:IsShown() then
        probe.suffixes = Suffixes()
    end
    if _G.ProfessionsFrame and _G.ProfessionsFrame:IsShown() then
        local name, recipes = Recipes()
        if name then
            probe.recipes[name] = recipes
        end
        probe.professionTabs = ProfessionTabs()
    end
    probe.trace = Copy(ForeverAuctionDB.trace)
    ns.Print(format(T("sonde notée (%s). Ouvrez une autre fenêtre et relancez /fah sonde ; le jeu l'écrit sur le disque au prochain /reload.",
        "probe recorded (%s). Open another window and run /fah probe again; the game writes it to disk on the next /reload.",
        "Sonde gespeichert (%s). Öffnen Sie ein anderes Fenster und rufen Sie /fah probe erneut auf; das Spiel schreibt sie beim nächsten /reload auf die Festplatte.",
        "sonda guardada (%s). Abre otra ventana y vuelve a usar /fah probe; el juego la escribe en el disco en el próximo /reload.",
        "sonda registrada (%s). Abra outra janela e use /fah probe de novo; o jogo a grava no disco no próximo /reload.",
        "sonda registrata (%s). Apri un'altra finestra e rilancia /fah probe; il gioco la scrive su disco al prossimo /reload."),
        #seen > 0 and table.concat(seen, ", ") or T("aucune fenêtre ouverte", "no window open", "kein Fenster geöffnet",
            "ninguna ventana abierta", "nenhuma janela aberta", "nessuna finestra aperta")))
end
