-- Forever Auction : encodeur de QR codes (norme ISO/IEC 18004), pour envoyer
-- à l'app ce que possède un personnage (AppLink.lua). Modes octet et
-- alphanumérique, niveaux de correction L et M, versions 1 à 25 : assez pour
-- un écran de PC lu par la caméra d'un téléphone.
--
-- Pur Lua 5.1, sans fenêtre ni API du jeu : testé hors du jeu, et chaque
-- matrice des tests est relue par un vrai décodeur (test/addon_qr_test.dart
-- dans l'app). Table des blocs tirée de la norme (comme dans zxing).
local _, ns = ...

local QR = {}
ns.QR = QR

local floor, max, abs = math.floor, math.max, math.abs

QR.MAX_VERSION = 25

-- Ou exclusif : celui du jeu (bit.bxor), sinon en arithmétique (tests).
local Xor = bit and bit.bxor or function(a, b)
    local result, power = 0, 1
    while a > 0 or b > 0 do
        local x, y = a % 2, b % 2
        if x ~= y then
            result = result + power
        end
        a, b, power = (a - x) / 2, (b - y) / 2, power * 2
    end
    return result
end
QR.Xor = Xor

-- Par version : centres des motifs d'alignement ; par niveau : codes de
-- correction par bloc, puis { nombre de blocs, codes de données par bloc }.
local VERSIONS = {
    [1] = { align = {}, L = { 7, { 1, 19 } }, M = { 10, { 1, 16 } } },
    [2] = { align = { 6, 18 }, L = { 10, { 1, 34 } }, M = { 16, { 1, 28 } } },
    [3] = { align = { 6, 22 }, L = { 15, { 1, 55 } }, M = { 26, { 1, 44 } } },
    [4] = { align = { 6, 26 }, L = { 20, { 1, 80 } }, M = { 18, { 2, 32 } } },
    [5] = { align = { 6, 30 }, L = { 26, { 1, 108 } }, M = { 24, { 2, 43 } } },
    [6] = { align = { 6, 34 }, L = { 18, { 2, 68 } }, M = { 16, { 4, 27 } } },
    [7] = { align = { 6, 22, 38 }, L = { 20, { 2, 78 } }, M = { 18, { 4, 31 } } },
    [8] = { align = { 6, 24, 42 }, L = { 24, { 2, 97 } }, M = { 22, { 2, 38 }, { 2, 39 } } },
    [9] = { align = { 6, 26, 46 }, L = { 30, { 2, 116 } }, M = { 22, { 3, 36 }, { 2, 37 } } },
    [10] = { align = { 6, 28, 50 }, L = { 18, { 2, 68 }, { 2, 69 } }, M = { 26, { 4, 43 }, { 1, 44 } } },
    [11] = { align = { 6, 30, 54 }, L = { 20, { 4, 81 } }, M = { 30, { 1, 50 }, { 4, 51 } } },
    [12] = { align = { 6, 32, 58 }, L = { 24, { 2, 92 }, { 2, 93 } }, M = { 22, { 6, 36 }, { 2, 37 } } },
    [13] = { align = { 6, 34, 62 }, L = { 26, { 4, 107 } }, M = { 22, { 8, 37 }, { 1, 38 } } },
    [14] = { align = { 6, 26, 46, 66 }, L = { 30, { 3, 115 }, { 1, 116 } }, M = { 24, { 4, 40 }, { 5, 41 } } },
    [15] = { align = { 6, 26, 48, 70 }, L = { 22, { 5, 87 }, { 1, 88 } }, M = { 24, { 5, 41 }, { 5, 42 } } },
    [16] = { align = { 6, 26, 50, 74 }, L = { 24, { 5, 98 }, { 1, 99 } }, M = { 28, { 7, 45 }, { 3, 46 } } },
    [17] = { align = { 6, 30, 54, 78 }, L = { 28, { 1, 107 }, { 5, 108 } }, M = { 28, { 10, 46 }, { 1, 47 } } },
    [18] = { align = { 6, 30, 56, 82 }, L = { 30, { 5, 120 }, { 1, 121 } }, M = { 26, { 9, 43 }, { 4, 44 } } },
    [19] = { align = { 6, 30, 58, 86 }, L = { 28, { 3, 113 }, { 4, 114 } }, M = { 26, { 3, 44 }, { 11, 45 } } },
    [20] = { align = { 6, 34, 62, 90 }, L = { 28, { 3, 107 }, { 5, 108 } }, M = { 26, { 3, 41 }, { 13, 42 } } },
    [21] = { align = { 6, 28, 50, 72, 94 }, L = { 28, { 4, 116 }, { 4, 117 } }, M = { 26, { 17, 42 } } },
    [22] = { align = { 6, 26, 50, 74, 98 }, L = { 28, { 2, 111 }, { 7, 112 } }, M = { 28, { 17, 46 } } },
    [23] = { align = { 6, 30, 54, 78, 102 }, L = { 30, { 4, 121 }, { 5, 122 } }, M = { 28, { 4, 47 }, { 14, 48 } } },
    [24] = { align = { 6, 28, 54, 80, 106 }, L = { 30, { 6, 117 }, { 4, 118 } }, M = { 28, { 6, 45 }, { 14, 46 } } },
    [25] = { align = { 6, 32, 58, 84, 110 }, L = { 26, { 8, 106 }, { 4, 107 } }, M = { 28, { 8, 47 }, { 13, 48 } } },
}

-- Bits du niveau dans l'information de format.
local LEVEL_BITS = { L = 1, M = 0 }

local ALPHANUMERIC = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:"
local ALPHANUMERIC_VALUE = {}
for i = 1, #ALPHANUMERIC do
    ALPHANUMERIC_VALUE[ALPHANUMERIC:sub(i, i)] = i - 1
end

-- Le texte n'a que des caractères du mode alphanumérique (chiffres,
-- majuscules sans accent, espace et $ % * + - . / :).
function QR.IsAlphanumeric(text)
    return not text:find("[^0-9A-Z $%%*+%-./:]")
end

-- ---------------------------------------------------------------------------
-- Corps de Galois GF(256), polynôme 0x11D

local EXP, LOG = {}, {}
do
    local x = 1
    for i = 0, 254 do
        EXP[i], LOG[x] = x, i
        x = x * 2
        if x >= 256 then
            x = Xor(x, 0x11D)
        end
    end
    for i = 255, 509 do
        EXP[i] = EXP[i - 255]
    end
end

local function Multiply(a, b)
    if a == 0 or b == 0 then
        return 0
    end
    return EXP[LOG[a] + LOG[b]]
end

-- Polynôme générateur de degré n, coefficients du plus haut au plus bas.
local generators = {}
local function Generator(degree)
    local g = generators[degree]
    if g then
        return g
    end
    g = { 1 }
    for i = 0, degree - 1 do
        local product = {}
        for j = 1, #g + 1 do
            product[j] = Xor(g[j] or 0, g[j - 1] and Multiply(g[j - 1], EXP[i]) or 0)
        end
        g = product
    end
    generators[degree] = g
    return g
end

-- Codes de correction (Reed-Solomon) d'un bloc de données.
function QR.ErrorCodewords(data, degree)
    local g = Generator(degree)
    local rest = {}
    for i = 1, degree do
        rest[i] = 0
    end
    for _, byte in ipairs(data) do
        local factor = Xor(byte, rest[1])
        for i = 1, degree - 1 do
            rest[i] = rest[i + 1]
        end
        rest[degree] = 0
        if factor ~= 0 then
            for i = 1, degree do
                rest[i] = Xor(rest[i], Multiply(g[i + 1], factor))
            end
        end
    end
    return rest
end

-- ---------------------------------------------------------------------------
-- Données : segments, puis codes de données et de correction entrelacés

local function Append(bits, value, length)
    for i = length - 1, 0, -1 do
        bits[#bits + 1] = floor(value / 2 ^ i) % 2
    end
end

local function CountBits(mode, version)
    if mode == "alphanumeric" then
        return version <= 9 and 9 or (version <= 26 and 11 or 13)
    end
    return version <= 9 and 8 or 16
end

local function DataCodewords(version, level)
    local spec, total = VERSIONS[version][level], 0
    for i = 2, #spec do
        total = total + spec[i][1] * spec[i][2]
    end
    return total
end

local function SegmentBits(segments, version)
    local bits = {}
    for _, segment in ipairs(segments) do
        local text = segment.text
        if segment.mode == "alphanumeric" then
            Append(bits, 2, 4)
            Append(bits, #text, CountBits("alphanumeric", version))
            for i = 1, #text - 1, 2 do
                local a = ALPHANUMERIC_VALUE[text:sub(i, i)]
                local b = ALPHANUMERIC_VALUE[text:sub(i + 1, i + 1)]
                Append(bits, a * 45 + b, 11)
            end
            if #text % 2 == 1 then
                Append(bits, ALPHANUMERIC_VALUE[text:sub(-1)], 6)
            end
        else
            Append(bits, 4, 4)
            Append(bits, #text, CountBits("byte", version))
            for i = 1, #text do
                Append(bits, text:byte(i), 8)
            end
        end
    end
    return bits
end

-- Codes de données : segments, fin, octets de remplissage 0xEC 0x11.
local function Codewords(bits, capacity)
    Append(bits, 0, math.min(4, capacity * 8 - #bits))
    while #bits % 8 ~= 0 do
        bits[#bits + 1] = 0
    end
    local bytes = {}
    for i = 1, #bits, 8 do
        local byte = 0
        for j = 0, 7 do
            byte = byte * 2 + bits[i + j]
        end
        bytes[#bytes + 1] = byte
    end
    local pad = 0xEC
    while #bytes < capacity do
        bytes[#bytes + 1] = pad
        pad = pad == 0xEC and 0x11 or 0xEC
    end
    return bytes
end

-- Blocs de données, leurs codes de correction, le tout entrelacé.
local function Interleave(data, version, level)
    local spec = VERSIONS[version][level]
    local degree, blocks, position = spec[1], {}, 1
    for i = 2, #spec do
        for _ = 1, spec[i][1] do
            local block = {}
            for j = 1, spec[i][2] do
                block[j] = data[position]
                position = position + 1
            end
            blocks[#blocks + 1] = { data = block, ec = QR.ErrorCodewords(block, degree) }
        end
    end
    local out, longest = {}, 0
    for _, block in ipairs(blocks) do
        longest = max(longest, #block.data)
    end
    for j = 1, longest do
        for _, block in ipairs(blocks) do
            if block.data[j] then
                out[#out + 1] = block.data[j]
            end
        end
    end
    for j = 1, degree do
        for _, block in ipairs(blocks) do
            out[#out + 1] = block.ec[j]
        end
    end
    return out
end

-- ---------------------------------------------------------------------------
-- Matrice : motifs fixes, données en zigzag, masque

local function Bit(value, i)
    return floor(value / 2 ^ i) % 2 == 1
end

local function NewMatrix(version)
    local size = version * 4 + 17
    local dark, fixed = {}, {}
    for y = 0, size - 1 do
        dark[y], fixed[y] = {}, {}
        for x = 0, size - 1 do
            dark[y][x], fixed[y][x] = false, false
        end
    end
    return { size = size, version = version, dark = dark, fixed = fixed }
end

local function SetFixed(m, x, y, isDark)
    m.dark[y][x], m.fixed[y][x] = isDark, true
end

local function DrawFormat(m, level, mask)
    local data = LEVEL_BITS[level] * 8 + mask
    local rest = data
    for _ = 1, 10 do
        rest = rest * 2
        if rest >= 1024 then
            rest = Xor(rest, 0x537)
        end
    end
    local bits = Xor(data * 1024 + rest, 0x5412)
    local size = m.size
    for i = 0, 5 do
        SetFixed(m, 8, i, Bit(bits, i))
    end
    SetFixed(m, 8, 7, Bit(bits, 6))
    SetFixed(m, 8, 8, Bit(bits, 7))
    SetFixed(m, 7, 8, Bit(bits, 8))
    for i = 9, 14 do
        SetFixed(m, 14 - i, 8, Bit(bits, i))
    end
    for i = 0, 7 do
        SetFixed(m, size - 1 - i, 8, Bit(bits, i))
    end
    for i = 8, 14 do
        SetFixed(m, 8, size - 15 + i, Bit(bits, i))
    end
    SetFixed(m, 8, size - 8, true)
end

-- Information de version (versions 7 et plus), code BCH (18, 6).
function QR.VersionBits(version)
    local rest = version
    for _ = 1, 12 do
        rest = rest * 2
        if rest >= 4096 then
            rest = Xor(rest, 0x1F25)
        end
    end
    return version * 4096 + rest
end

local function DrawFunctionPatterns(m, level)
    local size = m.size
    for i = 0, size - 1 do
        SetFixed(m, 6, i, i % 2 == 0)
        SetFixed(m, i, 6, i % 2 == 0)
    end
    for _, center in ipairs({ { 3, 3 }, { size - 4, 3 }, { 3, size - 4 } }) do
        for dy = -4, 4 do
            for dx = -4, 4 do
                local x, y = center[1] + dx, center[2] + dy
                if x >= 0 and x < size and y >= 0 and y < size then
                    local distance = max(abs(dx), abs(dy))
                    SetFixed(m, x, y, distance ~= 2 and distance ~= 4)
                end
            end
        end
    end
    local align = VERSIONS[m.version].align
    local count = #align
    for i = 1, count do
        for j = 1, count do
            local corner = (i == 1 and j == 1) or (i == 1 and j == count) or (i == count and j == 1)
            if not corner then
                for dy = -2, 2 do
                    for dx = -2, 2 do
                        SetFixed(m, align[i] + dx, align[j] + dy, max(abs(dx), abs(dy)) ~= 1)
                    end
                end
            end
        end
    end
    DrawFormat(m, level, 0)
    if m.version >= 7 then
        local bits = QR.VersionBits(m.version)
        for i = 0, 17 do
            local a, b = size - 11 + i % 3, floor(i / 3)
            SetFixed(m, a, b, Bit(bits, i))
            SetFixed(m, b, a, Bit(bits, i))
        end
    end
end

local function DrawCodewords(m, codewords)
    local size, total, i = m.size, #codewords * 8, 0
    local right = size - 1
    while right >= 1 do
        if right == 6 then
            right = 5
        end
        local upward = floor((right + 1) / 2) % 2 == 0
        for vertical = 0, size - 1 do
            for j = 0, 1 do
                local x = right - j
                local y = upward and size - 1 - vertical or vertical
                if not m.fixed[y][x] and i < total then
                    m.dark[y][x] = Bit(codewords[floor(i / 8) + 1], 7 - i % 8)
                    i = i + 1
                end
            end
        end
        right = right - 2
    end
end

local MASKS = {
    [0] = function(x, y) return (x + y) % 2 == 0 end,
    function(_, y) return y % 2 == 0 end,
    function(x) return x % 3 == 0 end,
    function(x, y) return (x + y) % 3 == 0 end,
    function(x, y) return (floor(x / 3) + floor(y / 2)) % 2 == 0 end,
    function(x, y) return x * y % 2 + x * y % 3 == 0 end,
    function(x, y) return (x * y % 2 + x * y % 3) % 2 == 0 end,
    function(x, y) return ((x + y) % 2 + x * y % 3) % 2 == 0 end,
}

local function ApplyMask(m, mask)
    local test = MASKS[mask]
    for y = 0, m.size - 1 do
        for x = 0, m.size - 1 do
            if not m.fixed[y][x] and test(x, y) then
                m.dark[y][x] = not m.dark[y][x]
            end
        end
    end
end

-- Pénalité d'un masque (règles de la norme) : le plus bas se lit le mieux.
local FINDER_LIKE = { { 1, 0, 1, 1, 1, 0, 1, 0, 0, 0, 0 }, { 0, 0, 0, 0, 1, 0, 1, 1, 1, 0, 1 } }

local function Penalty(m)
    local size, dark, score, darkCount = m.size, m.dark, 0, 0
    local function Line(get)
        local run, previous = 0, nil
        local values = {}
        for i = 0, size - 1 do
            local value = get(i)
            values[i] = value and 1 or 0
            if value == previous then
                run = run + 1
            else
                if run >= 5 then
                    score = score + run - 2
                end
                run, previous = 1, value
            end
        end
        if run >= 5 then
            score = score + run - 2
        end
        for start = 0, size - 11 do
            for _, pattern in ipairs(FINDER_LIKE) do
                local same = true
                for k = 1, 11 do
                    if values[start + k - 1] ~= pattern[k] then
                        same = false
                        break
                    end
                end
                if same then
                    score = score + 40
                end
            end
        end
    end
    for y = 0, size - 1 do
        Line(function(x) return dark[y][x] end)
        Line(function(x) return dark[x][y] end)
        for x = 0, size - 1 do
            if dark[y][x] then
                darkCount = darkCount + 1
            end
            if x < size - 1 and y < size - 1 then
                local v = dark[y][x]
                if dark[y][x + 1] == v and dark[y + 1][x] == v and dark[y + 1][x + 1] == v then
                    score = score + 3
                end
            end
        end
    end
    local percent = darkCount * 100 / (size * size)
    return score + floor(abs(percent - 50) / 5) * 10
end

-- ---------------------------------------------------------------------------

-- Plus petite version (jusqu'à [maxVersion]) qui contient les segments.
function QR.Version(segments, level, maxVersion)
    for version = 1, math.min(maxVersion or QR.MAX_VERSION, QR.MAX_VERSION) do
        if #SegmentBits(segments, version) <= DataCodewords(version, level) * 8 then
            return version
        end
    end
    return nil
end

-- QR code des segments { mode = "byte" ou "alphanumeric", text }, au niveau
-- "L" ou "M" (M d'office). Renvoie { size, version, mask, dark[y][x] }
-- (coordonnées depuis 0), ou nil si c'est trop long.
function QR.Encode(segments, level, maxVersion)
    level = level or "M"
    for _, segment in ipairs(segments) do
        if segment.mode == "alphanumeric" and not QR.IsAlphanumeric(segment.text) then
            error("QR : caractère hors du mode alphanumérique")
        end
    end
    local version = QR.Version(segments, level, maxVersion)
    if not version then
        return nil
    end
    local capacity = DataCodewords(version, level)
    local codewords = Interleave(Codewords(SegmentBits(segments, version), capacity), version, level)
    local best, bestScore
    for mask = 0, 7 do
        local m = NewMatrix(version)
        DrawFunctionPatterns(m, level)
        DrawCodewords(m, codewords)
        ApplyMask(m, mask)
        DrawFormat(m, level, mask)
        local score = Penalty(m)
        if not bestScore or score < bestScore then
            best, bestScore = m, score
            best.mask = mask
        end
    end
    best.fixed = nil
    return best
end

-- Codes de données d'un texte, avant correction (pour les tests).
function QR.DataCodewords(segments, version, level)
    return Codewords(SegmentBits(segments, version), DataCodewords(version, level))
end

-- Matrice en lignes de "#" (sombre) et "." (clair), pour les tests et l'app.
function QR.Rows(m)
    local rows = {}
    for y = 0, m.size - 1 do
        local row = {}
        for x = 0, m.size - 1 do
            row[x + 1] = m.dark[y][x] and "#" or "."
        end
        rows[y + 1] = table.concat(row)
    end
    return rows
end
