-- Tests de la vue Donjon / Raid : liste du personnage connecté (guerrier de
-- niveau 30 d'office), cases à cocher, nombre de donjons, raid avant le
-- niveau 60 sous un avertissement, spécialisation, bandages selon le
-- Secourisme, ajout à la liste, volet de la recherche de groupe.

-- Prix de l'hôtel 111 : potion de soins supérieure, pain et viande du palier
-- 25, élixir de force d'ogre, parchemin de Force II, bandage épais, et les
-- objets d'une soirée de raid.
local function Data()
    local data = Europe()
    data.houses[111].items = EncodeItems({
        { 1710, 2000, 50 }, { 4544, 30, 100 }, { 3771, 40, 100 }, { 3391, 500, 20 }, { 2289, 300, 20 },
        { 3531, 150, 40 }, { 13446, 9000, 50 }, { 13457, 7000, 20 }, { 12404, 400, 50 }, { 9206, 3000, 20 },
        { 10310, 900, 20 },
    })
    return data
end

local function Start(options)
    options = options or {}
    local game = Game.start({ now = NOW, level = options.level, classId = options.classId,
        addons = { ForeverAuction_PrixEU = Data() } })
    game.itemNames[1710], game.itemNames[4544], game.itemNames[3391] = "Potion de soins supérieure", "Pain",
        "Élixir de force d'ogre"
    game:login()
    game:runTimers()
    return game
end

local function OpenPrep(game)
    game:openAuctionHouse("Alliance")
    local dock = game:dock()
    game:click(dock.tabs.buttons.prep)
    return dock.customs.prep, dock
end

-- Textes d'un menu ou d'une liste, séparés par des virgules.
local function Texts(entries)
    local out = {}
    for _, entry in ipairs(entries) do
        out[#out + 1] = entry.text
    end
    return table.concat(out, ",")
end

local function Items(view)
    local out = {}
    for _, row in ipairs(view.list.entries) do
        if row.item then
            out[#out + 1] = row.item
        end
    end
    return table.concat(out, ",")
end

test("donjon d'un guerrier de niveau 30 : potions, nourriture la moins chère, le bonus le plus rentable", function()
    local game = Start()
    local view, dock = OpenPrep(game)
    expectEqual(view.tabs.buttons.dungeon.selected, true)
    expectEqual(view.role.text:GetText(), "Montée", "sans talent")
    expectEqual(ForeverAuction.PrepList("dungeon").role, "melee", "le premier rôle de l'app pour un guerrier")
    -- Élixir de force d'ogre : +8 pour 500 pc l'heure ; parchemin de Force II : +9 pour 2 × 300 pc.
    expectEqual(Items(view), "1710,4544,3391")
    local rows = view.list.entries
    expectEqual(rows[1].amount, "× 1", "nombre de donjons")
    expectEqual(rows[2].count, "× 3")
    expectEqual(rows[2].tag, "list")
    expectEqual(rows[2].check, true, "cochée d'office")
    expectEqual(rows[3].count, "× 10")
    expectContains(rows[4].text, "+8 Force")
    expectContains(rows[5].text, "Secourisme", "rappel : le Secourisme n'est pas encore vu")
    -- 3 × 20 pa + 10 × 30 pc + 5 pa = 68 pa.
    expectEqual(dock.total:GetText(), "À acheter : 68s 0c")
end)

test("une case décochée grise la ligne, la sort du total et de la liste", function()
    local game = Start()
    local view, dock = OpenPrep(game)
    game:click(view.list.rows[2].box)
    local row = view.list.entries[2]
    expectEqual(row.check, false)
    expectEqual(row.text, "|cff9d9d9dPotion de soins supérieure|r")
    expectEqual(dock.total:GetText(), "À acheter : 8s 0c")
    game:click(dock.footerActions[2])
    local group = ForeverAuctionDB.list.groups[1]
    expectEqual(group.goal, "d")
    expectEqual(#group.items, 2)
    expectEqual(group.items[1].item, 4544)
    expectContains(game:lastChat(), "ajouté à votre liste : donjon (2 objets).")
end)

test("deux donjons : deux fois les quantités, ajoutées à la liste", function()
    local game = Start()
    local view, dock = OpenPrep(game)
    game:click(view.list.rows[1].actions[1])
    expectEqual(view.list.entries[1].amount, "× 2")
    expectEqual(view.list.entries[2].count, "× 6")
    game:click(dock.footerActions[2])
    expectEqual(ForeverAuctionDB.list.groups[1].items[1].quantity, 6)
end)

test("ce que le personnage a déjà compte : une coche verte", function()
    local game = Start()
    game.bags[0] = { { 1710, 3 } }
    game:fire("BAG_UPDATE_DELAYED")
    local view = OpenPrep(game)
    expectEqual(view.list.entries[2].tag, "check")
    expectEqual(view.list.entries[2].count, nil)
end)

test("la spécialisation Protection change la liste ; le choix est gardé par personnage", function()
    local game = Start()
    local view = OpenPrep(game)
    game:click(view.role)
    expectEqual(Texts(view.menu.list.entries), "Montée,Armes,Fureur,Protection", "les spécialisations du guerrier")
    game:click(view.menu.list.rows[4])
    game:runTimers()
    expectEqual(view.role.text:GetText(), "Protection")
    expectEqual(ForeverAuction.PrepList("dungeon").role, "tank")
    expectEqual(ForeverAuctionCharDB.specs[0], "protection", "sans talent")
end)

test("le rôle suit la spécialisation : un guerrier protection est tank, un armes en mêlée", function()
    local game = Start()
    game.talents = { 0, 2, 11 }
    local view = OpenPrep(game)
    expectEqual(view.role.text:GetText(), "Protection")
    expectEqual(ForeverAuction.PrepList("dungeon").role, "tank")
    -- Les talents changent : la liste suit.
    game.talents = { 14, 0, 3 }
    game:fire("CHARACTER_POINTS_CHANGED")
    game:runTimers()
    expectEqual(view.role.text:GetText(), "Armes")
    expectEqual(ForeverAuction.PrepList("dungeon").role, "melee")
end)

test("un autre rôle choisi est gardé pour cette spécialisation seulement", function()
    local game = Start()
    game.talents = { 14, 0, 3 }
    local view = OpenPrep(game)
    game:click(view.role)
    expectEqual(Texts(view.menu.list.entries), "Armes,Fureur,Protection", "avec des talents, pas de « Montée »")
    expectEqual(view.menu.list.entries[1].icon, "radio_on")
    game:click(view.menu.list.rows[3])
    game:runTimers()
    expectEqual(view.role.text:GetText(), "Protection")
    expectEqual(ForeverAuctionCharDB.specs[1], "protection")
    game.talents = { 0, 0, 12 }
    game:fire("CHARACTER_POINTS_CHANGED")
    game:runTimers()
    expectEqual(view.role.text:GetText(), "Protection", "celle des talents")
    game.talents = { 0, 12, 0 }
    game:fire("CHARACTER_POINTS_CHANGED")
    game:runTimers()
    expectEqual(view.role.text:GetText(), "Fureur", "pas de choix pour Fureur : celle des talents")
    game.talents = { 14, 0, 3 }
    game:fire("CHARACTER_POINTS_CHANGED")
    game:runTimers()
    expectEqual(view.role.text:GetText(), "Protection", "le choix fait avec Armes revient")
    -- Revenir à la spécialisation des talents efface le choix.
    game:click(view.role)
    game:click(view.menu.list.rows[1])
    expectEqual(ForeverAuctionCharDB.specs[1], nil)
end)

test("le rôle choisi avant la spécialisation vaut pour le personnage sans talent", function()
    local game = Game.start({ now = NOW, addons = { ForeverAuction_PrixEU = Data() } })
    ForeverAuctionCharDB = { prep = { mode = "dungeon", role = "tank" } }
    game:login()
    expectEqual(ForeverAuction.Spec.Role(1), "tank")
    expectEqual(ForeverAuction.Spec.Current(1).name, "Protection")
    expectEqual(ForeverAuctionCharDB.prep.role, nil)
end)

test("un rôle choisi avant la 0.10.10 désigne la spécialisation de ce rôle, celle des talents d'abord", function()
    local game = Game.start({ now = NOW, classId = 11, addons = { ForeverAuction_PrixEU = Data() } })
    ForeverAuctionCharDB = { roles = { [2] = "tank", [3] = "melee" } }
    game.talents = { 0, 20, 0 }
    game:login()
    expectEqual(ForeverAuction.Spec.Current(11).name, "Farouche (tank)")
    expectEqual(ForeverAuctionCharDB.roles, nil, "repris dans specs")
    expectEqual(ForeverAuctionCharDB.specs[2], "tank")
    game.talents = { 0, 0, 20 }
    game:fire("CHARACTER_POINTS_CHANGED")
    expectEqual(ForeverAuction.Spec.Current(11).name, "Farouche (DPS)", "restauration avec le choix mêlée")
end)

test("chasseur : Maîtrise des bêtes, Précision, Survie, toutes à distance", function()
    local game = Start({ classId = 3 })
    game.talents = { 0, 21, 5 }
    game:fire("CHARACTER_POINTS_CHANGED")
    local view = OpenPrep(game)
    expectEqual(view.role.text:GetText(), "Précision")
    game:click(view.role)
    expectEqual(Texts(view.menu.list.entries), "Maîtrise des bêtes,Précision,Survie")
    game:click(view.menu.list.rows[3])
    game:runTimers()
    expectEqual(view.role.text:GetText(), "Survie")
    expectEqual(ForeverAuction.PrepList("dungeon").role, "ranged")
end)

test("druide : Équilibre, Farouche en DPS ou en tank, Restauration", function()
    local game = Start({ classId = 11 })
    game.talents = { 0, 31, 0 }
    game:fire("CHARACTER_POINTS_CHANGED")
    local view = OpenPrep(game)
    expectEqual(view.role.text:GetText(), "Farouche (DPS)", "farouche en DPS d'office")
    expectEqual(ForeverAuction.PrepList("dungeon").role, "melee")
    game:click(view.role)
    expectEqual(Texts(view.menu.list.entries), "Équilibre,Farouche (DPS),Farouche (tank),Restauration")
    game:click(view.menu.list.rows[3])
    game:runTimers()
    expectEqual(view.role.text:GetText(), "Farouche (tank)")
    expectEqual(ForeverAuction.PrepList("dungeon").role, "tank")
    game:click(view.role)
    game:click(view.menu.list.rows[4])
    game:runTimers()
    expectEqual(ForeverAuction.PrepList("dungeon").role, "healer")
end)

test("le menu des spécialisations est le même dans Donjon / Raid et Équipement, et le choix vaut pour les deux", function()
    local game = Start()
    game.talents = { 14, 0, 3 }
    game:fire("CHARACTER_POINTS_CHANGED")
    local view, dock = OpenPrep(game)
    game:click(view.role)
    local prepMenu = Texts(view.menu.list.entries)
    game:click(view.menu.list.rows[3])
    game:runTimers()
    game:click(dock.tabs.buttons.gear)
    game:runTimers()
    local gear = dock.customs.gear
    expectEqual(gear.role.text:GetText(), "Protection")
    game:click(gear.role)
    expectEqual(Texts(gear.menu.list.entries), prepMenu)
    expectEqual(gear.menu.list.entries[3].icon, "radio_on")
    expectEqual(ForeverAuction.Outfit.Current().sheet.role, "tank")
end)

test("avant le niveau 60, le raid montre sa liste sous un avertissement", function()
    local game = Start()
    local view, dock = OpenPrep(game)
    game:click(view.tabs.buttons.raid)
    local warning = view.list.entries[1]
    expectContains(warning.text, "Raid prévu pour le niveau 60 (vous : niveau 30)")
    expectEqual(warning.texture, "Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew")
    expectContains(warning.tip, "niveau plus élevé")
    expectContains(view.list.entries[2].text, "Soirées de raid (3 h)")
    expectContains(Items(view), "13446,13457")
    expectEqual(view.empty:GetText(), "")
    game:click(dock.footerActions[2])
    expectEqual(ForeverAuctionDB.list.groups[1].goal, "r", "ajoutée à la liste comme au niveau 60")
end)

test("raid au niveau 60 : potions majeures, protection contre le feu, pierre à aiguiser, pour une soirée", function()
    local game = Start({ level = 60 })
    local view, dock = OpenPrep(game)
    game:click(view.tabs.buttons.raid)
    expectContains(Items(view), "13446,13457")
    expectContains(Items(view), "12404")
    expectContains(view.list.entries[1].text, "Soirées de raid (3 h)")
    game:click(dock.footerActions[2])
    expectEqual(ForeverAuctionDB.list.groups[1].goal, "r")
end)

test("le Secourisme noté donne les bandages de sa compétence", function()
    local game = Start()
    game.profession = { professionName = "Secourisme", professionID = 129, skillLevel = 80, maxSkillLevel = 150,
        skillModifier = 0 }
    game.recipes = {}
    game:openProfession()
    game:fire("TRADE_SKILL_CLOSE")
    ProfessionsFrame.shown = false
    local view = OpenPrep(game)
    expectContains(Items(view), "3531")
    for _, row in ipairs(view.list.entries) do
        expectNotContains(row.text, "Secourisme")
    end
end)

test("sur la carte du monde, l'oreille va à gauche du bouton agrandir / réduire, au-dessus du cadre", function()
    local game = Start()
    -- La carte de Forever : croix et bouton agrandir / réduire dans son cadre, plus haut qu'elle.
    WorldMapFrame = CreateFrame("Frame")
    local border = CreateFrame("Frame")
    border.shown = true
    border:SetFrameLevel(500)
    border.CloseButton = CreateFrame("Button")
    border.CloseButton.shown = true
    border.CloseButton:SetFrameLevel(510)
    border.MaximizeMinimizeFrame = CreateFrame("Frame")
    border.MaximizeMinimizeFrame.shown = true
    WorldMapFrame.BorderFrame = border
    game:fire("ADDON_LOADED", "Blizzard_WorldMap")
    WorldMapFrame.shown = true
    WorldMapFrame.scripts.OnShow(WorldMapFrame)
    game:runTimers()
    local dock = game:dock()
    local ear = game:ear("worldmap")
    expectEqual(ear.points[1][1], "RIGHT")
    expectEqual(ear.points[1][2], border.MaximizeMinimizeFrame, "à gauche du bouton agrandir / réduire")
    expectEqual(ear:GetFrameLevel(), 512, "au-dessus de la croix et du cadre")
    game:click(ear)
    expectEqual(dock:IsShown(), true)
    expectEqual(dock.panel:GetFrameLevel() > 510, true, "le volet aussi")
    WorldMapFrame = nil
end)

test("à côté de la recherche de groupe, chargée après la connexion : volet fermé d'office, l'oreille l'ouvre", function()
    local game = Start()
    LFGParentFrame = CreateFrame("Frame")
    game:fire("ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
    LFGParentFrame.shown = true
    LFGParentFrame.scripts.OnShow(LFGParentFrame)
    game:runTimers()
    local dock = game:dock()
    expectEqual(dock:IsShown(), false)
    game:click(game:ear("groupfinder"))
    expectEqual(dock:IsShown(), true)
    expectEqual(dock.tabs.buttons.prep.selected, true)
    expectEqual(Items(dock.customs.prep), "1710,4544,3391")
    LFGParentFrame = nil
end)
