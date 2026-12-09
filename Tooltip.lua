local _, ns = ...

-- A few lines of the add-on's own numbers in every item tooltip (#59): for an item your characters craft, what one
-- costs, what a craft earns, its chance to sell and its restock goal; for a material your recipes use, the cheapest
-- way to get it. Shift adds what one craft's materials cost. Off with "Item tooltips" on the Options tab.
local Tooltip = {}
ns.Tooltip = Tooltip

local CACHE_SECONDS = 5
local GOLD, WHITE, MUTED = { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.6, 0.6, 0.6 }
local HOW = { ah = "auction house", vendor = "vendor", craft = "crafted" }

-- Worked out once for a few seconds: tooltips are drawn again and again while the mouse rests on an item.
local cache = { at = -CACHE_SECONDS, items = {} }

local function Fresh()
	local now = GetTime()
	if now - cache.at >= CACHE_SECONDS then
		cache = { at = now, items = {}, ctx = ns.NewContext(), known = ns.Recipes.KnownMap() }
	end
	return cache
end

-- Items any known recipe uses, by item ID.
local function Materials(state)
	if state.materials then return state.materials end
	local used = {}
	for _, recipeIDs in pairs(state.known) do
		for _, recipeID in ipairs(recipeIDs) do
			local recipe = ns.db.recipes[recipeID]
			for _, slot in ipairs(recipe and recipe.r or {}) do
				for index = 2, #slot do used[slot[index]] = true end
			end
		end
	end
	state.materials = used
	return used
end

-- The most profitable known recipe for an item (the cheapest one when it can't be sold), or nil.
local function BestResult(state, itemID, sellable)
	local best
	for _, recipeID in ipairs(state.known[itemID] or {}) do
		local result = ns.Planner.Profit(state.ctx, recipeID)
		if result and result.cost then
			if not best then
				best = result
			elseif sellable and result.net and (not best.net or result.net > best.net) then
				best = result
			elseif not sellable and result.cost < best.cost then
				best = result
			end
		end
	end
	return best
end

local function Line(left, right, color)
	return { left = left, right = right, color = color or WHITE }
end

-- What goes under an item's own tooltip text: { { left, right, color }, ... }, empty when there's nothing to say.
-- detail = Shift held: one craft's materials too.
function Tooltip.Lines(itemID, detail)
	if not (itemID and ns.db) then return {} end
	local state = Fresh()
	local key = itemID .. (detail and "+" or "")
	if state.items[key] then return state.items[key] end
	local lines = {}
	local sellable = ns.Items.CanSellOnAH(itemID)
	local result = state.known[itemID] and BestResult(state, itemID, sellable)
	if result then
		lines[#lines + 1] = Line("Craft cost (each)", ns.Money(result.cost / result.yield))
		if sellable and result.net then
			lines[#lines + 1] = Line("Profit per craft", ns.Money(result.net), result.net < 0 and { 1, 0.3, 0.3 } or { 0.3, 1, 0.3 })
		end
		local name = ns.Items.Name(itemID)
		local chance = name and ns.Sales.Chance(name)
		if chance then lines[#lines + 1] = Line("Sells within 24 hours", ("%d%%"):format(math.floor(chance * 100 + 0.5))) end
		local goal = sellable and ns.Restock.Goal(itemID)
		if goal then lines[#lines + 1] = Line("Restock goal", tostring(goal)) end
		if detail then
			lines[#lines + 1] = Line("One craft's materials", nil, GOLD)
			for _, part in ipairs(result.parts or {}) do
				local partName = ns.Items.Name(part.itemID) or "Loading..."
				lines[#lines + 1] = Line(("  %s x%d (%s)"):format(partName, part.qty, HOW[part.kind] or "no price"),
					part.unit and ns.Money(part.unit * part.qty) or "?", MUTED)
			end
		end
	elseif Materials(state)[itemID] then
		local unit, kind = ns.Planner.ItemCost(state.ctx, itemID)
		if unit then
			lines[#lines + 1] = Line("Cheapest (" .. (HOW[kind] or kind) .. ")", ns.Money(unit))
		end
	end
	if #lines > 0 then table.insert(lines, 1, Line("Crafting and Farming Forever", nil, GOLD)) end
	state.items[key] = lines
	return lines
end

-- The add-on's own windows explain their items already.
local function OwnWindow(frame)
	for _ = 1, 8 do
		if type(frame) ~= "table" then return false end
		local name = frame.GetName and frame:GetName()
		if name and name:find("^CFF") then return true end
		frame = frame.GetParent and frame:GetParent()
	end
	return false
end

function Tooltip.Add(tooltip, itemID)
	if not (ns.db and ns.Option("itemTooltips")) or OwnWindow(tooltip:GetOwner()) then return end
	local lines = Tooltip.Lines(itemID, IsShiftKeyDown())
	if #lines == 0 then return end
	tooltip:AddLine(" ")
	for _, line in ipairs(lines) do
		local r, g, b = line.color[1], line.color[2], line.color[3]
		if line.right then
			tooltip:AddDoubleLine(line.left, line.right, r, g, b, 1, 1, 1)
		else
			tooltip:AddLine(line.left, r, g, b)
		end
	end
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType then
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
		if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
		local itemID = data and data.id
		if itemID then Tooltip.Add(tooltip, itemID) end
	end)
elseif GameTooltip and GameTooltip.HookScript then
	GameTooltip:HookScript("OnTooltipSetItem", function(tooltip)
		local _, link = tooltip:GetItem()
		local itemID = link and tonumber(link:match("item:(%d+)"))
		if itemID then Tooltip.Add(tooltip, itemID) end
	end)
end
