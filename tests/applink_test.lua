-- Tests du sens jeu → app : encodeur de QR codes, texte FJ1 d'un personnage
-- et de sa liste de courses, fenêtre « Envoyer à l'app ».

-- Mêmes exemples que test/game_list_test.dart dans l'app : l'app lit
-- exactement ce que l'addon écrit. Calculés à part (Python), pas par l'addon.
local EXAMPLE = "FJ1/EU/111/HALARIEL/SPOCKY/G:1ZX*K.COE+C1W6*3:L9*6.1AS*3+D:3A*5/1WZLR2F"
local ACCENTED = "FJ1/US/0/%C3%89LO%C3%AFSE/DE%20LA%20TOUR//1J672CE"

local function Join(values)
    local out = {}
    for i, value in ipairs(values) do
        out[i] = tostring(value)
    end
    return table.concat(out, ",")
end

local function Start(options)
    options = options or {}
    local game = Game.start({ now = NOW, region = options.region, name = options.name, surname = options.surname,
        db = options.db, addons = options.addons or { ForeverAuction_PrixEU = Europe() } })
    game:login()
    return game
end

-- La liste de l'exemple : équipement, une recette (3 Élixirs de Force
-- mineure), un donjon ; et un groupe d'un autre personnage, pas envoyé.
local function FillList()
    local List = ForeverAuction.List
    List.Add({ goal = "g", items = { { item = 19019, quantity = 1 }, { item = 2589, quantity = 20 } } })
    List.Add({ goal = "c", crafted = 2454, crafts = 3, items = { { item = 765, quantity = 6 }, { item = 2449, quantity = 3 } } })
    List.Add({ goal = "d", items = { { item = 118, quantity = 5 } } })
    List.Add({ character = "Brumelin", goal = "g", items = { { item = 2589, quantity = 2 } } })
end

-- ---------------------------------------------------------------------------
-- Encodeur

test("QR : codes de données et de correction de HELLO WORLD en 1-M, l'exemple classique", function()
    Game.start({ now = NOW })
    local QR = ForeverAuction.QR
    local data = QR.DataCodewords({ { mode = "alphanumeric", text = "HELLO WORLD" } }, 1, "M")
    expectEqual(Join(data), "32,91,11,120,209,114,220,77,67,64,236,17,236,17,236,17")
    expectEqual(Join(QR.ErrorCodewords(data, 10)), "196,35,39,119,235,215,231,226,93,23")
end)

test("QR : information de version, celle de la norme", function()
    Game.start({ now = NOW })
    local QR = ForeverAuction.QR
    expectEqual(QR.VersionBits(7), 0x07C94)
    expectEqual(QR.VersionBits(8), 0x085BC)
    expectEqual(QR.VersionBits(9), 0x09A99)
    expectEqual(QR.VersionBits(10), 0x0A4D3)
end)

test("QR : ou exclusif en arithmétique, comme bit.bxor du jeu", function()
    Game.start({ now = NOW })
    local Xor = ForeverAuction.QR.Xor
    expectEqual(Xor(0x11D, 0x100), 0x1D)
    expectEqual(Xor(0x5412, 0), 0x5412)
    expectEqual(Xor(170, 85), 255)
end)

test("QR : plus petite version qui tient, 25 au plus", function()
    Game.start({ now = NOW })
    local QR = ForeverAuction.QR
    expectEqual(QR.Version({ { mode = "alphanumeric", text = string.rep("A", 20) } }, "M"), 1)
    expectEqual(QR.Version({ { mode = "alphanumeric", text = string.rep("A", 21) } }, "M"), 2)
    expectEqual(QR.Version({ { mode = "alphanumeric", text = string.rep("A", 3000) } }, "M"), nil)
    expectEqual(QR.Encode({ { mode = "alphanumeric", text = string.rep("A", 3000) } }, "M"), nil)
    local ok = pcall(QR.Encode, { { mode = "alphanumeric", text = "abc" } }, "M")
    expectEqual(ok, false, "minuscules : pas du mode alphanumérique")
end)

test("QR : repères, synchronisation, module sombre et taille de la version", function()
    Game.start({ now = NOW })
    local QR = ForeverAuction.QR
    local m = QR.Encode({ { mode = "byte", text = ForeverAuction.APP_ADDRESS }, { mode = "alphanumeric", text = EXAMPLE } })
    local rows = QR.Rows(m)
    expectEqual(m.size, m.version * 4 + 17)
    expectEqual(#rows, m.size)
    for _, y in ipairs({ 1, 7 }) do
        expectEqual(rows[y]:sub(1, 8), "#######.", "repère en haut à gauche, ligne " .. y)
        expectEqual(rows[y]:sub(-8), ".#######", "repère en haut à droite, ligne " .. y)
        expectEqual(rows[m.size - 7 + y]:sub(1, 8), "#######.", "repère en bas à gauche")
    end
    expectEqual(rows[3]:sub(1, 7), "#.###.#")
    expectEqual(rows[7]:sub(9, 15), "#.#.#.#", "ligne de synchronisation")
    expectEqual(rows[m.size - 7]:sub(9, 9), "#", "module sombre")
end)

-- ---------------------------------------------------------------------------
-- Texte FJ1

test("FJ1 : région, hôtel, prénom et nom, groupes de la liste du personnage seulement", function()
    Start()
    FillList()
    local link = ForeverAuction.AppLink(ForeverAuction.MyCharacter())
    expectEqual(link.payload, EXAMPLE)
    expectEqual(link.text, "https://foreverauction.web.app/j#" .. EXAMPLE)
    expectEqual(link.lines, 5)
    expectEqual(link.dropped, 0)
    expectEqual(link.qr.size, link.qr.version * 4 + 17)
end)

test("FJ1 : nom accentué et nom de famille avec espaces en %XX, liste vide, sans prix", function()
    Start({ region = 1, name = "Éloïse", surname = "de la Tour", addons = { ForeverAuction_PrixUS = "MISSING" } })
    local link = ForeverAuction.AppLink(ForeverAuction.MyCharacter())
    expectEqual(link.payload, ACCENTED)
    expectEqual(link.lines, 0)
end)

test("FJ1 : le même objet deux fois dans un groupe donne une ligne", function()
    Start()
    ForeverAuction.List.Add({ goal = "o", items = { { item = 118, quantity = 2 }, { item = 118, quantity = 3 } } })
    local link = ForeverAuction.AppLink(ForeverAuction.MyCharacter())
    expectContains(link.payload, "/O:3A*5/")
    expectEqual(link.lines, 1)
end)

test("FJ1 : liste trop longue pour un QR lisible, les derniers groupes restent dans le jeu", function()
    Start()
    for g = 1, 40 do
        local items = {}
        for i = 1, 12 do
            items[i] = { item = 20000 + g * 1000 + i * 37, quantity = 150 }
        end
        ForeverAuction.List.Add({ goal = "c", crafted = 50000 + g, crafts = 2, items = items })
    end
    local link = ForeverAuction.AppLink(ForeverAuction.MyCharacter())
    expectEqual(link.dropped > 0, true, "tout ne tient pas")
    expectEqual(link.lines + link.dropped, 480)
    expectEqual(link.lines > 150, true, "mais une bonne part tient : " .. link.lines)
    expectEqual(link.qr.version <= 25, true)
    expectContains(link.payload, "/C12KX*2:", "le premier groupe part (objet 50001)")
end)

-- ---------------------------------------------------------------------------
-- Fenêtre

test("/fah app : le QR du personnage connecté, son nom complet et ses lignes", function()
    local game = Start()
    FillList()
    game:slash("app")
    expectEqual(ForeverAuction.appLinkFrame:IsShown(), true)
    expectEqual(ForeverAuction.appLinkShown.payload, EXAMPLE)
    expectEqual(ForeverAuction.appLinkName:GetText(), "Halariel Spocky")
    expectContains(ForeverAuction.appLinkSummary:GetText(), "5 objets à acheter")
    expectContains(ForeverAuction.appLinkHint:GetText(), "|t Importer du jeu, puis visez ce code", "l'icône du bouton de l'app")
    expectEqual(ForeverAuction.appLinkModules > 100, true, "le QR est dessiné")
end)

test("liste vide : le QR ajoute seulement le personnage", function()
    local game = Start()
    game:slash("app")
    expectContains(ForeverAuction.appLinkSummary:GetText(), "l'app ajoutera seulement le personnage")
end)

test("la liste change pendant que le QR est à l'écran : il est redessiné", function()
    local game = Start()
    game:slash("app")
    ForeverAuction.List.Add({ goal = "d", items = { { item = 118, quantity = 5 } } })
    expectContains(ForeverAuction.appLinkShown.payload, "/D:3A*5/")
end)

test("la vue Liste a un bouton pour envoyer à l'app ; sans le lien, ni /fah app ni bouton", function()
    local game = Start()
    game:slash("app")
    expectEqual(ForeverAuction.appLinkFrame:IsShown(), true)
    Game.start({ now = NOW, appLink = false, addons = { ForeverAuction_PrixEU = Europe() } }):login()
    ForeverAuction.appLinkFrame = nil
    SlashCmdList.FOREVERAUCTION("app")
    expectEqual(ForeverAuction.appLinkFrame, nil)
end)
