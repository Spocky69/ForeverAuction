-- Forever Auction : la recherche de groupe et la carte du monde. Elles
-- n'ouvrent pas la fenêtre de l'addon d'office : l'oreille, à gauche de leur
-- croix, l'ouvre sur l'onglet Donjon / Raid (le choix est gardé par fenêtre).
--
-- Le client de Forever n'a pas de guide des donjons : la recherche de
-- groupe (LFGParentFrame) et la carte (WorldMapFrame) sont là où l'on pense
-- à son prochain donjon. Ces fenêtres peuvent être chargées après la
-- connexion (interfaces chargées à la demande) : on s'y accroche dès qu'elles
-- existent, sans rien y modifier.
local _, ns = ...

local WINDOWS = {
    { host = "groupfinder", frame = "LFGParentFrame" },
    { host = "worldmap", frame = "WorldMapFrame", apart = true },
}

local hooked = {}

for _, window in ipairs(WINDOWS) do
    window.dock = ns.Dock.Create(window.host, {
        frame = function() return _G[window.frame] end,
        home = "prep",
        shown = false,
        apart = window.apart,
    })
end

-- S'accroche aux fenêtres qui existent déjà.
local function Hook()
    for _, window in ipairs(WINDOWS) do
        local frame = _G[window.frame]
        if frame and not hooked[window.host] and frame.HookScript then
            hooked[window.host] = true
            frame:HookScript("OnShow", function() window.dock:Attach() end)
            frame:HookScript("OnHide", function() window.dock:Detach() end)
            if frame:IsShown() then
                window.dock:Attach()
            end
        end
    end
end

ns.On("PLAYER_LOGIN", Hook)
-- Une interface chargée à la demande (recherche de groupe, carte) arrive.
ns.On("ADDON_LOADED", Hook)
