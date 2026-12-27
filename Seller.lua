-- Crafting and Farming Forever :: Seller (bank alt mode)
-- With bank alt mode on and a name set in Options, one character (the bank alt) sells everything: the others craft
-- and mail what they make to it. At a mailbox their crafts are attached and sent by themselves (or with a click when
-- the game doesn't allow that), whole stacks, 12 to a mail; crafts in the bank are taken out on the bank step. The
-- postage is counted in the profit, and the bank alt's own bags and gold are left out of the crafters' plans.

local addonName, ns = ...
local Seller = {}
ns.Seller = Seller

local BAGS = { 0, 1, 2, 3, 4, 5 } -- backpack, four bags and the reagent bag
local TIMING = {
	STEP = 0.05,       -- between checks while an attachment or a mail is on its way
	ATTACH_WAIT = 2,   -- seconds one attachment gets to show up in the mail
	SEND_WAIT = 10,    -- seconds the server gets to say a mail went
	AUTO_DELAY = 1.5,  -- after the mailbox opens, before sending by itself
}
local TRANSIT_SECONDS = 30 * 24 * 3600 -- mail is deleted after 30 days

local open = false
local autoDone = false -- this mailbox visit has had its automatic send
-- job = { items = { { itemID, left } }, index, attached = { { itemID, count } }, pending, sending, auto,
--         mails, units, postage, stopped }
local job
-- taking = { need = { [itemID] = units still wanted }, units, total, pending = { itemID, before, count, at } }: the
-- Collect step being taken out of the mailbox
local taking

local function Trim(text)
	return (tostring(text or ""):match("^%s*(.-)%s*$"))
end

-- The bank alt's name as typed in Options, or nil.
function Seller.Name()
	local name = Trim(ns.db.ui.bankAltName)
	return name ~= "" and name or nil
end

function Seller.Enabled()
	return ns.db.ui.bankAltMode == true and Seller.Name() ~= nil
end

local function BaseName(name)
	return Trim((name or ""):match("^([^%-]+)") or "")
end

-- Lower case for names, accented ones too: Lua's lower() only knows A to Z, so "Élise" and "élise" wouldn't match
-- (the mail still arrives, as the server isn't fussy). Latin-1 capitals (UTF-8 C3 80-9E, not the x sign) and Cyrillic
-- ones (D0 80-AF) are folded as well.
local function Fold(name)
	name = name:lower()
	name = name:gsub("\195([\128-\158])", function(byte)
		if byte == "\151" then return nil end
		return "\195" .. string.char(byte:byte() + 32)
	end)
	name = name:gsub("\208([\128-\175])", function(byte)
		local code = byte:byte()
		if code < 144 then return "\209" .. string.char(code + 16) end -- Ѐ-Џ -> ѐ-џ
		if code < 160 then return "\208" .. string.char(code + 32) end -- А-П -> а-п
		return "\209" .. string.char(code - 32) -- Р-Я -> р-я
	end)
	return name
end
Seller.Fold = Fold

-- Whether a character name is the bank alt's. Realm parts and case are left out of the comparison.
function Seller.IsName(name)
	local seller = Seller.Name()
	return seller ~= nil and name ~= nil and Fold(BaseName(name)) == Fold(BaseName(seller))
end

function Seller.IsMe()
	return Seller.IsName(ns.PlayerName())
end

-- This character crafts for the bank alt: what it makes gets mailed there, and it posts nothing itself.
function Seller.Active()
	return Seller.Enabled() and not Seller.IsMe()
end

-- Crafts this character keeps for itself in bank alt mode (#32): never mailed, taken out of the bank or posted.
-- Saved per character as char.keep = { [itemID] = units }; ignored while bank alt mode is off.
local function KeepTable(create)
	local key = ns.CharKey()
	local char = key and ns.db.chars[key]
	if char and create then char.keep = char.keep or {} end
	return char and char.keep
end

-- Units this character keeps for itself: never mailed, posted or counted toward a restock goal (#32; any mode, #39).
function Seller.Kept(itemID)
	local keep = KeepTable()
	return keep and keep[itemID] or 0
end

function Seller.SetKept(itemID, units)
	local keep = itemID and KeepTable(true)
	if not keep then return end
	units = math.max(0, math.floor(tonumber(units) or 0))
	keep[itemID] = units > 0 and units or nil
	ns.RequestPlan()
	ns.UI.Refresh("posting")
end

-- What this character keeps, names A to Z: { { itemID, units }, ... }; empty while bank alt mode is off.
function Seller.KeptItems()
	local list = {}
	local keep = KeepTable()
	for itemID, units in pairs(keep or {}) do table.insert(list, { itemID = itemID, units = units }) end
	table.sort(list, function(a, b)
		local left, right = ns.Items.Name(a.itemID) or "", ns.Items.Name(b.itemID) or ""
		if left ~= right then return left < right end
		return a.itemID < b.itemID
	end)
	return list
end

-- Postage per unit a recipe makes, while the character crafting it isn't the bank alt. Nil when nothing is mailed.
function Seller.Postage(recipeID, itemID)
	if not Seller.Enabled() then return nil end
	local crafter = ns.Recipes.Crafter(recipeID)
	local char = crafter and ns.db.chars[crafter]
	if char and Seller.IsName(ns.CharName(crafter)) then return nil end
	return ns.Planner.PostagePerUnit(ns.Items.StackSize(itemID))
end

---------------------------------------------------------------------------
-- Crafts on their way: sent, but not yet seen in the bank alt's mailbox. They count as held for restocking until the
-- bank alt opens its mailbox, so the crafters don't make them again in the meantime.
-- db.sellerTransit[itemID] = { units, at }
---------------------------------------------------------------------------

function Seller.InTransit(itemID)
	local entry = ns.db and ns.db.sellerTransit and ns.db.sellerTransit[itemID]
	if not entry then return 0 end
	if time() - (entry.at or 0) > TRANSIT_SECONDS then
		ns.db.sellerTransit[itemID] = nil
		return 0
	end
	return entry.units or 0
end

local function NoteTransit(itemID, units)
	local entry = ns.db.sellerTransit[itemID] or { units = 0 }
	entry.units, entry.at = entry.units + units, time()
	ns.db.sellerTransit[itemID] = entry
end

---------------------------------------------------------------------------
-- What to send
---------------------------------------------------------------------------

-- Materials of this character's own recipes: kept for crafting, only sent as far as the auction house lacks them.
local function OwnMaterials(ctx, me)
	local materials = {}
	local char = me and ns.db.chars[me]
	for recipeID in pairs(char and char.recipes or {}) do
		local recipe = ctx.recipes[recipeID]
		for _, slot in ipairs(recipe and recipe.r or {}) do
			for index = 2, #slot do materials[slot[index]] = true end
		end
	end
	return materials
end

-- True when a recipe that makes the item needs a camp station, so Restock makes it in batches.
local function NeedsStation(ctx, itemID)
	for _, recipeID in ipairs(ctx.known[itemID] or {}) do
		if ns.Planner.StationKey(ctx.recipes[recipeID]) then return true end
	end
	return false
end

-- Bank alt mode, for making room in the bags (#54): nil when the item isn't mailed to the bank alt, else the units of it
-- kept back. Only what Seller.Plan always sends: crafts that sell, aren't camp items and aren't this character's own
-- materials (those are sent only past their restock goal).
function Seller.MailsAway(ctx, itemID)
	if not Seller.Active() or not ctx.known[itemID] then return nil end
	if not ns.Items.CanSellOnAH(itemID) or ns.Recipes.IsCampItem(itemID) then return nil end
	ctx.ownMaterials = ctx.ownMaterials or OwnMaterials(ctx, ctx.me)
	if ctx.ownMaterials[itemID] then return nil end
	return Seller.Kept(itemID)
end

-- The plan's "mail your crafts" part: { bags = { [itemID] = units }, bank = { ... }, units } or nil. Everything a
-- known recipe makes that can be sold, minus what the queue, a queued writ or crate, or a tool still needs.
function Seller.Plan(ctx, plan, wanted)
	if not Seller.Active() then return nil end
	local bags = ns.Stock.BagContents()
	local items = {}
	for itemID in pairs(ctx.known) do
		if ns.Items.CanSellOnAH(itemID) and not ns.Recipes.IsCampItem(itemID) then
			local inBags, inBank = bags[itemID] or 0, ns.Stock.Bank(itemID)
			if inBags + inBank > 0 then items[itemID] = { bags = inBags, bank = inBank } end
		end
	end
	if next(items) == nil then return nil end
	local reserved = ns.Planner.ReservedMaterials(ctx, plan)
	for _, want in ipairs(wanted or {}) do
		for _, item in ipairs(want.items or {}) do
			if not item.buy then reserved[item[1]] = (reserved[item[1]] or 0) + item[2] * (want.qty or 1) end
		end
	end
	for itemID in pairs(plan.keep or {}) do reserved[itemID] = math.huge end
	for _, kept in ipairs(Seller.KeptItems()) do reserved[kept.itemID] = (reserved[kept.itemID] or 0) + kept.units end
	local materials = OwnMaterials(ctx, ctx.me)
	return ns.Planner.SellerSend({
		items = items,
		reserved = reserved,
		limit = function(itemID)
			if not materials[itemID] then return nil end
			local onAH, owned = ns.Stock.ForRestock(itemID)
			local goal = ns.Restock.FullGoal(itemID)
			-- A camp station craft is restocked in batches of goal x StationBatch (#51): the whole batch is for sale.
			if NeedsStation(ctx, itemID) then goal = math.ceil(goal * ns.Restock.StationBatch()) end
			return goal - (onAH or 0) - (owned - math.max(0, ns.Stock.Own(itemID) - ns.Stock.Worn(itemID)))
		end,
	})
end

---------------------------------------------------------------------------
-- Materials for another crafter (#40): a crafter's "Get from <alt>" step is saved, so that alt's own list can show
-- what to mail over. db.mailRequests[crafter key] = { to = crafter's name, at, fetch = { [alt name] = { [itemID] = n } } }
---------------------------------------------------------------------------

-- Called with the crafter's fresh plan: replaces what it asks its alts for. The bank alt posts and doesn't craft, so it
-- never asks (#44: it planned the shared queue's writs and asked the crafter for their materials).
function Seller.SaveRequests(me, plan)
	if not me then return end
	if Seller.Enabled() and Seller.IsMe() then
		ns.db.mailRequests[me] = nil
		return
	end
	local fetch = {}
	for alt, items in pairs(plan and plan.fetch or {}) do
		local copy = {}
		for itemID, units in pairs(items) do
			if units > 0 then copy[itemID] = units end
		end
		if next(copy) then fetch[alt] = copy end
	end
	ns.db.mailRequests[me] = next(fetch) and { to = ns.PlayerName(), at = time(), fetch = fetch } or nil
end

local function IsMyName(name)
	return name ~= nil and Fold(BaseName(name)) == Fold(BaseName(ns.PlayerName()))
end

-- What a request asks this character for, or nil.
local function AskedOfMe(request)
	for alt, items in pairs(request.fetch or {}) do
		if IsMyName(alt) then return items end
	end
end

-- Whether a crafter still has something to make as seen from here. The queue is shared and a request is only replaced
-- when its crafter logs in, so one saved for crafts since cleared, or crafted by this character now, is out of date
-- (#76). Writs and crates have no crafter of their own: with any queued, requests stand.
local function StillCrafts(key)
	if #ns.db.wanted > 0 then return true end
	for _, entry in ipairs(ns.db.queue) do
		if (entry.qty or 0) > 0 and ns.Recipes.Crafter(entry.recipeID, entry.char) == key then return true end
	end
	return false
end

-- How many saved requests of other characters are out of date, for /cff diag.
function Seller.OldRequests(me)
	local count = 0
	for key in pairs(ns.db.mailRequests) do
		if key ~= me and not StillCrafts(key) then count = count + 1 end
	end
	return count
end

-- What the other characters asked this one to mail them, as far as it still holds it, the bags before the bank:
-- { { to, key, bags = { [itemID] = units }, bank = { ... }, all = { ... }, units }, ... }, names A to Z.
function Seller.Requests(me)
	local keys = {}
	for key, request in pairs(ns.db.mailRequests) do
		-- A request the bank alt saved before 1.48.2 is left out (#44).
		local fromBankAlt = Seller.Enabled() and Seller.IsName(request.to)
		if key ~= me and request.to and not IsMyName(request.to) and not fromBankAlt and AskedOfMe(request)
			and StillCrafts(key) then
			keys[#keys + 1] = key
		end
	end
	if #keys == 0 then return {} end
	table.sort(keys, function(a, b) return ns.db.mailRequests[a].to < ns.db.mailRequests[b].to end)
	local bags, left, list = ns.Stock.BagContents(), {}, {}
	for _, key in ipairs(keys) do
		local request = ns.db.mailRequests[key]
		local entry = { to = request.to, key = key, bags = {}, bank = {}, all = {}, units = 0 }
		for itemID, units in pairs(AskedOfMe(request)) do
			-- One item two crafters ask for is only promised once.
			left[itemID] = left[itemID] or { bags = bags[itemID] or 0, bank = ns.Stock.Bank(itemID) or 0 }
			local have = left[itemID]
			local fromBags = math.min(units, have.bags)
			local fromBank = math.min(units - fromBags, have.bank)
			have.bags, have.bank = have.bags - fromBags, have.bank - fromBank
			if fromBags > 0 then entry.bags[itemID] = fromBags end
			if fromBank > 0 then entry.bank[itemID] = fromBank end
			if fromBags + fromBank > 0 then entry.all[itemID] = fromBags + fromBank end
			entry.units = entry.units + fromBags + fromBank
		end
		if entry.units > 0 then list[#list + 1] = entry end
	end
	return list
end

-- Sent: the request asks for that much less, until the crafter's own list is rebuilt.
local function Delivered(key, itemID, units)
	local request = ns.db.mailRequests[key]
	local items = request and AskedOfMe(request)
	if not (items and items[itemID]) then return end
	items[itemID] = items[itemID] - units
	if items[itemID] <= 0 then items[itemID] = nil end
end

-- What's in the bags to send right now.
function Seller.Pending()
	local send = ns.plan and ns.plan.send
	if not send or next(send.bags) == nil then return nil end
	return send.bags
end

function Seller.Busy()
	return job ~= nil
end

function Seller.IsOpen()
	return open
end

-- The next mail to send: crafts to the bank alt first, then materials another crafter asked for. Returns the name,
-- { [itemID] = units } from the bags, and the request (nil for the bank alt), or nil.
function Seller.NextSend()
	local pending = Seller.Active() and Seller.Pending()
	if pending then return Seller.Name(), pending end
	for _, request in ipairs(ns.plan and ns.plan.requests or {}) do
		if next(request.bags) then return request.to, request.bags, request end
	end
end

-- Mails sent and to send while a job runs, else nil.
function Seller.Progress()
	if job then return job.units, job.total end
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------

local function Changed()
	if ns.UI and ns.UI.SyncMailButton then ns.UI.SyncMailButton() end
	if Seller.SyncMailboxButton then Seller.SyncMailboxButton() end
end
Seller.Changed = Changed

local function MaxAttachments()
	return ATTACHMENTS_MAX_SEND or ns.Planner.MAIL_SLOTS
end

-- The first empty attachment slot of the mail being written, or nil when it's full.
local function FreeAttachment()
	for index = 1, MaxAttachments() do
		if not GetSendMailItem(index) then return index end
	end
end

local function AttachedCount()
	local count = 0
	for index = 1, MaxAttachments() do
		if GetSendMailItem(index) then count = count + 1 end
	end
	return count
end

local function Finish(stopped)
	local done = job
	job = nil
	if not done then return end
	if done.sending or #(done.attached or {}) > 0 then pcall(ClearSendMail) end
	if ClearCursor and GetCursorInfo() then ClearCursor() end
	local name = done.to
	if done.units > 0 then
		ns.Say("chatDone", ("Mail: sent %d to %s in %s, postage %s."):format(done.units, name,
			ns.Plural(done.mails, "mail", "mails"), ns.Money(done.postage)))
	end
	if stopped then
		ns.Say("chatWarnings", ("Mail to %s stopped: %s."):format(name, stopped))
	elseif done.units == 0 then
		ns.Say("chatDone", "Mail: nothing to send.")
	end
	ns.RequestPlan()
	Changed()
end

local Step

local function Later(delay)
	local this = job
	C_Timer.After(delay or TIMING.STEP, function()
		if job == this then Step() end
	end)
end

-- A slot this mailing already took from, or a bound item (it can't be mailed).
local function Skip(bag, slot, info)
	return info.isBound or job.used[bag .. ":" .. slot]
end

local function Send()
	if #job.attached == 0 then return Finish() end
	local price = GetSendMailPrice and GetSendMailPrice() or (#job.attached * ns.Planner.POSTAGE)
	if price > GetMoney() then return Finish("not enough gold for the postage") end
	local units = 0
	for _, attached in ipairs(job.attached) do units = units + attached.count end
	local first = ns.Items.Name(job.attached[1].itemID) or "Crafts"
	local subject = #job.attached > 1 and ("%s and more (%d)"):format(first, units) or ("%s x%d"):format(first, units)
	job.sending = { at = GetTime(), price = price }
	SendMail(job.to, subject, "")
	Later()
end

Step = function()
	if not job then return end
	if not open then return Finish("the mailbox closed") end
	if InCombatLockdown() then return Finish("combat") end
	if job.sending then
		if GetTime() - job.sending.at > TIMING.SEND_WAIT then
			-- Sent by itself and never answered: the game likely only sends mail on a click, so the button it is.
			if job.auto then ns.db.ui.noAutoMail = true end
			return Finish(job.auto and "the game didn't send it by itself; press Send crafts at the mailbox from now on"
				or "no answer from the server")
		end
		return Later()
	end
	local pending = job.pending
	if pending then
		local name, itemID = GetSendMailItem(pending.index)
		if name or itemID then
			job.pending = nil
			table.insert(job.attached, { itemID = pending.itemID, count = pending.amount })
		elseif GetTime() - pending.at > TIMING.ATTACH_WAIT then
			if GetCursorInfo() then ClearCursor() end
			job.pending = nil
			job.items[pending.item].left = job.items[pending.item].left + pending.amount
		else
			return Later()
		end
	end
	local item = job.items[job.index]
	while item and item.left <= 0 do
		job.index = job.index + 1
		item = job.items[job.index]
	end
	local index = FreeAttachment()
	if not item or not index or #job.attached >= ns.Planner.MAIL_SLOTS then return Send() end
	local source = ns.Stock.TakeFrom(BAGS, item.itemID, item.left, Skip)
	if not source then
		item.left = 0
		return Later()
	end
	local amount = math.min(source.count, item.left)
	ns.Stock.PickUp(source, amount)
	ClickSendMailItemButton(index)
	job.used[source.bag .. ":" .. source.slot] = true
	item.left = item.left - amount
	job.pending = { index = index, item = job.index, itemID = item.itemID, amount = amount, at = GetTime() }
	Later()
end

-- Starts mailing the crafts in the bags to the bank alt, else the materials another crafter asked for. auto: started
-- by the mailbox opening, not a click (crafts only). Returns false and why when it can't.
function Seller.Run(auto)
	if job then return false, "Already sending." end
	if taking then return false, "Wait for the mail being taken out." end
	local to, pending, request = Seller.NextSend()
	if not to and not (ns.plan and ns.plan.requests and #ns.plan.requests > 0) and not Seller.Active() then
		return false, "Bank alt mode is off, or this is the bank alt."
	end
	if not open then return false, "Open a mailbox first." end
	local blocked = ns.Stock.MoveBlocked()
	if blocked then return false, blocked end
	if AttachedCount() > 0 then return false, "Finish or clear the mail you're writing first." end
	if not pending or (auto and request) then
		return false, Seller.Active() and "No crafts in your bags to send." or "Nothing in your bags to mail."
	end
	-- The attachments go on the Send Mail tab, which has to be the one showing.
	if SendMailFrame and not SendMailFrame:IsShown() and MailFrameTab_OnClick then pcall(MailFrameTab_OnClick, nil, 2) end
	local items, total = {}, 0
	for itemID, units in pairs(pending) do
		table.insert(items, { itemID = itemID, left = units })
		total = total + units
	end
	table.sort(items, function(a, b) return a.itemID < b.itemID end)
	job = { to = to, request = request and request.key, items = items, index = 1, attached = {}, used = {}, auto = auto,
		mails = 0, units = 0, postage = 0, total = total }
	Changed()
	Step()
	return true
end

ns.On("MAIL_SEND_SUCCESS", function()
	if not (job and job.sending) then return end
	local price = job.sending.price
	local share = price / #job.attached
	for _, attached in ipairs(job.attached) do
		if job.request then
			Delivered(job.request, attached.itemID, attached.count)
		else
			NoteTransit(attached.itemID, attached.count)
			ns.Sales.AddPostage(attached.itemID, share)
		end
		job.units = job.units + attached.count
	end
	job.mails, job.postage = job.mails + 1, job.postage + price
	job.sending, job.attached, job.used = nil, {}, {}
	Changed()
	Later()
end)

ns.On("MAIL_FAILED", function()
	if job and job.sending then Finish("the mail was refused") end
end)

-- The game refusing an add-on's call: sending by itself isn't allowed, so from now on it waits for the button.
local function Blocked(addon)
	if addon ~= addonName or not job then return end
	local auto = job.auto
	Finish(auto and "the game doesn't let add-ons send mail by themselves" or "the game blocked it")
	if auto and not ns.db.ui.noAutoMail then
		ns.db.ui.noAutoMail = true
		ns.Say("chatWarnings", "From now on press Send crafts at the mailbox to mail your crafts to " .. (Seller.Name() or "your bank alt") .. ".")
	end
end
ns.On("ADDON_ACTION_BLOCKED", Blocked)
ns.On("ADDON_ACTION_FORBIDDEN", Blocked)

---------------------------------------------------------------------------
-- Taking out: the Collect step's materials and no more. With bag runs, everything bought waits in the mailbox and
-- each run takes only its share, so the bags aren't full before the crafting starts.
---------------------------------------------------------------------------

local function TakeChanged()
	if ns.UI and ns.UI.SyncCollectButton then ns.UI.SyncCollectButton() end
end

-- Units of an item in the bags, bound or not.
local function BagCount(itemID)
	local count = 0
	for _, bag in ipairs(BAGS) do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.itemID == itemID then count = count + (info.stackCount or 1) end
		end
	end
	return count
end

-- True when count more of an item fit in the bags: an empty slot it may go in, or room on a stack of it.
local function Fits(itemID, count)
	local stack = ns.Items.StackSize(itemID) or 1
	for _, bag in ipairs(BAGS) do
		if bag ~= 5 or ns.Items.IsReagent(itemID) then
			for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
				local info = C_Container.GetContainerItemInfo(bag, slot)
				if not info or (info.itemID == itemID and (info.stackCount or 1) + count <= stack) then return true end
			end
		end
	end
	return false
end

-- The attachment to take next for need: { [itemID] = units }. Per item, the smallest one that covers what's still
-- wanted, else the biggest, so as little as possible comes out past the need (a mail's stack can't be split).
function Seller.PickAttachment(attachments, need)
	local best, bestCovers
	for _, attachment in ipairs(attachments) do
		local want = need[attachment.itemID] or 0
		if want > 0 then
			local covers = attachment.count >= want
			local better
			if not best then
				better = true
			elseif covers ~= bestCovers then
				better = covers
			elseif covers then
				better = attachment.count < best.count
			else
				better = attachment.count > best.count
			end
			if better then best, bestCovers = attachment, covers end
		end
	end
	return best
end

-- What the Collect step wants out of the mailbox: { [itemID] = units } or nil.
function Seller.CollectNeed()
	local plan = ns.ActivePlan()
	if ns.db.ui.farmMode or not plan.mail or next(plan.mail) == nil then return nil end
	return plan.mail
end

-- Units the Collect step would take now: what it wants, as far as the mailbox has it.
function Seller.CollectAvailable()
	local need = Seller.CollectNeed()
	if not need or not open then return 0 end
	local have = {}
	for _, attachment in ipairs(ns.Stock.MailAttachments()) do
		have[attachment.itemID] = (have[attachment.itemID] or 0) + attachment.count
	end
	local units = 0
	for itemID, want in pairs(need) do units = units + math.min(want, have[itemID] or 0) end
	return units
end

function Seller.CollectProgress()
	if taking then return taking.units, taking.total end
end

local function TakeFinish(stopped)
	local done = taking
	taking = nil
	if not done then return end
	if stopped then
		ns.Say("chatWarnings", ("Mailbox: stopped (%s) after taking out %d."):format(stopped, done.units))
	else
		local left = 0
		for _, units in pairs(done.need) do left = left + math.max(0, units) end
		ns.Say("chatDone", ("Mailbox: took out %d%s."):format(done.units,
			left > 0 and (", %d more aren't in the mailbox yet"):format(left) or ""))
		if left > 0 and ns.Stock.MailHidden() > 0 then
			ns.Say("chatDone", "Mailbox: more mail waits than it shows: close and reopen it for the rest.")
		end
	end
	ns.RequestPlan()
	TakeChanged()
end

local TakeStep

local function TakeLater()
	local this = taking
	C_Timer.After(TIMING.STEP, function()
		if taking == this then TakeStep() end
	end)
end

TakeStep = function()
	if not taking then return end
	if not open then return TakeFinish("the mailbox closed") end
	if InCombatLockdown() then return TakeFinish("combat") end
	local pending = taking.pending
	if pending then
		if BagCount(pending.itemID) >= pending.before + pending.count then
			taking.pending = nil
			taking.need[pending.itemID] = taking.need[pending.itemID] - pending.count
			taking.units = taking.units + pending.count
			TakeChanged()
		elseif GetTime() - pending.at > TIMING.ATTACH_WAIT then
			return TakeFinish("the mailbox didn't hand it over")
		else
			return TakeLater()
		end
	end
	local attachment = Seller.PickAttachment(ns.Stock.MailAttachments(), taking.need)
	if not attachment then return TakeFinish() end
	if not Fits(attachment.itemID, attachment.count) then return TakeFinish("your bags are full") end
	taking.pending = { itemID = attachment.itemID, before = BagCount(attachment.itemID), count = attachment.count,
		at = GetTime() }
	TakeInboxItem(attachment.index, attachment.slot)
	TakeLater()
end

-- Starts taking the Collect step's materials out of the open mailbox. Returns false and why when it can't.
function Seller.Collect()
	if taking then return false, "Already taking out." end
	if job then return false, "Wait for the mail being sent." end
	if not open then return false, "Open a mailbox first." end
	local blocked = ns.Stock.MoveBlocked()
	if blocked then return false, blocked end
	local need = Seller.CollectNeed()
	if not need then return false, "Nothing to take out." end
	local total = Seller.CollectAvailable()
	if total <= 0 then return false, "None of it is in your mailbox yet." end
	local copy = {}
	for itemID, units in pairs(need) do copy[itemID] = units end
	taking = { need = copy, units = 0, total = total }
	TakeChanged()
	TakeStep()
	return true
end

function Seller.CollectButtonText()
	local units, total = Seller.CollectProgress()
	if units then return ("Taking out... %d / %d"):format(units, total), false end
	local what = ns.ActivePlan().run and "this run's materials" or "what your queue needs"
	if not open then return "Open a mailbox and this takes out " .. what, false end
	local available = Seller.CollectAvailable()
	if available <= 0 then return "None of it is in your mailbox yet", false end
	return ("Take out %s: %d"):format(what, available), true
end

---------------------------------------------------------------------------
-- The mailbox
---------------------------------------------------------------------------

-- The button under the mailbox window.
local mailboxButton

function Seller.ButtonText()
	local sent, total = Seller.Progress()
	if sent then return ("Sending to %s... %d / %d"):format(job.to, sent, total), false end
	local to, pending, request = Seller.NextSend()
	local what = request and "materials" or "crafts"
	local name = to or Seller.Name() or "bank alt"
	if not open then return ("Open a mailbox and this sends your %s to %s"):format(what, name), false end
	if not pending then
		return Seller.Active() and ("No crafts to send to " .. name) or "Nothing in your bags to mail", false
	end
	local units, slots = 0, 0
	for itemID, count in pairs(pending) do
		units = units + count
		slots = slots + math.ceil(count / math.max(1, ns.Items.StackSize(itemID) or 1))
	end
	local _, postage = ns.Planner.MailCost(slots)
	return ("Send %s to %s: %d, about %s postage"):format(what, name, units, ns.Money(postage)), true
end

function Seller.AddTooltipLines(tooltip)
	local to, pending, request = Seller.NextSend()
	if request then
		tooltip:AddLine(("Attaches what %s asked this character for, whole stacks, 12 to a mail, and sends it. Postage "
			.. "is %dc per stack. It stops if the mailbox closes or a fight starts."):format(to, ns.Planner.POSTAGE),
			1, 1, 1, true)
	else
		tooltip:AddLine(("Attaches the crafts in your bags, whole stacks, 12 to a mail, and sends them to %s. Postage "
			.. "is %dc per stack. What your queue still needs and your tools stay. It stops if the mailbox closes or a "
			.. "fight starts."):format(Seller.Name() or "your bank alt", ns.Planner.POSTAGE), 1, 1, 1, true)
	end
	if pending then
		tooltip:AddLine(" ")
		local ids = {}
		for itemID in pairs(pending) do table.insert(ids, itemID) end
		table.sort(ids)
		for _, itemID in ipairs(ids) do
			tooltip:AddDoubleLine(ns.Items.Name(itemID) or "?", "x" .. pending[itemID], 1, 1, 1, 1, 1, 1)
		end
	end
end

function Seller.SyncMailboxButton()
	if not mailboxButton then
		if not open or not MailFrame or not (ns.UI and ns.UI.FlatButton) or not Seller.NextSend() then return end
		mailboxButton = ns.UI.FlatButton(MailFrame, "", 300, 24, true)
		mailboxButton:SetPoint("TOPLEFT", MailFrame, "BOTTOMLEFT", 0, -4)
		mailboxButton:SetScript("OnClick", function()
			ns.SayWhyNot(Seller.Run(false))
		end)
		mailboxButton:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
			GameTooltip:SetText(select(3, Seller.NextSend()) and "Mail" or "Bank alt mode")
			Seller.AddTooltipLines(GameTooltip)
			GameTooltip:Show()
		end)
		mailboxButton:SetScript("OnLeave", GameTooltip_Hide)
	end
	local shown = open and (job ~= nil or Seller.NextSend() ~= nil)
	mailboxButton:SetShown(shown)
	if shown then
		local text, enabled = Seller.ButtonText()
		mailboxButton:SetText(text)
		mailboxButton:SetEnabled(enabled)
	end
end

local function SetOpen(state)
	if open == state then return end
	open = state
	if not open then
		autoDone = false
		if job then Finish("the mailbox closed") end
		if taking then TakeFinish("the mailbox closed") end
	end
	Changed()
	TakeChanged()
	if ns.UI and ns.UI.Refresh then ns.UI.Refresh("next") end
end

-- Opening the mailbox: the bank alt's mail now shows what was on its way; a crafter sends its crafts by itself.
local function MailboxOpened()
	SetOpen(true)
	if Seller.IsMe() and ns.db.sellerTransit and next(ns.db.sellerTransit) then
		wipe(ns.db.sellerTransit)
		ns.RequestPlan()
	end
	if autoDone or not Seller.Active() or ns.db.ui.noAutoMail or ns.db.ui.mailOnClick ~= false then return end
	autoDone = true
	C_Timer.After(TIMING.AUTO_DELAY, function()
		if open and not job and Seller.Pending() then Seller.Run(true) end
	end)
end

ns.On("MAIL_SHOW", MailboxOpened)
ns.On("MAIL_CLOSED", function() SetOpen(false) end)
ns.On("BAG_UPDATE_DELAYED", function()
	if open then
		Changed()
		TakeChanged()
	end
end)
ns.On("MAIL_INBOX_UPDATE", function()
	if open then TakeChanged() end
end)
local function IsMailbox(kind)
	local types = Enum and Enum.PlayerInteractionType
	return types and types.MailInfo ~= nil and kind == types.MailInfo
end
ns.On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(kind)
	if IsMailbox(kind) then MailboxOpened() end
end)
ns.On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(kind)
	if IsMailbox(kind) then SetOpen(false) end
end)
