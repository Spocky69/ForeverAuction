# Forever Auction : page CurseForge

Fichiers à copier-coller, dans `addon/curseforge/` : `description.md` (champ « Description », éditeur réglé sur Markdown, tout le fichier : anglais, français, allemand, espagnol, portugais, italien), `summary.txt` (champ « Summary »), `logo.png` (image du projet) ; le texte de version est `addon/CHANGELOG.md`. Pas de publicité dans l'addon lui-même (règle 4 de la politique des addons de Blizzard). Le lien avec l'application est coupé pour la première sortie (`ns.APP_LINK = false` dans Core.lua, décidé le 20 décembre 2026) : la page n'en parle pas ; ses paragraphes, à remettre avec lui dans `description.md`, sont en fin de ce fichier. Captures à joindre : volet de l'hôtel des ventes (Liste), poupée d'équipement, vue Métiers, vue Donjon / Raid, infobulle ; celles qui sont prêtes, leurs titres et légendes sont dans `addon/curseforge/screenshots/` (`captions.md`).

## Fiche du projet (à la création)

- **Nom** : Forever Auction
- **Résumé** : le champ « Summary » n'en prend qu'un, l'anglais (`summary.txt`) ; les autres servent ailleurs (réseaux, messages).
  - English : Auction house prices in tooltips, one shopping list, best gear, profession leveling and dungeon and raid prep for WoW Forever.
  - Français : Prix de l'hôtel des ventes dans les infobulles, une liste de courses, le meilleur équipement, les métiers, les donjons et les raids pour WoW Forever.
  - Deutsch : Auktionshauspreise im Tooltip, eine Einkaufsliste, die beste Ausrüstung, Berufe sowie Dungeon- und Schlachtzugsvorbereitung für WoW Forever.
  - Español : Precios de la casa de subastas en las descripciones, una lista de compras, el mejor equipo, profesiones, mazmorras y bandas para WoW Forever.
  - Português : Preços da casa de leilões nas descrições, uma lista de compras, o melhor equipamento, profissões, masmorras e raides para WoW Forever.
  - Italiano : Prezzi della casa d'aste nelle descrizioni, una lista della spesa, il miglior equipaggiamento, professioni, spedizioni e incursioni per WoW Forever.
- **Catégories** : Auction & Economy (principale), Professions, Tooltip.
- **Version du jeu** : saveur « Forever », version **1.60.1** (celle du client, comme WhatsTraining le 18 décembre 2026) ; `dart run tool/addon_publish.dart --versions 1.60` la retrouve avec le jeton.
- **Image du projet** : `addon/curseforge/logo.png` (400 × 400, l'icône de l'addon tirée de `assets/icon/icon_full.png`).
- **Licence** : à choisir (« All Rights Reserved » garde tous les droits ; une licence libre comme MIT laisse les autres reprendre le code). Les icônes Material de `ui/Icons.tga` sont sous Apache 2.0, licence jointe (`ui/Icons-LICENSE.txt`) : compatible avec l'une ou l'autre.
- **Texte de version** : `addon/CHANGELOG.md` (option `--changelog`).

---

## À remettre quand le lien avec l'app revient (pas à coller pour l'instant)

Anglais, avant « Commands », et dans « Commands » après `/fah` : `/fah import` import a list from the app.

### Optional: the Forever Auction app
The free **Forever Auction** app for Android plans the same lists on your phone and sends them to the game with a short code typed on foreverauction.web.app/addon. The addon works fully without it. [Forever Auction on Google Play](https://play.google.com/store/apps/details?id=com.spocky69.foreverauction)

Français, avant « Commandes », et dans « Commandes » après `/fah` : `/fah import` importer une liste de l'app.

### En plus : l'application Forever Auction
L'application gratuite **Forever Auction** pour Android prépare les mêmes listes sur votre téléphone et les envoie au jeu avec un code court, tapé sur foreverauction.web.app/addon. L'addon marche entièrement sans elle. [Forever Auction sur Google Play](https://play.google.com/store/apps/details?id=com.spocky69.foreverauction)
