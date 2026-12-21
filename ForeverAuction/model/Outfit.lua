-- Forever Auction : profils d'équipement du personnage connecté et la tenue
-- qu'ils donnent, comme dans l'app (lib/data/gear_profiles.dart et
-- lib/pages/gear_upgrades_view.dart) : Porté, Au mieux, Rentable, À
-- sauvegarder (changements faits sur un profil intégré, gardés jusqu'au
-- /reload comme dans l'app jusqu'à sa fermeture), profils enregistrés, et un
-- budget en or qui limite Au mieux et Rentable.
--
-- ForeverAuctionCharDB.gear = { selected, custom = { { id, name, items } },
-- budget } ; items = { [emplacement] = objet }. Émet PLAN_CHANGED quand le
-- profil, le budget ou un calcul en cours change.
local _, ns = ...
local T = ns.T

local format = string.format

local Outfit = {}
ns.Outfit = Outfit

local WORN, BEST, VALUE, MODIFIED = "worn", "best", "value", "modified"
Outfit.WORN, Outfit.BEST, Outfit.VALUE, Outfit.MODIFIED = WORN, BEST, VALUE, MODIFIED
local BUILT_IN = { [WORN] = true, [BEST] = true, [VALUE] = true, [MODIFIED] = true }

local modified        -- objets de « À sauvegarder », pour cette session
local report          -- améliorations calculées, jusqu'au prochain changement de prix ou d'équipement
local eligible        -- { classId, level, items } : équipements que le personnage peut porter
local budgetPlan      -- { key, plan } : dernier calcul sous budget
local job             -- { key } : calcul sous budget en cours

local function Changed()
    ns.Emit("PLAN_CHANGED")
end

local function DB()
    ForeverAuctionCharDB = ForeverAuctionCharDB or {}
    local db = ForeverAuctionCharDB
    db.gear = db.gear or { selected = WORN, custom = {} }
    db.gear.custom = db.gear.custom or {}
    return db.gear
end

function Outfit.Custom(id)
    for _, profile in ipairs(DB().custom) do
        if profile.id == id then
            return profile
        end
    end
end

-- Profil affiché ; un profil disparu redevient Porté.
function Outfit.Selected()
    local selected = DB().selected or WORN
    if (selected == MODIFIED and not modified) or (not BUILT_IN[selected] and not Outfit.Custom(selected)) then
        return WORN
    end
    return selected
end

function Outfit.IsBuiltIn(id)
    return BUILT_IN[id] == true
end

-- Profils proposés, dans l'ordre de l'app.
function Outfit.Profiles()
    local ids = { WORN, BEST, VALUE }
    if modified then
        ids[#ids + 1] = MODIFIED
    end
    for _, profile in ipairs(DB().custom) do
        ids[#ids + 1] = profile.id
    end
    return ids
end

function Outfit.Name(id)
    if id == WORN then
        return T("Porté", "Equipped", "Angelegt", "Equipado", "Equipado", "Equipaggiato")
    elseif id == BEST then
        return T("Au mieux", "Best", "Bestmöglich", "Lo mejor", "Melhor", "Il meglio")
    elseif id == VALUE then
        return T("Rentable", "Best value", "Preiswert", "Rentable", "Custo-benefício", "Conveniente")
    elseif id == MODIFIED then
        return T("À sauvegarder", "Unsaved", "Nicht gespeichert", "Sin guardar", "Não salvo", "Da salvare")
    end
    local profile = Outfit.Custom(id)
    return profile and profile.name or id
end

function Outfit.Select(id)
    DB().selected = id
    Changed()
end

function Outfit.Budget()
    return DB().budget
end

-- Budget en cuivre ; nil ou 0 : sans limite.
function Outfit.SetBudget(copper)
    DB().budget = copper and copper > 0 and copper or nil
    Changed()
end

-- Nom proposé pour un nouveau profil.
function Outfit.NextName()
    return format(T("Profil %d", "Profile %d", "Profil %d", "Perfil %d", "Perfil %d", "Profilo %d"), #DB().custom + 1)
end

local function NewId()
    return "p" .. time() .. "-" .. (#DB().custom + 1)
end

local function CopyItems(items)
    local out = {}
    for slot, item in pairs(items or {}) do
        out[slot] = item
    end
    return out
end

-- Nouveau profil [name] avec les objets [items], affiché.
function Outfit.New(name, items)
    local profile = { id = NewId(), name = name, items = CopyItems(items) }
    local db = DB()
    db.custom[#db.custom + 1] = profile
    db.selected = profile.id
    Changed()
    return profile
end

-- « À sauvegarder » gardé sous le nom [name].
function Outfit.SaveModified(name)
    if not modified then
        return nil
    end
    local profile = Outfit.New(name, modified)
    modified = nil
    return profile
end

function Outfit.Delete(id)
    local db = DB()
    for i, profile in ipairs(db.custom) do
        if profile.id == id then
            table.remove(db.custom, i)
            break
        end
    end
    if db.selected == id then
        db.selected = WORN
    end
    Changed()
end

-- ---------------------------------------------------------------------------
-- Calcul

local function PriceOf(item)
    local info = ns.PriceOf(item)
    return info and info.price
end

-- Équipements que le personnage peut porter, gardés tant que sa classe, son
-- niveau et la table ne changent pas.
local function Eligible(sheet, catalog)
    if eligible and eligible.classId == sheet.classId and eligible.level == sheet.level
        and eligible.catalog == catalog then
        return eligible.items
    end
    local items = {}
    for item, gear in pairs(catalog) do
        if ns.Gear.CanEquip(sheet.classId, sheet.level, gear) then
            items[item] = gear
        end
    end
    eligible = { classId = sheet.classId, level = sheet.level, catalog = catalog, items = items }
    return items
end

-- Clé d'un calcul sous budget : le profil, le budget et les objets en vente
-- (comme le cache de l'app).
local function BudgetKey(profile, budget, upgrades)
    local parts = { profile, budget }
    for _, s in ipairs(upgrades.slots) do
        for _, option in ipairs(s.options) do
            parts[#parts + 1] = s.slot .. option.itemId .. ":" .. option.price
        end
    end
    return table.concat(parts, ",")
end

-- Lance le calcul « Au mieux » sous budget, par tranches (il peut essayer
-- des centaines de milliers de combinaisons) ; PLAN_CHANGED à la fin.
local function StartBudget(key, upgrades, budget)
    if job and job.key == key then
        return
    end
    local mine = { key = key }
    job = mine
    local work = coroutine.create(function()
        return ns.GearPlan.BestWithinBudget(upgrades, budget, coroutine.yield)
    end)
    local function Step()
        if job ~= mine then
            return  -- un autre calcul l'a remplacé
        end
        local ok, plan = coroutine.resume(work)
        if not ok then
            job = nil
            error(plan)
        elseif coroutine.status(work) == "dead" then
            job, budgetPlan = nil, { key = key, plan = plan }
            Changed()
        else
            C_Timer.After(0, Step)
        end
    end
    Step()
end

local function ItemsOf(plan)
    local items = {}
    for slot, upgrade in pairs(plan.slots) do
        items[slot] = upgrade.itemId
    end
    return items
end

-- Objets du profil [selected] ([emplacement] = objet), ou nil pendant un
-- calcul sous budget.
local function ProfileItems(selected, upgrades)
    if selected == WORN then
        return {}
    elseif selected == BEST or selected == VALUE then
        local budget = Outfit.Budget()
        if not budget then
            return ItemsOf(selected == BEST and upgrades.best or upgrades.value)
        end
        if selected == VALUE then
            return ItemsOf(ns.GearPlan.ValueWithinBudget(upgrades, budget))
        end
        local key = BudgetKey(selected, budget, upgrades)
        if not (budgetPlan and budgetPlan.key == key) then
            StartBudget(key, upgrades, budget)
        end
        -- Un petit calcul finit tout de suite ; sinon, la suite aux images suivantes.
        if budgetPlan and budgetPlan.key == key then
            return ItemsOf(budgetPlan.plan)
        end
        return nil
    elseif selected == MODIFIED then
        return modified or {}
    end
    local profile = Outfit.Custom(selected)
    return profile and profile.items or {}
end

local function OptionOf(upgrades, slot, item)
    if not item then
        return nil
    end
    for _, s in ipairs(upgrades.slots) do
        if s.slot == slot then
            for _, option in ipairs(s.options) do
                if option.itemId == item then
                    return option
                end
            end
        end
    end
end

-- La tenue affichée : { state, sheet, report, profile, items, selection,
-- missing, total, budget }. state : "ready" ; "computing" (calcul sous
-- budget) ; "decoding" (table des équipements) ; "missing" (prix sans table
-- d'équipement) ; "noclass".
function Outfit.Current()
    local sheet = ns.Character.Sheet()
    if not sheet.classId then
        return { state = "noclass", sheet = sheet }
    end
    local catalog, why = ns.Gear.Catalog()
    if not catalog then
        return { state = why or "missing", sheet = sheet }
    end
    if not report then
        report = ns.GearPlan.FindUpgrades(sheet, Eligible(sheet, catalog), PriceOf, true)
    end
    local selected = Outfit.Selected()
    local items = ProfileItems(selected, report)
    local out = { state = items and "ready" or "computing", sheet = sheet, report = report, profile = selected,
        items = items or {}, selection = {}, missing = 0, total = 0, budget = Outfit.Budget() }
    for slot, item in pairs(out.items) do
        local option = OptionOf(report, slot, item)
        if option then
            out.selection[slot] = option
            out.total = out.total + option.price
        else
            out.missing = out.missing + 1
        end
    end
    return out
end

-- Change un emplacement, comme dans l'app : un profil intégré passe en « À
-- sauvegarder », un profil enregistré est modifié sur place. [item] nil :
-- garder l'objet porté.
function Outfit.Choose(slot, item)
    local current = Outfit.Current()
    if not current.report then
        return
    end
    local upgrades = current.report
    local items = CopyItems(current.items)
    if not item then
        items[slot] = nil
    else
        items[slot] = item
        -- Deux mains : plus de main gauche ; main gauche : plus de deux mains.
        local option = OptionOf(upgrades, slot, item)
        if slot == "MAIN_HAND" and option and ns.Gear.IsTwoHand(option.gear) then
            items.OFF_HAND = nil
        end
        local main = OptionOf(upgrades, "MAIN_HAND", items.MAIN_HAND)
        if slot == "OFF_HAND" and main and ns.Gear.IsTwoHand(main.gear) then
            items.MAIN_HAND = nil
        end
        -- Le même objet ne va pas dans deux emplacements (bagues, bijoux).
        for other, id in pairs(items) do
            if other ~= slot and id == item then
                items[other] = nil
            end
        end
    end
    local profile = not Outfit.IsBuiltIn(current.profile) and Outfit.Custom(current.profile)
    if profile then
        profile.items = items
    else
        modified = items
        DB().selected = MODIFIED
    end
    Changed()
end

-- Les objets à acheter de la tenue vont dans la liste de courses du
-- personnage (but « équipement », qui remplace le précédent).
function Outfit.AddToList()
    local current = Outfit.Current()
    local items = {}
    for _, slot in ipairs(ns.GearRules.slotOrder) do
        local upgrade = current.selection and current.selection[slot]
        if upgrade then
            items[#items + 1] = { item = upgrade.itemId, quantity = 1 }
        end
    end
    if #items == 0 then
        return false
    end
    ns.List.Add({ goal = "g", items = items })
    ns.Print(format(T("ajouté à votre liste : équipement (%d objets).", "added to your list: gear (%d items).",
        "zu Ihrer Liste hinzugefügt: Ausrüstung (%d Gegenstände).", "añadido a tu lista: equipo (%d objetos).",
        "adicionado à sua lista: equipamento (%d itens).", "aggiunto alla tua lista: equipaggiamento (%d oggetti)."),
        #items))
    return true
end

-- Équipement changé : les améliorations sont à refaire.
local function Dirty()
    report = nil
end
ns.Listen("GEAR_CHANGED", Dirty)

-- Prix changés : chaque recherche à l'hôtel en change, et refaire les
-- améliorations prend de 10 à 30 ms ; elles sont refaites une seconde après
-- le premier changement, une fois pour tous ceux de cette seconde.
local refreshQueued = false
ns.Listen("PRICES_CHANGED", function()
    if not report or refreshQueued then
        return
    end
    refreshQueued = true
    C_Timer.After(1, function()
        refreshQueued = false
        report = nil
        Changed()
    end)
end)
-- L'hôtel affiché change en ouvrant ou fermant un hôtel neutre.
ns.On("AUCTION_HOUSE_SHOW", Dirty)
ns.On("AUCTION_HOUSE_CLOSED", Dirty)
