-- Forever Auction : vue Donjon / Raid. La liste de préparation de l'app
-- pour le niveau, la classe et le rôle du personnage connecté : potions,
-- nourriture, boisson, bandages (selon son Secourisme), le meilleur élixir
-- ou parchemin par caractéristique, un plat « Bien nourri » ; pour un raid
-- (niveau 60), le flacon du rôle et le reste d'une soirée de 3 h, montrés
-- aussi avant le niveau 60, sous un avertissement. Le rôle vient de la
-- spécialisation, choisie dans le même menu que la vue Équipement.
--
-- Comme dans l'app, chaque ligne a sa case, cochée d'office : une ligne
-- décochée est grisée et ne va pas dans la liste. Comme la vue Liste, une
-- ligne dit ce qui reste à acheter (panier et « × n ») ou que tout est là
-- (coche verte) ; son bonus est en vert, le détail dans l'infobulle. Le
-- calcul est model/Prep.lua.
local _, ns = ...
local T = ns.T
local Kit = ns.Kit

local format, max, ceil = string.format, math.max, math.ceil

local MODES = { "dungeon", "raid" }

local function ModeTitle(mode)
    if mode == "raid" then
        return T("Raid", "Raid", "Schlachtzug", "Banda", "Raide", "Incursione")
    end
    return T("Donjon", "Dungeon", "Dungeon", "Mazmorra", "Masmorra", "Spedizione")
end

local function Settings()
    ForeverAuctionCharDB = ForeverAuctionCharDB or {}
    ForeverAuctionCharDB.prep = ForeverAuctionCharDB.prep or { mode = "dungeon" }
    return ForeverAuctionCharDB.prep
end

-- Rôle du personnage : celui de sa spécialisation (ou choisi pour elle),
-- sinon le premier de sa classe.
local function Role(classId)
    local roles = ns.Prep.Roles(classId)
    return ns.Spec.Role(classId) or roles[1], roles
end

-- L'hôtel connaît un objet quand il en a un prix (affiché, ou chez le marchand).
local function Known(item)
    return ns.PriceOf(item) ~= nil or ns.VendorPrice(item) ~= nil
end

local function Price(item)
    local info = ns.PriceOf(item)
    return info and info.price
end

-- Durée d'un bonus, en clair.
local function Duration(supply)
    if not supply.minutes then
        return nil
    end
    local text = supply.minutes >= 60 and format("%d h", supply.minutes / 60) or format("%d min", supply.minutes)
    if supply.kind == "wellFed" then
        return format(T("Bien nourri : %s", "Well fed: %s", "Satt: %s", "Bien alimentado: %s", "Bem alimentado: %s",
            "Ben nutrito: %s"), text)
    end
    return text
end

-- La liste du mode : { supplies, early, level, classId, role, roles, firstAid } ;
-- early : raid avant le niveau 60 (la liste est la même, sous un avertissement).
function ns.PrepList(mode)
    local sheet = ns.Character.Sheet()
    local role, roles = Role(sheet.classId)
    local out = { role = role, roles = roles, level = sheet.level, classId = sheet.classId, mode = mode }
    out.firstAid = ns.ProfessionLevel(ns.PrepData.firstAidProfession)
    if mode == "raid" then
        out.early = sheet.level < ns.PrepData.raidLevel
        out.supplies = ns.Prep.Raid(role, sheet.classId, Known, Price)
    else
        out.supplies = ns.Prep.Dungeon(role, sheet.level, sheet.classId, out.firstAid, Known, Price)
    end
    -- Seulement ce que l'hôtel connaît, comme dans l'app.
    local shown = {}
    for _, supply in ipairs(out.supplies) do
        if Known(supply.item) then
            shown[#shown + 1] = supply
        end
    end
    out.supplies = shown
    return out
end

local function Build(parent, context)
    local width = parent.width or 336
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints()
    frame.width = width   -- la liste suit la largeur du volet
    -- Pour cette session : nombre de donjons ou de soirées, lignes décochées, par mode.
    frame.counts, frame.unchecked = { dungeon = 1, raid = 1 }, { dungeon = {}, raid = {} }
    frame.tabs = Kit.Tabs(frame, {
        { name = "dungeon", icon = "dungeon", title = function() return ModeTitle("dungeon") end },
        { name = "raid", icon = "raid", title = function() return ModeTitle("raid") end },
    }, function(mode)
        Settings().mode = mode
        frame.list.offset = 0
        context.Refresh()
    end, 0, 0)
    frame.role = Kit.MenuButton(frame, 130, "raid")
    frame.role:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    frame.list = Kit.Rows(frame, 48, width, 0, -26)
    frame.empty = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.empty:SetPoint("TOP", frame, "TOP", 0, -60)
    frame.empty:SetWidth(width - 30)
    frame.menu = Kit.Menu(frame, 200)
    return frame
end

-- Une ligne de consommable.
local function SupplyRow(frame, context, mode, supply)
    local item = supply.item
    local unchecked = frame.unchecked[mode]
    local checked = not unchecked[item]
    local need = supply.quantity * frame.counts[mode]
    local own, buy = ns.Owned(nil, item), context.buy
    local remaining = max(0, need - own)
    local unit = ns.ReagentPrice(item)
    local bonus = supply.bonus and next(supply.bonus) and ns.StatDiffText(supply.bonus) or nil
    local entry = {
        item = item, check = checked,
        checkTip = checked and T("Ne pas l'ajouter à ma liste", "Don't add it to my list", "Nicht zur Liste hinzufügen",
            "No añadirlo a mi lista", "Não adicionar à minha lista", "Non aggiungerlo alla mia lista")
            or T("L'ajouter à ma liste", "Add it to my list", "Zur Liste hinzufügen", "Añadirlo a mi lista",
                "Adicionar à minha lista", "Aggiungilo alla mia lista"),
        onCheck = function()
            unchecked[item] = checked or nil
            context.Refresh()
        end,
        text = ns.ItemLabel(item) .. (bonus and ("  " .. bonus) or ""),
        onClick = buy and function() buy(item, need, own) end,
    }
    if remaining == 0 then
        entry.tag, entry.tagColor = "check", Kit.GREEN
    else
        entry.tag, entry.tagColor = "list", Kit.GOLD
        entry.count = "× " .. ns.Count(remaining)
        entry.amount = unit and ns.Money(unit * remaining) or (ns.GREY .. "?|r")
    end
    if not checked then
        entry.text = ns.GREY .. ns.ItemLabel(item) .. "|r"
        entry.tagColor = Kit.DIM
        entry.amount = entry.amount and (ns.GREY .. entry.amount:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "|r")
    end
    entry.tooltip = function(tooltip)
        if bonus then
            tooltip:AddLine(bonus)
        end
        local duration = Duration(supply)
        if duration then
            tooltip:AddLine(duration, 0.8, 0.8, 0.8)
        end
        if remaining == 0 then
            tooltip:AddLine(format(T("Vous avez tout : %s sur %s.", "You have it all: %s of %s.", "Alles da: %s von %s.",
                "Lo tienes todo: %s de %s.", "Você tem tudo: %s de %s.", "Hai tutto: %s su %s."), ns.Count(own),
                ns.Count(need)), 0.25, 1, 0.25)
        else
            tooltip:AddLine(format(T("À acheter : %s (il en faut %s, vous en avez %s).",
                "To buy: %s (%s needed, you have %s).", "Zu kaufen: %s (%s nötig, Sie haben %s).",
                "Por comprar: %s (hacen falta %s, tienes %s).", "A comprar: %s (precisa de %s, você tem %s).",
                "Da comprare: %s (ne servono %s, ne hai %s)."), ns.Count(remaining), ns.Count(need), ns.Count(own)),
                1, 0.82, 0)
        end
    end
    return entry, checked and unit and unit * remaining or 0
end

-- Avant le niveau 60 : la liste du raid est montrée, sous cet avertissement.
local function EarlyRaidRow(level)
    return {
        texture = "Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew",
        text = "|cffffd100" .. format(T("Raid prévu pour le niveau %d (vous : niveau %d)",
            "Raid planned for level %d (you: level %d)", "Schlachtzug für Stufe %d geplant (Sie: Stufe %d)",
            "Banda prevista para el nivel %d (tú: nivel %d)", "Raide previsto para o nível %d (você: nível %d)",
            "Incursione prevista per il livello %d (tu: livello %d)"), ns.PrepData.raidLevel, level) .. "|r",
        tip = T("Certains objets demandent un niveau plus élevé : vous ne pourrez pas tous les utiliser avant le niveau 60.",
            "Some items need a higher level: you will not be able to use all of them before level 60.",
            "Manche Gegenstände erfordern eine höhere Stufe: Vor Stufe 60 können Sie nicht alle benutzen.",
            "Algunos objetos requieren un nivel más alto: no podrás usarlos todos antes del nivel 60.",
            "Alguns itens exigem um nível mais alto: você não poderá usar todos antes do nível 60.",
            "Alcuni oggetti richiedono un livello più alto: non potrai usarli tutti prima del livello 60."),
    }
end

local function Draw(frame, context)
    local mode = Settings().mode or "dungeon"
    local list = ns.PrepList(mode)
    frame.current = list
    frame.tabs:Select(mode)
    -- La spécialisation donne le rôle ; même menu que la vue Équipement.
    frame.role.text:SetText(Kit.SpecLabel(list.classId))
    frame.role:SetScript("OnClick", function(button) frame.menu:Toggle(button, Kit.SpecMenu(list.classId)) end)

    local rows, total = {}, 0
    if list.early then
        rows[1] = EarlyRaidRow(list.level)
    end
    local count = frame.counts[mode]
    rows[#rows + 1] = {
        icon = mode == "raid" and "raid" or "dungeon", iconColor = Kit.DIM,
        text = ns.GREY .. (mode == "raid" and format(T("Soirées de raid (%d h)", "Raid nights (%d h)",
            "Schlachtzugabende (%d Std.)", "Noches de banda (%d h)", "Noites de raide (%d h)", "Serate di incursione (%d h)"),
            ns.PrepData.raidHours) or T("Donjons (environ 1 h)", "Dungeons (about 1 h)", "Dungeons (etwa 1 Std.)",
            "Mazmorras (aprox. 1 h)", "Masmorras (cerca de 1 h)", "Spedizioni (circa 1 h)")) .. "|r",
        amount = format("× %d", count),
        actions = {
            { icon = "plus", color = Kit.GOLD, tip = T("Un de plus", "One more", "Einer mehr", "Uno más", "Mais um",
                "Uno in più"), onClick = function()
                frame.counts[mode] = math.min(20, count + 1)
                context.Refresh()
            end },
            { icon = "minus", color = Kit.DIM, tip = T("Un de moins", "One less", "Einer weniger", "Uno menos",
                "Um a menos", "Uno in meno"), onClick = function()
                frame.counts[mode] = math.max(1, count - 1)
                context.Refresh()
            end },
        },
    }
    for _, supply in ipairs(list.supplies) do
        local entry, cost = SupplyRow(frame, context, mode, supply)
        rows[#rows + 1] = entry
        total = total + cost
    end
    if mode == "dungeon" and not list.firstAid then
        rows[#rows + 1] = { icon = "other", iconColor = Kit.DIM, text = ns.GREY .. T(
            "Bandages : ouvrez une fois la fenêtre du Secourisme si vous l'avez appris.",
            "Bandages: open the First Aid window once if you learned it.",
            "Verbände: Öffnen Sie einmal das Fenster der Ersten Hilfe, wenn Sie sie erlernt haben.",
            "Vendas: abre una vez la ventana de Primeros auxilios si lo aprendiste.",
            "Ataduras: abra uma vez a janela de Primeiros Socorros se você aprendeu.",
            "Bende: apri una volta la finestra di Primo soccorso se l'hai imparato.") .. "|r" }
    end
    frame.total = total
    frame.list:Set(rows)
    frame.empty:SetText(#list.supplies == 0 and T("Aucun consommable connu de l'hôtel pour ce niveau.",
        "No consumable known to the AH for this level.", "Kein dem AH bekanntes Verbrauchsgut für diese Stufe.",
        "Ningún consumible conocido en subasta para este nivel.", "Nenhum consumível conhecido no leilão para este nível.",
        "Nessun consumabile noto all'asta per questo livello.") or "")
end

-- Les lignes cochées vont dans la liste du personnage, but donjon ou raid
-- (qui remplace le précédent du même but).
local function AddToList(frame, mode)
    local list = frame.current
    if not list then
        return
    end
    local items = {}
    for _, supply in ipairs(list.supplies) do
        if not frame.unchecked[mode][supply.item] then
            items[#items + 1] = { item = supply.item, quantity = supply.quantity * frame.counts[mode] }
        end
    end
    if #items == 0 then
        return
    end
    local group = { goal = mode == "raid" and "r" or "d", items = items }
    ns.List.Add(group)
    ns.Print(format(T("ajouté à votre liste : %s (%d objets).", "added to your list: %s (%d items).",
        "zu Ihrer Liste hinzugefügt: %s (%d Gegenstände).", "añadido a tu lista: %s (%d objetos).",
        "adicionado à sua lista: %s (%d itens).", "aggiunto alla tua lista: %s (%d oggetti)."), ns.GoalLabel(group),
        #items))
end

-- Pied du volet : ce qui reste à acheter des lignes cochées, et le panier.
local function Footer(context)
    local frame = context.prepFrame
    local mode = Settings().mode or "dungeon"
    if not frame or not frame.current then
        return nil
    end
    local text = (frame.total or 0) > 0 and format("%s %s", T("À acheter :", "To buy:", "Zu kaufen:", "Por comprar:",
        "A comprar:", "Da comprare:"), ns.Money(frame.total)) or nil
    return text, { { icon = "add", tip = T("Ajouter les lignes cochées à ma liste", "Add the ticked lines to my list",
        "Angehakte Zeilen zu meiner Liste", "Añadir las líneas marcadas a mi lista",
        "Adicionar as linhas marcadas à minha lista", "Aggiungi le righe spuntate alla mia lista"),
        onClick = function() AddToList(frame, mode) end } }
end

ns.Views.prep = {
    icon = "dungeon",
    Title = function()
        return T("Donjon / Raid", "Dungeon / Raid", "Dungeon / Schlachtzug", "Mazmorra / Banda", "Masmorra / Raide",
            "Spedizione / Incursione")
    end,
    events = { "PRICES_CHANGED", "INVENTORY_CHANGED", "GEAR_CHANGED", "PLAN_CHANGED", "PROFESSION_CHANGED" },
    Build = function(parent, context)
        local frame = Build(parent, context)
        context.prepFrame = frame
        return frame
    end,
    Draw = Draw,
    Footer = Footer,
}
