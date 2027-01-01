-- Crafting and Farming Forever :: Core
-- Event dispatch, debouncing and saved data.

local ADDON, ns = ...
ns.name = ADDON
-- Each main file leaves its stamp here, so /cff diag shows they all loaded: an install that broke halfway drops one.
ns.stamps = { Core = "9c7c4f42c697" }
ns.LIST_NAME = "Crafting and Farming Forever Queue"
-- The single recipes list of the first version; now one list per profession (Shopping.SyncRecipes deletes it).
ns.RECIPE_LIST_NAME = "Crafting and Farming Forever Recipes"
-- The auction house's cut of a sale: 5%, or 15% at the neutral auction house when the Options tick says you sell there
-- (#55).
function ns.AHCut()
	return ns.db and ns.db.ui and ns.db.ui.neutralAH and 0.15 or 0.05
end
ns.STALE_SECONDS = 24 * 60 * 60

-- A number for the local calendar day. Noon keeps it stable across daylight saving changes.
function ns.DayNumber(when)
	local d = date("*t", when)
	return math.floor(time({ year = d.year, month = d.month, day = d.day, hour = 12 }) / ns.STALE_SECONDS)
end

-- Today's, worked out once a second: prices and sales ask for it for every item.
local today = { at = 0 }
function ns.Today()
	local now = time()
	if now ~= today.at then today.at, today.day = now, ns.DayNumber(now) end
	return today.day
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local eventFrame = CreateFrame("Frame")
local handlers = {}

-- Unit events (UNIT_AURA, casts) come for the player only: nothing here looks at anyone else, and in a raid the
-- game sends them for everybody around, all the time.
function ns.On(event, fn)
	if not handlers[event] then
		handlers[event] = {}
		if event:find("^UNIT_") then
			eventFrame:RegisterUnitEvent(event, "player")
		else
			eventFrame:RegisterEvent(event)
		end
	end
	table.insert(handlers[event], fn)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	for _, fn in ipairs(handlers[event]) do
		local ok, err = pcall(fn, ...)
		if not ok then geterrorhandler()(err) end
	end
end)

local pending = {}

-- Runs fn once, delay seconds after the first request.
function ns.Debounce(key, delay, fn)
	if pending[key] then return end
	pending[key] = true
	C_Timer.After(delay, function()
		pending[key] = nil
		fn()
	end)
end

function ns.Print(text)
	print("|cff66ccffCrafting and Farming Forever|r: " .. tostring(text))
end

-- A chat line of one kind, unless that kind is turned off in Options > Chat messages. ns.Print is left for what you
-- typed a command for (/cff diag, /cff help), which always answers.
ns.CHAT_KINDS = {
	{ key = "chatTips", label = "Reminders",
		tip = "Old prices at login or when you open a profession, and where the shopping list is at the auction house." },
	{ key = "chatSales", label = "Sales",
		tip = "\"Sold: Linen Shirt\" with when the money reaches your mailbox, and money waiting in the mailbox." },
	{ key = "chatPlan", label = "Plan news",
		tip = "The plan checked again after new prices (when neither window shows it), a restock cut at what the "
			.. "materials really cost, reading listings taking long, and a profession you dropped forgotten." },
	{ key = "chatDone", label = "What buttons did",
		tip = "Bank it and Buy for your queue (what they moved or bought, and why they stopped), restock updated, "
			.. "profit reset, entries removed, the minimap button shown or hidden." },
	{ key = "chatWarnings", label = "Warnings and why something can't be done",
		tip = "The auction house refusing a post, a quote with old prices, Syndicator missing, Craft Next or a button "
			.. "that can't do it right now and why. Off, such a click may seem to do nothing." },
}
function ns.Say(kind, text)
	if ns.db and not ns.Option(kind) then return end
	ns.Print(text)
end

-- For a button's run (Bank.Run, Vendor.Run, Seller.Run): says why it couldn't, when it says.
function ns.SayWhyNot(ok, why)
	if not ok and why then ns.Say("chatWarnings", why) end
end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------
-- db.recipes[recipeID] = { n = name, o = outputItemID, qmin, qmax, p = professionID, pn = professionName,
--                          r = { { qty, itemID, altItemID, ... }, ... }, x = true if it also costs a currency }
-- db.chars[guid]       = { name, realm, class, classFile, syndicatorKey (Syndicator's "Name-Realm" for it), recipes = { [recipeID] = true }, links = { [professionID] = link },
--                          skillUps = { [recipeID] = { d = colour 0-3, n = points per craft } },
--                          skill = { [professionID] = { level, max } } (both as of the profession's last opening),
--                          keep = { [itemID] = units } kept for itself in bank alt mode (Seller.Kept) }
-- db.wanted[i]         = { kind = "writ" or "crate", id = its item ID, qty }: writs and crates queued from their tabs
-- db.queue[i]          = { recipeID, qty, char = guid, restock = true if added by the Restock button }
-- db.prices[itemID]    = { cur = last seen copper, old = copper before it changed, round = scan of that change }
-- db.priceDays[itemID] = { [day number] = lowest copper seen that day }, the last 14 days, for usual prices
-- db.priceRound        = number of the latest full scan or scan of our shopping list
-- db.vendorSeen[itemID] = { p = copper per unit a merchant charged, d = Bartering's share off in it } (Prices.Vendor)
-- db.depth[itemID]     = { at = time read, more = true when there are more, { price, units }, ... }: the listings a
--                        search of that item showed, cheapest first, without your own (Depth.lua)
-- db.restock           = { stackGoal, singleGoal, minProfitSilver, minProfitPercent (minimum profit as % of a craft's cost, nil = none), smartLevel (cautious to aggressive in %, nil = 50), keepCopper (what a restock leaves alone, nil = 1 gold), stationBatch (camp station crafts restock to goal x this, nil = 3), duration = 1 to 3 for posting,
--                          goals = { [itemID] = per-item goal },
--                          cuts = { [recipeID] = { kept = crafts, at = time() } }: a queued restock cut at the AH (Queue.lua) }
-- db.lastAuctionRefusal = { kind, text, at, code }, what the auction house last refused
-- db.mail              = { [charKey] = { items = { [itemID] = count }, scanned } }, the mailbox's last contents
-- db.purchases         = { [charKey] = { { itemID, count, at }, ... } }, AH purchases since then, waiting in the mail
-- db.costs             = { [itemID] = { q, c } }, what the items you hold cost you (see Sales.lua)
-- db.deposits          = { [itemID] = copper per unit }, the deposit its last post cost (see Sales.lua)
-- db.sellerTransit     = { [itemID] = { units, at } }, crafts mailed to the bank alt it hasn't seen yet (Seller.lua)
-- db.mailRequests      = { [charKey] = { to, at, fetch = { [alt name] = { [itemID] = units } } } }, each crafter's
--                        "Get from" step, shown on that alt as "Mail to" (Seller.lua)
-- db.lastSeenVersion   = the add-on version whose What's new the player has seen
-- db.ui                = { autoOpen, tab, queueBeside, farmMode, adDestination, quoteMargin (%), positions = { main|next = { x, y } },
--                          adEnabled, nextStep, scanPopup, recipeLists, chatTips/chatSales/chatPlan/chatDone/chatWarnings (ns.CHAT_KINDS), depthCheck and itemTooltips (off only when false), adText, quoteText (own wording),
--                          bankAltMode (on only when true), bankAltName, profitPercent (on only when true), noAutoMail (the game blocked sending by itself), noAutoSort (the game blocked sorting by itself), mailOnClick (false = mail by itself at a mailbox; else only on a click),
--                          minSaving (copper a sub-craft must save per craft; nil = 0), alwaysBuyOpen (true = the Queue tab's Always bought list is unfolded),
--                          restockShare (25/50/75; nil = 100: part of a restock queued), restockOpen = { below|skipped = true }
--                          (Restock sections unfolded),
--                          excludedChars = { [GUID or Syndicator "Name-Realm"] = true }: characters left out (ns.CharExcluded), ... }
--
-- On the Forever client the saved table can reach the global after ADDON_LOADED. Creating the global early can
-- make the client skip the file, so the session works on a provisional table until the real one arrives, and the
-- global is only assigned at logout if the client never supplied one.

-- Saved data written by older versions brought up to date: renamed or removed keys, and records whose meaning changed.
local function Upgrade(db)
	db.restock.keepGold = nil -- a percentage, in a build that was never released
	if db.restock.keep then -- whole gold, in 1.14.0
		db.restock.keepCopper = db.restock.keepCopper or db.restock.keep * 10000
		db.restock.keep = nil
	end
	db.writs, db.crates = nil, nil -- picks from before writs and crates went on the queue
	-- 1.7.0 valued the materials held when costs began at market prices, which made sales of things crafted from
	-- them look like losses. Those pools, and everything crafted from them, start again at nothing.
	if db.costsSeeded then
		db.costs, db.costsSeeded = {}, nil
		for _, item in pairs(db.sales.items) do
			for _, day in pairs(item.days or {}) do
				if not day.x then day.c = 0; day.u = day.s end
			end
		end
	end
	-- Left behind by older versions: the auction debug log, the separate windows before the tabbed one, renamed options.
	db.auctionLog = nil
	db.ui.hideLosing, db.ui.manualChat, db.ui.writCraftable, db.ui.writZone = nil, nil, nil, nil
	db.ui.priceCapNormal = nil -- the "count it as %" price check box, removed in 1.37.4
	if db.ui.positions then
		for window in pairs(db.ui.positions) do
			if window ~= "main" and window ~= "next" then db.ui.positions[window] = nil end
		end
	end
	-- Mail records used to include the count, which can change between scans of one mail.
	for _, records in pairs(db.sales.seen) do
		for _, record in ipairs(records) do
			record.key = record.key:gsub("^(%a+|.-)|%d+|(%d+)$", "%1|%2")
		end
	end
end

-- Fills in what t lacks from values (nil only: a false or 0 kept as it is).
local function Defaults(t, values)
	for key, value in pairs(values) do
		if t[key] == nil then t[key] = value end
	end
	return t
end

-- Drops price days older than the price window and listing depth records gone stale.
local function DropStale(db)
	local oldest = ns.Today() - (ns.Planner and ns.Planner.NORMAL.DAYS or 14)
	for itemID, days in pairs(db.priceDays) do
		for day in pairs(days) do
			if day <= oldest then days[day] = nil end
		end
		if next(days) == nil then db.priceDays[itemID] = nil end
	end
	for itemID, record in pairs(db.depth) do
		if type(record) ~= "table" or time() - (record.at or 0) > ns.STALE_SECONDS then db.depth[itemID] = nil end
	end
end

local function Normalize(db)
	Defaults(db, {
		version = 1, recipes = {}, chars = {}, queue = {}, ui = {}, prices = {}, priceRound = 1, priceDays = {},
		depth = {}, sales = {}, restock = {}, mail = {}, purchases = {}, costs = {}, deposits = {}, wanted = {},
		alwaysBuy = {}, -- [itemID] = true: materials bought even when crafting them is cheaper (Queue.SetAlwaysBuy)
		vendorSeen = {}, -- [itemID] = { p, d }: the last merchant price and the Bartering in it (Prices.NoteVendor)
		bagRuns = {}, -- [charKey] = the bag-space run being crafted (Planner.SpacePlan)
		sellerTransit = {}, -- [itemID] = { units, at }: crafts mailed to the bank alt, not yet seen there
		mailRequests = {}, -- [charKey] = what that crafter asks its alts to mail it (Seller.lua)
	})
	Defaults(db.ui, { autoOpen = true, quoteMargin = 10 })
	Defaults(db.sales, { items = {}, lots = {}, seen = {}, incoming = {} })
	Defaults(db.restock, { stackGoal = 10, singleGoal = 1, minProfitSilver = 1, goals = {}, postUpTo = {}, duration = 2 })
	DropStale(db)
	Upgrade(db)
	-- Profit starts counting when costs do. Earlier results (x) only feed the chance to sell and the tooltips.
	if not db.sales.profitFrom then
		db.sales.profitFrom = time()
		for _, item in pairs(db.sales.items) do
			item.cost, item.unknown = nil, nil
			for _, day in pairs(item.days or {}) do day.x = true end
		end
	end
	return db
end

local function Merge(loaded, session)
	for id, recipe in pairs(session.recipes) do loaded.recipes[id] = recipe end
	for guid, char in pairs(session.chars) do
		local target = loaded.chars[guid]
		if target then
			target.name, target.realm, target.class = char.name, char.realm, char.class
			for id in pairs(char.recipes) do target.recipes[id] = true end
			for _, field in ipairs({ "links", "skillUps", "skill" }) do
				for id, value in pairs(char[field] or {}) do
					target[field] = target[field] or {}
					target[field][id] = value
				end
			end
		else
			loaded.chars[guid] = char
		end
	end
	for _, entry in ipairs(session.queue) do table.insert(loaded.queue, entry) end
	for itemID in pairs(session.alwaysBuy) do loaded.alwaysBuy[itemID] = true end
	-- Mail results aren't merged: they get read again on the next mailbox visit, since no mail is marked as seen.
	for _, lot in ipairs(session.sales.lots) do table.insert(loaded.sales.lots, lot) end
end

ns.db = Normalize({})
local adopted = false

-- Code that needs to know whether saved data existed (the What's new window) waits for this: it runs once the saved
-- data is adopted, or once it's clear there is none (a first install). ns.savedDataFound tells which.
local readyCallbacks = {}
ns.dataReady = false

function ns.WhenDataReady(fn)
	if ns.dataReady then fn() else table.insert(readyCallbacks, fn) end
end

local function MarkDataReady(found)
	if ns.dataReady then return end
	ns.dataReady, ns.savedDataFound = true, found
	for _, fn in ipairs(readyCallbacks) do
		local ok, err = pcall(fn)
		if not ok then geterrorhandler()(err) end
	end
	readyCallbacks = {}
end

local function AdoptSavedData()
	if adopted then return true end
	local loaded = _G.CraftingAndFarmingForeverDB
	if type(loaded) ~= "table" then return false end
	adopted = true
	Normalize(loaded)
	Merge(loaded, ns.db)
	ns.db = loaded
	if ns.OnDataChanged then ns.OnDataChanged() end
	MarkDataReady(true)
	return true
end

ns.On("ADDON_LOADED", function(name)
	if name ~= ADDON or AdoptSavedData() then return end
	-- Saved data may still be on its way: keep checking for a while after loading.
	local tries = 0
	local function Check()
		tries = tries + 1
		if AdoptSavedData() then return end
		if tries < 120 then C_Timer.After(1, Check) else MarkDataReady(false) end
	end
	C_Timer.After(1, Check)
end)

ns.On("PLAYER_LOGOUT", function()
	AdoptSavedData()
	_G.CraftingAndFarmingForeverDB = ns.db
end)

---------------------------------------------------------------------------
-- Characters
---------------------------------------------------------------------------
-- Keyed by GUID: on linked Forever realms name + realm is not a reliable identity.

function ns.CharKey()
	return UnitGUID("player")
end

-- The character's name as mail and Syndicator know it. WoW Forever gives every character a surname: the first name
-- is the account's (all your characters share it), so UnitName's first value alone doesn't tell them apart. With
-- RegionalUniqueNamesEnabled, UnitName's second value is that surname, not a realm: "Snic Pal".
function ns.PlayerName()
	local name, surname = UnitName("player")
	if name and surname and surname ~= "" and RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() then
		local consts = Constants and Constants.CharacterNameSeparatorConsts
		return name .. (consts and consts.CHARACTERNAME_SURNAME_SEPARATOR or " ") .. surname
	end
	return name
end

function ns.CharRecord()
	local key = ns.CharKey()
	if not key then return nil end
	local char = ns.db.chars[key]
	if not char then
		char = { recipes = {} }
		ns.db.chars[key] = char
	end
	char.name = ns.PlayerName()
	char.realm = GetRealmName()
	char.class, char.classFile = UnitClass("player")
	char.faction = UnitFactionGroup and UnitFactionGroup("player") or char.faction -- the Recipes list skips the other side's vendors
	return char
end

-- Characters left out on the Options tab: db.ui.excludedChars[key] = true, the key Syndicator's "Name-Realm" for the
-- character and the GUID of each record of it here (Stock.SetLeftOut). Their recipes and stock count nowhere. The
-- character you're playing always counts: its bags are what you craft from.
function ns.CharExcluded(key)
	local excluded = ns.db.ui.excludedChars
	if key == nil or excluded == nil or key == ns.CharKey() then return false end
	if excluded[key] then return true end
	-- A record made after the tick (Forever can give a character a new GUID) still matches by its Syndicator name.
	local char = ns.db.chars[key]
	return char ~= nil and char.syndicatorKey ~= nil and excluded[char.syndicatorKey] == true
end

-- A character's name for showing: its full name (ns.CharName, Data.lua), with its class when another record has the
-- same name (an old record of a character Forever gave a new GUID).
function ns.CharLabel(key)
	local char = key and ns.db.chars[key]
	if not char then return "Unknown" end
	local name = ns.CharName and ns.CharName(key) or char.name
	for otherKey in pairs(ns.db.chars) do
		if otherKey ~= key and (ns.CharName and ns.CharName(otherKey) or ns.db.chars[otherKey].name) == name then
			return ("%s (%s)"):format(name or "?", char.class or char.realm or "?")
		end
	end
	return name or "?"
end

---------------------------------------------------------------------------
-- Formatting
---------------------------------------------------------------------------

-- "1 item", "2 items": the count with the right form of the word.
function ns.Plural(count, one, many)
	return ("%d %s"):format(count, count == 1 and one or many)
end

-- An on/off option that's on unless the player turned it off.
function ns.Option(key)
	return ns.db.ui[key] ~= false
end

function ns.SetOption(key, on)
	ns.db.ui[key] = on and true or false
end

-- "{item} x{count}" with { item = ..., count = ... }: each {word} that has a value is replaced, others are left.
function ns.Fill(template, values)
	return (template:gsub("{(%a+)}", function(word) return values[word] end))
end

-- A message the player wrote for chat: trimmed, cut to maxLength bytes, and without "|", which starts the game's colour
-- and link codes and makes the chat box refuse a line when it's used wrongly.
function ns.CleanChatText(text, maxLength)
	text = tostring(text or ""):gsub("|", ""):gsub("%s+", " "):match("^%s*(.-)%s*$")
	if #text <= maxLength then return text end
	-- Cut at a whole character: a letter outside English takes several bytes, and half of one isn't valid chat.
	local cut = maxLength
	while cut > 0 and text:byte(cut + 1) >= 128 and text:byte(cut + 1) < 192 do cut = cut - 1 end
	return (text:sub(1, cut):gsub("%s+$", ""))
end

-- Whether the auction house window is open.
function ns.AuctionHouseOpen()
	return AuctionHouseFrame ~= nil and AuctionHouseFrame:IsShown()
end

function ns.Money(copper)
	if not copper then return "?" end
	-- The sign after rounding: an average loss of a fraction of a copper is 0c, not -0c.
	local sign = copper <= -0.5 and "-" or ""
	copper = math.floor(math.abs(copper) + 0.5)
	local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
	if g > 0 then return ("%s%dg %02ds"):format(sign, g, s) end
	if s > 0 then return ("%s%ds %02dc"):format(sign, s, c) end
	return ("%s%dc"):format(sign, c)
end
