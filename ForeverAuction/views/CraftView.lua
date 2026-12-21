-- Forever Auction : vue Métiers. Les trois modes de l'onglet Métiers de
-- l'app, en icônes : Progression (ouvert d'abord : le moins cher par point
-- de compétence), Rentabilité (bénéfice net de commission) et Vente (produit
-- net, composants déjà en sac).
--
-- Une ligne par recette : l'objet fabriqué, son nom à la couleur de sa
-- difficulté, le chiffre du mode, le panier. La recette regardée est en tête
-- et dépliée : ses composants (possédé / besoin, rouge s'il en manque ; leur
-- prix, grisé chez le marchand), sa revente et le nombre de fabrications.
-- Aux métiers, c'est la recette choisie dans la fenêtre du jeu ; ailleurs,
-- celle qu'on clique. Les recettes viennent des métiers notés (model/
-- Crafting.lua) : la vue sert aussi à l'hôtel des ventes, fenêtre fermée.
local _, ns = ...
local T = ns.T
local Kit = ns.Kit

local format = string.format

-- Couleurs des recettes dans le jeu : orange, jaune, vert, gris.
local DIFFICULTY_COLORS = { [0] = "|cffff8040", [1] = "|cffffff00", [2] = "|cff40c040", [3] = "|cff808080" }
local MODE_ICONS = { progress = "up", profit = "budget", sale = "sell" }

local function ModeTitle(mode)
    if mode == "progress" then
        return T("Progression : le moins cher par point de compétence", "Leveling: cheapest per skill point",
            "Aufstieg: am günstigsten pro Fertigkeitspunkt", "Progresión: lo más barato por punto de habilidad",
            "Progressão: o mais barato por ponto de perícia", "Progressione: il meno caro per punto di abilità")
    elseif mode == "profit" then
        return T("Rentabilité : vente à l'HV, commission déduite, moins les composants",
            "Profit: AH sale, minus the cut and the reagents",
            "Gewinn: AH-Verkauf abzüglich Gebühr und Materialien",
            "Rentabilidad: venta en subasta, menos la comisión y los componentes",
            "Rentabilidade: venda no leilão, menos a comissão e os componentes",
            "Redditività: vendita all'asta, meno la commissione e i componenti")
    end
    return T("Vente : ce que rapporte l'objet à l'HV, commission déduite, moins les composants qui vous manquent",
        "Sale: what the item brings at the AH, minus the cut and the reagents you are missing",
        "Verkauf: was der Gegenstand im AH einbringt, abzüglich Gebühr und fehlender Materialien",
        "Venta: lo que aporta el objeto en subasta, menos la comisión y los componentes que te faltan",
        "Venda: o que o item rende no leilão, menos a comissão e os componentes que faltam",
        "Vendita: quanto rende l'oggetto all'asta, meno la commissione e i componenti che ti mancano")
end

local function Settings()
    ForeverAuctionCharDB = ForeverAuctionCharDB or {}
    ForeverAuctionCharDB.craft = ForeverAuctionCharDB.craft or { mode = "progress" }
    return ForeverAuctionCharDB.craft
end

-- Métier affiché : celui de la fenêtre des métiers ouverte, sinon le dernier
-- choisi, sinon le premier noté.
-- Métiers du menu : ceux notés qui ont un nom et des recettes (la récolte,
-- comme le dépeçage, n'en a pas), plus celui affiché.
local function MenuNames(current)
    local names = {}
    for name, profession in pairs(ns.MyProfessions()) do
        if name ~= "" and (name == current or next(profession.recipes or {}) ~= nil) then
            names[#names + 1] = name
        end
    end
    table.sort(names)
    return names
end

local function ProfessionName(context)
    local live = context.live and ns.Profession()
    if live then
        Settings().profession = live.name
        return live.name
    end
    local professions = ns.MyProfessions()
    local chosen = Settings().profession
    if chosen and chosen ~= "" and professions[chosen] then
        return chosen
    end
    return MenuNames(nil)[1]
end

-- Chiffre d'une recette dans le mode.
local function Figure(row, mode)
    if mode == "progress" then
        if not row.perPoint then
            return nil
        end
        return (row.estimated and "~ " or "") .. ns.Money(row.perPoint) .. ns.GREY .. T(" / pt", " / pt", " / Pkt.",
            " / pto", " / pt", " / pt") .. "|r"
    elseif mode == "sale" then
        if row.saleOwned then
            return ns.Signed(row.saleOwned)
        end
        return row.value.saleNet and (ns.GREY .. ns.Money(row.value.saleNet) .. " ?|r") or nil
    end
    if row.value.gain then
        return ns.Signed(row.value.gain)
    end
    return row.value.cost > 0 and (ns.GREY .. ns.Money(row.value.cost) .. " ?|r") or nil
end

-- Chance de monter, en pour cent, de la couleur de la recette.
local function ChanceText(row)
    if not row.chance or row.chance <= 0 then
        return nil
    end
    local color = row.chance >= 1 and "|cffff8040" or (row.chance >= 0.5 and "|cffffff00" or "|cff40c040")
    return color .. (row.estimated and "~" or "") .. format("%d %%", math.floor(row.chance * 100 + 0.5)) .. "|r"
end

local function Build(parent, context)
    local width = parent.width or 336
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints()
    frame.width = width   -- la liste suit la largeur du volet
    frame.crafts = {}  -- fabrications par recette, pour cette session
    frame.state = {}   -- focus : la dernière recette cliquée
    frame.profession = Kit.MenuButton(frame, 190, "craft")
    frame.profession:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    frame.modes = {}
    for i, mode in ipairs(ns.CRAFT_MODES) do
        local button = Kit.IconButton(frame, 18)
        button:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(#ns.CRAFT_MODES - i) * 24, -1)
        frame.modes[mode] = button
    end
    frame.list = Kit.Rows(frame, 48, width, 0, -26)
    frame.empty = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.empty:SetPoint("TOP", frame, "TOP", 0, -60)
    frame.empty:SetWidth(width - 30)
    frame.menu = Kit.Menu(frame, 220)
    return frame
end

-- Lignes dépliées d'une recette : composants, revente, fabrications.
local function Details(frame, context, row, out)
    local recipe = row.recipe
    local crafts = frame.crafts[recipe] or 1
    for _, reagent in ipairs(row.value.reagents) do
        local item = reagent.item
        local need = reagent.quantity * crafts
        local own = ns.Owned(nil, item)
        local enough = own >= need
        out[#out + 1] = {
            indent = 1, item = item, text = ns.ItemLabel(item),
            count = (enough and ns.GREEN or ns.RED) .. format("%s / %s", ns.Count(own), ns.Count(need)) .. "|r",
            amount = reagent.unit and ((reagent.source == "vendor" and ns.GREY or "") .. ns.Money(reagent.unit * need)
                .. "|r") or (ns.GREY .. "?|r"),
            tooltip = function(tooltip)
                if reagent.source == "vendor" then
                    tooltip:AddLine(T("Chez le marchand, moins cher qu'à l'HV.", "From a vendor, cheaper than the AH.",
                        "Beim Händler, günstiger als im AH.", "Del vendedor, más barato que en subasta.",
                        "Do vendedor, mais barato que no leilão.", "Dal mercante, meno caro che all'asta."), 0.6, 0.8, 1)
                end
            end,
            onClick = context.search and function() context.search(item) end,
        }
    end
    local value = row.value
    out[#out + 1] = {
        indent = 1, icon = "sell", iconColor = Kit.DIM,
        text = ns.GREY .. T("Revente à l'HV", "AH resale", "Weiterverkauf im AH", "Reventa en subasta",
            "Revenda no leilão", "Rivendita all'asta") .. "|r",
        count = value.product and (ns.GREY .. ns.Money(value.product) .. "|r") or nil,
        amount = value.gain and ns.Signed(value.gain) or (ns.GREY .. "-|r"),
        tip = T("Prix de l'objet fabriqué à l'HV, et le gain si vendu : commission déduite, moins les composants.",
            "AH price of the crafted item, and the gain if sold: minus the cut and the reagents.",
            "AH-Preis des Hergestellten und der Gewinn bei Verkauf: abzüglich Gebühr und Materialien.",
            "Precio en subasta de lo fabricado y la ganancia si se vende: menos la comisión y los componentes.",
            "Preço no leilão do item fabricado e o ganho se vendido: menos a comissão e os componentes.",
            "Prezzo all'asta dell'oggetto e il guadagno se venduto: meno la commissione e i componenti."),
    }
    local function SetCrafts(n)
        frame.crafts[recipe] = math.max(1, math.min(999, n))
        context.Refresh()
    end
    out[#out + 1] = {
        indent = 1, icon = "craft", iconColor = Kit.DIM,
        text = ns.GREY .. T("Fabrications", "Crafts", "Herstellungen", "Fabricaciones", "Fabricações",
            "Fabbricazioni") .. "|r",
        amount = format("× %d", crafts),
        actions = {
            { icon = "plus", color = Kit.GOLD, tip = T("Une de plus", "One more", "Eine mehr", "Una más", "Mais uma",
                "Una in più"), onClick = function() SetCrafts(crafts + 1) end },
            { icon = "minus", color = Kit.DIM, tip = T("Une de moins", "One less", "Eine weniger", "Una menos",
                "Uma a menos", "Una in meno"), onClick = function() SetCrafts(crafts - 1) end },
        },
    }
end

local function RecipeRow(frame, context, row, mode, open, focus)
    local recipe = row.recipe
    local crafts = frame.crafts[recipe] or 1
    return {
        key = "r:" .. recipe, indent = 0, fold = open, item = row.parts.output,
        text = (DIFFICULTY_COLORS[row.difficulty] or "") .. (row.name or ("#" .. recipe)) .. "|r",
        count = mode == "progress" and ChanceText(row) or nil,
        amount = Figure(row, mode),
        tag = focus and "check" or nil, tagColor = Kit.GOLD,
        actions = { { icon = "add", color = Kit.GOLD,
            tip = format(T("Ajouter les composants de %d fabrication(s) à ma liste",
                "Add the reagents of %d craft(s) to my list", "Materialien für %d Herstellung(en) zu meiner Liste",
                "Añadir los componentes de %d fabricación(es) a mi lista",
                "Adicionar os componentes de %d fabricação(ões) à minha lista",
                "Aggiungi i componenti di %d fabbricazione/i alla mia lista"), crafts),
            onClick = function() ns.AddRecipeToList(recipe, crafts) end } },
        -- Cliquer déplie ou replie la recette là où elle est ; en la dépliant,
        -- elle devient la recette regardée (et choisie dans la fenêtre du jeu).
        onClick = function()
            if not open then
                frame.state.focus = recipe
                if context.live and C_TradeSkillUI.OpenRecipe then
                    C_TradeSkillUI.OpenRecipe(recipe)
                end
            end
            context.ToggleFold("r:" .. recipe, open)
        end,
    }
end

local function EmptyText(list, mode)
    if not list then
        return T("Ouvrez une fois la fenêtre d'un métier : l'addon note ce que vous savez fabriquer.",
            "Open a profession window once: the addon notes what you can craft.",
            "Öffnen Sie einmal ein Berufsfenster: Das Addon notiert, was Sie herstellen können.",
            "Abre una vez la ventana de una profesión: el addon anota lo que sabes fabricar.",
            "Abra uma vez a janela de uma profissão: o addon anota o que você sabe fabricar.",
            "Apri una volta la finestra di una professione: l'addon annota ciò che sai fabbricare.")
    elseif not list.complete then
        return T("Ouvrez une fois la fenêtre de ce métier pour noter ses recettes.",
            "Open this profession's window once to note its recipes.",
            "Öffnen Sie einmal das Fenster dieses Berufs, um seine Rezepte zu notieren.",
            "Abre una vez la ventana de esta profesión para anotar sus recetas.",
            "Abra uma vez a janela desta profissão para anotar suas receitas.",
            "Apri una volta la finestra di questa professione per annotarne le ricette.")
    elseif list.capped then
        return T("Compétence au maximum : voyez un maître du métier pour continuer à monter.",
            "Skill at its cap: visit a profession trainer to keep leveling.",
            "Fertigkeit am Maximum: Besuchen Sie einen Berufslehrer, um weiter aufzusteigen.",
            "Habilidad al máximo: visita a un instructor de la profesión para seguir subiendo.",
            "Perícia no máximo: visite um instrutor da profissão para continuar subindo.",
            "Abilità al massimo: vai da un istruttore della professione per continuare a salire.")
    elseif mode == "progress" then
        return T("Aucune recette connue ne donne de point en ce moment (grises ou sans prix).",
            "No known recipe gives a point right now (grey or without price).",
            "Kein bekanntes Rezept gibt derzeit einen Punkt (grau oder ohne Preis).",
            "Ninguna receta conocida da puntos ahora (grises o sin precio).",
            "Nenhuma receita conhecida dá ponto agora (cinza ou sem preço).",
            "Nessuna ricetta conosciuta dà punti ora (grigie o senza prezzo).")
    end
    return T("Aucun prix à l'HV pour ces recettes en ce moment.", "No AH price for these recipes right now.",
        "Derzeit keine AH-Preise für diese Rezepte.", "Ningún precio en subasta para estas recetas ahora.",
        "Nenhum preço no leilão para estas receitas agora.", "Nessun prezzo all'asta per queste ricette ora.")
end

-- Choisir un métier : fenêtre des métiers ouverte, l'onglet de ce métier (à
-- droite de la fenêtre du jeu) est posé, invisible, sur sa ligne du menu :
-- le clic du joueur est le sien (Kit.Menu ; le jeu refuse qu'un addon ouvre
-- un métier lui-même), et le volet suit. En combat ou sans onglet, le chat
-- dit quoi faire. Fenêtre fermée, le volet montre ce qui est noté.
local function ProfessionMenu(current, context)
    local entries = {}
    for _, name in ipairs(MenuNames(current)) do
        local profession = ns.MyProfessions()[name]
        local entry = { icon = name == current and "radio_on" or "radio_off", iconColor = Kit.GOLD,
            text = format("%s  %s%d / %d|r", name, ns.GREY, profession.level or 0, profession.max or 0) }
        if context.live and name ~= current then
            entry.clickFrame = ns.ProfessionTab(name)
            entry.onFrameClick = function()
                Settings().profession = name
                -- Diagnostic : la fenêtre du jeu a-t-elle changé de métier une seconde après ?
                C_Timer.After(1, function()
                    local now = ns.Profession()
                    ns.Trace("switch", { wanted = name, now = now and now.name or nil })
                end)
            end
            entry.onClick = function()
                if InCombatLockdown and InCombatLockdown() then
                    ns.Print(T("changer de métier : hors combat seulement.",
                        "switching professions: out of combat only.", "Beruf wechseln: nur außerhalb des Kampfes.",
                        "cambiar de profesión: solo fuera de combate.", "trocar de profissão: só fora de combate.",
                        "cambiare professione: solo fuori combattimento."))
                else
                    ns.Print(ns.ClickTabText(name))
                end
            end
        else
            entry.onClick = function()
                Settings().profession = name
                ns.Emit("PROFESSION_CHANGED")
            end
        end
        entries[#entries + 1] = entry
    end
    return entries
end

local function Draw(frame, context)
    local settings = Settings()
    local mode = settings.mode or "progress"
    local name = ProfessionName(context)
    local list = name and ns.CraftList(name, mode)

    frame.profession.text:SetText(list and format("%s  %s%d / %d|r", name, ns.GREY, list.level or 0, list.max or 0)
        or T("Métiers", "Professions", "Berufe", "Profesiones", "Profissões", "Professioni"))
    frame.profession:SetScript("OnClick", function(button) frame.menu:Toggle(button, ProfessionMenu(name, context)) end)
    for _, m in ipairs(ns.CRAFT_MODES) do
        Kit.SetAction(frame.modes[m], { icon = MODE_ICONS[m], color = m == mode and Kit.GOLD or Kit.DIM,
            tip = ModeTitle(m), onClick = function()
                settings.mode = m
                frame.list.offset = 0
                context.Refresh()
            end })
        frame.modes[m].selected = m == mode
    end

    -- La recette regardée : celle de la fenêtre du jeu aux métiers, sinon la dernière cliquée.
    local focus = context.selected and context.selected() or frame.state.focus
    local rows = {}
    local focusAt
    if list and list.complete and not list.capped then
        -- Les recettes restent dans l'ordre du mode : la recette regardée se
        -- déplie là où elle est, la meilleure est dépliée d'office. Une recette
        -- dépliée le reste tant qu'on ne la replie pas : rien ne bouge au-dessus
        -- de celle qu'on regarde.
        if focus and context.IsOpen("r:" .. focus, nil) == nil then
            context.SetOpen("r:" .. focus, true)
        end
        for i, row in ipairs(list.rows) do
            local isFocus = row.recipe == focus
            local open = context.IsOpen("r:" .. row.recipe, i == 1)
            rows[#rows + 1] = RecipeRow(frame, context, row, mode, open, isFocus)
            if isFocus then
                focusAt = #rows
            end
            if open then
                Details(frame, context, row, rows)
            end
        end
        if list.hidden > 0 then
            rows[#rows + 1] = { indent = 0, text = ns.GREY .. format(mode == "progress"
                and T("%d recettes grises ou sans prix", "%d grey or unpriced recipes", "%d graue Rezepte oder ohne Preis",
                    "%d recetas grises o sin precio", "%d receitas cinza ou sem preço", "%d ricette grigie o senza prezzo")
                or T("%d recettes sans prix", "%d recipes without price", "%d Rezepte ohne Preis",
                    "%d recetas sin precio", "%d receitas sem preço", "%d ricette senza prezzo"), list.hidden) .. "|r" }
        end
    end
    -- Une autre recette choisie dans la fenêtre du jeu : la liste défile
    -- jusqu'à elle si elle est hors de vue (sans changer l'ordre).
    if focus ~= frame.state.shownFocus then
        frame.state.shownFocus = focus
        local shown = frame.list
        if focusAt and (focusAt <= shown.offset or focusAt > shown.offset + (shown.shown or 1)) then
            shown.offset = focusAt - 1
        end
    end
    frame.list:Set(rows)
    frame.empty:SetText(#rows == 0 and EmptyText(list, mode) or "")
end

-- Pied du volet : la commission déduite, sauf en Progression.
local function Footer()
    local mode = Settings().mode or "progress"
    if mode == "progress" then
        return nil
    end
    return ns.GREY .. format(T("Commission de l'HV : %d %% déduite", "AH cut: %d%% deducted",
        "AH-Gebühr: %d %% abgezogen", "Comisión de subasta: %d %% descontada", "Comissão do leilão: %d%% descontada",
        "Commissione d'asta: %d%% detratta"), math.floor(ns.AuctionCut() * 100 + 0.5)) .. "|r"
end

ns.Views.craft = {
    icon = "craft",
    Title = function()
        return T("Métiers", "Professions", "Berufe", "Profesiones", "Profissões", "Professioni")
    end,
    events = { "PROFESSION_CHANGED", "PRICES_CHANGED", "INVENTORY_CHANGED", "LIST_CHANGED" },
    Build = Build,
    Draw = Draw,
    Footer = Footer,
}
