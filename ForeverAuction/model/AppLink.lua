-- Forever Auction : un personnage et sa liste de courses, envoyés à l'app par
-- un QR code (sens jeu → app). L'app ajoute le personnage s'il lui manque
-- (prénom et nom de famille, comme dans son onglet Personnages), puis
-- remplace ou complète sa liste. Format FJ1, lu par
-- lib/data/game_list.dart dans l'app :
--
--     FJ1/EU/111/HALARIEL/SPOCKY/G:EOB.1ZX*K+C2KO*3:1ZX*6.LQ*3/<contrôle>
--
-- région, hôtel affiché, prénom et nom (majuscules, autres octets en %XX),
-- groupes séparés par « + » : but (G équipement, D donjon, R raid, O autre,
-- C<objet fabriqué>*<fabrications> recette), « : », objets (écart d'id avec
-- le précédent du groupe, « *n » si plus d'un) séparés par « . » ; contrôle
-- Adler-32. Nombres en base 36. Tout est dans le mode alphanumérique du QR.
--
-- Le QR contient une adresse : lu par l'appareil photo d'un téléphone sans
-- l'app, il ouvre une page qui explique où le lire. Les données sont après
-- le « # » : le navigateur ne les envoie jamais au serveur.
local _, ns = ...

local format, floor, concat, sort = string.format, math.floor, table.concat, table.sort

ns.APP_ADDRESS = "https://foreverauction.web.app/j#"

-- Au-delà, le QR serait trop fin pour la caméra.
local MAX_VERSION = 25

local GOALS = { g = "G", d = "D", r = "R", o = "O" }
local DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"

local function Base36(n)
    n = floor(n or 0)
    if n <= 0 then
        return "0"
    end
    local out = {}
    while n > 0 do
        local digit = n % 36
        out[#out + 1] = DIGITS:sub(digit + 1, digit + 1)
        n = (n - digit) / 36
    end
    return string.reverse(concat(out))
end
ns.Base36Upper = Base36

local function Adler32(text)
    local a, b = 1, 0
    for i = 1, #text do
        a = (a + text:byte(i)) % 65521
        b = (b + a) % 65521
    end
    return b * 65536 + a
end

-- Nom en caractères du mode alphanumérique du QR : lettres en majuscules,
-- tout autre octet en %XX (accents compris). L'app compare sans la casse.
local function EncodedName(name)
    return (name or ""):gsub("[^A-Za-z0-9]", function(c)
        return format("%%%02X", c:byte())
    end):upper()
end

local function Goal(group)
    if group.goal == "c" then
        local goal = "C" .. (group.crafted and Base36(group.crafted) or "")
        if group.crafts and group.crafts > 1 then
            goal = goal .. "*" .. Base36(group.crafts)
        end
        return goal
    end
    return GOALS[group.goal] or "O"
end

-- Objets d'un groupe, par id croissant ; le même objet deux fois dans un
-- groupe donne une ligne, quantités ajoutées. Renvoie le texte et le nombre
-- de lignes.
local function Items(group)
    local quantities, ids = {}, {}
    for _, entry in ipairs(group.items) do
        if entry.item and entry.quantity and entry.quantity > 0 then
            if not quantities[entry.item] then
                ids[#ids + 1] = entry.item
            end
            quantities[entry.item] = (quantities[entry.item] or 0) + entry.quantity
        end
    end
    sort(ids)
    local out, previous = {}, 0
    for i, item in ipairs(ids) do
        local text = Base36(item - previous)
        if quantities[item] ~= 1 then
            text = text .. "*" .. Base36(quantities[item])
        end
        out[i] = text
        previous = item
    end
    return concat(out, "."), #out
end

-- Groupes de la liste du jeu qui sont ceux de [character] (par son prénom).
function ns.LinkGroups(character)
    local groups = {}
    for _, group in ipairs(ns.List.Get().groups) do
        if group.character == character.name and #group.items > 0 then
            groups[#groups + 1] = group
        end
    end
    return groups
end

local function Payload(character, groups, house)
    local parts = {}
    for _, group in ipairs(groups) do
        local items, count = Items(group)
        if count > 0 then
            parts[#parts + 1] = Goal(group) .. ":" .. items
        end
    end
    local region = character.region == 1 and "US" or "EU"
    local body = format("FJ1/%s/%d/%s/%s/%s", region, house or 0, EncodedName(character.name),
        EncodedName(character.surname), concat(parts, "+"))
    return body .. "/" .. Base36(Adler32(body))
end

local function Segments(payload)
    return { { mode = "byte", text = ns.APP_ADDRESS }, { mode = "alphanumeric", text = payload } }
end

-- Le QR d'un personnage : { payload, text, qr, lines, dropped }. Le niveau
-- de correction M d'abord (plus sûr), L si la liste est longue ; si elle ne
-- tient toujours pas, ses derniers groupes restent dans le jeu (dropped :
-- nombre de lignes laissées).
function ns.AppLink(character)
    local groups, house = ns.LinkGroups(character), ns.ActiveHouse()
    local total = 0
    for _, group in ipairs(groups) do
        total = total + select(2, Items(group))
    end
    local kept, payload, level = #groups, nil, "M"
    payload = Payload(character, groups, house)
    if not ns.QR.Version(Segments(payload), "M", MAX_VERSION) then
        level = "L"
        while kept > 0 and not ns.QR.Version(Segments(payload), "L", MAX_VERSION) do
            kept = kept - 1
            local first = {}
            for i = 1, kept do
                first[i] = groups[i]
            end
            payload = Payload(character, first, house)
        end
    end
    local lines = 0
    for i = 1, kept do
        lines = lines + select(2, Items(groups[i]))
    end
    local qr = ns.QR.Encode(Segments(payload), level, MAX_VERSION)
    return { payload = payload, text = ns.APP_ADDRESS .. payload, qr = qr, lines = lines, dropped = total - lines }
end
