-- Forever Auction : la fenêtre du personnage. Elle n'ouvre pas celle de
-- l'addon d'office : l'oreille, à gauche de sa croix, l'ouvre sur l'onglet
-- Équipement (le choix est gardé).
--
-- Seul fichier qui touche à CharacterFrame : il s'y accroche à l'ouverture et
-- à la fermeture, sans rien y modifier. La fenêtre de Forever change de
-- largeur (volet des caractéristiques replié ou non) : celle de l'addon,
-- ancrée à son bord, la suit.
local _, ns = ...

local function Frame()
    return _G.CharacterFrame
end

local host = ns.Dock.Create("character", {
    frame = Frame,
    home = "gear",
    shown = false,
})

ns.On("PLAYER_LOGIN", function()
    local frame = Frame()
    if not frame then
        return
    end
    frame:HookScript("OnShow", function() host:Attach() end)
    frame:HookScript("OnHide", function() host:Detach() end)
    if frame:IsShown() then
        host:Attach()
    end
end)
