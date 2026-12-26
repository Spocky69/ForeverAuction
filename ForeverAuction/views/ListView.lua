-- Forever Auction : vue Liste. La liste de courses par personnage (le
-- personnage connecté et « Autres » dépliés, les autres repliés), puis par
-- but, avec pour chaque objet le reste à acheter sur le besoin, son prix à
-- l'hôtel affiché, l'étoile et la poubelle. À l'hôtel des ventes, cliquer un
-- objet le propose à l'achat, avec ce qui manque.
local _, ns = ...
local T = ns.T
local Kit = ns.Kit

local format = string.format

-- Icône de chaque but, comme dans l'onglet Suivi de l'app.
local GOAL_ICONS = { g = "gear", c = "craft", d = "dungeon", r = "raid", o = "other" }

local function RemoveTip()
    return T("Retirer de la liste", "Remove from the list", "Aus der Liste entfernen", "Quitar de la lista",
        "Remover da lista", "Togli dalla lista")
end

-- Étoile d'un objet : pleine et dorée quand il est suivi.
function ns.StarAction(item)
    local followed = ns.List.IsFollowed(item)
    return {
        icon = followed and "star" or "star_off",
        color = followed and Kit.GOLD or Kit.DIM,
        tip = followed and T("Ne plus suivre", "Unfollow", "Nicht mehr verfolgen", "Dejar de seguir",
            "Deixar de seguir", "Non seguire più")
            or T("Suivre", "Follow", "Verfolgen", "Seguir", "Seguir", "Segui"),
        onClick = function() ns.List.SetFollowed(item, not followed) end,
    }
end

-- Une ligne d'objet, en clair : une coche verte quand le personnage a tout
-- (nom grisé, sans prix) ; sinon le panier, le nombre à acheter et son prix.
-- L'infobulle détaille le besoin et ce qui est déjà là.
local function ItemNeed(entry, line)
    if line.remaining == 0 then
        entry.tag, entry.tagColor = "check", Kit.GREEN
        entry.text = ns.GREY .. entry.text .. "|r"
    else
        entry.tag, entry.tagColor = "list", Kit.GOLD
        entry.count = "× " .. ns.Count(line.remaining)
        entry.amount = line.total and ns.Money(line.total) or (ns.GREY .. "?|r")
    end
    entry.tooltip = function(tooltip)
        if line.remaining == 0 then
            tooltip:AddLine(format(T("Vous avez tout : %s sur %s.", "You have it all: %s of %s.",
                "Alles da: %s von %s.", "Lo tienes todo: %s de %s.", "Você tem tudo: %s de %s.",
                "Hai tutto: %s su %s."), ns.Count(line.own), ns.Count(line.need)), 0.25, 1, 0.25)
        else
            tooltip:AddLine(format(T("À acheter : %s (il en faut %s, vous en avez %s).",
                "To buy: %s (%s needed, you have %s).", "Zu kaufen: %s (%s nötig, Sie haben %s).",
                "Por comprar: %s (hacen falta %s, tienes %s).", "A comprar: %s (precisa de %s, você tem %s).",
                "Da comprare: %s (ne servono %s, ne hai %s)."), ns.Count(line.remaining), ns.Count(line.need),
                ns.Count(line.own)), 1, 0.82, 0)
        end
        if line.others > 0 then
            tooltip:AddLine(format(T("Sur vos autres personnages : %s", "On your other characters: %s",
                "Bei Ihren anderen Charakteren: %s", "En tus otros personajes: %s", "Nos seus outros personagens: %s",
                "Sui tuoi altri personaggi: %s"), ns.Count(line.others)), 0.6, 0.8, 1)
        end
    end
    return entry
end

local function Rows(context)
    local out, buy = {}, context.buy
    for _, section in ipairs(ns.ShoppingModel()) do
        local open = context.IsOpen(section.key, section.isMe or section.character == nil)
        out[#out + 1] = { key = section.key, indent = 0, fold = open,
            text = "|cffffd100" .. (section.character or T("Autres", "Others", "Andere", "Otros", "Outros", "Altri"))
                .. "|r",
            amount = section.total > 0 and ns.Money(section.total) or nil,
            onClick = function() context.ToggleFold(section.key, open) end }
        if open then
            for _, group in ipairs(section.groups) do
                local groupOpen = context.IsOpen(group.key, true)
                out[#out + 1] = { key = group.key, indent = 1, fold = groupOpen, icon = GOAL_ICONS[group.goal] or "other",
                    iconColor = Kit.GOLD, text = "|cffe6cc80" .. group.label .. "|r",
                    amount = group.total > 0 and ns.Money(group.total) or nil,
                    actions = { { icon = "trash", color = Kit.DIM, tip = RemoveTip(),
                        onClick = function() ns.List.RemoveGroup(group.listKey) end } },
                    onClick = function() context.ToggleFold(group.key, groupOpen) end }
                if groupOpen then
                    for _, line in ipairs(group.lines) do
                        local item = line.item
                        out[#out + 1] = ItemNeed({ indent = 2, item = item, line = line, text = ns.ItemLabel(item),
                            actions = { { icon = "trash", color = Kit.DIM, tip = RemoveTip(),
                                onClick = function() ns.List.RemoveItem(group.listKey, item) end }, ns.StarAction(item) },
                            onClick = buy and function() buy(item, line.need, line.own) end }, line)
                    end
                end
            end
        end
    end
    return out
end

-- Ce que font les deux icônes du pied : une ligne, deux, ou le nom seul.
local function AppNote()
    local lead = T("Communique avec l'app", "Works with the", "Kommuniziert mit der", "Se comunica con la app",
        "Comunica com o app", "Comunica con l'app")
    local name = T("Forever Auction (Android)", "Forever Auction app (Android)", "Forever-Auction-App (Android)",
        "Forever Auction (Android)", "Forever Auction (Android)", "Forever Auction (Android)")
    return { lead .. " " .. name, lead .. "\n" .. name, (name:gsub(" %(", "\n(")) }
end

ns.Views.list = {
    icon = "list",
    Title = function()
        return T("Liste", "List", "Liste", "Lista", "Lista", "Lista")
    end,
    events = { "LIST_CHANGED", "PRICES_CHANGED", "INVENTORY_CHANGED" },
    Rows = Rows,
    Empty = function()
        if not ns.APP_LINK then
            return T("Liste vide : ajoutez une recette depuis la fenêtre des métiers.",
                "Empty list: add a recipe from the professions window.",
                "Leere Liste: Fügen Sie ein Rezept im Berufsfenster hinzu.",
                "Lista vacía: añade una receta desde la ventana de profesiones.",
                "Lista vazia: adicione uma receita pela janela de profissões.",
                "Lista vuota: aggiungi una ricetta dalla finestra delle professioni.")
        end
        return T("Liste vide : ajoutez une recette depuis la fenêtre des métiers, ou importez la liste de l'app.",
            "Empty list: add a recipe from the professions window, or import the app's list.",
            "Leere Liste: Fügen Sie ein Rezept im Berufsfenster hinzu oder importieren Sie die Liste der App.",
            "Lista vacía: añade una receta desde la ventana de profesiones o importa la lista de la app.",
            "Lista vazia: adicione uma receita pela janela de profissões ou importe a lista do app.",
            "Lista vuota: aggiungi una ricetta dalla finestra delle professioni o importa la lista dell'app.")
    end,
    Footer = function()
        local total = ns.ShoppingTotal()
        local text = total > 0 and format("%s %s", T("À acheter :", "To buy:", "Zu kaufen:", "Por comprar:",
            "A comprar:", "Da comprare:"), ns.Money(total)) or nil
        if not ns.APP_LINK then
            return text
        end
        return text, {
            { icon = "import", tip = T("Importer la liste de l'app Forever Auction (Android)",
                "Import the list of the Forever Auction app (Android)",
                "Liste der Forever-Auction-App (Android) importieren",
                "Importar la lista de la app Forever Auction (Android)",
                "Importar a lista do app Forever Auction (Android)",
                "Importa la lista dell'app Forever Auction (Android)"), onClick = ns.ShowImport },
            { icon = "phone", tip = T("Envoyer ce personnage et sa liste à l'app Forever Auction (Android), par QR code",
                "Send this character and their list to the Forever Auction app (Android), by QR code",
                "Diesen Charakter und seine Liste per QR-Code an die Forever-Auction-App (Android) senden",
                "Enviar este personaje y su lista a la app Forever Auction (Android), por código QR",
                "Enviar este personagem e a lista dele para o app Forever Auction (Android), por QR code",
                "Invia questo personaggio e la sua lista all'app Forever Auction (Android), con un codice QR"), onClick = ns.ShowAppLink },
        }, AppNote()
    end,
}
