-- Forever Auction : la fenêtre des métiers. Elle ouvre d'office celle de
-- l'addon sur l'onglet Métiers ; l'oreille ou /fah metiers la ferme.
--
-- Ouverte, elle apporte à la vue Métiers son métier et sa recette choisie :
-- une recette cliquée dans l'une est choisie dans l'autre. À chaque ouverture
-- et chaque mise à jour de la liste des recettes, le métier est noté
-- (model/Crafting.lua).
-- Seul fichier, avec model/Crafting.lua, qui touche à ProfessionsFrame : il
-- suit la recette choisie sans rien modifier.
local _, ns = ...

local selected   -- recette choisie dans la fenêtre des métiers
local wanted     -- recette cliquée dans l'addon, tant que le jeu ne l'a pas choisie
local request    -- { recipe, line, how, at } : pour le relevé de diagnostic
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

-- La liste du jeu ne montre pas [recipe] : un filtre ou la recherche la cache.
local function IsHidden(recipe)
    local api = C_TradeSkillUI
    for _, id in ipairs(api.GetFilteredRecipeIDs and api.GetFilteredRecipeIDs() or { recipe }) do
        if id == recipe then
            return false
        end
    end
    return true
end

-- Vide la recherche de la liste du jeu, puis remet ses filtres d'office si
-- [recipe] reste cachée (ce que fait la croix du bouton Filtrer).
local function Reveal(recipe)
    local api = C_TradeSkillUI
    local page = Frame().CraftingPage
    local list = page and page.RecipeList
    if api.SetRecipeItemNameFilter then
        if list and list.SearchBox then
            list.SearchBox:SetText("")
        end
        api.SetRecipeItemNameFilter("")
        if api.SetRecipeItemLevelFilter then
            api.SetRecipeItemLevelFilter(0, 0)
        end
    end
    if IsHidden(recipe) and Professions and Professions.SetDefaultFilters then
        Professions.SetDefaultFilters(true)   -- vrai : sans changer de métier
        if list and list.FilterDropdown and list.FilterDropdown.ValidateResetState then
            list.FilterDropdown:ValidateResetState()
        end
    end
end

-- Dans WoW Forever, la fenêtre s'ouvre sur le métier lui-même, sans ligne de
-- compétence choisie (GetProfessionChildSkillLineID vaut 0). Blizzard prend
-- alors la demande d'ouvrir une recette pour celle d'un autre métier et la
-- garde jusqu'à la prochaine TRADE_SKILL_LIST_UPDATE, parfois une minute plus
-- tard. Un filtre basculé puis remis aussitôt la fait envoyer à l'image
-- suivante, sans rien changer à la liste (l'événement est unique par image, et
-- les recettes apprises ne dépendent pas de ce filtre) : c'est le code de
-- Blizzard qui choisit la recette, et sa ligne de compétence avec.
local function UpdateList()
    local api = C_TradeSkillUI
    if api.GetShowUnlearned and api.SetShowUnlearned then
        local shown = api.GetShowUnlearned()
        api.SetShowUnlearned(not shown)
        api.SetShowUnlearned(shown)
    end
end

-- Choisit la ligne de compétence de [recipe] : la demande suivante est servie
-- tout de suite. En second recours seulement : la fenêtre de Blizzard, qui ne
-- l'a pas choisie elle-même, peut ensuite tarder à rafraîchir sa liste.
local function SetLine(recipe)
    local api = C_TradeSkillUI
    if not (api.GetProfessionChildSkillLineID and api.SetProfessionChildSkillLineID and api.GetProfessionInfoByRecipeID)
        or api.GetProfessionChildSkillLineID() ~= 0 then
        return
    end
    local info = api.GetProfessionInfoByRecipeID(recipe)
    local line = info and info.parentProfessionID and info.professionID
    if line and line ~= 0 then
        api.SetProfessionChildSkillLineID(line)
    end
end

-- Choisit [recipe] dans la fenêtre des métiers. La vue la coche aussitôt,
-- sans attendre le jeu. Il la cherche dans sa liste affichée et ne fait rien,
-- sans le dire, quand elle n'y est pas : la liste la montre d'abord.
local function Choose(recipe)
    local api = C_TradeSkillUI
    if not api.OpenRecipe or (recipe == selected and not wanted) then
        return
    end
    wanted = recipe ~= selected and recipe or nil
    request = { recipe = recipe, how = "direct", at = GetTime and GetTime() or 0,
        line = api.GetProfessionChildSkillLineID and api.GetProfessionChildSkillLineID() }
    if IsHidden(recipe) then
        request.hidden = true
        Reveal(recipe)
    end
    api.OpenRecipe(recipe)
    if wanted ~= recipe then
        return
    end
    request.how = "update"
    UpdateList()
    C_Timer.After(0.3, function()
        if wanted == recipe then
            request.how = "line"
            SetLine(recipe)
            api.OpenRecipe(recipe)
        end
    end)
    -- Toujours rien : la vue revient à la recette que le jeu montre vraiment.
    C_Timer.After(1, function()
        if wanted == recipe then
            wanted = nil
            ns.Trace("recipe", { recipe = recipe, how = "none", line = request.line, hidden = request.hidden })
            ns.Dock:Refresh()
        end
    end)
end

-- Le jeu montre [recipe] dans sa fiche.
local function Shown(recipe)
    if recipe == selected then
        return ns.Dock:Refresh()   -- la même redessinée
    end
    -- Une autre recette cliquée dans la fenêtre du jeu (pas celle qu'il
    -- choisit en s'ouvrant) : l'onglet Métiers la montre.
    local other = selected and recipe and recipe ~= wanted
    if wanted and recipe == wanted then
        ns.Trace("recipe", { recipe = recipe, how = request.how, line = request.line, hidden = request.hidden,
            delay = GetTime and GetTime() - request.at or nil })
    end
    selected, wanted = recipe, nil
    if other then
        ns.Dock:Bring("craft")
    else
        ns.Dock:Refresh()
    end
end

local host = ns.Dock.Create("professions", {
    frame = Frame,
    home = "craft",
    shown = true,
    -- En unités de la fenêtre de l'addon : les onglets se placent après l'ouverture, le volet suit.
    gap = function(frame, panel)
        return TabsOverhang(frame) / (panel:GetEffectiveScale() or 1)
    end,
    context = {
        live = true,
        selected = function() return wanted or selected end,
        choose = Choose,
    },
})

-- Le panneau des métiers des versions 0.6 et 0.7 avait été fermé : le volet aussi.
local function Migrate()
    local old = ForeverAuctionDB and ForeverAuctionDB.crafting
    if old then
        if old.hidden then
            host:Settings().shown = false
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
        Shown(recipeInfo and recipeInfo.recipeID)
    end)
end

local function Open(retried)
    if not host:Attach() then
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
    host:Toggle()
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
    selected, wanted = nil, nil
    host:Detach()
end)
