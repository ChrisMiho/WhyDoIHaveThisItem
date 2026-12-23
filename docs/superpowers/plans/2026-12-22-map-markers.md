# Map and Minimap Markers Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Numbered, theme-colored pins on the world map and minimap for the quests in the log and for the blue and yellow quest items the player holds, off by default, announced once by a popup.

**Architecture:** `Steps.lua` already turns a quest's next step into database spots; it is widened to return every unfinished objective. A new data file (`MapSpots.lua`) turns the log and the held items into a thinned, merged list of pins with no drawing in it, so it is fully testable against the mock. A second new file (`MapPins.lua`) draws that list through the embedded HereBeDragons library, using three white shape images tinted by new theme slots. A third (`News.lua`) is the once-only popup.

**Tech Stack:** Lua 5.1, WoW Forever client (Interface 16001), HereBeDragons-2.0 and HereBeDragons-Pins-2.0 (with LibStub and CallbackHandler-1.0), QuestieDB, Python 3 for the art script, luacheck, the repo's own mock (`scripts/mock.lua`).

**Spec:** `docs/superpowers/specs/2026-12-22-map-markers-design.md`. Read it, `CLAUDE.md` and `docs/PRD.md` before starting.

## Global Constraints

- Every event handler, hook, timer, script and slash command goes through `ns.Safe()`.
- Pass anything read from the game through `ns.Secret()` before using it as a key, in a comparison or in string functions.
- Write no field onto a Blizzard frame. Pins, the popup and their children are the addon's own frames.
- Check that a WoW function exists before calling it; prefer the `C_` version. Add every API read to `read_globals` in `.luacheckrc`.
- A file exports at its end (`ns.X = X`) and a later file imports at its top; a call into a later file goes through `ns` at the call site.
- Both map settings default to **off**. Defaults for old saves go in `ADDON_LOADED` in `src/Init.lua`.
- No pin for a target inside a dungeon. No pin where the database knows no spot. A turn-in pin only when the game says the quest is ready or lists no objectives.
- Mark colors are fixed in every theme: yellow `ffd100`, blue `4da6ff` (light blue `7cc4ff` on a dark pin), gold `?` badge `ffd100`, red bank dot `e0281e`.
- Player-facing wording follows the PRD's "Wording" section: verdict first, plain sentences, no dashes as separators, nothing about destroying.
- Each settings note fits one line, about 32 characters.
- A new file must be listed in `WhyDoIHaveThisItem.toc`. The packager skips untracked files: `git add` every new file before running `scripts/build.sh`. Tell the owner that a full game restart is needed, not `/reload`.
- Do not commit unless the owner has said to commit as you go. Where a task says "Commit", stage the files and commit only with that permission; otherwise leave them staged and say so.
- Before a task is called done: `cmd //c "luacheck.bat ."` shows 0 errors and no new warnings (198 today), and `bash scripts/run_tests.sh` exits 0.
- Nothing here can run the game. Say plainly what is untested in game and what the owner should look at.

## Review Focus

1. QuestieDB missing or still loading: turning the settings on draws nothing and raises nothing; the settings note says the markers need QuestieDB. (Test in Task 5.)
2. The pin library failed to load (a broken install): the addon loads, every other feature works, the map settings are greyed with a note. (Test in Task 4.)
3. A full log (40 quests, several with item objectives dropped by many creatures): the pin list stays under a hard cap and is built off the redraw path. (Test in Task 2.)
4. Two-digit and merged numbers (`12/34`, `12+`) fit the pin at minimap size. (Test in Task 4 for the text; in-game check in Task 7.)
5. A theme or pin style change while pins are shown repaints them without a relog. (Test in Task 4.)

---

### Task 1: The pin library and a test pin (in-game gate)

**Files:**
- Create: `libs/LibStub/LibStub.lua`, `libs/CallbackHandler-1.0/CallbackHandler-1.0.lua`, `libs/HereBeDragons/HereBeDragons-2.0.lua`, `libs/HereBeDragons/HereBeDragons-Pins-2.0.lua`, `libs/HereBeDragons/LICENSE.txt`
- Create: `src/MapPins.lua`
- Modify: `WhyDoIHaveThisItem.toc`, `.luacheckrc`, `.pkgmeta` (nothing to ignore; confirm `libs` ships), `src/Init.lua` (slash command), `scripts/mock.lua`
- Test: `scripts/test_map_pins.lua`

**Interfaces:**
- Produces: `ns.MapLibs() -> HBD, HBDPins | nil` (both libraries through `LibStub`, looked up once, `nil` when either is missing); `ns.TestMapPins() -> number` (pins placed).

- [ ] **Step 1: Vendor the libraries.** Take HereBeDragons from the upstream repository `https://github.com/Nevcairiel/HereBeDragons` at tag `2.18-release` (or the newest release tag), unmodified. Confirm `HereBeDragons-2.0.lua` contains `WOW_PROJECT_CAMELOT`; if the tag lacks it, stop and report. Take `LibStub.lua` and `CallbackHandler-1.0.lua` from the same release package or from `RXPGuides/libs` in the game's AddOns folder, unmodified. Never use Questie's copy: it is a Questie module, not a library.
- [ ] **Step 2: List them in the `.toc`** before `KnownItems.lua`, in the order LibStub, CallbackHandler, HereBeDragons-2.0, HereBeDragons-Pins-2.0. Add `libs/` to `exclude_files` in `.luacheckrc` and `LibStub` to `read_globals`.
- [ ] **Step 3: Give the mock a recording library.** In `scripts/mock.lua` define a global `LibStub(name, silent)` returning, for `"HereBeDragons-Pins-2.0"`, a table whose `AddWorldMapIconMap(self, ref, icon, mapID, x, y, flag)`, `AddMinimapIconMap(self, ref, icon, mapID, x, y, showInParent, floatOnEdge)`, `RemoveAllWorldMapIcons(self, ref)` and `RemoveAllMinimapIcons(self, ref)` append to and clear `env.worldPins` and `env.miniPins` (each entry `{ icon = icon, mapID = mapID, x = x, y = y }`); and a plain table for `"HereBeDragons-2.0"`. Setting `env.noMapLibs = true` makes `LibStub` return `nil` for both.
- [ ] **Step 4: Write the failing test** `scripts/test_map_pins.lua`, following the header of `scripts/test_pinned.lua`:

```lua
env.ok("libraries found", ns.MapLibs() ~= nil)
local placed = ns.TestMapPins()
-- the mock log has quests 100 and 101; quest 100's next step is known (Bear Keeper or Angry Bear on map 198)
env.ok("a test pin per quest with a known next step", placed >= 1 and #env.worldPins == placed and #env.miniPins == placed)
env.ok("on the quest's map, in 0..1 coordinates", env.worldPins[1].mapID == 198 and env.worldPins[1].x <= 1 and env.worldPins[1].y <= 1)
SlashCmdList.WHYDOIHAVETHISITEM("map test")
env.ok("the command says how many", env.printed[#env.printed]:find("test pin"))
```

- [ ] **Step 5: Run it and see it fail.** Run: `bash scripts/run_tests.sh`. Expected: `FAILED: scripts/test_map_pins.lua`.
- [ ] **Step 6: Implement `src/MapPins.lua`** (listed in the `.toc` after `src/Pinned.lua`): `MapLibs()` as above; `TestMapPins()` removes every icon of this addon, then for each quest in `ns.db.slots` calls `ns.NextStep(slot.id)` and, where it returns a place, adds one plain icon (a 20 by 20 frame with the game's `Interface\\Minimap\\ObjectIcons` or any stock texture) at `place.mapID, place.x / 100, place.y / 100` on both the world map and the minimap. In `src/Init.lua`, `/why map test` calls it and prints `"<n> test pins placed. Open the map to check them."` (singular for one).
- [ ] **Step 7: Run the checks.** `bash scripts/run_tests.sh` exits 0; luacheck shows 0 errors, 198 warnings.
- [ ] **Step 8: Build and hand to the owner.** `git add libs src/MapPins.lua scripts/test_map_pins.lua`, run `scripts/build.sh`. Tell the owner: restart the game fully, keep Questie on for comparison, type `/why map test`, and check in two or three outdoor zones and one city that each test pin sits on the same spot as Questie's icon for that quest on the world map, and appears on the minimap when near. **Stop here for their answer before Task 4.** Tasks 2 and 3 do not touch the library and may proceed.
- [ ] **Step 9: Commit** (with permission): `Map pins: the pin library and a test pin`.

If the owner reports pins in the wrong place, compare `Questie/Libs/HereBeDragons/HereBeDragons-2.0.lua` (GPL, like this addon) with upstream for the Forever calibration and report the difference before changing anything.

---

### Task 2: Spots for the quests in the log

**Files:**
- Modify: `src/Steps.lua` (widen, keep `NextStep` and `ShowOnMap` behaving as they do)
- Create: `src/MapSpots.lua` (in the `.toc` after `src/Checklist.lua`: Task 3 needs `ns.CountBags` from `src/Bags.lua`)
- Modify: `scripts/mock.lua` (more quests), `WhyDoIHaveThisItem.toc`
- Test: `scripts/test_map_spots.lua`

**Interfaces:**
- Produces from `src/Steps.lua`:
  - `ns.ObjectiveSpots(questID) -> { { spots = { spot, ... }, text = string|nil }, ... }`: one entry for **each** unfinished objective the database can place, in the game's order. A `spot` is `{ name = string|nil, areaID = number, x = number, y = number }` as today.
  - `ns.TurnInSpots(questID) -> { spot, ... }` and `ns.StartSpots(questID) -> { spot, ... }` (from the database's `finishedBy` and `startedBy`: NPCs in `[1]`, else objects in `[2]`).
  - `ns.PlaceSpot(spot) -> { mapID = number, x = number, y = number, name = string|nil } | nil`: `x` and `y` in 0 to 100 as stored; `nil` when the area is inside a dungeon or has no map.
- Produces from `src/MapSpots.lua`:
  - `ns.MapSpots() -> { pin, ... }` where a `pin` is
    `{ mapID, x, y, kind = "objective"|"turnin", numbers = { n, ... } (ascending), ready = boolean, lines = { string, ... } }`.
    `lines` are the tooltip's lines after its title, one per quest on the pin.
  - `ns.PinLabel(pin) -> string`: `"7"`, `"3/7"`, `"3+"` for more than two numbers; `"!"` for an item pin (Task 3).
  - Constants at the top of the file: `MERGE = 3` (two spots of the same target on the same map closer than this many map percent become one pin, at the first one's place), `SAME_SPOT = 1` (pins of different quests closer than this merge into one pin), `PER_OBJECTIVE = 12` (most pins one objective may add, the ones kept spread evenly through the list), `MAX_PINS = 400`.

- [ ] **Step 1: Extend the mock database** with what the tests need, keeping quests 100 and 101 as they are: quest 102 "Two Things" in the log with two unfinished objectives (kill NPC 7001, use object 8001 at area 616 `{ 70, 70 }`); quest 103 "Ready One" in the log, complete, `finishedBy = { { 7100 } }` (the same Bear Keeper quest 100 hands in to); quest 104 "Deep One" in the log whose only objective NPC is 7200 (area 1583, a dungeon in the mock's zone table); NPC 7300 "Many Wolves" with 60 spawns spread over area 616 and a quest 105 in the log that kills it.
- [ ] **Step 2: Write the failing tests** in `scripts/test_map_spots.lua`:

```lua
local pins = ns.MapSpots()
local function Find(kind, n) for _, p in ipairs(pins) do if p.kind == kind and tContains(p.numbers, n) then return p end end end
env.ok("every unfinished objective gets pins, not only the first", #ns.ObjectiveSpots(102) == 2)
env.ok("nearby spawns of one target merge", (function() local c = 0 for _, p in ipairs(pins) do if p.kind == "objective" and p.numbers[1] == N100 and #p.numbers == 1 then c = c + 1 end end return c == 1 end)())
env.ok("a ready quest gets a turn-in pin", Find("turnin", N103) ~= nil and Find("turnin", N103).ready == true)
env.ok("a quest that is not ready gets no turn-in pin", Find("turnin", N100) == nil)
env.ok("a dungeon target gets no pin at all", Find("objective", N104) == nil and Find("turnin", N104) == nil)
env.ok("one objective adds at most PER_OBJECTIVE pins", CountFor(N105) <= 12)
env.ok("label for one, two and more quests", ns.PinLabel({ numbers = { 7 } }) == "7" and ns.PinLabel({ numbers = { 3, 7 } }) == "3/7" and ns.PinLabel({ numbers = { 3, 7, 9 } }) == "3+")
env.ok("pins on one spot become one pin, listing every quest", MergedAtKeeper().numbers[2] ~= nil and #MergedAtKeeper().lines >= 2)
env.ok("never more than MAX_PINS", #pins <= 400)
env.ok("ShowOnMap still pins the next step", ns.ShowOnMap(100) == true)
```

`N100` etc. are the quests' numbers read from `ns.slotOf`; `CountFor` and `MergedAtKeeper` are small local helpers in the test (the second makes quest 100 ready too, so two quests share the Bear Keeper). An objective and a turn-in merged on one spot have `ready == true`.
- [ ] **Step 3: Run and see them fail.**
- [ ] **Step 4: Widen `src/Steps.lua`.** `ObjectiveSpots` today returns the first unfinished objective's spots; make it return all of them in the shape above and have `NextStep` use the first entry. Export `TurnInSpots`, add `StartSpots`, and split the dungeon and map lookup out of `Choose` into `PlaceSpot` (which returns `nil` for a dungeon, where `Choose` keeps substituting the entrance for `ShowOnMap`).
- [ ] **Step 5: Implement `src/MapSpots.lua`.** For each slot in `ns.db.slots`: when `ns.QuestIsReady(id)` or the game lists no objectives for it (`C_QuestLog.GetQuestObjectives` returns an empty list), the turn-in spots become `turnin` pins with `ready = true`; otherwise each entry of `ns.ObjectiveSpots(id)` becomes `objective` pins through the thinning above. Then merge pins of different quests that share a map and lie within `SAME_SPOT`. Tooltip lines per quest: `"#7 Blood of the Black Dragon Champion"` then the objective text (`text`, which carries progress as the game writes it) or `"Turn in"`, then the target's name. Cache each quest's unmerged pins keyed by quest ID and a signature of its objectives' finished flags, so an unchanged quest costs nothing on the next call.
- [ ] **Step 6: Run the checks**, then **Commit**: `Map pins: spots for the quests in the log`.

---

### Task 3: Spots for the quest items held

**Files:**
- Modify: `src/MapSpots.lua`, `scripts/mock.lua`
- Test: `scripts/test_map_spots.lua`

**Interfaces:**
- Consumes: `ns.Classify(itemID) -> { kind, quests, starts, chain, ... }`, `ns.CountBags() -> { [itemID] = count }`, `ns.db.bank[itemID]`, `ns.IsMarkable(itemID)`, `ns.StartSpots`, `ns.TurnInSpots`, `ns.KnownEntry(itemID).quests`.
- Produces: `ns.MapSpots(withItems)` now also returns pins with `kind = "again"|"future"`, `numbers = {}`, `bank = boolean` (every copy is in the bank), `faded = boolean`, and `lines` naming the item, `"2 in bags, 3 in bank"`, the quest's title, and when faded what is needed. `withItems` is the "For items you hold" setting; `false` returns only the log's pins.

- [ ] **Step 1: Extend the mock:** a blue item (a repeatable quest 200 with `finishedBy` NPC 7400 at area 616 `{ 30, 30 }`) held in the bags; a yellow item for quest 201 not in the log, `startedBy = { { 7500 } }`, `requiredLevel = 70` (above the mock player's level), held only in the bank; a yellow item whose `startQuest` is quest 202, with `finishedBy` NPC 7600; an item on the hand-picked list with mark `again` and no `quests`.
- [ ] **Step 2: Write the failing tests:**

```lua
env.ok("a blue item is pinned where its quest is handed in", At("again", 30, 30) ~= nil and At("again", 30, 30).bank == false)
env.ok("a yellow item is pinned where its quest starts", Named("future", "7500's name") ~= nil)
env.ok("in the bank only: the bank flag", Named("future", "7500's name").bank == true)
env.ok("a quest above the player's level is faded and says so", Named("future", "7500's name").faded == true and Lines(Named("future", "7500's name")):find("Needs level 70"))
env.ok("an item that starts its quest is pinned at the turn-in", Named("future", "7600's name") ~= nil)
env.ok("no quest ID, no pin", NoPinFor(HANDPICKED_ITEM))
env.ok("the setting off: only the log's pins", (function() for _, p in ipairs(ns.MapSpots(false)) do if p.kind == "again" or p.kind == "future" then return false end end return true end)())
env.ok("a numbered pin wins a shared spot and still lists the item", SharedSpot().kind ~= "again" and Lines(SharedSpot()):find(ITEM_NAME, 1, true))
```

- [ ] **Step 3: Run and see them fail.**
- [ ] **Step 4: Implement.** Walk every item ID in `ns.CountBags()` and `ns.db.bank` that `ns.IsMarkable` accepts and that no quest in the log claims (`ns.Lookup(itemID)` is empty). For `Classify(...).kind == "again"`: each quest in `quests` (or the hand-picked line's `quests`) gives pins at `ns.TurnInSpots`. For `"future"` with `quests`: at `ns.StartSpots(q)`, except the quest equal to `starts`, which goes to `ns.TurnInSpots(q)`. A `chain` result uses its one later quest's start. Same thinning, then the same-spot merge of Task 2; on a shared spot an `objective` or `turnin` pin keeps its kind and gains the item's lines. Faded: `QuestieQuery(db, q, "requiredLevel")` above `UnitLevel("player")` gives `"Needs level N"`; an unfinished quest in `preQuestSingle` gives `"After: <title>"` (`ns.QuestLabel`); neither known means not faded.
- [ ] **Step 5: Run the checks**, then **Commit**: `Map pins: spots for the quest items you hold`.

---

### Task 4: The pin art and drawing (after the owner's answer to Task 1)

**Files:**
- Create: `scripts/make_pins.py`, `media/pin-body.tga`, `media/pin-edge.tga`, `media/pin-badge.tga`
- Modify: `src/Themes.lua`, `src/MapPins.lua`, `scripts/test_themes.lua`, `scripts/mock.lua`
- Test: `scripts/test_map_pins.lua`

**Interfaces:**
- Consumes: `ns.MapSpots(withItems)`, `ns.PinLabel(pin)`, `ns.MapLibs()`, `ns.db.opts.mapWorld`, `mapMinimap`, `mapItems`, `mapStyle` (Task 5 adds the settings; until then read them with these defaults: `false, false, true, "theme"`).
- Produces: `ns.RefreshMapPins()` (throttled redraw, safe to call from anywhere), `ns.PinStyle() -> "light"|"dark"`, `ns.MapPinsAvailable() -> boolean, reason|nil` (`false, "library"` or `false, "database"`).

- [ ] **Step 1: The art script.** `python scripts/make_pins.py` writes three 64 by 64, 32-bit uncompressed TGA files with alpha, white on transparent, antialiased: `pin-body.tga` (a rounded square from (10,6) to (54,46), corner radius 9, with a point down to (32,60)), `pin-edge.tga` (the same outline as a 3 pixel ring), `pin-badge.tga` (a filled circle of radius 20, centered). No dependency beyond the standard library. The script is re-runnable and its output is committed.
- [ ] **Step 2: Theme slots.** Add `PIN_LIGHT_FACE`, `PIN_LIGHT_EDGE`, `PIN_DARK_BODY`, `PIN_DARK_EDGE` to `SLOTS` and every theme with the table in the spec's "The look". In `scripts/test_themes.lua` raise the slot count to 23 and add to the contrast pairs `{ "PIN_LIGHT_EDGE", "PIN_LIGHT_FACE", 4.5 }` (the dark number uses the edge's color family) and `{ "PIN_DARK_EDGE", "PIN_DARK_BODY", 3 }`.
- [ ] **Step 3: Write the failing tests** (append to `scripts/test_map_pins.lua`):

```lua
db.opts.mapWorld, db.opts.mapMinimap = false, false
ns.RefreshMapPins(); env.runTimers()
env.ok("both settings off: no pin anywhere", #env.worldPins == 0 and #env.miniPins == 0)
db.opts.mapWorld = true
ns.RefreshMapPins(); env.runTimers()
env.ok("world map on: pins on the world map only", #env.worldPins > 0 and #env.miniPins == 0)
env.ok("coordinates handed over in 0..1", env.worldPins[1].x <= 1 and env.worldPins[1].y <= 1)
env.ok("match theme: Parchment is light, Night is dark", ns.PinStyle() == "light" and (function() ns.Themes.Set("night") local s = ns.PinStyle() ns.Themes.Set("parchment") return s end)() == "dark")
db.opts.mapStyle = "dark"
env.ok("the setting overrides the theme", ns.PinStyle() == "dark")
env.ok("a style change repaints shown pins without a new draw", Repainted())
env.ok("two-digit and merged labels are set as text", LabelOf(PinWithNumbers(12, 34)) == "12/34")
env.noMapLibs = true
env.ok("without the library: not available, and no error", select(2, ns.MapPinsAvailable()) == "library" and Errors() == 0)
```

- [ ] **Step 4: Run and see them fail.**
- [ ] **Step 5: Implement the drawing in `src/MapPins.lua`.**
  - A pool of pin frames, each with the body, edge and badge textures, a label font string (`GameFontNormalSmall` scaled, heavy, with outline), sized 24 on the world map and 18 on the minimap. Per kind and style: light numbered pin = face `PIN_LIGHT_FACE`, edge `PIN_LIGHT_EDGE`, label in the edge color; light mark pin = face in the mark's color, dark `!`; dark numbered pin = body `PIN_DARK_BODY`, edge `PIN_DARK_EDGE`, label cream `fff4d6` with a black outline; dark mark pin = same body, `!` in the mark's color. `ready` shows the gold badge with `?`; `bank` the red badge; `faded` sets the frame's alpha to 0.5. A label of more than two characters uses a smaller font size so `12/34` fits.
  - `RefreshMapPins` = `ns.Throttle(0.3, "map pins", ...)`: remove this addon's icons, and when a setting is on and `MapPinsAvailable()`, add each pin of `ns.MapSpots(ns.db.opts.mapItems)` with `AddWorldMapIconMap(ref, frame, mapID, x / 100, y / 100)` and `AddMinimapIconMap(ref, frame, mapID, x / 100, y / 100, false, false)`. World map and minimap use separate frames for the same pin.
  - Hover: `GameTooltip` anchored to the pin, the title `ns.PinLabel` plus the first line, then `pin.lines`. Scripts through `Safe`.
  - Redraw on the same occasions as the panel: wrap `ns.RefreshList` the way `src/Pinned.lua` does at its end (`ShareChecklistData`), so one bag read serves all three. Repaint (colors only, no re-adding) from `Themes.Register`.
  - Remove `TestMapPins` and `/why map test`, and their test lines, now that the real pins exist.
- [ ] **Step 6: Run the checks.** `git add media/*.tga scripts/make_pins.py`. Build.
- [ ] **Step 7: Commit**: `Map pins: themed numbered pins on the map and minimap`.

---

### Task 5: Settings and commands

**Files:**
- Modify: `src/Init.lua` (defaults, slash), `src/Window.lua` (`OPTIONS`, the style dropdown, greying), `scripts/test_map_pins.lua`, `README.md`

**Interfaces:**
- Consumes: `ns.SetOption(key, value)`, `ns.RefreshMapPins()`, `ns.MapPinsAvailable()`.
- Produces: `ns.SetMapStyle(style) -> boolean` (`"theme"|"light"|"dark"`, anything else refused); saved options `mapWorld = false`, `mapMinimap = false`, `mapItems = true`, `mapStyle = "theme"`.

- [ ] **Step 1: Write the failing tests:**

```lua
env.ok("an old save gets the defaults: off, off, items on, match theme", fresh.opts.mapWorld == false and fresh.opts.mapMinimap == false and fresh.opts.mapItems == true and fresh.opts.mapStyle == "theme")
SlashCmdList.WHYDOIHAVETHISITEM("map")
env.ok("/why map turns both on", db.opts.mapWorld and db.opts.mapMinimap and env.printed[#env.printed]:find("Map markers"))
SlashCmdList.WHYDOIHAVETHISITEM("map")
env.ok("and both off again", not db.opts.mapWorld and not db.opts.mapMinimap)
SlashCmdList.WHYDOIHAVETHISITEM("map minimap")
env.ok("/why map minimap toggles one", db.opts.mapMinimap and not db.opts.mapWorld)
SlashCmdList.WHYDOIHAVETHISITEM("map style dark")
env.ok("/why map style dark", db.opts.mapStyle == "dark")
SlashCmdList.WHYDOIHAVETHISITEM("map style plaid")
env.ok("an unknown style explains itself", db.opts.mapStyle == "dark" and env.printed[#env.printed]:find("theme, light or dark"))
env.ok("changing a setting redraws the pins", RedrawsAfter(function() ns.SetOption("mapWorld", true) end))
GetLibQuestieDB = nil
env.ok("without QuestieDB: not available, nothing drawn, no error", select(2, ns.MapPinsAvailable()) == "database" and #env.worldPins == 0 and Errors() == 0)
```

- [ ] **Step 2: Run and see them fail.**
- [ ] **Step 3: Implement.** Defaults in the `ADDON_LOADED` table. A new `OPTIONS` group `"Map markers"` between `"Pinned quests"` and `"Minimap"`: `{ "mapWorld", "On the world map", "Pins for your quests." }`, `{ "mapMinimap", "On the minimap", "The same pins, near you." }`, `{ "mapItems", "For items you hold", "Blue and yellow quest items." }`, then a `Skin.Dropdown` "Pin style" with `Match theme`, `Light`, `Dark` (as "Size on items" is built). When `MapPinsAvailable()` is false the three ticks are disabled and the first note reads `"Needs QuestieDB."` or `"The map library did not load."`. `SetOption` for any `map*` key calls `ns.RefreshMapPins()`. Commands: `/why map` (both on, or both off when either is on), `/why map world`, `/why map minimap`, `/why map items`, `/why map style <theme|light|dark>`, each printing one line in the style of `/why pinned`. Add them to the README's command table and to `/why help` if it lists commands.
- [ ] **Step 4: Run the checks**, then **Commit**: `Map pins: settings and commands`.

---

### Task 6: The what's-new popup

**Files:**
- Create: `src/News.lua` (in the `.toc` after `src/MapPins.lua`, before `src/Init.lua`)
- Modify: `src/Init.lua` (default `news` table, the call at login), `WhyDoIHaveThisItem.toc`
- Test: `scripts/test_news.lua`

**Interfaces:**
- Consumes: `Skin.Window`, `Skin.TextButton`, `ns.SetOption`, `ns.OpenWindow` (find how `/why options` opens the drawer on the settings page and reuse it).
- Produces: `ns.ShowNews(updating)`: shows the first entry of the `NEWS` list whose key is not in `ns.db.news`, only when `updating` is true; `ns.NewsWindow()` for the tests. `NEWS` entries: `{ key = string, title = string, lines = { string, ... }, picture = function(parent) | nil, buttons = { { label, onClick }, ... } }`.

- [ ] **Step 1: Write the failing tests** in `scripts/test_news.lua`:

```lua
env.ok("a fresh install sees no popup, and the news counts as seen", FreshInstall().window == nil and FreshInstall().db.news.mapPins == true)
env.ok("an update shows it once", Updating().window:IsShown())
env.ok("Turn on sets both map settings and closes it", Click("Turn on") and db.opts.mapWorld and db.opts.mapMinimap and not ns.NewsWindow():IsShown() and db.news.mapPins == true)
env.ok("it does not come back at the next login", Relog().window == nil or not Relog().window:IsShown())
env.ok("Not now leaves the settings off and counts as seen", NotNow().opts.mapWorld == false and NotNow().news.mapPins == true)
env.ok("in combat it waits for combat to end", InCombat().shownDuring == false and InCombat().shownAfter == true)
```

The helpers load the addon with a saved `seenVersion` (updating) or none (fresh), as `scripts/test_words_shown.lua` does for the QuestieDB warning.
- [ ] **Step 2: Run and see them fail.**
- [ ] **Step 3: Implement.** `ns.db.news` defaults to `{}`; on a fresh install every current key is set to `true` so a later update does not replay old news. `PLAYER_LOGIN` calls `ns.ShowNews(seen ~= VERSION and (type(seen) == "string" or oldSave))` using the values it already computes for the chat line. While `InCombatLockdown()`, wait for `PLAYER_REGEN_ENABLED`. The window is about 340 wide and closes on Escape like the addon's other windows. The entry for the markers:
  - title `"New: map markers"`
  - lines: `"Numbered pins on your map and minimap show where each quest in your log needs you next."`, `"Quest items you hold get a pin too, where they are handed in."`, `"They are off until you turn them on, in the settings under Map markers."`
  - picture: three sample pins drawn with the real pin frames (a number, a number with the `?` badge, a blue `!`)
  - buttons: `"Turn on"` (both map settings on), `"Open settings"` (opens the drawer on the settings page), `"Not now"`. Any button and the close button set `ns.db.news.mapPins = true`.
- [ ] **Step 4: Run the checks.** `git add src/News.lua scripts/test_news.lua`. **Commit**: `A what's-new popup, first for the map markers`.

---

### Task 7: The product document, the smoke test and the hand-over

**Files:**
- Modify: `docs/PRD.md`, `README.md`, `CHANGELOG.md`, `scripts/smoke_test.lua`, `src/Init.lua` (`WHATS_NEW`)

- [ ] **Step 1: Smoke test.** Add a case: with both settings on, the mock log yields at least one numbered pin and no Lua error is printed; with both off, none.
- [ ] **Step 2: PRD.** A "Map markers" section after "Pinned quests" stating every rule in the spec's "What gets a pin" and "The look"; in "Out of scope" replace the last bullet so that markers for quests in the log and items held are in, and quests the player could pick up with no item held stay out; add the pin library to "Where the data comes from"; note in "Known gaps" that pins inside dungeons and for Forever's thin quests are missing.
- [ ] **Step 3: README and changelog.** A "Map markers" part in the README (what a pin shows, the four settings, the commands). Under `## [Unreleased]` in `CHANGELOG.md`: the markers, the pin style setting, the popup. Set `WHATS_NEW` in `src/Init.lua` to name the markers.
- [ ] **Step 4: Run the checks and build.**
- [ ] **Step 5: Tell the owner** what is untested in game and what to look at: restart the game; `/why map`; pins on the zone map and the minimap for several quests; a quest becoming ready swaps its pins for one `?` pin; two quests at one NPC show `3/7`; a blue item in the bank shows a blue `!` pin with the red dot; hover text; each theme and both pin styles; the popup on a character that had the addon before. Ask for `/why dump` if anything is off. Say that the CurseForge text and images in `curseforge/` are now stale.
- [ ] **Step 6: Commit**: `Map markers: product document, README and changelog`.
