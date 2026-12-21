-- Forever Auction : langue des textes.
--
-- Comme tr() dans l'app, chaque texte est écrit là où il sert, dans l'ordre
-- français, anglais, allemand, espagnol, portugais, italien. L'anglais sert
-- quand une traduction manque et pour les autres langues du jeu. Ton : « Sie »
-- en allemand, tutoiement en espagnol et en italien, « você » en portugais.
local _, ns = ...

local LANGUAGES = {
    frFR = 1,
    enUS = 2, enGB = 2,
    deDE = 3,
    esES = 4, esMX = 4,
    ptBR = 5, ptPT = 5,
    itIT = 6,
}

ns.languageIndex = LANGUAGES[GetLocale()] or 2

function ns.T(fr, en, de, es, pt, it)
    local text = (select(ns.languageIndex, fr, en, de, es, pt, it))
    if text == nil then
        return en
    end
    return text
end
