-- Forever Auction : prix en direct, avec l'app Windows (facultative).
--
-- L'app écrit les derniers prix du serveur dans huit petits addons identiques,
-- ForeverAuction_Live1 à 8. Le jeu ne charge un addon qu'une fois par session :
-- en charger un nouveau est la seule façon de lire ces prix sans /reload. Le
-- premier sert à la connexion, puis un par relevé du serveur, un par heure.
-- Sans l'app, aucun n'existe et rien d'autre ne change.
local _, ns = ...

-- Même nombre que LiveAddons.Slots dans l'app Windows.
local LIVE_SLOTS = 8
-- Le serveur relève les prix à la demie de chaque heure et l'app les écrit dans
-- les minutes qui suivent : ils sont là 40 minutes après l'heure.
local WRITTEN_AT, HOUR = 40 * 60, 3600
local CHECK_EVERY = 5 * 60

local slot = 0      -- dernier addon chargé
local loadedAt = 0  -- quand

-- Charge l'addon suivant ; vrai si ses prix sont plus récents que ceux du jeu.
local function LoadNext()
    local loadAddOn = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
    ns.live = nil
    if not loadAddOn("ForeverAuction_Live" .. (slot + 1)) then
        return false
    end
    slot, loadedAt = slot + 1, time()
    local live, data = ns.live, ns.PriceData()
    ns.live = nil
    if type(live) ~= "table" or type(live.houses) ~= "table" or live.format ~= data.format
        or live.regionId ~= data.regionId then
        return false
    end
    return ns.UseHouses(live.houses)
end

-- L'app a-t-elle pu écrire de nouveaux prix depuis le dernier chargement ?
local function Due(now)
    return loadedAt < math.floor((now - WRITTEN_AT) / HOUR) * HOUR + WRITTEN_AT
end

local function Check()
    if Due(time()) and not (InCombatLockdown and InCombatLockdown()) then
        LoadNext()
    end
    if slot < LIVE_SLOTS then
        C_Timer.After(CHECK_EVERY, Check)
    end
end

-- À la connexion, une fois les prix de l'addon chargés.
function ns.StartLive()
    LoadNext()
    if slot > 0 then
        C_Timer.After(CHECK_EVERY, Check)
    end
end
