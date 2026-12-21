-- Forever Auction : le volet à côté de la fenêtre des métiers, avec les vues
-- Métiers et Liste. Ouvert d'office, comme le panneau des métiers des
-- versions 0.6 et 0.7 qu'il remplace ; l'oreille ou /fah metiers le ferme.
--
-- La fenêtre apporte à la vue la recette choisie dans la fenêtre du jeu
-- (épinglée en tête) et le métier ouvert. À chaque ouverture et chaque mise
-- à jour de la liste des recettes, le métier est noté (model/Crafting.lua).
-- Seul fichier, avec model/Crafting.lua, qui touche à ProfessionsFrame : il
-- suit la recette choisie sans rien modifier.
local _, ns = ...

local selected   -- recette choisie dans la fenêtre des métiers
local hooked = false

local function Frame()
    return _G.ProfessionsFrame
end

-- Les onglets des métiers dépassent à droite de la fenêtre de Blizzard : le
-- volet se pose après eux. Largeur qui dépasse, en pixels d'écran.
local function TabsOverhang(frame)
    local right, scale = frame:GetRight(), frame:GetEffectiveScale()
    if not (right and scale) then
        return 0
    end
    local edge, widest = right * scale, 0
    local function Measure(tab)
        local tabRight = tab and tab:IsShown() and tab:GetRight()
        if tabRight then
            widest = math.max(widest, tabRight * tab:GetEffectiveScale() - edge)
        end
    end
    Measure(frame.ProfessionsOverviewTab)
    for _, tab in ipairs(frame.rightProfessionTabs or {}) do
        Measure(tab)
    end
    return widest
end

local dock = ns.Dock.Create("professions", {
    frame = Frame,
    views = { "craft", "list" },
    shown = true,
    -- En unités du volet : les onglets se placent après l'ouverture, le volet suit.
    gap = function(frame, panel)
        return TabsOverhang(frame) / (panel:GetEffectiveScale() or 1)
    end,
    context = {
        live = true,
        selected = function() return selected end,
    },
})

-- Le panneau des métiers des versions 0.6 et 0.7 avait été fermé : le volet aussi.
local function Migrate()
    local old = ForeverAuctionDB and ForeverAuctionDB.crafting
    if old then
        if old.hidden then
            dock:Settings().shown = false
        end
        ForeverAuctionDB.crafting = nil
    end
end

-- La recette choisie : suivie par la fiche de recette de la fenêtre.
local function HookSelection(frame)
    local form = frame.CraftingPage and frame.CraftingPage.SchematicForm
    if hooked or not (form and form.Init) then
        return
    end
    hooked = true
    hooksecurefunc(form, "Init", function(_, recipeInfo)
        selected = recipeInfo and recipeInfo.recipeID
        dock:Refresh()
    end)
end

local function Open(retried)
    if not dock:Attach() then
        if not retried then
            C_Timer.After(0, function() Open(true) end)
        end
        return
    end
    HookSelection(Frame())
end

-- Onglet du métier [name] à droite de la fenêtre des métiers (Forever), ou
-- nil : le menu du volet le pose sur la ligne de ce métier, pour que le clic
-- du joueur soit le sien (Kit.Menu), le jeu refusant qu'un addon ouvre un
-- métier lui-même.
function ns.ProfessionTab(name)
    local frame = Frame()
    local tabs = type(frame) == "table" and rawget(frame, "rightProfessionTabs")
    if type(tabs) ~= "table" then
        return nil
    end
    for _, tab in ipairs(tabs) do
        if type(tab) == "table" and tab.tooltipText == name and type(tab.IsShown) == "function" and tab:IsShown() then
            return tab
        end
    end
end

-- /fah metiers : ferme ou rouvre le volet.
function ns.ToggleCrafting()
    dock:Toggle()
end

local Record = ns.Once(ns.RecordProfession)

ns.On("PLAYER_LOGIN", Migrate)

-- Noms des métiers dans la langue du jeu, d'après les onglets de la fenêtre
-- ([numéro du métier] = nom) : les métiers notés dans une autre langue les
-- prennent (ns.RenameProfessions).
local function TabNames()
    local frame = Frame()
    local tabs = type(frame) == "table" and rawget(frame, "rightProfessionTabs")
    local names = {}
    for _, tab in ipairs(type(tabs) == "table" and tabs or {}) do
        local id, name = rawget(tab, "skillLine"), rawget(tab, "tooltipText")
        if type(id) == "number" and type(name) == "string" and name ~= "" then
            names[id] = name
        end
    end
    return names
end

ns.On("TRADE_SKILL_SHOW", function()
    ns.RecordProfession()
    Open(false)
    -- Les onglets se posent après l'ouverture.
    C_Timer.After(0, function()
        ns.RenameProfessions(TabNames())
    end)
end)

ns.On("TRADE_SKILL_LIST_UPDATE", Record)

ns.On("TRADE_SKILL_CLOSE", function()
    selected = nil
    dock:Detach()
end)
