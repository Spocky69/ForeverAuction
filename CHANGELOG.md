# Forever Auction

## 1.3.0 (26 December 2026)

A /reload is enough after updating.

- One window at a time: Forever Auction keeps a single window with all its tabs, to the right of the game windows that are open (auction house, professions...) without covering them, even when they move, instead of one panel per game window. Its size and last tab are the same everywhere; its place is still kept per game window. After updating, it starts flush against each game window; dropped close to that spot, it snaps back to it.
- Click the window to bring it in front of the others.
- Auction house: clicking a reagent of a recipe, or an item of the List or Dungeon / Raid views, opens Blizzard's buy screen with the quantity you are missing (you have 6 and need 18: 12). Each further click adds the quantity needed once more (12, then 30). Nothing is bought until you click Buy. Items sold one by one, such as gear, are still searched.
- Professions: clicking a recipe always selects it, at once, in the game's professions window too when it is open (also next to the auction house), and shows its reagents; the arrow on the left folds it. If the game's filter or search hides that recipe, they are cleared. Clicking a recipe in the game's window shows it in the Professions tab.
- Item details (the game's tooltip) show only while you hold Shift over an item of the window, so that they no longer cover what is next to it.
- Item tooltip: an item bound to you keeps its auction house price, without the gain or loss, since it can no longer be sold.
- Professions, Cost with resale: recipes that earn gold come first, the biggest gain on top; then those that cost gold, now shown per skill point, the cheapest on top.
- Professions: shorter explanations of the four modes.

## 1.2.0 (23 December 2026)

Restart the game after updating: a /reload is not enough for this version (it adds files).

- Link with the Forever Auction app for Android (version 1.5.0 or later), both ways. The addon still works fully without it.
- From the app to the game: `/fah import` (or the import icon of the List view) guides you in three steps. Type the app's code in the game, copy the address it gives into your browser, then come back and paste. The app's shopping list, followed items and alerts join the addon's list. Replace redoes the whole list of the characters received; Merge keeps everything and updates it.
- From the game to the app: the phone icon of the List view (or `/fah app`) shows a QR code of your character and their shopping list. The app reads it with the phone's camera: it adds the character if needed, then replaces or completes their list. The code stays on your screen: nothing goes over the network.
- Professions: four named modes. Cost per point (reagents divided by the chance of a skill point), Cost with resale (reagents minus the auction house sale of one craft, cut deducted), Profit when buying the reagents, and Profit with the reagents you already have. Each column has a title.
- Professions: a profession you have never opened gets an "Open" button, away from the professions window too (auction house, minimap). The game only gives a profession's recipes while its window is open.

## 1.1.0 (21 December 2026)

Restart the game after updating: a /reload is not enough for this version (it adds a file).

- Options page in the game's options (Esc > Options > AddOns > Forever Auction, or `/fah options`).
- Options: show or hide the Forever Auction line in item tooltips, and choose what it shows (number listed, scan date, change over 7 days, gain or loss when selling), with a live preview.
- Option: an automatic full scan each time you open the auction house, at most one every 15 minutes (the game's limit). A scan started by another addon, such as Auctionator, counts too.
- The item tooltip gets a single line: price of the hovered stack (x20) and how old it is, change against the usual price of the last 7 days, gain or loss of selling at the auction house (cut deducted) rather than to a merchant, and list, follow and alert icons. Bags that merge stacks into one icon (EllesmereUI) get the count shown on the icon.
- Gear: at the auction house, clicking an item to buy searches it.
- Professions: after switching the game language, a profession no longer shows twice in the menu, and recipe names follow the game language.
- Prices for the Europe and Americas regions from the hourly scans of 21 December 2026.

## 1.0.0 (20 December 2026)

First public release, for World of Warcraft Forever.

- Auction house prices in every item tooltip: current price, change over 24 hours, usual price of the last 7 days, and a hint to buy or to sell.
- A side panel next to the auction house, character, professions, group finder and world map windows; the minimap button opens it anywhere.
- One shopping list for all your characters, grouped by goal, minus what they already own (bags, bank, mail, purchases on the way).
- Gear: the best gear on sale for your class, level and specialization, on a paper doll with your character in 3D, with profiles and a gold budget.
- Professions: cheapest leveling, profit and sale views, recipes noted for use at the auction house, and switching professions from the panel.
- Dungeons and raids: potions, food, drinks, bandages, elixirs or scrolls and a well-fed dish for your specialization.
- Trends and selling help: good moments to buy and to sell, and what you get after the auction cut when you post an item.
- Prices for the Europe and Americas regions, from the hourly scans of 20 December 2026; your own searches and scans keep them current.
- English, French, German, Spanish, Portuguese and Italian.
