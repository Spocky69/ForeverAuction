-- Forever Auction : le volet à côté de la fenêtre du personnage, avec les
-- vues Équipement et Liste. Fermé d'office : l'oreille, à gauche de la croix
-- de la fenêtre, l'ouvre (le choix est gardé).
--
-- Seul fichier qui touche à CharacterFrame : il s'y accroche à l'ouverture et
-- à la fermeture, sans rien y modifier. La fenêtre de Forever change de
-- largeur (volet des caractéristiques replié ou non) : le volet, ancré à son
-- bord, la suit.
local _, ns = ...

local function Frame()
    return _G.CharacterFrame
end

local dock = ns.Dock.Create("character", {
    frame = Frame,
    views = { "gear", "list" },
    shown = false,
})

ns.On("PLAYER_LOGIN", function()
    local frame = Frame()
    if not frame then
        return
    end
    frame:HookScript("OnShow", function() dock:Attach() end)
    frame:HookScript("OnHide", function() dock:Detach() end)
    if frame:IsShown() then
        dock:Attach()
    end
end)
