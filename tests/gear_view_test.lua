-- Tests de la vue Équipement : volet de la fenêtre du personnage, profils,
-- budget, choix d'un emplacement, sauvegarde, ajout à la liste, onglet à
-- l'hôtel des ventes. Le guerrier de test (niveau 30) porte un casque de cuir
-- et une masse (WearTestGear) ; l'hôtel 111 vend les objets de GEAR.

local function Start(options)
    options = options or {}
    local game = Game.start({ now = NOW, db = options.db, charDB = options.charDB,
        addons = options.addons or { ForeverAuction_PrixEU = Europe() } })
    WearTestGear(game)
    game.itemNames[6100], game.itemNames[6105] = "Heaume de mailles", "Grande épée"
    game:login()
    game:runTimers()
    return game
end

-- Ouvre la fenêtre du personnage et l'onglet Équipement ; renvoie la vue dessinée.
local function OpenGear(game)
    game:openCharacter()
    local dock = game:dock()
    if dock:IsShown() then
        game:click(dock.tabs.buttons.gear)
    else
        game:click(game:ear("character"))
    end
    game:runTimers()
    return dock.customs.gear, dock
end

-- Choisit l'entrée [index] du menu ouvert par [button].
local function Pick(game, view, button, index)
    game:click(button)
    game:click(view.menu.list.rows[index])
    game:runTimers()
end

local function Badge(view, slot)
    return view.slots[slot].badge.shown and view.slots[slot].badge.icon or nil
end


-- La zone des améliorations, en clair : « +22 Force | ... », couleurs ôtées.
local function Upgrades(view)
    local parts = {}
    for _, row in ipairs(view.upgrades.list.entries) do
        local amount = row.amount and row.amount:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") or nil
        local text = row.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        parts[#parts + 1] = amount and (amount .. " " .. text) or text
    end
    return table.concat(parts, " | ")
end

test("le volet du personnage est fermé d'office ; l'oreille l'ouvre sur l'équipement porté", function()
    local game = Start()
    game:openCharacter()
    local dock = game:dock()
    expectEqual(dock:IsShown(), false)
    expectEqual(game:ear("character").shown, true)
    game:click(game:ear("character"))
    game:runTimers()
    local view = dock.customs.gear
    expectEqual(dock.tabs.buttons.gear.selected, true)
    expectEqual(view.profile.text:GetText(), "Porté")
    expectEqual(view.items.HEAD, 6200, "le casque porté")
    expectEqual(Badge(view, "HEAD"), "plus", "mieux en vente")
    expectEqual(Badge(view, "FINGER_1"), "plus")
    expectEqual(Badge(view, "CHEST"), nil, "le plastron de plaques demande le niveau 40")
    expectEqual(dock.total:GetText(), "")
    expectContains(view.upgrades.note:GetText(), "Cliquez un emplacement")
    -- Fermée puis rouverte, la fenêtre garde son volet ouvert.
    game:closeCharacter()
    expectEqual(dock:IsShown(), false)
    game:openCharacter()
    expectEqual(dock:IsShown(), true)
end)

test("« Au mieux » habille le personnage avec le meilleur de l'hôtel, sans main gauche avec deux mains", function()
    local game = Start()
    local view, dock = OpenGear(game)
    Pick(game, view, view.profile, 2)
    expectEqual(view.profile.text:GetText(), "Au mieux")
    expectEqual(view.items.HEAD, 6100)
    expectEqual(Badge(view, "HEAD"), "up")
    expectEqual(view.items.MAIN_HAND, 6105, "épée à deux mains")
    expectEqual(view.slots.OFF_HAND.alpha, 0.3, "main gauche libérée")
    expectEqual(view.items.LEGS, 6107)
    -- Force : +6 casque, +9 épée, +4 bague, +3 pantalon ; armure : +100 et +80.
    expectContains(Upgrades(view), "+22 Force")
    expectContains(Upgrades(view), "+8 Endurance")
    expectContains(Upgrades(view), "+180 Armure")
    expectContains(Upgrades(view), "+23 DPS")
    expectEqual(dock.total:GetText(), "5 objet(s) · 11g 20s 0c")
    -- Le personnage en 3D porte la tenue.
    local tried = {}
    for _, piece in ipairs(view.model.outfit) do
        tried[piece.slot] = piece.link
    end
    expectEqual(tried.HEAD, "item:6100")
    expectEqual(tried.MAIN_HAND, "item:6105")
    expectEqual(tried.OFF_HAND, nil)
end)

test("comme la fenêtre du personnage : bordure de qualité et niveau d'objet ; un choix garde sa qualité et luit en vert", function()
    local game = Start()
    ITEM_QUALITY_COLORS = { [2] = { r = 0.12, g = 1, b = 0 } }
    local view = OpenGear(game)
    -- Le casque porté (qualité 2 dans le jeu de test) : bordure verte, niveau 20 en vert.
    local head = view.slots.HEAD
    expectEqual(head.quality.shown, true)
    expectEqual(head.qualityColor[2], 1)
    expectContains(head.level:GetText(), "20|r")
    expectEqual(head.glow.shown, false)
    expectEqual(head.badgeBack.shown, true, "un fond sombre sous le « + »")
    Pick(game, view, view.profile, 2)
    -- Le heaume choisi : qualité inconnue du jeu de test, niveau 30 avec la flèche verte, lueur verte.
    expectContains(head.level:GetText(), "|T")
    expectContains(head.level:GetText(), "30|r")
    expectEqual(head.glow.shown, true)
    expectEqual(Badge(view, "HEAD"), "up")
    ITEM_QUALITY_COLORS = nil
end)

test("les gains sur une ligne, les pertes sur la suivante", function()
    Game.start({ now = NOW })
    expectEqual(ForeverAuction.GainsText({ STRENGTH = 3, SPIRIT = -2, ARMOR = 40 }),
        "|cff40ff40+3 Force|r  |cff40ff40+40 Armure|r\n|cffff6060-2 Esprit|r")
end)

test("un menu montre ses textes en entier, sans place gardée pour quantité ni montant", function()
    local game = Start()
    local view = OpenGear(game)
    game:click(view.profile)
    local row = view.menu.list.rows[2]
    expectEqual(row.text:GetText(), "Au mieux")
    local right = row.text.points[2]
    expectEqual(right[1], "RIGHT")
    expectEqual(right[2], row, "jusqu'au bord de la ligne")
end)

test("l'équipement suit la spécialisation : sa propre liste, poids de son rôle, une autre au choix", function()
    local game = Start()
    game.talents = { 0, 0, 11 }
    local view = OpenGear(game)
    expectEqual(view.role.text:GetText(), "Protection")
    expectEqual(view.profile.text:GetText(), "Porté", "le rôle n'est plus dans le profil")
    expectEqual(ForeverAuction.Outfit.Current().sheet.role, "tank")
    game:click(view.role)
    local texts = {}
    for _, entry in ipairs(view.menu.list.entries) do
        texts[#texts + 1] = entry.text
    end
    expectEqual(table.concat(texts, ","), "Armes,Fureur,Protection", "les spécialisations du guerrier")
    game:click(view.menu.list.rows[1])
    game:runTimers()
    expectEqual(view.role.text:GetText(), "Armes")
    expectEqual(ForeverAuction.Outfit.Current().sheet.role, "melee")
    -- Le menu des profils ne parle plus du rôle.
    game:click(view.profile)
    for _, entry in ipairs(view.menu.list.entries) do
        expectNotContains(entry.text, "Rôle")
    end
end)

test("sans talent, l'équipement garde les poids de la classe (montée en niveau), comme l'app", function()
    local game = Start()
    local view = OpenGear(game)
    expectEqual(ForeverAuction.Outfit.Current().sheet.role, nil)
    expectEqual(view.role.text:GetText(), "Montée")
    game:click(view.role)
    expectEqual(view.menu.list.entries[1].text, "Montée")
    expectEqual(view.menu.list.entries[1].icon, "radio_on")
    game:click(view.menu.list.rows[4])
    game:runTimers()
    expectEqual(view.role.text:GetText(), "Protection")
    expectEqual(ForeverAuction.Outfit.Current().sheet.role, "tank")
    game:click(view.role)
    game:click(view.menu.list.rows[1])
    game:runTimers()
    expectEqual(view.role.text:GetText(), "Montée", "retour aux stats de la classe")
end)

test("une stat, un nom : la puissance des sorts n'est pas les dégâts des sorts ; une école a ses dégâts", function()
    Start()
    local Label = ForeverAuction.StatLabel
    expectEqual(Label("SPELL_POWER"), "Puissance des sorts", "comme l'infobulle du jeu")
    expectEqual(Label("SPELL_DAMAGE_DONE"), "Dégâts des sorts")
    expectEqual(Label("BONUS_STAT_NATURE_DAMAGE_DONE"), "Dégâts de nature")
    expectEqual(Label("BONUS_STAT_HERBALISM_SKILL,"), "Herboristerie", "la virgule des données de Blizzard")
    expectEqual(Label("BONUS_STAT_MINING_SKILL"), "Mining skill", "inconnue : lisible")
    -- Les stats des équipements en vente (gearStats de Prix.lua) : un nom chacune, jamais celui d'une autre.
    local seen = {}
    for _, stat in ipairs({ "AGILITY", "ARCANE_RESISTANCE", "ATTACK_POWER", "BLOCK_RATING", "BLOCK_VALUE",
        "BONUS_STAT_ARCANE_DAMAGE_DONE", "BONUS_STAT_ATTACK_POWER_VS_MECHANICAL,", "BONUS_STAT_FIRE_DAMAGE_DONE",
        "BONUS_STAT_FROST_DAMAGE_DONE", "BONUS_STAT_HERBALISM_SKILL,", "BONUS_STAT_NATURE_DAMAGE_DONE",
        "BONUS_STAT_SHADOW_DAMAGE_DONE", "BONUS_STAT_SPELL_RESISTANCE_ALL_SCHOOLS,", "BONUS_STAT_TWOHANDED_AXES_SKILL,",
        "CRIT_RATING", "DEFENSE_SKILL_RATING", "DODGE_RATING", "EXTRA_ARMOR", "FIRE_RESISTANCE", "FROST_RESISTANCE",
        "HIT_RATING", "INTELLECT", "MANA_REGENERATION", "NATURE_RESISTANCE", "PARRY_RATING", "RANGED_ATTACK_POWER",
        "SHADOW_RESISTANCE", "SPELL_DAMAGE_DONE", "SPELL_HEALING_DONE", "SPELL_POWER", "SPIRIT", "STAMINA", "STRENGTH",
        "ARMOR", "DPS", "DPS_RANGED", "HOLY_RESISTANCE" }) do
        local name = Label(stat)
        expectEqual(seen[name], nil, stat .. " porte le nom d'une autre stat")
        seen[name] = stat
        expectNotContains(name, "_", stat)
        expectNotContains(name:lower(), "bonus stat", stat)
    end
end)

test("« Rentable » prend ce qui rapporte le plus par pièce d'or", function()
    local game = Start()
    local view = OpenGear(game)
    Pick(game, view, view.profile, 3)
    expectEqual(view.items.MAIN_HAND, 6106, "l'épée à une main rapporte plus par pièce d'or")
    expectEqual(view.items.FINGER_1, 6104)
    expectEqual(view.items.FINGER_2, 6103)
end)

test("un budget limite « Au mieux », calculé en tâche de fond", function()
    local game = Start()
    local view, dock = OpenGear(game)
    Pick(game, view, view.profile, 2)
    -- Un calcul découpé à l'extrême : il rend la main entre deux combinaisons.
    ForeverAuction.GearPlan.PAUSE_EVERY = 1
    ForeverAuction.Outfit.SetBudget(50000)
    expectEqual(ForeverAuction.Outfit.Current().state, "computing")
    game:runTimers()
    expectEqual(ForeverAuction.Outfit.Current().state, "ready")
    -- Le même budget choisi dans le menu (sans limite, 50 pa, 1 po, 5 po...).
    game:click(view.budget)
    game:click(view.menu.list.rows[4])
    expectEqual(view.notice:GetText(), "")
    expectEqual(view.budget.text:GetText(), "5g 0s 0c")
    expectEqual(view.items.HEAD, 6100)
    expectEqual(view.items.MAIN_HAND, 6201, "les épées dépassent le budget : la masse portée reste")
    expectContains(dock.total:GetText(), "4 objet(s) · 3g 20s 0c")
    expectContains(dock.total:GetText(), " / 5g 0s 0c")
end)

test("un autre montant de budget se tape en pièces d'or", function()
    local game = Start()
    local view = OpenGear(game)
    game:click(view.budget)
    game:click(view.menu.list.rows[#view.menu.list.entries])
    view.prompt.frame.box:SetText("12")
    game:click(view.prompt.frame.ok)
    expectEqual(ForeverAuctionCharDB.gear.budget, 120000)
end)

test("choisir un emplacement passe en « À sauvegarder », que la disquette garde sous un nom", function()
    local game = Start()
    local view = OpenGear(game)
    Pick(game, view, view.profile, 2)
    -- Le casque : garder celui qui est porté.
    game:click(view.slots.HEAD)
    expectEqual(view.choices.shown, true)
    local rows = view.choices.list.entries
    expectContains(rows[1].text, "Porté :")
    expectEqual(rows[2].item, 6100)
    expectEqual(rows[2].tag, "check", "choisi par « Au mieux »")
    game:click(view.choices.list.rows[1])
    game:runTimers()
    expectEqual(view.choices.shown, false)
    expectEqual(view.profile.text:GetText(), "À sauvegarder")
    expectEqual(view.items.HEAD, 6200)
    expectEqual(view.items.MAIN_HAND, 6105, "le reste d'« Au mieux » reste")
    expectEqual(view.save.shown, true)
    game:click(view.save)
    view.prompt.frame.box:SetText("Donjons")
    game:click(view.prompt.frame.ok)
    game:runTimers()
    expectEqual(view.profile.text:GetText(), "Donjons")
    local saved = ForeverAuctionCharDB.gear.custom[1]
    expectEqual(saved.name, "Donjons")
    expectEqual(saved.items.HEAD, nil)
    expectEqual(saved.items.MAIN_HAND, 6105)
    expectEqual(view.delete.shown, true)
end)

test("le personnage en 3D est cadré de près ; la molette rapproche ou éloigne, et le cadrage est gardé", function()
    local game = Start()
    local view = OpenGear(game)
    expectEqual(ForeverAuction.ModelZoom(), 0.35)
    local mouse = view.model.mouse
    mouse.scripts.OnMouseWheel(mouse, 1)
    mouse.scripts.OnMouseWheel(mouse, 1)
    expectEqual(math.floor(ForeverAuctionDB.modelZoom * 100 + 0.5), 55)
    for _ = 1, 10 do
        mouse.scripts.OnMouseWheel(mouse, -1)
    end
    expectEqual(ForeverAuctionDB.modelZoom, 0, "pas plus loin que le personnage en pied")
end)

test("clic gauche tiré sur le personnage : il tourne avec la souris, et s'arrête au relâché", function()
    local game = Start()
    local view = OpenGear(game)
    local model, mouse = view.model, view.model.mouse
    local facing, x, down = 0, 100, true
    model.SetFacing = function(_, value) facing = value end
    model.GetFacing = function() return facing end
    GetCursorPosition = function() return x, 0 end
    IsMouseButtonDown = function() return down end
    mouse.scripts.OnMouseDown(mouse, "LeftButton")
    x = 150
    mouse.scripts.OnUpdate(mouse)
    expectEqual(math.floor(facing * 1000 + 0.5), 600, "50 points : 0,6 radian")
    down = false
    mouse.scripts.OnUpdate(mouse)
    expectEqual(mouse.scripts.OnUpdate, nil, "relâché : plus de rotation")
    GetCursorPosition, IsMouseButtonDown = nil, nil
end)

test("le volet est plus grand d'office (400 x 600) ; la poignée l'agrandit, le double-clic rend la taille d'office", function()
    local game = Start()
    local _, dock = OpenGear(game)
    local width, height = dock:Size()
    expectEqual(width, 400)
    expectEqual(height, 600)
    local panel, grip = dock.panel, dock.grip
    -- Le volet a l'échelle de la fenêtre (1,5) : la souris est en pixels d'écran.
    local w, h = 400, 600
    panel.GetEffectiveScale = function() return 1.5 end
    panel.GetWidth = function() return w end
    panel.GetHeight = function() return h end
    panel.SetSize = function(_, width, height) w, h = width, height end
    local x, y, down = 300, 600, true
    GetCursorPosition = function() return x, y end
    IsMouseButtonDown = function() return down end
    grip.scripts.OnMouseDown(grip, "LeftButton")
    grip.scripts.OnUpdate(grip)
    expectEqual(w, 400, "le clic seul ne change rien")
    expectEqual(h, 600)
    -- 180 pixels à droite et 300 vers le bas : 120 et 200 unités du volet.
    x, y = 480.6, 300
    grip.scripts.OnUpdate(grip)
    expectEqual(math.floor(w + 0.5), 520)
    expectEqual(h, 800)
    -- Pas plus que 900 x 1 200, pas moins que 360 x 540.
    x, y = 5000, -5000
    grip.scripts.OnUpdate(grip)
    expectEqual(w, 900)
    expectEqual(h, 1200)
    x, y = 0, 2000
    grip.scripts.OnUpdate(grip)
    expectEqual(w, 360)
    expectEqual(h, 540)
    x, y = 480.6, 300
    grip.scripts.OnUpdate(grip)
    grip.scripts.OnMouseUp(grip)
    expectEqual(dock.sizing, nil)
    expectEqual(grip.scripts.OnUpdate, nil, "relâché : le volet ne suit plus la souris")
    expectEqual(ForeverAuctionDB.dock.size[1], 520)
    expectEqual(ForeverAuctionDB.dock.size[2], 800)
    -- Bouton relâché hors de la poignée : fini aussi.
    grip.scripts.OnMouseDown(grip, "LeftButton")
    down = false
    grip.scripts.OnUpdate(grip)
    expectEqual(dock.sizing, nil)
    GetCursorPosition, IsMouseButtonDown = nil, nil
    width, height = dock:Size()
    expectEqual(width, 520)
    grip.scripts.OnDoubleClick(grip)
    expectEqual(ForeverAuctionDB.dock.size, nil)
    expectEqual(dock:Size(), 400)
end)

test("la zone des améliorations : ce que la tenue change, puis les objets à acheter avec leur prix", function()
    local game = Start()
    local view = OpenGear(game)
    Pick(game, view, view.profile, 2)
    local text = Upgrades(view)
    expectContains(text, "Ce que la tenue change | +22 Force")
    expectContains(text, "À acheter")
    local rows = view.upgrades.list.entries
    local items = 0
    for _, row in ipairs(rows) do
        if row.item then
            items = items + 1
            expectEqual(row.amount ~= nil, true, "le prix de l'objet")
        end
    end
    expectEqual(items, 5)
    -- Loin de l'hôtel, cliquer un objet ouvre les choix de son emplacement.
    for i, row in ipairs(rows) do
        if row.item == 6100 then
            game:click(view.upgrades.list.rows[i])
            break
        end
    end
    expectEqual(view.choices.shown, true)
end)

test("à l'hôtel des ventes, cliquer un objet à acheter le cherche, sans ouvrir les choix", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    local dock = game:dock()
    game:click(dock.tabs.buttons.gear)
    game:runTimers()
    local view = dock.customs.gear
    Pick(game, view, view.profile, 2)
    local rows = view.upgrades.list.entries
    local first
    for i, row in ipairs(rows) do
        if row.item then
            first = i
            break
        end
    end
    game:click(view.upgrades.list.rows[first])
    expectEqual(#game.searches, 1)
    expectEqual(view.choices.shown ~= true, true, "les choix restent fermés")
end)

test("la liste des choix remplace la poupée, qui revient au retour ou après un choix", function()
    local game = Start()
    local view = OpenGear(game)
    expectEqual(view.doll.shown ~= false, true)
    game:click(view.slots.HEAD)
    expectEqual(view.choices.shown, true)
    expectEqual(view.doll.shown, false, "la poupée et le personnage en 3D ne transparaissent plus")
    game:click(view.choices.back)
    expectEqual(view.choices.shown, false)
    expectEqual(view.doll.shown, true)
    game:click(view.slots.HEAD)
    game:click(view.choices.list.rows[2])
    expectEqual(view.doll.shown, true)
    expectEqual(view.items.HEAD, 6100)
end)

test("un profil enregistré se modifie sur place, et se supprime après confirmation", function()
    local game = Start({ charDB = { gear = { selected = "p1", custom = {
        { id = "p1", name = "Raid", items = { HEAD = 6100 } } } } } })
    local view = OpenGear(game)
    expectEqual(view.profile.text:GetText(), "Raid")
    expectEqual(view.items.HEAD, 6100)
    game:click(view.slots.LEGS)
    game:click(view.choices.list.rows[2])
    game:runTimers()
    expectEqual(view.profile.text:GetText(), "Raid")
    expectEqual(ForeverAuctionCharDB.gear.custom[1].items.LEGS, 6107)
    game:click(view.delete)
    expectContains(view.prompt.frame.title:GetText(), "Supprimer « Raid » ?")
    game:click(view.prompt.frame.ok)
    game:runTimers()
    expectEqual(#ForeverAuctionDB and #ForeverAuctionCharDB.gear.custom, 0)
    expectEqual(view.profile.text:GetText(), "Porté")
end)

test("« Ajouter à ma liste » range la tenue dans la liste, but équipement", function()
    local game = Start()
    local view, dock = OpenGear(game)
    Pick(game, view, view.profile, 2)
    local add = dock.footerActions[1]
    expectEqual(add.texture.icon, "add")
    game:click(add)
    local group = ForeverAuctionDB.list.groups[1]
    expectEqual(group.goal, "g")
    expectEqual(group.character, "Halariel")
    expectEqual(#group.items, 5)
    expectEqual(group.items[1].item, 6100, "dans l'ordre de la fiche : la tête d'abord")
    expectContains(game:lastChat(), "ajouté à votre liste : équipement (5 objets).")
    -- L'onglet Liste du même volet le montre.
    game:click(dock.tabs.buttons.list)
    expectEqual(game:entries()[2].icon, "gear")
end)

test("à l'hôtel des ventes, l'onglet Équipement cherche un choix en un clic", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    local dock = game:dock()
    expectEqual(dock.tabs.buttons.gear ~= nil, true)
    game:click(dock.tabs.buttons.gear)
    game:runTimers()
    local view = dock.customs.gear
    game:click(view.slots.HEAD)
    local search = view.choices.list.rows[2].actions[1]
    expectEqual(search.texture.icon, "search")
    game:click(search)
    expectEqual(game.searches[1], "Heaume de mailles")
end)

test("le prix d'un choix vu seulement au serveur est grisé, celui vu en jeu ne l'est pas", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    game.ah.commodity[6100] = { 19000, 1 }
    game:fire("COMMODITY_SEARCH_RESULTS_UPDATED", 6100)
    game:runTimers()
    local view = OpenGear(game)
    game:click(view.slots.HEAD)
    local rows = view.choices.list.entries
    expectEqual(rows[2].amount, "1g 90s 0c", "vu en jeu")
    game:click(view.slots.FINGER_1)
    expectContains(view.choices.list.entries[2].amount, "|cff9d9d9d")
end)

test("les prix changés refont les améliorations une seconde plus tard, une seule fois", function()
    local game = Start()
    game:openAuctionHouse("Alliance")
    local view = OpenGear(game)
    Pick(game, view, view.profile, 2)
    expectEqual(view.items.HEAD, 6100)
    -- Le heaume se vend plus cher que tout le reste : deux recherches dans la seconde.
    game.ah.commodity[6100] = { 9000000, 1 }
    game:fire("COMMODITY_SEARCH_RESULTS_UPDATED", 6100)
    game.ah.commodity[6101] = { 800, 1 }
    game:fire("COMMODITY_SEARCH_RESULTS_UPDATED", 6101)
    game:runTimers()
    expectEqual(view.items.HEAD, 6100, "pas encore refait")
    game:runTimers(1)
    expectEqual(view.items.HEAD, 6100, "toujours le meilleur gain, plus cher")
    expectContains(game:dock().total:GetText(), "909g 20s 0c")
end)

test("un emplacement survolé dit son nom et ses choix ; les détails de l'objet, avec Maj", function()
    local game = Start()
    local view = OpenGear(game)
    Pick(game, view, view.profile, 2)
    local head = view.slots.HEAD
    GameTooltip.item = nil
    head.scripts.OnEnter(head)
    expectEqual(GameTooltip.shown, true)
    expectEqual(GameTooltip.item, nil)
    expectContains(table.concat(GameTooltip.lines, "\n"), "choix en vente")
    expectContains(GameTooltip.lines[#GameTooltip.lines], "Maj : détails de l'objet")
    game:holdShift(true)
    expectEqual(GameTooltip.item, view.items.HEAD)
    game:holdShift(false)
    expectEqual(#GameTooltip.lines, 3, "de nouveau la courte")
    head.scripts.OnLeave(head)
    expectEqual(GameTooltip.shown, false)
end)

test("un nouvel objet porté change la poupée et les choix", function()
    local game = Start()
    local view = OpenGear(game)
    Pick(game, view, view.profile, 2)
    game.worn[1] = "|Hitem:6100::::::|h[Heaume]|h"
    game:fire("PLAYER_EQUIPMENT_CHANGED", 1)
    game:runTimers()
    expectEqual(view.items.HEAD, 6100)
    expectEqual(Badge(view, "HEAD"), nil, "rien de mieux que le heaume porté")
end)

test("des prix sans table d'équipement demandent une mise à jour", function()
    local data = Europe()
    data.format, data.gear = 2, nil
    local game = Start({ addons = { ForeverAuction_PrixEU = data } })
    local view = OpenGear(game)
    expectContains(view.notice:GetText(), "mettez Forever Auction à jour")
    expectEqual(view.items.HEAD, 6200, "la poupée montre quand même ce qui est porté")
end)
