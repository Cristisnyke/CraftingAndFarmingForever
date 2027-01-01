-- Crafting and Farming Forever :: Queue
-- The shared craft queue, the plan derived from it and the Craft Next action.

local addonName, ns = ...

local Queue = {}
ns.Queue = Queue
local Recipes = ns.Recipes

-- Price check: a crafted item listed above max % of its material cost is flagged "check price" (profit still counts
-- the listing).
Queue.PRICE_CAP_DEFAULT_MAX = 400
Queue.PRICE_CAP_LIMIT = 10000

function Queue.PriceCapPercent()
	return ns.db.ui.priceCapMax or Queue.PRICE_CAP_DEFAULT_MAX
end

-- At least 100% (the cost itself).
function Queue.SetPriceCapPercent(max)
	ns.db.ui.priceCapMax = math.max(100, math.min(Queue.PRICE_CAP_LIMIT, math.floor(max)))
end

-- Nil when the player turned the check off.
function Queue.PriceCap()
	if not ns.Option("priceCap") then return nil end
	return { max = Queue.PriceCapPercent() / 100 }
end

-- Materials the player always buys instead of crafting them (the cross on a sub-craft row), for every character.
function Queue.AlwaysBuy(itemID) return ns.db.alwaysBuy[itemID] == true end

function Queue.SetAlwaysBuy(itemID, on)
	ns.db.alwaysBuy[itemID] = on and true or nil
	ns.InvalidateProfit()
	ns.RequestPlan()
	ns.UI.Refresh("profit")
	ns.UI.Refresh("restock")
end

-- { itemID, ... } by name, for the list at the end of the Queue tab.
function Queue.AlwaysBought()
	local list = {}
	for itemID in pairs(ns.db.alwaysBuy) do list[#list + 1] = itemID end
	table.sort(list, function(a, b)
		local left, right = ns.Items.Name(a) or "", ns.Items.Name(b) or ""
		if left ~= right then return left < right end
		return a < b
	end)
	return list
end

-- Copper each craft of a sub-craft must save over buying, or it's bought. 0 = any saving will do.
function Queue.MinSaving() return ns.db.ui.minSaving or 0 end

function Queue.SetMinSaving(copper)
	copper = math.max(0, math.floor(copper))
	ns.db.ui.minSaving = copper > 0 and copper or nil
end

local function NewContext()
	return ns.Planner.NewContext({
		recipes = ns.db.recipes,
		known = Recipes.KnownMap(),
		ahPrice = ns.Prices.AH,
		ahDepth = ns.Depth.Of,
		vendorPrice = ns.Prices.Vendor,
		alwaysBuy = Queue.AlwaysBuy,
		minSaving = Queue.MinSaving(),
		ownStock = ns.Stock.Loose,
		wornStock = ns.Stock.Worn,
		bankStock = ns.Stock.Bank,
		mailStock = ns.Stock.Mail,
		altStock = ns.Stock.Alts,
		stackSize = ns.Items.StackSize,
		toolItems = Recipes.ToolItems,
		stationItems = Recipes.StationItems,
		campfireItems = Recipes.CampfireItems,
		campPlaced = Recipes.CampPlaced,
		campState = Recipes.CampState,
		craftSeconds = function(recipeID) return Queue.CraftSeconds(recipeID) end,
		crafter = Recipes.Crafter,
		-- The plan is for the logged-in character: other characters' queued crafts are theirs to do.
		me = ns.CharKey(),
		knows = Recipes.Knows,
		cooldown = Recipes.Cooldown,
		hasCooldown = Recipes.HasCooldown,
		gatherKind = Recipes.GatherKind,
		canGather = Recipes.CanGather,
		charName = ns.CharName, -- full names, as Syndicator's alt stock names them
		ahCut = ns.AHCut(),
		priceCap = Queue.PriceCap(),
		normalPrice = ns.Prices.Normal,
		postage = ns.Seller.Postage,
		extraYield = function(recipe) return (ns.Legacy.ExtraYield(recipe)) end,
	})
end
ns.NewContext = NewContext

---------------------------------------------------------------------------
-- Plan
---------------------------------------------------------------------------

-- Same fields as Planner.BuildPlan's, so nothing reading it before the first build trips over a missing table.
ns.plan = { crafts = {}, buy = {}, vendor = {}, fetch = {}, bank = {}, mail = {}, farm = {}, smelt = {}, cost = 0,
	elsewhere = {}, paid = {}, deep = {}, thin = {}, compare = {}, camp = {}, campItems = {} }
ns.farmPlan = ns.plan
ns.totals = { revenue = 0, cost = 0, net = 0, counted = 0, excluded = 0, entries = {}, bound = 0, boundCost = 0, boundEntries = {}, capped = {}, spiked = {} }

-- recipeID -> crafts finished since the plan was last built. The rebuild waits a moment, and a batch's next cast
-- often starts before it, so craft progress takes these off the plan's count.
local craftedSinceBuild = {}

-- What a queued writ or crate needs, each: the writ and the item it wants, or the crate and one bundle. Returns the
-- items for the planner ({ itemID, count, buy = true for the writ or crate itself }), or nil when it isn't known
-- any more.
function Queue.WantedItems(ctx, want)
	if want.kind == "writ" then
		local writ = ns.Writs.ByID(want.id)
		if not writ then return nil end
		local items = { { writ.id, 1, buy = true } }
		if writ.item then table.insert(items, { writ.item, writ.count }) end
		return items
	end
	local crate = ns.Crates.ByID(want.id)
	if not crate then return nil end
	local fill = ns.Crates.Fill(ctx, crate, want.qty)
	return { { crate.id, 1, buy = true }, { fill.item, fill.count } }, fill
end

local function Wanted(ctx)
	local list = {}
	-- Backwards, as an entry for a writ or crate this version no longer knows is dropped: it could never be planned.
	for index = #ns.db.wanted, 1, -1 do
		local want = ns.db.wanted[index]
		local items = (tonumber(want.qty) or 0) > 0 and Queue.WantedItems(ctx, want)
		if items then
			table.insert(list, 1, { qty = want.qty, items = items })
		else
			table.remove(ns.db.wanted, index)
		end
	end
	return list
end

-- Plan check: when the auction house brings new prices (the add-on's own listings check, a price scan, a search of the
-- queue's shopping list), the plan is worked out again once they're all in. Rows whose buying or sub-crafting changed
-- then pulse; when nothing changed the window pulses green: the plan still holds.
-- Shape of a plan for that: units of each item got by buying (purchases waiting in the mail count, so buying what the
-- list says isn't a change) and sub-crafts of each recipe. Keys "i<itemID>" and "r<recipeID>".
local PlanCheck = { SETTLE = 1, id = 0 } -- SETTLE: seconds after the last price comes in before the plan is checked
ns.PlanCheck = PlanCheck

function PlanCheck.Shape(plan)
	local shape = {}
	local function Add(key, count)
		if (count or 0) > 0 then shape[key] = (shape[key] or 0) + count end
	end
	-- Bag runs count the whole queue's mailbox, not this run's share of it: what's bought moves from one to the other.
	for _, list in ipairs({ plan.buy, plan.vendor, plan.stash and plan.stash.mail or plan.mail }) do
		for itemID, count in pairs(list or {}) do Add("i" .. itemID, count) end
	end
	for _, craft in ipairs(plan.crafts or {}) do Add("r" .. craft.recipeID, craft.subCount) end
	return shape
end

-- Keys whose counts differ, as a set, and how many.
function PlanCheck.Diff(before, after)
	local changed, count = {}, 0
	for _, side in ipairs({ before, after }) do
		for key in pairs(side) do
			if not changed[key] and (before[key] or 0) ~= (after[key] or 0) then
				changed[key] = true
				count = count + 1
			end
		end
	end
	return changed, count
end

-- New prices are on their way: remember the plan as it was, once, until the check ends.
function PlanCheck.Begin()
	if PlanCheck.before or ns.db.ui.farmMode or ns.Queue.Count() == 0 then return end
	PlanCheck.id = (PlanCheck.id or 0) + 1
	PlanCheck.before, PlanCheck.ended, PlanCheck.ending = PlanCheck.Shape(ns.plan), nil, nil
	PlanCheck.trimmed, PlanCheck.repicked = nil, nil
end

-- They're in: the plan is worked out again a moment later, when anything still arriving has arrived.
function PlanCheck.End()
	if not PlanCheck.before then return end
	PlanCheck.ended = true
	local id = PlanCheck.id
	C_Timer.After(PlanCheck.SETTLE, function()
		if PlanCheck.id ~= id or not PlanCheck.before then return end
		PlanCheck.ending = true
		ns.InvalidateProfit()
		ns.RequestPlan()
	end)
end

-- After each plan: with the check ended and no listings still being read, a queued restock is decided again at what
-- was read, then the verdict, on the plan that follows from that.
function PlanCheck.AfterBuild()
	if not (PlanCheck.ending and PlanCheck.before) or ns.Depth.Status() then return end
	if not PlanCheck.trimmed then
		PlanCheck.trimmed = true
		-- Not once buying for the queue has started this visit: what's bought is paid for, and a cut would strand it
		-- (#65). Dearer prices from then on are the price watch's to warn about.
		if not ns.db.ui.farmMode and not Queue.PriceWatch.started and ns.Restock.TrimToListings() then
			return ns.RequestPlan()
		end
	end
	if not PlanCheck.repicked then
		PlanCheck.repicked = true
		if Queue.RepickFavor() then return ns.RequestPlan() end
	end
	local before = PlanCheck.before
	PlanCheck.before, PlanCheck.ended, PlanCheck.ending = nil, nil, nil
	if ns.db.ui.farmMode or ns.Queue.Count() == 0 then return end
	local changed, count = PlanCheck.Diff(before, PlanCheck.Shape(ns.plan))
	PlanCheck.result = { at = GetTime(), changed = changed, count = count, pulsed = {} }
	if ns.UI and ns.UI.PlanChecked then ns.UI.PlanChecked(PlanCheck.result) end
end

-- Leaving the auction house halfway through: no verdict on half the prices. One that had ended still comes.
ns.On("AUCTION_HOUSE_CLOSED", function()
	if PlanCheck.ended then return end
	PlanCheck.id = (PlanCheck.id or 0) + 1
	PlanCheck.before, PlanCheck.ending = nil, nil
end)

-- Price watch (#64): a search at the auction house, such as a click on the shopping list, can make a queued craft go
-- bad. The plan check when the auction house opens speaks for itself; after it, every craft that was fine and now
-- isn't is warned about once (UI.PricesWentBad). What this visit bought counts at what it cost, so buying the cheap
-- listings yourself raises nothing. Only at the auction house, and not in Farm It.
local PriceWatch = { bought = {} }
Queue.PriceWatch = PriceWatch

function PriceWatch.Bought(itemID, count, paid)
	if not (ns.AuctionHouseOpen() and itemID and count and count > 0) then return end
	local unit = paid and paid / count
	if not unit then
		local got, buy = PriceWatch.bought[itemID], ns.plan.buy[itemID] or 0
		local rest = ns.plan.deep[itemID] and ns.plan.paid[itemID]
		unit = rest and buy > 0 and rest / buy or ns.Prices.AH(itemID) or (got and got.count > 0 and got.paid / got.count) or 0
	end
	if ns.plan.buy[itemID] then PriceWatch.started = true end
	local got = PriceWatch.bought[itemID] or { count = 0, paid = 0 }
	got.count, got.paid = got.count + count, got.paid + unit * count
	PriceWatch.bought[itemID] = got
end

function PriceWatch.Check(ctx)
	if ns.db.ui.farmMode or not ns.AuctionHouseOpen() then
		PriceWatch.state = nil
		return
	end
	local nets, margins = ns.Planner.QueueNets(ctx, ns.db.queue, ns.plan, PriceWatch.bought)
	-- Results that can't be sold earn nothing either way.
	for index in pairs(nets) do
		if not ns.totals.entries[index] then nets[index] = nil end
	end
	local minProfit, minMargin = ns.Restock.Minimum()
	local state, bad = ns.Planner.WentBad(ns.db.queue, nets, minProfit, PriceWatch.state, margins, minMargin)
	PriceWatch.state = state
	if #bad == 0 or PlanCheck.before or ns.Depth.Status() then return end
	if ns.UI and ns.UI.PricesWentBad then ns.UI.PricesWentBad(bad, nets) end
end

ns.On("AUCTION_HOUSE_CLOSED", function()
	wipe(PriceWatch.bought)
	PriceWatch.state, PriceWatch.started = nil, nil
end)

local function RebuildPlan()
	wipe(craftedSinceBuild)
	local ctx = NewContext()
	local wanted = Wanted(ctx)
	-- Bag space: a run of the queue that fits, kept per character until it's crafted.
	local me = ctx.me or "?"
	local space = ns.Option("bagSpace") and ns.Stock.BagSpace() or nil
	-- Bank alt mode: crafts on their way to the bank alt make room by mail, not through the bank (#54).
	ctx.mailsAway = function(itemID) return ns.Seller.MailsAway(ctx, itemID) end
	ns.plan, ns.db.bagRuns[me] = ns.Planner.SpacePlan(ctx, ns.db.queue, wanted, space, ns.db.bagRuns[me])
	-- Bank alt mode: the crafts to mail to the bank alt, from the bags and the bank.
	ns.plan.send = ns.Seller.Plan(ctx, ns.plan, wanted)
	-- What this character asks its alts for, and what the others ask of it (#40).
	ns.Seller.SaveRequests(ctx.me, ns.plan)
	ns.plan.requests = ns.Seller.Requests(ctx.me)
	ctx.smelting = ns.Farm.Smelting
	-- The farming plan only when Farm It is on: nothing else reads it (#52).
	ns.farmPlan = ns.db.ui.farmMode and ns.Planner.BuildPlan(ctx, ns.db.queue, true, wanted) or ns.plan
	ns.totals = ns.Planner.QueueTotals(ctx, ns.db.queue, ns.Items.CanSellOnAH)
	if ns.Shopping then ns.Shopping.Sync() end
	ns.Depth.CheckWanted()
	if ns.UI then ns.UI.RefreshQueue() end
	ns.Seller.Changed()
	PlanCheck.AfterBuild()
	PriceWatch.Check(ctx)
end

-- The Refresh button: re-reads recipes, item data, prices and stock, rebuilds the plan and the shopping list and
-- redraws the windows. Your auctions can only be re-read at the auction house. Doesn't start a price scan, which
-- takes a while and is limited by the server, so that stays a separate choice.
function ns.RefreshEverything()
	ns.Items.Retry()
	Recipes.Rescan()
	if AuctionHouseFrame and AuctionHouseFrame:IsShown() and C_AuctionHouse.IsThrottledMessageSystemReady() then
		C_AuctionHouse.QueryOwnedAuctions({})
	end
	ns.InvalidateProfit()
	RebuildPlan()
	-- At the auction house: the listings of what the queue buys are read again, fresh or not, also with "Read
	-- listings at the auction house" off, for this visit.
	if ns.AuctionHouseOpen() and not ns.Option("depthCheck") then ns.Depth.manual = true end
	ns.Depth.CheckWanted(true)
	ns.UI.RefreshAll()
end

-- The plan the Queue window and Craft Next follow. The shopping list always uses the buying plan.
function ns.ActivePlan()
	return ns.db.ui.farmMode and ns.farmPlan or ns.plan
end

function ns.ToggleFarmMode()
	ns.db.ui.farmMode = not ns.db.ui.farmMode or nil
	RebuildPlan() -- the farming plan is only built while Farm It is on
	ns.UI.FarmModeChanged()
end

function ns.RequestPlan()
	ns.Debounce("plan", 0.2, RebuildPlan)
end

function ns.OnDataChanged()
	ns.InvalidateProfit()
	ns.RequestPlan()
end

ns.On("BAG_UPDATE_DELAYED", ns.RequestPlan)
ns.On("BANKFRAME_OPENED", ns.RequestPlan)
ns.On("PLAYERBANKSLOTS_CHANGED", ns.RequestPlan)
ns.On("PLAYER_LOGIN", function()
	ns.CharRecord()
	-- Prices change when a scan finishes; stock on alts and auctions change when Syndicator refreshes its caches.
	Auctionator.API.v1.RegisterForDBUpdate(ns.name, function()
		ns.InvalidateProfit()
		ns.RequestPlan()
	end)
	local registry = _G.Syndicator and _G.Syndicator.CallbackRegistry
	if registry and registry.RegisterCallback then
		for _, event in ipairs({ "BagCacheUpdate", "MailCacheUpdate", "AuctionsCacheUpdate" }) do
			pcall(registry.RegisterCallback, registry, event, ns.RequestPlan, ns)
		end
	end
	ns.RequestPlan()
end)

---------------------------------------------------------------------------
-- Queue operations
---------------------------------------------------------------------------

-- Stores the recipe if it was not read yet, so a craft queued right after learning it still plans correctly.
local function EnsureRecipe(recipeID)
	if ns.db.recipes[recipeID] then return true end
	local info = C_TradeSkillUI.GetRecipeInfo(recipeID)
	return Recipes.Read(recipeID, info, Recipes.OpenProfession()) ~= nil
end

function Queue.Add(recipeID, qty)
	qty = math.max(1, math.floor(qty or 1))
	if not EnsureRecipe(recipeID) then
		ns.Say("chatWarnings", "That recipe's data is not available yet. Open its profession and try again.")
		return
	end
	local me = ns.CharKey()
	local char = Recipes.Knows(me, recipeID) and me or Recipes.Crafter(recipeID, me)
	for _, entry in ipairs(ns.db.queue) do
		if entry.recipeID == recipeID and entry.char == char and not entry.restock then
			entry.qty = entry.qty + qty
			ns.RequestPlan()
			return
		end
	end
	table.insert(ns.db.queue, { recipeID = recipeID, qty = qty, char = char })
	ns.RequestPlan()
end

function Queue.Change(index, delta)
	local entry = ns.db.queue[index]
	if not entry then return end
	entry.qty = entry.qty + delta
	if entry.qty <= 0 then table.remove(ns.db.queue, index) end
	ns.RequestPlan()
end

-- Sets an entry to an exact number of crafts, typed in its box. 0 removes it.
function Queue.Set(index, qty)
	local entry = ns.db.queue[index]
	if not entry then return end
	entry.qty = math.max(0, math.floor(qty))
	if entry.qty == 0 then table.remove(ns.db.queue, index) end
	ns.RequestPlan()
end

-- Removes every entry that would lose money at current prices. Worked out afresh, so it can't remove the wrong
-- entries if the queue changed since the window last drew. Returns how many went.
function Queue.RemoveLosing()
	local totals = ns.Planner.QueueTotals(NewContext(), ns.db.queue, ns.Items.CanSellOnAH)
	local removed = 0
	for index = #ns.db.queue, 1, -1 do
		local net = totals.entries[index]
		if net and net < 0 then
			table.remove(ns.db.queue, index)
			removed = removed + 1
		end
	end
	if removed > 0 then ns.RequestPlan() end
	return removed
end

function Queue.Remove(index)
	table.remove(ns.db.queue, index)
	ns.RequestPlan()
end

function Queue.Clear()
	wipe(ns.db.queue)
	wipe(ns.db.wanted)
	ns.db.favorGoal = nil
	ns.RequestPlan()
end

-- Everything queued: crafts, and the writs and crates queued from their tabs.
function Queue.Count()
	return #ns.db.queue + #ns.db.wanted
end

-- True when the queue holds writs and nothing else (no crafts, no crates).
function Queue.OnlyWrits()
	if #ns.db.queue > 0 or #ns.db.wanted == 0 then return false end
	for _, want in ipairs(ns.db.wanted) do
		if want.kind ~= "writ" then return false end
	end
	return true
end

---------------------------------------------------------------------------
-- Queued writs and crates: db.wanted[i] = { kind = "writ" or "crate", id = its item, qty }. They aren't crafts, so
-- they live beside the craft queue; the plan gets the writ or crate and what it needs like any other material.
---------------------------------------------------------------------------

local function WantedIndex(kind, id)
	for index, want in ipairs(ns.db.wanted) do
		if want.kind == kind and want.id == id then return index, want end
	end
end

-- How many of a writ or crate are queued.
function Queue.WantedCount(kind, id)
	local _, want = WantedIndex(kind, id)
	return want and want.qty or 0
end

function Queue.Want(kind, id, qty)
	qty = math.max(1, math.floor(qty or 1))
	local _, want = WantedIndex(kind, id)
	if want then
		want.qty = want.qty + qty
	else
		table.insert(ns.db.wanted, { kind = kind, id = id, qty = qty })
	end
	ns.RequestPlan()
end

-- Sets a queued writ or crate to an exact amount. 0 removes it.
function Queue.SetWanted(index, qty)
	local want = ns.db.wanted[index]
	if not want then return end
	want.qty = math.max(0, math.floor(qty))
	-- Taken below what a favor goal put there: the goal keeps only what's left of it.
	if want.favor and want.qty < want.favor then want.favor = want.qty > 0 and want.qty or nil end
	if want.qty == 0 then table.remove(ns.db.wanted, index) end
	Queue.FavorGoalLeft()
	ns.RequestPlan()
end

-- Takes queued writs or crates off by kind and item (the Writs and Crates tabs' -): never below 0.
function Queue.Unwant(kind, id, qty)
	local index, want = WantedIndex(kind, id)
	if want then Queue.SetWanted(index, want.qty - math.max(1, math.floor(qty or 1))) end
end

function Queue.ChangeWanted(index, delta)
	local want = ns.db.wanted[index]
	if want then Queue.SetWanted(index, want.qty + delta) end
end

-- One done (a crate filled, a writ handed in): it comes off the queue by itself. A crate filled for a favor goal
-- takes its favor off the goal.
local function WantedDone(kind, id)
	local index, want = WantedIndex(kind, id)
	if not index then return end
	local goal = ns.db.favorGoal
	if kind == "crate" and goal and want.favor then
		local crate = ns.Crates.ByID(id)
		goal.target = goal.target - ns.Crates.Favor(crate)
		want.favor = want.favor > 1 and want.favor - 1 or nil
		if goal.target <= 0 then ns.db.favorGoal = nil end
	end
	Queue.ChangeWanted(index, -1)
end

---------------------------------------------------------------------------
-- Favor goal: crates queued to earn a typed amount of Merchant's Favor, the cheapest mix (Planner.FavorMix). Each
-- crate entry it queued carries want.favor = how many of it are the goal's; a crate queued by hand on top keeps its
-- own. After a listings check at the auction house the mix is picked again at what was read (Queue.RepickFavor).
---------------------------------------------------------------------------

-- Takes the goal's crates off the queue, leaving any queued by hand.
local function DropFavorCrates()
	for index = #ns.db.wanted, 1, -1 do
		local want = ns.db.wanted[index]
		if want.favor then
			want.qty, want.favor = want.qty - want.favor, nil
			if want.qty <= 0 then table.remove(ns.db.wanted, index) end
		end
	end
end

local function QueueMix(mix)
	DropFavorCrates()
	for _, pick in ipairs(mix.crates) do
		local _, want = WantedIndex("crate", pick.crate.id)
		if want then
			want.qty = want.qty + pick.count
		else
			want = { kind = "crate", id = pick.crate.id, qty = pick.count }
			table.insert(ns.db.wanted, want)
		end
		want.favor = pick.count
	end
end

-- The goal is dropped once none of its crates are left on the queue.
function Queue.FavorGoalLeft()
	if not ns.db.favorGoal then return end
	for _, want in ipairs(ns.db.wanted) do
		if want.favor then return end
	end
	ns.db.favorGoal = nil
end

-- Queues the cheapest crates for target favor, in place of an earlier goal's. Returns the mix, nil when none reaches it.
function Queue.SetFavorGoal(target)
	local mix = ns.Crates.FavorMix(target)
	if not mix then return nil end
	QueueMix(mix)
	ns.db.favorGoal = { target = target }
	ns.RequestPlan()
	return mix
end

function Queue.ClearFavorGoal()
	DropFavorCrates()
	ns.db.favorGoal = nil
	ns.RequestPlan()
end

-- After a listings check: the goal's mix worked out again at the listings read. True when it changed the queue.
function Queue.RepickFavor()
	local goal = ns.db.favorGoal
	if not goal then return false end
	local mix = ns.Crates.FavorMix(goal.target)
	if not mix then return false end
	-- Unchanged: every crate of the mix queued for the goal in the same count, and no other goal crate left over.
	local queued = {}
	for _, want in ipairs(ns.db.wanted) do
		if want.favor then queued[want.id] = want.favor end
	end
	local same = true
	for _, pick in ipairs(mix.crates) do
		if queued[pick.crate.id] ~= pick.count then same = false end
		queued[pick.crate.id] = nil
	end
	if same and next(queued) == nil then return false end
	QueueMix(mix)
	local texts = {}
	for _, pick in ipairs(mix.crates) do
		texts[#texts + 1] = ("%dx %s"):format(pick.count, ns.Crates.Name(pick.crate) or "?")
	end
	ns.Say("chatPlan", ("Favor goal picked again at what the crates and materials really cost: %s, %s for %d favor.")
		:format(table.concat(texts, ", "), ns.Money(math.max(0, mix.cost)), mix.favor))
	return true
end

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
	if unit ~= "player" or (issecretvalue and issecretvalue(spellID)) or type(spellID) ~= "number" then return end
	local crate = ns.db and ns.Crates.BySpell(spellID)
	if crate then WantedDone("crate", crate.id) end
end)

ns.On("QUEST_TURNED_IN", function(questID)
	if type(questID) ~= "number" or not ns.db then return end
	local writ = ns.Writs.ByQuest(questID)
	if writ then WantedDone("writ", writ.id) end
end)

---------------------------------------------------------------------------
-- Price quotes
---------------------------------------------------------------------------

Queue.QUOTE_MARGIN_MAX = 1000

-- {item} is the link, {count} the items made, {price} the whole order's price. The player can write their own on
-- the Options tab.
Queue.DEFAULT_QUOTE_TEXT = "{item} x{count}: {price}"
Queue.QUOTE_TEXT_MAX = 150

function Queue.QuoteTemplate()
	return ns.db.ui.quoteText or Queue.DEFAULT_QUOTE_TEXT
end

function Queue.SetQuoteTemplate(text)
	text = ns.CleanChatText(text, Queue.QUOTE_TEXT_MAX)
	ns.db.ui.quoteText = (text ~= "" and text ~= Queue.DEFAULT_QUOTE_TEXT) and text or nil
end

-- The quote margin in percent, set on the Options tab.
function Queue.QuoteMargin()
	return ns.db.ui.quoteMargin or 10
end

function Queue.SetQuoteMargin(percent)
	ns.db.ui.quoteMargin = math.max(0, math.min(Queue.QUOTE_MARGIN_MAX, math.floor(percent)))
end

-- What a craft is called in a whisper: a clickable link where the client has one, otherwise the name.
local function QuoteLabel(recipeID, recipe)
	if recipe.o then
		local name, link = C_Item.GetItemInfo(recipe.o)
		return link or name or recipe.n or "Item"
	end
	local link = C_TradeSkillUI.GetRecipeLink and C_TradeSkillUI.GetRecipeLink(recipeID)
	return link or recipe.n or "Craft"
end

-- The price for the whole order: material cost of every craft at current prices, plus the margin, rounded to
-- whole copper. Also the material cost on its own. Nil if a material has no price.
function Queue.QuotePrice(recipeID, crafts)
	local cost = ns.Planner.RecipeCost(NewContext(), recipeID)
	if not cost then return nil end
	cost = cost * math.max(1, crafts or 1)
	return math.floor(cost * (1 + Queue.QuoteMargin() / 100) + 0.5), cost
end

-- "[Healing Potion] x20: 5g 20s" for the whole order, or the player's own wording. The count is items made, so a recipe that makes 5 queued
-- twice says x10. Nil if a material has no price.
function Queue.QuoteText(recipeID, crafts)
	local recipe = ns.db.recipes[recipeID]
	if not recipe then return nil end
	crafts = math.max(1, crafts or 1)
	local price = Queue.QuotePrice(recipeID, crafts)
	if not price then return nil end
	return ns.Fill(Queue.QuoteTemplate(),
		{ item = QuoteLabel(recipeID, recipe), count = crafts * (recipe.qmin or 1), price = ns.Money(price) })
end

---------------------------------------------------------------------------
-- Restock
---------------------------------------------------------------------------

local Restock = {}
ns.Restock = Restock

local function DefaultGoal(itemID)
	local stackable = ns.Items.IsStackable(itemID)
	if stackable == nil then return nil end
	return stackable and ns.db.restock.stackGoal or ns.db.restock.singleGoal
end

-- Smart goals: the default, moved by the item's own sales (Planner.SmartGoal). Kept for a moment, as every row asks.
-- Nothing in one depends on your gold but the cap at the end, so it holds still through a shopping trip.
local SMART_SECONDS = 5
local smartGoals, smartAt = {}, 0
local budgetCache -- see FitToGold

function Restock.SmartOn()
	return ns.Option("smartRestock")
end

-- How eagerly smart goals stock up, cautious to aggressive, in percent.
function Restock.SmartLevel()
	return ns.db.restock.smartLevel or ns.Planner.SMART.LEVEL * 100
end

-- Gold a restock leaves alone, in copper.
Restock.KEEP_MAX = 9999999999
function Restock.KeepGold()
	return ns.db.restock.keepCopper or ns.Planner.RESTOCK_KEEP
end

-- Crafts needing a camp station are made in batches: up to the goal times this once stock falls under the goal.
Restock.BATCH_DEFAULT, Restock.BATCH_MAX = 3, 20
function Restock.StationBatch()
	return ns.db.restock.stationBatch or Restock.BATCH_DEFAULT
end

function Restock.SetStationBatch(times)
	ns.db.restock.stationBatch = math.max(1, math.min(Restock.BATCH_MAX, math.floor(times)))
	budgetCache = nil
end

function Restock.SetKeepGold(copper)
	ns.db.restock.keepCopper = math.max(0, math.min(Restock.KEEP_MAX, math.floor(copper)))
	budgetCache = nil
end

function Restock.SetSmartLevel(percent)
	local smart = ns.Planner.SMART
	percent = math.floor(percent / 10 + 0.5) * 10
	ns.db.restock.smartLevel = math.max(smart.LEVEL_MIN * 100, math.min(smart.LEVEL_MAX * 100, percent))
	smartGoals = {}
end

function Restock.ForgetSmart()
	smartGoals = {}
	budgetCache = nil
end

-- What posting one unit costs in deposit: what its last post paid, else a guess from what a vendor pays for it (15%
-- for the shortest auction, more for longer ones in step with their length; a little high rather than low).
local DEPOSIT_SHARE = 0.15
function Restock.Deposit(itemID)
	local known = ns.Sales.Deposit(itemID)
	if known then return known end
	local sell = ns.Items.SellPrice(itemID)
	if not sell or sell <= 0 then return 0 end
	local hours = ns.Sales.DurationHours(ns.db.restock.duration)
	return math.ceil(sell * DEPOSIT_SHARE * hours / ns.Sales.DurationHours(1))
end

local function SmartGoal(itemID)
	local base = DefaultGoal(itemID)
	if not base then return nil end
	local now = GetTime()
	if now - smartAt > SMART_SECONDS then smartGoals, smartAt = {}, now end
	local cached = smartGoals[itemID]
	if cached and cached.base == base then return cached.goal, cached.info end
	local name = ns.Items.Name(itemID)
	local days = ns.Sales.History(name, ns.Planner.SMART.WINDOW)
	-- The time a stock has to last: between your restocks, or one auction's length until those are known.
	local gap = ns.Sales.RestockGap()
	local unitCost, sale = ns.Sales.CraftUnit(itemID), ns.Prices.AH(itemID)
	local profit = unitCost and sale and sale > 0 and sale * (1 - ns.AHCut()) - unitCost or nil
	local goal, info = ns.Planner.SmartGoal({
		base = base, days = days,
		gap = gap or ns.Sales.DurationHours(ns.db.restock.duration) / 24, gapKnown = gap ~= nil,
		margin = ns.Planner.SmartMargin(profit, ns.Sales.Deposit(itemID)), profit = profit,
		unsettled = ns.Sales.RunningAge(name),
		unitCost = unitCost, gold = GetMoney(), deposit = Restock.Deposit(itemID),
		costOf = function(units) return ns.Sales.CraftCost(itemID, units) end,
		pair = ns.Items.SoldInPairs(itemID),
		level = Restock.SmartLevel() / 100,
	})
	info.base = base
	smartGoals[itemID] = { base = base, goal = goal, info = info }
	return goal, info
end

-- The goal an item has without one of its own: smart when that's on, else the default for its kind. With a smart
-- goal comes what it's based on.
local function AutoGoal(itemID)
	if Restock.SmartOn() then return SmartGoal(itemID) end
	return DefaultGoal(itemID)
end

function Restock.Goal(itemID)
	return ns.db.restock.goals[itemID] or (AutoGoal(itemID))
end

-- The goal without the limit your gold puts on a smart goal. That limit is for deciding what to craft; what's already
-- made or queued is posted and kept by this one, or spending gold on materials would shrink the goal under it.
function Restock.FullGoal(itemID)
	local own = ns.db.restock.goals[itemID]
	if own then return own end
	local goal, info = AutoGoal(itemID)
	return info and info.full or goal
end

Restock.DefaultGoal = AutoGoal

-- What a smart goal is based on (see Planner.SmartGoal, plus base), or nil when the item's goal isn't smart.
function Restock.SmartInfo(itemID)
	if ns.db.restock.goals[itemID] ~= nil or not Restock.SmartOn() then return nil end
	return (select(2, SmartGoal(itemID)))
end

-- True when the player set this item's goal; false when it follows the default for its kind.
function Restock.IsCustom(itemID)
	return ns.db.restock.goals[itemID] ~= nil
end

function Restock.ResetGoal(itemID)
	ns.db.restock.goals[itemID] = nil
end

-- Stores a goal for one item. Matching the default clears it, so the item keeps following the default.
function Restock.SetGoal(itemID, goal)
	goal = math.max(0, goal)
	ns.db.restock.goals[itemID] = goal ~= (AutoGoal(itemID)) and goal or nil
end

-- How many of an item the Restocking tab keeps on the auction house at once (#53): the player's own number when it's
-- under the goal, else the goal. The rest of the stock waits in bags or bank, so a big batch can be posted bit by bit.
function Restock.PostUpTo(itemID)
	local goal = Restock.FullGoal(itemID)
	local own = ns.db.restock.postUpTo[itemID]
	return own and math.min(own, goal) or goal
end

-- The player's own "post up to" number, or nil.
function Restock.OwnPostUpTo(itemID)
	return ns.db.restock.postUpTo[itemID]
end

-- nil, or a number not under the goal, clears it: the item posts up to its goal again.
function Restock.SetPostUpTo(itemID, units)
	units = units and math.max(0, math.floor(units)) or nil
	if units and units >= Restock.FullGoal(itemID) then units = nil end
	ns.db.restock.postUpTo[itemID] = units
end

-- Items left out of restocking until /reload or logout (Skip on a Restock row): their goal counts as 0 for the
-- restock, so Queue restock adds none and takes queued restock crafts of them off. Not saved on purpose.
local skipped = {}

function Restock.Skipped(itemID)
	return skipped[itemID] == true
end

function Restock.SetSkipped(itemID, on)
	skipped[itemID] = on and true or nil
end

-- The part of a restock Queue restock adds, in percent (#60): 25, 50, 75 or 100.
Restock.SHARES = { 100, 75, 50, 25 }
function Restock.Share()
	local share = ns.db.ui.restockShare
	for _, allowed in ipairs(Restock.SHARES) do
		if share == allowed then return share end
	end
	return 100
end

function Restock.SetShare(percent)
	ns.db.ui.restockShare = percent ~= 100 and percent or nil
end

-- Which Restock section an item's row goes in (#60): "skipped" when you set its goal to 0 or skip it with the X,
-- "below" when it earns less than your minimum profit, else "main" (paused smart goals stay there).
function Restock.Section(row)
	if skipped[row.itemID] or (ns.db.restock.goals[row.itemID] == 0) then return "skipped" end
	if row.below then return "below" end
	return "main"
end

-- Units already planned by entries the user queued by hand, by item; and what an earlier restock still has on the
-- queue: units and crafts by item. A queued restock is committed (see Planner.RestockRows).
local function QueuedUnits()
	local manual, units, crafts = {}, {}, {}
	for _, entry in ipairs(ns.db.queue) do
		local recipe = ns.db.recipes[entry.recipeID]
		if recipe and recipe.o then
			local made = entry.qty * (recipe.qmin or 1)
			if entry.restock then
				units[recipe.o] = (units[recipe.o] or 0) + made
				crafts[recipe.o] = (crafts[recipe.o] or 0) + entry.qty
			else
				manual[recipe.o] = (manual[recipe.o] or 0) + made
			end
		end
	end
	return manual, units, crafts
end

-- The last fit of a restock to your gold, reused while nothing it depends on changed: every redraw asks.
local BUDGET_SECONDS = 10

-- A queued restock decided again at the auction house. The Restock tab picks crafts at each material's cheapest
-- listing; once they're on the queue and the listings of what it buys have been read, restock entries that don't earn
-- the minimum profit at what their materials really average are cut (Planner.RestockTrim). What was kept is
-- remembered for a while, so the Restock tab doesn't offer the cut crafts straight back at the cheapest prices.
Restock.CUT_SECONDS = 60 * 60

-- The crafts of a recipe a restock may have on the queue since it was last cut; nil when it wasn't cut lately.
function Restock.CutTo(recipeID)
	local cuts = ns.db.restock.cuts
	local cut = cuts and cuts[recipeID]
	if not cut then return nil end
	if time() - cut.at > Restock.CUT_SECONDS then
		cuts[recipeID] = nil
		return nil
	end
	return cut.kept
end

-- Rows offering more crafts of a recipe than its last cut kept are held to that: row.dear = what it asked for.
local function HoldToCuts(rows)
	for _, row in ipairs(rows) do
		local kept = row.crafts > 0 and Restock.CutTo(row.recipeID)
		if kept then
			local allowed = math.max(0, kept - (row.queued or 0))
			if row.crafts > allowed then row.dear, row.crafts = row.crafts, allowed end
		end
	end
	ns.Planner.SortRestock(rows)
end

-- The least a restock craft must earn: copper, and a share of its cost (nil = none set). Both must be met.
function Restock.Minimum()
	local restock = ns.db.restock
	return restock.minProfitSilver * 100, restock.minProfitPercent and restock.minProfitPercent / 100 or nil
end

-- Cuts the queue's restock entries to what still earns the minimum profit at the listings read. Returns true when
-- anything was cut.
function Restock.TrimToListings()
	local hasRestock = false
	for _, entry in ipairs(ns.db.queue) do
		if entry.restock then hasRestock = true end
	end
	if not hasRestock then return false end
	-- Costed for all characters at once, like the Restock tab: an alt's crafts need buying for too.
	local all = {}
	for key, value in pairs(NewContext()) do all[key] = value end
	all.me = nil
	local cuts = ns.Planner.RestockTrim(all, ns.db.queue, Restock.Minimum())
	if #cuts == 0 then return false end
	local queue, texts = ns.db.queue, {}
	ns.db.restock.cuts = ns.db.restock.cuts or {}
	for index = #cuts, 1, -1 do
		local cut = cuts[index]
		local entry = queue[cut.index]
		if cut.to > 0 then entry.qty = cut.to else table.remove(queue, cut.index) end
		local recipe = ns.db.recipes[cut.recipeID]
		local name = recipe and recipe.o and ns.Items.Name(recipe.o) or recipe and recipe.n or "?"
		table.insert(texts, 1, ("%s %d -> %s"):format(name, cut.from, cut.to > 0 and cut.to or "none"))
	end
	-- What the restock keeps of each recipe it cut, across characters.
	for _, cut in ipairs(cuts) do
		local kept = 0
		for _, entry in ipairs(queue) do
			if entry.restock and entry.recipeID == cut.recipeID then kept = kept + entry.qty end
		end
		ns.db.restock.cuts[cut.recipeID] = { kept = kept, at = time() }
	end
	ns.Say("chatPlan", ("Restock decided again at what the materials really cost on the auction house: %s. The rest wouldn't "
		.. "earn your minimum profit."):format(table.concat(texts, ", ")))
	return true
end

-- With smart restocking on, a restock your gold can't pay for is cut to the part that earns the most for its
-- materials (Planner.RestockBudget). Returns what that found, or nil.
local function FitToGold(all, rows)
	if not Restock.SmartOn() then return nil end
	local manual, parts = {}, { tostring(GetMoney()), "k" .. Restock.KeepGold(), "d" .. ns.Depth.version }
	for _, entry in ipairs(ns.db.queue) do
		manual[#manual + 1] = entry
		parts[#parts + 1] = "q" .. entry.recipeID .. "x" .. entry.qty
	end
	for _, row in ipairs(rows) do
		row.deposit = Restock.Deposit(row.itemID)
		if row.crafts > 0 then parts[#parts + 1] = row.recipeID .. "x" .. row.crafts end
		if (row.holds or 0) > 0 then parts[#parts + 1] = row.itemID .. "h" .. row.holds .. "d" .. row.deposit end
	end
	local signature = table.concat(parts, ",")
	local cache = budgetCache
	if cache and cache.signature == signature and GetTime() - cache.at < BUDGET_SECONDS then
		for _, row in ipairs(rows) do
			local fit = cache.crafts[row.recipeID]
			if fit then row.wanted, row.crafts = row.crafts, fit end
		end
		return cache.info
	end
	local info = ns.Planner.RestockBudget(all, rows, manual, GetMoney(), Restock.KeepGold())
	cache = { signature = signature, at = GetTime(), info = info, crafts = {} }
	for _, row in ipairs(rows) do
		if row.wanted then cache.crafts[row.recipeID] = row.crafts end
	end
	budgetCache = cache
	return info
end

-- The rows, how the restock fits your gold (see Planner.RestockBudget; nil when that's off or nothing is needed) and
-- the camp station it uses (Planner.RestockStations; nil when no row needs one).
function Restock.Rows()
	local queued, units, crafts = QueuedUnits()
	local ctx = NewContext()
	local minProfit, minMargin = Restock.Minimum()
	local rows = ns.Planner.RestockRows(ctx, {
		isSellable = ns.Items.CanSellOnAH,
		goal = function(itemID) return skipped[itemID] and 0 or Restock.Goal(itemID) end,
		stock = function(itemID) -- units kept for yourself aren't for sale (#39)
			local onAH, owned = ns.Stock.ForRestock(itemID)
			return onAH, math.max(0, owned - ns.Seller.Kept(itemID))
		end,
		queued = function(itemID) return queued[itemID] or 0 end,
		committed = function(itemID) return units[itemID] or 0, crafts[itemID] or 0 end,
		fullGoal = function(itemID) return skipped[itemID] and 0 or Restock.FullGoal(itemID) end,
		minProfit = minProfit,
		minMargin = minMargin,
		stationBatch = Restock.StationBatch(),
		keepBelow = true,
		share = Restock.Share() / 100,
	})
	-- Costed for all characters at once: an alt's crafts need buying for too.
	local all = {}
	for key, value in pairs(ctx) do all[key] = value end
	all.me = nil
	HoldToCuts(rows)
	-- A skipped item was restocked as goal 0; its row still shows the goal it keeps.
	for _, row in ipairs(rows) do
		if skipped[row.itemID] then row.goal = Restock.Goal(row.itemID) end
	end
	-- One camp station an hour, standing 15 minutes: only the best one's crafts, as many as fit.
	local camp = ns.Planner.RestockStations(all, rows, ns.db.queue)
	if camp then ns.Planner.SortRestock(rows) end
	return rows, FitToGold(all, rows), camp
end

-- How long these restock rows take to craft, sub-crafts included (Planner.RestockTime), for every character. Reused
-- for a while like the gold fit, since the slider asks on every step. Returns seconds, row crafts, all crafts.
local timeCache
function Restock.CraftTime(rows)
	local parts = { "d" .. ns.Depth.version }
	for _, row in ipairs(rows) do
		parts[#parts + 1] = row.recipeID .. "x" .. row.crafts .. "q" .. (row.queued or 0) .. "t" .. (row.trim or 0)
	end
	local signature = table.concat(parts, ",")
	local cache = timeCache
	if cache and cache.signature == signature and GetTime() - cache.at < BUDGET_SECONDS then
		return cache.seconds, cache.direct, cache.count
	end
	local ctx = NewContext()
	ctx.me = nil
	local seconds, direct, count = ns.Planner.RestockTime(ctx, rows, Queue.CraftSeconds)
	timeCache = { signature = signature, at = GetTime(), seconds = seconds, direct = direct, count = count }
	return seconds, direct, count
end

-- Brings the queue's restock entries in line with these rows: adds the crafts a row still needs (merged into a
-- restock entry of the same recipe and character) and takes off what a row says is too many now (row.trim). Nothing
-- else is removed: a restock already queued may have been shopped for. Hand-queued entries aren't touched.
-- New crafts are added grouped by profession, so one trip to a station does them all. Returns the items changed.
function Restock.Apply(rows)
	local queue = ns.db.queue
	local order, changed = {}, 0
	for index, row in ipairs(rows) do
		local trim = row.trim or 0
		for at = #queue, 1, -1 do
			if trim <= 0 then break end
			local entry = queue[at]
			local recipe = ns.db.recipes[entry.recipeID]
			if entry.restock and recipe and recipe.o == row.itemID then
				local cut = math.min(trim, entry.qty)
				entry.qty, trim = entry.qty - cut, trim - cut
				if entry.qty <= 0 then table.remove(queue, at) end
			end
		end
		if row.crafts > 0 then
			local recipe = ns.db.recipes[row.recipeID]
			order[#order + 1] = { row = row, p = recipe and recipe.p or 0, index = index }
		end
		if row.crafts > 0 or row.trim then changed = changed + 1 end
	end
	table.sort(order, function(a, b)
		if a.p ~= b.p then return a.p < b.p end
		return a.index < b.index
	end)
	for _, item in ipairs(order) do
		local row = item.row
		local char = Recipes.Crafter(row.recipeID, ns.CharKey())
		local merged
		for _, entry in ipairs(queue) do
			if entry.restock and entry.recipeID == row.recipeID and entry.char == char then
				entry.qty, merged = entry.qty + row.crafts, true
				break
			end
		end
		if not merged then
			table.insert(queue, { recipeID = row.recipeID, qty = row.crafts, char = char, restock = true })
		end
	end
	ns.RequestPlan()
	return changed
end

-- Crafts of a recipe this character still has to make as a material for another craft (its plan entry's subCount),
-- less those made since the plan was built.
local function MaterialCraftsLeft(recipeID, me)
	for _, craft in ipairs(ns.ActivePlan().crafts) do
		if craft.recipeID == recipeID and craft.char == me then
			return (craft.subCount or 0) - (craftedSinceBuild[recipeID] or 0)
		end
	end
	return 0
end

-- Every finished craft counts down its queue entry, wherever it was started from. One made while the plan still
-- needs it as a material doesn't: it lands in the bags, where the plan already counts it for that material, so
-- counting the queue down as well took it off twice (#51: Shadow Oil queued to sell and for potions).
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
	if unit ~= "player" then return end
	if issecretvalue and issecretvalue(spellID) then return end
	local me = ns.CharKey()
	if MaterialCraftsLeft(spellID, me) > 0 then return end
	local fallback
	for index, entry in ipairs(ns.db.queue) do
		if entry.recipeID == spellID then
			if entry.char == me then
				Queue.Change(index, -1)
				return
			end
			fallback = fallback or index
		end
	end
	if fallback then Queue.Change(fallback, -1) end
end)

---------------------------------------------------------------------------
-- Craft Next
---------------------------------------------------------------------------

-- Returns the next craft this character can do now, with its batch size; or nil, the reason why not, the craft
-- that has to be finished first and, when only its profession isn't open, that profession's ID (Craft Next opens
-- it). Strictly in plan order: sub-crafts come before what they're for, and a craft that can't be made right now
-- is never skipped for a later one, so you finish one step before moving on.
-- Sorting the bags for room (#50). sorting.last = the bags' state (free slots, reagent stacks outside the reagent bag)
-- when the add-on last sorted: the same state again means that sort moved nothing, so it isn't asked for again until
-- the bags change or a craft is made. sorting.autoAt = when the add-on last sorted by itself (a refusal from the game
-- comes right after).
local sorting = { last = nil, autoAt = nil }

-- True, and the free slots, when fewer than need slots are free and a sort would free some.
function Queue.SortWouldHelp(need)
	local open, freed, outside = ns.Stock.SortRoom()
	if not open or open >= need or freed <= 0 or (open .. ":" .. outside) == sorting.last then return false end
	return true, open
end

local function SortBags(auto)
	local open, _, outside = ns.Stock.SortRoom()
	sorting.last = open and (open .. ":" .. outside)
	if auto then sorting.autoAt = GetTime() end
	C_Container.SortBags()
end

-- Bag slots a batch's results take: none for crafting reagents (they go to the reagent bag), else what count crafts
-- add on top of the stacks of it already in the bags.
local function BatchSlots(recipeID, count)
	local recipe = ns.db.recipes[recipeID]
	local made = recipe and recipe.o
	if not made or ns.Items.IsReagent(made) then return 0 end
	local stack = math.max(1, ns.Items.StackSize(made) or 1)
	local have = C_Item.GetItemCount(made) or 0
	local units = count * (recipe.qmax or recipe.qmin or 1)
	return math.ceil((have + units) / stack) - math.ceil(have / stack)
end

-- Queue.sortFirst: the bags lack room for the batch but sorting them would make some (#50); set with each craft
-- returned, and Craft Next sorts the bags instead of crafting. Queue.sortOpen: the free slots then.
function Queue.NextCraft()
	Queue.sortFirst, Queue.sortOpen = false, nil
	local plan = ns.ActivePlan()
	if #plan.crafts == 0 then
		local others = {}
		for char in pairs(plan.elsewhere or {}) do table.insert(others, ns.CharLabel(char)) end
		table.sort(others)
		if #others > 0 then return nil, nil, "Nothing left to craft here. Log in to " .. table.concat(others, " or ") .. "." end
		return nil, nil, "The queue is empty."
	end
	local me = ns.CharKey()
	local craft = plan.crafts[1]
	for _, candidate in ipairs(plan.crafts) do
		if candidate.char == me then
			craft = candidate
			break
		end
	end
	if craft.char ~= me then return nil, nil, "Next craft is on " .. ns.CharLabel(craft.char) .. ".", craft end
	local recipe = ns.db.recipes[craft.recipeID]
	local name = (recipe and recipe.n) or "the next craft"
	-- Crafts finished since the plan was built come off, or a click between a batch's end and the rebuild would
	-- craft one more than queued.
	local count = craft.count - (craftedSinceBuild[craft.recipeID] or 0)
	if count <= 0 then return nil, nil, ("%s is done. Updating the plan."):format(name), craft end
	local left = ("%s (%d left)"):format(name, count)
	if not Recipes.OpenRecipes()[craft.recipeID] then
		local open = recipe and recipe.p and C_TradeSkillUI.OpenTradeSkill and recipe.p or nil
		return nil, nil, ("Open %s to finish %s."):format((recipe and recipe.pn) or "the profession", left), craft, open
	end
	local available = C_TradeSkillUI.GetCraftableCount(craft.recipeID) or 0
	-- Never a craft that would use up what you're wearing.
	local unworn, worn = ns.Stock.CraftsUnworn(recipe)
	local wearing = available > 0 and unworn == 0
	if unworn then available = math.min(available, unworn) end
	local unmet = Recipes.UnmetRequirements(craft.recipeID)
	if available > 0 and #unmet == 0 then
		local batch = math.min(count, available)
		-- The game needs a free slot to start each craft, and the batch stops once its results fill the bags.
		local need = math.max(ns.Planner.BAG.RESERVE, BatchSlots(craft.recipeID, batch))
		Queue.sortFirst, Queue.sortOpen = Queue.SortWouldHelp(need)
		return craft, batch
	end
	local needs = {}
	if wearing then
		table.insert(needs, ("another %s (you're wearing yours)"):format(ns.Items.Name(worn) or "of a material"))
	elseif available <= 0 then
		table.insert(needs, "materials")
	end
	if #unmet > 0 then table.insert(needs, table.concat(unmet, ", ")) end
	return nil, nil, ("Finish %s first: needs %s."):format(left, table.concat(needs, " and ")), craft
end

-- Opening a profession for Craft Next: the craft follows as soon as its recipes have loaded, unless the game
-- blocked that once (a craft not started by a click), after which it waits for the next click.
local pendingOpen -- { recipeID, at }

local function CraftAfterOpen()
	if not pendingOpen then return end
	if GetTime() - pendingOpen.at > 10 then
		pendingOpen = nil
		return
	end
	if not C_TradeSkillUI.IsTradeSkillReady() or not Recipes.OpenRecipes()[pendingOpen.recipeID] then return end
	pendingOpen = nil
	if ns.db.ui.noCraftAfterOpen or UnitCastingInfo("player") then return end
	local craft, count = Queue.NextCraft()
	if craft then C_TradeSkillUI.CraftRecipe(craft.recipeID, count) end
end

local function CraftAfterOpenSoon()
	if not pendingOpen then return end
	CraftAfterOpen()
	C_Timer.After(0.5, CraftAfterOpen) -- the window may show a moment after the event
end
ns.On("TRADE_SKILL_SHOW", CraftAfterOpenSoon)
ns.On("TRADE_SKILL_LIST_UPDATE", CraftAfterOpenSoon)

local function Blocked(addon)
	-- Mail being sent for bank alt mode was blocked, not a craft (Seller.lua handles that).
	if addon ~= addonName or ns.Seller.Busy() then return end
	if sorting.autoAt and GetTime() - sorting.autoAt < 1 then
		sorting.autoAt = nil
		if not ns.db.ui.noAutoSort then
			ns.db.ui.noAutoSort = true
			ns.Say("chatWarnings", "The game doesn't let add-ons sort your bags by themselves: when your bags run low "
				.. "while crafting, click Craft Next to sort them.")
		end
		return
	end
	if not ns.db.ui.noCraftAfterOpen then
		ns.db.ui.noCraftAfterOpen = true
		ns.Say("chatWarnings", "The game doesn't let add-ons craft by themselves right after opening a profession, so Craft Next "
			.. "now opens it on the first click and crafts on the second.")
	end
end
ns.On("ADDON_ACTION_BLOCKED", Blocked)
ns.On("ADDON_ACTION_FORBIDDEN", Blocked)

function Queue.CraftNext()
	if UnitCastingInfo("player") then
		-- Mid-batch: one free slot left means the batch stops after the next craft, so a click sorts for room.
		if Queue.SortWouldHelp(ns.Planner.BAG.RESERVE + 1) then SortBags(false) end
		return
	end
	local craft, count, reason, blocking, open = Queue.NextCraft()
	if not craft and open then
		pendingOpen = { recipeID = blocking.recipeID, at = GetTime() }
		C_TradeSkillUI.OpenTradeSkill(open)
		return
	end
	if not craft then
		ns.Say("chatWarnings", reason)
		return
	end
	if Queue.sortFirst then
		SortBags(false)
		return
	end
	ns.Alert.BatchStarted(craft.recipeID, count)
	C_TradeSkillUI.CraftRecipe(craft.recipeID, count)
end

---------------------------------------------------------------------------
-- Craft timing: how long the current recipe and all crafts still take
---------------------------------------------------------------------------

-- One craft = its cast plus the short pause before the next cast of a batch. Casts are measured on every craft
-- (they change with haste); until a recipe has been cast once, its spell's cast time stands in.
Queue.DEFAULT_CAST = 2
Queue.DEFAULT_GAP = 0.25
local MAX_GAP = 3 -- a longer pause between two casts isn't part of a batch

local cast    -- { recipeID, start, finish } in GetTime() seconds, while a recipe is being cast
local run     -- { recipeID, total, done }: the crafts of one recipe you're working through
local overall -- { total = seconds }: all crafts, from when you started, for the "all crafts" fill
local lastDone -- { recipeID, at }

local function SpellCastSeconds(recipeID)
	local ms
	if C_Spell and C_Spell.GetSpellInfo then
		local info = C_Spell.GetSpellInfo(recipeID)
		ms = type(info) == "table" and info.castTime or nil
	elseif GetSpellInfo then
		ms = select(4, GetSpellInfo(recipeID))
	end
	if type(ms) == "number" and ms > 0 then return ms / 1000 end
end

function Queue.CraftSeconds(recipeID)
	local times = ns.db.craftTimes
	local castSeconds = (times and times[recipeID]) or SpellCastSeconds(recipeID) or Queue.DEFAULT_CAST
	return castSeconds + (ns.db.craftGap or Queue.DEFAULT_GAP)
end

-- This character's crafts of the recipe still in the plan, or nil. Crafts finished since the plan was built are
-- taken off: without that, a batch's next cast saw one more than queued and the bar said 2 / 7 for 6.
local function PlanCount(recipeID)
	local me = ns.CharKey()
	for _, craft in ipairs(ns.ActivePlan().crafts) do
		if craft.recipeID == recipeID and craft.char == me then
			local left = craft.count - (craftedSinceBuild[recipeID] or 0)
			return left > 0 and left or nil
		end
	end
end

local function Changed()
	if ns.UI and ns.UI.UpdateCraftBars then ns.UI.UpdateCraftBars() end
end

-- Whether a spell cast event is the player crafting a known recipe (also used by Alert.lua).
function Queue.IsCraft(unit, spellID)
	if unit ~= "player" then return false end
	if issecretvalue and issecretvalue(spellID) then return false end
	return ns.db and ns.db.recipes[spellID] ~= nil
end
local IsCraft = Queue.IsCraft

ns.On("UNIT_SPELLCAST_START", function(unit, _, spellID)
	if not IsCraft(unit, spellID) then return end
	local now = GetTime()
	local _, _, _, startMS, endMS = UnitCastingInfo("player")
	local start, finish = now, nil
	if type(startMS) == "number" and type(endMS) == "number" and endMS > startMS then
		start, finish = startMS / 1000, endMS / 1000
		ns.db.craftTimes = ns.db.craftTimes or {}
		ns.db.craftTimes[spellID] = finish - start
	end
	finish = finish or (start + Queue.CraftSeconds(spellID) - (ns.db.craftGap or Queue.DEFAULT_GAP))
	-- The pause after the last craft, when this cast carries on a batch: smoothed, one slow click barely moves it.
	if lastDone and start - lastDone.at >= 0 and start - lastDone.at < MAX_GAP then
		local gap = start - lastDone.at
		ns.db.craftGap = (ns.db.craftGap or Queue.DEFAULT_GAP) * 0.7 + gap * 0.3
	end
	cast = { recipeID = spellID, start = start, finish = finish }
	if ns.CraftFx then ns.CraftFx.Casting() end
	local planned = PlanCount(spellID)
	if not run or run.recipeID ~= spellID or run.done >= run.total then
		run = { recipeID = spellID, total = planned or 1, done = 0 }
	elseif planned and run.done + planned > run.total then
		run.total = run.done + planned -- more were queued meanwhile
	end
	Changed()
end)

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
	if not IsCraft(unit, spellID) then return end
	if cast and cast.recipeID == spellID then cast = nil end
	if run and run.recipeID == spellID then run.done = run.done + 1 end
	craftedSinceBuild[spellID] = (craftedSinceBuild[spellID] or 0) + 1
	lastDone = { recipeID = spellID, at = GetTime() }
	sorting.last = nil -- the bags changed: a sort may move something again
	if ns.CraftFx then ns.CraftFx.Crafted(spellID, run and run.done, run and run.total) end
	Changed()
end)

local function CastEnded(unit, _, spellID)
	if unit ~= "player" or not cast then return end
	if spellID and not (issecretvalue and issecretvalue(spellID)) and spellID ~= cast.recipeID then return end
	cast = nil
	Changed()
end
ns.On("UNIT_SPELLCAST_STOP", CastEnded)

-- In the middle of a batch, down to the last free slot: the add-on sorts the bags by itself (once per state, see
-- sorting), so the batch doesn't stop with full bags while the reagent bag has room (#50).
ns.On("BAG_UPDATE_DELAYED", function()
	if ns.db.ui.noAutoSort or InCombatLockdown() then return end
	local batching = cast ~= nil or (lastDone ~= nil and run ~= nil and run.recipeID == lastDone.recipeID
		and run.done < run.total and GetTime() - lastDone.at < MAX_GAP)
	if batching and Queue.SortWouldHelp(ns.Planner.BAG.RESERVE + 1) then SortBags(true) end
end)
ns.On("UNIT_SPELLCAST_FAILED", CastEnded)
ns.On("UNIT_SPELLCAST_INTERRUPTED", CastEnded)

-- Where the crafting stands, for the Craft Next bar:
--   casting      recipe being cast now, or nil;  castFraction 0..1
--   betweenCasts true for a moment after a craft of the recipe finished, when the batch's next cast is due
--   recipeID     the recipe being worked through (cast now, or paused in the middle of it), or nil
--   done, total  crafts of it finished / in all since you started on it
--   runSeconds   time left on that recipe, or nil
--   allSeconds, allCount   time and crafts left on everything this character crafts in the plan (this bag run)
--   totalSeconds, totalCount   the same over every bag run, only when the queue is split into runs
--   allFraction  0..1 of all crafts done since you started crafting, or nil
function Queue.CraftProgress()
	local now = GetTime()
	local progress = {}
	local plan = ns.ActivePlan()
	if run then
		local planned = PlanCount(run.recipeID)
		local left = run.total - run.done
		-- The plan lags a moment behind each craft; a smaller plan count means it was finished another way.
		if planned and planned < left and not (cast and cast.recipeID == run.recipeID) then left = planned end
		if left <= 0 or (not planned and not cast) then
			run = nil
		else
			progress.recipeID, progress.done, progress.total = run.recipeID, run.total - left, run.total
		end
	end
	-- Just finished one of a batch: the next cast follows in a moment, so the bar shouldn't flicker to idle.
	progress.betweenCasts = not cast and progress.recipeID ~= nil and lastDone ~= nil
		and lastDone.recipeID == progress.recipeID and now - lastDone.at < 0.75
	local current
	if cast then
		local length = math.max(cast.finish - cast.start, 0.01)
		progress.casting = cast.recipeID
		progress.castFraction = math.min(math.max((now - cast.start) / length, 0), 1)
		local left = (run and run.recipeID == cast.recipeID) and (progress.total - progress.done) or 1
		current = { recipeID = cast.recipeID, left = math.max(left, 1), castLeft = cast.finish - now }
		if not progress.recipeID then progress.recipeID, progress.done, progress.total = cast.recipeID, 0, 1 end
	elseif progress.recipeID then
		current = { recipeID = progress.recipeID, left = progress.total - progress.done }
	end
	progress.runSeconds, progress.allSeconds, progress.allCount =
		ns.Planner.TimeLeft(plan.crafts, ns.CharKey(), Queue.CraftSeconds, current)
	if plan.run and plan.run.allCrafts then
		local _, seconds, count = ns.Planner.TimeLeft(plan.run.allCrafts, ns.CharKey(), Queue.CraftSeconds, current)
		if count > progress.allCount then progress.totalSeconds, progress.totalCount = seconds, count end
	end
	-- The all-crafts fill starts with your first craft and ends when nothing's left; queuing more widens it
	-- without losing what's done.
	if progress.allCount == 0 then
		overall = nil
	elseif cast or overall then
		if not overall then
			overall = { total = progress.allSeconds, last = progress.allSeconds }
		elseif progress.allSeconds > overall.last + 0.5 then
			overall.total = overall.total + progress.allSeconds - overall.last
		end
		overall.last = progress.allSeconds
		progress.allFraction = math.min(math.max(1 - progress.allSeconds / math.max(overall.total, 0.01), 0), 1)
	end
	return progress
end
