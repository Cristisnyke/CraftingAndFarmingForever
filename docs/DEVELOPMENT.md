# Development

## Requirements

- Lua 5.1 and `luac5.1`, the version the game client runs.
- `rsync` for `tools/deploy.sh`.
- A World of Warcraft: Forever install with Auctionator and Syndicator for testing in game.

## Layout

The game loads the files in the order listed in `CraftingAndFarmingForever.toc`. They share one namespace table (`ns`) and set no globals apart from the saved data and the slash command.

| File | Purpose |
| --- | --- |
| `Core.lua` | Events, debounce, saved data (including late loading), character records, money formatting |
| `Planner.lua` | Pure logic: cheapest-path cost, profit, expanding the queue into a plan. No game APIs. |
| `Sources.lua` | Generated table of where materials come from, for Farm It. Don't edit by hand. |
| `RecipeSources.lua` | Generated table of every crafting recipe and where it's learned from, for the Recipes list. Don't edit by hand. |
| `Stations.lua` | Generated from the game client's own data: the camp station each recipe needs, by recipe ID. Don't edit by hand. |
| `Farm.lua` | Turns the plan's materials into the Farm It gathering list |
| `Data.lua` | Every client read: item data, Auctionator prices and scan age, stock, recipe scanning |
| `RecipeBook.lua` | The Recipes list: every recipe against each character (learned, can learn, needs skill), sources in words, NPC/quest/zone names from the client (NPC names saved in `db.npcNames`) |
| `Depth.lua` | Listing depth: every listing of a material (from any search that passes by, and its own low-priority searches at the auction house), so the planner can cost buying many |
| `Lock.lua` | The screen lock while `Depth.lua`'s own check runs: a full-screen sheet that takes clicks and keys, the item being read and its rows outlined, one lock across chained rounds, and every way it comes down |
| `Seller.lua` | Bank alt mode: who the bank alt is, `plan.send` (crafts to mail), postage per unit for profit, crafts on their way, and the mail job (attach through the cursor, `SendMail`, 12 a mail) with the button under the mailbox |
| `Vendor.lua` | The vendor step done on a click at a merchant: buys `plan.vendor` as far as that merchant sells it, one purchase at a time, plus the button above the merchant window |
| `Queue.lua` | Queue operations, restock goals, plan rebuilds, Craft Next |
| `Sales.lua` | Sold and expired records from mail, post tracking, chance to sell |
| `Crates.lua` | Waylaid Crate data (crate, level, bundles of materials), the cost maths is `Planner.Crate`; + queues one through `Queue.Want` (`db.wanted`) |
| `Writs.lua` | Craftsman's Writ data (writ, wanted item, level, hand-in zone), the cost maths is `Planner.Writ`; + queues one through `Queue.Want` (`db.wanted`) |
| `Shopping.lua` | Keeps the `Crafting and Farming Forever Queue` Auctionator list in sync, editing it in place |
| `UI.lua` | The tabbed window and its panes, the Next step bar (also the Farm It list), the recipe-page Queue button, the scan prompt, the slash command |
| `Advertise.lua` | Advertising in Trade chat: the Ad box beside the chat, its destination picker and send buttons, quotes in whispers |
| `Posting.lua` | The Restocking tab in the auction house: candidate items, live price search, posting |
| `Changelog.lua` | Generated from `CHANGELOG.md` by `tools/gen_changelog.lua`: the Changelog tab's text. Don't edit by hand. |
| `Options.lua` | The Options tab's controls (`Options.Build`), also registered as a page in the game's Options > AddOns |
| `WhatsNew.lua` | The Changelog tab's contents, lit until the installed version's notes are opened (`db.lastSeenVersion`), and the missing-Syndicator chat warning |
| `Minimap.lua` | The minimap button: LibDataBroker and LibDBIcon when another add-on has loaded them (never bundled), else its own button |

### Rules that keep it working

- **Keep `Planner.lua` free of game APIs.** Anything that reads the client goes in `Data.lua`, so the planner can be tested on its own.
- **Don't copy Auctionator, Syndicator or CraftProfit code.** Their licenses are All Rights Reserved. Call the public APIs (`Auctionator.API.v1`, Syndicator's API) and `LibAHTab` through LibStub at runtime, and write everything else against the game's API.
- **Item names load asynchronously.** Never show or send a name until the client has it, or you get question-mark items.
- **Saved data can arrive after `ADDON_LOADED`.** Don't create `CraftingAndFarmingForeverDB` early. `Core.lua` adopts it when it appears and assigns it at logout.
- **Characters are keyed by GUID,** because names aren't unique across linked realms.
- **Never anchor to Blizzard panels.** `ProfessionsFrame` slides as other windows open; anything anchored to it moves too. Anchor to `UIParent`.
- **Don't hook `ProfessionsRecipeListRecipeMixin.Init`.** It breaks the recipe rows on the Forever client.
- **Check available recipes with `Recipes.OpenRecipes()`,** the open window's own list. Stored profession IDs differ between parent and expansion professions.
- **Copper in gear and bag prices only when `C_AuctionHouse.SupportsCopperValues()` says so.** It returns true on Forever (checked in game 2026-12-09); where it doesn't, a copper price for gear or bags is refused with `AUCTION_HOUSE_SHOW_ERROR` 10, so they are posted in whole silver.
- **Add-ons can't call `SendChatMessage` from a click.** The Ad box uses secure macro buttons, which only update out of combat. The other advertise paths prefill the chat box.
- **`Auctionator.API.v1.CreateShoppingList` replaces and re-expands the list.** Use it only to create the list; `Shopping.lua` edits it in place after that.

## Checks and tests

```sh
tools/check.sh
```

Besides syntax, the toc and the tests it checks:

- **Room for locals:** Lua 5.1 refuses a file with more than 200 locals at its top level. Every file must still have room for 15 more (`LOCALS_SPARE`); when one doesn't, group constants into a table (UI.lua's `COLUMN`, `NEXT`, `Live`; Advertise.lua's `AD`) rather than adding top-level locals.
- **Calls between files** (`tools/check_calls.lua`): every `ns.fn(...)`, `ns.Module.fn(...)` and `Module.fn(...)` through a local alias must name a function some file defines. It catches typos and calls left behind by a rename, which luacheck can't see because modules are fields of `ns`.
- **Unused arguments** are reported by luacheck, except `self`, `event` and names starting with `_`: when a handler's signature forces an argument you don't use, call it `_elapsed`, `_button` and so on.

It also runs `luacheck` (settings and the list of game globals in `.luacheckrc`) and `shellcheck` on `tools/*.sh` when they are installed (`sudo pacman -S luacheck shellcheck`), and skips them with a note when they are not. A new game global the add-on reads must be added to `.luacheckrc`.

It must pass before every commit. It:

1. fails if a `.lua` file in the repository root isn't listed in the toc;
2. syntax-checks every add-on and test file with `luac5.1`;
3. fails on accidental globals (only `CraftingAndFarmingForeverDB`, `SLASH_CFF1` and `SLASH_CFF2` are allowed);
4. runs `tests/planner_test.lua` (logic) and `tests/smoke_test.lua` (flows).

Add a logic test to `planner_test.lua` and a flow test to `smoke_test.lua`. The smoke test loads the whole add-on against a stubbed client, so it catches runtime errors in code the logic tests don't reach. It can't prove the real client behaves like the stubs: a feature isn't working until it's been seen working in game.

## Deploying to the game

```sh
tools/deploy.sh ["/path/to/_forever_/Interface/AddOns"]
```

Copies only the `.toc`, `.lua`, `LICENSE` and `Media/*.tga` files into `AddOns/CraftingAndFarmingForever`. Then:

- changed files: `/reload` in game;
- a new file added to the toc, or a first install: restart the client.

## Debugging in game

- `/cff diag` opens a copy window with the diagnostics and stores them as `lastDiag` in the saved data. Every feature adds its own lines to `DiagWindow.sections` (UI.lua), each run in a `pcall`, with its start text in the smoke test's "diag: has" list.
- Saved data is only written on `/reload` or logout: `WTF/Account/<account>/SavedVariables/CraftingAndFarmingForever.lua`.
- Lua errors are easiest to read from BugSack's saved data.

## Regenerating the camp station table

`Stations.lua` says which camp station (Fermenter, Loom, Alchemy Laboratory...) each recipe needs, by recipe ID, so it works the same on every client language. The client's own recipe requirement is only a translated name: the ruRU flasks ask to "находиться в Алхимической лаборатории", which no name list can keep up with. Name matching stays as the fallback for recipes newer than the table. Regenerate it before a release after a game patch:

```sh
tools/refresh_stations.sh ["<World of Warcraft folder>"]
```

- `tools/casc.py` reads the installed client's local game data (CASC) by file ID; `tools/wdc5.py` reads its tables (DB2). Encrypted parts are decrypted with the public community key list (wowdev/TACTKeys), downloaded on each run; rows whose key isn't public yet are skipped, as the game does. The generator prints how many.
- `tools/gen_stations.py` takes `SpellCastingRequirements.RequiresSpellFocus` for every spell and matches the focus's English name (`SpellFocusObject`) to `ns.CAMP.stations` / `ns.CAMP.aliases` in `Data.lua`. A new station item goes in `ns.CAMP.stations`, then the table is regenerated.
- It stops when a table's layout hash changes: check the table's WoWDBDefs definition and the field numbers at the top of the generator.
- The flasks need focus 663 "Alchemy Lab" (the old dungeon labs); no recipe needs focus 2263, the camp "Alchemy Laboratory". The alias counts the placed Laboratory for them.

## Regenerating the AllTheThings tables

Farm It's data (`Sources.lua`) and the Recipes list's (`RecipeSources.lua`) come from the AllTheThings add-on's Camelot data set, the one Forever loads. Regenerate both before a release whenever AllTheThings has updated:

```sh
tools/refresh_att.sh ["<AddOns>/AllTheThings/db/Camelot"]
```

It writes both files, prints how many recipes were added or are gone, and runs `tools/check.sh`. A large number gone usually means AllTheThings changed its file format: fix `tools/att_load.lua`, which holds everything that depends on that format (both generators use it). `tools/check.sh` prints a note when the installed AllTheThings is newer than the one the tables came from (`ns.RECIPE_DATA_VERSION`).

- `gen_recipes.lua` keeps recipes of crafting professions (and Mining, Fishing, First Aid, Cooking) and leaves out anything AllTheThings marks never implemented, removed, removed by this game version or added after it (`## Interface` in the toc is the version).
- A recipe's sources are worked out from where it sits in AllTheThings' tree: under a profession's NPC = trainer (any trainer, unless in a dungeon), Vendors heading = vendor, a quest = quest, World Drops = world drop, an instance = dungeon drop, creatures or Zone Drops = drop, an object = treasure, anything else = other with AllTheThings' note.
- In game, the profession window's own list (unlearned recipes included) is saved per profession in `db.recipeLists`; AllTheThings' recipes missing from it are left out of the list, and recipes only the game has are added.

The generated files carry AllTheThings' MIT notice. Keep it.

## Renaming migration

`tools/migrate-name.sh ["<_forever_ dir>"]` moves an install from the old name, CraftLedger. With no argument it refuses to run while the game is running. See the [user guide](USER_GUIDE.md#upgrading-from-craftledger).

## Releases

Work and commit on `main` locally. A version is published only once it has been confirmed working in game; passing tests aren't enough.

1. Changes collect under `## Unreleased` (`tools/changelog.sh "bullet"` adds one and regenerates `Changelog.lua`); `release.sh` renames that section to the version when there is no `## x.y.z` yet. Or add a `## x.y.z` section to `CHANGELOG.md` yourself, then `lua5.1 tools/gen_changelog.lua CHANGELOG.md > Changelog.lua`, and commit both. The section becomes the CurseForge changelog and the in-game Changelog tab, so write it for players: short, plain bullets about what they'll notice, no code names. `tools/check.sh` fails if `Changelog.lua` is out of date. Work in progress goes under `## Unreleased`, which the game doesn't show.
2. Try `tools/release.sh x.y.z --dry-run`. It runs the checks, finds the CurseForge game version that matches the toc's `## Interface`, and shows what it would upload, without changing anything.
3. `tools/release.sh x.y.z` (add `--beta` or `--alpha` for a test build) bumps `## Version` in the toc, commits, tags `vx.y.z`, pushes to GitHub, builds the zip with `tools/package.sh` and uploads it to CurseForge. CurseForge reviews the file before it goes live.
4. If the upload fails after the push, fix the cause and run `tools/release.sh x.y.z --upload-only`.
   After the upload it comments "Fixed in x.y.z." on every issue a commit since the last tag `Fixes`, names their CurseForge threads, and says when `docs/CURSEFORGE.md` changed.

Day-to-day helpers: `tools/check.sh --quiet` (failures, warnings and counts only), `tools/commit.sh "subject" [issue...]` (quiet check, commit with `Fixes #N`, deploy, issues to `in-game-test`), `tools/inbox.sh [--mark]` (new GitHub and CurseForge feedback), `tools/issue.sh <kind> <CurseForge post id> "title"`, `tools/label.sh <stage> <issue...>`, `tools/cf_comments.sh` (all CurseForge comments as JSON).

The script needs the CurseForge API token in `~/.config/cff/curseforge-token` (readable only by you, never in the repository) and `## X-Curse-Project-ID` in the toc.

`tools/package.sh [ref]` builds the zip on its own: `dist/CraftingAndFarmingForever-<version>.zip`, one `CraftingAndFarmingForever` folder with the toc, the `.lua` files, `LICENSE` and `Media`. GitHub's "Download ZIP" is rejected by CurseForge, because its folder is named `CraftingAndFarmingForever-main` and holds the whole repository.

The add-on is All Rights Reserved (`LICENSE`, chosen 2026-11-08). The license goes into the game folder and the release zip with the code. Pull requests from others are merged without a separate written agreement (the user's choice, 2026-11-22); credit the contributor in the changelog and the README's Credits.

Before making the repository public:

- check that the name isn't taken on CurseForge and Wago;
- keep `THIRD-PARTY-NOTICES.md` and the README credits current when a dependency or data source changes.

AllTheThings licensing was checked on 2026-11-08: its GitHub repository carries only the MIT `LICENSE`. The packaged add-on also has a `LICENSE.txt` reading "All Rights Reserved unless otherwise explicitly stated", and the MIT `LICENSE` is that explicit statement. The author, Crieve, added the MIT `LICENSE` on 2026-02-16 and deleted the old All Rights Reserved file a minute later (commits `0f35cf3` and `90067a4`). AllTheThings' CurseForge page may still show All Rights Reserved; the repository is the current statement. The vendor seed prices in `Data.lua` were replaced on 2026-11-08 with prices seen at the game's merchants, because CraftProfit, their earlier source, changed from MIT to All Rights Reserved.

## Feedback inbox

`tools/inbox.sh [--since ISO8601] [--mark]` lists GitHub issues, pull requests and comments by others, and CurseForge comment threads (from the website's JSON endpoint), since the last inbox (read-only; `--mark` remembers the time in `~/.config/cff/inbox-last`). Issue forms and the pull request template are in `.github/`. Every request, including ones from CurseForge comments, gets a GitHub issue with a stage label: `needs-info`, `planned`, `in-game-test`, `next-release`, `declined`.
