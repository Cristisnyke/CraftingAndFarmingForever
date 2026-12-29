-- Crafting and Farming Forever :: Options
-- The Options tab: what the add-on shows and how its chat messages are worded. The same controls are built twice,
-- once in the main window's Options tab and once in the game's own Options > AddOns list, and both stay in step.
-- Categories down the left; each category is a page of rows, one setting a row: its name and a short explanation on
-- the left, its control on the right. A page taller than the window scrolls.

local _, ns = ...

local Options = {}
ns.Options = Options

local TITLE = "Crafting and Farming Forever"
local LEFT = 16
local MUTED = "|cff999999"
local built = {} -- every set of controls made, as { parent, update }

-- A setting changed: everything it can show or hide is redrawn, and the other copy of the controls follows.
local function Changed(prices)
	if prices then
		ns.InvalidateProfit()
		ns.RequestPlan()
	end
	ns.Advertise.UpdateButtons()
	ns.UI.RefreshQueue()
	ns.UI.Refresh("profit")
	Options.Sync()
end

function Options.Sync()
	for _, entry in ipairs(built) do
		if entry.parent:IsVisible() then entry.update() end
	end
end

-- From the game's own options page: that window covers ours, so it closes first (the game won't allow it in combat).
function Options.Open()
	if SettingsPanel and SettingsPanel:IsShown() and not InCombatLockdown() then HideUIPanel(SettingsPanel) end
	ns.UI.Show("options")
end

---------------------------------------------------------------------------
-- Pages and rows
---------------------------------------------------------------------------

local SIDE_LEFT, SIDE_WIDTH, SIDE_STEP = 10, 106, 26 -- as the profession tabs on the Profit tab
local PAGE_LEFT, PAGE_RIGHT, PAGE_BOTTOM = 126, 26, 10
local ROW_PAD, ROW_MIN = 8, 34
local EDGE = 12 -- from a row's side to its text or control
local DIMMED = 0.4 -- a row whose setting does nothing right now

local function Paint(texture, color, alpha) texture:SetColorTexture(color[1], color[2], color[3], alpha or 1) end

local View = {}
View.__index = View

-- The empty frame: the categories' column and the scrolling page beside it.
local function NewView(parent, top)
	local view = setmetatable({ parent = parent, pages = {}, syncs = {} }, View)
	local scroll = CreateFrame("ScrollFrame", nil, parent)
	scroll:SetPoint("TOPLEFT", PAGE_LEFT, -top)
	scroll:SetPoint("BOTTOMRIGHT", -PAGE_RIGHT, PAGE_BOTTOM)
	scroll:EnableMouseWheel(true)
	view.scroll = scroll
	local child = CreateFrame("Frame", nil, scroll)
	child:SetSize(1, 1)
	scroll:SetScrollChild(child)
	view.child = child

	local slider = CreateFrame("Slider", nil, parent)
	slider:SetPoint("TOPRIGHT", -10, -top)
	slider:SetPoint("BOTTOMRIGHT", -10, PAGE_BOTTOM)
	slider:SetWidth(8)
	slider:SetOrientation("VERTICAL")
	local track = slider:CreateTexture(nil, "BACKGROUND")
	track:SetAllPoints()
	track:SetColorTexture(1, 1, 1, 0.04)
	local thumb = slider:CreateTexture(nil, "OVERLAY")
	Paint(thumb, ns.UI.THEME.buttonEdge)
	thumb:SetSize(8, 36)
	slider:SetThumbTexture(thumb)
	slider:SetMinMaxValues(0, 0)
	slider:SetValue(0)
	slider:SetScript("OnValueChanged", function(_, value) scroll:SetVerticalScroll(value) end)
	view.slider = slider
	view.offset, view.most = 0, 0
	scroll:SetScript("OnMouseWheel", function(_, delta) view:ScrollTo((scroll:GetVerticalScroll() or 0) - delta * 40) end)
	scroll:SetScript("OnSizeChanged", function() view:Layout() end)
	return view
end

function View:ScrollTo(offset)
	self.slider:SetValue(math.max(0, math.min(offset, self.most)))
end

-- A category: its button on the left and its page of rows.
function View:Page(title)
	local page = CreateFrame("Frame", nil, self.child)
	page:SetPoint("TOPLEFT")
	page:SetPoint("TOPRIGHT")
	page:Hide()
	page.title, page.items, page.Fill = title, {}, false
	local button = ns.UI.FlatButton(self.parent, title, SIDE_WIDTH, 24)
	button:SetPoint("TOPLEFT", SIDE_LEFT, -(self.top + #self.pages * SIDE_STEP))
	button:SetScript("OnClick", function() self:Select(page) end)
	page.button = button
	table.insert(self.pages, page)
	return page
end

function View:Select(page)
	self.page = page
	if page.Fill then page:Fill() end
	for _, other in ipairs(self.pages) do
		local on = other == page
		other:SetShown(on)
		if on then
			other.button:SetText("|cffffffff" .. other.title .. "|r")
			other.button:LockHighlight()
		else
			other.button:SetText(other.title)
			other.button:UnlockHighlight()
		end
	end
	self:Layout()
	self:ScrollTo(0)
end

-- Stacks the shown page's rows; a row is as tall as its wrapped text or its control needs. Again whenever the window's
-- size or a text changes.
function View:Layout()
	local page, width = self.page, self.scroll:GetWidth() or 0
	if not page or width < 1 then return end
	self.child:SetWidth(width)
	local y = 0
	for _, item in ipairs(page.items) do
		if item:IsShown() then
			local height = item.fixedHeight
			if not height then
				local textWidth = math.max(80, width - 2 * EDGE - (item.controlWidth > 0 and item.controlWidth + 16 or 0))
				item.title:SetWidth(textWidth)
				item.about:SetWidth(textWidth)
				local text = (item.title:GetStringHeight() or 12) + 3 + (item.about:GetStringHeight() or 12)
				height = math.ceil(math.max(ROW_MIN, text + 2 * ROW_PAD, item.controlHeight + 2 * ROW_PAD) + item.below)
			end
			item:SetHeight(height)
			item:ClearAllPoints()
			item:SetPoint("TOPLEFT", 0, -y)
			item:SetPoint("TOPRIGHT", 0, -y)
			y = y + height
		end
	end
	page:SetHeight(math.max(1, y))
	self.child:SetHeight(math.max(1, y))
	self.height = y
	self.most = math.max(0, y - (self.scroll:GetHeight() or 0))
	self.slider:SetMinMaxValues(0, self.most)
	self.slider:SetShown(self.most > 0)
	self:ScrollTo(self.scroll:GetVerticalScroll() or 0)
end

-- Shows every saved value again, dims the rows that do nothing right now, and fits the page.
function View:Sync()
	for _, control in ipairs(self.syncs) do control:Sync() end
	if self.page.Fill then self.page:Fill() end
	for _, page in ipairs(self.pages) do
		for _, item in ipairs(page.items) do
			if item.needs then item:SetAlpha(item.needs() and 1 or DIMMED) end
		end
	end
	self:Layout()
end

local function Heading(page, text)
	local item = CreateFrame("Frame", nil, page)
	item.fixedHeight, item.needs = #page.items == 0 and 24 or 36, false
	local label = item:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	label:SetPoint("BOTTOMLEFT", EDGE, 6)
	label:SetText(text)
	local rule = item:CreateTexture(nil, "ARTWORK")
	Paint(rule, ns.UI.THEME.border)
	rule:SetHeight(1)
	rule:SetPoint("BOTTOMLEFT")
	rule:SetPoint("BOTTOMRIGHT")
	table.insert(page.items, item)
	return item
end

-- The row lights up under the mouse, also while the mouse is on its control, and shows the long explanation if it has one.
local function Hover(row, frame)
	frame:SetScript("OnEnter", function()
		row.glow:Show()
		if not row.tip then return end
		GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
		GameTooltip:SetText(row.title:GetText())
		GameTooltip:AddLine(row.tip, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	frame:SetScript("OnLeave", function()
		row.glow:Hide()
		GameTooltip_Hide()
	end)
end

-- One setting: about = the short explanation under its name, tip = the long one on hover (optional). The caller puts
-- the control on the right and gives its size, or below the text (below = the room it needs there).
local function Row(page, title, about, tip, controlWidth, controlHeight, below)
	local row = CreateFrame("Frame", nil, page)
	row.controlWidth, row.controlHeight, row.below = controlWidth or 0, controlHeight or 0, below or 0
	row.fixedHeight, row.needs, row.tip = false, false, tip or false
	row:EnableMouse(true)
	row.glow = row:CreateTexture(nil, "BACKGROUND")
	row.glow:SetAllPoints()
	Paint(row.glow, ns.UI.THEME.accent, 0.08)
	row.glow:Hide()
	local line = row:CreateTexture(nil, "ARTWORK")
	line:SetColorTexture(1, 1, 1, 0.05)
	line:SetHeight(1)
	line:SetPoint("BOTTOMLEFT")
	line:SetPoint("BOTTOMRIGHT")
	row.title = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	row.title:SetPoint("TOPLEFT", EDGE, -ROW_PAD)
	row.title:SetJustifyH("LEFT")
	row.title:SetText(title)
	row.about = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.about:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -3)
	row.about:SetJustifyH("LEFT")
	row.about:SetTextColor(0.62, 0.66, 0.72)
	row.about:SetText(about)
	Hover(row, row)
	table.insert(page.items, row)
	return row
end

---------------------------------------------------------------------------
-- Controls
---------------------------------------------------------------------------

-- An on/off switch at the right of its row; a click anywhere on the row flips it. prices = the choice changes what
-- crafts cost or earn.
local SWITCH_WIDTH, SWITCH_HEIGHT, KNOB = 36, 18, 12
local function Switch(row, read, write, prices)
	local theme = ns.UI.THEME
	local switch = CreateFrame("CheckButton", nil, row)
	switch:SetSize(SWITCH_WIDTH, SWITCH_HEIGHT)
	switch:SetPoint("RIGHT", -EDGE, 0)
	local edge = switch:CreateTexture(nil, "BACKGROUND")
	edge:SetAllPoints()
	local fill = switch:CreateTexture(nil, "BORDER")
	fill:SetPoint("TOPLEFT", 1, -1)
	fill:SetPoint("BOTTOMRIGHT", -1, 1)
	local knob = switch:CreateTexture(nil, "OVERLAY")
	knob:SetSize(KNOB, KNOB)
	switch.Draw = function(_, on)
		Paint(edge, on and theme.primaryEdge or theme.buttonEdge)
		Paint(fill, on and theme.primary or theme.field)
		if on then knob:SetColorTexture(1, 1, 1, 1) else knob:SetColorTexture(0.45, 0.50, 0.58, 1) end
		knob:ClearAllPoints()
		knob:SetPoint(on and "RIGHT" or "LEFT", on and -3 or 3, 0)
	end
	switch:SetScript("OnClick", function(self)
		local on = self:GetChecked() and true or false
		self:Draw(on)
		write(on)
		Changed(prices)
	end)
	switch.Sync = function(self)
		local on = read() and true or false
		self:SetChecked(on)
		self:Draw(on)
	end
	row:SetScript("OnMouseUp", function(_, button)
		if button == "LeftButton" and row:IsMouseOver() then switch:Click() end
	end)
	Hover(row, switch)
	return switch
end

-- A box to type a value in, at the right of its row.
local function Field(row, width, letters, numeric, save, shown)
	local box = ns.UI.SkinBox(CreateFrame("EditBox", nil, row, "InputBoxTemplate"))
	box:SetSize(width, 20)
	box:SetPoint("RIGHT", -EDGE - 2, 0)
	box:SetAutoFocus(false)
	box:SetMaxLetters(letters)
	if numeric then box:SetNumeric(true) end
	ns.UI.EditField(box, save, shown)
	Hover(row, box)
	return box
end

-- One of a few choices, as buttons in a grid at the right of its row: list = { { key, label }, ... }.
local CHOICE_HEIGHT, CHOICE_GAP = 20, 2
local function ChoiceSize(count, columns, width)
	return columns * (width + CHOICE_GAP) - CHOICE_GAP, math.ceil(count / columns) * (CHOICE_HEIGHT + CHOICE_GAP) - CHOICE_GAP
end
local function Choices(row, list, columns, width, current, pick)
	local across, down = ChoiceSize(#list, columns, width)
	local grid = CreateFrame("Frame", nil, row)
	grid:SetSize(across, down)
	grid:SetPoint("RIGHT", -EDGE, 0)
	grid.buttons = {}
	for index, entry in ipairs(list) do
		local button = ns.UI.FlatButton(grid, entry.label, width, CHOICE_HEIGHT)
		button:SetPoint("TOPLEFT", ((index - 1) % columns) * (width + CHOICE_GAP),
			-math.floor((index - 1) / columns) * (CHOICE_HEIGHT + CHOICE_GAP))
		button.label = entry.label
		button:SetScript("OnClick", function()
			pick(entry.key)
			Changed()
		end)
		Hover(row, button)
		grid.buttons[entry.key] = button
	end
	grid.Sync = function(self)
		local chosen = current()
		for key, button in pairs(self.buttons) do
			if key == chosen then
				button:SetText("|cffffffff" .. button.label .. "|r")
				button:LockHighlight()
			else
				button:SetText(button.label)
				button:UnlockHighlight()
			end
		end
	end
	return grid
end

-- A one-line box for a chat message under its row's text, with a Default button and a line showing what it sends. Saves
-- on Enter or when it loses focus; Escape puts back what was saved.
local MESSAGE_ROOM = 48
local function MessageBox(row, maxBytes, read, write, default, preview)
	local box = ns.UI.SkinBox(CreateFrame("EditBox", nil, row, "InputBoxTemplate"))
	box:SetHeight(20)
	box:SetPoint("BOTTOMLEFT", EDGE + 6, 28)
	box:SetPoint("BOTTOMRIGHT", -EDGE - 74, 28)
	box:SetAutoFocus(false)
	box:SetMaxLetters(maxBytes)

	local example = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	example:SetPoint("BOTTOMLEFT", EDGE, 10)
	example:SetPoint("BOTTOMRIGHT", -EDGE, 10)
	example:SetJustifyH("LEFT")
	example:SetWordWrap(false)
	box.example = example

	local function ShowExample(text)
		if not text or text:match("^%s*$") then text = default end
		example:SetText(MUTED .. "Sends: |r" .. preview(ns.CleanChatText(text, maxBytes)))
	end
	local function Save(self)
		local text = self:GetText() or ""
		if ns.CleanChatText(text, maxBytes) ~= read() then
			write(text)
			Changed()
		end
	end
	box:SetScript("OnTextChanged", function(self) ShowExample(self:GetText()) end)
	box:SetScript("OnEnterPressed", box.ClearFocus) -- losing focus saves
	box:SetScript("OnEscapePressed", function(self)
		self:SetText(read())
		self:ClearFocus()
	end)
	-- The box then shows what was saved: the wording tidied, or the default for an empty one.
	box:SetScript("OnEditFocusLost", function(self)
		Save(self)
		self:SetText(read())
		self:SetCursorPosition(0)
	end)
	box.Sync = function(self)
		if self:HasFocus() then return end
		self:SetText(read())
		self:SetCursorPosition(0)
		ShowExample(read())
	end
	Hover(row, box)

	local reset = ns.UI.FlatButton(row, "Default", 64, 20)
	reset:SetPoint("LEFT", box, "RIGHT", 10, 0)
	reset:SetScript("OnClick", function()
		box:ClearFocus()
		write(default)
		Changed()
		box:Sync()
	end)
	ns.UI.Tip(reset, "Default", "Puts back the add-on's own wording.")
	box.reset = reset
	return box
end

-- The profession an example ad shows: one of this character's, as its name in brackets.
local function ExampleProfession()
	for _, profession in ipairs(ns.Recipes.KnownProfessions()) do
		if ns.Recipes.IsCraftingProfession(profession.id) and ns.Recipes.CharHasProfession(ns.CharKey(), profession.id) then
			return "[" .. profession.name .. "]"
		end
	end
	return "[Tailoring]"
end

---------------------------------------------------------------------------
-- The settings
---------------------------------------------------------------------------

-- What a page's settings are made with: view and controls (by name, for the tests) shared by all pages.
local function Maker(view, controls)
	local make = {}
	local function Keep(key, control)
		controls[key] = control
		table.insert(view.syncs, control)
		return control
	end
	make.Keep = Keep
	-- read and write default to the option of that name (ns.Option).
	function make.Switch(page, key, title, about, tip, read, write, prices)
		local row = Row(page, title, about, tip, SWITCH_WIDTH, SWITCH_HEIGHT)
		Keep(key, Switch(row, read or function() return ns.Option(key) end,
			write or function(on) ns.SetOption(key, on) end, prices))
		return row
	end
	function make.Field(page, key, title, about, tip, width, letters, numeric, save, shown)
		local row = Row(page, title, about, tip, width + 6, 20)
		Keep(key, Field(row, width, letters, numeric, save, shown))
		return row
	end
	function make.Choices(page, key, title, about, tip, list, columns, width, current, pick)
		local across, down = ChoiceSize(#list, columns, width)
		local row = Row(page, title, about, tip, across, down)
		Keep(key, Choices(row, list, columns, width, current, pick))
		return row
	end
	return make
end

local Pages = {} -- each fills one category's page

function Pages.General(page, make)
	Heading(page, "Windows and tooltips")
	make.Switch(page, "autoOpen", "Open with the profession window",
		"This window opens and closes together with your profession window.")
	make.Switch(page, "minimap", "Minimap button", "Left-click opens this window, right-click opens these options.", nil,
		ns.MinimapButton.Shown, ns.MinimapButton.SetShown)
	make.Switch(page, "nextStep", "Next step bar", "The small bar that shows what to do next while something is queued.",
		"Without it, the Queue tab is your list, also when farming.")
	make.Switch(page, "itemTooltips", "Item tooltips", "Adds craft cost, profit and restock goal to the game's item tooltips.",
		"For items you craft: what one costs, what a craft earns, its chance to sell and its restock goal. For materials "
			.. "your recipes use: the cheapest way to get them. Hold Shift for what one craft's materials cost.")
	make.Switch(page, "flashing", "Flashing animations", "Crafting effects and pulsing colours. Turn off if flashing bothers you.",
		"The crafting effects on the Craft Next bar (streak chip, flashes, sparks, floating profit) and the add-on's "
			.. "pulses. Off: the crafting effects aren't drawn, and pulses show as a steady colour.", nil, function(on)
			ns.SetOption("flashing", on)
			if ns.CraftFx then ns.CraftFx.Clear() end
			ns.UI.RefreshAll()
		end)

	Heading(page, "Planning")
	make.Switch(page, "bagSpace", "Plan around bag space", "Splits a queue that won't fit in your bags into runs that do.",
		"When the queue's materials won't fit in your bags, the Queue tab says what to put in the bank first and, if "
			.. "that isn't enough, splits the queue into runs that fit, crafts using up the most room first.", nil,
		function(on)
			ns.SetOption("bagSpace", on)
			ns.RequestPlan()
		end)
	make.Switch(page, "recipeLists", "Recipe shopping lists",
		"An Auctionator list per profession with the recipes you can learn right now.",
		"Off: the lists the add-on made are deleted and not made again.", nil, function(on)
			ns.SetOption("recipeLists", on)
			ns.Shopping.SyncRecipes()
		end)
	make.Field(page, "minSaving", "Min saving per sub-craft",
		"Only craft a material yourself when it saves more than this. Like 5s; empty = any saving.",
		"A material you can make yourself is only crafted when each craft saves "
			.. "more than this over buying it; otherwise it's bought. Type it like 5s or 1g 50s (a bare number is gold). "
			.. "Empty: any saving will do. To always buy one material, click the cross on its row under Sub-crafts on the "
			.. "Queue tab. Press Enter to save.", 96, 20, false, function(self)
			local text = self:GetText() or ""
			local value = text:match("^%s*$") and 0 or ns.Planner.ParseMoney(text)
			if value and value ~= ns.Queue.MinSaving() then
				ns.Queue.SetMinSaving(value)
				Changed(true)
				ns.UI.Refresh("restock")
			end
		end, function()
			return ns.Queue.MinSaving() > 0 and ns.Planner.MoneyText(ns.Queue.MinSaving()) or ""
		end)
end

-- The professions a character is known to have, "Enchanting, Tailoring", or nil.
local function ProfessionsText(entry)
	local names, seen = {}, {}
	for _, key in ipairs(entry.guids or {}) do
		for professionID in pairs(ns.RecipeBook.CharProfessions(key)) do
			local name = not seen[professionID] and ns.Recipes.ProfessionName(professionID)
			seen[professionID] = true
			if name then table.insert(names, name) end
		end
	end
	table.sort(names)
	return #names > 0 and table.concat(names, ", ") or nil
end

-- A switch per character: off leaves it out of everything.
function Pages.Characters(page, _, _, controls)
	Row(page, "Characters that count", "Turn one off and the add-on ignores it: its recipes, bags, bank, mail and "
		.. "auctions. It's never picked to craft, and its Enchanting isn't counted either.")
	page.rows = {}
	controls.characters = page.rows
	page.Fill = function(self)
		local entries = ns.Stock.Characters()
		for index, entry in ipairs(entries) do
			local row = self.rows[index]
			if not row then
				row = Row(self, "", "", nil, SWITCH_WIDTH, SWITCH_HEIGHT)
				row.switch = Switch(row, function() return not ns.Stock.IsLeftOut(row.entry) end,
					function(on) ns.Stock.SetLeftOut(row.entry, not on) end, true)
				self.rows[index] = row
			end
			row.entry = entry
			row.title:SetText(entry.label .. (entry.me and (MUTED .. "  you|r") or ""))
			local known = ProfessionsText(entry) or "No professions seen yet"
			row.about:SetText(entry.me and ns.Stock.IsLeftOut(entry)
				and known .. ". Still counts while you're playing it." or known)
			row.switch:Sync()
			row:Show()
		end
		for index = #entries + 1, #self.rows do self.rows[index]:Hide() end
	end
end

function Pages.Prices(page, make)
	Heading(page, "Auction house")
	make.Switch(page, "scanPopup", "Offer a scan when prices are old",
		"Asks at the auction house when your prices are more than a day old.",
		"The orange note in this window stays either way.")
	make.Switch(page, "depthCheck", "Read listings", "Looks up what buying your whole queue really costs, not just the cheapest listing.",
		"A price scan only knows each material's cheapest listing. At the auction house the add-on looks up every "
			.. "listing of what your queue would buy, so buying 50 counts at what 50 really cost, and a queued restock "
			.. "is cut where it stops paying. It waits for your own searches, and locks the screen for the few "
			.. "seconds it reads. Off: only the listings of items you open yourself are read, and all of them when you "
			.. "press Refresh at the auction house.", nil, function(on)
			ns.SetOption("depthCheck", on)
			if not on then ns.Depth.manual = nil end
			ns.Depth.CheckWanted()
		end)
	make.Switch(page, "neutralAH", "I sell on the neutral auction house",
		"Counts its 15% cut in every profit instead of the usual 5%.", nil,
		function() return ns.db.ui.neutralAH == true end, function(on) ns.db.ui.neutralAH = on or nil end, true)

	Heading(page, "Profit")
	make.Switch(page, "profitPercent", "Show profit as % of cost",
		"+45% means a craft earns 45% more than its materials cost. Hover a row for the gold.",
		"On the Profit and Restock tabs. Click the Profit heading to sort by it. What a restock queues and your Min "
			.. "profit still go by gold.",
		function() return ns.db.ui.profitPercent == true end, function(on)
			ns.db.ui.profitPercent = on or nil
			ns.UI.Refresh("profit")
			ns.UI.Refresh("restock")
		end)
	make.Switch(page, "normalPrice", "Ignore price spikes", "Counts an item at its usual price while it's listed far above it.",
		"The add-on notes each item's lowest price every day you scan. After 3 days, the middle of the last 14 days "
			.. "is its usual price. A crafted item listed above it counts at the usual price, so a short spike can't "
			.. "make you craft something that sells for less once the spike ends. A price that holds for 3 scan days, or "
			.. "that your own sales keep getting, becomes the usual price. Items at 130% or more say so on their row.",
		nil, nil, true)
	make.Switch(page, "priceCap", "Flag suspicious sale prices", "Marks a craft \"check price\" when it's listed far above its material cost.",
		"One odd listing (7s of materials posted for 20g) may never sell. A crafted item listed above the limit "
			.. "says check price, with ! before its profit. Profit still counts today's listing.", nil, nil, true)
	make.Field(page, "capMax", "Suspicious above (%)", "How many % of the material cost a sale price may be. Default 400.",
		"A sale price above this % of the material cost is suspicious. Press Enter to save.", 60, 5, true, function(self)
			local value = tonumber(self:GetText())
			if value and value ~= ns.Queue.PriceCapPercent() then
				ns.Queue.SetPriceCapPercent(value)
				Changed(true)
			end
		end, function() return tostring(ns.Queue.PriceCapPercent()) end)
		.needs = function() return ns.Option("priceCap") end
end

function Pages.Restock(page, make)
	make.Switch(page, "smartRestock", "Smart restock goals", "Goals rise when your items sell out and drop when they expire.",
		"Goals follow your auctions: a step up each day an item sells out, down when it expires, daggers in pairs, "
			.. "and never more than a quarter of your gold on one item. They keep adjusting as you sell. Without the gold for a full "
			.. "restock you get a partial one, the most profitable part. A goal you set yourself always stays. Off: "
			.. "every item uses the default goals.", nil, function(on)
			ns.SetOption("smartRestock", on)
			ns.Restock.ForgetSmart()
			ns.UI.Refresh("restock")
			ns.UI.Refresh("posting")
		end)
	-- The slider writes its percentage and a word on its right.
	local SLIDER, SLIDER_TEXT = 130, 140
	local row = Row(page, "Stock level", "How eagerly smart goals stock up. Lower is safer for your gold.", nil,
		SLIDER + SLIDER_TEXT, 16)
	local level = ns.UI.StockLevelSlider(row, SLIDER)
	level:SetPoint("RIGHT", -EDGE - SLIDER_TEXT, 0)
	make.Keep("smartLevel", level)
	make.Field(page, "keepGold", "Gold kept", "A restock never plans to spend this. Like 1g 50s.",
		"Gold a restock never plans to spend, on top of the deposits for posting. Type it as gold, silver and "
			.. "copper, like 1g 50s 20c; any part alone works (75s), and a bare number is gold. Buying materials "
			.. "usually costs more than the last scan said, because only the cheapest listing's price is known. "
			.. "This is what's left for that, and for posting again when auctions expire.", 96, 20, false, function(self)
			local value = ns.Planner.ParseMoney(self:GetText())
			if value and value ~= ns.Restock.KeepGold() then
				ns.Restock.SetKeepGold(value)
				ns.UI.Refresh("restock")
			end
		end, function() return ns.Planner.MoneyText(ns.Restock.KeepGold()) end)
	make.Field(page, "stationBatch", "Camp batch (x the goal)",
		"Crafts at a camp station are made in bigger batches, so one station pays off.",
		("Crafts that need a camp station (dyes and oils at a Fermenter, say) cost a station "
			.. "and a campfire kit however few you make. So the restock leaves them alone while you have their goal, and "
			.. "once you're under it, makes the goal times this many in one go. What isn't posted waits in your bags. "
			.. "Default %d; 1 = no batches. Press Enter to save."):format(ns.Restock.BATCH_DEFAULT), 40, 2, true, function(self)
			local value = tonumber(self:GetText())
			if value and value >= 1 and value ~= ns.Restock.StationBatch() then
				ns.Restock.SetStationBatch(value)
				ns.UI.Refresh("restock")
			end
		end, function() return tostring(ns.Restock.StationBatch()) end)
end

Pages["Bank alt"] = function(page, make)
	local function On() return ns.db.ui.bankAltMode == true end
	make.Switch(page, "bankAltMode", "Bank alt mode", "One character sells everything. Your others craft and mail it what they make.",
		"At a mailbox press Send crafts (or turn off Mail on a click to have it sent by itself), "
			.. "whole stacks, 12 to a mail, and crafts in their bank come out on the bank step. What "
			.. "the queue still needs and tools stay; materials a crafter uses itself are only sent as far as the auction "
			.. "house lacks them. Crafters' Restocking tab stops suggesting posts; the bank alt's posts it all. Postage, "
			.. ("%dc per stack, comes off the profit. The bank alt's materials and gold stay out of the crafters' shopping: "
			.. "send gold over yourself."):format(ns.Planner.POSTAGE), On, function(on)
			ns.db.ui.bankAltMode = on or nil
			if on then ns.db.ui.noAutoMail = nil end -- sending by itself gets another try
		end, true)
	make.Field(page, "bankAltName", "Bank alt's name", "Its full name, as you'd write it on a mail: both names, like Snic Bank.",
		"The first name alone is every one of your characters. Press Enter to save.", 150, 48, false, function(self)
			local text = (self:GetText() or ""):match("^%s*(.-)%s*$")
			if text ~= (ns.db.ui.bankAltName or "") then
				ns.db.ui.bankAltName = text ~= "" and text or nil
				Changed(true)
			end
		end, function() return ns.db.ui.bankAltName or "" end)
		.needs = On
	make.Switch(page, "mailOnClick", "Mail on a click", "Nothing is mailed until you press Send crafts.",
		"Send crafts is under the mailbox and on the Next step bar. Off: open a mailbox and your crafts are mailed by "
			.. "themselves.", function() return ns.db.ui.mailOnClick ~= false end,
		function(on) ns.db.ui.mailOnClick = not on and false or nil end)
		.needs = On
end

Pages["Craft alert"] = function(page, make, view)
	local Alert = ns.Alert
	make.Switch(page, "craftAlert", "Play a sound before crafting stops",
		"So you can be in another window and come back in time to press Craft Next.",
		"While the game crafts a batch and you have more crafts queued after it, the sound plays a few seconds before "
			.. "the batch ends. Nothing plays when the queue is done.", Alert.Enabled, Alert.SetEnabled)
	make.Choices(page, "alertSound", "Sound", "Click one to hear it.", nil, Alert.SOUNDS, 3, 92,
		function() return Alert.Sound().key end, function(key)
			Alert.SetSound(key)
			Alert.Play()
		end).needs = Alert.Enabled
	local channel = make.Choices(page, "alertChannel", "Volume channel", "", nil, Alert.CHANNELS, 3, 92,
		function() return Alert.Channel().key end, function(key)
			Alert.SetChannel(key)
			Alert.Play()
		end)
	channel.needs = Alert.Enabled
	-- Why the alert can't be heard, in place of the explanation.
	table.insert(view.syncs, { Sync = function()
		local warning = Alert.MutedReason()
		channel.about:SetText(warning and ("|cffff9933" .. warning .. "|r")
			or "Which of the game's volume sliders it follows. Click one to hear it.")
	end })
	make.Field(page, "alertLead", "Seconds of warning", ("How long before crafting stops it plays, 1 to %d. Default %d.")
		:format(Alert.LEAD_MAX, Alert.LEAD_DEFAULT), nil, 40, 2, true, function(self)
			local value = tonumber(self:GetText())
			if value then Alert.SetLead(value) end
		end, function() return tostring(Alert.Lead()) end).needs = Alert.Enabled
	make.Switch(page, "alertBackground", "Game sound in the background",
		"Needed to hear the alert while you're in another window.",
		"The game's own Sound in Background setting (System > Sound). Off, the game is silent while you're "
			.. "alt-tabbed, and so is the alert.", Alert.BackgroundSound, Alert.SetBackgroundSound)
		.needs = Alert.Enabled
end

Pages["Chat messages"] = function(page, make)
	for _, kind in ipairs(ns.CHAT_KINDS) do make.Switch(page, kind.key, kind.label, kind.tip) end
end

function Pages.Advertising(page, make, _, controls)
	Heading(page, "Advertising")
	make.Switch(page, "adEnabled", "Advertise my professions", "The Ad box beside the chat and the Advertise button on the Profit tab.")
	local places = ns.Advertise.Destinations()
	make.Choices(page, "postTo", "Post to", "Where an ad goes.", nil, places, 4, 60, function()
		local current = ns.Advertise.DestinationLabel()
		for _, place in ipairs(places) do
			if place.label == current then return place.key end
		end
	end, ns.Advertise.SetDestination).needs = ns.Advertise.Enabled
	controls.destinations = controls.postTo.buttons
	local ad = Row(page, "Ad message", "{profession} becomes your profession link. Press Enter to save.", nil, 0, 0, MESSAGE_ROOM)
	ad.needs = ns.Advertise.Enabled
	make.Keep("adText", MessageBox(ad, ns.Advertise.TEXT_MAX, ns.Advertise.Text, ns.Advertise.SetText,
		ns.Advertise.DEFAULT_TEXT, function(text) return ns.Fill(text, { profession = ExampleProfession() }) end))

	Heading(page, "Quotes")
	make.Field(page, "margin", "Quote margin (%)", ("Added to the material cost when you press Quote on the Queue tab. 0 to %d.")
		:format(ns.Queue.QUOTE_MARGIN_MAX), nil, 60, 4, true, function(self)
			local value = tonumber(self:GetText())
			if value and value ~= ns.Queue.QuoteMargin() then
				ns.Queue.SetQuoteMargin(value)
				Changed()
			end
		end, function() return tostring(ns.Queue.QuoteMargin()) end)
	local quote = Row(page, "Quote message", "{item} is the item's link, {count} how many, {price} the price for all of them.",
		nil, 0, 0, MESSAGE_ROOM)
	make.Keep("quoteText", MessageBox(quote, ns.Queue.QUOTE_TEXT_MAX, ns.Queue.QuoteTemplate,
		ns.Queue.SetQuoteTemplate, ns.Queue.DEFAULT_QUOTE_TEXT, function(text)
			return ns.Fill(text, { item = "[Healing Potion]", count = 20, price = ns.Money(52000) })
		end))
end

local PAGE_ORDER = { "General", "Characters", "Prices", "Restock", "Bank alt", "Craft alert", "Chat messages", "Advertising" }

-- Builds the options on `parent`, starting `top` below its top edge. Returns the function that shows the saved values.
-- Options.Controls(parent) and Options.View(parent) hand the controls and the pages to the tests and /cff diag.
function Options.Build(parent, top)
	local view, controls = NewView(parent, top), {}
	view.top = top
	local make = Maker(view, controls)
	for _, title in ipairs(PAGE_ORDER) do Pages[title](view:Page(title), make, view, controls) end
	view:Select(view.pages[1])
	local function Update() view:Sync() end
	table.insert(built, { parent = parent, update = Update, controls = controls, view = view })
	return Update
end

local function Find(parent, what)
	for _, entry in ipairs(built) do
		if entry.parent == parent then return entry[what] end
	end
end
function Options.Controls(parent) return Find(parent, "controls") end
function Options.View(parent) return Find(parent, "view") end

---------------------------------------------------------------------------
-- The game's Options > AddOns list
---------------------------------------------------------------------------

-- The same controls on a page of the game's own options. Built the first time the page is opened.
local function Register()
	if Options.panel then return end
	local register = type(Settings) == "table" and Settings.RegisterCanvasLayoutCategory
	if not register and not InterfaceOptions_AddCategory then return end

	local panel = CreateFrame("Frame")
	panel.name = TITLE
	panel:Hide()
	-- The game calls these on its own buttons; every change here is saved as it's made.
	panel.OnCommit, panel.OnDefault, panel.OnRefresh = function() end, function() end, function() end
	local update
	panel:SetScript("OnShow", function(self)
		if not update then
			local title = self:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
			title:SetPoint("TOPLEFT", LEFT, -14)
			title:SetText(TITLE)
			local open = ns.UI.FlatButton(self, "Open the window", 130, 22, true)
			open:SetPoint("TOPRIGHT", -LEFT, -10)
			open:SetScript("OnClick", Options.Open)
			update = Options.Build(self, 40)
		end
		update()
	end)
	Options.panel = panel

	-- If this client's options list works differently, the tab and the minimap button still open the options.
	pcall(function()
		if register then
			local category = register(panel, TITLE)
			Settings.RegisterAddOnCategory(category)
			Options.category = category
		else
			InterfaceOptions_AddCategory(panel)
		end
	end)
end

ns.On("PLAYER_LOGIN", function() ns.WhenDataReady(Register) end)
