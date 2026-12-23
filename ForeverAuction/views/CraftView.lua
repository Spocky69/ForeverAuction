-- Forever Auction : vue Métiers. Quatre modes, en onglets (le choisi montre
-- son nom) : Coût par point (ouvert d'abord : composants divisés par la
-- chance de monter, sans revente), Coût avec revente (une fabrication,
-- composants moins la vente à l'HV), Rentable en achetant les composants, et
-- Rentable avec les composants déjà en sac. Les colonnes ont leur titre.
--
-- Une ligne par recette : l'objet fabriqué, son nom à la couleur de sa
-- difficulté, les chiffres du mode, le panier. La recette regardée est en tête
-- et dépliée : ses composants (possédé / besoin, rouge s'il en manque ; leur
-- prix, grisé chez le marchand), sa revente et le nombre de fabrications.
-- Aux métiers, c'est la recette choisie dans la fenêtre du jeu ; ailleurs,
-- celle qu'on clique. Les recettes viennent des métiers notés (model/
-- Crafting.lua) : la vue sert aussi à l'hôtel des ventes, fenêtre fermée. Un
-- métier jamais ouvert a son bouton, qui ouvre sa fenêtre dans le jeu (le
-- jeu ne donne ses recettes que fenêtre ouverte).
local _, ns = ...
local T = ns.T
local Kit = ns.Kit

local format = string.format

-- Couleurs des recettes dans le jeu : orange, jaune, vert, gris.
local DIFFICULTY_COLORS = { [0] = "|cffff8040", [1] = "|cffffff00", [2] = "|cff40c040", [3] = "|cff808080" }
local MODE_ICONS = { progress = "up", resale = "sell", profit = "budget", sale = "other" }

local LIST_TOP = -64      -- les lignes, sous le métier, les modes et les titres des colonnes
local HEADS_TOP = -50

-- Nom court du mode (sur son onglet).
local function ModeLabel(mode)
    if mode == "progress" then
        return T("Coût par point", "Cost per point", "Kosten pro Punkt", "Coste por punto", "Custo por ponto",
            "Costo per punto")
    elseif mode == "resale" then
        return T("Coût avec revente", "Cost with resale", "Kosten mit Weiterverkauf", "Coste con reventa",
            "Custo com revenda", "Costo con rivendita")
    elseif mode == "profit" then
        return T("Rentable, composants achetés", "Profit, reagents bought", "Gewinn, Materialien gekauft",
            "Rentable, componentes comprados", "Rentável, componentes comprados", "Redditizio, componenti comprati")
    end
    return T("Rentable, vos composants", "Profit, your reagents", "Gewinn, eigene Materialien",
        "Rentable, tus componentes", "Rentável, seus componentes", "Redditizio, i tuoi componenti")
end

-- Ce que compte le mode (infobulle de son onglet).
local function ModeTitle(mode)
    if mode == "progress" then
        return T("Coût par point : les composants d'une fabrication divisés par la chance de gagner un point, "
            .. "en moyenne. La revente n'est pas comptée.",
            "Cost per point: the reagents of one craft divided by the chance of a skill point, on average. "
            .. "Resale is not counted.",
            "Kosten pro Punkt: Materialien einer Herstellung geteilt durch die Chance auf einen Punkt, im Schnitt. "
            .. "Weiterverkauf nicht gezählt.",
            "Coste por punto: los componentes de una fabricación divididos por la probabilidad de ganar un punto, "
            .. "de media. La reventa no se cuenta.",
            "Custo por ponto: os componentes de uma fabricação divididos pela chance de ganhar um ponto, em média. "
            .. "A revenda não é contada.",
            "Costo per punto: i componenti di una fabbricazione divisi per la probabilità di un punto, in media. "
            .. "La rivendita non è contata.")
    elseif mode == "resale" then
        return T("Coût avec revente : les composants d'une fabrication moins la vente de l'objet à l'HV, "
            .. "commission déduite. Une seule fabrication : la chance de gagner un point n'est pas comptée. "
            .. "En vert, la fabrication rapporte.",
            "Cost with resale: the reagents of one craft minus the AH sale of the item, after the cut. "
            .. "One craft only: the chance of a skill point is not counted. Green: the craft earns gold.",
            "Kosten mit Weiterverkauf: Materialien einer Herstellung minus AH-Verkauf des Gegenstands, nach Gebühr. "
            .. "Nur eine Herstellung: die Chance auf einen Punkt zählt nicht. Grün: die Herstellung bringt Gold.",
            "Coste con reventa: los componentes de una fabricación menos la venta del objeto en subasta, "
            .. "comisión descontada. Una sola fabricación: no cuenta la probabilidad de punto. En verde, gana oro.",
            "Custo com revenda: os componentes de uma fabricação menos a venda do item no leilão, "
            .. "comissão descontada. Uma só fabricação: a chance de ponto não conta. Em verde, rende ouro.",
            "Costo con rivendita: i componenti di una fabbricazione meno la vendita dell'oggetto all'asta, "
            .. "commissione detratta. Una sola fabbricazione: la probabilità di un punto non conta. In verde, rende oro.")
    elseif mode == "profit" then
        return T("Le plus rentable en achetant les composants : vente à l'HV, commission déduite, moins tous "
            .. "les composants (au prix de l'HV ou du marchand).",
            "Most profitable when buying the reagents: AH sale after the cut, minus all reagents "
            .. "(at AH or vendor price).",
            "Am rentabelsten beim Kauf der Materialien: AH-Verkauf nach Gebühr, minus aller Materialien "
            .. "(AH- oder Händlerpreis).",
            "Lo más rentable comprando los componentes: venta en subasta con comisión descontada, menos todos "
            .. "los componentes (precio de subasta o de vendedor).",
            "O mais rentável comprando os componentes: venda no leilão menos a comissão, menos todos "
            .. "os componentes (preço do leilão ou do vendedor).",
            "Il più redditizio comprando i componenti: vendita all'asta meno la commissione, meno tutti "
            .. "i componenti (prezzo d'asta o del mercante).")
    end
    return T("Le plus rentable avec vos composants : vente à l'HV, commission déduite, moins seulement ceux "
        .. "qui vous manquent (ceux des sacs, de la banque et du courrier ne coûtent rien).",
        "Most profitable with your reagents: AH sale after the cut, minus only the reagents you are missing "
        .. "(those in bags, bank and mail cost nothing).",
        "Am rentabelsten mit eigenen Materialien: AH-Verkauf nach Gebühr, minus nur der fehlenden "
        .. "(die in Taschen, Bank und Post kosten nichts).",
        "Lo más rentable con tus componentes: venta en subasta con comisión descontada, menos solo los que "
        .. "te faltan (los de bolsas, banco y correo no cuestan nada).",
        "O mais rentável com seus componentes: venda no leilão menos a comissão, menos só os que faltam "
        .. "(os das bolsas, banco e correio não custam nada).",
        "Il più redditizio con i tuoi componenti: vendita all'asta meno la commissione, meno solo quelli "
        .. "che ti mancano (quelli in borse, banca e posta non costano nulla).")
end

-- Titres des colonnes quantité et montant du mode.
local function Heads(mode)
    local chance = T("Chance", "Chance", "Chance", "Probab.", "Chance", "Probab.")
    if mode == "progress" then
        return chance, T("Coût / point", "Cost / point", "Kosten / Punkt", "Coste / punto", "Custo / ponto",
            "Costo / punto")
    elseif mode == "resale" then
        return chance, T("Par fabrication", "Per craft", "Pro Herstellung", "Por fabricación", "Por fabricação",
            "Per fabbricazione")
    end
    local gain = T("Gain", "Gain", "Gewinn", "Ganancia", "Ganho", "Guadagno")
    if mode == "profit" then
        return T("Vente nette", "Net sale", "Nettoverkauf", "Venta neta", "Venda líquida", "Vendita netta"), gain
    end
    return T("À acheter", "To buy", "Zu kaufen", "Por comprar", "A comprar", "Da comprare"), gain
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
    elseif mode == "resale" then
        if not row.net then
            return nil
        end
        -- Rouge : ce que coûte une fabrication ; vert : ce qu'elle rapporte. Gris : sans prix à l'HV, pas de revente.
        if not row.value.saleNet then
            return ns.GREY .. "- " .. ns.Money(row.net) .. " ?|r"
        end
        return ns.Signed(-row.net)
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

-- Chiffre de la colonne quantité dans le mode : la chance de monter, la vente
-- nette, ou les composants qui manquent (une coche verte : tout est en sac).
local function Count(row, mode)
    if ns.LevelingMode(mode) then
        return ChanceText(row)
    elseif mode == "profit" then
        return row.value.saleNet and ns.Money(row.value.saleNet) or nil
    end
    if not row.saleOwned then
        return nil
    end
    return (row.missingCost or 0) > 0 and ns.Money(row.missingCost) or Kit.Inline("check", 12, Kit.GREEN)
end

local function InCombat()
    return InCombatLockdown and InCombatLockdown() or false
end

local function CombatText()
    return T("ouvrir un métier : hors combat seulement.", "opening a profession: out of combat only.",
        "Beruf öffnen: nur außerhalb des Kampfes.", "abrir una profesión: solo fuera de combate.",
        "abrir uma profissão: só fora de combate.", "aprire una professione: solo fuori combattimento.")
end

local function OpenTip(name)
    return format(T("Ouvre %s dans le jeu : l'addon note ses recettes.",
        "Opens %s in the game: the addon notes its recipes.", "Öffnet %s im Spiel: Das Addon notiert die Rezepte.",
        "Abre %s en el juego: el addon anota sus recetas.", "Abre %s no jogo: o addon anota as receitas.",
        "Apre %s nel gioco: l'addon annota le ricette."), name)
end

-- Ce que le chat dit quand le bouton sûr n'a pas pu se poser (en combat surtout).
local function OpenFallback(name)
    if InCombat() then
        ns.Print(CombatText())
    else
        ns.Print(format(T("%s : ouvrez-le une fois depuis les métiers du jeu.",
            "%s: open it once from the game's professions.", "%s: einmal über die Berufe des Spiels öffnen.",
            "%s: ábrela una vez desde las profesiones del juego.", "%s: abra uma vez pelas profissões do jogo.",
            "%s: aprila una volta dalle professioni del gioco."), name))
    end
end

-- Boutons « Ouvrir … » sous le texte d'une vue vide : au survol, hors combat,
-- le bouton sûr du jeu se pose dessus et lance le sort du métier.
local OPEN_BUTTONS = 6

local function OpenButton(frame, i)
    local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    button:SetSize(220, 24)
    button:SetPoint("TOP", i == 1 and frame.empty or frame.opens[i - 1], "BOTTOM", 0, i == 1 and -12 or -4)
    button:SetScript("OnEnter", function(self)
        if not Kit.SecureOver(self, self.action, self.tip) then
            Kit.ShowTip(self, self.tip)
        end
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnClick", function(self) OpenFallback(self.name) end)
    button:Hide()
    return button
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
    local tabs = {}
    for _, mode in ipairs(ns.CRAFT_MODES) do
        tabs[#tabs + 1] = { name = mode, icon = MODE_ICONS[mode], title = function() return ModeLabel(mode) end,
            tip = function() return ModeTitle(mode) end }
    end
    frame.tabs = Kit.Tabs(frame, tabs, function(mode)
        Settings().mode = mode
        frame.list.offset = 0
        context.Refresh()
    end, 0, -24)
    frame.modes = frame.tabs.buttons
    frame.countHead = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    frame.amountHead = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    frame.list = Kit.Rows(frame, 48, width, 0, LIST_TOP)
    frame.empty = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.empty:SetPoint("TOP", frame, "TOP", 0, LIST_TOP - 16)
    frame.empty:SetWidth(width - 30)
    frame.opens = {}
    for i = 1, OPEN_BUTTONS do
        frame.opens[i] = OpenButton(frame, i)
    end
    frame.menu = Kit.Menu(frame, 240)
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
        count = Count(row, mode),
        amount = Figure(row, mode),
        tooltip = mode == "resale" and not row.value.saleNet and function(tooltip)
            tooltip:AddLine(T("Pas de prix à l'HV pour cet objet : compté sans revente.",
                "No AH price for this item: counted without resale.",
                "Kein AH-Preis für diesen Gegenstand: ohne Weiterverkauf gezählt.",
                "Sin precio en subasta para este objeto: contado sin reventa.",
                "Sem preço no leilão para este item: contado sem revenda.",
                "Nessun prezzo all'asta per questo oggetto: contato senza rivendita."), 0.6, 0.8, 1)
        end or nil,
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
        return T("Le jeu ne donne les recettes d'un métier que sa fenêtre ouverte : ouvrez-la une fois, "
            .. "l'addon note ce que vous savez fabriquer.",
            "The game only gives a profession's recipes while its window is open: open it once, "
            .. "the addon notes what you can craft.",
            "Das Spiel gibt die Rezepte eines Berufs nur bei offenem Fenster: Öffnen Sie es einmal, "
            .. "das Addon notiert, was Sie herstellen können.",
            "El juego solo da las recetas de una profesión con su ventana abierta: ábrela una vez, "
            .. "el addon anota lo que sabes fabricar.",
            "O jogo só dá as receitas de uma profissão com a janela aberta: abra uma vez, "
            .. "o addon anota o que você sabe fabricar.",
            "Il gioco dà le ricette di una professione solo a finestra aperta: aprila una volta, "
            .. "l'addon annota ciò che sai fabbricare.")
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
    elseif ns.LevelingMode(mode) then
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
-- Métiers du personnage pas encore notés : jamais ouverts, ou notés par la 0.6.
local function Unnoted()
    local out = {}
    for _, profession in ipairs(ns.CharacterProfessions()) do
        if not ns.ProfessionNoted(profession) then
            out[#out + 1] = profession
        end
    end
    return out
end

-- Boutons d'une vue vide, hors de la fenêtre des métiers : les métiers à
-- ouvrir (seulement celui affiché s'il n'est noté qu'à moitié) ; si le jeu
-- ne les donne pas, le livre des métiers du jeu (son bouton du micro-menu).
local function OpenActions(list, name)
    local all, shown = Unnoted(), {}
    for _, profession in ipairs(all) do
        if not list or profession.name == name then
            shown[#shown + 1] = profession
        end
    end
    local out = {}
    for _, profession in ipairs(#shown > 0 and shown or all) do
        out[#out + 1] = { name = profession.name, icon = profession.icon, tip = OpenTip(profession.name),
            label = format(T("Ouvrir %s", "Open %s", "%s öffnen", "Abrir %s", "Abrir %s", "Apri %s"), profession.name),
            action = { type = "spell", spell = profession.spell } }
    end
    local book = _G.ProfessionMicroButton
    if #out == 0 and book then
        local label = T("Ouvrir les métiers du jeu", "Open the game's professions", "Berufe des Spiels öffnen",
            "Abrir las profesiones del juego", "Abrir as profissões do jogo", "Apri le professioni del gioco")
        out[1] = { name = label, label = label, action = { type = "click", clickbutton = book },
            tip = T("Choisissez-y un métier : l'addon note ses recettes.",
                "Pick a profession there: the addon notes its recipes.",
                "Wählen Sie dort einen Beruf: Das Addon notiert die Rezepte.",
                "Elige ahí una profesión: el addon anota sus recetas.",
                "Escolha ali uma profissão: o addon anota as receitas.",
                "Scegli lì una professione: l'addon ne annota le ricette.") }
    end
    return out
end

local function ProfessionMenu(current, context)
    local entries = {}
    local listed = {}
    for _, name in ipairs(MenuNames(current)) do
        listed[name] = true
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
    -- Les métiers jamais ouverts : leur ligne ouvre leur fenêtre dans le jeu
    -- (aux métiers, l'onglet du jeu posé dessus ; ailleurs, le bouton sûr).
    for _, profession in ipairs(Unnoted()) do
        local name = profession.name
        if not listed[name] then
            local entry = { icon = "craft", iconColor = Kit.DIM, tip = OpenTip(name),
                text = format("%s  %s%s|r", name, ns.GREY, T("à ouvrir une fois", "open it once", "einmal öffnen",
                    "ábrela una vez", "abra uma vez", "aprila una volta")) }
            if context.live then
                entry.clickFrame = ns.ProfessionTab(name)
                entry.onFrameClick = function() Settings().profession = name end
                entry.onClick = function() ns.Print(InCombat() and CombatText() or ns.ClickTabText(name)) end
            else
                entry.secure = { type = "spell", spell = profession.spell }
                entry.onSecureClick = function() Settings().profession = name end
                entry.onClick = function() OpenFallback(name) end
            end
            entries[#entries + 1] = entry
        end
    end
    return entries
end

local function Draw(frame, context)
    local settings = Settings()
    local mode = MODE_ICONS[settings.mode or ""] and settings.mode or "progress"
    local name = ProfessionName(context)
    local list = name and ns.CraftList(name, mode)

    frame.profession.text:SetText(list and format("%s  %s%d / %d|r", name, ns.GREY, list.level or 0, list.max or 0)
        or T("Métiers", "Professions", "Berufe", "Profesiones", "Profissões", "Professioni"))
    frame.profession:SetScript("OnClick", function(button) frame.menu:Toggle(button, ProfessionMenu(name, context)) end)
    frame.tabs:Select(mode)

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
            rows[#rows + 1] = { indent = 0, text = ns.GREY .. format(ns.LevelingMode(mode)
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

    -- Titres des colonnes, au-dessus des chiffres des recettes (la barre de
    -- défilement, quand elle est là, décale les lignes vers la gauche).
    local heads = list and list.complete and not list.capped and #list.rows > 0
    local countHead, amountHead = Heads(mode)
    local room = frame.list.room or 0
    frame.countHead:ClearAllPoints()
    frame.countHead:SetPoint("TOPRIGHT", frame, "TOPRIGHT", Kit.COUNT_RIGHT - room, HEADS_TOP)
    frame.countHead:SetText(heads and countHead or "")
    frame.amountHead:ClearAllPoints()
    frame.amountHead:SetPoint("TOPRIGHT", frame, "TOPRIGHT", Kit.AMOUNT_RIGHT - room, HEADS_TOP)
    frame.amountHead:SetText(heads and amountHead or "")

    -- Rien de noté, hors de la fenêtre des métiers : un bouton par métier à ouvrir.
    local opens = (not context.live and #rows == 0 and not (list and list.complete)) and OpenActions(list, name) or {}
    for i, button in ipairs(frame.opens) do
        local open = opens[i]
        if open then
            button.name, button.action, button.tip = open.name, open.action, open.tip
            button:SetText((open.icon and format("|T%s:16|t  ", open.icon) or "") .. open.label)
            button:Show()
        else
            button.action = nil
            button:Hide()
        end
    end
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
