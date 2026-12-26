# Captures CurseForge

Chaque image porte sa phrase d'accroche, dans la langue du jeu de sa capture : `fr/` (jeu en français, captures du 21 décembre 2026) ; `en/` à faire avec le jeu en anglais (demandé le 21 décembre 2026 : pas de phrase anglaise sur une interface française). À envoyer dans la galerie du projet, dans l'ordre des numéros ; les champs « Title » et « Description » reprennent la phrase (en anglais, la langue commune de la page).

Refaire les images : `python -I tool/curseforge_shots.py` (les captures sources, leurs cadres et les phrases des deux langues y sont ; une langue sans capture est sautée) ; une capture seule : `python -I tool/curseforge_shot.py ENTREE SORTIE --auto --title … --text …` (voir l'en-tête du script).

| Image | Title | Description |
|---|---|---|
| 01-tooltip | Know what your stack is worth | Auction price of the stack, age of the scan, 7-day trend and your gain over the merchant, in one line. |
| 09-auction-house | Search it in one click | Click an item in the panel and the auction house searches it; you buy it in Blizzard's own window. |
| 02-list | One shopping list for all your characters | Gear, recipes, dungeons and raids, minus what your characters already own. |
| 03-gear | The best gear you can buy | On your character in 3D, for your class, level and specialization, with what it changes and what it costs. |
| 04-leveling | Level your profession for less | The cheapest recipe per skill point, at current auction house prices. |
| 05-profit | Craft what pays | What each craft earns at the auction house, cut deducted. |
| 08-sale | Sell what you craft | What the crafted item brings at the auction house, minus the reagents you still need to buy. |
| 06-dungeon | Ready for the dungeon | Potions, food, bandages and the best elixir for your specialization, with what is left to buy. |
| 07-options | Your tooltip, your way | Choose what the line shows, with a live preview, and turn on the automatic full scan. |

À refaire pour la 1.3.0 : 09-auction-house (un clic ouvre maintenant l'écran d'achat avec la quantité qui manque ; l'image et sa phrase montrent la recherche). Proposition : « Buy exactly what you are missing » / « Achetez juste ce qui vous manque », description « Click an item: Blizzard's buy screen opens with the quantity you still need. ». Le tableau garde le titre actuel tant que l'image n'est pas refaite.

En français (`fr/`) : Sachez ce que vaut votre pile · Une seule liste de courses pour tous vos personnages · Le meilleur équipement à acheter · Cherchez-le en un clic · Montez votre métier pour moins cher · Fabriquez ce qui rapporte · Vendez ce que vous fabriquez · Prêt pour le donjon · L'infobulle à votre goût.

Ordre de la galerie : celui du tableau (09-auction-house juste après l'infobulle, 08-sale après 05-profit). 09-auction-house ne garde que la fenêtre de l'hôtel et le volet (`--keep`) : les noms des autres joueurs, la barre du personnage et le chat de la capture n'y sont pas. Non faites : la vue Tendances, l'aide à la vente.
