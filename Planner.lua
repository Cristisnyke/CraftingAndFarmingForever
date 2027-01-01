-- Crafting and Farming Forever :: Planner
-- Game-independent cost, profit and queue logic, so it can be tested outside the client.
--
-- A context supplies:
--   recipes[recipeID]  = { o, qmin, qmax, r = { { qty, itemID, altItemID, ... }, ... }, x = uses a currency }
--   known[itemID]      = { recipeID, ... }   learned recipes that make the item, on any character
--   ahPrice(itemID)    -> copper or nil
--   vendorPrice(itemID)-> copper or nil
--   ahCut              = 0.05
--   priceCap           = { max = 4 } (optional): a result listed above max x its material cost is flagged
--                        capped (check the price), still counted at its listing
--   hasCooldown(recipeID) -> true when the recipe has a cooldown (optional): those results are scarce and really
--                        sell far above their materials, so the price cap leaves them alone, and as a material
--                        they count at their market price (the one made could be sold instead), not as crafted
--   normalPrice(itemID)-> copper (optional): the item's usual price (Planner.NormalPrice). A result listed above it
--                        counts at it, so a short price spike can't make a craft look good that will sell for less
--   postage(recipeID, itemID) -> copper per unit made (optional): bank alt mode's postage, off the profit
-- and, for planning:
--   ownStock(itemID)   -> count on the current character (bags + bank), without what it wears
--   wornStock(itemID)  -> count the current character wears (optional): never a material, but a worn tool counts
--   bankStock(itemID)  -> the part of ownStock that's in the bank (optional), so the plan can say to fetch it
--   mailStock(itemID)  -> count waiting in the current character's mailbox, on top of ownStock (optional)
--   altStock(itemID)   -> { { name = label, count = n }, ... }
--   stackSize(itemID)  -> units per stack, nil while not loaded (optional): an alt's units are mailed over only when
--                        buying them would cost more than their postage
--   crafter(recipeID, preferredChar) -> character key
--   smelting[itemID]   = { yield, { count, itemID }, ... }   only used by a farming plan

local _, ns = ...
ns = ns or {}
ns.stamps = ns.stamps or {}
ns.stamps.Planner = "02117dfba772"
local Planner = {}
ns.Planner = Planner

-- Average items per craft, with ctx.extraYield(recipe) (optional: the share of crafts that make one more item,
-- e.g. 0.5 for Master Chef 5/5 on cooking) on top.
local function AverageYield(recipe, ctx)
	local qmin = recipe.qmin or 1
	local qmax = recipe.qmax or qmin
	local avg = (qmin + qmax) / 2
	local extra = ctx and ctx.extraYield and ctx.extraYield(recipe) or 0
	return (avg > 0 and avg or 1) + extra
end

local function MinimumYield(recipe)
	local qmin = recipe.qmin or 1
	return qmin > 0 and qmin or 1
end

-- A price of nothing is no price: it would make a material free or a result worthless.
local function Priced(copper)
	return copper and copper > 0 and copper or nil
end

function Planner.NewContext(ctx)
	ctx.ahCut = ctx.ahCut or 0.05
	ctx.costMemo = {}
	ctx.visiting = {}
	ctx.cycleHits = 0
	return ctx
end

-- A cooldown recipe (Mooncloth) can't be crafted on demand: as a material its product counts at the price it would
-- sell for, so only when it has no price is the crafting cost used.
local function Scarce(ctx, recipeID, priced)
	return priced and ctx.hasCooldown and ctx.hasCooldown(recipeID) or false
end

-- Sub-crafts the player doesn't want (CF 100183049): a material on their always-buy list (ctx.alwaysBuy(itemID)) is
-- never crafted while it can be bought, and every other one must save more than ctx.minSaving copper a craft. The
-- second is an amount added to a craft's cost only when it's weighed against buying: what it really costs is kept.
local function NeverCrafted(ctx, itemID, priced)
	return priced and ctx.alwaysBuy ~= nil and ctx.alwaysBuy(itemID) or false
end
local function Handicap(ctx, crafts, priced)
	return priced and (ctx.minSaving or 0) * crafts or 0
end

-- Cheapest way to get one unit of an item: unit price, "ah" | "vendor" | "craft", recipeID when crafted.
function Planner.ItemCost(ctx, itemID)
	local memo = ctx.costMemo[itemID]
	if memo then return memo.unit, memo.kind, memo.recipeID end

	local hitsBefore = ctx.cycleHits
	local ah, vendor = Priced(ctx.ahPrice(itemID)), Priced(ctx.vendorPrice(itemID))
	local unit, kind, recipeID
	if ah then unit, kind = ah, "ah" end
	if vendor and (not unit or vendor < unit) then unit, kind = vendor, "vendor" end

	local priced = unit ~= nil
	local weighed = unit -- what's compared: a craft's with its handicap
	for _, candidate in ipairs(not NeverCrafted(ctx, itemID, priced) and ctx.known[itemID] or {}) do
		if ctx.visiting[candidate] then
			ctx.cycleHits = ctx.cycleHits + 1
		elseif not Scarce(ctx, candidate, priced) then
			local recipe = ctx.recipes[candidate]
			local total = recipe and Planner.RecipeCost(ctx, candidate)
			if total then
				local yield = AverageYield(recipe, ctx)
				local craftUnit = total / yield
				local against = craftUnit + Handicap(ctx, 1 / yield, priced)
				if not weighed or against < weighed then
					weighed, unit, kind, recipeID = against, craftUnit, "craft", candidate
				end
			end
		end
	end

	-- A result found while a recipe chain was cut short by a cycle is only valid inside that chain.
	if ctx.cycleHits == hitsBefore then
		ctx.costMemo[itemID] = { unit = unit, kind = kind, recipeID = recipeID }
	end
	return unit, kind, recipeID
end

-- Cost of one craft. Returns total, parts; total is nil when a required material has no price.
function Planner.RecipeCost(ctx, recipeID)
	local recipe = ctx.recipes[recipeID]
	if not recipe then return nil, {} end
	ctx.visiting[recipeID] = true
	local total, parts = 0, {}
	for _, slot in ipairs(recipe.r or {}) do
		local qty = slot[1] or 1
		local bestUnit, bestKind, bestID, bestRecipe
		for i = 2, #slot do
			local unit, kind, subRecipe = Planner.ItemCost(ctx, slot[i])
			if unit and (not bestUnit or unit < bestUnit) then
				bestUnit, bestKind, bestID, bestRecipe = unit, kind, slot[i], subRecipe
			end
		end
		parts[#parts + 1] = { itemID = bestID or slot[2], qty = qty, unit = bestUnit, kind = bestKind, recipeID = bestRecipe }
		if bestUnit then
			if total then total = total + bestUnit * qty end
		else
			total = nil
		end
	end
	ctx.visiting[recipeID] = nil
	-- A currency has no gold price, so the true cost is unknown rather than free.
	if recipe.x then total = nil end
	return total, parts
end

-- Batches: what `count` units cost when that many are bought or made, not count x the cheapest listing. Auction house
-- units are costed down the listings (ctx.ahDepth, Planner.DepthCost) where those were read; materials whose listings
-- were never read count at their cheapest listing and are noted. Held stock is not used: like ItemCost, this is what
-- things cost at market. Returns total (nil with no price), kind, recipeID, and a note { read = { [itemID] = true },
-- unread = { [itemID] = true } } of the auction house purchases it took.
local function Merge(into, from)
	for itemID in pairs(from.read) do into.read[itemID] = true end
	for itemID in pairs(from.unread) do into.unread[itemID] = true end
end

local function BatchMemo(ctx)
	ctx.batchMemo = ctx.batchMemo or {}
	return ctx.batchMemo
end

function Planner.ItemCostFor(ctx, itemID, count)
	local memo = BatchMemo(ctx)
	memo[itemID] = memo[itemID] or {}
	local found = memo[itemID][count]
	if found then return found.total, found.kind, found.recipeID, found.note end

	local hitsBefore = ctx.cycleHits
	local ah, vendor = Priced(ctx.ahPrice(itemID)), Priced(ctx.vendorPrice(itemID))
	local total, kind, recipeID
	local note = { read = {}, unread = {} }
	local depth = ah and ctx.ahDepth and ctx.ahDepth(itemID)
	if ah then
		if depth then
			total = Planner.DepthCost(depth, 0, count, vendor, ah)
			kind = "ah"
		else
			total, kind = ah * count, "ah"
		end
	end
	if vendor and (not total or vendor * count < total) then total, kind = vendor * count, "vendor" end
	if kind == "ah" then
		if depth then note.read[itemID] = true else note.unread[itemID] = true end
	end

	local priced = total ~= nil
	local weighed = total -- as in ItemCost
	for _, candidate in ipairs(not NeverCrafted(ctx, itemID, priced) and ctx.known[itemID] or {}) do
		if ctx.visiting[candidate] then
			ctx.cycleHits = ctx.cycleHits + 1
		elseif not Scarce(ctx, candidate, priced) then
			local recipe = ctx.recipes[candidate]
			if recipe then
				local crafts = count / AverageYield(recipe, ctx)
				local craftTotal, _, craftNote = Planner.RecipeCostFor(ctx, candidate, crafts)
				local against = craftTotal and craftTotal + Handicap(ctx, crafts, priced)
				if against and (not weighed or against < weighed) then
					weighed = against
					total, kind, recipeID, note = craftTotal, "craft", candidate, craftNote
				end
			end
		end
	end

	if ctx.cycleHits == hitsBefore then
		memo[itemID][count] = { total = total, kind = kind, recipeID = recipeID, note = note }
	end
	return total, kind, recipeID, note
end

-- Cost of `crafts` crafts of a recipe (see ItemCostFor). Returns total, parts (as RecipeCost's, unit = the average
-- per unit over the batch, deep = true when listings were read for it), note.
function Planner.RecipeCostFor(ctx, recipeID, crafts)
	local recipe = ctx.recipes[recipeID]
	local note = { read = {}, unread = {} }
	if not recipe then return nil, {}, note end
	ctx.visiting[recipeID] = true
	local total, parts = 0, {}
	for _, slot in ipairs(recipe.r or {}) do
		local qty = slot[1] or 1
		local need = qty * crafts
		local best, bestKind, bestID, bestRecipe, bestNote
		for i = 2, #slot do
			local cost, kind, subRecipe, subNote = Planner.ItemCostFor(ctx, slot[i], need)
			if cost and (not best or cost < best) then
				best, bestKind, bestID, bestRecipe, bestNote = cost, kind, slot[i], subRecipe, subNote
			end
		end
		local part = { itemID = bestID or slot[2], qty = qty, kind = bestKind, recipeID = bestRecipe }
		if best then
			part.unit = need > 0 and best / need or 0
			part.deep = next(bestNote.read) ~= nil or nil
			Merge(note, bestNote)
			if total then total = total + best end
		else
			total = nil
		end
		parts[#parts + 1] = part
	end
	ctx.visiting[recipeID] = nil
	if recipe.x then total = nil end
	return total, parts, note
end

-- What `units` of an item cost to craft by its cheapest known recipe, in a batch that size (nil with no price).
function Planner.CraftCostFor(ctx, itemID, units)
	local best
	for _, recipeID in ipairs(ctx.known[itemID] or {}) do
		local recipe = ctx.recipes[recipeID]
		local total = recipe and Planner.RecipeCostFor(ctx, recipeID, units / AverageYield(recipe, ctx))
		if total and (not best or total < best) then best = total end
	end
	return best
end

-- Economics of selling the result of a recipe on the auction house. With crafts (and ctx.ahDepth) the materials are
-- priced for that many crafts and cost is the average per craft: result.batch = crafts, result.oneCost = one craft at
-- the cheapest listings, result.unread = { itemID, ... } materials bought at the auction house whose listings were
-- never read (counted at their cheapest), result.deep = true when some were read.
function Planner.Profit(ctx, recipeID, crafts)
	local recipe = ctx.recipes[recipeID]
	if not recipe or not recipe.o then return nil end
	local cost, parts = Planner.RecipeCost(ctx, recipeID)
	local yield = AverageYield(recipe, ctx)
	local saleUnit = Priced(ctx.ahPrice(recipe.o))
	local result = { recipeID = recipeID, itemID = recipe.o, yield = yield, cost = cost, parts = parts, saleUnit = saleUnit }
	result.extraYield = ctx.extraYield and ctx.extraYield(recipe) or nil
	if crafts and crafts > 0 and ctx.ahDepth then
		local total, batchParts, note = Planner.RecipeCostFor(ctx, recipeID, crafts)
		result.batch, result.oneCost = crafts, cost
		result.cost, result.parts = total and total / crafts, batchParts
		result.deep = next(note.read) ~= nil or nil
		result.unread = {}
		for itemID in pairs(note.unread) do result.unread[#result.unread + 1] = itemID end
		table.sort(result.unread)
		cost = result.cost
	end
	-- A lone listing at many times the material cost (7s of materials posted for 20g) may be one that won't sell.
	-- Above the cap the row is flagged to check, but profit stays at today's listing (the player checks it).
	-- Recipes with a cooldown (Mooncloth, transmutes) are scarce, so a high price is real: no flag for them.
	local cap = ctx.priceCap
	if cap and ctx.hasCooldown and ctx.hasCooldown(recipeID) then cap = nil end
	if cap and saleUnit and cost and cost > 0 then
		local unitCost = cost / yield
		if saleUnit > unitCost * cap.max then result.capped = true end
	end
	-- During a big spike (NORMAL.CUT times usual or more) the materials and the result may both be dear: the materials
	-- are paid now, the result sells later, likely at its usual price. So the sale counts at that, unless the row is
	-- flagged to check the price: that one counts at today's listing. Below CUT, today's listing counts.
	local normal = ctx.normalPrice and Priced(ctx.normalPrice(recipe.o))
	if normal and result.saleUnit then
		local listed = result.saleUnit
		result.normalUnit = normal
		result.ofNormal = listed / normal
		result.spiked = result.ofNormal >= Planner.NORMAL.HIGH or nil
		if result.ofNormal >= Planner.NORMAL.CUT and not result.capped then
			result.listedUnit = listed
			result.atNormal = true
			saleUnit = normal
			result.saleUnit = saleUnit
		end
	end
	-- Bank alt mode: what mailing one craft's results to the bank alt costs, taken off the profit.
	local postage = ctx.postage and ctx.postage(recipeID, recipe.o)
	if postage and postage > 0 then result.postage = postage * yield end
	if cost and saleUnit then
		result.net = saleUnit * yield * (1 - ctx.ahCut) - cost - (result.postage or 0)
		result.margin = cost > 0 and result.net / cost or nil
		-- Counted below today's listing: what it would make at today's price, so the cap never hides it (#18).
		if result.atNormal then
			result.todayNet = result.listedUnit * yield * (1 - ctx.ahCut) - cost - (result.postage or 0)
		end
	end
	return result
end

-- Bank alt mode: crafts are mailed to the character who sells them. The game charges POSTAGE copper for each
-- attachment slot of a mail, MAIL_SLOTS slots a mail. Mailed in full stacks, one unit costs POSTAGE / stack size.
Planner.POSTAGE = 30
Planner.MAIL_SLOTS = 12

function Planner.PostagePerUnit(stackSize)
	return Planner.POSTAGE / math.max(1, stackSize or 1)
end

-- What to mail to the bank alt. opts:
--   items[itemID]  = { bags = units in the bags, bank = units in the bank } of everything a known recipe makes that
--                    can be mailed
--   reserved[itemID] -> units the queue, a queued writ or crate, or a tool still needs (kept, in the bags first)
--   limit(itemID)  -> nil to send all of it, else the most to send: for this character's own crafting materials,
--                     only what the auction house still lacks, so the materials it crafts with stay home
-- Returns { bags = { [itemID] = units }, bank = { [itemID] = units }, units } or nil when there's nothing to send.
-- The bags go first, so a trip to the bank is only for what's left.
function Planner.SellerSend(opts)
	local send = { bags = {}, bank = {}, units = 0 }
	for itemID, held in pairs(opts.items) do
		local keep = opts.reserved[itemID] or 0
		local bags = math.max(0, (held.bags or 0) - keep)
		local bank = math.max(0, (held.bank or 0) - math.max(0, keep - (held.bags or 0)))
		local limit = opts.limit and opts.limit(itemID)
		if limit then
			limit = math.max(0, math.floor(limit))
			bags = math.min(bags, limit)
			bank = math.min(bank, limit - bags)
		end
		if bags > 0 then send.bags[itemID] = bags end
		if bank > 0 then send.bank[itemID] = bank end
		send.units = send.units + bags + bank
	end
	if send.units == 0 then return nil end
	return send
end

-- The mails it takes to send `slots` attachments (one per stack), MAIL_SLOTS each, and the postage for them.
function Planner.MailCost(slots)
	local mails = math.ceil(slots / Planner.MAIL_SLOTS)
	return mails, slots * Planner.POSTAGE
end

-- Usual prices: the lowest price seen each day (days = { [day number] = copper }), and the median of the last DAYS
-- days is what the item normally sells for. Fewer than MIN_DAYS days say nothing. HIGH = a price this many times
-- the usual one is a spike, LOW (its inverse) unusually cheap. A price that has held for the last HOLD scan days
-- (all of them HIGH or more, or all LOW or less, of the days before) is no spike but the new level: their median is the usual price.
-- SOLD_DAYS / SOLD_UNITS: own sales of at least this many units in this many days (Planner.SoldPrice).
-- HIGH: listed this far above usual is marked as a spike. CUT: this far above, the sale counts at the usual price
-- (the user's choice 2026-11-26: 400%; any price above usual used to be cut, so 124% Tin Bars showed a loss).
Planner.NORMAL = { DAYS = 7, MIN_DAYS = 3, HIGH = 1.3, CUT = 4, HOLD = 3, SOLD_DAYS = 7, SOLD_UNITS = 3 }
Planner.NORMAL.LOW = 1 / Planner.NORMAL.HIGH

local function Median(values)
	table.sort(values)
	local middle = (#values + 1) / 2
	return (values[math.floor(middle)] + values[math.ceil(middle)]) / 2
end

function Planner.NormalPrice(days, today)
	if not days then return nil end
	local seen = {}
	for day, copper in pairs(days) do
		if day > today - Planner.NORMAL.DAYS and day <= today and copper > 0 then seen[#seen + 1] = day end
	end
	if #seen < Planner.NORMAL.MIN_DAYS then return nil end
	table.sort(seen)
	local values, before, recent = {}, {}, {}
	for i, day in ipairs(seen) do
		values[i] = days[day]
		local into = i > #seen - Planner.NORMAL.HOLD and recent or before
		into[#into + 1] = days[day]
	end
	if #before > 0 then
		local earlier = Median(before)
		local low, high = math.min(unpack(recent)), math.max(unpack(recent))
		if low >= earlier * Planner.NORMAL.HIGH or high <= earlier * Planner.NORMAL.LOW then return Median(recent) end
	end
	return Median(values)
end

-- What the player's own recent sales of an item fetched per unit, before the AH cut: saleDays = the Sales record's
-- { [day number] = { s = sold, g = copper received } }, cut = the AH's share. Nil under SOLD_UNITS units in the
-- last SOLD_DAYS days. A price that keeps selling is the market's, not a spike.
function Planner.SoldPrice(saleDays, today, cut)
	if not saleDays then return nil end
	local units, copper = 0, 0
	for day, entry in pairs(saleDays) do
		if day > today - Planner.NORMAL.SOLD_DAYS and day <= today and (entry.s or 0) > 0 and (entry.g or 0) > 0 then
			units, copper = units + entry.s, copper + entry.g
		end
	end
	if units < Planner.NORMAL.SOLD_UNITS then return nil end
	return copper / units / (1 - (cut or 0))
end

-- Craftsman's Writs: a tradable writ starts a quest that wants a crafted item and pays reputation and a coin pouch.
-- One-time per character since the 2026-12-08 hotfix (daily before). By level (1 Journeyman, 2 Expert, 3 Artisan):
-- the reputation (raised by that hotfix to 175/225/300), and the pouch's average in copper as players reported it
-- before the hotfix (it was raised too, by an amount not known yet), so the reward is an estimate.
Planner.WRIT_REP = { 175, 225, 300 }
Planner.WRIT_POUCH = { 1200, 3600, 7456 }

-- What handing in one writ costs: writ = { id, item, count, tier }. The item goes by the cheapest path, like any
-- material. total, net and perRep are nil until both the writ and the item have a price; perRep is the gold lost
-- per reputation point, 0 when the pouch pays for it all.
function Planner.Writ(ctx, writ)
	local count = writ.count or 1
	local row = { writ = writ, count = count, rep = Planner.WRIT_REP[writ.tier], reward = Planner.WRIT_POUCH[writ.tier] }
	row.writPrice = Priced(ctx.ahPrice(writ.id))
	if writ.item then
		row.craftable = (ctx.known[writ.item] or {})[1] ~= nil
		local unit, kind, recipeID = Planner.ItemCost(ctx, writ.item)
		if unit then
			row.itemCost, row.kind, row.recipeID = unit * count, kind, recipeID
			if recipeID then row.crafts = math.ceil(count / MinimumYield(ctx.recipes[recipeID])) end
		end
	end
	if row.writPrice and row.itemCost then
		row.total = row.writPrice + row.itemCost
		row.net = row.reward - row.total
		row.perRep = row.net < 0 and -row.net / row.rep or 0
	end
	return row
end

-- Writ rows (Planner.Writ's, plus held, queued and done) grouped by hand-in zone, for one trip per zone. A zone's
-- writs counts the ones worth buying now: priced, not handed in, not held, not queued. Their sums give the
-- zone's reputation, net and gold per reputation. Zones cheapest per reputation first, ascending = false reverses
-- that; zones with nothing to buy, then the unknown zone (noZone key), come last either way.
function Planner.WritZones(rows, noZone, ascending)
	local groups, byZone = {}, {}
	for _, row in ipairs(rows) do
		local key = row.writ.zone or noZone
		local group = byZone[key]
		if not group then
			group = { zone = key, known = key ~= noZone, rows = {}, writs = {}, rep = 0, net = 0 }
			byZone[key], groups[#groups + 1] = group, group
		end
		group.rows[#group.rows + 1] = row
		group.guess = group.guess or row.writ.zoneGuess or nil
		if row.net and not row.done and (row.held or 0) == 0 and (row.queued or 0) == 0 then
			group.writs[#group.writs + 1] = row
			group.rep, group.net = group.rep + row.rep, group.net + row.net
		end
	end
	for _, group in ipairs(groups) do
		if #group.writs > 0 then group.perRep = group.net < 0 and -group.net / group.rep or 0 end
	end
	table.sort(groups, function(a, b)
		if a.known ~= b.known then return a.known end
		if (a.perRep == nil) ~= (b.perRep == nil) then return a.perRep ~= nil end
		if a.perRep and a.perRep ~= b.perRep then
			if ascending == false then return a.perRep > b.perRep end
			return a.perRep < b.perRep
		end
		return a.zone < b.zone
	end)
	return groups
end

-- Waylaid Crates: a tradable crate is filled with any one of its bundles of materials and handed in for Merchant's
-- Favor and a little coin. By level (1 Apprentice to 4 Artisan), for crates of gathered materials and of crafted
-- ones. Players reported Journeyman and Expert; Apprentice's coin and all of Artisan follow their pattern.
Planner.CRATE_TOKENS = { gathered = { 5, 10, 15, 20 }, made = { 10, 20, 30, 40 } }
Planner.CRATE_COIN = { gathered = { 250, 500, 750, 1000 }, made = { 500, 1000, 1500, 2000 } }
Planner.CRATE_GUESS_TIER = 4

-- What filling one crate costs: crate = { id, tier, made, bundles = { { item, count }, ... } }. Each bundle goes by
-- the cheapest path, like any material; best is the cheapest bundle with a price. total, net and perToken are nil
-- until both the crate and a bundle have a price; perToken is the gold spent per Merchant's Favor after the coin
-- reward, 0 when the coin pays for it all.
function Planner.Crate(ctx, crate)
	local kind = crate.made and "made" or "gathered"
	local row = {
		crate = crate, tokens = Planner.CRATE_TOKENS[kind][crate.tier], reward = Planner.CRATE_COIN[kind][crate.tier],
		rough = crate.tier >= Planner.CRATE_GUESS_TIER, bundles = {},
	}
	row.cratePrice = Priced(ctx.ahPrice(crate.id))
	for index, bundle in ipairs(crate.bundles) do
		local fill = { item = bundle.item, count = bundle.count }
		local unit, how, recipeID = Planner.ItemCost(ctx, bundle.item)
		if unit then
			fill.cost, fill.kind, fill.recipeID = unit * bundle.count, how, recipeID
			if recipeID then fill.crafts = math.ceil(bundle.count / MinimumYield(ctx.recipes[recipeID])) end
			if not row.best or fill.cost < row.best.cost then row.best = fill end
		end
		row.bundles[index] = fill
	end
	if row.best then row.fillCost = row.best.cost end
	if row.cratePrice and row.fillCost then
		row.total = row.cratePrice + row.fillCost
		row.net = row.total - row.reward
		row.perToken = row.net > 0 and row.net / row.tokens or 0
	end
	return row
end

-- Forged Delivery Receipts: bought from an Uncertified Scribe for 15 Merchant's Favor each, one turns any empty
-- Waylaid Crate into 50 reputation, so the crate to buy is just the cheapest. Returns the `count` cheapest crates
-- (a held one at its auction house price, as it could be sold instead; first on a tie) and the favor at the cheapest gold per favor any crate earns it (perToken):
-- { perFavor, favorCost, rows = { { crate, price, held, total, perRep }, ... } }. perFavor, favorCost, total and
-- perRep are nil while no crate has a per favor price.
Planner.RECEIPT = { favor = 15, rep = 50, crates = 5 }
function Planner.Receipts(ctx, crates, held, count)
	local perFavor
	local rows = {}
	for _, crate in ipairs(crates) do
		local row = Planner.Crate(ctx, crate)
		if row.perToken and (not perFavor or row.perToken < perFavor) then perFavor = row.perToken end
		local have = held and held(crate) or 0
		if have > 0 or row.cratePrice then
			table.insert(rows, { crate = crate, held = have, price = row.cratePrice or 0 })
		end
	end
	table.sort(rows, function(a, b)
		if a.price ~= b.price then return a.price < b.price end
		if (a.held > 0) ~= (b.held > 0) then return a.held > 0 end
		return a.crate.id < b.crate.id
	end)
	for index = #rows, (count or Planner.RECEIPT.crates) + 1, -1 do rows[index] = nil end
	local favorCost = perFavor and Planner.RECEIPT.favor * perFavor
	for _, row in ipairs(rows) do
		if favorCost then row.total = row.price + favorCost; row.perRep = row.total / Planner.RECEIPT.rep end
	end
	return { perFavor = perFavor, favorCost = favorCost, rows = rows }
end

-- What count of one crate costs in all, gold back from its coin taken off: the crates bought down their listings
-- (ctx.ahDepth where read, else at the cheapest; the `held` ones at the cheapest listing, as they could be sold
-- instead, or 0 without a price), each filled with the bundle that's cheapest
-- for that many (Planner.ItemCostFor, also down the listings). Nil when that many can't be priced. The second value
-- says whether every auction house price in it came from listings read (false: some at the cheapest only).
local function CrateBatchCost(ctx, crate, count, held, reward)
	if count == 0 then return 0, true end
	local read = true
	local buy = math.max(0, count - held)
	local ah = Priced(ctx.ahPrice(crate.id))
	local crateCost = (ah or 0) * math.min(count, held)
	if buy > 0 then
		if not ah then return nil end
		local depth = ctx.ahDepth and ctx.ahDepth(crate.id)
		if depth then
			crateCost = crateCost + Planner.DepthCost(depth, 0, buy, nil, ah)
		else
			crateCost, read = crateCost + ah * buy, false
		end
	end
	local fill
	for _, bundle in ipairs(crate.bundles) do
		local cost, _, _, note = Planner.ItemCostFor(ctx, bundle.item, bundle.count * count)
		if cost and (not fill or cost < fill.cost) then fill = { cost = cost, unread = note and next(note.unread) ~= nil } end
	end
	if not fill then return nil end
	return crateCost + fill.cost - reward * count, read and not fill.unread
end

-- Planner.FavorMix: the cheapest set of crates that earns at least `target` Merchant's Favor. crates = the crate list
-- (Crates.list), held(crate) = how many of it you hold (at their auction house price, as they could be sold). Each crate's cost
-- rises with the count, down its listings and its materials', so this works out the cheapest count of each crate
-- together (a knapsack over favor in steps of 5, every crate's favor being a multiple of it). Returns nil when no
-- mix reaches the target, else { favor, count (crates in all), cost (gold back from the coin taken off), perFavor,
-- rough = some price is only the cheapest listing, crates = { { crate, count, held, tokens }, ... } cheapest per favor first }.
Planner.FAVOR_STEP = 5
function Planner.FavorMix(ctx, crates, target, held)
	local step = Planner.FAVOR_STEP
	local goal = math.ceil(math.max(0, target) / step)
	if goal == 0 then return nil end
	local INF = math.huge
	local best = { [0] = 0 }
	for j = 1, goal do best[j] = INF end
	local choices = {}
	for index, crate in ipairs(crates) do
		local kind = crate.made and "made" or "gathered"
		local tokens, reward = Planner.CRATE_TOKENS[kind][crate.tier], Planner.CRATE_COIN[kind][crate.tier]
		local units = tokens / step
		local have = held and held(crate) or 0
		local costs, reads = { [0] = 0 }, {}
		for count = 1, math.ceil(goal / units) do
			local cost, read = CrateBatchCost(ctx, crate, count, have, reward)
			if not cost then break end
			costs[count], reads[count] = cost, read
		end
		if #costs > 0 then
			-- The cheapest way to use at least this many: past the goal only that counts, not every number up to the
			-- most, which took a second or more for a goal of thousands.
			local atLeast, atLeastCount = {}, {}
			for count = #costs, 1, -1 do
				if count == #costs or costs[count] <= atLeast[count + 1] then
					atLeast[count], atLeastCount[count] = costs[count], count
				else
					atLeast[count], atLeastCount[count] = atLeast[count + 1], atLeastCount[count + 1]
				end
			end
			-- pick: how many of this crate each favor state uses, from: the state it came from.
			local nextBest, pick, from = {}, {}, {}
			for j = 0, goal do nextBest[j], pick[j], from[j] = best[j], 0, j end
			for j = 0, goal do
				if best[j] < INF then
					local base, to = best[j], j
					local reach = math.ceil((goal - j) / units) -- this many get to the goal
					for count = 1, math.min(reach - 1, #costs) do
						to = to + units
						local cost = base + costs[count]
						if cost < nextBest[to] then nextBest[to], pick[to], from[to] = cost, count, j end
					end
					reach = math.max(reach, 1)
					if reach <= #costs and base + atLeast[reach] < nextBest[goal] then
						nextBest[goal], pick[goal], from[goal] = base + atLeast[reach], atLeastCount[reach], j
					end
				end
			end
			choices[#choices + 1] = { crate = crate, tokens = tokens, held = have, pick = pick, from = from,
				costs = costs, reads = reads, index = index }
			best = nextBest
		end
	end
	if best[goal] == INF then return nil end
	local mix = { cost = best[goal], favor = 0, count = 0, rough = false, crates = {} }
	local at = goal
	for c = #choices, 1, -1 do
		local choice = choices[c]
		local count = choice.pick[at]
		if count > 0 then
			table.insert(mix.crates, { crate = choice.crate, count = count, held = math.min(count, choice.held),
				tokens = choice.tokens, cost = choice.costs[count] })
			mix.favor, mix.count = mix.favor + count * choice.tokens, mix.count + count
			if not choice.reads[count] then mix.rough = true end
			at = choice.from[at]
		end
	end
	mix.perFavor = mix.cost > 0 and mix.cost / mix.favor or 0
	table.sort(mix.crates, function(a, b)
		local left, right = a.cost / (a.count * a.tokens), b.cost / (b.count * b.tokens)
		if left ~= right then return left < right end
		return a.crate.id < b.crate.id
	end)
	return mix
end

-- Chance of a skill point per craft, by the recipe's colour (the client's relativeDifficulty: 0 orange, 1 yellow,
-- 2 green, 3 grey). Orange always gives one; yellow and green are estimates, since the real chance falls as skill rises
-- and the client doesn't report it.
Planner.SKILL_CHANCE = { [0] = 1, [1] = 0.5, [2] = 0.25 }

-- What selling one craft's results gets back, for levelling: the vendor always buys (opts.sellPrice = what a vendor
-- pays for one), and with opts.ahSellable (the player sells on the auction house) the auction house price after its cut
-- and any postage counts when it's more. Results that bind on pickup or can't be auctioned only vendor. With
-- opts.ahShown instead (same test), the auction house price is worked out for showing but not counted. Returns
-- copper (0 with neither price), "vendor" | "ah" | nil, then the vendor's and the auction house's amounts (nil when
-- unknown).
function Planner.Resale(ctx, recipeID, opts)
	local recipe = ctx.recipes[recipeID]
	if not (recipe and recipe.o) then return 0, nil end
	opts = opts or {}
	local yield = AverageYield(recipe, ctx)
	local back, kind = 0, nil
	local sell = opts.sellPrice and Priced(opts.sellPrice(recipe.o))
	local vendor = sell and sell * yield
	if vendor then back, kind = vendor, "vendor" end
	local sellable = opts.ahSellable or opts.ahShown
	local ah
	if sellable and sellable(recipe.o) then
		local result = Planner.Profit(ctx, recipeID)
		if result and result.saleUnit then
			ah = result.saleUnit * yield * (1 - ctx.ahCut) - (result.postage or 0)
			if opts.ahSellable and ah > back then back, kind = ah, "ah" end
		end
	end
	return back, kind, vendor, ah
end

-- Learning a recipe: how many crafts its profit takes to pay back what the recipe cost. Nil when it costs nothing
-- known, false when a craft doesn't make a profit (it never pays back).
function Planner.Payback(price, net)
	if not (price and price > 0 and net) then return nil end
	if net <= 0 then return false end
	return math.ceil(price / net)
end

-- Levelling: entries are { recipeID, difficulty, skillUps } for one character's recipes (opts.chanceBonus: added to
-- each colour's chance, e.g. 0.2 for Working Overtime 5/5, at most 100%). Returns the ones that can
-- still give skill, cheapest expected cost per skill point first: materials at market prices, less what selling the
-- results gets back (Planner.Resale with opts). A craft that sells for more than its materials earns while levelling:
-- net and perPoint below zero, first in the list. A recipe with a material that has no price goes last.
-- Row: cost (materials), back, backKind, vendorBack, ahBack (Planner.Resale), net (cost - back), perPoint.
function Planner.SkillUpRows(ctx, entries, opts)
	local rows = {}
	for _, entry in ipairs(entries) do
		local chance = Planner.SKILL_CHANCE[entry.difficulty]
		if chance and opts and opts.chanceBonus then chance = math.min(1, chance + opts.chanceBonus) end
		local recipe = ctx.recipes[entry.recipeID]
		if chance and recipe then
			local cost, parts = Planner.RecipeCost(ctx, entry.recipeID)
			local points = math.max(1, entry.skillUps or 1)
			local back, backKind, vendorBack, ahBack = Planner.Resale(ctx, entry.recipeID, opts)
			local net = cost and cost - back
			rows[#rows + 1] = {
				recipeID = entry.recipeID, itemID = recipe.o, difficulty = entry.difficulty, chance = chance,
				points = points, cost = cost, parts = parts, back = back, backKind = backKind, net = net,
				perPoint = net and net / (chance * points), vendorBack = vendorBack, ahBack = ahBack,
			}
		end
	end
	table.sort(rows, function(a, b)
		if (a.perPoint == nil) ~= (b.perPoint == nil) then return a.perPoint ~= nil end
		if a.perPoint and a.perPoint ~= b.perPoint then return a.perPoint < b.perPoint end
		if a.difficulty ~= b.difficulty then return a.difficulty < b.difficulty end
		return a.recipeID < b.recipeID
	end)
	return rows
end

-- Expected result of selling everything in the queue, at the same prices as the profit list. isSellable(itemID)
-- returns false for results that can't go on the AH, nil while unknown. Those can't earn anything, so only their
-- material cost is reported, apart from the profit. Entries without a usable price are counted, not guessed.
function Planner.QueueTotals(ctx, queue, isSellable)
	local totals = { revenue = 0, cost = 0, net = 0, counted = 0, excluded = 0, entries = {}, bound = 0, boundCost = 0, boundEntries = {},
		capped = {}, spiked = {} }
	for index, queued in ipairs(queue) do
		local qty = queued.qty or 0
		local result = Planner.Profit(ctx, queued.recipeID)
		if qty > 0 and result and result.cost and isSellable(result.itemID) == false then
			totals.bound = totals.bound + 1
			totals.boundCost = totals.boundCost + result.cost * qty
			totals.boundEntries[index] = result.cost * qty
		elseif qty > 0 and result and result.net and isSellable(result.itemID) then
			totals.revenue = totals.revenue + result.saleUnit * result.yield * (1 - ctx.ahCut) * qty
			totals.cost = totals.cost + result.cost * qty
			totals.net = totals.net + result.net * qty
			totals.counted = totals.counted + 1
			totals.entries[index] = result.net * qty
			if result.capped then totals.capped[index] = true end
			if result.spiked and not result.capped then totals.spiked[index] = result.ofNormal end
		elseif qty > 0 then
			totals.excluded = totals.excluded + 1
		end
	end
	return totals
end

-- A fresh copy of ctx whose auction house prices are average[itemID] where it has one (false/nil: ctx's own).
local function PricedAt(ctx, average)
	local priced = {}
	for key, value in pairs(ctx) do priced[key] = value end
	priced.ahPrice = function(itemID) return average[itemID] or ctx.ahPrice(itemID) end
	return Planner.NewContext(priced)
end

-- Price watch at the auction house (#64): profit a craft of each queued entry at what the queue's buying really
-- costs, so buying the cheap listings yourself isn't a price rise. Each material bought at the auction house counts at
-- the average of what this visit already paid for it (bought[itemID] = { count, paid }) and what the rest of the
-- plan's buying costs (plan.paid down the listings where read, else the cheapest listing). Returns { [index] = net }
-- and { [index] = margin } (profit as a share of cost).
function Planner.QueueNets(ctx, queue, plan, bought)
	local average = {}
	local function Add(itemID)
		if average[itemID] ~= nil then return end
		local got = bought[itemID] or { count = 0, paid = 0 }
		local count = plan.buy[itemID] or 0
		local rest = plan.deep[itemID] and plan.paid[itemID]
		if not rest and count > 0 then
			local unit = ctx.ahPrice(itemID)
			rest = unit and unit * count
		end
		local units = got.count + (rest and count or 0)
		average[itemID] = units > 0 and (got.paid + (rest or 0)) / units or false
	end
	for itemID in pairs(plan.buy) do Add(itemID) end
	for itemID in pairs(bought) do Add(itemID) end
	local priced = PricedAt(ctx, average)
	local nets, margins = {}, {}
	for index, entry in ipairs(queue) do
		local result = (entry.qty or 0) > 0 and Planner.Profit(priced, entry.recipeID)
		nets[index] = result and result.net or nil
		margins[index] = result and result.margin or nil
	end
	return nets, margins
end

-- Whether a craft earns enough to restock: more than nothing, at least minProfit copper, and at least minMargin of
-- its cost (1 = 100%; nil = no such minimum). margin is nil when the craft costs nothing, which any minimum allows.
function Planner.EarnsEnough(net, margin, minProfit, minMargin)
	return net > 0 and net >= (minProfit or 0) and (not minMargin or not margin or margin >= minMargin)
end

-- Queued entries that went bad since `before` (the state the last call returned; nil = nothing is news): a restock
-- entry earning less than minProfit a craft or minMargin of its cost (Planner.EarnsEnough), or any other losing
-- money. nets, margins = Planner.QueueNets'. An entry not in
-- `before` (just queued, or with no price then) is no news. Returns the new state and the indexes that went bad.
function Planner.WentBad(queue, nets, minProfit, before, margins, minMargin)
	local state, bad = {}, {}
	for index, entry in ipairs(queue) do
		local net = nets[index]
		if net then
			local key = entry.recipeID .. ":" .. tostring(entry.char) .. (entry.restock and ":r" or "")
			local isBad
			if entry.restock then
				isBad = not Planner.EarnsEnough(net, margins and margins[index], minProfit, minMargin)
			else
				isBad = net < 0
			end
			state[key] = isBad
			if isBad and before and before[key] == false then bad[#bad + 1] = index end
		end
	end
	return state, bad
end

-- Crafts needed to reach a stock goal. Everything already on the AH, held or queued counts towards it.
function Planner.RestockCrafts(goal, onAH, owned, queued, yield)
	local missing = goal - onAH - owned - queued
	if missing <= 0 then return 0 end
	return math.ceil(missing / yield)
end

-- Smart restock goals move by sell-through: a day that sold everything raises the goal a step, expiries cut it.
--   WINDOW       days of results that count; MIN_SAMPLES results are needed before the default is left
--   STEP         a step up, as a share of the goal (never under one unit before the profit scaling)
--   CUT          how much of a day's expired share, past what's tolerated, comes off the goal
--   TOLERATE     the expired share that's fine at a margin of 1: some unsold stock is the price of not running out
--   MARGIN       the margin assumed until an item's deposit has been seen
--   RECENT       days the tooltip's "lately" covers
--   LEVEL        the Options slider, cautious to aggressive; at LEVEL the goal can rise to what sold between two
--                restocks on a sold-out day, at twice LEVEL to twice that
--   PAUSE_MIN    expired units needed before an item can be paused; PAUSE_HALF = days after which a result
--                counts half towards that; RETRY = days until a paused item is tried again, doubling up to RETRY_MAX
--   GAP_*        limits on the time between restocks, in days, and the gaps needed to trust a measured one
--   SESSION      posts closer together than this many seconds are one restock
--   GOLD_SHARE   the most of your gold one item's whole stock may cost to make
Planner.SMART = { WINDOW = 30, MIN_SAMPLES = 3, GOLD_SHARE = 0.25, MAX = 200, LEVEL = 0.5, LEVEL_MIN = 0.1, LEVEL_MAX = 2,
	STEP = 0.25, CUT = 1, TOLERATE = 0.4, MARGIN = 0.75, RECENT = 3, GAP_MIN = 0.25, GAP_MAX = 3, GAP_SAMPLES = 3, SESSION = 30 * 60, TRIPS = 20,
	PAUSE_MIN = 3, PAUSE_HALF = 7, RETRY = 3, RETRY_MAX = 14 }

-- The time your stock has to last: days between restocks, from the times (seconds) restocks were posted. Long gaps
-- count for more, as a buyer is more likely to arrive during one (the mean weighted by length). Gaps over GAP_MAX
-- are time away and don't count. Nil with under GAP_SAMPLES gaps.
function Planner.RestockGap(times)
	local smart = Planner.SMART
	local sorted = {}
	for index, at in ipairs(times or {}) do sorted[index] = at end
	table.sort(sorted)
	local sum, squares, count = 0, 0, 0
	for index = 2, #sorted do
		local gap = (sorted[index] - sorted[index - 1]) / 86400
		if gap > 0 and gap <= smart.GAP_MAX then
			sum, squares, count = sum + gap, squares + gap * gap, count + 1
		end
	end
	if count < smart.GAP_SAMPLES then return nil end
	return math.max(smart.GAP_MIN, math.min(smart.GAP_MAX, squares / sum))
end

-- How much a sale earns against what an unsold unit costs, from 0 (nothing to gain) to 1 (nothing to lose): the
-- profit's share of profit plus deposit. Nil when the deposit isn't known.
function Planner.SmartMargin(profit, deposit)
	if not (profit and deposit) then return nil end
	if profit <= 0 then return 0 end
	return profit / (profit + math.max(0, deposit))
end

-- SmartGoal's gold limit: the most of goal (at least 1) whose making plus deposits fits SMART.GOLD_SHARE of
-- input.gold. What n cost to make: down the listings when input.costOf knows (buying more costs more per unit), else
-- n x input.unitCost.
local function Afford(input, goal)
	local budget, deposit = input.gold * Planner.SMART.GOLD_SHARE, input.deposit or 0
	local function Fits(n)
		local cost = input.costOf and input.costOf(n) or input.unitCost * n
		return cost + n * deposit <= budget
	end
	if Fits(goal) then return goal end
	local low, high = 1, goal - 1 -- the most that fits is in low..high, or none (then 1)
	while low < high do
		local mid = math.floor((low + high + 1) / 2)
		if Fits(mid) then low = mid else high = mid - 1 end
	end
	return low
end

-- How hard a day's expiries pull the goal down at a margin (0..1): the share cut per excess expiry, and the share of
-- expiries tolerated before any cut. A thin margin cuts harder and tolerates fewer; a keener level cuts less.
local function ExpiryCut(margin, eager)
	local smart = Planner.SMART
	return math.max(0.1, math.min(1, smart.CUT * (1.5 - margin) / eager)), smart.TOLERATE * margin
end

-- The days of sales and expiries inside the smart goal's window, with any results. Counts them on info: samples (sold
-- plus expired) and recentSold / recentExpired for the last few days.
local function WindowDays(list, info)
	local smart = Planner.SMART
	local days, samples = {}, 0
	for _, day in ipairs(list or {}) do
		if day.age >= 0 and day.age < smart.WINDOW and day.s + day.e > 0 then
			days[#days + 1] = day
			samples = samples + day.s + day.e
			if day.age < smart.RECENT then
				info.recentSold, info.recentExpired = info.recentSold + day.s, info.recentExpired + day.e
			end
		end
	end
	info.samples = samples
	return days
end

-- A stock goal from an item's own sales. input:
--   base      the default goal: where it starts, and what's used until there are MIN_SAMPLES results
--   days      { { age = days ago, s = sold, e = expired, d = copper of deposits lost on the expired ones (nil when
--             unknown) }, ... }, one per day, within WINDOW
--   profit    copper one sale earns (nil = unknown: nothing is weighed by deposit and nothing gets paused)
--   gap       days your stock has to last between restocks (default 1), gapKnown = true when measured
--   margin    Planner.SmartMargin (nil = unknown: SMART.MARGIN)
--   unsettled age of the newest day that still has auctions running: up to it nothing counts as sold out
--   unitCost  copper to make one, gold = copper held (both optional: without them gold is no limit)
--   costOf    function(n) -> copper to make n in one go, down the listings (optional: else n x unitCost)
--   pair      true for things bought two at a time
--   level     cautious to aggressive (default SMART.LEVEL)
-- The goal is recomputed from the history each time, oldest day first, starting at the default:
--   a day with expiries takes CUT x the expired share off it, past the share the margin tolerates (a smaller cut
--   with a good margin, a bigger one when cautious);
--   a day that sold with nothing expiring raises it a step (bigger with a good margin or when aggressive), as long as what sold in one
--   restock gap that day says there's room: never past sold x gap x (level / LEVEL) x (0.5 + margin).
-- A day's expiries are judged by the deposit they really lost (profit against d per expired unit), so auctions posted
-- for a short time, which cost little, move the goal less than long ones.
-- Pausing: when the deposits lost lately (results fade, PAUSE_HALF) are more than the sales earned, the goal is 0
-- and info.paused is set, with info.retryIn days to go. RETRY days after the last result one is tried again
-- (info.retry, goal 1); a try that earns more than it loses ends the pause, one that doesn't doubles the wait.
-- So it only goes under the default through expiries, and only over it by selling out. "Sold out" is an estimate:
-- the units listed on a past day aren't on record, only that all that came back that day had sold.
-- Returns the goal and { samples, learning, level, gap, gapKnown, margin, raised and lowered (days that moved it),
-- recentSold and recentExpired (the last RECENT days), lost and earned (copper, behind a pause), paused, retryIn,
-- retry, limited = "gold" when gold lowered it (full = the goal without that), pair }.
function Planner.SmartGoal(input)
	local smart = Planner.SMART
	local info = { pair = input.pair or nil, level = input.level or smart.LEVEL, gapKnown = input.gapKnown or nil,
		margin = input.margin, raised = 0, lowered = 0, recentSold = 0, recentExpired = 0 }
	info.gap = math.max(smart.GAP_MIN, math.min(smart.GAP_MAX, input.gap or 1))
	local days = WindowDays(input.days, info)
	local goal = input.base
	if info.samples < smart.MIN_SAMPLES then
		info.learning = true
	else
		table.sort(days, function(a, b) return a.age > b.age end)
		local eager = info.level / smart.LEVEL
		local margin = input.margin or smart.MARGIN
		local cut, tolerated = ExpiryCut(margin, eager)
		local up = 0.5 + margin
		local pace = math.max(0.5, math.min(2, eager))
		local level = input.base
		local profit = input.profit
		local lost, earned, expired, lastAge = 0, 0, 0, nil
		local pausedAt, wait
		for _, day in ipairs(days) do
			if day.e > 0 then
				-- By what these expiries really cost, when that's on record.
				local dayMargin = profit and day.d and Planner.SmartMargin(profit, day.d / day.e)
				local dayCut, dayTolerated = cut, tolerated
				if dayMargin then dayCut, dayTolerated = ExpiryCut(dayMargin, eager) end
				local excess = day.e / (day.s + day.e) - dayTolerated
				if excess > 0 then
					level = math.max(1, level * (1 - dayCut * excess))
					info.lowered = info.lowered + 1
				end
			end
			if profit then
				local dayLost, dayEarned = day.d or 0, day.s * profit
				if pausedAt then
					-- A result while paused is a try.
					if day.s > 0 and dayEarned >= dayLost then
						pausedAt, wait = nil, nil
						lost, earned, expired = dayLost, dayEarned, day.e
					elseif day.e > 0 then
						pausedAt, wait = day.age, math.min(wait * 2, smart.RETRY_MAX)
					end
				else
					local fade = lastAge and 0.5 ^ ((lastAge - day.age) / smart.PAUSE_HALF) or 1
					lost, earned, expired = lost * fade + dayLost, earned * fade + dayEarned, expired + day.e
					if day.e > 0 and expired >= smart.PAUSE_MIN and lost > earned then
						pausedAt, wait = day.age, smart.RETRY
					end
				end
				lastAge = day.age
			end
			if day.e == 0 and not (input.unsettled and day.age <= input.unsettled) then
				local room = day.s * info.gap * eager * up
				if room > level then
					level = math.min(level + math.max(1, smart.STEP * level) * up * pace, room)
					info.raised = info.raised + 1
				end
			end
		end
		-- To the nearest whole one, or the nearest pair.
		local unit = input.pair and 2 or 1
		goal = math.max(1, math.min(math.floor(level / unit + 0.5) * unit, smart.MAX))
		if pausedAt then
			info.lost, info.earned = lost, earned
			if pausedAt >= wait then
				info.retry = true
				goal = 1
			else
				info.paused, info.retryIn = true, wait - pausedAt
				return 0, info
			end
		end
	end
	if input.unitCost and input.unitCost > 0 and input.gold then
		local afford = Afford(input, goal)
		if afford < goal then
			info.full = input.pair and math.max(2, goal + goal % 2) or goal
			goal = afford
			info.limited = "gold"
		end
	end
	-- A whole pair: one more, or one fewer when gold is what holds it back.
	if input.pair then goal = math.max(2, info.limited and goal - goal % 2 or goal + goal % 2) end
	return goal, info
end

-- Units to post: what the goal still lacks on the AH, from what's in the bags and not needed by the queue.
function Planner.PostQuantity(goal, onAH, inBags, reserved)
	return math.max(0, math.min(goal - onAH, inBags - (reserved or 0)))
end

-- What one unit costs to craft by the cheapest known recipe. Nil when no recipe has a complete price.
function Planner.CraftUnitCost(ctx, itemID)
	local best
	for _, recipeID in ipairs(ctx.known[itemID] or {}) do
		local result = Planner.Profit(ctx, recipeID)
		if result and result.cost then
			local unit = result.cost / result.yield
			if not best or unit < best then best = unit end
		end
	end
	return best
end

-- The price to suggest for one unit, and whether it was raised to stop a post losing money. opts supplies:
--   lowest                 the cheapest listing right now, if any. Matched, not undercut (the user's choice).
--   scanned                the last scanned price, used with no listing to go on
--   breakEven              the price that just covers materials and the AH cut, if known
--   wholeSilver            the price can't contain copper. Rounds down, and up to cover the break-even.
-- Nil when there's nothing to base a price on, for the user to decide.
function Planner.PostPrice(opts)
	local step = opts.wholeSilver and 100 or 1
	local price = opts.scanned
	if opts.lowest then price = opts.lowest end
	if not price then return nil end
	price = math.max(step, math.floor(price / step) * step)
	if opts.breakEven and price < opts.breakEven then
		-- The margin stops floating point noise in the break-even costing a whole extra silver.
		return math.ceil(opts.breakEven / step - 1e-9) * step, true
	end
	return price
end

-- True when a vendor pays more for one than this price earns after the AH cut.
function Planner.BelowVendor(price, sellPrice, ahCut)
	return (sellPrice or 0) > 0 and sellPrice > math.floor(price * (1 - ahCut))
end

-- Materials the crafts in a plan still use, by item. Every alternative of a slot counts, since any of them may be used.
function Planner.ReservedMaterials(ctx, plan)
	local reserved = {}
	for _, craft in ipairs(plan.crafts) do
		local recipe = ctx.recipes[craft.recipeID]
		for _, slot in ipairs(recipe and recipe.r or {}) do
			for i = 2, #slot do
				reserved[slot[i]] = (reserved[slot[i]] or 0) + (slot[1] or 1) * craft.count
			end
		end
	end
	return reserved
end

-- Rows with something to craft first, then those already queued, then by profit.
local function RestockOrder(a, b)
	if (a.crafts > 0) ~= (b.crafts > 0) then return a.crafts > 0 end
	if ((a.queued or 0) > 0) ~= ((b.queued or 0) > 0) then return (a.queued or 0) > 0 end
	if a.net ~= b.net then return a.net > b.net end
	return a.itemID < b.itemID
end

-- RestockRows' recipe for an item: the most profitable of recipeIDs off cooldown (cooldown(recipeID) <= 0), else
-- the most profitable one. Profit results (Planner.Profit), nil when none has a profit.
local function BestRestockRecipe(ctx, recipeIDs, cooldown, minProfit, minMargin)
	-- One that earns the minimum goes before one that earns more gold but too little for its cost.
	local function Better(result, than)
		if not than then return true end
		local earns = Planner.EarnsEnough(result.net, result.margin, minProfit, minMargin)
		if earns ~= Planner.EarnsEnough(than.net, than.margin, minProfit, minMargin) then return earns end
		return result.net > than.net
	end
	local best, bestReady
	for _, recipeID in ipairs(recipeIDs) do
		local result = Planner.Profit(ctx, recipeID)
		if result and result.net then
			if Better(result, best) then best = result end
			if cooldown(recipeID) <= 0 and Better(result, bestReady) then bestReady = result end
		end
	end
	return bestReady or best
end

-- One row per profitable item the characters can make, using its most profitable recipe. opts supplies:
--   isSellable(itemID) -> true when it can go on the AH (false or nil leaves it out)
--   goal(itemID)       -> stock goal, nil while unknown
--   stock(itemID)      -> onAH, owned (onAH nil when auctions can't be seen)
--   queued(itemID)     -> units already planned by queue entries the user added
--   committed(itemID)  -> units and crafts of an earlier restock still on the queue (optional)
--   fullGoal(itemID)   -> the goal with no gold limit on it (optional; the goal when left out)
--   minProfit          -> minimum profit per craft, in copper
--   minMargin          -> minimum profit per craft as a share of its cost, 1 = 100% (optional; both must be met)
--   keepBelow          -> also list items earning less than the minimum (row.below = true, no crafts, nothing held
--                         counted for posting), so their goals stay in reach (#60)
--   share              -> part of the missing crafts to restock, 0.25 to 1 (optional; 1 = all): each row asks for
--                         that much of its crafts, rounded up (row.fullCrafts = what all of it would be) (#60)
--   stationBatch       -> goal multiplier for crafts needing a camp station (optional; nil or 1 = none): such a row
--                         asks for nothing while stock is at its goal; once under it, it crafts up to goal x this
--                         (row.batch), so one placed station makes a batch worth its cost
-- An earlier restock on the queue is committed: its materials may be bought already. So a row's crafts are only what
-- the goal lacks beyond it (row.queued = the crafts already there), and its item stays listed even when a price
-- moved and it no longer earns enough. It is only cut back (row.trim, in crafts) when the stock itself says so: more
-- on the AH, held and queued than the goal without its gold limit, as when expired auctions came back. Gold running
-- low after shopping never cuts it.
-- A recipe with a cooldown (ctx.cooldown: transmutes and the like) makes one craft per cooldown: a row of it asks for
-- 1 at most (row.cooldownWanted = what the goal wanted), and none while the crafter has it on cooldown (row.cooldown =
-- seconds left). Another recipe for the same item that's ready is picked first.
-- A recipe with a cooldown makes one craft at a time: none while it runs (row.cooldown = seconds left), one once it's
-- ready. row.cooldownWanted keeps what the goal asked for.
local function CooldownCap(row, left, hasCooldown)
	if not hasCooldown or row.crafts <= 0 then return end
	if left > 0 then
		row.cooldown, row.cooldownWanted, row.crafts = left, row.crafts, 0
	elseif row.crafts > 1 then
		row.cooldownWanted, row.crafts = row.crafts, 1
	end
end

function Planner.RestockRows(ctx, opts)
	local rows = {}
	local function Cooldown(recipeID)
		if not ctx.cooldown then return 0, false end
		return ctx.cooldown(ctx.crafter and ctx.crafter(recipeID) or ctx.me, recipeID)
	end
	for itemID, recipeIDs in pairs(ctx.known) do
		if opts.isSellable(itemID) then
			local best = BestRestockRecipe(ctx, recipeIDs, Cooldown, opts.minProfit, opts.minMargin)
			local goal = opts.goal(itemID)
			local units, queued = 0, 0
			if opts.committed then units, queued = opts.committed(itemID) end
			local earns = best and Planner.EarnsEnough(best.net, best.margin, opts.minProfit, opts.minMargin)
			if best and goal and (earns or queued > 0 or opts.keepBelow) then
				local onAH, owned = opts.stock(itemID)
				local yield = MinimumYield(ctx.recipes[best.recipeID])
				local planned = opts.queued(itemID) + units
				local row = {
					itemID = itemID, recipeID = best.recipeID, net = best.net, margin = best.margin, goal = goal, onAH = onAH, owned = owned,
					crafts = earns and Planner.RestockCrafts(goal, onAH or 0, owned, planned, yield) or 0,
					yield = yield,
				}
				-- A camp station costs the same for 1 craft or 30: once stock falls under the goal, a station craft
				-- is made up to the bigger batch goal, and the rest waits in the bags until it's posted.
				local batch = (opts.stationBatch or 1) > 1 and Planner.StationKey(ctx.recipes[best.recipeID])
					and math.ceil(goal * opts.stationBatch) or nil
				if batch and batch > goal then
					row.batch = batch
					-- A restock already queued for it means a station anyway: that one is topped up to the batch too.
					if earns and (row.crafts > 0 or queued > 0) then
						row.crafts = Planner.RestockCrafts(batch, onAH or 0, owned, planned, yield)
					end
				end
				CooldownCap(row, Cooldown(best.recipeID))
				-- Units held or queued already that will go on the AH: their deposits have to be paid too.
				local wholeGoal = math.max(goal, opts.fullGoal and opts.fullGoal(itemID) or goal)
				row.holds = math.max(0, math.min(owned + planned, wholeGoal - (onAH or 0)))
				if not earns and queued == 0 then row.below, row.holds = true, 0 end
				local share = opts.share or 1
				if share < 1 and row.crafts > 1 then
					row.fullCrafts, row.crafts = row.crafts, math.ceil(row.crafts * share)
				end
				if queued > 0 then
					row.queued = queued
					local full = wholeGoal
					if row.batch then full = math.ceil(full * opts.stationBatch) end
					local excess = (onAH or 0) + owned + planned - full
					local trim = math.min(queued, math.floor(excess / yield))
					if trim > 0 then row.trim = trim end
				end
				rows[#rows + 1] = row
			end
		end
	end
	table.sort(rows, RestockOrder)
	return rows
end

-- Decides a queued restock again at what its materials really cost. New restock crafts are picked at each material's
-- cheapest listing (no searching needed); once queued, the auction house reads every listing of what the queue buys
-- (ctx.ahDepth, see Planner.DepthCost), and the queue's buying goes further down them than the first craft does. So
-- the whole queue is planned, every material it buys counts at the average it really pays, and a restock entry
-- (entry.restock) earning less than minProfit a craft, or minMargin of its cost, at those prices is cut to the most crafts that still earn it:
-- the worst first, as each cut leaves cheaper listings for the rest. Entries queued by hand are never cut, but their
-- buying counts. Materials whose listings weren't read stay at the cheapest listing; with none read nothing is cut.
-- Returns the cuts: { { index = in queue, recipeID, from = crafts, to = crafts, net = profit a craft at the averages
-- before the cut }, ... } in queue order.
function Planner.RestockTrim(ctx, queue, minProfit, minMargin)
	local entries, wanted = {}, {}
	for index, entry in ipairs(queue or {}) do
		local copy = { recipeID = entry.recipeID, qty = entry.qty, char = entry.char }
		entries[#entries + 1] = copy
		if entry.restock and (entry.qty or 0) > 0 then
			wanted[#wanted + 1] = { index = index, entry = copy, from = entry.qty }
		end
	end
	if #wanted == 0 then return {} end

	-- Profit and margin per craft of a recipe with every material at the average the plan pays (nil when no listing says
	-- anything the scan didn't).
	local function Averaged()
		local plan = Planner.BuildPlan(ctx, entries)
		local average
		for itemID, count in pairs(plan.buy) do
			if plan.deep[itemID] and plan.paid[itemID] and count > 0 then
				local unit = plan.paid[itemID] / count
				if unit ~= ctx.ahPrice(itemID) then
					average = average or {}
					average[itemID] = unit
				end
			end
		end
		if not average then return nil end
		local priced = PricedAt(ctx, average)
		return function(recipeID)
			local result = Planner.Profit(priced, recipeID)
			if result then return result.net, result.margin end
		end
	end
	local function Earns(net, margin)
		return net == nil or Planner.EarnsEnough(net, margin, minProfit, minMargin)
	end

	local nets = {}
	for _ = 1, #wanted + 1 do
		local Net = Averaged()
		if not Net then break end
		local worst, worstNet
		for _, item in ipairs(wanted) do
			local net, margin
			if item.entry.qty > 0 then net, margin = Net(item.entry.recipeID) end
			if net and not Earns(net, margin) and (not worst or net < worstNet) then worst, worstNet = item, net end
		end
		if not worst then break end
		nets[worst] = nets[worst] or worstNet
		-- The most crafts of it that still earn enough: its materials only get dearer with the count.
		local entry = worst.entry
		local low, high = 0, entry.qty - 1
		while low < high do
			local middle = math.ceil((low + high) / 2)
			entry.qty = middle
			local At = Averaged()
			if not At or Earns(At(entry.recipeID)) then low = middle else high = middle - 1 end
		end
		entry.qty = low
	end

	local cuts = {}
	for _, item in ipairs(wanted) do
		if item.entry.qty < item.from then
			cuts[#cuts + 1] = { index = item.index, recipeID = item.entry.recipeID, from = item.from,
				to = item.entry.qty, net = nets[item] }
		end
	end
	return cuts
end

function Planner.SortRestock(rows)
	table.sort(rows, RestockOrder)
end

-- Fits a restock to your gold. rows are RestockRows; queue holds the entries queued by hand, whose materials are paid
-- for first. When the materials for every row cost more than the gold left, the rows giving the most profit for
-- their material cost are kept and the rest cut down: row.wanted is then what the goal asks and row.crafts what the
-- gold covers. Costs are what a plan would really spend, so materials already held are free.
-- Gold to post everything is kept back: a row with deposit (copper per unit) has it set aside for the units it
-- already holds or has queued (row.holds) and for each new craft (row.yield units), so a restock never leaves you
-- with items and no gold to list them. Returns nil when nothing needs crafting, else { gold, queued = cost of the
-- hand-queued entries, full = material cost of the whole restock, fullDeposit = deposits to post all of it, cost =
-- material cost of what's kept, deposit = deposits kept back for what's kept and held, short = true when it was cut,
-- keep }. keep (copper, optional) is gold the restock leaves alone on top of the deposits: buying usually costs more
-- than the last scan said, since only the cheapest listing is known.
Planner.RESTOCK_KEEP = 10000 -- copper, until the player sets their own

-- An amount typed as "1g 50s 20c" (any part alone, any order, spaces optional), in copper; a bare number is gold.
-- nil when it isn't an amount.
function Planner.ParseMoney(text)
	text = (text or ""):lower():gsub("%s+", "")
	if text == "" then return nil end
	if text:match("^%d+$") then return tonumber(text) * 10000 end
	local total, seen = 0, {}
	local rest = text:gsub("(%d+)([gsc])", function(number, unit)
		if seen[unit] then seen.bad = true end
		seen[unit] = true
		total = total + tonumber(number) * (unit == "g" and 10000 or unit == "s" and 100 or 1)
		return ""
	end)
	if rest ~= "" or seen.bad then return nil end
	return total
end

-- Copper as "1g 50s 20c", leaving out the parts that are zero ("0c" for nothing).
function Planner.MoneyText(copper)
	copper = math.max(0, math.floor((copper or 0) + 0.5))
	local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
	local parts = {}
	if g > 0 then parts[#parts + 1] = g .. "g" end
	if s > 0 then parts[#parts + 1] = s .. "s" end
	if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
	return table.concat(parts, " ")
end
function Planner.RestockBudget(ctx, rows, queue, gold, keep)
	keep = math.max(0, math.min(gold, math.floor(keep or 0)))
	local entries = {}
	for _, entry in ipairs(queue or {}) do entries[#entries + 1] = entry end
	local first = #entries + 1
	local function Cost() return Planner.BuildPlan(ctx, entries).cost end
	local base = first > 1 and Cost() or 0

	local wanted = {}
	for _, row in ipairs(rows) do
		row.wanted = nil
		if row.crafts > 0 then
			wanted[#wanted + 1] = row
			entries[#entries + 1] = { recipeID = row.recipeID, qty = row.crafts }
		end
	end
	if #wanted == 0 then return nil end
	-- Deposits: for what's held or queued whatever is crafted, and per craft of a row.
	local reserve, perCraft, newDeposits = 0, {}, 0
	for _, row in ipairs(rows) do
		local deposit = row.deposit or 0
		reserve = reserve + deposit * (row.holds or 0)
		perCraft[row.recipeID] = deposit * (row.yield or 1)
		if row.crafts > 0 then newDeposits = newDeposits + perCraft[row.recipeID] * row.crafts end
	end
	reserve, newDeposits = math.ceil(reserve), math.ceil(newDeposits)
	local info = { gold = gold, queued = base, full = Cost() - base, fullDeposit = reserve + newDeposits, keep = keep }
	local budget = math.max(0, gold - keep - base - reserve)
	if info.full + newDeposits <= budget then
		info.cost, info.deposit = info.full, info.fullDeposit
		return info
	end

	-- Most profit per copper of materials first; free ones before all.
	for index = #entries, first, -1 do entries[index] = nil end
	local value = {}
	for index, row in ipairs(wanted) do
		local result = Planner.Profit(ctx, row.recipeID)
		local cost = result and result.cost or 0
		value[row] = { cost > 0 and row.net / cost or math.huge, index }
	end
	table.sort(wanted, function(a, b)
		if value[a][1] ~= value[b][1] then return value[a][1] > value[b][1] end
		return value[a][2] < value[b][2]
	end)
	-- The most crafts of an entry that fit `room`, by Price(): cost only grows with the count.
	local function Fit(entry, most, room, Price)
		local low, high = 0, most
		while low < high do
			local middle = math.ceil((low + high) / 2)
			entry.qty = middle
			if Price() <= room then low = middle else high = middle - 1 end
		end
		entry.qty = low
		return low
	end

	-- First each row on its own beside the hand-queued entries: small plans, so this stays quick with many rows.
	-- Held materials two rows both want are counted free twice here, which the check below puts right.
	local kept, left = {}, budget
	local alone = { recipeID = 0, qty = 0 }
	entries[first] = alone
	for _, row in ipairs(wanted) do
		alone.recipeID = row.recipeID
		local per = perCraft[row.recipeID]
		local function Price() return Cost() - base + math.ceil(alone.qty * per) end
		local fit = Fit(alone, row.crafts, left, Price)
		if fit < row.crafts then row.wanted, row.crafts = row.crafts, fit end
		if fit > 0 then
			left = left - Price()
			kept[#kept + 1] = { recipeID = row.recipeID, qty = fit, row = row }
		end
	end

	-- Then all of them together, cutting from the least valuable end until the real cost fits.
	for index, entry in ipairs(kept) do entries[first + index - 1] = entry end
	local function Fees()
		local fees = 0
		for _, entry in ipairs(kept) do fees = fees + entry.qty * perCraft[entry.recipeID] end
		return math.ceil(fees)
	end
	local function Price() return Cost() - base + Fees() end
	local spent = Price()
	for index = #kept, 1, -1 do
		if spent <= budget then break end
		local entry = kept[index]
		local row = entry.row
		local fit = Fit(entry, entry.qty - 1, budget, Price)
		row.wanted, row.crafts = row.wanted or (row.crafts), fit
		spent = Price()
	end
	info.cost, info.deposit, info.short = Cost() - base, reserve + Fees(), true
	return info
end

-- Listing depth. A scan only knows an item's cheapest listing, but buying fifty takes the dearer ones after it too.
-- depth = { { price, units }, ... }, cheapest first: the listings a search of that item showed (depth.more = true
-- when there are more listings than it holds). Returns what `count` units cost after the first `taken`, which are
-- spoken for: the cost (nil with nothing to price by), units bought at the auction house, units bought from the
-- vendor, and units past the last listing known.
--   ceiling   the vendor's price, if one sells it: listings at or above it are left alone and the vendor sells the rest
--   fallback  the price to count units past the last listing at, when there are no listings at all
-- Units past the last listing count at the dearest one.
function Planner.DepthCost(depth, taken, count, ceiling, fallback)
	local cost, listed, left, last = 0, 0, count, nil
	for _, tier in ipairs(depth) do
		if left <= 0 then break end
		local price, units = tier[1], tier[2]
		if ceiling and price >= ceiling then break end
		last = price
		local skipped = math.min(taken, units)
		taken = taken - skipped
		local use = math.min(units - skipped, left)
		cost, listed, left = cost + use * price, listed + use, left - use
	end
	if left <= 0 then return cost, listed, 0, 0 end
	if ceiling then return cost + left * ceiling, listed, left, 0 end
	local unit = last or fallback
	if not unit then return nil, count, 0, left end
	return cost + left * unit, count, 0, left
end

-- Camp stations a recipe needs as one key ("Fermenter", "Loom+Spinning Wheel"), nil for none.
function Planner.StationKey(recipe)
	if not recipe or not recipe.f or #recipe.f == 0 then return nil end
	local names = {}
	for _, name in ipairs(recipe.f) do table.insert(names, name) end
	table.sort(names)
	return table.concat(names, "+")
end

-- The crafts in an order that keeps every station's crafts one after another, as a station placed at a campfire
-- stands only for a while and the next can't be placed for an hour. Materials are still made before what needs
-- them (a craft can only wait for crafts listed before it, the plan's own order); crafts needing no station come
-- first, so a station's group isn't split by a material made halfway through.
function Planner.GroupByStation(ctx, crafts)
	local keys, any = {}, false
	for i, craft in ipairs(crafts) do
		keys[i] = Planner.StationKey(ctx.recipes[craft.recipeID])
		any = any or keys[i] ~= nil
	end
	if not any then return crafts end
	local makers = {}
	for i, craft in ipairs(crafts) do
		local recipe = ctx.recipes[craft.recipeID]
		if recipe and recipe.o then
			makers[recipe.o] = makers[recipe.o] or {}
			table.insert(makers[recipe.o], i)
		end
	end
	local needs = {}
	for i, craft in ipairs(crafts) do
		needs[i] = {}
		local recipe = ctx.recipes[craft.recipeID]
		for _, slot in ipairs(recipe and recipe.r or {}) do
			for s = 2, #slot do
				for _, j in ipairs(makers[slot[s]] or {}) do
					if j < i then needs[i][j] = true end
				end
			end
		end
	end
	local done, order, last = {}, {}, nil
	for _ = 1, #crafts do
		local same, plain, other
		for i = 1, #crafts do
			if not done[i] then
				local ready = true
				for j in pairs(needs[i]) do
					if not done[j] then
						ready = false
						break
					end
				end
				if ready then
					if last and keys[i] == last then
						same = i
						break
					end
					if keys[i] == nil then plain = plain or i else other = other or i end
				end
			end
		end
		local pick = same or plain or other
		done[pick] = true
		table.insert(order, crafts[pick])
		last = keys[pick]
	end
	return order
end

-- Camp stations stand only a while once placed (state.window seconds), and placing one starts a cooldown every
-- station shares (state.cooldown = seconds until another can go down). ctx.campState() -> { window, cooldown,
-- itemID = the station placed and still standing, left = seconds it still stands } (nil: no limits known).
-- How long the station `name` gives you now: seconds, and why ("placed": yours stands that long still, "cooldown":
-- none can be placed yet, "free": a new one stands that long). nil without a known state.
function Planner.CampWindow(ctx, state, name)
	if not state then return nil end
	if state.itemID and ctx.stationItems then
		for _, itemID in ipairs(ctx.stationItems(name)) do
			if itemID == state.itemID then return math.max(0, state.left or 0), "placed" end
		end
	end
	if (state.cooldown or 0) > 0 then return 0, "cooldown" end
	return state.window or 0, "free"
end

-- What one of these camp items costs you: nothing when one is placed (it's used up), else the cheapest to buy or
-- craft, also when one is held (bags, bank, mail, alts): it could be sold instead. A held one with no price counts
-- as 0; nil when none can be had.
local function CampItemCost(ctx, items)
	if ctx.campPlaced and ctx.campPlaced(items) then return 0 end
	local best, anyHeld
	for _, itemID in ipairs(items) do
		local held = (ctx.ownStock(itemID) or 0) + (ctx.mailStock and ctx.mailStock(itemID) or 0)
		for _, alt in ipairs(ctx.altStock and ctx.altStock(itemID) or {}) do held = held + alt.count end
		if held > 0 then anyHeld = true end
		local cost = Planner.ItemCost(ctx, itemID)
		if cost and (not best or cost < best) then best = cost end
	end
	return best or anyHeld and 0 or nil
end

-- A station's rows fitted into room seconds, most profit per second first: the profit of what fits, and the crafts
-- kept for each row (kept[row]).
local function FitWindow(rows, room, secondsOf)
	local list = {}
	for _, row in ipairs(rows) do list[#list + 1] = row end
	table.sort(list, function(a, b)
		local left, right = a.net / secondsOf(a.recipeID), b.net / secondsOf(b.recipeID)
		if left ~= right then return left > right end
		return a.itemID < b.itemID
	end)
	local value, kept = 0, {}
	for _, row in ipairs(list) do
		local each = secondsOf(row.recipeID)
		local fit = math.max(0, math.min(row.crafts, math.floor(room / each)))
		room = room - fit * each
		kept[row] = fit
		value = value + fit * row.net
	end
	return value, kept
end

-- Station crafts already queued: seconds of crafting per station (less what the rows' trims take off it), and the
-- stations the queue is set on ({ [key] = true }, nil when none).
local function QueuedStationTime(ctx, rows, queue, secondsOf)
	local used, committed = {}, nil
	for _, entry in ipairs(queue or {}) do
		local key = Planner.StationKey(ctx.recipes[entry.recipeID])
		if key and (entry.qty or 0) > 0 then
			used[key] = (used[key] or 0) + entry.qty * secondsOf(entry.recipeID)
			committed = committed or {}
			committed[key] = true
		end
	end
	for _, row in ipairs(rows) do
		local key = (row.trim or 0) > 0 and Planner.StationKey(ctx.recipes[row.recipeID])
		if key and used[key] then used[key] = math.max(0, used[key] - row.trim * secondsOf(row.recipeID)) end
	end
	return used, committed
end

-- One camp station an hour: they share the cooldown, and one placed stands only state.window seconds. So a restock
-- uses one station at most: the one whose crafts earn the most once the station itself (and a campfire kit) is paid
-- for, with its crafts cut to what fits its window; rows needing any other station get no crafts. queue = the queue's
-- entries: station crafts already on it use the window first, and a station they need is the one used (it gets
-- placed anyway, so it costs nothing more). A station placed and standing is the only one, for the time it has
-- left; on cooldown with none standing, no station crafts at all.
-- Each row it changes gets row.camp = { station = key, wanted = crafts before, and either cut = "other" (another
-- station, info.station, pays more), "queued" (the queue already uses info.queued), "cooldown", "two" (needs two
-- stations), "loss" (the station costs more than its crafts earn), "none" (no station to be had), or fit = crafts
-- kept with window = seconds, placed = true when standing }. Returns nil when no row needs a station, else info =
-- { station = key kept or nil, value = profit of its crafts, cost = station + kit, window, cooldown, placed, queued,
-- cut = rows cut }.
function Planner.RestockStations(ctx, rows, queue)
	local state = ctx.campState and ctx.campState()
	if not state then return nil end
	local secondsOf = ctx.craftSeconds or function() return 3 end
	local groups, order = {}, {}
	for _, row in ipairs(rows) do
		local key = row.crafts > 0 and Planner.StationKey(ctx.recipes[row.recipeID])
		if key then
			if not groups[key] then
				groups[key] = {}
				order[#order + 1] = key
			end
			table.insert(groups[key], row)
		end
	end
	if #order == 0 then return nil end
	local used, committed = QueuedStationTime(ctx, rows, queue, secondsOf)
	local info = { cooldown = state and state.cooldown or 0, cut = 0 }
	if committed then
		for key in pairs(committed) do
			if not info.queued or key < info.queued then info.queued = key end
		end
	end
	local fireCost
	local function FireCost()
		if fireCost == nil then
			fireCost = ctx.campfireItems and CampItemCost(ctx, ctx.campfireItems()) or 0
			fireCost = fireCost or 0
		end
		return fireCost
	end
	-- Each station's crafts that fit its window, most profit per second first, and what using it earns.
	local fits, best, bestScore = {}, nil, nil
	for _, key in ipairs(order) do
		local seconds, why = Planner.CampWindow(ctx, state, key)
		if key:find("+", 1, true) then why = "two" end
		local cost = 0
		if why == "free" and not (committed and committed[key]) then
			cost = CampItemCost(ctx, ctx.stationItems and ctx.stationItems(key) or {})
			if cost then cost = cost + FireCost() else why = "none" end
		end
		if committed and not committed[key] and why == "free" then why = "other" end
		local candidate = why == "free" or why == "placed"
		if candidate then
			local value, kept = FitWindow(groups[key], (seconds or math.huge) - (used[key] or 0), secondsOf)
			local score = value - cost
			fits[key] = { kept = kept, value = value, cost = cost, seconds = seconds, placed = why == "placed" }
			-- One that's standing or queued already is used even when nothing more fits: its rows say so.
			local set = why == "placed" or (committed and committed[key])
			if (score > 0 or set) and (not bestScore or score > bestScore) then best, bestScore = key, score end
		end
		groups[key].why = why
	end
	info.station = best
	if best then
		local chosen = fits[best]
		info.value, info.cost, info.window, info.placed = chosen.value, chosen.cost, chosen.seconds, chosen.placed
	end
	for _, key in ipairs(order) do
		for _, row in ipairs(groups[key]) do
			local camp = { station = key, wanted = row.crafts }
			if key == best then
				local fit = fits[key].kept[row]
				if fit < row.crafts then
					camp.fit, camp.window, camp.placed = fit, fits[key].seconds, fits[key].placed
					row.camp, row.crafts = camp, fit
				end
			else
				local why = groups[key].why
				if why == "free" or why == "placed" then
					camp.cut = best and "other" or "loss"
				elseif why == "other" then
					camp.cut = "queued"
				else
					camp.cut = why
				end
				row.camp, row.crafts = camp, 0
				info.cut = info.cut + 1
			end
		end
	end
	return info
end

-- Turns the queue into crafts (materials before the items that need them), purchases and alt pickups. With farming
-- set nothing comes from the AH: anything that can be made gets made, what a vendor sells is bought there as it can't
-- be farmed anyway, and the rest goes on plan.farm. Bars with no known recipe go on plan.smelt.
-- Materials already held are used first in both plans; what has to come out of the bank goes on plan.bank.
-- The to-do list for the logged-in character (ctx.me): their own queued crafts, the sub-crafts and materials those
-- need, and where to get them. Queued crafts another character makes are only noted in plan.elsewhere (crafts per
-- character): their materials are bought, gathered and made on that character, when you log in there. Sub-crafts are
-- made by the character who needs them, so a material only an alt can make is bought (or gathered) instead. Without
-- ctx.me every entry is planned here, as before.
-- With ctx.ahDepth(itemID) (see Planner.DepthCost; nil for an item never searched) buying is costed down the
-- listings, each purchase after the ones the plan already makes of that item, so plan.cost is what the whole
-- shopping trip costs and a craft is weighed against what buying that many really costs. plan.paid[itemID] = copper
-- for the units bought at the auction house, plan.deep[itemID] = true when that came from listings, and
-- plan.thin[itemID] = units wanted beyond everything listed.
function Planner.BuildPlan(ctx, queue, farming, wanted)
	local plan = { crafts = {}, buy = {}, vendor = {}, fetch = {}, bank = {}, mail = {}, farm = {}, smelt = {}, cost = 0,
		elsewhere = {}, paid = {}, deep = {}, thin = {} }
	local bags, bank, mail, alts = {}, {}, {}, {}
	local craftIndex = {}
	local active = {}

	-- A recipe this character can use for a material right now.
	local function Usable(recipeID, char)
		local recipe = ctx.recipes[recipeID]
		if not recipe or recipe.x or active[recipeID] then return false end
		-- A recipe on cooldown (a transmute) can't make the material now: buy it instead.
		if ctx.cooldown and char and ctx.cooldown(char, recipeID) > 0 then return false end
		return not (ctx.knows and char) or ctx.knows(char, recipeID)
	end

	local function Load(itemID)
		if bags[itemID] ~= nil then return end
		local total = ctx.ownStock(itemID) or 0
		local inBank = math.min(ctx.bankStock and ctx.bankStock(itemID) or 0, total)
		bags[itemID], bank[itemID] = total - inBank, inBank
		mail[itemID] = ctx.mailStock and ctx.mailStock(itemID) or 0
	end

	local function OwnLeft(itemID)
		Load(itemID)
		return bags[itemID] + mail[itemID] + bank[itemID]
	end

	-- Crafted leftovers end up in the bags.
	local function AddToBags(itemID, count)
		Load(itemID)
		bags[itemID] = bags[itemID] + count
	end

	local function AltsLeft(itemID)
		if alts[itemID] == nil then
			alts[itemID] = {}
			for _, alt in ipairs(ctx.altStock(itemID) or {}) do
				table.insert(alts[itemID], { name = alt.name, count = alt.count })
			end
		end
		return alts[itemID]
	end

	-- What buying count of an item costs: at the auction house or from a vendor, whichever is cheaper, and down the
	-- listings when they're known, after the units the plan already buys there plus `ahead` (units an estimate in
	-- progress buys). Returns the cost (nil without a price), the units from the auction house, the units from the
	-- vendor, the units past every listing, and true when listings priced it.
	local function Quote(itemID, count, ahead)
		local ah, vendor = Priced(ctx.ahPrice(itemID)), Priced(ctx.vendorPrice(itemID))
		local depth = ctx.ahDepth and ctx.ahDepth(itemID)
		if not depth then
			local useVendor = vendor and (not ah or vendor < ah)
			local unit = useVendor and vendor or ah
			return unit and unit * count, useVendor and 0 or count, useVendor and count or 0, 0, false
		end
		local cost, fromAH, fromVendor, beyond =
			Planner.DepthCost(depth, (plan.buy[itemID] or 0) + (ahead or 0), count, vendor, ah)
		return cost, fromAH, fromVendor, depth.more and 0 or beyond, true
	end

	-- Mailing an item over from an alt costs POSTAGE per attachment (one per stack): worth it only when buying the
	-- same units (after `ahead` already bought) costs at least that, so one Linen Cloth is bought, not mailed. True
	-- while farming (nothing is bought then), without a price to compare, or with the stack size not loaded yet.
	local function WorthMailing(itemID, count, ahead)
		local stack = not farming and ctx.stackSize and ctx.stackSize(itemID)
		if not stack then return true end
		local buy = Quote(itemID, count, ahead)
		return not buy or buy >= math.ceil(count / math.max(1, stack)) * Planner.POSTAGE
	end

	-- Takes up to count of an item from one place's stock, noting it on the plan's step for that place (taken[itemID],
	-- none for the bags). Returns how many are still missing.
	local function Draw(stock, taken, itemID, count)
		local take = math.min(stock[itemID], count)
		if take > 0 then
			stock[itemID] = stock[itemID] - take
			if taken then taken[itemID] = (taken[itemID] or 0) + take end
		end
		return count - take
	end

	-- Takes up to count of an item from stock: bags, mailbox (what you just bought waits there), bank, then alts
	-- (each alt's share only when it's worth its postage).
	-- Returns how many are still missing.
	local function TakeFromStock(itemID, count)
		Load(itemID)
		count = Draw(bags, nil, itemID, count)
		count = Draw(mail, plan.mail, itemID, count)
		count = Draw(bank, plan.bank, itemID, count)
		for _, alt in ipairs(AltsLeft(itemID)) do
			if count <= 0 then break end
			local take = math.min(alt.count, count)
			if take > 0 and WorthMailing(itemID, take) then
				alt.count = alt.count - take
				count = count - take
				plan.fetch[alt.name] = plan.fetch[alt.name] or {}
				plan.fetch[alt.name][itemID] = (plan.fetch[alt.name][itemID] or 0) + take
			end
		end
		return count
	end

	local Require, Acquire

	-- How many of an item can still be had from bags, bank and alts, without taking them.
	local function Available(itemID)
		local count = OwnLeft(itemID)
		for _, alt in ipairs(AltsLeft(itemID)) do count = count + alt.count end
		return count
	end

	-- How many of count units an estimate can take from stock, after the taken[itemID] it already counts on: all that's
	-- held here, an alt's only when worth the postage (as one alt's mail: estimates don't track who holds what).
	local function Held(itemID, count, taken)
		local own, used = OwnLeft(itemID), taken[itemID] or 0
		local fromOwn = math.min(math.max(0, own - used), count)
		local fromAlts = math.min(math.max(0, Available(itemID) - math.max(own, used)), count - fromOwn)
		if fromAlts > 0 and not WorthMailing(itemID, fromAlts, taken[-itemID]) then fromAlts = 0 end
		return fromOwn + fromAlts
	end

	local function Purchase(itemID, count)
		local cost, fromAH, fromVendor, beyond, deep = Quote(itemID, count)
		if fromVendor > 0 then plan.vendor[itemID] = (plan.vendor[itemID] or 0) + fromVendor end
		if fromAH > 0 then
			plan.buy[itemID] = (plan.buy[itemID] or 0) + fromAH
			if deep then plan.deep[itemID] = true end
			if beyond > 0 then plan.thin[itemID] = (plan.thin[itemID] or 0) + beyond end
		end
		if cost then
			plan.cost = plan.cost + cost
			if fromAH > 0 then
				local vendor = fromVendor > 0 and Priced(ctx.vendorPrice(itemID)) or 0
				plan.paid[itemID] = (plan.paid[itemID] or 0) + cost - fromVendor * vendor
			end
		else
			plan.unpriced = true
		end
	end

	-- What getting count of an item costs, the cheapest way this character has: what's held (bags, mail, bank, alts)
	-- is used first but counts at its market price (HeldValue: it could be sold or used for something else instead),
	-- the rest is bought or crafted, whichever costs less, with a craft's own materials costed the same way. So wool
	-- in the bank makes the bolt only when the wool's worth is less than buying the bolt.
	-- taken[itemID] = stock an estimate in progress already counts on, so it isn't counted twice by two materials
	-- that need the same thing; each branch works on its own copy, as a branch not chosen takes nothing.
	-- taken[-itemID] = units the estimate already buys at the auction house, so the next ones cost what the listings
	-- after those ask. Crafting part and buying the rest is weighed too, as the cheap listings of the ore can make the
	-- first bars and the bars' own listings the rest. Returns the spend (nil when something still to get has no
	-- price), the recipe to craft with and its crafts
	-- (nil: buy all), and the taken table after it.
	local SPEND_DEPTH = 8
	local Spend

	-- plan.compare = items whose listings decide a buy-or-craft choice: the material and what a recipe makes it from,
	-- so the auction house check can read both sides and buying 50 isn't weighed at the cheapest one's price.
	plan.compare = {}
	local function NoteChoice(itemID, recipeID)
		if Priced(ctx.ahPrice(itemID)) then plan.compare[itemID] = true end
		for _, slot in ipairs(ctx.recipes[recipeID].r or {}) do
			for i = 2, #slot do
				if Priced(ctx.ahPrice(slot[i])) then plan.compare[slot[i]] = true end
			end
		end
	end

	local function CopyTaken(taken)
		local copy = {}
		for itemID, count in pairs(taken) do copy[itemID] = count end
		return copy
	end

	-- What units of a held item are worth: their market price (cheapest of auction house, vendor or crafting at
	-- market), not nothing. Without a price they can't be valued and count as 0.
	local function HeldValue(itemID, units)
		if units <= 0 then return 0 end
		return (Planner.ItemCost(ctx, itemID) or 0) * units
	end

	local function CraftSpend(recipeID, crafts, char, taken, depth)
		local recipe = ctx.recipes[recipeID]
		local spend = 0
		for _, slot in ipairs(recipe.r or {}) do
			local missing = (slot[1] or 1) * crafts
			for i = 2, #slot do
				local use = Held(slot[i], missing, taken)
				taken[slot[i]] = (taken[slot[i]] or 0) + use
				spend = spend + HeldValue(slot[i], use)
				missing = missing - use
			end
			if missing > 0 then
				local bestSpend, bestTaken
				for i = 2, #slot do
					local cost, _, _, after = Spend(slot[i], missing, char, CopyTaken(taken), depth + 1)
					if cost and (not bestSpend or cost < bestSpend) then bestSpend, bestTaken = cost, after end
				end
				if not bestSpend then return nil end
				spend, taken = spend + bestSpend, bestTaken
			end
		end
		return spend, taken
	end

	-- A material's craft that needs a camp station (an oil at a Fermenter) uses up a station and a campfire kit, so
	-- both count against buying the material (#71): nothing when the station is placed, when a queued craft needs it
	-- anyway (campUsed) or when the estimate already pays for it (taken[name], taken.camp = any station).
	-- blocked = why it can't be made now, so the material is bought when anyone sells it: "cooldown" (no station can be
	-- placed yet), "other" (the queue uses another station, and they share the cooldown), "none" (no station to be had).
	-- plan.campSkipped[recipeID] = why a material's recipe was passed over: those, or "cost". For /cff diag.
	-- plan.campUsed = { [station name] = true } the plan's stations; ctx.campUsed = those of the whole queue's plan.
	local campUsed, campCosts = {}, {}
	plan.campUsed, plan.campSkipped = campUsed, {}
	-- plan.smallSaving[recipeID] = true: a material's recipe is cheaper than buying, but by too little (ctx.minSaving).
	plan.smallSaving = {}
	for name in pairs(ctx.campUsed or {}) do campUsed[name] = true end
	local campState
	local function CampState()
		if campState == nil then campState = ctx.campState and ctx.campState() or false end
		return campState or nil
	end
	local function NeedStations(recipeID, used)
		for _, name in ipairs(ctx.recipes[recipeID].f or {}) do used[name] = true end
	end
	-- What the items of one kind (a station by name, or "Campfire") cost, false when none can be had.
	local function CampCost(name, items)
		if campCosts[name] == nil then campCosts[name] = CampItemCost(ctx, items) or false end
		return campCosts[name]
	end
	local function CampSpend(recipeID, taken)
		local stations = ctx.stationItems and ctx.recipes[recipeID].f or {}
		local cost, blocked, new = 0, nil, false
		for _, name in ipairs(stations) do
			local _, why = Planner.CampWindow(ctx, CampState(), name)
			if why == "cooldown" then
				blocked = "cooldown"
			elseif why ~= "placed" and not campUsed[name] and not taken[name] then
				if CampState() and (new or taken.camp or next(campUsed)) then blocked = blocked or "other" end
				local station = CampCost(name, ctx.stationItems(name))
				if not station then blocked = blocked or "none" end
				cost, new = cost + (station or 0), true
			end
		end
		if new and not taken.camp and not next(campUsed) and ctx.campfireItems then
			cost = cost + (CampCost("Campfire", ctx.campfireItems()) or 0)
		end
		return cost, blocked
	end

	Spend = function(itemID, count, char, taken, depth)
		local use = Held(itemID, count, taken)
		taken[itemID] = (taken[itemID] or 0) + use
		count = count - use
		local held = HeldValue(itemID, use)
		if count <= 0 then return held, nil, nil, taken end
		local buy, buyAH = Quote(itemID, count, taken[-itemID])
		local best, bestRecipe, bestCrafts, bestTaken = buy, nil, nil, taken
		local weighed = buy -- as in ItemCost: a craft's spend with its handicap
		-- Noted only once every recipe has had its copy of taken: a branch that crafts doesn't buy these.
		local function Bought()
			if buy and not bestRecipe then taken[-itemID] = (taken[-itemID] or 0) + buyAH end
		end
		if depth >= SPEND_DEPTH then
			Bought()
			return best and best + held, nil, nil, taken
		end
		local function Consider(spend, recipeID, crafts, after)
			local against = spend and spend + Handicap(ctx, crafts, buy)
			if against and (not weighed or against < weighed) then
				weighed, best, bestRecipe, bestCrafts, bestTaken = against, spend, recipeID, crafts, after
			elseif against and buy and not bestRecipe and spend < buy then
				plan.smallSaving[recipeID] = true
			end
		end
		for _, candidate in ipairs(not NeverCrafted(ctx, itemID, buy) and ctx.known[itemID] or {}) do
			local usable = Usable(candidate, char)
			local camp, blocked = 0, nil
			if usable then camp, blocked = CampSpend(candidate, taken) end
			if blocked and buy then
				plan.campSkipped[candidate] = blocked
			elseif usable then
				NoteChoice(itemID, candidate)
				-- The station is paid once, however many crafts: added after the best number of crafts is found.
				local function ConsiderCraft(spend, crafts, after)
					if camp > 0 and spend and buy and spend < buy and spend + camp >= buy then
						plan.campSkipped[candidate] = "cost"
					end
					Consider(spend and spend + camp, candidate, crafts, after)
				end
				local yield = MinimumYield(ctx.recipes[candidate])
				local crafts = math.ceil(count / yield)
				local function Estimate(n)
					active[candidate] = (active[candidate] or 0) + 1
					local counted = CopyTaken(taken)
					if ctx.recipes[candidate].f and #ctx.recipes[candidate].f > 0 then
						NeedStations(candidate, counted)
						counted.camp = true
					end
					local spend, after = CraftSpend(candidate, n, char, counted, depth)
					active[candidate] = active[candidate] - 1
					if active[candidate] == 0 then active[candidate] = nil end
					return spend, after
				end
				if not buy or depth > 0 then
					-- Below the top material only craft-all against buy-all: the mix search at every level grew about
					-- tenfold per level of a craft chain and froze the game for seconds (#52, aigog's fix).
					local spend, after = Estimate(crafts)
					ConsiderCraft(spend, crafts, after)
				else
					-- Make some and buy the rest. The first crafts use what's held and the cheapest materials, the
					-- first purchases the cheapest listings, and each side only gets dearer the more it does: so the
					-- best mix is where one more craft stops saving (more than ctx.minSaving), found by halving. Equal
					-- spends buy, fewer steps.
					local mixes = {}
					local function Mixed(n)
						local mix = mixes[n]
						if not mix then
							local part, after = Estimate(n)
							local rest = math.max(0, count - n * yield)
							if part and rest > 0 then
								local cost, fromAH = Quote(itemID, rest, after[-itemID])
								if cost then
									after[-itemID] = (after[-itemID] or 0) + fromAH
									part = part + cost
								else
									part = nil
								end
							end
							mix = { part, after }
							mixes[n] = mix
						end
						return mix[1], mix[2]
					end
					local low, high = 0, crafts
					while low < high do
						local mid = math.floor((low + high) / 2)
						local now, more = Mixed(mid), Mixed(mid + 1)
						if more and (not now or more + Handicap(ctx, 1, buy) < now) then low = mid + 1 else high = mid end
					end
					if low > 0 then
						local spend, after = Mixed(low)
						ConsiderCraft(spend, low, after)
					elseif (ctx.minSaving or 0) > 0 then
						local one = Mixed(1)
						if one and one < buy then plan.smallSaving[candidate] = true end
					end
				end
			end
		end
		Bought()
		return best and best + held, bestRecipe, bestCrafts, bestTaken
	end

	-- The known recipe to farm for, the cheapest when prices can tell. Nil when none can be used right now.
	local function FarmRecipe(itemID, char)
		local _, kind, cheapest = Planner.ItemCost(ctx, itemID)
		if kind == "craft" and Usable(cheapest, char) then return cheapest end
		for _, candidate in ipairs(ctx.known[itemID] or {}) do
			if Usable(candidate, char) then return candidate end
		end
		return nil
	end

	-- Gathered as it is (Medium Leather skinned, Iron Ore mined, Kingsblood picked) by the character farming: better
	-- than gathering a lower tier to turn into it. False when it isn't known whether you can (fall back as before).
	local function GatherDirectly(itemID)
		local kind = ctx.gatherKind and ctx.gatherKind(itemID)
		return kind ~= nil and ctx.canGather ~= nil and ctx.canGather(kind) == true
	end

	local function AcquireByFarming(itemID, count, char)
		if GatherDirectly(itemID) then
			plan.farm[itemID] = (plan.farm[itemID] or 0) + count
			return
		end
		local recipeID = FarmRecipe(itemID, char)
		if recipeID then
			local yield = MinimumYield(ctx.recipes[recipeID])
			local crafts = math.ceil(count / yield)
			Require(recipeID, crafts, char, true)
			AddToBags(itemID, crafts * yield - count)
			return
		end
		local smelt = ctx.smelting and ctx.smelting[itemID]
		if smelt then
			local smelts = math.ceil(count / smelt.yield)
			plan.smelt[itemID] = (plan.smelt[itemID] or 0) + smelts * smelt.yield
			for _, material in ipairs(smelt) do
				local missing = TakeFromStock(material[2], material[1] * smelts)
				if missing > 0 then Acquire(material[2], missing, char) end
			end
			AddToBags(itemID, smelts * smelt.yield - count)
			return
		end
		local vendor = Priced(ctx.vendorPrice(itemID))
		if vendor then
			plan.vendor[itemID] = (plan.vendor[itemID] or 0) + count
			plan.cost = plan.cost + vendor * count
		else
			plan.farm[itemID] = (plan.farm[itemID] or 0) + count
		end
	end

	Acquire = function(itemID, count, char)
		if farming then return AcquireByFarming(itemID, count, char) end

		-- Materials you already hold count at their market price, however deep down they're used: compare what
		-- buying and each usable recipe would cost, for the whole need or for the best mix of crafting part and
		-- buying the rest. Equal costs buy, which is fewer steps.
		local _, bestRecipe, bestCrafts = Spend(itemID, count, char, {}, 0)
		if bestRecipe then
			Require(bestRecipe, bestCrafts, char, true)
			local made = bestCrafts * MinimumYield(ctx.recipes[bestRecipe])
			if made >= count then
				AddToBags(itemID, made - count)
				return
			end
			count = count - made -- the part held materials didn't cover is bought
		end
		Purchase(itemID, count)
	end

	Require = function(recipeID, count, preferredChar, isAuto)
		local recipe = ctx.recipes[recipeID]
		if not recipe then return end
		-- A sub-craft stays with the character who needs it (Usable checked they know it).
		local char = (isAuto and ctx.knows and preferredChar) or ctx.crafter(recipeID, preferredChar)
		if not ctx.me or char == ctx.me then NeedStations(recipeID, campUsed) end
		active[recipeID] = (active[recipeID] or 0) + 1
		for _, slot in ipairs(recipe.r or {}) do
			local missing = (slot[1] or 1) * count
			for i = 2, #slot do
				if missing <= 0 then break end
				missing = TakeFromStock(slot[i], missing)
			end
			if missing > 0 then
				local bestID, bestUnit = slot[2], nil
				for i = 2, #slot do
					local unit = Planner.ItemCost(ctx, slot[i])
					if unit and (not bestUnit or unit < bestUnit) then bestID, bestUnit = slot[i], unit end
				end
				Acquire(bestID, missing, char)
			end
		end
		active[recipeID] = active[recipeID] - 1
		if active[recipeID] == 0 then active[recipeID] = nil end

		local key = tostring(recipeID) .. "|" .. tostring(char)
		local entry = craftIndex[key]
		-- A recipe that is both queued and needed for another craft is one craft of the combined count. subCount is
		-- the part only needed as a material, so the Queue window can still list it as a sub-craft.
		local sub = isAuto and count or 0
		if entry then
			entry.count = entry.count + count
			entry.subCount = entry.subCount + sub
			entry.auto = entry.auto and isAuto
		else
			entry = { recipeID = recipeID, count = count, subCount = sub, char = char, auto = isAuto }
			craftIndex[key] = entry
			table.insert(plan.crafts, entry)
		end
	end

	-- Other characters' crafts first, only to set aside what they hold for them: what's in an alt's bags for its own
	-- crafts isn't offered to this character. The rest of their planning happens when you log in there.
	local mine = {}
	for _, queued in ipairs(queue) do
		if (queued.qty or 0) > 0 then
			local char = ctx.crafter(queued.recipeID, queued.char)
			if not ctx.me or char == ctx.me then
				table.insert(mine, queued)
			else
				plan.elsewhere[char] = (plan.elsewhere[char] or 0) + queued.qty
				local name = ctx.charName and ctx.charName(char)
				local recipe = ctx.recipes[queued.recipeID]
				for _, slot in ipairs(name and recipe and recipe.r or {}) do
					local need = (slot[1] or 1) * queued.qty
					for i = 2, #slot do
						for _, alt in ipairs(AltsLeft(slot[i])) do
							if alt.name == name and need > 0 then
								local take = math.min(alt.count, need)
								alt.count, need = alt.count - take, need - take
							end
						end
					end
				end
			end
		end
	end
	-- Every queued craft's station first: it gets placed anyway, also for a material of a craft queued before it.
	for _, queued in ipairs(mine) do
		if ctx.recipes[queued.recipeID] then NeedStations(queued.recipeID, campUsed) end
	end
	for _, queued in ipairs(mine) do Require(queued.recipeID, queued.qty, queued.char, false) end

	-- Queued writs and crates: things to have, not to craft. wanted[i] = { qty, items = { { itemID, count,
	-- buy = true for what only the auction house has (the writ or crate itself) }, ... } }. Each item comes from
	-- stock first; the rest is bought, or crafted by this character when that spends less.
	for _, want in ipairs(wanted or {}) do
		for _, item in ipairs(want.items) do
			local missing = TakeFromStock(item[1], item[2] * want.qty)
			if missing > 0 and item.buy then
				Purchase(item[1], missing)
			elseif missing > 0 then
				Acquire(item[1], missing, ctx.me)
			end
		end
	end

	-- Tools: a craft that needs a Blacksmith Hammer won't start without one in the bags, and it's easily left in the
	-- bank. One of each tool your crafts need goes on the step where it is: mailbox, bank, an alt, else a vendor.
	-- What's left in the bags after the materials are taken counts, so a rod used up as a material doesn't.
	-- plan.tools[itemID] = { name, recipeID } for what a step gets as a tool; plan.keep[itemID] = tools never to be
	-- banked for room; plan.noTool = { { name, recipeID, unknown = true when no item for it is known } }.
	plan.tools, plan.keep, plan.noTool = {}, {}, {}
	local function NeedTool(name, recipeID)
		local items = ctx.toolItems and ctx.toolItems(name) or {}
		if #items == 0 then
			table.insert(plan.noTool, { name = name, recipeID = recipeID, unknown = true })
			return
		end
		for _, itemID in ipairs(items) do
			plan.keep[itemID] = true
			Load(itemID)
		end
		for _, itemID in ipairs(items) do
			-- A worn tool still does its job, though ownStock leaves it out.
			if bags[itemID] > 0 or (ctx.wornStock and ctx.wornStock(itemID) or 0) > 0 then return end
		end
		local function Get(itemID, where)
			where[itemID] = (where[itemID] or 0) + 1
			plan.tools[itemID] = { name = name, recipeID = recipeID }
		end
		for _, pool in ipairs({ { mail, plan.mail }, { bank, plan.bank } }) do
			for _, itemID in ipairs(items) do
				if pool[1][itemID] > 0 then
					pool[1][itemID] = pool[1][itemID] - 1
					return Get(itemID, pool[2])
				end
			end
		end
		for _, itemID in ipairs(items) do
			for _, alt in ipairs(AltsLeft(itemID)) do
				if alt.count > 0 then
					alt.count = alt.count - 1
					plan.fetch[alt.name] = plan.fetch[alt.name] or {}
					return Get(itemID, plan.fetch[alt.name])
				end
			end
		end
		for _, itemID in ipairs(items) do
			local price = Priced(ctx.vendorPrice(itemID))
			if price then
				plan.cost = plan.cost + price
				return Get(itemID, plan.vendor)
			end
		end
		table.insert(plan.noTool, { name = name, recipeID = recipeID })
	end
	-- Camp stations: a craft that needs a Fermenter (or a Loom...) is made beside one placed at a campfire, and placing
	-- it uses the item up. One of each station your own crafts need, plus a campfire kit for it, comes from stock
	-- first, else is bought or crafted, whichever spends less, and counts in plan.cost. Before the tools, so the
	-- campfire kit's own tool (Flint and Tinder) is on the list when the kit is crafted.
	-- plan.camp = { { name, itemID (nil: no way to get one), fire = kit itemID or nil, crafts = { plan craft, ... },
	--   placed / firePlaced = true when already placed (ctx.campPlaced) } }; one campfire for all the stations.
	-- in the order the crafts come; plan.campItems[itemID] = station name, or "Campfire" for a kit.
	plan.camp, plan.campItems = {}, {}
	if ctx.stationItems then
		local byName = {}
		for _, craft in ipairs(plan.crafts) do
			local recipe = ctx.recipes[craft.recipeID]
			if recipe and (not ctx.me or craft.char == ctx.me) then
				for _, name in ipairs(recipe.f or {}) do
					if not byName[name] then
						byName[name] = { name = name, crafts = {} }
						table.insert(plan.camp, byName[name])
					end
					table.insert(byName[name].crafts, craft)
				end
			end
		end
		-- One of these items: one already placed (ctx.campPlaced) costs nothing and says so; else from stock, else the
		-- cheapest to buy or craft; nil when there's no way to get one. Returns the item, and true when it's placed.
		local function GetOne(items, label)
			for _, itemID in ipairs(items) do plan.keep[itemID] = true end
			local placed = ctx.campPlaced and ctx.campPlaced(items)
			if placed then return placed, true end
			for _, itemID in ipairs(items) do
				if Available(itemID) > 0 then
					TakeFromStock(itemID, 1)
					plan.campItems[itemID] = label
					return itemID
				end
			end
			local best, bestCost
			for _, itemID in ipairs(items) do
				local cost = Spend(itemID, 1, ctx.me, {}, 0)
				if cost and (not bestCost or cost < bestCost) then best, bestCost = itemID, cost end
			end
			if not best then
				-- No price to weigh it by, but a recipe makes it: farming its materials still gets one.
				for _, itemID in ipairs(items) do
					for _, recipeID in ipairs(ctx.known[itemID] or {}) do
						if not best and Usable(recipeID, ctx.me) then best = itemID end
					end
				end
			end
			if not best then return nil end
			Acquire(best, 1, ctx.me)
			plan.campItems[best] = label
			return best
		end
		-- One campfire takes every station placed beside it.
		local fire, firePlaced
		for _, station in ipairs(plan.camp) do
			station.itemID, station.placed = GetOne(ctx.stationItems(station.name), station.name)
			if station.itemID and ctx.campfireItems then
				if fire == nil then fire, firePlaced = GetOne(ctx.campfireItems(), "Campfire") end
				station.fire, station.firePlaced = fire, firePlaced
			end
		end
	end
	local needed = {}
	for _, craft in ipairs(plan.crafts) do
		local recipe = ctx.recipes[craft.recipeID]
		if recipe and (not ctx.me or craft.char == ctx.me) then
			for _, name in ipairs(recipe.t or {}) do
				if not needed[name] then
					needed[name] = true
					NeedTool(name, craft.recipeID)
				end
			end
		end
	end
	if #plan.camp > 0 then
		plan.crafts = Planner.GroupByStation(ctx, plan.crafts)
		-- How long each station gives you (Planner.CampWindow) and how many of its crafts fit, in plan order:
		-- station.window = { seconds, why, fits = crafts that fit, total = crafts, need = seconds they all take }.
		local state = CampState()
		plan.campState = state
		for _, station in ipairs(state and ctx.craftSeconds and plan.camp or {}) do
			local seconds, why = Planner.CampWindow(ctx, state, station.name)
			local window = { seconds = seconds, why = why, fits = 0, total = 0, need = 0 }
			local room = seconds
			for _, craft in ipairs(station.crafts) do
				local each = ctx.craftSeconds(craft.recipeID)
				local fit = math.max(0, math.min(craft.count, math.floor(room / each)))
				room = room - fit * each
				window.fits, window.total = window.fits + fit, window.total + craft.count
				window.need = window.need + craft.count * each
			end
			station.window = window
		end
	end
	return plan
end

---------------------------------------------------------------------------
-- Bag space: crafting runs that fit in the bags
---------------------------------------------------------------------------

-- A big queue can need more room than the bags have. Then the plan says what to put in the bank first, and when
-- that still isn't enough, the queue is crafted in runs: the most it can do with the room there is, made of the crafts
-- that use up the most bag room first. Everything is bought at once and waits in the mailbox; each run takes out its
-- share. Once the run is crafted, the next one is planned.
--
-- space = {
--   slots        = slots in the backpack and bags, not the reagent bag
--   reagentSlots = slots in the reagent bag (0 without one)
--   usedOther    = slots taken by things the reagent bag doesn't take
--   usedReagent  = slots taken by crafting reagents, in any bag
--   bags[itemID] = units in the bags;  itemSlots[itemID] = slots they take now
--   stack(itemID) -> stack size, nil while unknown;  isReagent(itemID) -> true when the reagent bag takes it
-- }
Planner.BAG = {
	RESERVE = 1,       -- slots kept free, before and after every craft: the game wants one for the result
	DEFAULT_STACK = 20, -- stack size of an item whose data hasn't loaded
}

local function StackSlots(space, itemID, count)
	if count <= 0 then return 0 end
	return math.ceil(count / math.max(space.stack(itemID) or Planner.BAG.DEFAULT_STACK, 1))
end

-- Walks the plan as you'd do it: everything to fetch and buy goes into the bags, then each craft takes its materials
-- and adds its result. Returns the most slots it's short at any point (0 or less: it fits) and, per item already in
-- the bags, the fewest units held at any point: what the plan never touches, so it can go to the bank.
local function BagWalk(ctx, plan, space)
	local counts, low = {}, {}
	local other, reagent = space.usedOther, space.usedReagent
	local function Short()
		return other + math.max(0, reagent - space.reagentSlots) + Planner.BAG.RESERVE - space.slots
	end
	local function Count(itemID)
		if counts[itemID] == nil then
			counts[itemID] = space.bags[itemID] or 0
			low[itemID] = counts[itemID]
		end
		return counts[itemID]
	end
	local function Add(itemID, units)
		local old = Count(itemID)
		local new = old + units
		local slots = StackSlots(space, itemID, new) - StackSlots(space, itemID, old)
		if space.isReagent(itemID) then reagent = reagent + slots else other = other + slots end
		counts[itemID] = new
		if new < low[itemID] then low[itemID] = new end
	end
	-- Bags as full as they are now are only a problem once something has to go in.
	local worst, busy = -math.huge, false
	for _, group in ipairs({ plan.bank, plan.mail, plan.buy, plan.vendor }) do
		for itemID, units in pairs(group) do Add(itemID, units) busy = true end
	end
	for _, items in pairs(plan.fetch) do
		for itemID, units in pairs(items) do Add(itemID, units) busy = true end
	end
	if busy then worst = Short() end
	for _, craft in ipairs(plan.crafts) do
		local recipe = ctx.recipes[craft.recipeID]
		if recipe and (not ctx.me or craft.char == ctx.me) then
			-- The game won't start a craft without a free slot for its result, even one that frees slots.
			worst = math.max(worst, Short())
			for _, slot in ipairs(recipe.r or {}) do
				local need = (slot[1] or 1) * craft.count
				for i = 2, #slot do
					local take = math.min(Count(slot[i]), need)
					if take > 0 then
						Add(slot[i], -take)
						need = need - take
					end
				end
			end
			if recipe.o then Add(recipe.o, craft.count * MinimumYield(recipe)) end
			worst = math.max(worst, Short())
		end
	end
	if worst == -math.huge then worst = 0 end
	return worst, low
end

-- Items the add-on may tell you to bank: materials and results of known recipes. Anything else in the bags is yours
-- to decide about.
local function CraftItems(ctx)
	if ctx.craftItems then return ctx.craftItems end
	local items = {}
	for _, recipe in pairs(ctx.recipes) do
		if recipe.o then items[recipe.o] = true end
		for _, slot in ipairs(recipe.r or {}) do
			for i = 2, #slot do items[slot[i]] = true end
		end
	end
	ctx.craftItems = items
	return items
end

-- What to put in the bank so the plan fits, biggest bag hogs first, only as much as it takes. protected[itemID] =
-- never suggested (queued writs and crates, which you hand in). ctx.mailsAway(itemID) (optional) -> nil, or the units
-- kept back when bank alt mode mails the item to the bank alt: those crafts leave by mail instead of the bank (#54),
-- and go first, as they leave anyway. Returns { [itemID] = units } to bank, the slots still missing after it (0: it
-- fits) and { [itemID] = units } to mail to the bank alt.
function Planner.MakeRoom(ctx, plan, space, protected)
	local short, low = BagWalk(ctx, plan, space)
	local bank, mail = {}, {}
	if short <= 0 then return bank, 0, mail end
	local ours = CraftItems(ctx)
	local candidates = {}
	for itemID, count in pairs(space.bags) do
		local units = math.min(low[itemID] or count, count)
		local kept = ctx.mailsAway and ctx.mailsAway(itemID)
		if kept then units = math.min(units, count - kept) end
		if units > 0 and ours[itemID] and not (protected and protected[itemID]) and not (plan.keep and plan.keep[itemID]) then
			local slots
			if units == count then
				slots = space.itemSlots and space.itemSlots[itemID] or StackSlots(space, itemID, count)
			else
				slots = StackSlots(space, itemID, count) - StackSlots(space, itemID, count - units)
			end
			if slots > 0 then
				table.insert(candidates, { itemID = itemID, units = units, slots = slots, mail = kept ~= nil })
			end
		end
	end
	table.sort(candidates, function(a, b)
		if a.mail ~= b.mail then return a.mail end
		if a.slots ~= b.slots then return a.slots > b.slots end
		return a.itemID < b.itemID
	end)
	local after = {}
	for key, value in pairs(space) do after[key] = value end
	after.bags = {}
	for itemID, count in pairs(space.bags) do after.bags[itemID] = count end
	after.itemSlots = nil
	for _, candidate in ipairs(candidates) do
		if short <= 0 then break end
		local itemID = candidate.itemID
		local field = space.isReagent(itemID) and "usedReagent" or "usedOther"
		after.bags[itemID] = after.bags[itemID] - candidate.units
		after[field] = after[field] - candidate.slots
		local better = BagWalk(ctx, plan, after)
		if better < short then
			short = better
			if candidate.mail then mail[itemID] = candidate.units else bank[itemID] = candidate.units end
		else
			after.bags[itemID] = after.bags[itemID] + candidate.units
			after[field] = after[field] + candidate.slots
		end
	end
	return bank, math.max(short, 0), mail
end

-- Bag slots one craft frees: its materials' share of a stack, less its result's. Crafts that free the most go first.
local function CraftWeight(ctx, space, recipeID)
	local recipe = ctx.recipes[recipeID]
	if not recipe then return 0 end
	local weight = 0
	for _, slot in ipairs(recipe.r or {}) do
		if slot[2] then weight = weight + (slot[1] or 1) / (space.stack(slot[2]) or Planner.BAG.DEFAULT_STACK) end
	end
	if recipe.o then weight = weight - MinimumYield(recipe) / (space.stack(recipe.o) or Planner.BAG.DEFAULT_STACK) end
	return weight
end

-- This character's queued crafts, one per recipe and crafter, and everyone else's entries as they are.
local function SplitQueue(ctx, queue)
	local own, byKey, others = {}, {}, {}
	for _, queued in ipairs(queue) do
		if (queued.qty or 0) > 0 then
			local char = ctx.crafter(queued.recipeID, queued.char)
			if not ctx.me or char == ctx.me then
				local key = Planner.RunKey(queued.recipeID, char)
				local item = byKey[key]
				if not item then
					item = { key = key, recipeID = queued.recipeID, char = char, qty = 0, order = #own + 1 }
					byKey[key] = item
					table.insert(own, item)
				end
				item.qty = item.qty + queued.qty
			else
				table.insert(others, queued)
			end
		end
	end
	return own, others
end

function Planner.RunKey(recipeID, char)
	return tostring(recipeID) .. "|" .. tostring(char)
end

-- A queue for BuildPlan: the others' entries, then this character's, in own order, each with runQty[key] crafts.
local function RunQueue(own, others, runQty)
	local queue = {}
	for _, queued in ipairs(others) do table.insert(queue, queued) end
	for _, item in ipairs(own) do
		local qty = runQty and runQty[item.key] or item.qty
		if qty > 0 then table.insert(queue, { recipeID = item.recipeID, qty = qty, char = item.char }) end
	end
	return queue
end

-- The first `crafts` crafts of own, in order.
local function FirstCrafts(own, crafts)
	local runQty = {}
	for _, item in ipairs(own) do
		local take = math.min(item.qty, crafts)
		runQty[item.key] = take
		crafts = crafts - take
	end
	return runQty
end

-- A committed run still to finish: the crafts left of it per key, or nil when it's done or no longer fits the queue
-- (an entry added or raised since). committed[key] = { start = crafts queued then, target = crafts left after it }.
local function CommittedRun(own, committed)
	if not committed then return nil end
	local runQty, left = {}, 0
	for _, item in ipairs(own) do
		local entry = committed[item.key]
		if not entry or item.qty > entry.start then return nil end
		runQty[item.key] = math.max(0, item.qty - entry.target)
		left = left + runQty[item.key]
	end
	if left == 0 then return nil end
	return runQty
end

-- A context whose mailbox also holds everything the whole queue's plan buys or gets from alts: the auction house and
-- the alts send it there, and it waits there between runs. The whole queue's camp stations are its stations too, so a
-- run's few crafts don't turn from crafting a material to buying it because they alone don't pay for the station.
local function StashContext(ctx, full)
	local extra = {}
	for itemID, units in pairs(full.buy) do extra[itemID] = (extra[itemID] or 0) + units end
	for _, items in pairs(full.fetch) do
		for itemID, units in pairs(items) do extra[itemID] = (extra[itemID] or 0) + units end
	end
	if next(extra) == nil and next(full.campUsed) == nil then return ctx end
	local mailStock = ctx.mailStock
	return setmetatable({
		campUsed = full.campUsed,
		mailStock = function(itemID) return (mailStock and mailStock(itemID) or 0) + (extra[itemID] or 0) end,
	}, { __index = ctx })
end

-- A plan made with StashContext, with the whole queue's buying and fetching put back: plan.mail stays this plan's own
-- share of the mailbox.
local function Stashed(plan, full)
	local buy = {}
	for itemID, units in pairs(full.buy) do buy[itemID] = units end
	for itemID, units in pairs(plan.buy) do buy[itemID] = math.max(buy[itemID] or 0, units) end
	plan.buy, plan.fetch = buy, full.fetch
	plan.paid, plan.deep, plan.thin, plan.compare = full.paid, full.deep, full.thin, full.compare
	plan.cost, plan.unpriced = full.cost, full.unpriced
	plan.stash = { mail = full.mail }
	return plan
end

-- Builds the buying plan with bag space in mind. Without space (bags unknown) it's BuildPlan's. When everything fits,
-- that plan as it is. Otherwise:
--   plan.room = { bank = { [itemID] = units } to put in the bank first, short = slots still missing,
--                 mail = { [itemID] = units } crafts to mail to the bank alt first (bank alt mode, #54) }
--   plan.run  = { qty = { [RunKey] = crafts this run }, crafts = this run's, later = crafts left for later runs,
--                allCrafts = the whole queue's plan crafts (for the time of every run) }
--              when the whole queue can't fit even after that: crafts that free the most bag room first, the run as
--              big as its materials and what it makes fit, at least one craft.
-- Everything is still bought in one go: what the auction house and the alts send waits in the mailbox, which every
-- mailbox reaches, so plan.buy (cost, paid, deep, thin, compare) and plan.fetch are the whole queue's, while
-- plan.mail is only what this run takes out. plan.stash = { mail = the whole queue's plan.mail } then.
-- committed = the run being worked through (returned by an earlier call; saved by the caller): kept until its crafts
-- are done, so the plan doesn't change under you halfway through. Returns the plan and the run to save (nil: none).
function Planner.SpacePlan(ctx, queue, wanted, space, committed)
	local full = Planner.BuildPlan(ctx, queue, false, wanted)
	if not space or BagWalk(ctx, full, space) <= 0 then return full, nil end
	local protected = {}
	for _, want in ipairs(wanted or {}) do
		for _, item in ipairs(want.items) do protected[item[1]] = true end
	end
	local own, others = SplitQueue(ctx, queue)
	local weights = {}
	for _, item in ipairs(own) do weights[item.key] = CraftWeight(ctx, space, item.recipeID) end
	table.sort(own, function(a, b)
		if weights[a.key] ~= weights[b.key] then return weights[a.key] > weights[b.key] end
		return a.order < b.order
	end)
	local total = 0
	for _, item in ipairs(own) do total = total + item.qty end
	local stash = StashContext(ctx, full)

	local function Planned(runQty)
		local plan = Planner.BuildPlan(stash, RunQueue(own, others, runQty), false, wanted)
		local bank, short, mail = Planner.MakeRoom(stash, plan, space, protected)
		plan.room = { bank = bank, short = short, mail = mail }
		return plan, short
	end
	local function AsRun(plan, runQty)
		local crafts = 0
		for _, qty in pairs(runQty) do crafts = crafts + qty end
		plan.run = { qty = runQty, crafts = crafts, later = total - crafts, allCrafts = full.crafts }
		return Stashed(plan, full)
	end

	local runQty = CommittedRun(own, committed)
	if runQty then return AsRun(Planned(runQty), runQty), committed end

	local plan, short = Planned(nil)
	if short <= 0 or total <= 1 then return Stashed(plan, full), nil end
	-- The biggest first part of the queue that fits; more crafts never need less room, so halving finds it.
	local low, high = 1, total - 1
	local best, bestQty
	while low <= high do
		local mid = math.floor((low + high) / 2)
		local qty = FirstCrafts(own, mid)
		local tried, missing = Planned(qty)
		if missing <= 0 then
			best, bestQty, low = tried, qty, mid + 1
		else
			high = mid - 1
		end
	end
	if not best then
		bestQty = FirstCrafts(own, 1)
		best = Planned(bestQty)
	end
	local commit = {}
	for _, item in ipairs(own) do commit[item.key] = { start = item.qty, target = item.qty - bestQty[item.key] } end
	return AsRun(best, bestQty), commit
end

-- The plan's crafts an item goes into (#48): those taking it as a material, and those taking what they make, up the
-- chain (herb -> potion, ore -> bar -> armor). crafts = the plan's crafts ({ recipeID, count }), recipes = recipe
-- table ({ o = made item, r = { { count, itemID, alternative... } } }). Returns the crafts in plan order and a set
-- [recipeID] = true of them.
function Planner.CraftsUsing(crafts, recipes, itemID)
	local wanted, set, list = { [itemID] = true }, {}, {}
	local grew = true
	while grew do
		grew = false
		for _, craft in ipairs(crafts or {}) do
			local recipe = recipes[craft.recipeID]
			if recipe and not set[craft.recipeID] then
				for _, slot in ipairs(recipe.r or {}) do
					for i = 2, #slot do
						if wanted[slot[i]] and not set[craft.recipeID] then
							set[craft.recipeID], grew = true, true
							if recipe.o then wanted[recipe.o] = true end
						end
					end
				end
			end
		end
	end
	for _, craft in ipairs(crafts or {}) do
		if set[craft.recipeID] then list[#list + 1] = craft end
	end
	return list, set
end

-- Time left on the crafting this character can do. crafts = the plan's crafts ({ recipeID, count, char }); only
-- those with char == me count. secondsOf(recipeID) = one craft, cast plus the pause before the next.
-- current (optional) = { recipeID, left = crafts of it still to make including the one being cast, castLeft =
-- seconds until that cast finishes, or nil when not casting }: its time replaces the plan's count for that recipe,
-- which lags a moment behind each finished craft. Returns this recipe's seconds, all seconds, all crafts.
function Planner.TimeLeft(crafts, me, secondsOf, current)
	local function Seconds(recipeID, left, castLeft)
		if left <= 0 then return 0 end
		if castLeft then return math.max(castLeft, 0) + (left - 1) * secondsOf(recipeID) end
		return left * secondsOf(recipeID)
	end
	local total, count, runSeconds, seenCurrent = 0, 0, nil, false
	for _, craft in ipairs(crafts) do
		if craft.char == me and craft.count > 0 then
			if current and craft.recipeID == current.recipeID and not seenCurrent then
				seenCurrent = true
				local left = math.min(current.left, craft.count)
				runSeconds = Seconds(craft.recipeID, left, current.castLeft)
				total, count = total + runSeconds, count + left
			else
				total, count = total + Seconds(craft.recipeID, craft.count), count + craft.count
			end
		end
	end
	-- Casting something the plan doesn't have (not queued, or already crossed off): just this cast.
	if current and not seenCurrent then
		runSeconds = Seconds(current.recipeID, current.left, current.castLeft)
		total, count = total + runSeconds, count + current.left
	end
	return runSeconds, total, count
end

-- "45s", "3:07", "1:02:05".
function Planner.FormatDuration(seconds)
	seconds = math.max(0, math.floor((seconds or 0) + 0.5))
	if seconds < 60 then return seconds .. "s" end
	local hours, minutes, secs = math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60
	if hours > 0 then return ("%d:%02d:%02d"):format(hours, minutes, secs) end
	return ("%d:%02d"):format(minutes, secs)
end

-- How long crafting a restock takes: each row's crafts (row.crafts new + row.queued already on the queue - row.trim
-- to come off), planned like the queue, so the sub-crafts its materials need (bars smelted, cloth woven) count too,
-- and materials held already don't. ctx without me plans every character's part. secondsOf(recipeID) = one craft,
-- as in Planner.TimeLeft. Returns seconds, crafts of the rows, crafts in all (sub-crafts included).
function Planner.RestockTime(ctx, rows, secondsOf)
	local entries, direct = {}, 0
	for _, row in ipairs(rows) do
		local qty = (row.crafts or 0) + (row.queued or 0) - (row.trim or 0)
		if qty > 0 then
			entries[#entries + 1] = { recipeID = row.recipeID, qty = qty }
			direct = direct + qty
		end
	end
	if #entries == 0 then return 0, 0, 0 end
	local seconds, count = 0, 0
	for _, craft in ipairs(Planner.BuildPlan(ctx, entries).crafts) do
		if craft.count > 0 then
			seconds, count = seconds + craft.count * secondsOf(craft.recipeID), count + craft.count
		end
	end
	return seconds, direct, count
end

return Planner
