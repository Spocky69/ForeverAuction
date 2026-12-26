-- Banc d'essai des addons Forever Auction hors du jeu, en Lua 5.1 comme le jeu.
-- tool\lua_test.py le charge avant chaque fichier *_test.lua de ce dossier,
-- avec ADDON_ROOT = le dossier addon\.
--
-- Game.start() simule ce que les addons appellent dans le jeu, réduit au
-- nécessaire, et charge ForeverAuction comme le jeu : les fichiers de son toc,
-- dans l'ordre, avec le nom de l'addon et sa table privée.

-- ---------------------------------------------------------------------------
-- Tests

local tests = {}

function test(name, fn)
    tests[#tests + 1] = { name = name, fn = fn }
end

local function show(value)
    if type(value) == "string" then
        return string.format("%q", value)
    end
    return tostring(value)
end

local function fail(what, message)
    error((what and (what .. " : ") or "") .. message, 3)
end

function expectEqual(actual, expected, what)
    if actual ~= expected then
        fail(what, "attendu " .. show(expected) .. ", obtenu " .. show(actual))
    end
end

function expectContains(text, part, what)
    if type(text) ~= "string" or not text:find(part, 1, true) then
        fail(what, show(part) .. " absent de " .. show(text))
    end
end

function expectNotContains(text, part, what)
    if type(text) == "string" and text:find(part, 1, true) then
        fail(what, show(part) .. " présent dans " .. show(text))
    end
end

function RunTests()
    local results = {}
    for _, t in ipairs(tests) do
        local ok, err = xpcall(t.fn, debug.traceback)
        results[#results + 1] = { name = t.name, ok = ok, err = err }
    end
    return results
end

-- ---------------------------------------------------------------------------
-- Données de prix au format de Prix.lua

local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"

function Base36(n)
    if n == 0 then
        return "0"
    end
    local out = ""
    while n > 0 do
        local digit = n % 36
        out = DIGITS:sub(digit + 1, digit + 1) .. out
        n = (n - digit) / 36
    end
    return out
end

-- Chaîne d'un hôtel : { { id, min, quantité, min 24 h plus tôt, habituel }, ... }.
function EncodeItems(items)
    table.sort(items, function(a, b) return a[1] < b[1] end)
    local out, previous = {}, 0
    for _, item in ipairs(items) do
        local fields = { Base36(item[1] - previous), Base36(item[2]), Base36(item[3]),
            item[4] and Base36(item[4]) or "", item[5] and Base36(item[5]) or "" }
        while fields[#fields] == "" do
            fields[#fields] = nil
        end
        out[#out + 1] = table.concat(fields, ":")
        previous = item[1]
    end
    return table.concat(out, ",")
end

local function Signed36(n)
    return n < 0 and ("-" .. Base36(-n)) or Base36(n)
end

-- Table des équipements au format de Prix.lua (addonGearEntry du serveur) :
-- { [objet] = { type, classId, subclassId, itemLevel, requiredLevel, armor,
-- dps, stats = { STAT = valeur }, classes = { ... }, randomSuffix } }.
-- Renvoie la chaîne, les types et les stats.
function EncodeGear(items)
    local types, stats, seenType, seenStat = {}, {}, {}, {}
    local ids = {}
    for id, gear in pairs(items) do
        ids[#ids + 1] = id
        if not seenType[gear.type] then
            seenType[gear.type] = true
            types[#types + 1] = gear.type
        end
        for stat in pairs(gear.stats or {}) do
            if not seenStat[stat] then
                seenStat[stat] = true
                stats[#stats + 1] = stat
            end
        end
    end
    table.sort(ids)
    table.sort(types)
    table.sort(stats)
    local function Index(list, value)
        for i, v in ipairs(list) do
            if v == value then
                return i - 1
            end
        end
    end
    local out, previous = {}, 0
    for _, id in ipairs(ids) do
        local g = items[id]
        local pairsOut, classes = {}, {}
        local names = {}
        for stat in pairs(g.stats or {}) do
            names[#names + 1] = stat
        end
        table.sort(names)
        for _, stat in ipairs(names) do
            pairsOut[#pairsOut + 1] = Base36(Index(stats, stat)) .. "=" .. Signed36(g.stats[stat])
        end
        for _, class in ipairs(g.classes or {}) do
            classes[#classes + 1] = Base36(class)
        end
        local fields = { Base36(id - previous), Base36(Index(types, g.type)), Base36(g.classId), Base36(g.subclassId),
            g.itemLevel and Base36(g.itemLevel) or "", (g.requiredLevel or 0) > 0 and Base36(g.requiredLevel) or "",
            (g.armor or 0) > 0 and Base36(g.armor) or "", (g.dps or 0) > 0 and Base36(math.floor(g.dps * 10 + 0.5)) or "",
            table.concat(pairsOut, "."), table.concat(classes, "."), g.randomSuffix and "1" or "" }
        while fields[#fields] == "" do
            fields[#fields] = nil
        end
        out[#out + 1] = table.concat(fields, ":")
        previous = id
    end
    return table.concat(out, ","), types, stats
end

-- ---------------------------------------------------------------------------
-- Jeu simulé

Game = {}

-- Fichiers d'un addon, dans l'ordre de son toc.
local function tocFiles(addon)
    local files = {}
    for line in io.lines(ADDON_ROOT .. "/" .. addon .. "/" .. addon .. ".toc") do
        line = line:gsub("%s+$", "")
        if line ~= "" and not line:find("^#") then
            -- Le toc écrit les chemins à la Windows (data\Rules.lua) : « / » partout (tests sous Linux, GitHub).
            files[#files + 1] = (line:gsub("\\", "/"))
        end
    end
    return files
end
Game.tocFiles = tocFiles

local function loadAddon(addon, namespace)
    for _, file in ipairs(tocFiles(addon)) do
        local chunk, err = loadfile(ADDON_ROOT .. "/" .. addon .. "/" .. file)
        if not chunk then
            error(err, 0)
        end
        chunk(addon, namespace)
    end
end

-- Cadre du jeu : événements et scripts réels, toute autre méthode ne fait rien.
local newFrame

function newFrame(game)
    local frame = { events = {}, scripts = {}, points = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:SetScript(name, handler) self.scripts[name] = handler end
    function frame:SetText(text) self.text = text end
    -- Champ de saisie : le curseur, et ce qui arrive quand il entre.
    function frame:SetFocus()
        if game.focus ~= self then
            game.focus = self
            if self.scripts.OnEditFocusGained then
                self.scripts.OnEditFocusGained(self)
            end
        end
    end
    function frame:GetText() return self.text or "" end
    -- À peu près la petite police du jeu : 5 par signe de la ligne la plus longue.
    function frame:GetStringWidth()
        local widest = 0
        local text = self:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "xx")
        for line in text:gmatch("[^\n]+") do
            local _, signs = line:gsub("[^\128-\191]", "")
            widest = math.max(widest, signs * 5)
        end
        return widest
    end
    function frame:Enable() self.enabled = true end
    function frame:Disable() self.enabled = false end
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false end
    function frame:IsShown() return self.shown == true end
    function frame:CreateFontString() return newFrame(game) end
    function frame:CreateTexture() return newFrame(game) end
    function frame:SetEnabled(state) self.enabled = state end
    function frame:SetShown(state) self.shown = state and true or false end
    function frame:HookScript(name, handler) self.scripts[name] = handler end
    function frame:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function frame:ClearAllPoints() self.points = {} end
    function frame:EnableMouse(state) self.mouse = state end
    function frame:SetAlpha(alpha) self.alpha = alpha end
    function frame:GetAlpha() return rawget(self, "alpha") or 1 end
    function frame:GetNumPoints() return #self.points end
    function frame:GetPoint(i) return unpack(self.points[i]) end
    -- Fichier, découpe et masque d'une texture (pas « texture » : Kit y range la texture d'un bouton).
    function frame:SetTexture(file) self.file = file end
    function frame:SetTexCoord(...) self.texCoord = { ... } end
    function frame:SetMask(file) self.mask = file end
    -- Attributs (boutons sûrs : type, clickbutton).
    function frame:SetAttribute(key, value)
        local attributes = rawget(self, "attributes") or {}
        rawset(self, "attributes", attributes)
        attributes[key] = value
    end
    function frame:GetAttribute(key)
        local attributes = rawget(self, "attributes")
        return attributes and attributes[key]
    end
    function frame:SetFrameLevel(level) self.level = level end
    function frame:GetFrameLevel() return rawget(self, "level") or 1 end
    -- Case à cocher.
    function frame:SetChecked(state) self.checked = state and true or false end
    function frame:GetChecked() return rawget(self, "checked") or false end
    -- Parent (CreateFrame, SetParent).
    function frame:SetParent(parent) self.parentFrame = parent end
    function frame:GetParent() return rawget(self, "parentFrame") end
    game.frames[#game.frames + 1] = frame
    return setmetatable(frame, { __index = function() return function() end end })
end

local function newTooltip()
    local tip = { lines = {} }
    function tip:AddDoubleLine(left, right)
        self.lines[#self.lines + 1] = left .. " | " .. right
    end
    function tip:AddLine(text)
        self.lines[#self.lines + 1] = text
    end
    function tip:Show() self.shown = true end
    function tip:IsForbidden() return false end
    function tip:GetItem() return nil, nil end
    function tip:HasScript() return false end
    function tip:SetOwner(owner) self.owner = owner end
    function tip:GetOwner() return self.owner end
    function tip:SetItemByID(item) self.item = item end
    function tip:SetText(text) self.lines = { text } end
    function tip:SetInventoryItem(_, slot) self.inventorySlot = slot end
    function tip:Hide() self.shown = false end
    return tip
end

-- Démarre une partie, ForeverAuction chargé, avant la connexion.
-- options :
--   locale ("frFR"), region (3 = Europe), faction ("Alliance"), now (epoch),
--   charDB (ForeverAuctionCharDB enregistré), db (ForeverAuctionDB),
--   addons = { [nom] = table de prix | "MISSING" | "DISABLED" } : ce que
--   LoadAddOn trouve ; un addon absent de la liste est chargé depuis le disque,
--   sauf ceux de l'app Windows (ForeverAuction_Live1…), alors manquants.
-- game.ah décrit l'hôtel des ventes : replicate = { { objet, pile, prix d'achat de la pile } },
-- browse = lignes de navigation, commodity = { [objet] = { prix unitaire, quantité } },
-- items = { [objet] = { { prix d'achat, quantité }, ... } }.
function Game.start(options)
    options = options or {}
    local game = { chat = {}, loadRequests = {}, frames = {}, tooltipHooks = {}, timers = {},
        now = options.now or os.time(), ah = { replicate = {}, browse = {}, commodity = {}, items = {} },
        replicateCalls = 0, itemNames = {}, bags = {}, mail = {}, searches = {}, recipes = {}, itemData = {}, worn = {},
        secureActions = {}, spellOpens = {},
        profession = { professionName = "Alchimie", skillLevel = 60, maxSkillLevel = 150, skillModifier = 0 } }

    ForeverAuction = nil
    ForeverAuctionCharDB = options.charDB
    ForeverAuctionDB = options.db
    SLASH_FOREVERAUCTION1 = nil
    SlashCmdList = {}
    ADDON_DISABLED = "Désactivé"
    ADDON_MISSING = "Manquant"

    GetLocale = function() return options.locale or "frFR" end
    GetCurrentRegion = function() return options.region or 3 end
    UnitExists = function(unit) return unit == "npc" and game.npcPresent == true end
    -- Sous Forever, UnitName donne le prénom puis le nom de famille.
    UnitName = function() return options.name or "Halariel", options.surname or "Spocky" end
    UnitNameUnmodified = nil
    UnitGUID = function() return options.guid or "Player-1" end
    NUM_BAG_SLOTS = 4
    C_Container = {
        GetContainerNumSlots = function(bag) return #(game.bags[bag] or {}) end,
        GetContainerItemInfo = function(bag, slot)
            local row = game.bags[bag][slot]
            return row and { itemID = row[1], stackCount = row[2] } or nil
        end,
    }
    GetInboxNumItems = function() return #game.mail end
    GetInboxItem = function(index, attachment)
        local row = game.mail[index][attachment]
        if row then
            return "nom", row[1], nil, row[2]
        end
    end
    -- game.itemData[lien ou objet] = { equipLoc, classId, subclassId, itemLevel,
    -- requiredLevel, stats = { clé de GetItemStats = valeur } } : ce que le jeu
    -- sait d'un objet porté.
    C_Item = {
        GetItemID = function(location) return location and location.item end,
        GetItemIconByID = function() return 134400 end,
        GetItemInfo = function(item)
            -- game.sellPrices[objet] : ce que le marchand en donne (11e valeur).
            local sell = game.sellPrices and game.sellPrices[item]
            if sell then
                return game.itemNames[item] or "objet", item, 1, 1, 1, "", "", 20, "", 0, sell
            end
            local data = game.itemData[item]
            if data then
                return data.name or "objet", item, 2, data.itemLevel, data.requiredLevel
            end
            return game.itemNames[item]
        end,
        GetItemInfoInstant = function(item)
            local data = game.itemData[item]
            if data then
                return 1, "", "", data.equipLoc, 134400, data.classId, data.subclassId
            end
        end,
        GetItemStats = function(item)
            local data = game.itemData[item]
            if not data then
                return nil
            end
            local copy = {}
            for key, value in pairs(data.stats or {}) do
                copy[key] = value
            end
            return copy
        end,
    }
    -- Personnage : options.classId (1 guerrier), options.level (30) ;
    -- game.worn[emplacement du jeu] = lien de l'objet porté.
    UnitClass = function() return "Guerrier", "WARRIOR", options.classId or 1 end
    UnitLevel = function() return options.level or 30 end
    -- Talents : game.talents = { points des 3 arbres } (aucun d'office).
    GetNumTalentTabs = function() return 3 end
    GetTalentTabInfo = function(i) return "Arbre " .. i, 0, game.talents and game.talents[i] or 0, "" end
    GetInventoryItemLink = function(_, slot) return game.worn[slot] end
    GetInventoryItemID = function(_, slot)
        local link = game.worn[slot]
        return link and tonumber(link:match("item:(%d+)"))
    end
    GetInventorySlotInfo = function(name) return 0, "Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. name end
    -- Comme dans Forever : pas de GetItemInfo ni de GetCoinTextureString globaux.
    GetItemInfo, GetCoinTextureString, C_CurrencyInfo = nil, nil, nil
    AuctionHouseFrameDisplayMode = { Buy = "Buy" }
    -- game.recipes[recette] = { name, learned, difficulty (0 orange, 1 jaune, 2 vert, 3 gris),
    -- output, quantity, reagents = { { objet, quantité } } }
    C_TradeSkillUI = {
        GetRecipeSchematic = function(id)
            local recipe = game.recipes[id]
            if not recipe then
                return nil
            end
            local slots = {}
            for _, reagent in ipairs(recipe.reagents) do
                slots[#slots + 1] = { reagents = { { itemID = reagent[1] } }, quantityRequired = reagent[2], required = true }
            end
            return { reagentSlotSchematics = slots, outputItemID = recipe.output, quantityMin = recipe.quantity or 1,
                quantityMax = recipe.quantity or 1 }
        end,
        GetRecipeInfo = function(id)
            local recipe = game.recipes[id]
            return recipe and { recipeID = id, name = recipe.name, learned = recipe.learned ~= false,
                relativeDifficulty = recipe.difficulty or 0 }
        end,
        GetAllRecipeIDs = function()
            local ids = {}
            for id in pairs(game.recipes) do
                ids[#ids + 1] = id
            end
            table.sort(ids)
            return ids
        end,
        GetBaseProfessionInfo = function() return game.profession end,
        GetChildProfessionInfo = function() return game.childProfession end,
        IsTradeSkillLinked = function() return game.linked == true end,
        IsTradeSkillGuild = function() return false end,
        IsNPCCrafting = function() return false end,
        -- La liste du jeu : game.filtered[recette] = true la cache (un filtre),
        -- game.recipeSearch ne garde que les noms qui la contiennent.
        GetFilteredRecipeIDs = function()
            local ids = {}
            for _, id in ipairs(C_TradeSkillUI.GetAllRecipeIDs()) do
                if not game.filtered[id] and game.recipes[id].name:find(game.recipeSearch, 1, true) then
                    ids[#ids + 1] = id
                end
            end
            return ids
        end,
        SetRecipeItemNameFilter = function(text) game.recipeSearch = text or "" end,
        -- Comme WoW Forever : la fenêtre s'ouvre sans ligne de compétence
        -- (game.skillLine = 0) et garde la demande (game.pendingRecipe) jusqu'à
        -- la prochaine mise à jour de la liste ; ensuite, elle est servie tout
        -- de suite. La recette est choisie si la liste la montre, sinon rien ne change.
        OpenRecipe = function(id)
            game.openedRecipe = id
            game.openCalls = (game.openCalls or 0) + 1
            if game.skillLine == 0 then
                game.pendingRecipe = id
            else
                game:serveRecipe(id)
            end
        end,
        GetProfessionChildSkillLineID = function() return game.skillLine end,
        SetProfessionChildSkillLineID = function(line) game.skillLine = line end,
        GetProfessionInfoByRecipeID = function() return { professionID = 2550, parentProfessionID = 171 } end,
        GetShowUnlearned = function() return game.showUnlearned end,
        SetShowUnlearned = function(on)
            game.showUnlearned = on
            if not game.listQueued then
                game.listQueued = true
                C_Timer.After(0, function() game:updateRecipeList() end)
            end
        end,
        -- game.tradeSkills[numéro] = le métier que ce numéro ouvre (aucun d'office : le jeu refuse sans rien dire).
        OpenTradeSkill = function(id)
            game.openedTradeSkill = id
            if game.tradeSkills and game.tradeSkills[id] then
                game.profession = game.tradeSkills[id]
            end
        end,
        CanTradeSkillShowCraftingUI = function(spell) return game.craftingSpells[spell] == true end,
    }
    -- Métiers du livre des sorts (game:learnProfessions) : GetProfessions donne
    -- leurs places (premier, second, archéologie, pêche, cuisine, secourisme),
    -- avec des trous comme le jeu ; le sort de chacun dans le livre des sorts.
    game.professionSlots, game.professionBook, game.spellbook, game.craftingSpells = { n = 0 }, {}, {}, {}
    GetProfessions = function()
        return unpack(game.professionSlots, 1, game.professionSlots.n)
    end
    GetProfessionInfo = function(index)
        local p = game.professionBook[index]
        if p then
            return p.name, p.icon, p.rank or 1, p.max or 75, 1, p.offset, p.id, 0
        end
    end
    C_SpellBook = {
        GetSpellBookItemInfo = function(slot)
            local spell = game.spellbook[slot]
            return spell and { spellID = spell } or nil
        end,
    }
    InCombatLockdown = nil
    -- Le bouton « Métiers » du micro-menu du jeu (aucun d'office).
    ProfessionMicroButton = nil
    UnitFactionGroup = function(unit)
        if unit == "npc" then
            return game.npcFaction
        end
        return options.faction or "Alliance"
    end
    time = function() return game.now end
    strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
    tinsert = table.insert
    UISpecialFrames = {}
    BreakUpLargeNumbers = nil
    hooksecurefunc = function(target, name, hook)
        local original = target[name]
        target[name] = function(...)
            local results = { original(...) }
            hook(...)
            return unpack(results)
        end
    end

    DEFAULT_CHAT_FRAME = {
        AddMessage = function(_, message) game.chat[#game.chat + 1] = message end,
    }
    CreateFrame = function(_, name, parent, template)
        local frame = newFrame(game)
        frame.parentFrame = parent
        -- Un cadre nommé devient une variable globale, comme dans le jeu.
        if name then
            frame.GetName = function() return name end
            _G[name] = frame
        end
        -- Les cadres de Blizzard à bordure ont leur bouton de fermeture.
        if template and template:find("BasicFrameTemplate") then
            frame.CloseButton = newFrame(game)
        end
        -- Bouton sûr du jeu : son clic fait l'action de ses attributs (relevée
        -- dans game.secureActions) ; le sort d'un métier ouvre sa fenêtre
        -- (game.spellOpens[sort] = le métier) ; puis son PostClick.
        if template and template:find("SecureActionButtonTemplate") then
            frame.scripts.OnClick = function(self)
                local kind, spell = self:GetAttribute("type"), self:GetAttribute("spell")
                game.secureActions[#game.secureActions + 1] = { type = kind, spell = spell,
                    clickbutton = self:GetAttribute("clickbutton") }
                local opened = kind == "spell" and game.spellOpens[spell]
                if opened then
                    game.profession = opened
                    ProfessionsFrame.shown = true
                    game:fire("TRADE_SKILL_SHOW")
                end
                if self.scripts.PostClick then
                    self.scripts.PostClick(self)
                end
            end
        end
        return frame
    end
    AuctionHouseFrame = newFrame(game)
    AuctionHouseFrame.SearchBar = {
        SetSearchText = function(_, text) game.searchText = text end,
        StartSearch = function() game.searches[#game.searches + 1] = game.searchText end,
    }
    -- Écran d'achat des marchandises : game.offer = { item, quantity } tant
    -- qu'il est affiché (la quantité est limitée à game.onSale, s'il est
    -- donné) ; game.queries compte les recherches d'annonces, qu'il ne fait
    -- qu'en s'ouvrant, comme dans le jeu.
    game.queries = 0
    local screen = newFrame(game)
    screen.GetItemID = function() return game.offer and game.offer.item end
    screen.BuyDisplay = { GetQuantitySelected = function() return game.offer.quantity end }
    AuctionHouseFrame.CommoditiesBuyFrame = screen
    AuctionHouseFrameMixin = { Event = { CommoditiesQuantitySelectionChanged = "Quantity" } }
    AuctionHouseFrame.SetDisplayMode = function(_, mode)
        if mode ~= "CommoditiesBuy" and game.displayMode == "CommoditiesBuy" then
            game.offer = nil
            if screen.scripts.OnHide then
                screen.scripts.OnHide(screen)
            end
        elseif mode == "CommoditiesBuy" and game.displayMode ~= mode then
            game.queries = game.queries + 1
        end
        game.displayMode = mode
    end
    AuctionHouseFrame.SelectBrowseResult = function(self, result)
        assert(C_AuctionHouse.GetItemKeyInfo(result.itemKey), "objet pas encore connu")
        assert(type(result.minPrice) == "number", "prix attendu")
        game.offer = { item = result.itemKey.itemID, quantity = 1 }
        self:SetDisplayMode("CommoditiesBuy")
    end
    AuctionHouseFrame.TriggerEvent = function(_, event, quantity)
        if event == "Quantity" and game.offer then
            game.offer.quantity = math.min(quantity, game.onSale or quantity)
        end
    end
    AuctionHouseFrame.CommoditiesSellFrame = { SetItem = function() end }
    AuctionHouseFrame.ItemSellFrame = { SetItem = function() end }
    UIParent = newFrame(game)
    Minimap = newFrame(game)
    CharacterFrame = newFrame(game)
    ProfessionsFrame = newFrame(game)
    ProfessionsFrame.CraftingPage = { SchematicForm = { Init = function() end },
        RecipeList = { SearchBox = { SetText = function(_, text) game.searchBox = text end },
            FilterDropdown = { ValidateResetState = function() end } } }
    game.filtered, game.recipeSearch = {}, ""
    game.skillLine, game.showUnlearned = 0, true
    Professions = { SetDefaultFilters = function()
        game.filtered, game.filterResets = {}, (game.filterResets or 0) + 1
    end }
    IsShiftKeyDown = function() return game.shift == true end
    IsControlKeyDown = function() return game.control == true end
    IsMetaKeyDown = function() return false end
    C_Timer = {
        After = function(delay, callback) game.timers[#game.timers + 1] = { at = game.now + delay, fn = callback } end,
    }
    ITEM_SOULBOUND, ITEM_BIND_ON_PICKUP, ITEM_BIND_QUEST = "Lié", "Lié quand ramassé", "Objet de quête"
    Enum = { TooltipDataType = { Item = 0 },
        TooltipDataItemBinding = { Quest = 0, Account = 1, BnetAccount = 2, Soulbound = 3, BindToAccount = 4,
            BindToBnetAccount = 5, BindOnPickup = 6, BindOnEquip = 7, BindOnUse = 8, AccountUntilEquipped = 9,
            BindToAccountUntilEquipped = 10 },
        BagIndex = { CharacterBankTab_1 = 6, CharacterBankTab_9 = 14 },
        SpellBookSpellBank = { Player = 0 } }
    TooltipDataProcessor = {
        AddTooltipPostCall = function(_, hook) game.tooltipHooks[#game.tooltipHooks + 1] = hook end,
    }
    GameTooltip, ItemRefTooltip = newTooltip(), newTooltip()
    -- Options du jeu (Échap > Options > AddOns) : la page d'un addon, et laquelle est ouverte.
    Settings = {
        RegisterCanvasLayoutCategory = function(frame, name)
            local category = { frame = frame, name = name }
            function category:GetID() return self.name end
            return category
        end,
        RegisterAddOnCategory = function(category) game.settingsCategory = category end,
        OpenToCategory = function(id)
            game.openedSettings = id
            local page = game.settingsCategory and game.settingsCategory.frame
            if page then
                page:Show()
                if page.scripts.OnShow then
                    page.scripts.OnShow(page)
                end
            end
        end,
    }
    C_AddOns = {
        LoadAddOn = function(name)
            game.loadRequests[#game.loadRequests + 1] = name
            local found = (options.addons or {})[name]
            local live = name:find("^ForeverAuction_Live") ~= nil
            if live and not found then
                found = "MISSING"
            end
            if found == "MISSING" or found == "DISABLED" then
                return false, found
            elseif live then
                ForeverAuction.live = found
                return true
            elseif type(found) == "table" then
                ForeverAuction.data = found
                return true
            end
            loadAddon(name, {})
            return true
        end,
    }
    -- game.itemKeys[objet] : « item » (vendu à la pièce) ou « unknown » (pas
    -- encore connu du jeu) ; une marchandise d'office.
    game.itemKeys = {}
    C_AuctionHouse = {
        MakeItemKey = function(item) return { itemID = item } end,
        GetItemKeyInfo = function(key)
            local kind = game.itemKeys[key.itemID]
            if kind ~= "unknown" then
                return { isCommodity = kind ~= "item" }
            end
        end,
        ReplicateItems = function() game.replicateCalls = game.replicateCalls + 1 end,
        ConfirmCommoditiesPurchase = function() end,
        GetNumReplicateItems = function() return #game.ah.replicate end,
        GetReplicateItemInfo = function(index)
            local row = game.ah.replicate[index + 1]
            return "nom", nil, row[2], 1, true, 1, nil, 0, 0, row[3], 0, false, nil, "vendeur", nil, 0, row[1], true
        end,
        GetBrowseResults = function() return game.ah.browse end,
        GetCommoditySearchResultInfo = function(item, index)
            local found = game.ah.commodity[item]
            return found and index == 1 and { unitPrice = found[1] } or nil
        end,
        GetCommoditySearchResultsQuantity = function(item) return game.ah.commodity[item][2] end,
        GetNumItemSearchResults = function(key) return #(game.ah.items[key.itemID] or {}) end,
        GetItemSearchResultInfo = function(key, index)
            local row = game.ah.items[key.itemID][index]
            return { buyoutAmount = row[1], quantity = row[2], auctionID = row[3] }
        end,
    }

    loadAddon("ForeverAuction", {})
    -- Le lien avec l'app (import) est coupé dans l'addon publié ; les tests
    -- l'ouvrent pour remplir la liste par l'import, sauf appLink = false.
    ForeverAuction.APP_LINK = options.appLink ~= false

    -- Envoie un événement du jeu aux cadres qui l'écoutent.
    function game:fire(event, ...)
        for _, frame in ipairs(self.frames) do
            if frame.events[event] and frame.scripts.OnEvent then
                frame.scripts.OnEvent(frame, event, ...)
            end
        end
    end

    -- Lance les C_Timer.After dus d'ici [seconds] secondes (0 : l'image suivante).
    function game:runTimers(seconds)
        local limit = self.now + (seconds or 0)
        for _ = 1, 10000 do
            local due
            for i, timer in ipairs(self.timers) do
                if timer.at <= limit then
                    due = table.remove(self.timers, i)
                    break
                end
            end
            if not due then
                return
            end
            if due.at > self.now then
                self.now = due.at
            end
            due.fn()
        end
        error("C_Timer sans fin")
    end

    function game:login()
        self:fire("PLAYER_LOGIN")
        self:runTimers()
    end

    -- Ouvre l'hôtel des ventes ; [npcFaction] nil : commissaire-priseur neutre.
    function game:openAuctionHouse(npcFaction)
        self.npcPresent, self.npcFaction = true, npcFaction
        if AuctionHouseFrame then
            AuctionHouseFrame.shown = true
        end
        self:fire("AUCTION_HOUSE_SHOW")
        self:runTimers()
    end

    function game:closeAuctionHouse()
        self.npcPresent, self.npcFaction = false, nil
        AuctionHouseFrame.shown = false
        self:fire("AUCTION_HOUSE_CLOSED")
    end

    -- La fenêtre de l'addon : il n'y en a qu'une.
    function game:dock()
        return ForeverAuction.Dock
    end

    -- L'oreille de l'addon dans la fenêtre du jeu [host] (« auction »…).
    function game:ear(host)
        return ForeverAuction.Dock.Get(host).ear
    end

    -- Lignes affichées dans la fenêtre, après les redessins en attente.
    function game:entries()
        self:runTimers()
        return self:dock().list.entries
    end

    -- Ouvre et ferme la fenêtre du personnage (ses scripts OnShow et OnHide).
    function game:openCharacter()
        CharacterFrame.shown = true
        if CharacterFrame.scripts.OnShow then
            CharacterFrame.scripts.OnShow(CharacterFrame)
        end
        self:runTimers()
    end

    function game:closeCharacter()
        CharacterFrame.shown = false
        if CharacterFrame.scripts.OnHide then
            CharacterFrame.scripts.OnHide(CharacterFrame)
        end
    end

    function game:openProfession()
        ProfessionsFrame.shown = true
        self.skillLine, self.pendingRecipe = 0, nil
        self:fire("TRADE_SKILL_SHOW")
        self:runTimers()
    end

    -- Métiers du personnage dans le livre des sorts : { { slot (place dans
    -- GetProfessions, 1 à 6), name, icon, rank, max, id, spell, crafting
    -- (faux : son sort n'ouvre pas de fenêtre de fabrication, la récolte) } }.
    function game:learnProfessions(list)
        self.professionSlots, self.professionBook, self.spellbook, self.craftingSpells = { n = 0 }, {}, {}, {}
        for i, p in ipairs(list) do
            local index, offset = 10 + i, 100 * i
            self.professionSlots[p.slot or i] = index
            self.professionSlots.n = math.max(self.professionSlots.n, p.slot or i)
            self.professionBook[index] = { name = p.name, icon = p.icon or 136240, rank = p.rank, max = p.max,
                id = p.id, offset = offset }
            self.spellbook[offset + 1] = p.spell
            self.craftingSpells[p.spell] = p.crafting ~= false
        end
    end

    -- Le jeu choisit la recette demandée si sa liste filtrée la montre.
    function game:serveRecipe(id)
        for _, shown in ipairs(C_TradeSkillUI.GetFilteredRecipeIDs()) do
            if shown == id then
                ProfessionsFrame.CraftingPage.SchematicForm:Init({ recipeID = id })
            end
        end
    end

    -- Le jeu met à jour sa liste : la demande gardée est servie.
    function game:updateRecipeList()
        self.listQueued = false
        local id = self.pendingRecipe
        if id then
            self.pendingRecipe, self.skillLine = nil, 2550
            self:serveRecipe(id)
        end
        self:fire("TRADE_SKILL_LIST_UPDATE")
    end

    -- Sélectionne une recette dans la fenêtre des métiers.
    function game:selectRecipe(id)
        ProfessionsFrame.CraftingPage.SchematicForm:Init({ recipeID = id })
        self:runTimers()
    end

    function game:slash(message)
        SlashCmdList.FOREVERAUCTION(message)
        self:runTimers()
    end

    -- Tape ou colle [text] dans le champ [field], comme le joueur.
    function game:type(field, text)
        field:SetFocus()
        field:SetText(text)
        field.scripts.OnTextChanged(field, true)
    end

    -- Ctrl+C dans le champ qui a le curseur ; renvoie ce qu'il contient.
    function game:copy()
        local field = self.focus
        self.control = true
        if field.scripts.OnKeyDown then
            field.scripts.OnKeyDown(field, "C")
        end
        self.control = false
        local text = field:GetText()
        self:runTimers(0.2)
        return text
    end

    -- Colle [text] dans la fenêtre d'import (ouverte par /fah import).
    function game:paste(text)
        self:type(ForeverAuction.importBox, text)
        return ForeverAuction.importStatus:GetText()
    end

    -- Enfonce ou relâche Maj.
    function game:holdShift(down)
        self.shift = down
        self:fire("MODIFIER_STATE_CHANGED", "LSHIFT", down and 1 or 0)
    end

    function game:click(button)
        button.scripts.OnClick(button)
        self:runTimers()
    end

    function game:lastChat()
        return self.chat[#self.chat]
    end

    function game:allChat()
        return table.concat(self.chat, "\n")
    end

    -- Lignes ajoutées à l'infobulle d'un objet, « gauche | droite ».
    -- Survole la pile du sac [bag], case [slot] : l'infobulle sait d'où vient
    -- l'objet ; [shown] : le nombre sur l'icône d'un sac qui regroupe les piles.
    function game:hoverBag(bag, slot, shown)
        GameTooltip.processingInfo = { getterName = "GetBagItem", getterArgs = { bag, slot } }
        GameTooltip.owner = { count = shown }
        local text = self:hover(self.bags[bag][slot][1])
        GameTooltip.processingInfo, GameTooltip.owner = nil, nil
        return text
    end

    -- [lines] : les lignes du jeu dans l'infobulle ({ leftText, bonding }), pour sa liaison.
    function game:hover(itemID, lines)
        GameTooltip.lines = {}
        for _, hook in ipairs(self.tooltipHooks) do
            hook(GameTooltip, { id = itemID, lines = lines })
        end
        return table.concat(GameTooltip.lines, "\n")
    end

    return game
end

dofile(ADDON_ROOT .. "/tests/fixtures.lua")
