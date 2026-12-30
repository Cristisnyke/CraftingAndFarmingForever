-- Crafting and Farming Forever :: Data
-- Everything read from the client and other add-ons: item data, prices, stock and learned recipes.

local ADDON, ns = ...
ns.stamps.Data = "7e66edf209d7"

---------------------------------------------------------------------------
-- Item data
---------------------------------------------------------------------------
-- Item data loads asynchronously. Nothing shows or uses a name until the client has it; the views refresh when
-- it arrives, so an item is never displayed as a placeholder or sent to Auctionator without a name.

local Items = {}
ns.Items = Items
local requested = {}
local failed = {}

-- Asks again after a few seconds in case an answer never came, the next time the item is looked at.
local function Request(itemID)
	if failed[itemID] then return end
	local now = GetTime()
	if requested[itemID] and now - requested[itemID] < 5 then return end
	requested[itemID] = now
	C_Item.RequestLoadItemDataByID(itemID)
end

-- Forgets pending and failed requests, so every item still missing gets asked for again.
function Items.Retry()
	wipe(requested)
	wipe(failed)
end

-- True when the client answered that the item does not exist, so its name will never arrive.
function Items.IsMissing(itemID)
	return failed[itemID] == true
end

function Items.Name(itemID)
	local name = C_Item.GetItemNameByID(itemID)
	if name and name ~= "" then return name end
	Request(itemID)
	return nil
end

-- The name after its "Kind: " prefix ("Waylaid Crate: Journeyman Ore" -> "Journeyman Ore"), the whole name without one.
function Items.ShortName(itemID)
	local name = Items.Name(itemID)
	return name and (name:match(":%s*(.+)$") or name) or nil
end

function Items.Icon(itemID)
	return C_Item.GetItemIconByID(itemID) or 134400 -- question mark icon only if the client has no icon at all
end

-- Returns true/false, or nil while the item data is loading.
function Items.CanSellOnAH(itemID)
	local name, _, _, _, _, _, _, _, _, _, _, _, _, bindType = C_Item.GetItemInfo(itemID)
	if not name then
		Request(itemID)
		return nil
	end
	-- 1 = bind on pickup, 4 = quest item.
	return bindType ~= 1 and bindType ~= 4
end

-- How many fit in one bag slot, or nil while the item data is loading.
function Items.StackSize(itemID)
	local name, _, _, _, _, _, _, stackCount = C_Item.GetItemInfo(itemID)
	if not name then
		Request(itemID)
		return nil
	end
	return stackCount or 1
end

-- Returns true/false, or nil while the item data is loading.
function Items.IsStackable(itemID)
	local size = Items.StackSize(itemID)
	if size == nil then return nil end
	return size > 1
end

-- True when the reagent bag takes it (a crafting reagent).
function Items.IsReagent(itemID)
	return select(17, C_Item.GetItemInfo(itemID)) == true
end

-- Daggers are bought two at a time: a rogue wants one for each hand. Not those for one hand only.
local DAGGER_CLASS, DAGGER_SUBCLASS = 2, 15
-- Weapons and armour: listed per item level at the auction house, so searched differently from other items.
function Items.IsEquipment(itemID)
	local classID = select(6, C_Item.GetItemInfoInstant(itemID))
	return classID == Enum.ItemClass.Weapon or classID == Enum.ItemClass.Armor
end

-- Auction house searches. Commodities and items are searched and sorted differently, and the server refuses a sort
-- meant for the other kind. Equipment is listed per item level, so it needs the sell search and a key with no level
-- to find them all. Returns the key to search with and whether it's equipment.
local AH_SORT = { price = 0, buyout = 4 } -- the game's auction sort orders
function Items.SearchKey(itemID, commodity)
	local equipment = not commodity and Items.IsEquipment(itemID)
	local key = equipment and { itemID = itemID, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }
		or C_AuctionHouse.MakeItemKey(itemID)
	return key, equipment
end

-- Sends Items.SearchKey's search: commodities cheapest unit price first, other items cheapest buyout first.
function Items.SendSearch(itemKey, commodity, equipment)
	local sorts = { { sortOrder = commodity and AH_SORT.price or AH_SORT.buyout, reverseSort = false } }
	if equipment then
		C_AuctionHouse.SendSellSearchQuery(itemKey, sorts, true)
	else
		C_AuctionHouse.SendSearchQuery(itemKey, sorts, true)
	end
end

function Items.SoldInPairs(itemID)
	if not C_Item.GetItemInfoInstant then return false end
	local _, _, _, equipLoc, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
	return classID == DAGGER_CLASS and subclassID == DAGGER_SUBCLASS and equipLoc == "INVTYPE_WEAPON"
end

-- What a vendor pays for one, or nil while the item data is loading.
function Items.SellPrice(itemID)
	return (select(11, C_Item.GetItemInfo(itemID)))
end

function Items.Quality(itemID)
	local _, _, quality = C_Item.GetItemInfo(itemID)
	return quality
end

ns.On("GET_ITEM_INFO_RECEIVED", function(itemID, success)
	if not itemID or not requested[itemID] then return end
	-- An answer that still leaves no name (seen on Forever's own items, #52) changes nothing: the request stays
	-- noted, so it's asked again only after a few seconds, and nothing is recalculated. Clearing it made every
	-- recalculation ask again, and every answer recalculate, about every second for good.
	local name = success and C_Item.GetItemNameByID(itemID)
	if success and not (name and name ~= "") then return end
	requested[itemID] = nil
	if success == false or success == nil then failed[itemID] = true end
	ns.Debounce("itemdata", 0.3, function()
		ns.InvalidateProfit()
		ns.RequestPlan()
		-- Panes the plan doesn't redraw also show names, and would keep "Loading..." until something else changed.
		ns.UI.Refresh("sales")
		ns.UI.Refresh("writs")
		ns.UI.Refresh("crates")
		ns.UI.Refresh("posting")
	end)
end)

---------------------------------------------------------------------------
-- Prices
---------------------------------------------------------------------------

local Prices = {}
ns.Prices = Prices

-- Well-known unlimited vendor reagents, so they count as vendor items before the first merchant visit. Learned
-- merchant prices from Auctionator take priority. Values are what Forever's merchants charged the author in game.
local VENDOR_SEED = {
	[2320] = 10, [2321] = 100, [4291] = 500, [8343] = 2000, [14341] = 5000,
	[2324] = 25, [2604] = 50, [6260] = 50, [2605] = 100, [4340] = 350, [6261] = 1000, [4341] = 500, [4342] = 2500,
	[2880] = 100, [3466] = 2000, [3857] = 500,
	[3371] = 4, [3372] = 40,
	[6217] = 124,
	[2678] = 2, [2692] = 40, [3713] = 160, [159] = 5, [1179] = 25,
	[4289] = 50, [4470] = 38, [1086263] = 9815,
}

-- Usual prices: the lowest price seen each day goes in db.priceDays. A price that changed was seen today; one read
-- unchanged is placed on the day Auctionator last saw it (asked once per item per scan, as reads are frequent).
local placed = {}

local function NoteDay(itemID, day, price)
	local days = ns.db.priceDays[itemID]
	if not days then
		days = {}
		ns.db.priceDays[itemID] = days
	end
	if not days[day] or price < days[day] then days[day] = price end
end

local function RecordDay(itemID, price, changed)
	local today = ns.Today()
	if changed then
		placed[itemID] = today
		NoteDay(itemID, today, price)
	elseif placed[itemID] ~= today then
		placed[itemID] = today
		local age = Auctionator.API.v1.GetAuctionAgeByItemID(ADDON, itemID)
		if age and age >= 0 and age < ns.Planner.NORMAL.DAYS then NoteDay(itemID, today - age, price) end
	end
end

-- The item's usual price (median of its daily lows), nil until enough days are seen or with the option off.
-- What the player's own recent sales fetched raises it: a price that keeps selling is no spike.
function Prices.Normal(itemID)
	if not ns.Option("normalPrice") then return nil end
	local today = ns.Today()
	local normal = ns.Planner.NormalPrice(ns.db.priceDays[itemID], today)
	local item = normal and ns.Sales and ns.Sales.Item(Items.Name(itemID))
	local sold = item and ns.Planner.SoldPrice(item.days, today, ns.AHCut())
	if sold and sold > normal then return sold end
	return normal
end

-- The current price as a share of the usual one (1.5 = 150%), nil when either is unknown.
function Prices.OfNormal(itemID)
	local normal = Prices.Normal(itemID)
	local price = normal and Auctionator.API.v1.GetAuctionPriceByItemID(ADDON, itemID)
	return price and normal > 0 and price / normal or nil
end

-- Auctionator's price, noting any change since we last looked. Everything that costs or sells goes through here, so
-- this sees every item that matters, whichever scan updated it.
function Prices.AH(itemID)
	local price = Auctionator.API.v1.GetAuctionPriceByItemID(ADDON, itemID)
	if not price then return nil end
	local record = ns.db.prices[itemID]
	RecordDay(itemID, price, record and record.cur ~= price)
	if not record then
		ns.db.prices[itemID] = { cur = price }
	elseif record.cur ~= price then
		-- Within one scan the old price stays the one from before that scan.
		if record.round ~= ns.db.priceRound then
			record.old = record.cur
			record.round = ns.db.priceRound
		end
		record.cur = price
	end
	return price
end

-- The price before the latest scan, and now. Nil when the latest scan didn't change it.
function Prices.Change(itemID)
	local record = ns.db.prices[itemID]
	if not record or record.round ~= ns.db.priceRound or not record.old or record.old == record.cur then return nil end
	return record.old, record.cur
end

-- Starts a new comparison: colours from the previous scan clear, and this scan's changes get coloured.
function Prices.NewRound()
	ns.db.priceRound = ns.db.priceRound + 1
	-- A new scan may see unchanged prices again today.
	wipe(placed)
	if ns.UI then ns.UI.RefreshAll() end
end

-- What a merchant charges this character for one unit, and the Bartering in that price (Vendor.lua, at a merchant).
function Prices.NoteVendor(itemID, unit)
	ns.db.vendorSeen[itemID] = { p = unit, d = (ns.Legacy.VendorDiscount()) }
end

-- Merchant prices Auctionator learned are what the merchant charged, Bartering already taken off. It keeps one price
-- for all characters, so one learned by a character with another Bartering rank is turned into this one's price. A
-- learned price equal to the built-in full price had no Bartering in it; any other we didn't see stays as it is.
-- The seed prices are full prices, so this character's Bartering comes off them here.
-- Also returns where the price is from, for /cff diag: "learned", "learned at N% off" (converted) or "built in".
function Prices.Vendor(itemID)
	local learned = Auctionator.API.v1.GetVendorPriceByItemID(ADDON, itemID)
	local seed = VENDOR_SEED[itemID]
	if learned then
		local seen = ns.db.vendorSeen[itemID]
		local mine = ns.Legacy.VendorDiscount()
		local theirs = seen and math.abs(seen.p - learned) < 0.01 and seen.d or learned == seed and 0 or mine
		if theirs == mine then return learned, "learned" end
		return learned / (1 - theirs) * (1 - mine), ("learned at %d%% off"):format(theirs * 100 + 0.5)
	end
	if not seed then return nil end
	return seed * (1 - ns.Legacy.VendorDiscount()), "built in"
end

-- What disenchanting one gives on average at auction house prices: Auctionator's estimate from the item's type, quality
-- and item level (binding isn't looked at). Nil when it can't be disenchanted, while the item is loading, or without
-- that call. False when it can be but Auctionator has no odds or no price for what it gives: it answers 0 then.
function Prices.Disenchant(itemID)
	local Price = Auctionator.API.v1.GetDisenchantPriceByItemID
	if not (Price and itemID and Items.Name(itemID)) then return nil end
	local value = Price(ADDON, itemID)
	if not value then return nil end
	return value > 0 and value or false
end

-- Days since the item was last seen on the AH, nil if unknown.
function Prices.ItemAgeDays(itemID)
	return Auctionator.API.v1.GetAuctionAgeByItemID(ADDON, itemID)
end

-- Seconds since the last Auctionator scan of any kind, nil if it never scanned.
function Prices.ScanAge()
	local state = Auctionator.SavedState
	if not state then return nil end
	local latest = math.max(state.TimeOfLastReplicateScan or 0, state.TimeOfLastBrowseScan or 0)
	if latest == 0 then return nil end
	return time() - latest
end

function Prices.IsStale()
	local age = Prices.ScanAge()
	return age == nil or age > ns.STALE_SECONDS
end

-- Starts whichever scan type Auctionator is set to use, as its own Scan button does. Needs the AH open.
function Prices.StartScan()
	local state = Auctionator.State
	if not (AuctionHouseFrame and AuctionHouseFrame:IsShown() and state) then
		ns.Say("chatWarnings", "Open the auction house to scan.")
		return
	end
	local frame
	if Auctionator.Config.Get(Auctionator.Config.Options.REPLICATE_SCAN) then
		frame = state.FullScanFrameRef
	else
		frame = state.IncrementalScanFrameRef
	end
	if frame then frame:InitiateScan() else ns.Say("chatWarnings", "Auctionator's scanner is not ready yet. Try again in a moment.") end
end

-- A scan of our whole list, or a full scan, starts a comparison. Searching one item, as happens while buying, doesn't,
-- or the colours would vanish just as they're needed.
local function WatchScans()
	local bus = Auctionator.EventBus
	local shoppingStart = Auctionator.Shopping.Tab.Events.SearchStart
	local shoppingEnd = Auctionator.Shopping.Tab.Events.SearchEnd
	-- Every price scan and search of our list also starts a plan check (ns.PlanCheck), ended when it finishes.
	local ends, ourSearch = {}, false
	local listener = {
		ReceiveEvent = function(_, eventName, terms)
			if ends[eventName] or (eventName == shoppingEnd and ourSearch) then
				ourSearch = false
				ns.PlanCheck.End()
			elseif eventName == shoppingEnd then
				return
			elseif eventName ~= shoppingStart then
				Prices.NewRound()
				ns.PlanCheck.Begin()
			elseif type(terms) == "table" and #terms > 0 then
				ourSearch = false
				local manager = Auctionator.Shopping.ListManager
				if not manager:GetIndexForName(ns.LIST_NAME) then return end
				local items = manager:GetByName(ns.LIST_NAME):GetAllItems()
				if #items ~= #terms then return end
				-- A one-item list's scan looks like a single search, so it must be our list's own item.
				if #terms == 1 and terms[1] ~= items[1] then return end
				Prices.NewRound()
				ourSearch = true
				ns.PlanCheck.Begin()
			end
		end,
	}
	local events = { shoppingStart }
	if shoppingEnd then table.insert(events, shoppingEnd) end
	for _, scan in ipairs({ Auctionator.FullScan, Auctionator.IncrementalScan }) do
		if scan and scan.Events then
			table.insert(events, scan.Events.ScanStart)
			for _, name in ipairs({ "ScanComplete", "ScanFailed" }) do
				if scan.Events[name] then
					ends[scan.Events[name]] = true
					table.insert(events, scan.Events[name])
				end
			end
		end
	end
	bus:Register(listener, events)
end

ns.On("PLAYER_LOGIN", WatchScans)

---------------------------------------------------------------------------
-- Stock
---------------------------------------------------------------------------

local Stock = {}
ns.Stock = Stock

-- Bags, bank and reagent bank of the logged-in character.
function Stock.Own(itemID)
	return C_Item.GetItemCount(itemID, true, false, true, false) or 0
end

-- The item in a bag slot (container ID), or nil.
local function BagSlotItem(bag)
	local toSlot = C_Container and C_Container.ContainerIDToInventoryID
	if not toSlot then return nil end
	local ok, slot = pcall(toSlot, bag)
	return ok and slot and GetInventoryItemID("player", slot) or nil
end

-- The bags in the bank's bag slots, as { [itemID] = count }: read while the bank is open and kept on the character's
-- record, since the slots can't be read away from the bank but GetItemCount still counts those bags.
local function BankBagIDs()
	local first = Enum and Enum.BagIndex and Enum.BagIndex.BankBag_1
		or (_G.NUM_TOTAL_EQUIPPED_BAG_SLOTS or _G.NUM_BAG_SLOTS or 4) + 1
	local list = {}
	for bag = first, first + (_G.NUM_BANKBAGSLOTS or 7) - 1 do list[#list + 1] = bag end
	return list
end

local function NoteBankBags()
	local char = ns.CharRecord()
	if not char then return end
	local bags = {}
	for _, bag in ipairs(BankBagIDs()) do
		local itemID = BagSlotItem(bag)
		if itemID then bags[itemID] = (bags[itemID] or 0) + 1 end
	end
	char.bankBags = bags
end
ns.On("BANKFRAME_OPENED", NoteBankBags)

-- Units of an item in the logged-in character's gear slots and as its equipped bags. Every slot is read once per
-- frame (GetTime() only moves on between frames): a plan asks for each material, several times over.
local equipped = { at = -1, items = {} }
local function Equipped(itemID)
	local now = GetTime()
	if equipped.at ~= now then
		local items = {}
		local function Add(worn) if worn then items[worn] = (items[worn] or 0) + 1 end end
		for slot = 1, _G.INVSLOT_LAST_EQUIPPED or 19 do Add(GetInventoryItemID("player", slot)) end
		for bag = 1, _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS or _G.NUM_BAG_SLOTS or 4 do Add(BagSlotItem(bag)) end
		equipped.at, equipped.items = now, items
	end
	return equipped.items[itemID] or 0
end

-- Units of an item used as bags in the bank's bag slots.
local bankBagsAt -- the frame they were last read in
local function BankBags(itemID)
	if ns.Bank and ns.Bank.IsOpen() and bankBagsAt ~= GetTime() then -- a bag swapped in or out while there
		bankBagsAt = GetTime()
		NoteBankBags()
	end
	local char = ns.db and ns.CharKey() and ns.db.chars[ns.CharKey()]
	return char and char.bankBags and char.bankBags[itemID] or 0
end

-- Units of an item the logged-in character wears: gear slots, the equipped bags and the bags in the bank's bag slots.
-- GetItemCount counts them as held, but they aren't stock to sell (#43) or to craft with (a worn chestpiece that's
-- also a material).
function Stock.Worn(itemID)
	return Equipped(itemID) + BankBags(itemID)
end

-- Stock.Own without what's worn: what the plan may use up.
function Stock.Loose(itemID)
	local own = Stock.Own(itemID)
	return own > 0 and math.max(0, own - Stock.Worn(itemID)) or 0
end

-- How many crafts of a recipe the bags have materials for without taking what's worn, and the worn material that
-- limits it; nil when nothing worn is one of its materials. The game's own craftable count can include worn gear.
function Stock.CraftsUnworn(recipe)
	local crafts, limit
	for _, reagent in ipairs(recipe and recipe.r or {}) do
		local need, loose, wornID = reagent[1], 0, nil
		for option = 2, #reagent do
			local itemID = reagent[option]
			local worn = Equipped(itemID)
			if worn > 0 then wornID = itemID end
			loose = loose + math.max(0, (C_Item.GetItemCount(itemID) or 0) - worn)
		end
		if wornID and need > 0 then
			local fits = math.floor(loose / need)
			if not crafts or fits < crafts then crafts, limit = fits, wornID end
		end
	end
	return crafts, limit
end

-- Stock.Own summed over a list of entries with an item `id` (writs, crates).
function Stock.OwnAll(entries)
	local held = 0
	for _, entry in ipairs(entries) do held = held + Stock.Own(entry.id) end
	return held
end

-- Why items can't be moved between containers right now (in combat, or something on the cursor), or nil when they can.
function Stock.MoveBlocked()
	if InCombatLockdown() then return "Not in combat." end
	if GetCursorInfo() then return "Put down what's on your cursor first." end
	return nil
end

-- The stack to take `left` units of an item from, in these containers: the biggest that's all used, else the smallest
-- one to split. skip(bag, slot, info) = true leaves a slot out (one already used, a bound item). { bag, slot, count }
-- or nil.
function Stock.TakeFrom(containers, itemID, left, skip)
	local whole, split
	for _, bag in ipairs(containers) do
		local ok, slots = pcall(C_Container.GetContainerNumSlots, bag)
		for slot = 1, ok and slots or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.itemID == itemID and not info.isLocked and not (skip and skip(bag, slot, info)) then
				local found = { bag = bag, slot = slot, count = info.stackCount or 1 }
				if found.count <= left then
					if not whole or found.count > whole.count then whole = found end
				elseif not split or found.count < split.count then
					split = found
				end
			end
		end
	end
	return whole or split
end

-- Puts `amount` units of Stock.TakeFrom's stack on the cursor: the whole stack, or split off it.
function Stock.PickUp(source, amount)
	if amount < source.count then
		C_Container.SplitContainerItem(source.bag, source.slot, amount)
	else
		C_Container.PickupContainerItem(source.bag, source.slot)
	end
end

-- The part of Stock.Loose that's in the bank or reagent bank rather than the bags.
function Stock.Bank(itemID)
	local bagsOnly = C_Item.GetItemCount(itemID, false, false, false, false) or 0
	local inBank = math.max(0, Stock.Own(itemID) - bagsOnly)
	return inBank > 0 and math.max(0, inBank - BankBags(itemID)) or 0
end

local function SyndicatorAPI()
	local api = _G.Syndicator and _G.Syndicator.API
	if type(api) ~= "table" or type(api.GetInventoryInfoByItemID) ~= "function"
		or type(api.GetCurrentCharacter) ~= "function" or type(api.IsReady) ~= "function" then
		return nil
	end
	local ok, ready = pcall(api.IsReady)
	if not (ok and ready) then return nil end
	-- Syndicator's own name for the character you're playing, kept on its record: the realm part can't be worked out
	-- reliably from the realm's name on Forever, so a left-out character is matched by this where it's known.
	-- Asked once a session: this runs on every stock lookup.
	local record = not Stock.syndicatorNamed and ns.CharKey() and ns.db.chars[ns.CharKey()]
	if record then
		local named, name = pcall(api.GetCurrentCharacter)
		if named and type(name) == "string" then
			record.syndicatorKey = name
			Stock.syndicatorNamed = true
		end
	end
	return api
end

function Stock.HasSyndicator()
	return SyndicatorAPI() ~= nil
end

-- How Syndicator names a character in its results, the same form as GetCurrentCharacter.
local function SyndicatorKey(char)
	local realm = char.realmNormalized
	return realm and realm ~= "" and (char.character .. "-" .. realm) or char.character
end

-- Syndicator's names of the characters left out on the Options tab, as a set. Never the one you're playing.
local function LeftOut(me)
	local keys = {}
	for key in pairs(ns.db.ui.excludedChars or {}) do
		local char = ns.db.chars[key]
		if not char then
			keys[key] = true
		elseif char.syndicatorKey and ns.CharExcluded(key) then
			keys[char.syndicatorKey] = true
		end
	end
	if me then keys[me] = nil end
	return keys
end

-- Syndicator's characters: { { full = "Name-Realm", name, realm, classFile = "SHAMAN" or nil }, ... }. On Forever
-- the name has a surname ("Melody Stormveil"); ns.PlayerName reads it for the character you're playing.
local function SyndicatorCharacters(api)
	local ok, names = false, nil
	if type(api.GetAllCharacters) == "function" then ok, names = pcall(api.GetAllCharacters) end
	local list = {}
	if not (ok and type(names) == "table") then return list end
	for _, full in ipairs(names) do
		if type(full) == "string" then
			local details
			if type(api.GetByCharacterFullName) == "function" then
				local found, data = pcall(api.GetByCharacterFullName, full)
				details = found and type(data) == "table" and type(data.details) == "table" and data.details or nil
			end
			local name, realm = full:match("^(.*)%-(.-)$")
			table.insert(list, { full = full, name = details and details.character or name or full,
				realm = details and details.realm or realm, classFile = details and details.className })
		end
	end
	return list
end

-- Which of Syndicator's characters a record here is: the name Syndicator gave it while you played it, else the only
-- one whose full name (or, for records saved before surnames were read, first name) and class match. Nil when that's
-- none or more than one.
local function SyndicatorMatch(char, characters)
	if char.syndicatorKey then return char.syndicatorKey end
	if not char.name then return nil end
	local class = char.classFile or (char.class and char.class:upper():gsub("%s", ""))
	local match
	for _, other in ipairs(characters) do
		local first = other.name:match("^(%S+)")
		if (other.name == char.name or first == char.name)
			and (not class or not other.classFile or other.classFile == class) then
			if match then return nil end
			match = other.full
		end
	end
	return match
end

-- A character's full name ("Snic Pal" on WoW Forever, where the first name is the account's). Records saved before
-- surnames were read hold only the first name until that character logs in again: their full name comes from
-- Syndicator (its name for the character while it was played, else the one character of that first name and class).
-- Nil for an unknown key. What Syndicator says is kept for the session.
local fullNames = {}
local function WithoutRealm(syndicatorKey)
	return syndicatorKey:match("^(.*)%-[^%-]*$") or syndicatorKey
end

function Stock.CharName(key)
	local char = key and ns.db.chars[key]
	if not char then return nil end
	if char.name and char.name:find(" ", 1, true) then return char.name end
	if char.syndicatorKey then return WithoutRealm(char.syndicatorKey) end
	if fullNames[key] ~= nil then return fullNames[key] or char.name end
	local api = SyndicatorAPI()
	if not api then return char.name end -- asked again once Syndicator is ready
	local match = SyndicatorMatch(char, SyndicatorCharacters(api))
	fullNames[key] = match and WithoutRealm(match) or false -- no match is remembered too: lists ask this a lot
	return fullNames[key] or char.name
end
ns.CharName = Stock.CharName

-- Every character the Options tab can leave out, one row each: Syndicator's characters, with the records here that are
-- the same character, then records Syndicator doesn't know that have recipes. Old records of a character with nothing
-- in them aren't listed. { { key, label, guids = { record keys }, me = true for the one you're playing }, ... }
function Stock.Characters()
	local myKey = ns.CharKey()
	local api = SyndicatorAPI() -- first, so the character you're playing has its Syndicator name
	local characters = api and SyndicatorCharacters(api) or {}
	local list, byFull, names = {}, {}, {}
	for _, other in ipairs(characters) do
		local entry = { key = other.full, label = other.name, realm = other.realm, guids = {} }
		byFull[other.full] = entry
		names[other.name] = (names[other.name] or 0) + 1
		table.insert(list, entry)
	end
	-- The same name on two realms: the realm tells them apart.
	for _, entry in ipairs(list) do
		if names[entry.label] > 1 and entry.realm then entry.label = entry.label .. " (" .. entry.realm .. ")" end
	end
	for key, char in pairs(ns.db.chars) do
		local full = SyndicatorMatch(char, characters)
		local entry = full and byFull[full]
		if entry then
			table.insert(entry.guids, key)
			if key == myKey then entry.me = true end
		elseif key == myKey or next(char.recipes or {}) then
			table.insert(list, { key = key, label = ns.CharLabel(key), guids = { key }, me = key == myKey or nil })
		end
	end
	table.sort(list, function(a, b) return a.label < b.label end)
	return list
end

-- Whether a row of Stock.Characters is ticked, and ticking it: its Syndicator name and every record of it here.
function Stock.IsLeftOut(entry)
	local excluded = ns.db.ui.excludedChars
	if not excluded then return false end
	if excluded[entry.key] then return true end
	for _, key in ipairs(entry.guids or {}) do
		if excluded[key] then return true end
	end
	return false
end

function Stock.SetLeftOut(entry, on)
	local excluded = ns.db.ui.excludedChars or {}
	excluded[entry.key] = on or nil
	for _, key in ipairs(entry.guids or {}) do excluded[key] = on or nil end
	ns.db.ui.excludedChars = next(excluded) and excluded or nil
end

-- Syndicator's holdings of an item: its per-character list without the characters left out, and its name for the one
-- you're playing. Nil without Syndicator or when it can't answer.
local function Holdings(itemID)
	local api = SyndicatorAPI()
	if not api then return nil end
	local ok, info = pcall(api.GetInventoryInfoByItemID, itemID, true, true)
	if not ok or type(info) ~= "table" then return nil end
	local me = api.GetCurrentCharacter()
	local leftOut = LeftOut(me)
	local list = {}
	for _, char in ipairs(info.characters or {}) do
		local key = SyndicatorKey(char)
		if not leftOut[key] then list[#list + 1] = { char = char, key = key } end
	end
	return list, me
end

-- Bags and bank of other characters on the connected realm and same faction, since those can mail to this one.
function Stock.Alts(itemID)
	local list, me = Holdings(itemID)
	local result = {}
	for _, entry in ipairs(list or result) do
		local char, key = entry.char, entry.key
		local count = (char.bags or 0) + (char.bank or 0)
		-- Bank alt mode: the bank alt's things are for selling, kept apart from the crafters' materials.
		local seller = ns.Seller and ns.Seller.Enabled() and ns.Seller.IsName(char.character or key)
		if key ~= me and count > 0 and not seller then
			table.insert(result, { name = char.character or key, count = count })
		end
	end
	return result
end

local REAGENT_BAG = 5 -- only takes crafting reagents

-- Units of each item in the bags that isn't soulbound (can be posted or mailed), and one slot holding each: the
-- backpack, four bags and the reagent bag.
function Stock.BagContents()
	local counts, slots = {}, {}
	for bag = 0, REAGENT_BAG do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.itemID and not info.isBound then
				counts[info.itemID] = (counts[info.itemID] or 0) + (info.stackCount or 1)
				-- Prefer one that isn't locked: Auctionator's Selling tab locks the item it has selected.
				local known = slots[info.itemID]
				if not known or (known.locked and not info.isLocked) then
					slots[info.itemID] = { bag = bag, slot = slot, locked = info.isLocked }
				end
			end
		end
	end
	return counts, slots
end

-- The bags as Planner.SpacePlan reads them: slots, what's in them and what each item takes. Nil when the bags can't be
-- read.
function Stock.BagSpace()
	if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then return nil end
	local space = { slots = 0, reagentSlots = 0, usedOther = 0, usedReagent = 0, bags = {}, itemSlots = {},
		stack = Items.StackSize, isReagent = Items.IsReagent }
	for bag = 0, REAGENT_BAG do
		local slots = C_Container.GetContainerNumSlots(bag) or 0
		if bag == REAGENT_BAG then
			space.reagentSlots = slots
		else
			space.slots = space.slots + slots
		end
		for slot = 1, slots do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.itemID then
				local itemID = info.itemID
				space.bags[itemID] = (space.bags[itemID] or 0) + (info.stackCount or 1)
				space.itemSlots[itemID] = (space.itemSlots[itemID] or 0) + 1
				if Items.IsReagent(itemID) then
					space.usedReagent = space.usedReagent + 1
				else
					space.usedOther = space.usedOther + 1
				end
			end
		end
	end
	if space.slots == 0 then return nil end
	return space
end

-- Room for crafting (#50): the free slots in the backpack and normal bags (a profession bag takes one item family,
-- so its free slots don't count), and the slots a sort would free there by moving crafting reagents into the reagent
-- bag: the game only moves them back on a sort, and the bag-space plan counts reagents as if they sat there. Returns
-- open, freed (reagent stacks outside, as many as the reagent bag's free slots take) and the reagent stacks outside;
-- nil when the bags can't be read.
function Stock.SortRoom()
	local free = C_Container and C_Container.GetContainerNumFreeSlots
	if not (free and C_Container.SortBags and C_Container.GetContainerItemInfo) then return nil end
	local open, outside = 0, 0
	local reagentFree = free(REAGENT_BAG) or 0
	for bag = 0, REAGENT_BAG - 1 do
		local slots, family = free(bag)
		if (family or 0) == 0 then
			open = open + (slots or 0)
			for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
				local info = C_Container.GetContainerItemInfo(bag, slot)
				if info and info.itemID and Items.IsReagent(info.itemID) then outside = outside + 1 end
			end
		end
	end
	return open, math.min(outside, reagentFree), outside
end

-- Mailbox: what the last look in this character's mailbox found, plus auction house purchases made since, which go
-- to the mailbox. Bought items count as soon as the purchase succeeds, so they drop off the shopping list at once.
-- db.mail[charKey]      = { items = { [itemID] = count }, scanned = time }
-- db.purchases[charKey] = { { itemID, count, at }, ... }  bought since that look
-- The price paid goes to the cost record behind the Sales tab's profit.
local PURCHASE_LIFETIME = 30 * 24 * 3600 -- mail is deleted after 30 days

local function MailRecord()
	local key = ns.CharKey()
	if not key then return nil end
	ns.db.mail[key] = ns.db.mail[key] or { items = {}, scanned = 0 }
	return ns.db.mail[key], key
end

-- What waits in the mailbox: what the last look saw, plus purchases since. The mailbox shows 50 mails at a time:
-- while some are hidden, the purchases since the last full look may be among the ones seen, so the larger of the two
-- counts (a big shopping trip can be more than 50 mails).
function Stock.Mail(itemID)
	local key = ns.CharKey()
	local record = key and ns.db.mail[key]
	local seen = record and record.items[itemID] or 0
	local bought = 0
	for _, purchase in ipairs(key and ns.db.purchases[key] or {}) do
		if purchase.itemID == itemID then bought = bought + purchase.count end
	end
	if record and (record.hidden or 0) > 0 then return math.max(seen, bought) end
	return seen + bought
end

-- Mails the last look at the mailbox couldn't see (it shows 50 at a time).
function Stock.MailHidden()
	local key = ns.CharKey()
	local record = key and ns.db.mail[key]
	return record and record.hidden or 0
end

-- Every attachment in the open mailbox that's yours to take: cash-on-delivery mail isn't yours until paid.
-- { { index, slot, itemID, count } }
function Stock.MailAttachments()
	local list = {}
	local slots = ATTACHMENTS_MAX_RECEIVE or 16
	for index = 1, (GetInboxNumItems()) do
		local _, _, _, _, _, cod, _, hasItem = GetInboxHeaderInfo(index)
		if hasItem and (cod or 0) == 0 then
			for slot = 1, slots do
				local _, itemID, _, count = GetInboxItem(index, slot)
				if itemID then table.insert(list, { index = index, slot = slot, itemID = itemID, count = count or 1 }) end
			end
		end
	end
	return list
end

-- Reads every attachment in the open mailbox.
function Stock.ScanMailbox()
	local record, key = MailRecord()
	if not record then return end
	local items = {}
	local shown, total = GetInboxNumItems()
	for _, attachment in ipairs(Stock.MailAttachments()) do
		items[attachment.itemID] = (items[attachment.itemID] or 0) + attachment.count
	end
	record.items, record.scanned = items, time()
	record.hidden = math.max(0, (total or shown) - shown)
	if record.hidden == 0 then record.fullAt = record.scanned end
	-- Purchases made before the last full look are in the mailbox's count now.
	local pending = {}
	for _, purchase in ipairs(ns.db.purchases[key] or {}) do
		if purchase.at > (record.fullAt or 0) then table.insert(pending, purchase) end
	end
	ns.db.purchases[key] = pending
	ns.RequestPlan()
end

function Stock.AddPurchase(itemID, count, paid)
	local _, key = MailRecord()
	if not (key and itemID and count and count > 0) then return end
	if ns.Sales then ns.Sales.NotePurchase(itemID, count, paid) end
	if ns.Depth then ns.Depth.Bought(itemID, count) end
	if ns.Queue and ns.Queue.PriceWatch then ns.Queue.PriceWatch.Bought(itemID, count, paid) end
	ns.db.purchases[key] = ns.db.purchases[key] or {}
	local now = time()
	local kept = {}
	for _, purchase in ipairs(ns.db.purchases[key]) do
		if now - purchase.at < PURCHASE_LIFETIME then table.insert(kept, purchase) end
	end
	table.insert(kept, { itemID = itemID, count = count, at = now })
	ns.db.purchases[key] = kept
	ns.RequestPlan()
end

ns.On("MAIL_SHOW", function() Stock.ScanMailbox() end)
ns.On("MAIL_INBOX_UPDATE", function() ns.Debounce("mailbox", 0.3, Stock.ScanMailbox) end)

-- Commodities (stackable goods): the amount confirmed is bought when the server says it succeeded.
local commodityPurchase
-- The total the game last quoted for the amount about to be bought.
local commodityQuote
-- Other items: buyouts of listings seen in a search, completed when the server confirms that auction.
local listings, buyouts = {}, {}

local function NoteListings(itemKey)
	if not (itemKey and itemKey.itemID) then return end
	for index = 1, C_AuctionHouse.GetNumItemSearchResults(itemKey) do
		local info = C_AuctionHouse.GetItemSearchResultInfo(itemKey, index)
		if info and info.auctionID then
			listings[info.auctionID] = { itemID = itemKey.itemID, count = info.quantity or 1, buyout = info.buyoutAmount }
		end
	end
end

ns.On("PLAYER_LOGIN", function()
	if not C_AuctionHouse then return end
	if C_AuctionHouse.ConfirmCommoditiesPurchase then
		hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", function(itemID, quantity)
			commodityPurchase = { itemID = itemID, count = quantity, paid = commodityQuote }
		end)
	end
	if C_AuctionHouse.PlaceBid then
		hooksecurefunc(C_AuctionHouse, "PlaceBid", function(auctionID, bid)
			local listing = listings[auctionID]
			-- A bid below the buyout isn't a purchase yet.
			if listing and listing.buyout and bid and bid >= listing.buyout then buyouts[auctionID] = listing end
		end)
	end
end)
ns.On("COMMODITY_PURCHASE_SUCCEEDED", function()
	if commodityPurchase then
		Stock.AddPurchase(commodityPurchase.itemID, commodityPurchase.count, commodityPurchase.paid)
	end
	commodityPurchase, commodityQuote = nil, nil
end)
ns.On("COMMODITY_PURCHASE_FAILED", function() commodityPurchase, commodityQuote = nil, nil end)
ns.On("COMMODITY_PRICE_UPDATED", function(_, total)
	commodityQuote = type(total) == "number" and total > 0 and total or nil
end)
ns.On("ITEM_SEARCH_RESULTS_UPDATED", NoteListings)
ns.On("ITEM_SEARCH_RESULTS_ADDED", NoteListings)
ns.On("AUCTION_HOUSE_PURCHASE_COMPLETED", function(auctionID)
	local bought = buyouts[auctionID]
	buyouts[auctionID] = nil
	if bought then Stock.AddPurchase(bought.itemID, bought.count, bought.buyout) end
end)
ns.On("AUCTION_HOUSE_CLOSED", function() wipe(listings) end)

-- For restocking: units on the AH across characters (nil if they can't be seen), and units held anywhere else:
-- bags and banks of all characters, plus mail, since expired auctions come back that way.
function Stock.ForRestock(itemID)
	-- Crafts mailed to the bank alt that it hasn't seen in its mailbox yet count as held too.
	local owned = Stock.Loose(itemID) + (ns.Seller and ns.Seller.InTransit(itemID) or 0)
	local list, me = Holdings(itemID)
	if not list then return nil, owned end
	local onAH = 0
	for _, entry in ipairs(list) do
		local char = entry.char
		onAH = onAH + (char.auctions or 0)
		owned = owned + (char.mail or 0)
		if entry.key ~= me then owned = owned + (char.bags or 0) + (char.bank or 0) end
	end
	return onAH, owned
end

---------------------------------------------------------------------------
-- Recipes
---------------------------------------------------------------------------

local Recipes = {}
ns.Recipes = Recipes
local readThisSession = {}
-- [charKey|recipeID] = GetTime() when the open profession first listed a known recipe as not learned. It's only
-- forgotten when a scan at least FORGET_AFTER seconds later still says so, so a list that's still loading or switching
-- can't wipe it. Not saved: a real unlearn is confirmed the next time the window is open long enough.
local notLearnedSince = {}
local FORGET_AFTER = 10

-- The profession the client currently has open. The window's own answer is what other Forever add-ons rely on;
-- the API calls are fallbacks. An ID of 0 means no profession.
local function ProfessionInfo()
	local sources = {
		ProfessionsFrame and ProfessionsFrame.GetProfessionInfo and function() return ProfessionsFrame:GetProfessionInfo() end,
		C_TradeSkillUI.GetBaseProfessionInfo,
		C_TradeSkillUI.GetChildProfessionInfo,
	}
	for i = 1, 3 do
		local info = sources[i] and sources[i]()
		if info and info.professionID and info.professionID ~= 0 then return info end
	end
	return nil
end

-- The same profession can be reported as its parent or as an expansion child, so recipes are filed under the parent.
local function ProfessionKey(info)
	local parent = info.parentProfessionID
	if parent and parent ~= 0 then return parent, info.parentProfessionName or info.professionName end
	return info.professionID, info.professionName
end

function Recipes.OpenProfession()
	if not (ProfessionsFrame and ProfessionsFrame:IsShown()) then return nil end
	local info = ProfessionInfo()
	if not info then return nil end
	return ProfessionKey(info)
end

-- The recipes in the open profession window, as a set. Asking the window itself is reliable where comparing
-- profession IDs is not. Empty when no window is open.
function Recipes.OpenRecipes()
	local set = {}
	if ProfessionsFrame and ProfessionsFrame:IsShown() then
		for _, recipeID in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do set[recipeID] = true end
	end
	return set
end

-- Names of what the recipe needs nearby and doesn't have, such as an anvil.
function Recipes.UnmetRequirements(recipeID)
	local unmet = {}
	local fn = C_TradeSkillUI.GetRecipeRequirements
	if not fn then return unmet end
	local ok, requirements = pcall(fn, recipeID)
	if ok and type(requirements) == "table" then
		for _, requirement in ipairs(requirements) do
			if requirement.met == false and requirement.name then table.insert(unmet, requirement.name) end
		end
	end
	return unmet
end

-- Tools a recipe needs in the bags (a Blacksmith Hammer, an Arclight Spanner), as the game names them. The game
-- calls them totems. The item that is each tool, by its English name: the game only gives the tool's name.
ns.TOOLS = {
	[5956] = "Blacksmith Hammer",
	[6219] = "Arclight Spanner",
	[10498] = "Gyromatic Micro-Adjustor",
	[6218] = "Runed Copper Rod",
	[6339] = "Runed Silver Rod",
	[11130] = "Runed Golden Rod",
	[11145] = "Runed Truesilver Rod",
	[16207] = "Runed Arcanite Rod",
	[9149] = "Philosopher's Stone",
	[2901] = "Mining Pick",
	[7005] = "Skinning Knife",
	[4471] = "Flint and Tinder",
}

-- Enchanting rods, lowest first: a higher rod does for a recipe that names a lower one (#31, Bjond).
ns.TOOL_LADDER = { 6218, 6339, 11130, 11145, 16207 }

-- The items that are a tool, by the tool's name: the client's name for the item where it has loaded, else the English
-- one, plus every higher rod for a rod. Empty for a tool this list doesn't know.
function Recipes.ToolItems(name)
	local items, seen = {}, {}
	for itemID, english in pairs(ns.TOOLS) do
		if name == english or name == Items.Name(itemID) then
			items[#items + 1], seen[itemID] = itemID, true
		end
	end
	for rung, rod in ipairs(ns.TOOL_LADDER) do
		if seen[rod] then
			for higher = rung + 1, #ns.TOOL_LADDER do
				local itemID = ns.TOOL_LADDER[higher]
				if not seen[itemID] then items[#items + 1], seen[itemID] = itemID, true end
			end
			break
		end
	end
	table.sort(items)
	return items
end

-- The requirements the client lists for a recipe (tools, places), nil when it can't say.
local function Requirements(recipeID)
	local fn = C_TradeSkillUI.GetRecipeRequirements
	if not fn then return nil end
	local ok, requirements = pcall(fn, recipeID)
	if not ok or type(requirements) ~= "table" then return nil end
	return requirements
end

-- Names of the tools a recipe needs, nil for none. Requirements of the tool kind count; when the client doesn't say
-- the kind, a name this add-on knows as a tool does. Places (an anvil, a forge) aren't tools.
function Recipes.Tools(recipeID)
	local requirements = Requirements(recipeID)
	if not requirements then return nil end
	local totem = Enum.RecipeRequirementType and Enum.RecipeRequirementType.Totem
	local tools
	for _, requirement in ipairs(requirements) do
		local name = requirement.name
		local isTool
		if requirement.type ~= nil and totem ~= nil then
			isTool = requirement.type == totem
		else
			isTool = name and #Recipes.ToolItems(name) > 0
		end
		if name and isTool then
			tools = tools or {}
			table.insert(tools, name)
		end
	end
	return tools
end

-- Camp stations (Forever's camping): a Fermenter, a Loom and the like are items you place at a campfire, used up when
-- placed, and some recipes can only be crafted beside one. Only those found nowhere in the world are listed: the
-- camp Anvil isn't, as every town has an anvil. Item IDs from Wowhead Forever (2026-11-22; Iron Oven and Anarchist's Workbench 2026-11-23). Placing one needs the
-- profession at the item's skill and a campfire nearby; every camp feature shares a 1 hour cooldown.
ns.CAMP = {
	stations = {
		[279970] = "Fermenter", [279990] = "Alchemy Laboratory", [279943] = "Spinning Wheel", [279959] = "Loom",
		[279941] = "Tanning Rack", [279945] = "Sewing Machine", [279985] = "Arcane Salvager",
		[279987] = "Arcane Forge", [279955] = "Master Forge", [279952] = "Molten Foundry", [279964] = "Greenhouse",
		[279965] = "Fishing Rack", [279940] = "Toxin Study", [279969] = "Field Guide", [279949] = "Repair Bot",
		[279957] = "Cookie's Feast", [279982] = "Iron Oven", [279989] = "Anarchist's Workbench",
	},
	-- Other names a recipe's requirement may give a station: flasks ask for an "Alchemy Lab" (the old dungeon lab's
	-- name), not the item's "Alchemy Laboratory".
	aliases = { [279990] = { "Alchemy Lab", "Alchemist's Lab" } },
	-- Basic, Journeyman and Expert Campfire Kit: any of them takes a station.
	fires = { 279981, 279961, 279974 },
}

-- The items that place a station, by the station's name (client name where loaded, else English). Empty for a place
-- that isn't a camp station (an anvil, a forge).
function Recipes.StationItems(name)
	local items = {}
	for itemID, english in pairs(ns.CAMP.stations) do
		local match = name == english or name == Items.Name(itemID)
		for _, alias in ipairs(ns.CAMP.aliases[itemID] or {}) do match = match or name == alias end
		if match then table.insert(items, itemID) end
	end
	table.sort(items)
	return items
end

-- Campfire kits and camp stations: used up where they're placed, never sold or mailed to the bank alt.
function Recipes.IsCampItem(itemID)
	if ns.CAMP.stations[itemID] then return true end
	for _, fire in ipairs(ns.CAMP.fires) do
		if fire == itemID then return true end
	end
	return false
end

function Recipes.CampfireItems()
	local items = {}
	for _, itemID in ipairs(ns.CAMP.fires) do table.insert(items, itemID) end
	return items
end

-- Placed camp items: using a campfire kit or a station uses it up, so the plan would ask for another one. A placed
-- one counts as there while its minutes haven't passed and you're still on the same map: a station stands
-- STATION_MINUTES (15, the player's word), a campfire FIRE_MINUTES (a guess: not known on Forever). Placing a station
-- starts COOLDOWN_MINUTES that every station shares (using a Master Forge puts the Fermenter on cooldown too); the
-- campfire kit isn't counted in it.
-- db.campPlaced[itemID] = { at = time(), map = C_Map.GetBestMapForUnit("player"), char = character key };
-- db.campCooldown[character key] = time() the last station was placed.
ns.CAMP.STATION_MINUTES = 15
ns.CAMP.FIRE_MINUTES = 60
ns.CAMP.COOLDOWN_MINUTES = 60

local function CurrentMap()
	return C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or nil
end

local function Lifetime(itemID)
	return (ns.CAMP.stations[itemID] and ns.CAMP.STATION_MINUTES or ns.CAMP.FIRE_MINUTES) * 60
end

-- Seconds a placed item still stands, nil when it doesn't (or was never placed).
local function StandsFor(itemID, now, map)
	local records = ns.db and ns.db.campPlaced
	local record = records and records[itemID]
	if not record or record.map ~= map then return nil end
	local left = record.at + Lifetime(itemID) - now
	return left > 0 and left or nil
end

-- The first of the items placed and still standing, else nil.
function Recipes.CampPlaced(items)
	local now, map = time(), CurrentMap()
	for _, itemID in ipairs(items) do
		if StandsFor(itemID, now, map) then return itemID end
	end
	return nil
end

-- For the planner (Planner.CampWindow): { window = seconds a new station stands, cooldown = seconds before this
-- character can place another station (0: now), itemID / name / left = the station placed and still standing }.
function Recipes.CampState()
	local now, map = time(), CurrentMap()
	local at = ns.db and ns.db.campCooldown and ns.db.campCooldown[ns.CharKey()]
	local state = { window = ns.CAMP.STATION_MINUTES * 60,
		cooldown = at and math.max(0, at + ns.CAMP.COOLDOWN_MINUTES * 60 - now) or 0 }
	for itemID, english in pairs(ns.CAMP.stations) do
		local left = StandsFor(itemID, now, map)
		if left and (not state.left or left > state.left) then
			state.itemID, state.name, state.left = itemID, Items.Name(itemID) or english, left
		end
	end
	return state
end

local function CampItems()
	local items = {}
	for itemID in pairs(ns.CAMP.stations) do table.insert(items, itemID) end
	for _, itemID in ipairs(ns.CAMP.fires) do table.insert(items, itemID) end
	return items
end

local function NotePlaced(itemID)
	ns.db.campPlaced = ns.db.campPlaced or {}
	ns.db.campPlaced[itemID] = { at = time(), map = CurrentMap(), char = ns.CharKey() }
	if ns.CAMP.stations[itemID] then
		ns.db.campCooldown = ns.db.campCooldown or {}
		ns.db.campCooldown[ns.CharKey()] = time()
	end
	ns.RequestPlan()
end

-- Seen two ways: the item's own use spell (C_Item.GetItemSpell), or, when that isn't known, one fewer of it in the
-- bags right after a cast than when the cast was sent.
local campSpells, campCounts = {}, nil
local function CampItemBySpell(spellID)
	for _, itemID in ipairs(CampItems()) do
		if not campSpells[itemID] and C_Item.GetItemSpell then
			local _, itemSpell = C_Item.GetItemSpell(itemID)
			campSpells[itemID] = itemSpell
		end
		if campSpells[itemID] == spellID then return itemID end
	end
	return nil
end

-- Recipes with a cooldown that the client may not say so for until a character knows them (by spell ID, the same
-- as vanilla's): Mooncloth and the transmutes.
Recipes.COOLDOWN_RECIPES = {
	[18560] = true, -- Mooncloth
	[11479] = true, [11480] = true, [17187] = true, [17559] = true, [17560] = true, [17561] = true,
	[17562] = true, [17563] = true, [17564] = true, [17565] = true, [17566] = true, [25146] = true,
}
Recipes.COOLDOWN_MIN = 60 -- seconds: a shorter "cooldown" is a pause between casts, not one to plan around

-- A recipe's own cooldown in seconds by the game's spell data, nil when it has none (or the client doesn't say).
local function CooldownLength(recipeID)
	local ok, base = pcall(GetSpellBaseCooldown or error, recipeID)
	base = ok and type(base) == "number" and base / 1000 or 0
	return base >= Recipes.COOLDOWN_MIN and base or nil
end

-- Whether a recipe has a cooldown at all, for any character, learned or not.
function Recipes.HasCooldown(recipeID)
	return Recipes.COOLDOWN_RECIPES[recipeID] or CooldownLength(recipeID) ~= nil
end

-- Recipe cooldowns (transmutes and the like), per character: char.cooldowns[recipeID] = { r = ready at (time()), l =
-- full length in seconds when known }. Read from the client at each profession scan and just after the recipe is cast.
-- Only for recipes that have one (HasCooldown): the client can give a time left for any other recipe too, and one such
-- reading kept Restock at one craft of it for good (#69). Recipes.strayCooldowns[recipeID] = the last one, for /cff diag.
Recipes.strayCooldowns = {}
local function ReadCooldown(char, recipeID)
	local read = C_TradeSkillUI and C_TradeSkillUI.GetRecipeCooldown
	if not read then return false end
	local ok, left, _, charges, maxCharges = pcall(read, recipeID)
	if not ok then return false end
	left = type(left) == "number" and left > 0 and left or 0
	if not Recipes.HasCooldown(recipeID) then
		if left > 0 then Recipes.strayCooldowns[recipeID] = left end
		if not (char.cooldowns and char.cooldowns[recipeID]) then return false end
		char.cooldowns[recipeID] = nil -- saved by 1.60.2 or older
		return true
	end
	local length = CooldownLength(recipeID)
	-- With charges, one left means it can be cast now.
	if (maxCharges or 0) > 0 and (charges or 0) > 0 then left = 0 end
	local old = char.cooldowns and char.cooldowns[recipeID]
	if left <= 0 and not length and not old then return false end
	char.cooldowns = char.cooldowns or {}
	local ready = left > 0 and math.floor(time() + left) or 0
	-- time() is whole seconds and left isn't, so the same cooldown reads a second either side from scan to scan:
	-- that isn't a change (it would replan at every profession scan while a transmute is on cooldown).
	if old and old.r and ready > 0 and math.abs(old.r - ready) <= 2 then ready = old.r end
	local entry = { r = ready, l = length or (old and old.l) }
	if old and old.r == entry.r and old.l == entry.l then return false end
	char.cooldowns[recipeID] = entry
	return true
end

-- Seconds until charKey can cast the recipe again (0 = ready) and whether it has a cooldown at all.
function Recipes.Cooldown(charKey, recipeID)
	local char = charKey and ns.db.chars[charKey]
	local entry = char and char.cooldowns and char.cooldowns[recipeID]
	if not entry or not Recipes.HasCooldown(recipeID) then return 0, false end
	return math.max(0, (entry.r or 0) - time()), true
end

-- Just cast: read the cooldown it started (the length learned earlier if the client says nothing yet).
local function NoteCooldownCast(recipeID)
	local char = ns.CharRecord()
	if not (char and ns.db.recipes[recipeID]) then return end
	C_Timer.After(0.5, function()
		local changed = ReadCooldown(char, recipeID)
		local now = char.cooldowns and char.cooldowns[recipeID]
		if now and now.r <= time() and now.l then
			now.r = math.floor(time() + now.l)
			changed = true
		end
		if changed and ns.RequestPlan then ns.RequestPlan() end
	end)
end

ns.On("UNIT_SPELLCAST_SENT", function(unit)
	if unit ~= "player" or not ns.db then return end
	campCounts = {}
	for _, itemID in ipairs(CampItems()) do campCounts[itemID] = C_Item.GetItemCount(itemID) end
end)

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
	if unit ~= "player" or not ns.db then return end
	if type(spellID) == "number" and not (issecretvalue and issecretvalue(spellID)) then
		NoteCooldownCast(spellID)
		local itemID = CampItemBySpell(spellID)
		if itemID then
			campCounts = nil
			NotePlaced(itemID)
			return
		end
	end
	local before = campCounts
	campCounts = nil
	if not before then return end
	C_Timer.After(0.5, function()
		for itemID, count in pairs(before) do
			if count > 0 and C_Item.GetItemCount(itemID) == count - 1 then NotePlaced(itemID) end
		end
	end)
end)

-- The camp stations a recipe needs, nil for none, each as its English name in ns.CAMP.stations: a fixed key, the
-- same on every client language, shown through Recipes.StationName. Stations.lua (from the game's own data, by
-- recipe ID) says it first; else place requirements (the client's spell focus kind, or any when it doesn't say the
-- kind) that name a camp station, for recipes newer than Stations.lua. The requirement's text is translated (ruRU
-- flasks ask to "находиться в Алхимической лаборатории"), so names only match on some clients.
function Recipes.Stations(recipeID)
	local known = ns.STATION_RECIPES and ns.STATION_RECIPES[recipeID]
	if known and ns.CAMP.stations[known] then return { ns.CAMP.stations[known] } end
	local requirements = Requirements(recipeID)
	if not requirements then return nil end
	local kinds = Enum.RecipeRequirementType
	local focus = kinds and kinds.SpellFocus
	local stations
	for _, requirement in ipairs(requirements) do
		local name = requirement.name
		local isPlace = requirement.type == nil or focus == nil or requirement.type == focus
		local itemID = name and isPlace and Recipes.StationItems(name)[1]
		if itemID then
			stations = stations or {}
			table.insert(stations, ns.CAMP.stations[itemID])
		end
	end
	return stations
end

-- A station key (Recipes.Stations, Planner.StationKey: "Loom+Spinning Wheel") in the client's own words: the item's
-- name where loaded, else the key.
function Recipes.StationName(key)
	return (key:gsub("[^+]+", function(part)
		local itemID = Recipes.StationItems(part)[1]
		return itemID and Items.Name(itemID) or part
	end))
end

local function BasicReagentType()
	return Enum.CraftingReagentType and Enum.CraftingReagentType.Basic or 0
end

local function ItemIDFromLink(link)
	return link and tonumber(link:match("item:(%d+)")) or nil
end

-- The materials and result of a schematic: { o, qmin, qmax, r, x } (see Recipes.Read), or nil when a required slot
-- is still empty (its data hasn't loaded).
local function Compact(recipeID, schematic)
	local slots = {}
	local usesCurrency = false
	local basic = BasicReagentType()
	for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
		if slot.reagentType == basic and slot.required ~= false then
			local entry = { slot.quantityRequired or 1 }
			local hasCurrency = false
			for _, reagent in ipairs(slot.reagents or {}) do
				if reagent.itemID then table.insert(entry, reagent.itemID) end
				if reagent.currencyID then hasCurrency = true end
			end
			if #entry > 1 then
				table.insert(slots, entry)
			elseif hasCurrency then
				usesCurrency = true
			else
				return nil -- a required slot with no contents: the data isn't complete yet, so don't keep it
			end
		end
	end
	local output = schematic.outputItemID
	if not output or output <= 0 then
		output = ItemIDFromLink(C_TradeSkillUI.GetRecipeItemLink(recipeID))
	end
	return {
		o = output,
		qmin = schematic.quantityMin or 1,
		qmax = schematic.quantityMax or schematic.quantityMin or 1,
		r = slots,
		x = usesCurrency or nil,
	}
end

-- Compact copy of a recipe, so costs work for professions and characters not currently open.
function Recipes.Read(recipeID, recipeInfo, professionID, professionName)
	local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, false)
	if type(schematic) ~= "table" then return nil end
	local recipe = Compact(recipeID, schematic)
	if not recipe then return nil end
	recipe.n = recipeInfo and recipeInfo.name or schematic.name
	recipe.p = professionID
	recipe.pn = professionName
	recipe.t = Recipes.Tools(recipeID)
	recipe.f = Recipes.Stations(recipeID)
	ns.db.recipes[recipeID] = recipe
	return recipe
end

-- A recipe nobody knows yet, for what it would earn (Recipes mode): its materials and result, read from the game
-- (which describes unlearned recipes too) and kept in db.recipePreview. A known recipe is its own record. Read again
-- once a session, since Blizzard changes materials without a new game version; the saved copy stands in until then.
-- Asked of the client at most every PREVIEW_RETRY seconds while its data hasn't loaded.
Recipes.PREVIEW_RETRY = 30
Recipes.previewRead = {} -- [recipeID] = true once read this session
local previewAsked = {}
function Recipes.Preview(recipeID)
	local known = ns.db.recipes[recipeID]
	if known then return known end
	ns.db.recipePreview = ns.db.recipePreview or {}
	local saved = ns.db.recipePreview[recipeID]
	if saved and Recipes.previewRead[recipeID] then return saved end
	local now = GetTime()
	if previewAsked[recipeID] and now - previewAsked[recipeID] < Recipes.PREVIEW_RETRY then return saved end
	previewAsked[recipeID] = now
	local fn = C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic
	if not fn then return saved end
	local ok, schematic = pcall(fn, recipeID, false)
	local recipe = ok and type(schematic) == "table" and Compact(recipeID, schematic) or nil
	if not recipe then return saved end
	ns.db.recipePreview[recipeID] = recipe
	Recipes.previewRead[recipeID] = true
	return recipe
end

-- What a recipe makes, learned or not: an item ID, false when it makes no item (most enchants), nil when not known
-- yet. Read from the open profession window's list (ScanOpenProfession), else asked of the client; only a list read
-- with the window ready may say "no item", since a recipe whose data hasn't loaded looks the same.
-- db.recipeOutputs[recipeID] = item ID, or 0 for no item.
function Recipes.Output(recipeID)
	local recipe = ns.db.recipes[recipeID]
	if recipe then return recipe.o or false end
	ns.db.recipeOutputs = ns.db.recipeOutputs or {}
	local saved = ns.db.recipeOutputs[recipeID]
	if saved then return saved ~= 0 and saved or false end
	local fn = C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic
	local ok, schematic = false, nil
	if fn then ok, schematic = pcall(fn, recipeID, false) end
	local output = ok and type(schematic) == "table" and schematic.outputItemID
	if output and output > 0 then
		ns.db.recipeOutputs[recipeID] = output
		return output
	end
	return nil
end

local function ReadOutputs(ids)
	ns.db.recipeOutputs = ns.db.recipeOutputs or {}
	ns.db.recipePreview = ns.db.recipePreview or {}
	local outputs, previews = ns.db.recipeOutputs, ns.db.recipePreview
	for _, recipeID in ipairs(ids) do
		if not (outputs[recipeID] and previews[recipeID] and Recipes.previewRead[recipeID]) and not ns.db.recipes[recipeID] then
			local ok, schematic = pcall(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
			if ok and type(schematic) == "table" then
				local output = schematic.outputItemID
				outputs[recipeID] = output and output > 0 and output or 0
				local recipe = Compact(recipeID, schematic)
				if recipe then previews[recipeID], Recipes.previewRead[recipeID] = recipe, true end
			end
		end
	end
end

-- For the Recipes list: the game's own list of the profession, unlearned recipes included, so AllTheThings' recipes
-- this game doesn't have are left out and ones AllTheThings doesn't have yet are added; and what each makes.
local function RememberList(professionID, ids, notLearned)
	if next(notLearned) then
		local set = {}
		for _, recipeID in ipairs(ids) do set[recipeID] = true end
		ns.db.recipeLists = ns.db.recipeLists or {}
		ns.db.recipeLists[professionID] = { at = time(), ids = set }
	end
	ReadOutputs(ids)
end

-- The character's known recipes against the open profession's list: adds the learned ones, forgets one of this
-- profession only once the game has said it isn't learned twice, FORGET_AFTER seconds apart. Missing from the list
-- is never enough: that's what a list still loading or still showing another profession looks like. True when the
-- known set changed.
local function SyncKnown(char, baseKey, learned, notLearned)
	local changed = false
	local charKey, now = ns.CharKey(), GetTime()
	for recipeID in pairs(char.recipes) do
		local recipe = ns.db.recipes[recipeID]
		local key = charKey .. "|" .. recipeID
		if notLearned[recipeID] and recipe and recipe.p == baseKey then
			local since = notLearnedSince[key]
			if not since then
				notLearnedSince[key] = now
			elseif now - since >= FORGET_AFTER then
				char.recipes[recipeID] = nil
				notLearnedSince[key] = nil
				changed = true
			end
		elseif learned[recipeID] then
			notLearnedSince[key] = nil
		end
	end
	for recipeID in pairs(learned) do
		if not char.recipes[recipeID] then
			char.recipes[recipeID] = true
			changed = true
		end
	end
	return changed
end

-- The open profession's recipe list: { [recipeID] = info } learned and { [recipeID] = true } not learned, or nil
-- when the list can't be trusted yet.
local function ReadRecipeList(ids, baseKey)
	local learned, notLearned, filedHere, filedElsewhere = {}, {}, 0, 0
	for _, recipeID in ipairs(ids) do
		local info = C_TradeSkillUI.GetRecipeInfo(recipeID)
		if info and info.learned == false then notLearned[recipeID] = true end
		if info and info.learned then
			learned[recipeID] = info
			local stored = ns.db.recipes[recipeID]
			if stored and stored.p then
				if stored.p == baseKey then filedHere = filedHere + 1 else filedElsewhere = filedElsewhere + 1 end
			end
		end
	end
	-- An empty answer means the list isn't ready yet, not that everything was unlearned.
	if not next(learned) then return nil end
	-- While the window switches professions it can report the new one with the old one's list still in it. Read
	-- then, the new profession's recipes looked unlearned and were forgotten (Smelt Bronze and the other smelts
	-- went missing that way). Mostly recipes of another profession means that: wait for the next list update.
	if filedElsewhere > filedHere then return nil end
	return learned, notLearned
end

-- Saves the character's skill in the open profession and each learned recipe's colour right now, for levelling.
-- The colours change with every skill point. True when anything is new.
local function ReadSkill(char, professionID, profession, learned)
	local changed = false
	char.skillUps = char.skillUps or {}
	for recipeID, info in pairs(learned) do
		local old = char.skillUps[recipeID]
		local difficulty, skillUps = info.relativeDifficulty, info.numSkillUps
		if not old or old.d ~= difficulty or old.n ~= skillUps then
			char.skillUps[recipeID] = { d = difficulty, n = skillUps }
			changed = true
		end
	end
	local level, max = profession.skillLevel, profession.maxSkillLevel
	if level and max then
		char.skill = char.skill or {}
		local old = char.skill[professionID]
		if not old or old.level ~= level or old.max ~= max then
			char.skill[professionID] = { level = level, max = max }
			changed = true
		end
	end
	return changed
end

local function ScanOpenProfession()
	-- Reagents can be missing from recipes until the list is ready; the list-update event comes again when it is.
	if not C_TradeSkillUI.IsTradeSkillReady() then return end
	-- Only the player's own professions, not linked, guild or NPC views.
	for _, check in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting" }) do
		local fn = C_TradeSkillUI[check]
		if fn and fn() then return end
	end
	local char = ns.CharRecord()
	local base = ProfessionInfo()
	local ids = C_TradeSkillUI.GetAllRecipeIDs()
	if not char or not base or type(ids) ~= "table" then return end

	local baseKey, baseName = ProfessionKey(base)
	local learned, notLearned = ReadRecipeList(ids, baseKey)
	if not learned then return end
	RememberList(baseKey, ids, notLearned)

	local skillChanged, cooldownChanged = ReadSkill(char, baseKey, base, learned), false
	for recipeID, info in pairs(learned) do
		if ReadCooldown(char, recipeID) then cooldownChanged = true end
		if not readThisSession[recipeID] then
			if Recipes.Read(recipeID, info, baseKey, baseName) then
				readThisSession[recipeID] = true
			end
		end
	end

	if cooldownChanged then
		if ns.Restock and ns.Restock.ForgetSmart then ns.Restock.ForgetSmart() end
		if ns.RequestPlan then ns.RequestPlan() end
	end
	if skillChanged and ns.UI then
		ns.UI.Refresh("profit")
		ns.UI.Refresh("queue") -- queued crafts are coloured by it too
		if ns.UI.UpdateNextStep then ns.UI.UpdateNextStep() end
	end
	-- The client only gives a profession's link while it's open, so keep it for advertising later.
	local link = C_TradeSkillUI.GetTradeSkillListLink and C_TradeSkillUI.GetTradeSkillListLink()
	if link then
		char.links = char.links or {}
		char.links[baseKey] = link
	end
	if SyncKnown(char, baseKey, learned, notLearned) then
		ns.InvalidateProfit()
		ns.RequestPlan()
	end
	if ns.OnProfessionScanned then ns.OnProfessionScanned() end
end

local function RequestScan()
	ns.Debounce("recipescan", 0.3, ScanOpenProfession)
end

-- Reads every recipe of the open profession again, even those already read this session.
function Recipes.Rescan()
	wipe(readThisSession)
	wipe(Recipes.previewRead)
	if ProfessionsFrame and ProfessionsFrame:IsShown() then RequestScan() end
end

ns.On("TRADE_SKILL_LIST_UPDATE", RequestScan)
ns.On("TRADE_SKILL_DATA_SOURCE_CHANGED", RequestScan)
ns.On("TRADE_SKILL_SHOW", RequestScan)

-- Every recipe known by a character recorded so far, except those left out: { [recipeID] = recipe } (with its
-- saved data, when there is some).
function Recipes.KnownByAny()
	local recipes = {}
	for key, char in pairs(ns.db.chars) do
		if not ns.CharExcluded(key) then
			for recipeID in pairs(char.recipes) do
				local recipe = ns.db.recipes[recipeID]
				if recipe then recipes[recipeID] = recipe end
			end
		end
	end
	return recipes
end

-- Recipes known by each output item, across every character recorded so far except those left out.
function Recipes.KnownMap()
	local known = {}
	for recipeID, recipe in pairs(Recipes.KnownByAny()) do
		if recipe.o then
			known[recipe.o] = known[recipe.o] or {}
			table.insert(known[recipe.o], recipeID)
		end
	end
	return known
end

-- Every profession known on any character not left out: { { id, name }, ... } by name.
function Recipes.KnownProfessions()
	local names = {}
	for _, recipe in pairs(Recipes.KnownByAny()) do
		if recipe.p then names[recipe.p] = recipe.pn or tostring(recipe.p) end
	end
	local list = {}
	for id, name in pairs(names) do table.insert(list, { id = id, name = name }) end
	table.sort(list, function(a, b) return a.name < b.name end)
	return list
end

-- Gathering professions aren't for hire: Herbalism, Mining, Skinning, Fishing.
local GATHERING = { [182] = true, [186] = true, [393] = true, [356] = true }

function Recipes.IsCraftingProfession(professionID)
	return professionID ~= nil and not GATHERING[professionID]
end

-- Farm It's gathering kinds (Sources.lua's k) by profession skill line.
Recipes.GATHER_KINDS = { [186] = "mine", [182] = "herb", [393] = "skin", [356] = "fish" }

-- Main professions: a character can drop one for another, and a dropped one's window can't be opened to forget its
-- recipes. Only these are forgotten when the game stops listing them; Cooking, First Aid and Fishing are left alone,
-- as it isn't known whether Forever's list always holds them.
Recipes.PRIMARY = { [164] = true, [165] = true, [171] = true, [182] = true, [186] = true, [197] = true, [202] = true,
	[333] = true, [393] = true, [755] = true, [773] = true }

-- Forgets the recipes, skill and link of every main profession the character has saved recipes for but the game
-- doesn't list (lines = { [skillLine] = true }). Returns { [professionID] = { name, count } } of what was forgotten.
function Recipes.ForgetDropped(char, lines)
	local dropped = {}
	for recipeID in pairs(char.recipes) do
		local recipe = ns.db.recipes[recipeID]
		local p = recipe and recipe.p
		if p and Recipes.PRIMARY[p] and not lines[p] then
			char.recipes[recipeID] = nil
			if char.skillUps then char.skillUps[recipeID] = nil end
			dropped[p] = dropped[p] or { name = recipe.pn or tostring(p), count = 0 }
			dropped[p].count = dropped[p].count + 1
		end
	end
	for p in pairs(dropped) do
		if char.skill then char.skill[p] = nil end
		if char.links then char.links[p] = nil end
	end
	return dropped
end

-- The professions the logged-in character has, from the game's list. Sets char.gathering = { mine = true, ... }
-- (Herbalism and Skinning have no recipes, so they can't be told from char.recipes) and forgets dropped main
-- professions (Recipes.ForgetDropped), only when every line of the list could be read and it isn't empty. Left alone
-- when the client can't say. char.professionRead = { at, lines, complete, dropped } for /cff diag.
function Recipes.ReadProfessions()
	if not GetProfessions or not GetProfessionInfo then return end
	local char = ns.CharRecord()
	if not char then return end
	local found, lines, complete = {}, {}, true
	for _, index in pairs({ GetProfessions() }) do
		local line = select(7, GetProfessionInfo(index))
		if line then lines[line] = true else complete = false end
		local kind = line and Recipes.GATHER_KINDS[line]
		if kind then found[kind] = true end
	end
	local changed = char.gathering == nil
	for _, kind in pairs(Recipes.GATHER_KINDS) do
		if not changed and (char.gathering[kind] or false) ~= (found[kind] or false) then changed = true end
	end
	char.gathering = found
	local read = { at = time(), lines = {}, complete = complete }
	for line in pairs(lines) do read.lines[#read.lines + 1] = line end
	table.sort(read.lines)
	if complete and next(lines) then
		local dropped = Recipes.ForgetDropped(char, lines)
		if next(dropped) then
			read.dropped = dropped
			for _, info in pairs(dropped) do
				ns.Say("chatPlan", ("You no longer have %s: its %s forgotten for this character."):format(
					info.name, ns.Plural(info.count, "recipe is", "recipes are")))
			end
			changed = true
			if ns.InvalidateProfit then ns.InvalidateProfit() end
		end
	end
	-- Keep the last drop on record for /cff diag until another one happens.
	if not read.dropped and char.professionRead then read.dropped = char.professionRead.dropped end
	char.professionRead = read
	if changed and ns.RequestPlan then ns.RequestPlan() end
end

-- Whether the logged-in character can gather this kind (mine, herb, skin, fish): true / false, nil = not known yet.
function Recipes.CanGather(kind)
	local char = ns.CharKey() and ns.db.chars[ns.CharKey()]
	if not char or not char.gathering then return nil end
	return char.gathering[kind] == true
end

-- Farm It's gathering kind for an item, when it's mined, picked, skinned or fished.
function Recipes.GatherKind(itemID)
	local source = ns.SourceData and ns.SourceData[itemID]
	return source and source.k or nil
end

ns.WhenDataReady(function() Recipes.ReadProfessions() end)
ns.On("SKILL_LINES_CHANGED", function() ns.Debounce("professions", 0.5, Recipes.ReadProfessions) end)

Recipes.ENCHANTING = 333

-- Whether a character has Enchanting. The game's own list decides once it was read in full (Enchanting may never have
-- been opened, or be dropped since); before that, the skill and recipes seen in its window.
function Recipes.IsEnchanter(charKey)
	local char = charKey and ns.db.chars[charKey]
	if not char then return false end
	local read = char.professionRead
	if read and read.complete and #read.lines > 0 then
		for _, line in ipairs(read.lines) do
			if line == Recipes.ENCHANTING then return true end
		end
		return false
	end
	return ns.RecipeBook.CharProfessions(charKey)[Recipes.ENCHANTING] == true
end

-- The character that can disenchant what a recipe makes, nil when none can: this one first, else the first by name.
-- bound = it binds on pickup, so it can't be mailed and only a character that crafts it itself will do.
function Recipes.Disenchanter(recipeID, bound)
	local me, best = ns.CharKey(), nil
	for key in pairs(ns.db.chars) do
		if not ns.CharExcluded(key) and Recipes.IsEnchanter(key) and (not bound or Recipes.Knows(key, recipeID)) then
			if key == me then return key end
			if not best or ns.CharLabel(key) < ns.CharLabel(best) then best = key end
		end
	end
	return best
end

-- True when the character knows at least one recipe filed under the profession.
function Recipes.CharHasProfession(charKey, professionID)
	local char = charKey and ns.db.chars[charKey]
	if not char then return false end
	for recipeID in pairs(char.recipes) do
		local recipe = ns.db.recipes[recipeID]
		if recipe and recipe.p == professionID then return true end
	end
	return false
end

-- A profession's name as the client gave it with one of its recipes, nil when no character not left out knows one.
-- Stops at the first: lists ask it for every recipe.
function Recipes.ProfessionName(professionID)
	for key, char in pairs(ns.db.chars) do
		if not ns.CharExcluded(key) then
			for recipeID in pairs(char.recipes) do
				local recipe = ns.db.recipes[recipeID]
				if recipe and recipe.p == professionID then return recipe.pn or tostring(professionID) end
			end
		end
	end
	return nil
end

-- A character left out on the Options tab knows nothing, so it's never picked to craft.
function Recipes.Knows(charKey, recipeID)
	local char = charKey and ns.db.chars[charKey]
	return char ~= nil and char.recipes[recipeID] == true and not ns.CharExcluded(charKey)
end

-- A recipe's colour for a character (0 orange, 1 yellow, 2 green, 3 grey) and skill points per craft, as of the
-- last time that character had the profession open. nil when never seen.
function Recipes.Difficulty(charKey, recipeID)
	local char = charKey and ns.db.chars[charKey]
	local info = char and char.skillUps and char.skillUps[recipeID]
	if not info or info.d == nil then return nil end
	return info.d, info.n
end

-- The logged-in character when it knows the recipe, then the preferred one, then anyone who does.
function Recipes.Crafter(recipeID, preferred)
	local me = ns.CharKey()
	if Recipes.Knows(me, recipeID) then return me end
	if Recipes.Knows(preferred, recipeID) then return preferred end
	local best
	for key in pairs(ns.db.chars) do
		if Recipes.Knows(key, recipeID) and (not best or key < best) then best = key end
	end
	return best or preferred or me
end

---------------------------------------------------------------------------
-- Legacy talents: ranks this character bought in Forever's Legacy trees (C_Traits), read when first asked and
-- again after a zone change or a talent change.
---------------------------------------------------------------------------

local Legacy = {
	OVERTIME = 1225451, -- Working Overtime: +4% chance of a skill point per rank, 5 ranks
	OVERTIME_STEP = 0.04,
	-- Spell IDs and English names from the client's own SpellName table; the name is only a fallback.
	BARTERING = 1225459, -- Bartering: 5% off vendor prices per rank, 2 ranks
	BARTERING_NAME = "Bartering",
	BARTERING_STEP = 0.05,
	MASTER_CHEF = 1225457, -- Master Chef: 10% chance per rank of one more item from a cooking recipe, 5 ranks
	MASTER_CHEF_NAME = "Master Chef",
	MASTER_CHEF_STEP = 0.1,
	COOKING = 185,
}
ns.Legacy = Legacy

local function SpellName(spellID)
	if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(spellID) end
	return GetSpellInfo and (GetSpellInfo(spellID))
end

local function LegacyTrees()
	local consts = Constants and Constants.LegacyConsts
	if consts then
		return { consts.LEGACY_TREE_PROFESSIONS_ID, consts.LEGACY_TREE_ADVENTURE_ID, consts.LEGACY_TREE_PROGRESSION_ID }
	end
	local trees = {}
	for _, tree in ipairs(_G.LegacyTreeData or {}) do trees[#trees + 1] = tree.treeID end
	return trees
end

-- { bySpell = { [spellID] = rank }, byName = { [name] = rank }, nodes = n }, or nil without Legacy trees.
function Legacy.Read()
	if Legacy.cache ~= nil then return Legacy.cache or nil end
	local traits = C_Traits
	local found = false
	if traits and traits.GetConfigIDByTreeID and traits.GetTreeNodes and traits.GetNodeInfo then
		local result = { bySpell = {}, byName = {}, nodes = 0 }
		for _, treeID in ipairs(LegacyTrees()) do
			local configID = treeID and traits.GetConfigIDByTreeID(treeID)
			for _, nodeID in ipairs(configID and traits.GetTreeNodes(treeID) or {}) do
				local node = traits.GetNodeInfo(configID, nodeID)
				local rank = node and (node.currentRank or node.ranksPurchased) or 0
				local entry = node and node.activeEntry and traits.GetEntryInfo(configID, node.activeEntry.entryID)
				local def = entry and entry.definitionID and traits.GetDefinitionInfo(entry.definitionID)
				local spellID = def and (def.spellID or def.overriddenSpellID)
				if spellID then
					result.nodes = result.nodes + 1
					result.bySpell[spellID] = rank
					local name = SpellName(spellID)
					if name then result.byName[name] = rank end
				end
			end
			found = found or configID ~= nil
		end
		if found then Legacy.cache = result end
	end
	if not found then Legacy.cache = false end
	return Legacy.cache or nil
end

function Legacy.Forget()
	Legacy.cache = nil
end

local function LegacyRank(spellID, name)
	local ranks = Legacy.Read()
	if not ranks then return 0 end
	return (spellID and ranks.bySpell[spellID]) or (name and ranks.byName[name]) or 0
end

-- Working Overtime's rank (0-5) and what it adds to the chance of a skill point.
function Legacy.SkillBonus()
	local rank = LegacyRank(Legacy.OVERTIME)
	return rank * Legacy.OVERTIME_STEP, rank
end

-- Bartering's share off vendor prices (0.1 at 2/2) and its rank.
function Legacy.VendorDiscount()
	local rank = LegacyRank(Legacy.BARTERING, Legacy.BARTERING_NAME)
	return math.min(rank * Legacy.BARTERING_STEP, 0.1), rank
end

-- Master Chef's share of cooking crafts that make one more item (0.5 at 5/5) and its rank; 0 for other recipes.
-- Campfire kits are cooking recipes in the game, but Master Chef never makes an extra one (a player's 100 crafts).
function Legacy.ExtraYield(recipe)
	if not (recipe and recipe.p == Legacy.COOKING) or (recipe.o and Recipes.IsCampItem(recipe.o)) then return 0, 0 end
	local rank = LegacyRank(Legacy.MASTER_CHEF, Legacy.MASTER_CHEF_NAME)
	return math.min(rank * Legacy.MASTER_CHEF_STEP, 0.5), rank
end

function Legacy.Diag()
	local ranks = Legacy.Read()
	if not ranks then return "no Legacy trees" end
	local _, overtime = Legacy.SkillBonus()
	local _, barter = Legacy.VendorDiscount()
	local _, chef = Legacy.ExtraYield({ p = Legacy.COOKING })
	return ("%d nodes, Working Overtime %d, Bartering %d, Master Chef %d"):format(ranks.nodes, overtime, barter, chef)
end

ns.On("PLAYER_ENTERING_WORLD", Legacy.Forget)
if not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid("TRAIT_CONFIG_UPDATED") then
	ns.On("TRAIT_CONFIG_UPDATED", Legacy.Forget)
end
