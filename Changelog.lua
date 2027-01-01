-- Crafting and Farming Forever :: Changelog
-- Generated from CHANGELOG.md by tools/gen_changelog.lua. Don't edit by hand: edit CHANGELOG.md and regenerate.

local _, ns = ...

ns.CHANGELOG = {
	{ version = "1.64.0", lines = {
		"- Recipes: recipes that need a specialisation, such as Devilsaur Gauntlets (Tribal Leatherworking), now show where to get them and their auction house price. About 100 of them were missing, in leatherworking, blacksmithing and engineering.",
		"- Restock: the minimum profit can also be a % of the cost. Type 100 in the new % box beside Min profit and only crafts that earn at least what their materials cost are restocked. Leave it empty to go by silver alone.",
	} },
	{ version = "1.63.2", lines = {
		"- Craft Next bar: a craft streak ends when you take a break instead of carrying on, and its counter stays up as long with two windows open as with one.",
		"- Raids and cities: the add-on no longer listens to other players' buffs and casts, only your own, so it does less work in a crowd.",
		"- Sales: the tab opens and updates about three times faster when you have sold many different items.",
		"- Queue: working out the plan checks the gear you're wearing once instead of once per material, so it's quicker, most of all at the bank.",
		"- Recipe shopping lists: gaining a skill point no longer causes a small hitch when you have many characters.",
		"- Crates: a favor goal in the thousands no longer freezes the game for a moment each time you type or your bags change.",
		"- Texts: one of something now reads as one, such as \"1 more minute\" for a camp station and \"Queued 1 crate\".",
	} },
	{ version = "1.63.1", lines = {
		"- Queue: gear you're wearing is never counted or used as a material. A craft that needs the same item asks for another one first.",
	} },
	{ version = "1.63.0", lines = {
		"- Profit: with Enchanting on one of your characters, a craft's tooltip shows about what disenchanting it is worth and the profit from that. Bind-on-pickup crafts too, when the character that makes them has Enchanting.",
		"- Options: new layout. Categories on the left, one setting per row with a short explanation, and no more pop-up menus.",
		"- Options: each of your characters has its own switch, with its professions beside it, to leave it out of everything.",
		"- Recipes and Farm It: sources updated from AllTheThings 5.5.12, with four new recipes and more places to find some herbs and materials.",
	} },
	{ version = "1.62.4", lines = {
		"- Writs: a zone with nothing left to buy no longer says you handed its writs in today. Each character can hand one in once.",
	} },
	{ version = "1.62.3", lines = {
		"- Queue: no longer asks you to mail materials to another character for crafts that were cleared or that this character makes itself.",
	} },
	{ version = "1.62.2", lines = {
		"- Vendor materials: your Bartering discount now counts right after you log in, even when a character without it visited the vendor last.",
	} },
	{ version = "1.62.1", lines = {
		"- Recipes: profit for recipes you haven't learned follows Blizzard's material changes, such as the cheaper flasks. It used to keep the old amounts.",
	} },
	{ version = "1.62.0", lines = {
		"- Queue: the cross on a sub-craft's row makes the add-on always buy that material instead of crafting it. Undo it under Always bought at the end of the list.",
		"- Options: Min saving sets how much each sub-craft must save over buying. Sub-crafts that save less are bought instead. Empty by default, so nothing changes until you set it.",
	} },
	{ version = "1.61.3", lines = {
		"- Writs: tooltips no longer say a writ can be handed in once a day. Each character can hand one in once.",
		"- Recipes: searching the list is faster, most of all with many characters.",
		"- Craft Next bar: the streak and session profit above it take less work to draw while you craft.",
		"- Sales: reading your auction mails takes less work each time the mailbox changes.",
	} },
	{ version = "1.61.2", lines = {
		"- Code cleanup (Farm It): the tooltip on a gathering row, which lists every node, creature and zone a material comes from (the row itself only has room for a few).",
		"- Code cleanup (Sales): the part that tells auction mails in your mailbox apart, so two identical sales count as two and a mail you leave there is only counted once.",
		"- Code cleanup (Restocking): the notes under the posting form, such as a vendor paying more than the auction house, or your queue needing some of what you're about to post.",
	} },
	{ version = "1.61.1", lines = {
		"- Updated recipe and material sources (AllTheThings 5.5.10): 29 more recipes in the Recipes list, such as patterns from Dire Maul and new Forever drops and quest rewards, and Farm It now lists every zone where Black Lotus can turn up.",
		"- Code cleanup (Professions): the part that notes your skill level and each recipe's colour (orange, yellow, green, grey) when you open a profession window, which the levelling list uses.",
	} },
	{ version = "1.61.0", lines = {
		"- New option, Profit as % of cost: the Profit and Restock tabs can show what a craft earns as a % of its material cost (+45%) instead of gold. Click the Profit heading to sort by it; hover a row for the gold. Thanks reinhardtmain for the idea.",
	} },
	{ version = "1.60.3", lines = {
		"- Fix: Restock could get stuck at 1 craft of a recipe, saying it \"has a cooldown\" when it doesn't (seen on elixirs, oils and dyes). Only recipes that really have one, like transmutes and Mooncloth, are held to one craft now. Thanks DerangedCookie for the report.",
		"- Fix: the Bartering and Master Chef legacy talents now count when your game isn't in English.",
		"- Fix: materials that need a camp station, like Shadow Oil at a Fermenter, are now only crafted when that saves more than the station and the campfire kit cost. While your stations are on cooldown, or when your queue already uses another station, the add-on buys the material instead.",
	} },
	{ version = "1.60.2", lines = {
		"- Happy holidays, everyone! A big thank you for all your support this year. My child is due at the end of January, so this winter I'm curling up with GTA 6 while I still have the chance, and updates will come a little slower for a while. Please keep leaving any problems or ideas in the comments on CurseForge, I read every one. Merry Christmas and a Happy New Year!",
	} },
	{ version = "1.60.1", lines = {
		"- No more error messages when opening the add-on's windows with the gamepad UI turned on (thanks Nitad).",
	} },
	{ version = "1.60.0", lines = {
		"- Materials, camp stations and crates you already hold now count at their auction house price when the add-on decides whether to craft something or buy it, since you could sell them instead. Before, they counted as free, so it could plan sub-crafts (leather, bars) that cost more than buying the finished item.",
	} },
	{ version = "1.59.6", lines = {
		"- Code cleanup (Queue tab): the \"Buying your materials\" help now only pops up over the auction house shopping hints, not over other hint lines such as the camp station or mailbox notes.",
	} },
	{ version = "1.59.5", lines = {
		"- Code cleanup (Sales tooltips): the tooltip on money still on its way in the Sales tab (when it sold, when the mail arrives, whose mailbox, and whether the amount is only an estimate) now has its own piece of code and a test.",
		"- Code cleanup (Sub-craft tooltips): the tooltip of a material the queue crafts itself (how many the queue needs, who makes them, and the total when you also queued it by hand) now has its own piece of code and a test.",
		"- Code cleanup (Smart goals): how much a day of expired auctions lowers a smart restock goal (more when the item makes little profit, less when it makes a lot) is now worked out in one place instead of two.",
		"- Code cleanup (Sales tooltips): sales records without an item link (older ones) get their tooltip title from one shared place, for both the sales list and money still on its way.",
		"- Code cleanup (Queue plan): taking materials you already hold, first from your bags, then the mailbox, then the bank, now uses one small shared step for all three.",
		"- Code cleanup (Writ and crate tooltips): the tooltip of a writ or crate you queued from the Writs or Crates tab (where it came from and when it leaves the queue) now has its own piece of code and a test.",
		"- Code cleanup (Known recipes): finding every recipe your characters know (leaving out any character you unticked) is done in one place, for both the profit list and the profession lists.",
		"- Code cleanup (Bank and mail buttons): the check that stops the bank, send-mail and take-out buttons while you're in combat or holding an item on the cursor is now shared by all three.",
		"- Farm It and recipe source data updated from AllTheThings 5.5.5 (more places to gather some gems, like Heavy Thorium Veins).",
		"- Fix: a main profession you dropped for another (like Mining for Engineering) no longer stays in your lists. Log in on that character once and its recipes are forgotten for it; chat tells you. Thanks to user_j5kf57respyut9ti for reporting it.",
	} },
	{ version = "1.59.4", lines = {
		"- Code cleanup (Restocking tooltips): the tooltip on a Restocking tab item (profit for each one sold, at the live AH price or the last scan, plus its sales record) now has its own piece of code and a test.",
		"- Fix: the Master Chef legacy talent no longer counts an extra Campfire Kit. The game lists the kits as cooking, but the talent never makes one more of them, so their profit was shown too high. Thanks to user_8dslrb2s8ijnz1uh for testing it.",
	} },
	{ version = "1.59.3", lines = {
		"- Code cleanup (Profit tooltips): the selling part of a Profit row's tooltip (sale price, usual price, price spike warnings, postage and profit) now has its own piece of code and a test.",
		"- Code cleanup (Restock cooldowns): the rule that a recipe with a cooldown (like a daily transmute) is restocked one craft at a time, and not at all while it's cooling down, now sits in its own small piece.",
		"- Code cleanup (Recipe scan): the check that waits when the profession window still shows the previous profession's recipes (so switching from Tailoring to Blacksmithing never forgets your smelting recipes) is in its own piece, and its test now really catches it.",
		"- Code cleanup (Smart goals): picking which days of sales and expiries a smart restock goal learns from (the last few weeks, recent days counted apart) is moved into its own piece.",
		"- Code cleanup (Material tooltips): the tooltip of a material in the Queue tab and Next step bar (camp station and tool notes, the most to pay, and which crafts it goes into) now has its own piece of code and a test.",
		"- Code cleanup (Restock stations): counting how much of a camp station's time your queued crafts already take is in its own piece, with a new test that crafts the restock is about to cut don't count.",
		"- Code cleanup (Tooltips): the \"Post up to\" box and the Next step bar's bank button now use the add-on's shared tooltip code, like the other simple buttons.",
		"- Code cleanup (Crates): the line at the bottom of the Crates tab in receipt mode (which crate and Forged Delivery Receipt to buy, and what 15 favor costs) is built in its own tested piece.",
	} },
	{ version = "1.59.2", lines = {
		"- Code cleanup (Restock stations): the part that decides which camp station a restock uses, and how many crafts fit while it stands, is split into smaller pieces. Works the same as before.",
		"- Code cleanup (Recipe scan): how the add-on adds newly learned recipes and forgets unlearned ones when you open a profession is moved into its own piece. Works the same as before.",
		"- Code cleanup (Saved data): the start-up step that fills in missing settings with their defaults and clears out old price and listing records is now a short list instead of thirty lines of checks. Your settings and data stay exactly as they are.",
		"- Code cleanup (Camp steps): the list of crafts shown in a Queue camp step (like \"Stew x5, Bread x1\") is now built in one small, tested place. Looks the same as before.",
		"- Code cleanup (Smart goals): the check that lowers a smart restock goal when you can't afford it is moved into its own piece. Same goals as before.",
		"- Code cleanup (Queue tooltips): the tooltip of a queued craft (who crafts it, bag runs, price changes and warnings) now has its own piece of code and a test. Shows the same as before.",
		"- Code cleanup (Craft tooltips): the top of a craft's tooltip (the item, who crafts it and its skill colour) is shared by the Queue and Next step rows instead of written twice.",
		"- Code cleanup (Restock recipes): picking which recipe a restock uses for an item (the most profitable one that isn't on cooldown) is moved into its own piece. Same choices as before.",
		"- Code cleanup (Restock gold note): the Restock tab's \"Not enough gold for a full restock\" message is built in its own tested piece. Reads the same as before.",
	} },
	{ version = "1.59.1", lines = {
		"- Refactoring and code optimization (Headings, Pricing, Tooltips, SavedData, Colours).",
	} },
	{ version = "1.59.0", lines = {
		"- /cff diag now opens a window with the diagnostics ready to copy: press Ctrl+C and paste them into your bug report. It also tells much more now (your other add-ons, the queue entry by entry, bags, mail, restock settings and more), so most bugs can be looked into without asking you again.",
		"- Writs: the reputation each writ gives is updated to the December 8 hotfix (175 Journeyman, 225 Expert, 300 Artisan), so gold per reputation is right again.",
		"- Writs: writs are one-time now, so the ones this character has handed in are hidden from the Writs tab (the footer says how many).",
	} },
	{ version = "1.58.0", lines = {
		"- Price warning while you shop: when a material you click in the shopping list got so dear that a queued craft would lose money (or a restock craft falls under your minimum profit), you hear a warning sound, a red note names the craft and its Queue row flashes red. Buying up the cheap listings yourself doesn't set it off.",
		"- A restock is no longer cut short after you've started buying its materials at the auction house (a later search or scan could cut it and leave what you'd bought unused).",
	} },
	{ version = "1.57.0", lines = {
		"- Sale messages now include the auction deposit you get back, so they match what reaches your mailbox.",
		"- Sales profit no longer counts the returned auction deposit as money earned.",
		"- Gear and bags can now be priced to the copper on the Restocking tab, as Forever's auction house allows it.",
	} },
	{ version = "1.56.0", lines = {
		"- Restock: items under your minimum profit and skipped items (goal 0) are now in their own folded sections at the end of the list, where you can still change their goal and Post numbers.",
		"- Restock: the Queue restock button shows about how long the crafts take, and a new size button beside it queues 25%, 50% or 75% of the restock without changing your goals.",
		"- Item tooltips: items you craft show what one costs to make, what a craft earns, their chance to sell and their restock goal, and materials show their cheapest price. Hold Shift for what one craft's materials cost. Turn it off with Item tooltips on the Options tab.",
		"- Refactoring and code optimization (Restock, Tooltips, RestockTab).",
	} },
	{ version = "1.55.1", lines = {
		"- A craft you queued to sell that's also a material for another queued craft (like Shadow Oil for potions) no longer counts down twice per craft, so the progress bar no longer runs out halfway and the full amount gets made.",
	} },
	{ version = "1.55.0", lines = {
		"- The \"I sell on the neutral auction house\" and \"Recipe shopping lists\" ticks in Options show your choice again after a reload (it was always kept, only the tick looked empty).",
		"- Farm It knows more places to gather from (updated from AllTheThings 5.5.1), including Forever's own herb and ore nodes; the list names the two most common ones and the tooltip shows them all.",
		"- Refactoring and code optimization (Tooltips, Mail, Options).",
	} },
	{ version = "1.54.0", lines = {
		"- Restock no longer counts the bags you keep in your bank's bag slots as items you have (visit the bank once for it to see them).",
		"- Restock tab: a new Post box on each row sets how many of an item the Restocking tab keeps on the auction house at once. Craft a big batch to your goal and post it bit by bit. Empty means the whole goal, as before.",
		"- Restocking tab: Quantity now comes above the price, as in the auction house and Auctionator.",
		"- Options: new \"I sell on the neutral auction house\" tick. Ticked, every profit counts the neutral auction house's 15% cut instead of 5%.",
	} },
	{ version = "1.53.1", lines = {
		"- /cff diag now shows whether every main add-on file loaded.",
	} },
	{ version = "1.53.0", lines = {
		"- When your queue doesn't fit in your bags, everything is still bought in one go, but now it waits in your mailbox and each crafting run takes out only what it needs. At any mailbox, the new Take out button on the Next step bar takes out exactly this run's materials, so you reach the crafting station with room to craft. If you take everything out anyway, the bank step puts away only what this run doesn't need.",
		"- Bank alt mode: when your bags need room, crafts headed for your bank alt are mailed to it, no longer put in the bank first.",
		"- Purchases are no longer forgotten when more than 50 mails are waiting in your mailbox.",
		"- Queue tab: the Materials, Profit and Crafts headings line up with their columns again.",
		"- Craft Next now sorts your bags before a batch whose crafts won't fit, not only when the bags are completely full, and while you craft it sorts them again by itself when you're down to the last free slot, so a batch no longer stops with full bags while the reagent bag has room. Clicking Craft Next while crafting sorts too.",
	} },
	{ version = "1.52.0", lines = {
		"- Bank alt mode: crafts that need a camp station (like Shadow Oil) are mailed to the bank alt in full, even when the crafter also uses them as a material. Before, most of the batch stayed in the crafter's bags (thanks felo7474).",
		"- Restocking tab: items with the most profit each come first (after the ones to post), and the price looked up when you pick an item stays on its row after you pick another one (thanks felo7474).",
		"- Number and gold boxes (Options, Restock, cutoffs) show the saved value again when you click away from them after typing something that isn't accepted, like an empty box.",
		"- Refactoring and code optimization (Tooltips, Options, Sorting, EditBoxes, Items, AuctionSearch, BagMoves, WritsTab, CratesTab).",
	} },
	{ version = "1.51.0", lines = {
		"- The Restock tab no longer freezes the game for several seconds when your recipes use crafted materials (thanks aigog).",
		"- When your bags are full but the reagent bag has room, Craft Next turns into Sort Bags: one click moves your crafting materials into the reagent bag so you can keep crafting (thanks felo7474).",
		"- Less work in the background: the Farm It plan is only worked out while Farm It is on, and an item the game can't name no longer keeps the add-on recalculating (thanks aigog).",
	} },
	{ version = "1.50.0", lines = {
		"- The Keep box now opens on the auction house Restocking tab even while the main window is closed (thanks d1ssolved).",
		"- Hovering a material in the queue now lights up the crafts it goes into, and its tooltip lists them (thanks felo7474).",
		"- When your bags can't hold the whole queue but can hold its materials, everything is bought in one trip to the auction house and vendor. When your bags fill up, a Make room step asks you to mail your crafts to your bank alt, or bank or post them, and you craft on. Camp crafts are made last, with room for all of them before you head out (thanks felo7474).",
	} },
	{ version = "1.49.0", lines = {
		"- Bank alt mode: the bank alt no longer asks your crafter to mail it the materials for queued writs and crates; it posts, it doesn't craft. Old requests like that are ignored. Thanks to felo7474 for the report.",
		"- New Options tick box \"Flashing animations\": untick it and the crafting effects (streak chip, flashes, sparks, floating profit) are gone, and the add-on's other pulses show as a steady colour. Thanks to NicoSlothEmoji for asking.",
		"- Restocking: Post no longer stops working until /reload after you cancel the game's \"confirm this post\" box, and when a post can't go through it now says why in chat. Thanks to felo747474 for the report.",
		"- Restock tab: the Queue restock button shows the total profit of the crafts it would add. Thanks to felo747474 for the idea.",
	} },
	{ version = "1.48.1", lines = {
		"- Restock no longer counts items you're wearing (or the bags in your bag slots) as stock.",
	} },
	{ version = "1.48.0", lines = {
		"- On an alt your crafter needs materials from, the list now has a \"Mail to\" step with exactly what the crafter asked for, and the mailbox button sends it with one click (things in the alt's bank come out on the bank step first).",
		"- Restock tab: click Item, Sells or Profit to sort by that column (again to reverse, a third time for the usual order).",
		"- Writs and Crates tabs: type a Max per rep / Max per Favor to hide the writs and crates that cost more (the ones you hold or have queued stay).",
	} },
	{ version = "1.47.2", lines = {
		"- Craft Next leaves a druid form also when the game doesn't report it as a form (it now checks the form's buff and cancels it by name). /cff diag shows what the game says about your form.",
	} },
	{ version = "1.47.1", lines = {
		"- Craft Next leaves a druid form also when you shifted with the mouse already on the bar, and crafts once the form is gone.",
	} },
	{ version = "1.47.0", lines = {
		"- Flint and Tinder counts as a tool, so a campfire takes it from your bank or mail (thanks Piranes).",
		"- Keep works without bank alt mode: set how many of an item this character keeps on its queue row or on the new Keep button on Restocking rows, and those are never offered for posting or counted toward the restock goal. Thanks to Piranes for the idea.",
	} },
	{ version = "1.46.4", lines = {
		"- Craft Next in a druid form or on a mount now crafts once you've left the form or dismounted, instead of only leaving it.",
	} },
	{ version = "1.46.3", lines = {
		"- Refactoring and code optimization (Lock, Alert).",
	} },
	{ version = "1.46.2", lines = {
		"- Enchanting: a higher rod in your bags counts for recipes asking for a lower one, so you're no longer told to fetch a Copper or Silver Rod.",
		"- With \"Read listings at the auction house\" off, Refresh at the auction house still reads them, so they're only read when you click.",
		"- The vendor's Buy for your queue button is above the vendor window now, so other add-ons' vendor tabs no longer cover it.",
	} },
	{ version = "1.46.1", lines = {
		"- Craft Next takes you out of a druid form and off your mount before it crafts.",
	} },
	{ version = "1.46.0", lines = {
		"- Crates tab: new \"Forged receipts\" box shows only the 5 cheapest crates to buy for Forged Delivery Receipts (any empty crate plus a receipt gives 50 reputation), with what each reputation point costs.",
	} },
	{ version = "1.45.0", lines = {
		"- Bank alt mode: Keep is also on the rows of the Mail your crafts and Take your crafts out of the bank steps, so you can keep anything headed for the bank alt, even what that character can't craft. Have 20 and keep 10, and the step asks you to send only 10; the row says keeping 10. Thanks to rhoot for the idea.",
	} },
	{ version = "1.44.1", lines = {
		"- Materials on an alt are only asked for when they're worth the postage: when buying the same amount costs less than mailing it over (one Linen Cloth, say), it's bought instead.",
		"- Camp stations are found on every client language: on the Russian client, flasks weren't put under the Alchemy Laboratory. Station names show in your client's own words.",
		"- Item sources updated to AllTheThings 5.4.20.",
	} },
	{ version = "1.44.0", lines = {
		"- Bank alt mode: mail on a click. Opening a mailbox no longer mails your crafts to the bank alt by themselves: nothing goes until you press Send crafts under the mailbox or on the Next step bar. To have them sent by themselves as before, untick the new Mail on a click box beside the bank alt's name in Options. Thanks to felo7474 for the idea.",
		"- Bank alt mode: keep some for yourself. Press Keep on one of your queue rows and type how many this character keeps: those are never mailed to the bank alt, taken out of the bank for it or posted. A Kept for yourself list at the end of the Queue tab shows what each character keeps, to change it or stop. Thanks to felo7474 for the idea.",
		"- Refactoring and code optimization (Sorting, Tabs, CraftFx, Professions, Lock).",
	} },
	{ version = "1.43.0", lines = {
		"- Cooking profit counts the Master Chef legacy talent: 10% chance per rank of an extra item, so up to 1.5 made per craft at 5/5.",
	} },
	{ version = "1.42.0", lines = {
		"- Writs and Crates tabs: a − button beside + takes queued writs and crates off the queue again (on a zone heading, all of that zone's queued writs), no trip to the Queue tab needed.",
		"- Skill up: the chance of a skill point counts the Working Overtime legacy talent (4% per rank).",
		"- Vendor prices the add-on knows before your first merchant visit take off your Bartering legacy talent (5% per rank); prices learned at merchants already have it.",
	} },
	{ version = "1.41.1", lines = {
		"- Restocking: a row's profit each uses the live lowest price once the auction house answers, so it matches the panel, and the panel shows the profit for the whole amount and per item.",
	} },
	{ version = "1.41.0", lines = {
		"- Queued writs are no longer a step: they sit at the end of the Queue tab under \"Writs: hand in when you're there\", the Next step bar leaves them out and hides once only writs you hold are left. They still come off the queue when you hand them in.",
		"- Writs tab: sorted by Zone, each zone gets a row with the combined cost, reputation and gold per reputation of its writs (cheapest zone first), and its + queues them all.",
		"- Crates tab: type the Merchant's Favor you need and it shows the cheapest mix of crates for it (crates you hold first, counted down the auction house listings of the crates and their materials); Queue it puts them on your queue, and at the auction house the mix is picked again once the listings are read.",
		"- Refactoring and code optimization (Items, Queue, Stock, Planner, Crates, Core, Posting).",
	} },
	{ version = "1.40.0", lines = {
		"- When your bags can't hold the whole queue, the Craft Next bar and the queue now show the time of this run and of all runs, not just the first run.",
		"- Refactoring and code optimization (UI).",
	} },
	{ version = "1.39.0", lines = {
		"- While the add-on checks the auction house, the list scrolls to the material being read, and its row counts through the listings up to the amount you buy (\"Counting 87 of 192\"), then pulses green or red for cheaper or dearer than usual.",
		"- Craft Next bar comes alive while crafting: each craft flashes and floats up with its profit, a streak and session earnings counter sits above the bar, and a finished batch ends with a burst and a banner.",
		"- Profit counts a crafted item's usual price instead of today's listing only when it's listed at 400% of usual or more (it was any price above usual, so slightly dearer items like Tin Bars showed a loss). Spikes of 130% or more are still marked.",
		"- Refactoring and code optimization (Minimap, Depth, Lock, CraftFx, UI).",
	} },
	{ version = "1.38.0", lines = {
		"- Restocking tab: after posting, it moves on to the item below instead of going back to one you skipped with Next item.",
		"- Restocking tab: every row shows the profit for one item at the last scanned AH price.",
		"- Restock tab: an X on each row skips the item until you /reload or log out, keeping its goal; click it again to restock it.",
		"- Restock tab: a Profit column shows what one craft of each item earns.",
	} },
	{ version = "1.37.5", lines = {
		"- Refactoring and code optimization (Options, Sorting, WritsTab, CratesTab, Bank).",
	} },
	{ version = "1.37.4", lines = {
		"- Rows marked \"check price\" now show their profit at the current auction house price instead of a lowered one. The \"!\" stays so you know to check the listing. The second \"count it as %\" box in Options is gone.",
	} },
	{ version = "1.37.3", lines = {
		"- Recipes: click a recipe for its Wowhead link, ready to copy with Ctrl+C. It goes to the page of the item that teaches it, or the recipe itself when no item does.",
		"- Recipes: a tip at the top of the list and a line in each recipe's tooltip say that a click gives its Wowhead link.",
		"- Usual prices now come from the last 7 days instead of 14, so they keep up with a fast-moving market.",
		"- Profit tooltips show \"Profit at today's price\" when a craft is counted at its usual price, so you always see what today's listing would make.",
	} },
	{ version = "1.37.2", lines = {
		"- Price spikes: a price that has held for your last 3 scan days, or that your own sales keep getting (3 or more sold in 7 days), now counts as the new usual price instead of a spike. Crafts that really sell at today's price no longer show a loss.",
	} },
	{ version = "1.37.1", lines = {
		"- Items made from Mooncloth or transmutes (Mooncloth Bag and others) now count those materials at their auction house price, so their profit is real and no longer gets cut by the price cap.",
		"- Refactoring and code optimization.",
		"- Farm It and recipe source data updated from AllTheThings 5.4.19.",
	} },
	{ version = "1.37.0", lines = {
		"- Writs and Crates tabs light up when you have some. While you carry writs or crates (bags or bank), their tab turns gold with a pulsing glow and shows how many you have; hover it to see which ones. Inside the tab, the ones you hold are tinted gold, say \"You have 1\" and are listed first, even when your filters would hide them. Thanks to Soricelu for the idea.",
	} },
	{ version = "1.36.0", lines = {
		"- New Craft alert (Options tab, off by default): a sound a few seconds before the game stops crafting a batch while you still have crafts queued, so you can be alt-tabbed and come back in time to press Craft Next. Pick from six game sounds and the channel it plays on (Master, Effects, Music, Ambience or Dialog), and how many seconds early it warns (default 3). The menu also has the game's Sound in Background switch, without which nothing is heard while alt-tabbed",
	} },
	{ version = "1.35.3", lines = {
		"- Recipes with a cooldown, such as Mooncloth and transmutes, are no longer marked \"check price\": their profit now counts what they really sell for.",
	} },
	{ version = "1.35.2", lines = {
		"- Fix: flasks didn't count the Alchemy Laboratory. Recipes that need an Alchemy Lab now put the Alchemy Laboratory on your camp list like the Fermenter, with its cost in the plan. Open Alchemy once so the add-on learns which recipes need it. Thanks to felo747474 for the report.",
	} },
	{ version = "1.35.1", lines = {
		"- Refactoring and code optimization.",
	} },
	{ version = "1.35.0", lines = {
		"- Recipe shopping lists can be turned off. Untick Recipe shopping lists on the Options tab and the per-profession recipe lists are deleted and stay gone. Before, a deleted list came back. Thanks to felo747474.",
	} },
	{ version = "1.34.0", lines = {
		"- Restock knows about cooldowns: a recipe on cooldown (like Transmute: Arcanite) isn't asked for until it's ready, says \"cooldown\" in the Craft column, and asks for one craft at a time. Materials whose recipe is on cooldown are bought instead of crafted. Open the profession once so the add-on can read them. Thanks felo747474.",
		"- The vendor button buys exactly the number your queue needs, even when the vendor sells an item in bundles (vials in fives), instead of whole bundles. Thanks felo747474.",
	} },
	{ version = "1.33.0", lines = {
		"- Recipes to learn, as a shopping list. Each of your professions gets its own Auctionator shopping list, such as Tailoring Shopping List, with the recipe items (patterns, plans, formulas) the character you're playing can learn right now, lowest skill first. Recipes you only get from a trainer aren't on it. It updates when you learn one or your skill goes up. Thanks to user_cggami8p66nyruw7 for the idea.",
	} },
	{ version = "1.32.0", lines = {
		"- Farm It gathers what you can gather. A skinner is now sent to skin Medium Leather, not to skin Light Leather and turn it into Medium Leather. The same goes for ore you can mine and herbs you can pick. Without the gathering profession, the conversion is still listed. Thanks to calmcacil for the report.",
	} },
	{ version = "1.31.0", lines = {
		"- The Next step bar follows you. Talk to a vendor that sells something your queue needs and the bar jumps straight to the Buy from vendor step, even if the auction house comes first. The same goes for the bank (bank steps), the mailbox (collecting, or mailing to your bank alt) and the auction house (the buying step). The bar says Here: 3 of 5 while it does, and goes back to the normal order once that step is done or you walk away. Thanks to felo747474 for the idea.",
	} },
	{ version = "1.30.1", lines = {
		"- Iron Oven and Anarchist's Workbench count as camp stations. Cooking recipes that need an Iron Oven and engineering recipes that need an Anarchist's Workbench now get the same treatment as the Fermenter: the station's cost in the plan, its crafts done back to back within its 15 minutes, and Restock making them in batches. Open the profession once so the add-on learns which recipes need one.",
	} },
	{ version = "1.30.0", lines = {
		"- Camp station crafts restock in batches. A Fermenter costs the same whether you make 1 dye or 30, so restocking 1 dye for 10s profit with a 12s Fermenter made no sense. Items that need a camp station are now left alone while you have their goal, and once you're under it, Restock makes 3 times the goal in one go (hover the row to see it). What isn't posted waits in your bags. Change the 3 with Camp batch in Options (1 turns it off).",
	} },
	{ version = "1.29.0", lines = {
		"- Restock uses one camp station at most. A placed camp station stands only 15 minutes, and placing one puts every station on a 1 hour cooldown. Restock now picks the one station whose crafts earn the most once the station itself (and a campfire kit) is paid for, and leaves out items needing another one (\"0/4\" in the Craft column; hover it for why, e.g. \"only one camp station an hour, and a Master Forge pays more\"). It queues only as many station crafts as fit its 15 minutes (\"12/20\"), and none while the cooldown runs.",
		"- Camp crafts come last, back to back. The to-do list does every other craft first, sub-crafts for the station's crafts included, then has a step of its own to place the station and craft beside it. That step says how many crafts fit the 15 minutes (or the minutes your placed station has left), how long the cooldown still runs, and warns when your queue needs two different stations.",
	} },
	{ version = "1.28.0", lines = {
		"- Fix: bank alt mode mailed campfire kits to the bank alt. A recipe you know makes them, so they counted as crafts to sell. Campfire kits and camp stations now stay with the character who has them. Thanks to felo747474 for the report.",
		"- Skill up tooltips show both resale prices. Hover a recipe to see what a vendor pays and what it sells for on the auction house after the cut. The one that isn't counted is grey and says \"(not counted)\": tick Selling on the AH to count the auction house price when it's more. Thanks to the player on CurseForge who asked.",
	} },
	{ version = "1.27.0", lines = {
		"- Fix: placing a campfire asked for another one. Placing a campfire kit or a camp station uses it up, so the plan wanted a new one (from your bank, or bought). The add-on now notes what you placed: for an hour, while you stay in the same zone, the steps say \"your campfire is lit\" or \"your Fermenter is placed\" and ask for nothing more. One campfire now serves every station. Thanks to felo747474 for the report.",
		"- Fix: on the bank alt, it still asked to mail everything to the bank alt. The add-on read only a character's first name, which WoW Forever gives every character on your account, so a bank alt typed with both names never matched itself. It now reads both names: type the bank alt's full name in Options, such as Snic Bank. Your characters' full names also show in tooltips and lists now (taken from Syndicator for characters you haven't logged in to since), an alt's materials set aside for its own queued crafts are matched to it properly, and Quote replies to a customer with a two-part name instead of whispering the first name alone. Accented names typed in another case (élise for Élise) match too. Thanks to felo747474 for the report.",
		"- Recipes shows what a recipe would earn. Two new columns in Recipes: Profit per craft if you learned it (same prices as the Profit tab), and Pays back, how many crafts' profit pays for the recipe at its auction house price. Sort by either to find the recipes worth buying. Hover a recipe for its materials and what it sells for. Open each profession once so the add-on can read the materials of recipes you don't know yet. Thanks to the player on CurseForge who asked for it.",
		"- Skill up counts what your crafts sell for. The cost of a skill point is now the materials less what you get back for what you make: a vendor's price, or with the new Selling on the AH tick, the auction house price after its cut when that's more. A craft that sells for more than it costs shows in green with a + (you earn gold while levelling) and goes to the top. Thanks to the player on CurseForge who pointed this out.",
	} },
	{ version = "1.26.0", lines = {
		"- Leave characters out. A Characters button on the Options tab lists your characters: cross one out and the add-on ignores it completely. Its recipes don't show on the Profit tab or in Recipes, it's never picked to craft, and what's in its bags, bank, mail and auctions isn't counted for the queue, the shopping list or restocking. Handy for a bank alt whose materials you keep for something else. The character you're playing always counts. Thanks to Larasify, who wrote this one.",
		"- Bank alt mode. Let one character sell everything: tick Bank alt mode in Options and type your bank alt's name. Your other characters craft and mail what they make to it: open a mailbox and your crafts are attached and sent by themselves, whole stacks, 12 to a mail (if the game won't let an add-on send mail on its own, press Send crafts under the mailbox, or on the Next step bar). Crafts in your bank come out on the bank step to go along. What your queue still needs and your tools stay, and materials a crafter uses itself only go as far as the auction house is short of them. Postage, 30 copper per stack, comes off the profit everywhere. Crafters' Restocking tab stops suggesting posts; the bank alt posts it all. The bank alt's materials and gold stay out of your crafters' shopping: send gold over yourself.",
		"- Price spikes don't fool you any more. The add-on now notes each item's lowest auction house price every day you scan. After 3 days, the middle of the last 14 is its usual price. A crafted item listed above that counts at its usual price in Profit, Queue and Restock, since a spike may be over before yours sell. Items at 130% of usual or more say so in orange (\"167% of usual\"), and material tooltips show materials that are unusually dear (orange) or cheap (green). Switch it off in Options.",
	} },
	{ version = "1.25.0", lines = {
		"- Camp stations. Crafts that need a camp station (a Fermenter for alchemy oils, a Spinning Wheel, a Loom and the like) put one on your to-do list with a campfire kit to place it at, marked \"(camp)\": from your bags, bank or mailbox if you have one, else bought or crafted, whichever is cheaper, and the cost counts in the queue's total. Under the crafting step the list says what to place and which crafts go beside it, and those crafts come one after another, since camp features share a 1 hour cooldown. Open your professions once so the add-on learns which recipes need a station.",
		"- Money from sales reaching your mailbox is said in chat once, not once per sale, until you open the mailbox. The first line also says how much more is still on its way.",
	} },
	{ version = "1.24.0", lines = {
		"- Recipes to hunt. The Profit tab has a third mode, Recipes: every recipe in the game you haven't learned yet, by the skill it needs. Green ones you can learn now.",
		"- Where to get each recipe. Hover a recipe to see where it comes from (trainer, vendor with its price and reputation, quest, dungeon boss, drop, world drop, holiday), whether you can buy it on the auction house, what it makes and what that sells for, and which of your characters have learned it or can learn it. Shift-click a recipe to link it in chat.",
		"- All your characters at once. This character (bottom left) switches to All characters: a recipe stays listed while any character with that profession is missing it, and the row names who.",
		"- Hide BoP lists only recipes whose craft you can post on the auction house.",
		"- New recipes glow. When a skill-up lets you learn new recipes, the Profit tab and the Recipes button glow green with a dot, like the Changelog tab, until you look.",
		"- The recipe data comes from AllTheThings and ships with the add-on; you don't need AllTheThings installed.",
		"- Choose what the add-on writes in chat. Options has a Chat messages menu with a tick box for each kind: reminders, sales, plan news, what buttons did, and warnings. Turn off the ones you don't want. Commands you type, like /cff diag, always answer. \"Reminders in chat\" moved into this menu and keeps your setting.",
	} },
	{ version = "1.23.0", lines = {
		"- Buy from vendors in one click. At a vendor that sells something your queue needs (thread, vials, flux and the like), a Buy for your queue button appears under the vendor window and on the Next step bar, with the total price. Click it and it buys exactly what the \"Buy from vendor\" step lists, as far as that vendor sells it. Hover it to see what it buys and what this vendor doesn't have. It stops if you walk away, your bags fill up or your gold runs out.",
	} },
	{ version = "1.22.0", lines = {
		"- Writs by zone. The Writs tab has a Filter by zone button: tick one or more zones to see only the writs handed in there, with how many each zone has. The new Zone heading also sorts the list by where writs are handed in.",
	} },
	{ version = "1.21.0", lines = {
		"- Crafting time on the Restock tab. Beside the Stock level slider a clock shows about how long the restock takes to craft, including the bars, cloth and other sub-crafts its materials need. It changes as you drag the slider.",
	} },
	{ version = "1.20.2", lines = {
		"- Tidier money amounts. An average loss of less than half a copper showed as \"-0c\"; it now shows as 0c.",
		"- Maintenance: a setting left behind by an older version of the Writs tab is cleaned out of your saved data.",
	} },
	{ version = "1.20.1", lines = {
		"- Farm It data updated from AllTheThings 5.4.14: a few new item sources added and some outdated ones removed.",
	} },
	{ version = "1.20.0", lines = {
		"- Profit for the batch you really make. The Profit tab priced every recipe as one craft at the cheapest listings, so a recipe whose cheap materials run out after a craft or two looked better than it is. Now each recipe is priced for as many crafts as its restock goal makes, with materials counted down the listings the add-on has read: the profit shown is the average per craft over that batch. Hover a row to see how many crafts it's priced for, what one craft costs, and which materials' listings haven't been read yet (those still count at their cheapest listing).",
		"- The gold limit on smart goals counts real costs too. A smart goal never lets one item's stock cost more than a quarter of your gold; that now counts what making that many really costs down the listings, not that many times the cheapest.",
	} },
	{ version = "1.19.0", lines = {
		"- One screen lock, and you can see what it's doing. Pressing Refresh at the auction house could lock and unlock the screen several times in a row, and each time it jumped to the Queue tab. Now the screen locks once for the whole check, the window stays on the tab you had open (Restock included), and a box at the bottom of the window names the material being read (\"Reading Copper Bar: 3 of 12\"). The rows that need it are outlined in gold. When it's done it says it's working out the plan with the new prices, then unlocks. If another add-on's search is running, it says it's waiting instead of unlocking and locking again.",
		"- Restock is quicker. The Restock tab no longer reads any listings: it picks what to craft at the cheapest prices, so opening it at the auction house doesn't lock the screen. Once you queue the restock, the auction house reads every listing of what your queue buys and decides the restock again: crafts that no longer earn your minimum profit at what the materials really cost are cut or taken off the queue, and chat says which (\"Copper Bracers 10 -> 6\"). For an hour after that, the Restock tab doesn't offer the cut crafts again. Crafts you queued by hand are never cut.",
		"- See how hard each queued craft is. Crafts on the queue, sub-crafts and the Next step bar show their names in the profession window's colours for the character who makes them: orange always gives a skill point, yellow about every other craft, green now and then, grey never. Hover a craft to see what its colour means. A craft stays white until that character opens the profession once.",
	} },
	{ version = "1.18.1", lines = {
		"- Money on its way works. It never showed a sale: the add-on listened for the \"A buyer has been found\" chat message, but the game writes that line into the chat window itself without telling add-ons. It now hears the sale the way the game does, so the moment something sells you get a \"Sold\" line in chat, and the Sales tab and the minimap button show the money until it reaches your mailbox an hour later.",
		"- Sales records stay true to what was really posted. When the auction house refused a post sent from another add-on (Auctionator's Selling tab, for example), the next item you posted was recorded under the refused item's name, and that record never closed. It then took the next real sale of that item and priced money on its way at its old price. Refused posts are now forgotten whichever add-on sent them, and records like that, which can no longer get a result, are cleared the next time you open your mailbox.",
	} },
	{ version = "1.18.0", lines = {
		"- Sub-crafts only as far as they pay. A sub-craft used to be all or nothing: smelt every bar, or buy every bar. Now the add-on makes bars from the ore only while that's cheaper than buying the bars, and buys the rest. When the first 50 Iron Ore are cheap and the next 50 dear, it smelts what the cheap ore makes and buys the other bars, whichever costs less in total. When the two cost the same, it buys, since that's a step less.",
		"- The plan checks itself after new prices. When your shopping list search, a price scan or the add-on's own listings check finishes, the plan is worked out again with the new prices. If it changed, the rows that changed pulse gold and a note says \"Plan updated for the new prices: 3 changes\". If it didn't, the window pulses green and says \"Plan checked: still the cheapest way\". With no window open, chat says it. Buying what the list says doesn't count as a change, and closing the auction house halfway through a search gives no verdict.",
		"- Both sides are read. At the auction house the add-on now reads the listings of the bars as well as the ore (and the bolts as well as the cloth), so buying 200 bars is weighed at what 200 bars really cost, not at the cheapest one's price.",
	} },
	{ version = "1.17.0", lines = {
		"- Buying many now counts at what many cost. A price scan only knows each material's cheapest listing, so 50 Iron Ore used to count as 50 times the price of the first few. At the auction house the add-on now reads every listing of what your queue and your restock would buy (a few seconds, after your own searches), and also learns from every item you open to buy. Still to buy, the restock's gold check and the choice between buying and crafting a material all use the real cost. In the Queue tab a row shows the average price (\"avg 8s 33c\") when the cheapest listing doesn't cover it all, and says when fewer are listed than you need.",
		"- Restock stops where it stops paying. When the cheap materials run out, a craft earns less. An item whose crafts would earn less than your minimum profit at what the materials really cost is cut to the number that still pays: Craft shows it as 6/10, and the tooltip says why.",
		"- The screen locks while it reads. For those few seconds the window goes dark, and a notice in its middle says the screen is locked and how many items are left (\"Reading listings, 4 to go\"). When it lifts, the Queue tab is there with the real costs. Clicks and keys do nothing meanwhile, so a search or a purchase can't get in the way. It unlocks by itself when the reading is done, when you close the auction house, when a fight starts, or if the auction house stops answering. Escape unlocks it at once.",
		"- Refresh at the auction house now reads the listings of your queue's materials again, so you can bring the costs up to date whenever you like.",
		"- Don't forget your hammer. Crafts that need a tool in your bags (a Blacksmith Hammer, an Arclight Spanner, a runed rod) now put it on your to-do list when it isn't in your bags: on Take from your bank beside your materials, or the mailbox, an alt or a vendor, marked \"(tool)\". When you have none at all, a Get your tools step says so. Open your professions once so the add-on learns which recipes need tools.",
		"- New option Read listings at the auction house (on by default). Off: only the listings of items you open yourself are read.",
	} },
	{ version = "1.16.0", lines = {
		"- /cff with an unknown command now lists writs and crates among the commands.",
	} },
	{ version = "1.15.1", lines = {
		"- Full bags no longer block the queue. The game won't start a craft unless a bag slot is free, even a craft that would free slots. Bag space planning now keeps one slot free before every craft: with full bags, the Queue tab first tells you what to put in the bank (or, if there's nothing of the queue's to bank, that you're a slot short).",
	} },
	{ version = "1.15.0", lines = {
		"- The Stock level slider is now on the Restock tab too, under the goals. Drag it and the goals and crafts update as you move it: a row flashes green when it goes up and red when it goes down. It's the same setting as the one on the Options tab.",
		"- Bags too small for a big queue? The Queue tab now checks that everything it sends you to buy and craft fits in your bags. When it doesn't, it first tells you what to put in your bank (materials the queue doesn't need yet, and crafted items), on the same bank trip as what to take out. If that's still not enough, the queue is crafted in runs: each run buys only the materials it needs, the crafts that use up the most bag room go first, and once the run is crafted the list moves on to the next one. Nothing changes while everything fits. You can turn it off on the Options tab (Plan around bag space).",
		"- Bank it button on the Next step bar: on a \"Make room\" or \"Take from your bank\" step, open your bank and click it. It puts away what the step says, then takes out what your queue needs, stack by stack. It stops if the bank closes or a fight starts.",
	} },
	{ version = "1.14.1", lines = {
		"- Gold kept on the Options tab now takes gold, silver and copper, typed like 1g 50s 20c, so you can keep back any amount down to 1 copper. An amount you already set is carried over.",
	} },
	{ version = "1.14.0", lines = {
		"- A restock now leaves some of your gold alone: 1 gold unless you set your own amount in the new Gold kept box on the Options tab. Before, a restock could plan to spend all your gold but the deposits, and since buying materials often costs more than the last scan said, you could end up with a bag of crafted items and no gold to post them.",
	} },
	{ version = "1.13.1", lines = {
		"- Restock keeps gold back for posting: a restock now counts the auction house deposits for everything it makes and everything you already hold, so buying the materials never leaves you unable to list the items. With too little gold for both, it queues fewer crafts.",
	} },
	{ version = "1.13.0", lines = {
		"- Smart restock goals work in a new way. A goal now moves by what happened to your auctions: every day that everything you listed sold, it goes up a step (you probably ran out); when auctions expire, it comes down, and the last few days decide, so an item that stops selling drops within a day or two instead of a week",
		"- Smart goals know how often you restock. A goal never rises past what sold between two of your restocks, measured from when you post (long breaks, like overnight, count most). Until a few restocks are on record it uses one auction's length",
		"- Smart goals look at profit: an unsold item only costs its deposit, so items that earn a lot next to their deposit get bigger steps up and shrug off a few expiries, and thin-margin items are stocked carefully. The deposit is learned the first time you post an item",
		"- Smart goals weigh an expiry by the deposit it really lost: a short, cheap auction that expires moves the goal less than a long, dear one. This starts with auctions you post from now on; for older ones the item's last deposit is used",
		"- Smart goals pause an item that loses money: when the deposits lost on its expired auctions lately are more than its sales earned, its goal becomes 0 and the Restock tab shows \"paused\" with the numbers in the tooltip. After 3 days one is tried again. If it sells, the goal grows as usual; if it expires, the pause returns for twice as long (up to 2 weeks). A goal you set yourself overrides a pause",
		"- The Stock level slider is now cautious to aggressive: 50% stocks up to what sold between two restocks, 100% up to twice that and in bigger steps, low values stay close to the default and drop faster. A smart goal's tooltip explains in plain words why it is what it is",
		"- Restock no longer changes its mind halfway through a trip. Once you queue a restock it's committed: buying its materials (which lowers your gold) or prices moving after you bought can't swap it for different items. The Restock tab shows what's already queued (5q) and says \"Restock is on your queue\"",
		"- Pressing restock again only adds what's still missing (more sold meanwhile), and takes crafts off only when your stock says they aren't needed any more (expired auctions came back, or you lowered a goal)",
		"- Restock crafts are queued grouped by profession, so one visit to the anvil or tanning rack does them all",
		"- Fixed: after spending gold on materials, the Restocking tab at the auction house could ask you to post fewer than you just crafted, because smart goals shrink with your gold. That limit now only decides what to craft",
	} },
	{ version = "1.12.0", lines = {
		"- New Crates tab for Waylaid Crates: every labelled crate with its auction house price, its cheapest bundle of materials (crafted by your characters when that's cheaper), the Merchant's Favor it pays, and the gold each Merchant's Favor costs you. The cheapest one is marked \"best buy\". Sort by any column or show one level",
		"- Writs and crates go on your queue: + on a writ or a crate adds it to the Queue tab, and the queue's shopping list gets the writ or crate and what it needs, less what you hold. An item or bundle that's cheaper to craft yourself is planned as a craft. A crate comes off the queue when you fill it, a writ when you hand it in",
		"- Writs: the \"List for a price scan\" and \"Shop picked\" buttons and the separate Auctionator list are gone; the queue does that now. You can delete the old \"Crafting and Farming Forever Writs\" list in Auctionator",
	} },
	{ version = "1.11.0", lines = {
		"- New Writs tab for Craftsman's Writs: every writ with its auction house price, the cost of the item it wants (crafted by your characters when that's cheaper), what the coin pouch gives back, and the gold each reputation point costs you. It starts with the writs whose item your characters can craft; tick the box to see them all. Sort by any column or show one level",
		"- Writs: \"List for a price scan\" puts the writs and their items on an Auctionator list so one search gets today's prices. Pick writs with + and \"Shop picked\" lists what to buy and queues the crafts",
	} },
	{ version = "1.10.2", lines = {
		"- Sales: fixed profit showing a loss on items that made money. Taking the gold from a sale's mail counted that sale a second time, for no money, so the Sold column was up to double and the cost was taken twice. Your recorded sales are corrected the first time you log in. We're sorry for the confusion this caused. For a clean start, we recommend pressing Reset profit in the Sales tab after updating",
		"- Sales: an item's cost is fixed when it sells and no longer moves with later price scans. Materials count at what you paid for them at the auction house; items made before costs were kept count at the cost to craft one at the time of the sale (still marked ~)",
	} },
	{ version = "1.10.1", lines = {
		"- Smoother at the auction house and mailbox: buying many materials in a row or taking gold from a lot of mail no longer redraws the Queue, Restock and Next step bar after every single purchase, just once when you're done",
	} },
	{ version = "1.10.0", lines = {
		"- Restock: when you don't have the gold for a full restock, the Restock tab says so and offers a partial one: the items that earn the most profit for their material cost, cut to what you can afford. Materials you already hold count as free, and anything you queued by hand is paid for first. The Craft column shows what fits out of what's needed, like 3/8 (part of smart goals, so the same switch turns it off)",
		"- Restock: smart goals. An item's goal now follows your own sales: more of what sells well, fewer of what keeps expiring, and it keeps adjusting as you sell (recent days count most). One item's stock never costs more than a quarter of your gold to make, and daggers are stocked in pairs, since buyers usually want two. Smart goals show in blue, and the tooltip says why. A goal you set yourself always stays. The Options tab has a Stock level slider for how much to keep (50% of a day's sales to start with), and a switch to turn smart goals off",
	} },
	{ version = "1.9.0", lines = {
		"- Profit: a crafted item listed for more than 400% of its material cost (often one odd listing, like 7s of materials posted for 20g) now counts at 200% of the material cost, so it can't show a huge profit that won't sell. Its row on the Profit and Queue tabs says \"check price\" in orange, and the tooltip shows the real listing. Both numbers, and the limit itself, are on the Options tab",
	} },
	{ version = "1.8.2", lines = {
		"- Sales tab: new Reset profit button, top right. It starts your profit again from zero, from now, after asking you to confirm. Your sales history still counts for the chance to sell",
	} },
	{ version = "1.8.1", lines = {
		"- Sales profit: materials you already had, or gathered, now count at the market price on the day you craft with them. They used to count as free, so something made mostly from materials in your bags showed far too much profit. Sales already recorded keep the profit they had",
		"- Items crafted before the add-on recorded costs count at today's cost to craft one, with their profit marked ~",
	} },
	{ version = "1.8.0", lines = {
		"- New Options tab, before Changelog, to switch parts of the add-on on or off and word its messages your way. You can also open it by right-clicking the minimap button, with /cff options, or from the game's own Options under AddOns",
		"- Advertising: write your own message (put {profession} where your profession link goes), choose where it's posted, or turn advertising off, which removes the Ad box beside the chat and the Advertise button",
		"- Quotes: write your own whisper using {item}, {count} and {price}. The quote margin moved from the Queue tab to Options",
		"- Also in Options: open with the profession window, the minimap button, the Next step bar, the \"scan now?\" question at the auction house, and the reminder lines in chat",
		"- Right-clicking the minimap button now opens Options. The Next step bar still folds with its own button or /cff next",
	} },
	{ version = "1.7.1", lines = {
		"- Sales profit now follows your gold: items crafted before 1.7.0, and materials you already had then, cost nothing instead of today's market price. Selling things made from your own gathered or old stock no longer shows a loss. Profit counted since 1.7.0 is worked out again this way",
	} },
	{ version = "1.7.0", lines = {
		"- Sales tab shows profit, not just sales: what you received after the auction house cut, less what the materials cost you. Materials bought at the auction house count at the price you paid, vendor materials at the vendor's price, and ones you gathered yourself at nothing. The boxes along the top show your profit today, in the last 7 days and in the last 30, with the sales total underneath (money still on its way included), and each item has Sales and Profit columns",
		"- Profit starts from zero with this version: earlier sales stay out of it, though they still feed each item's chance to sell. Materials you already hold count at today's prices, and items crafted before this version count at today's cost to craft one, marked with ~",
		"- Sales tab lists only the items your characters craft. Tick \"Show everything I sell, not only my crafts\" to include spare materials, drops and the rest",
	} },
	{ version = "1.6.0", lines = {
		"- Money on its way: the game mails a sale's money an hour after it sells. When one of your auctions sells, the add-on now tells you in chat how much is coming, counts down the hour on the Sales tab and the minimap button, and tells you when it's in your mailbox, wherever you are in the world",
		"- Sales tab: four summary boxes along the top show the money on its way and what you earned today, in the last 7 days and in the last 30",
		"- Minimap button: left-click opens or closes the window, right-click folds the Next step bar, drag moves it. It works with minimap button collectors and broker bars, and /cff minimap hides it",
		"- New look: the windows, buttons, tabs and lists share one flat dark-blue style that matches the Craft Next bar, with striped rows, marked section headings and cleaner item icons",
		"- Sales tab: Sells, Sold and Expired are now lined-up columns under a heading, and expired counts stand out in red",
	} },
	{ version = "1.5.3", lines = {
		"- Farm It: gathering is now the first step. Fetching from alts, the bank, the auction house, the mailbox and the vendor come after it, so you only go to town once for what's still missing",
		"- Removed a leftover troubleshooting log that recorded every auction house search, and old settings from earlier versions, so your saved data is smaller",
	} },
	{ version = "1.5.2", lines = {
		"- Materials you hold now count however deep down they're used: wool in your bags makes the cloth that makes the bolt your queue needs, instead of the bolt being bought because cloth has a market price",
		"- When what you hold covers only part of a material, that part is crafted and only the rest is bought (6 ore in the bank: smelt 6 bars, buy the other 4), instead of buying all of them whenever the missing ore is dearer than bars",
		"- A price of zero (a bad scan result) no longer makes a material free or a result worthless; it counts as no price",
		"- Craft Next no longer makes one craft too many when clicked right after a batch ends, before the plan has caught up",
	} },
	{ version = "1.5.1", lines = {
		"- Fixed the Craft Next progress bar counting one craft too many during a batch (2 / 7 when you queued 6)",
		"- New look for the Craft Next bar: one blue colour scheme on the window's dark background, with a thin blue edge, instead of the grey-white bar",
		"- Restocking no longer undercuts: it suggests the same price as the lowest listing",
		"- Fixed known recipes being forgotten (your smelting recipes could vanish, so the add-on bought bars instead of smelting them and the profit for bar recipes came out too low). A recipe is now only removed when the game clearly says you no longer know it. Open the affected profession once to get missing recipes back",
	} },
	{ version = "1.5.0", lines = {
		"- Craft Next is now a progress bar too. While you craft it fills through the crafts of that recipe (say 7 / 20) and shows how long until all 20 are done, plus how long all your queued crafts will take. A thin blue line under it fills as you work through the whole queue. Before you start, it says how long the next batch takes. Times are learned from your own casts. Hover it for the time per recipe",
		"- Craft Next opens the profession it needs: no more \"Open Mining to finish Smelt Bronze\". The button says \"Open Mining: Smelt Bronze x12\", opens it (switching from the one you have open) and starts crafting once it has loaded",
	} },
	{ version = "1.4.0", lines = {
		"- Shopping list: what you buy at the auction house leaves the list as soon as the purchase goes through. It counts as waiting in your mailbox, and once everything on the list is bought the queue says \"Collect from your mailbox\"; opening the mailbox counts what's really there",
		"- Buying is easier to find: the buying step in the Queue tab and the Next step bar says to open the auction house's Shopping tab (Auctionator) and click the \"Crafting and Farming Forever Queue\" list, hover it for step-by-step help, and chat says the same when you open the auction house with something to buy",
		"- Craft Next goes strictly in order: it never jumps ahead to a later craft while the current one (smelting bars, say) isn't finished. When it can't craft, the button says what to finish and how many are left, such as \"Finish Smelt Bronze: 8 left\", and the Next step bar keeps it on screen",
	} },
	{ version = "1.3.0", lines = {
		"- New Next step bar at the top of the screen: while anything is queued it shows the next thing to do (get from an alt, take from the bank, buy, sub-craft or craft), with a Craft Next button when it's time to craft. Fold it to one line with the - button; it disappears when the queue is empty. Drag to move it, or type /cff next to fold or unfold it. It stays out of the way in combat, dungeons, raids and battlegrounds",
		"- Farm It: the separate Farm list is gone. The Next step bar now shows everything to gather and where (mining, herbs, skinning and so on together), with a Buy It button to go back to buying",
		"- Queue with several characters: the to-do list, shopping list and Next step bar are now for the character you're logged in on. Crafts another character makes (say your tailor's, while you're on your blacksmith) aren't bought or made here; they're listed last as \"Log in to <character>\", and that character's list shows what to buy and craft when you log in there",
	} },
	{ version = "1.2.3", lines = {
		"- Queue: the tab is now a numbered to-do list in the order you'd do it. Getting materials from alts and your bank comes first, then buying, then sub-crafts, and your queued crafts last, so you reach the crafting station with everything on you. The Farm list follows the same order",
	} },
	{ version = "1.2.2", lines = {
		"- Queue: when something you queued is also needed as a material for another queued craft (tin bars for bronze, for example), the extra crafts now show under Sub-crafts. Before, Craft Next asked for more than you could see in the queue",
	} },
	{ version = "1.2.1", lines = {
		"- The Auctionator shopping list now only holds the materials you need to buy. It no longer lists the items you're crafting, which made it look like you should buy them",
	} },
	{ version = "1.2.0", lines = {
		"- New: Skill up mode on the Profit tab, for levelling. It lists the recipes that can still give you a skill point, cheapest per skill point first. Recipes are coloured orange, yellow and green as in the game, with each colour's chance of a point",
		"- New: Changelog tab after Sales, with what changed in each version. It turns green after an update until you've had a look",
		"- Profit and Skill up: click a column heading to sort by it, click again to reverse",
		"- Profit: tick Hide unprofitable recipes to hide recipes that would make no profit",
		"- Profit: the Advertise button moved under the profession tabs; hover it to see what it posts",
		"- Restock: clear columns for Sells, AH, Have, Craft and Goal",
		"- Restock: goals you set yourself are white, with a button to go back to the default; default goals are grey",
		"- The window can be resized: drag the bottom-right corner, right-click it for the default size",
		"- More reminders when auction house prices are over a day old: in chat after you log in, at the top of the Farm list, and every time you quote an order. Material tooltips mark prices that are a day or more old",
		"- Farm list: Buy It switches back to buying and reopens the queue",
		"- Farm It knows a few more places to gather from",
		"- Crafting and Farming Forever needs both Auctionator and Syndicator to work properly. If Syndicator is missing or turned off, a reminder appears in chat when you log in",
		"- Coming soon: TradeSkillMaster (TSM) support",
	} },
	{ version = "1.1.0", lines = {
		"- Queue: type the number of crafts straight into each row's box (0 removes the entry)",
		"- Queue: Materials and Profit columns, both for the whole entry",
		"- Queue: Shift - takes ten off, down to one",
		"- Queue: the remove button is a red cross at the end of the row, away from - and +",
		"- Queue: Clear asks before emptying the queue",
		"- Profit: right-click or Ctrl-click + to type how many crafts to queue",
		"- Restock: type an item's goal straight into its row's box",
		"- Queue: Buy It and Farm It side by side, with the current mode lit",
		"- Queue: entries that would lose money are shaded red, and Remove losing removes them after asking",
		"- Queue: an entry another character has to craft shows their name",
		"- Queue: says how to add crafts when it's empty",
		"- Profit: Sells and Profit column headings; hover them for what they mean",
		"- Sell chance is white when likely, so green only means profit (and item quality)",
		"- Refresh explains what it does when you hover it",
		"- Farm list: one close button instead of Back and ×",
		"- \"1 item\" and \"2 items\" instead of \"item(s)\"",
	} },
	{ version = "1.0.1", lines = {
		"- Sales and Restocking rows no longer stay on \"Loading...\" after the item's name arrives",
		"- Solid window background, so the game world and other windows no longer show through the lists",
	} },
	{ version = "1.0.0", lines = {
		"First release.",
		"- Profit list for every recipe your characters know, with cheapest-path material costs",
		"- One craft queue shared by all characters, with Craft Next",
		"- Live Auctionator shopping list that leaves out what you own",
		"- Farm It gathering list",
		"- Restock goals and a Restocking tab at the auction house",
		"- Sales history with chance to sell",
		"- Advertise box and whole-order quotes with an adjustable margin",
	} },
}
