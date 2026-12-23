-- Forever Auction : ce que possède chaque personnage (sacs, banque, courrier),
-- pour le reste à acheter de la liste de courses.
--
-- Les sacs sont relus à chaque changement, la banque et le courrier quand ils
-- sont ouverts. À l'hôtel des ventes moderne, un achat arrive par courrier :
-- il compte comme possédé dès qu'il est fait, jusqu'à la prochaine lecture du
-- courrier qui le contient.
local _, ns = ...

local LAST_BAG = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
local ATTACHMENTS = ATTACHMENTS_MAX_RECEIVE or 16

local bankOpen = false
local pendingCommodity  -- { item, quantity } d'un achat de marchandise en cours de confirmation
local auctions = {}     -- [annonce] = { item, quantity }, vues dans les recherches d'objets

local function Bags()
    local bags = {}
    for bag = 0, LAST_BAG do
        bags[#bags + 1] = bag
    end
    return bags
end

-- Sacs de la banque : onglets de banque du client moderne, sinon banque et
-- sacs de banque classiques.
local function BankBags()
    local bags = {}
    local index = Enum and Enum.BagIndex
    if index and index.CharacterBankTab_1 then
        for bag = index.CharacterBankTab_1, index.CharacterBankTab_9 or index.CharacterBankTab_1 do
            bags[#bags + 1] = bag
        end
    else
        bags[1] = BANK_CONTAINER or -1
        local first = (NUM_BAG_SLOTS or 4) + 1
        for bag = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do
            bags[#bags + 1] = bag
        end
    end
    return bags
end

local function Read(bags)
    local items = {}
    for _, bag in ipairs(bags) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                items[info.itemID] = (items[info.itemID] or 0) + (info.stackCount or 1)
            end
        end
    end
    return items
end

-- Fiche du personnage connecté, créée au besoin.
local function Me()
    ForeverAuctionDB = ForeverAuctionDB or {}
    ForeverAuctionDB.characters = ForeverAuctionDB.characters or {}
    local key = tostring(GetCurrentRegion and GetCurrentRegion() or 0) .. "/" .. (UnitGUID("player") or "?")
    local me = ForeverAuctionDB.characters[key]
    if not me then
        me = { bags = {}, bank = {}, mail = {}, bought = {} }
        ForeverAuctionDB.characters[key] = me
    end
    -- Sous Forever, le nom de famille vient après le prénom (à la place du
    -- royaume) : l'app en a besoin pour ajouter le personnage (QR, AppLink.lua).
    local name, surname = (UnitNameUnmodified or UnitName)("player")
    me.name, me.region = name, GetCurrentRegion and GetCurrentRegion() or 0
    if type(surname) == "string" and surname ~= "" then
        me.surname = surname
    end
    return me
end

ns.MyCharacter = Me

local function Changed()
    ns.Emit("INVENTORY_CHANGED")
end

local function ReadBags()
    Me().bags = Read(Bags())
    if bankOpen then
        Me().bank = Read(BankBags())
    end
    Changed()
end

local function Bought(item, quantity)
    if not (item and quantity and quantity > 0) then
        return
    end
    local me = Me()
    me.bought[item] = (me.bought[item] or 0) + quantity
    Changed()
end

-- Combien en a le personnage [name] (nil : celui connecté), et combien ses
-- autres personnages de la même région.
function ns.Owned(name, item)
    local region = GetCurrentRegion and GetCurrentRegion() or 0
    name = name or UnitName("player")
    local own, others = 0, 0
    for _, character in pairs(ForeverAuctionDB and ForeverAuctionDB.characters or {}) do
        if character.region == region then
            local count = (character.bags[item] or 0) + (character.bank[item] or 0)
                + (character.mail[item] or 0) + (character.bought[item] or 0)
            if character.name == name then
                own = own + count
            else
                others = others + count
            end
        end
    end
    return own, others
end

-- Ce qui est dans les sacs du personnage connecté (pour les bons moments de vente).
function ns.InBags()
    return Me().bags
end

ns.On("PLAYER_LOGIN", function()
    ReadBags()
    if C_AuctionHouse and C_AuctionHouse.ConfirmCommoditiesPurchase then
        hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", function(item, quantity)
            pendingCommodity = { item = item, quantity = quantity }
        end)
    end
end)

ns.On("BAG_UPDATE_DELAYED", ReadBags)

ns.On("BANKFRAME_OPENED", function()
    bankOpen = true
    ReadBags()
end)

ns.On("BANKFRAME_CLOSED", function()
    bankOpen = false
end)

ns.On("PLAYERBANKSLOTS_CHANGED", function()
    if bankOpen then
        ReadBags()
    end
end)

-- Le courrier lu contient les achats arrivés : ils ne sont plus « en route ».
ns.On("MAIL_INBOX_UPDATE", function()
    local mail = {}
    for index = 1, GetInboxNumItems() do
        for attachment = 1, ATTACHMENTS do
            local _, item, _, count = GetInboxItem(index, attachment)
            if item then
                mail[item] = (mail[item] or 0) + (count or 1)
            end
        end
    end
    local me = Me()
    me.mail, me.bought = mail, {}
    Changed()
end)

ns.On("COMMODITY_PURCHASE_SUCCEEDED", function()
    if pendingCommodity then
        Bought(pendingCommodity.item, pendingCommodity.quantity)
        pendingCommodity = nil
    end
end)

ns.On("COMMODITY_PURCHASE_FAILED", function()
    pendingCommodity = nil
end)

ns.On("ITEM_SEARCH_RESULTS_UPDATED", function(itemKey)
    local item = itemKey and itemKey.itemID
    for i = 1, item and C_AuctionHouse.GetNumItemSearchResults(itemKey) or 0 do
        local result = C_AuctionHouse.GetItemSearchResultInfo(itemKey, i)
        if result and result.auctionID then
            auctions[result.auctionID] = { item = item, quantity = result.quantity or 1 }
        end
    end
end)

ns.On("AUCTION_HOUSE_PURCHASE_COMPLETED", function(auctionID)
    local auction = auctions[auctionID]
    if auction then
        Bought(auction.item, auction.quantity)
    end
end)
