-- Forever Auction : place des icônes dans ui/Icons.tga (gauche, droite,
-- haut, bas). Généré par tool/addon_icons.py : ne pas modifier à la main.
-- Les icônes sont celles de l'app (police Material Icons, licence Apache 2.0
-- dans Icons-LICENSE.txt), blanches : Kit.SetIcon les teinte.
local _, ns = ...

ns.ICON_FILE = "Interface\\AddOns\\ForeverAuction\\ui\\Icons"
ns.ICONS = {
    star = { 0, 0.125, 0, 0.25 }, -- star
    star_off = { 0.125, 0.25, 0, 0.25 }, -- star_border
    bell = { 0.25, 0.375, 0, 0.25 }, -- notifications_none
    trash = { 0.375, 0.5, 0, 0.25 }, -- delete_outline
    add = { 0.5, 0.625, 0, 0.25 }, -- add_shopping_cart
    list = { 0.625, 0.75, 0, 0.25 }, -- shopping_cart_outlined
    gear = { 0.75, 0.875, 0, 0.25 }, -- shield_outlined
    craft = { 0.875, 1, 0, 0.25 }, -- science_outlined
    dungeon = { 0, 0.125, 0.25, 0.5 }, -- castle_outlined
    raid = { 0.125, 0.25, 0.25, 0.5 }, -- groups_outlined
    other = { 0.25, 0.375, 0.25, 0.5 }, -- inventory_2_outlined
    trends = { 0.375, 0.5, 0.25, 0.5 }, -- trending_up
    sell = { 0.5, 0.625, 0.25, 0.5 }, -- sell_outlined
    import = { 0.625, 0.75, 0.25, 0.5 }, -- content_paste
    scan = { 0.75, 0.875, 0.25, 0.5 }, -- sync
    lock = { 0.875, 1, 0.25, 0.5 }, -- lock_outline
    check = { 0, 0.125, 0.5, 0.75 }, -- check
    side = { 0.125, 0.25, 0.5, 0.75 }, -- swap_horiz
    up = { 0.25, 0.375, 0.5, 0.75 }, -- arrow_upward
    plus = { 0.375, 0.5, 0.5, 0.75 }, -- add
    back = { 0.5, 0.625, 0.5, 0.75 }, -- arrow_back
    drop = { 0.625, 0.75, 0.5, 0.75 }, -- expand_more
    save = { 0.75, 0.875, 0.5, 0.75 }, -- save_outlined
    budget = { 0.875, 1, 0.5, 0.75 }, -- savings_outlined
    radio_on = { 0, 0.125, 0.75, 1 }, -- radio_button_checked
    radio_off = { 0.125, 0.25, 0.75, 1 }, -- radio_button_unchecked
    box_on = { 0.25, 0.375, 0.75, 1 }, -- check_box
    box_off = { 0.375, 0.5, 0.75, 1 }, -- check_box_outline_blank
    search = { 0.5, 0.625, 0.75, 1 }, -- search
    minus = { 0.625, 0.75, 0.75, 1 }, -- remove
    phone = { 0.75, 0.875, 0.75, 1 }, -- send_to_mobile_outlined
}
