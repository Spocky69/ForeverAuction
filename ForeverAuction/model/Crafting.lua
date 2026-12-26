-- Forever Auction : valeur des recettes, avec les règles de l'app
-- (packages/wow_data/lib/domain/crafting.dart) : un composant prend le prix
-- de l'hôtel ou du marchand, le moins cher ; le produit se vend à l'hôtel,
-- commission déduite ; la montée en compétence coûte les composants divisés
-- par la chance de gagner un point. Recettes lues dans le jeu
-- (C_TradeSkillUI) ; prix des marchands et seuils jaune/gris dans Prix.lua.
local _, ns = ...
local T = ns.T

local format, floor, tonumber = string.format, math.floor, tonumber

-- Chance estimée d'après la couleur de la recette dans le jeu, quand ses
-- seuils ne sont pas connus : orange sûre, jaune 1 sur 1 à 1 sur 2, verte
-- moins d'1 sur 2, grise jamais.
local DIFFICULTY = Enum and Enum.TradeskillRelativeDifficulty or {}
local OPTIMAL, MEDIUM, EASY, TRIVIAL = DIFFICULTY.Optimal or 0, DIFFICULTY.Medium or 1, DIFFICULTY.Easy or 2,
    DIFFICULTY.Trivial or 3
local ESTIMATES = { [OPTIMAL] = 1, [MEDIUM] = 0.75, [EASY] = 0.25, [TRIVIAL] = 0 }

local vendor, skill  -- tables décodées de Prix.lua, à la première demande

local function Decode(text, width)
    local out, previous = {}, 0
    for entry in (text or ""):gmatch("[^,]+") do
        local fields = {}
        for field in entry:gmatch("[^:]+") do
            fields[#fields + 1] = tonumber(field, 36)
        end
        if #fields == width then
            previous = previous + fields[1]
            out[previous] = width == 2 and fields[2] or { fields[2], fields[3] }
        end
    end
    return out
end

function ns.VendorPrice(item)
    local data = ns.PriceData()
    if not data then
        return nil
    end
    vendor = vendor or Decode(data.vendor, 2)
    return vendor[item]
end

-- Seuils jaune et gris de la recette qui fabrique [item], ou nil.
function ns.SkillRange(item)
    local data = ns.PriceData()
    if not (data and item) then
        return nil
    end
    skill = skill or Decode(data.skill, 3)
    local range = skill[item]
    if range then
        return range[1], range[2]
    end
end

-- Prix d'un composant : l'hôtel ou le marchand, le moins cher, et sa source.
function ns.ReagentPrice(item)
    local info = ns.PriceOf(item)
    local auction, merchant = info and info.price, ns.VendorPrice(item)
    if auction and merchant then
        if merchant < auction then
            return merchant, "vendor"
        end
        return auction, "auction"
    end
    if auction then
        return auction, "auction"
    end
    if merchant then
        return merchant, "vendor"
    end
    return nil
end

-- Composants et produit d'une recette du jeu : { recipe, reagents, output,
-- quantity }, ou nil.
function ns.RecipeParts(recipe)
    local ok, schematic = pcall(C_TradeSkillUI.GetRecipeSchematic, recipe, false)
    if not (ok and schematic) then
        return nil
    end
    local reagents = {}
    for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
        local reagent = slot.reagents and slot.reagents[1]
        if slot.required ~= false and reagent and reagent.itemID then
            reagents[#reagents + 1] = { item = reagent.itemID, quantity = slot.quantityRequired or 1 }
        end
    end
    local low = schematic.quantityMin or 1
    return { recipe = recipe, reagents = reagents, output = schematic.outputItemID,
        quantity = (low + (schematic.quantityMax or low)) / 2 }
end

-- Valeur d'une fabrication : coût des composants (costKnown si tous ont un
-- prix), prix du produit à l'hôtel, vente nette de la commission, gain si
-- vendu et économie à fabriquer plutôt qu'acheter.
function ns.CraftValue(parts)
    local value = { parts = parts, reagents = {}, cost = 0, costKnown = true, cut = ns.AuctionCut() }
    for _, reagent in ipairs(parts.reagents) do
        local unit, source = ns.ReagentPrice(reagent.item)
        value.reagents[#value.reagents + 1] = { item = reagent.item, quantity = reagent.quantity, unit = unit,
            source = source }
        if unit then
            value.cost = value.cost + unit * reagent.quantity
        else
            value.costKnown = false
        end
    end
    local info = parts.output and ns.PriceOf(parts.output)
    if info then
        value.product = floor(info.price * parts.quantity + 0.5)
        value.saleNet = floor(value.product * (1 - value.cut))
    end
    if value.costKnown and value.product then
        value.gain = value.saleNet - value.cost
        value.saving = value.product - value.cost
    end
    return value
end

-- Chance qu'une fabrication donne un point au niveau [level] : d'après les
-- seuils de la recette quand ils sont connus (comme l'app), sinon estimée
-- d'après sa couleur ; le second résultat est vrai pour une estimation.
function ns.SkillUpChance(output, level, difficulty)
    local yellow, grey = ns.SkillRange(output)
    if yellow and level then
        if level >= grey then
            return 0, false
        elseif level < yellow then
            return 1, false
        end
        return (grey - level) / (grey - yellow), false
    end
    return ESTIMATES[difficulty], true
end

-- Métier ouvert : { name, level, max }, ou nil. Dans Forever, la partie du
-- métier (GetChildProfessionInfo) a un nom mais souvent un niveau 0/0 : le
-- niveau vient alors du métier de base.
function ns.Profession()
    local child = C_TradeSkillUI.GetChildProfessionInfo and C_TradeSkillUI.GetChildProfessionInfo()
    local base = C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
    local source = (child and (child.maxSkillLevel or 0) > 0) and child or base
    local name = (base and base.professionName) or (source and source.professionName)
    if not (source and name) then
        return nil
    end
    return { name = name, id = base and base.professionID, level = (source.skillLevel or 0) + (source.skillModifier or 0),
        max = source.maxSkillLevel or 0 }
end

-- ---------------------------------------------------------------------------
-- Métiers notés
--
-- À chaque ouverture de la fenêtre des métiers, ce que le personnage sait
-- fabriquer est noté avec les composants de chaque recette, pour que la vue
-- Métiers serve aussi fenêtre fermée (à l'hôtel des ventes) :
-- ForeverAuctionDB.characters[…].professions[nom] = { level, max, at,
-- format = 2, recipes = { [recette] = { name, output, quantity, difficulty,
-- reagents = { { item, quantity } } } } }. Les versions 0.4 à 0.6 ne notaient
-- que les numéros des recettes (sans format) : rouvrir le métier les complète.

local RECORD_FORMAT = 2

-- Note le métier ouvert et ses recettes apprises, pour le personnage (sauf un
-- métier d'un autre joueur ou de guilde) ; émet PROFESSION_CHANGED.
function ns.RecordProfession()
    if C_TradeSkillUI.IsTradeSkillLinked and C_TradeSkillUI.IsTradeSkillLinked() then
        return
    end
    if (C_TradeSkillUI.IsTradeSkillGuild and C_TradeSkillUI.IsTradeSkillGuild())
        or (C_TradeSkillUI.IsNPCCrafting and C_TradeSkillUI.IsNPCCrafting()) then
        return
    end
    local profession = ns.Profession()
    -- Le jeu donne parfois un métier sans nom ni niveau (pendant un changement) : ignoré.
    if not profession or profession.name == "" or profession.max == 0 then
        return
    end
    local recipes = {}
    for _, recipe in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
        local info = C_TradeSkillUI.GetRecipeInfo(recipe)
        if info and info.learned then
            local parts = ns.RecipeParts(recipe)
            recipes[recipe] = { name = info.name, difficulty = info.relativeDifficulty,
                output = parts and parts.output, quantity = parts and parts.quantity or 1,
                reagents = parts and parts.reagents or {} }
        end
    end
    local me = ns.MyCharacter()
    me.professions = me.professions or {}
    me.professions[""] = nil   -- noté par la version 0.10.6 et avant
    me.professions[profession.name] = { id = profession.id, level = profession.level, max = profession.max,
        recipes = recipes, at = time(), format = RECORD_FORMAT }
    -- Un métier n'a qu'une entrée : celle notée sous un autre nom (le jeu
    -- était dans une autre langue : « Alchimie » puis « Alchemy ») part.
    for name, other in pairs(me.professions) do
        if name ~= profession.name and profession.id and other.id == profession.id then
            me.professions[name] = nil
        end
    end
    ns.Emit("PROFESSION_CHANGED")
end

-- Les métiers notés prennent les noms que le jeu leur donne [names] ([numéro]
-- = nom, d'après les onglets de la fenêtre des métiers) : après un changement
-- de langue du jeu, un métier noté dans l'ancienne langue change de nom (le
-- plus récent gagne s'il était noté dans les deux), et le métier choisi du
-- volet le suit. Pour tous les personnages.
function ns.RenameProfessions(names)
    local changed = false
    for _, character in pairs(ForeverAuctionDB and ForeverAuctionDB.characters or {}) do
        local professions = character.professions or {}
        -- Les noms à changer d'abord : une table ne prend pas de clé nouvelle pendant qu'on la parcourt.
        local moves = {}
        for name, profession in pairs(professions) do
            local wanted = profession.id and names[profession.id]
            if wanted and wanted ~= "" and wanted ~= name then
                moves[#moves + 1] = { name, wanted }
            end
        end
        for _, move in ipairs(moves) do
            local name, wanted = move[1], move[2]
            local profession = professions[name]
            if profession then
                local other = professions[wanted]
                if not other or (other.at or 0) < (profession.at or 0) then
                    professions[wanted] = profession
                end
                professions[name] = nil
                changed = true
                local craft = ForeverAuctionCharDB and ForeverAuctionCharDB.craft
                if craft and craft.profession == name then
                    craft.profession = wanted
                end
            end
        end
    end
    if changed then
        ns.Emit("PROFESSION_CHANGED")
    end
end

-- Ce que le chat dit quand le joueur doit cliquer l'onglet du métier [name]
-- lui-même (en combat, ou sans onglet à faire cliquer par le jeu).
function ns.ClickTabText(name)
    return format(T("%s : cliquez son onglet à droite de la fenêtre des métiers.",
        "%s: click its tab on the right of the professions window.",
        "%s: Klicken Sie auf seinen Reiter rechts am Berufsfenster.",
        "%s: haz clic en su pestaña a la derecha de la ventana de profesiones.",
        "%s: clique na aba dele à direita da janela de profissões.",
        "%s: clicca la sua scheda a destra della finestra delle professioni."), name)
end

-- ---------------------------------------------------------------------------
-- Métiers du personnage, fenêtre fermée
--
-- Le jeu ne donne les recettes d'un métier (C_TradeSkillUI) que pendant que
-- sa fenêtre est ouverte ; le livre des sorts, lui, dit toujours quels
-- métiers le personnage a et quel sort ouvre chacun. Un addon ne peut pas
-- ouvrir un métier lui-même (OpenTradeSkill est refusé dans Forever) : la
-- vue pose un bouton sûr du jeu qui lance ce sort (Kit.SecureOver).

-- Récolte : pas de fenêtre de fabrication (si le jeu ne sait pas le dire).
local GATHERING = { [182] = true, [186] = true, [356] = true, [393] = true }

-- Sort de la case [slot] du livre des sorts du personnage, ou nil.
local function SpellAt(slot)
    if C_SpellBook and C_SpellBook.GetSpellBookItemInfo then
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        local ok, info = pcall(C_SpellBook.GetSpellBookItemInfo, slot, bank)
        return ok and type(info) == "table" and (info.spellID or info.actionID) or nil
    end
    if GetSpellBookItemInfo then
        local ok, kind, id = pcall(GetSpellBookItemInfo, slot, "spell")
        return ok and kind == "SPELL" and id or nil
    end
end

-- Le sort [spell] ouvre-t-il une fenêtre de fabrication ? nil : le jeu ne le dit pas.
local function OpensCrafting(spell)
    local can = C_TradeSkillUI and C_TradeSkillUI.CanTradeSkillShowCraftingUI
    if not can then
        return nil
    end
    local ok, result = pcall(can, spell)
    return ok and result == true
end

-- Métiers du personnage qui ont une fenêtre de fabrication, d'après le livre
-- des sorts : { { name, icon, level, max, id (comme les métiers notés),
-- spell (le sort qui ouvre sa fenêtre) } }, dans l'ordre du jeu ; vide si le
-- jeu ne les donne pas.
function ns.CharacterProfessions()
    local out = {}
    if not (GetProfessions and GetProfessionInfo) then
        return out
    end
    local count = select("#", GetProfessions())
    local indexes = { GetProfessions() }
    for i = 1, count do
        local index = indexes[i]
        local name, icon, rank, max, spells, offset, id, modifier
        if index then
            name, icon, rank, max, spells, offset, id, modifier = GetProfessionInfo(index)
        end
        if type(name) == "string" and name ~= "" then
            local spell
            for s = 1, spells or 0 do
                local candidate = SpellAt((offset or 0) + s)
                local opens = candidate and OpensCrafting(candidate)
                if opens or (opens == nil and candidate and not GATHERING[id]) then
                    spell = candidate
                    break
                end
            end
            if spell then
                out[#out + 1] = { name = name, icon = icon, level = (rank or 0) + (modifier or 0), max = max or 0,
                    id = id, spell = spell }
            end
        end
    end
    return out
end

-- Le métier [profession] du personnage (ns.CharacterProfessions) est-il noté
-- avec ses recettes ?
function ns.ProfessionNoted(profession)
    for name, noted in pairs(ns.MyProfessions()) do
        if (profession.id and noted.id == profession.id) or name == profession.name then
            return ns.ProfessionComplete(noted)
        end
    end
    return false
end

-- Compétence notée du métier de numéro [id] (129 : Secourisme), ou nil.
function ns.ProfessionLevel(id)
    for _, profession in pairs(ns.MyProfessions()) do
        if profession.id == id then
            return profession.level
        end
    end
end

-- Métiers notés du personnage connecté : [nom] = métier.
function ns.MyProfessions()
    return ns.MyCharacter().professions or {}
end

-- Le métier [name] a-t-il ses recettes notées avec leurs composants ?
function ns.ProfessionComplete(profession)
    return profession ~= nil and profession.format == RECORD_FORMAT
end

-- Composants et produit notés d'une recette, comme ns.RecipeParts, ou nil.
function ns.RecordedParts(recipe)
    for _, profession in pairs(ns.MyProfessions()) do
        local known = ns.ProfessionComplete(profession) and profession.recipes[recipe]
        if known and #known.reagents > 0 then
            return { recipe = recipe, reagents = known.reagents, output = known.output, quantity = known.quantity or 1 }
        end
    end
end

-- Ajoute à la liste de courses les composants de [crafts] fabrications de
-- [recipe] pour le personnage connecté ; la même recette déjà dans sa liste
-- prend la nouvelle quantité (comme « Ajouter à ma liste » dans l'app). Le
-- volet de l'hôtel déduit ensuite ce que le personnage possède.
function ns.AddRecipeToList(recipe, crafts)
    local parts = ns.RecordedParts(recipe) or ns.RecipeParts(recipe)
    if not (parts and #parts.reagents > 0 and crafts and crafts > 0) then
        return false
    end
    local group = { goal = "c", crafted = parts.output, crafts = crafts, items = {} }
    for _, reagent in ipairs(parts.reagents) do
        group.items[#group.items + 1] = { item = reagent.item, quantity = reagent.quantity * crafts }
    end
    ns.List.Add(group)
    ns.Print(format(T("ajouté à votre liste : %s (%d composants).", "added to your list: %s (%d reagents).",
        "zu Ihrer Liste hinzugefügt: %s (%d Materialien).", "añadido a tu lista: %s (%d componentes).",
        "adicionado à sua lista: %s (%d componentes).", "aggiunto alla tua lista: %s (%d componenti)."),
        ns.GoalLabel(group), #group.items))
    return true
end

-- ---------------------------------------------------------------------------
-- Les quatre modes de la vue Métiers (les trois de l'onglet Métiers de l'app,
-- professions_view.dart, plus la montée avec revente)
--
-- « progress » (coût par point) : les composants à acheter en moyenne pour un
-- point de compétence (ceux d'une fabrication divisés par la chance de
-- monter), la recette la moins chère par point en tête, la revente non
-- comptée ; seules les recettes qui donnent encore des points. « resale »
-- (coût avec revente) : les mêmes recettes, l'objet vendu à l'hôtel,
-- commission déduite. Celles qui rapportent d'abord, le plus gros gain d'une
-- fabrication en tête, la chance de monter non comptée ; puis celles qui
-- coûtent, la moins chère par point en tête (choix du joueur, 26 décembre).
-- L'objet sans prix à l'hôtel est compté sans revente. « profit »
-- (le plus rentable, composants achetés) : le bénéfice en vendant l'objet à
-- l'hôtel, commission déduite, moins les composants ; puis les recettes qui
-- n'ont qu'une partie des prix. « sale » (le plus rentable avec vos
-- composants) : ce que rapporte la vente, commission déduite, moins les
-- composants qui manquent au personnage (ceux qu'il a, dans ses sacs, sa
-- banque ou son courrier, ne coûtent rien) ; seuls les objets en vente à
-- l'hôtel. L'app, qui ne voit pas les sacs, compte tous les composants comme
-- déjà là.
ns.CRAFT_MODES = { "progress", "resale", "profit", "sale" }

-- Les modes de la montée en compétence : seules les recettes qui donnent
-- encore des points, rien à montrer au maximum de la compétence.
function ns.LevelingMode(mode)
    return mode == "progress" or mode == "resale"
end

local function Rank(row, mode)
    if mode == "progress" then
        return row.perPoint and 0 or 2
    elseif mode == "resale" then
        return row.net and row.chance and row.chance > 0 and 0 or 2
    elseif mode == "sale" then
        if not row.value.product then
            return 2
        end
        -- Un composant manquant sans prix : la vente seule, en second.
        return row.saleOwned and 0 or 1
    end
    if row.value.gain then
        return 0
    end
    return (row.value.product or row.value.cost > 0) and 1 or 2
end

local function Score(row, mode)
    if mode == "progress" then
        return -(row.perPoint or 0)
    elseif mode == "resale" then
        -- Les gains (positifs) passent devant les pertes (par point, négatives).
        return -(row.netPerPoint or row.net or 0)
    elseif mode == "sale" then
        return row.saleOwned or row.value.saleNet or 0
    end
    return row.value.gain or row.value.cost
end

-- Nom d'une recette dans la langue du jeu (la recette est un sort), sinon
-- celui noté (dans la langue du jeu d'alors).
local function RecipeName(recipe, known)
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(recipe)
        or (GetSpellInfo and (GetSpellInfo(recipe)))
    return type(name) == "string" and name ~= "" and name or known.name
end

-- Recettes du métier noté [name] pour le mode [mode] : { name, level, max,
-- complete, capped, rows (triées, celles qui ont un chiffre), all ([recette]
-- = ligne, toutes), hidden (sans chiffre) } ; nil si le métier n'est pas noté.
-- Une ligne : { recipe, name, difficulty, parts, value, chance, estimated,
-- perPoint, net (composants moins revente d'une fabrication), netPerPoint (ce
-- net par point, seulement s'il coûte), missingCost, saleOwned }.
function ns.CraftList(name, mode)
    local profession = ns.MyProfessions()[name]
    if not profession then
        return nil
    end
    local out = { name = name, level = profession.level, max = profession.max,
        complete = ns.ProfessionComplete(profession), rows = {}, all = {}, hidden = 0,
        capped = ns.LevelingMode(mode) and (profession.max or 0) > 0 and profession.level >= profession.max }
    if not out.complete then
        return out
    end
    for recipe, known in pairs(profession.recipes) do
        if #known.reagents > 0 then
            local parts = { recipe = recipe, reagents = known.reagents, output = known.output,
                quantity = known.quantity or 1 }
            local value = ns.CraftValue(parts)
            local chance, estimated = ns.SkillUpChance(known.output, profession.level, known.difficulty)
            local row = { recipe = recipe, name = RecipeName(recipe, known), difficulty = known.difficulty, parts = parts,
                value = value, chance = chance, estimated = estimated }
            if value.costKnown and chance and chance > 0 then
                row.perPoint = floor(value.cost / chance + 0.5)
            end
            -- Une fabrication, revente déduite (rien sans prix à l'hôtel).
            if value.costKnown then
                row.net = value.cost - (value.saleNet or 0)
                if row.net > 0 and chance and chance > 0 then
                    row.netPerPoint = floor(row.net / chance + 0.5)
                end
            end
            -- Vente : ce que coûtent les composants qui manquent pour une fabrication.
            if value.saleNet then
                local missing, priced = 0, true
                for _, reagent in ipairs(value.reagents) do
                    local short = math.max(0, reagent.quantity - ns.Owned(nil, reagent.item))
                    if short > 0 then
                        if reagent.unit then
                            missing = missing + reagent.unit * short
                        else
                            priced = false
                        end
                    end
                end
                row.missingCost = missing
                row.saleOwned = priced and value.saleNet - missing or nil
            end
            row.rank, row.score = Rank(row, mode), Score(row, mode)
            out.all[recipe] = row
            if row.rank < 2 then
                out.rows[#out.rows + 1] = row
            else
                out.hidden = out.hidden + 1
            end
        end
    end
    table.sort(out.rows, function(a, b)
        if a.rank ~= b.rank then
            return a.rank < b.rank
        elseif a.score ~= b.score then
            return a.score > b.score
        end
        return a.recipe < b.recipe
    end)
    return out
end

