-- Forever Auction : la liste de courses, que le jeu et l'app remplissent tous
-- les deux, avec les objets suivis et les alertes.
--
-- ForeverAuctionDB.list = { region, groups, followed, alerts, importedAt }.
-- Un groupe : { character, goal, crafted, crafts, origin, items }, avec le but
-- « g » (équipement), « c » (recette ; crafted = objet fabriqué, crafts = nombre
-- de fabrications), « d » (donjon), « r » (raid) ou « o » (autre), et l'origine
-- « game » (ajouté en jeu) ou « app » (importé). followed[objet] = « game » ou
-- « app » ; alerts[objet] = { below, threshold }, venues de l'app.
--
-- Toute écriture passe par ici et émet LIST_CHANGED.
local _, ns = ...
local T = ns.T

local format, max, min = string.format, math.max, math.min

local List = {}
ns.List = List

local function Region()
    return GetCurrentRegion and GetCurrentRegion() == 1 and "us" or "eu"
end

local function Changed()
    ns.Emit("LIST_CHANGED")
end

-- La liste, créée au besoin. Celle des versions 0.4 à 0.6 (ForeverAuctionDB.plan,
-- importée de l'app ou remplie par les métiers) la devient, ses groupes
-- marqués « app » : un « Remplacer » les efface, comme avant.
function List.Get()
    ForeverAuctionDB = ForeverAuctionDB or {}
    local db = ForeverAuctionDB
    if not db.list then
        local old = db.plan
        local list = { region = old and old.region or Region(), groups = old and old.groups or {}, followed = {},
            alerts = old and old.alerts or {}, importedAt = old and old.importedAt }
        for _, group in ipairs(list.groups) do
            group.origin = group.origin or "app"
        end
        for item in pairs(old and old.followed or {}) do
            list.followed[item] = "app"
        end
        db.list, db.plan = list, nil
    end
    return db.list
end

-- Clé d'un groupe : même personnage et même but (même objet fabriqué pour une
-- recette).
function List.Key(group)
    return (group.character or "") .. "|" .. group.goal .. (group.crafted or "")
end

local function Find(list, key)
    for i, group in ipairs(list.groups) do
        if List.Key(group) == key then
            return i, group
        end
    end
end

-- Range [group] ({ goal, crafted, crafts, items }) pour le personnage connecté
-- (ou group.character). Un groupe de même clé est remplacé : la même recette
-- prend la nouvelle quantité, comme « Ajouter à ma liste » dans l'app.
function List.Add(group)
    local list = List.Get()
    group.character = group.character or UnitName("player")
    group.origin = group.origin or "game"
    local index = Find(list, List.Key(group))
    list.groups[index or #list.groups + 1] = group
    Changed()
    return group
end

-- Retire le groupe de clé [key].
function List.RemoveGroup(key)
    local list = List.Get()
    local index = Find(list, key)
    if index then
        table.remove(list.groups, index)
        Changed()
    end
end

-- Retire [item] du groupe de clé [key] ; le groupe vide disparaît.
function List.RemoveItem(key, item)
    local list = List.Get()
    local index, group = Find(list, key)
    if not group then
        return
    end
    for i = #group.items, 1, -1 do
        if group.items[i].item == item then
            table.remove(group.items, i)
        end
    end
    if #group.items == 0 then
        table.remove(list.groups, index)
    end
    Changed()
end

function List.IsFollowed(item)
    return List.Get().followed[item] ~= nil
end

-- Suit [item] (l'étoile) ou cesse de le suivre.
function List.SetFollowed(item, on)
    local followed = List.Get().followed
    if on then
        followed[item] = followed[item] or "game"
    else
        followed[item] = nil
    end
    Changed()
end

-- Range un texte de l'app lu par ns.ParseTransfer. « replace » refait toute la
-- liste des personnages reçus, ajouts en jeu compris (un objet retiré dans
-- l'app disparaît du jeu), et remplace le reste de ce qui venait de l'app
-- (groupes, suivis, alertes) ; les ajouts en jeu des autres personnages et les
-- étoiles mises en jeu restent. « merge » garde tout et met à jour les mêmes
-- lignes (même personnage, même but, même objet). Un texte d'une autre région
-- remplace toute la liste.
function List.Import(plan, mode)
    local list = List.Get()
    local groups, followed, received = {}, {}, {}
    for _, name in ipairs(plan.characters) do
        received[name] = true
    end
    if list.region == plan.region then
        for _, group in ipairs(list.groups) do
            if mode == "merge" or (group.origin ~= "app" and not received[group.character or ""]) then
                groups[#groups + 1] = group
            end
        end
        for item, origin in pairs(list.followed) do
            if mode == "merge" or origin ~= "app" then
                followed[item] = origin
            end
        end
    end
    local byKey = {}
    for _, group in ipairs(groups) do
        byKey[List.Key(group)] = group
    end
    for _, group in ipairs(plan.groups) do
        group.origin = "app"
        local same = byKey[List.Key(group)]
        if same then
            for _, entry in ipairs(group.items) do
                local found = false
                for _, existing in ipairs(same.items) do
                    if existing.item == entry.item then
                        existing.quantity, found = entry.quantity, true
                    end
                end
                if not found then
                    same.items[#same.items + 1] = entry
                end
            end
            same.crafts = group.crafts or same.crafts
        else
            groups[#groups + 1] = group
            byKey[List.Key(group)] = group
        end
    end
    for item in pairs(plan.followed) do
        followed[item] = followed[item] or "app"
    end
    local alerts = plan.alerts
    if mode == "merge" and list.region == plan.region then
        for item, alert in pairs(list.alerts) do
            alerts[item] = alerts[item] or alert
        end
    end
    list.region, list.groups, list.followed, list.alerts, list.importedAt = plan.region, groups, followed, alerts,
        time()
    Changed()
end

-- ---------------------------------------------------------------------------
-- Lecture

-- Lignes de la liste qui contiennent [item] : { quantity, group }.
function ns.ListLines(item)
    local found = {}
    for _, group in ipairs(List.Get().groups) do
        for _, entry in ipairs(group.items) do
            if entry.item == item then
                found[#found + 1] = { quantity = entry.quantity, group = group }
            end
        end
    end
    return found
end

ns.IsFollowed = List.IsFollowed

function ns.AlertOf(item)
    return List.Get().alerts[item]
end

-- But d'un groupe, en clair : équipement, donjon, raid, autre, ou « 3 ×
-- objet fabriqué » pour une recette.
function ns.GoalLabel(group)
    if group.goal == "g" then
        return T("équipement", "gear", "Ausrüstung", "equipo", "equipamento", "equipaggiamento")
    elseif group.goal == "d" then
        return T("donjon", "dungeon", "Dungeon", "mazmorra", "masmorra", "spedizione")
    elseif group.goal == "r" then
        return T("raid", "raid", "Schlachtzug", "banda", "raide", "incursione")
    elseif group.goal == "o" then
        return T("autre", "other", "Sonstiges", "otro", "outro", "altro")
    end
    local name = group.crafted and ns.ItemName(group.crafted)
    name = name or T("recette", "recipe", "Rezept", "receta", "receita", "ricetta")
    return group.crafts and format("%d × %s", group.crafts, name) or name
end

-- Sections par personnage (le personnage connecté d'abord, « Autres » à la
-- fin), groupes par but, lignes avec le besoin, ce qui est possédé, le reste
-- à acheter et son prix à l'hôtel affiché. Un objet possédé sert une seule
-- fois, dans l'ordre de la liste, même s'il revient pour deux buts.
function ns.ShoppingModel()
    local me = UnitName("player")
    local sections, byName = {}, {}
    for _, group in ipairs(List.Get().groups) do
        local name = group.character
        local key = name or ""
        local section = byName[key]
        if not section then
            section = { key = "c:" .. key, character = name, isMe = name == me, groups = {}, total = 0,
                remaining = 0, used = {} }
            byName[key] = section
            sections[#sections + 1] = section
        end
        local listKey = List.Key(group)
        local out = { key = "g:" .. listKey, listKey = listKey, goal = group.goal, label = ns.GoalLabel(group),
            lines = {}, total = 0 }
        for _, entry in ipairs(group.items) do
            local own, others = ns.Owned(name, entry.item)
            local free = max(0, own - (section.used[entry.item] or 0))
            local covered = min(entry.quantity, free)
            section.used[entry.item] = (section.used[entry.item] or 0) + covered
            local remaining = entry.quantity - covered
            local unit, source = ns.ReagentPrice(entry.item)
            local line = { item = entry.item, need = entry.quantity, own = covered, others = others,
                remaining = remaining, unit = unit, vendor = source == "vendor" }
            line.total = line.unit and line.unit * remaining
            out.lines[#out.lines + 1] = line
            out.total = out.total + (line.total or 0)
            section.remaining = section.remaining + remaining
        end
        section.total = section.total + out.total
        section.groups[#section.groups + 1] = out
    end
    table.sort(sections, function(a, b)
        if a.isMe ~= b.isMe then
            return a.isMe
        end
        if (a.character == nil) ~= (b.character == nil) then
            return b.character == nil
        end
        return (a.character or "") < (b.character or "")
    end)
    return sections
end

-- Total à acheter de toute la liste, à l'hôtel affiché.
function ns.ShoppingTotal()
    local total = 0
    for _, section in ipairs(ns.ShoppingModel()) do
        total = total + section.total
    end
    return total
end
