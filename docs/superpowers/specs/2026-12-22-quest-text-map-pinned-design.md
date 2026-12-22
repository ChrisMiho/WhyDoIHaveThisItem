# Quest text, Show on map, and Pinned quests

Owner's request, 2026-12-22. Answers to the four questions asked that day are
marked *(owner)*; everything else marked *(builder's call)* can be changed.

## Why

The owner keeps running to the wrong place. Last night's case: the quest in
the log was **"Ascension..."** (6601). Its text says to find Rexxar and show
him the Dull Drakefire Amulet; its turn-in NPC in QuestieDB is Rexxar (10182),
spawned in Desolace at 55.3, 68.5. The *next* quest, "Blood of the Black
Dragon Champion" (6602), is the UBRS one. The owner went to UBRS. The data was
right; the step got confused. The owner also keeps leaving with items still in
the bank.

So the addon grows from "why do I have this item" into a companion for the
quests you are on: what the quest actually says, where its next step is, and
an always-visible reminder for the quests that matter most (Onyxia
attunement) of whether their items are on you.

## Goals

1. **Quest text** on every quest row of the checklist, behind a button,
   collapsed until clicked.
2. **Show on map**: a button that puts a pin on the world map at the quest's
   *next* step, and opens the map there.
3. **Pinned quests**: a small panel that stays on screen with the quests the
   player pinned, each showing at a glance whether its items are on you, in
   the bank, or still to get. A pinned quest follows its chain.

## Non-goals

- No arrows, routes or distance. One pin, the game's own.
- No guidance for quests not in the log (where to pick a quest up). Questie
  does that.
- No attunement step tracking beyond the quests the player pins (Attune does
  that).
- No new item rules or marks: the three standing rules are untouched. The
  panel and pin never move or destroy anything; the panel's Take buttons are
  the checklist's, at the bank, on the player's click.

## Anti-goals

- A pin that points somewhere confidently wrong with no way to tell. The quest
  text sits one click away, and the chat line says what the pin is for.
- An ornament that nags: no sounds, no flashing, nothing in chat on its own.
- Any Lua error in the player's face (every new handler through `Safe()`).

## 1. Quest text *(owner: objective + story)*

- A small icon button on each quest row in the checklist, right side, left of
  "Ready to turn in". Tooltip "Quest text".
- Clicking it opens, under the quest's title and above its items:
  1. the short objective ("Seek out Rexxar..."), in the text color, wrapped;
  2. the story text below it, muted, wrapped.
  Clicking again closes it. Which quests are open is remembered for the session
  only *(builder's call)*.
- Source, in order: the game's own `GetQuestLogQuestText(logIndex)` (index from
  `C_QuestLog.GetLogIndexForQuestID`), which returns description and
  objectives; when the game gives nothing, QuestieDB's `objectivesText`
  (quest field 8, a list of lines) as the objective with no story. Both pass
  through `Secret()`. Neither available: "No quest text yet."
- The text is the game's, so it stays right when the map data is wrong.

## 2. Show on map *(owner: next step)*

- A second icon button on each quest row, beside the text button. Tooltip
  "Show on map".
- **Which step:**
  - The quest is ready to turn in (`C_QuestLog.IsComplete`), or has no
    objectives: the **turn-in NPC** (QuestieDB `finishedBy`, field 3: NPCs
    first, then objects).
  - Otherwise the **first unfinished objective** in the game's order
    (`C_QuestLog.GetQuestObjectives`, `finished == false`), matched to the
    database's objectives (field 10: creatures, objects, items; field 29,
    extra objectives, with its own spawn list). A creature or object: its
    spawns. An item: what drops it (item `npcDrops`, then `objectDrops`).
    *(builder's call: when the game's objectives and the database's do not
    line up by count or type, use the first unfinished database objective
    whose target has spawns.)*
  - Nothing usable: the quest's zone (field 17) is opened on the map without
    a pin.
- **Which spawn** *(builder's call)*: spawns in the zone the player stands in
  first; else the zone with the most spawns of that target; within the zone,
  the first listed spawn.
- **Where:** QuestieDB spawns are by area ID; the area ID becomes a map ID
  through Questie's zone table, which QuestieDB ships:
  `lib.Support.Get("ZoneDB").private.areaIdToUiMapId` and `...Override` (each
  may be a `return {...}` string to load once). A target inside a dungeon
  (an area ID with no map the game can pin, `C_Map.CanSetUserWaypointOnMap`
  false): open the map on the dungeon's outside zone *(builder's call: use the
  override table, which maps dungeon areas to their pre-entrance map)* and say
  "inside <dungeon>" in chat.
- **The pin:** `C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map,
  x/100, y/100))`, then `C_SuperTrack.SetSuperTrackedUserWaypoint(true)`, then
  `OpenWorldMap(map)` (or `WorldMapFrame:SetMapID`). Each call checked for
  before use. This replaces any user waypoint the player had: the game allows
  one.
- **Chat:** one line saying what the pin is: "Map pin: Rexxar, Desolace ·
  turn in" / "Map pin: Black Dragonspawn, inside Blackrock Spire · 3/20 Black
  Dragonspawn Eye". Nothing found: "No map spot known for this quest." 
- Forever's own quests (above 90000) use the same path; their data is thin, so
  the "no spot" line will show more often there. That is honest.

## 3. Pinned quests *(owner: one panel, a line per quest; follows the chain)*

- **Pinning:** a third icon button on each quest row in the checklist, "Pin to
  screen" / "Unpin". `/why pinned` shows or hides the panel. A setting under a
  new "Pinned quests" heading turns the panel off; pins are kept while it is
  off. *(builder's call: the name "Pinned quests". "Tracker" is taken by the
  Questie tracker option and `/why tracker`.)*
- **Saved:** per character, `ns.db.pinned` (questID -> true) and
  `ns.db.pinWindow` (position, width, height, collapsed lines), defaulted in
  `ADDON_LOADED`.
- **Following the chain:** when a pinned quest leaves the log *turned in*, the
  quests that follow it (`nextQuestInChain`, and `ns.followers`) are
  remembered as `ns.db.pinNext` (questID -> true). When one of them enters the
  log it becomes pinned, and the rest of that set is dropped. A pinned quest
  that leaves the log *abandoned* is unpinned. The decision is made where Sync
  already frees a quest's spot (it knows turned in or abandoned).
- **The panel:** small, movable, resizable, themed like the window, not closed
  by Escape (it is an ornament), its own strata below the checklist
  *(builder's call: MEDIUM)*. A slim title bar "Pinned quests" with a collapse
  chevron. Hidden when nothing is pinned. One line per pinned quest:
  - its number chip, its title, and one status chip on the right, the first
    that applies:
    - `Ready to turn in` (green, as in the checklist);
    - `N in bank` (red), the count of the quest's items in the bank;
    - `N to get` (gold), items still missing;
    - `All on you` (green), every item in the bags;
    - `No items` (muted).
  - clicking a line opens it: the same item rows as the checklist (icon, name,
    progress, "in bank" chip that is a Take button while the bank is open,
    where to get it) plus the quest's text and map buttons. Clicking again
    closes it. Open lines are remembered in `pinWindow`.
- **Data:** the panel reads the same rows `ChecklistData()` builds (one row per
  quest with its items), picked by quest ID. No second set of rules.
- **Redraws:** whenever the checklist would (`ns.RefreshList`), plus on
  BAG_UPDATE_DELAYED via the same path.

## Approaches considered

- **Map pin source.** (a) QuestieDB spawn data, next step *(chosen by owner)*;
  (b) open the map to the zone named in the text, no pin: safe but vague;
  (c) always the turn-in NPC: wrong for most quests mid-way. (a) uses the same
  data as Questie, so a database error shows up in both; the quest text and
  the chat line are the guard.
- **Pinned display.** (a) one panel, a line per quest *(chosen by owner)*;
  (b) one floating box per quest: more to place, more clutter.
- **Chain.** (a) follow the chain *(chosen by owner)*; (b) drop the pin on
  turn-in.
- **Where the panel's rows come from.** (a) reuse `ChecklistData` and the item
  row painter in ChecklistView *(builder's call)*; (b) a separate computation:
  two places to keep in step, rejected.

## Code layout *(builder's call)*

- `src/Steps.lua` (after `Database.lua`): `QuestText(questID)` -> objective,
  story; `NextStep(questID)` -> { name, mapID, x, y, zone, inside, why } or
  nil; `ShowOnMap(questID)`. Pure lookups apart from ShowOnMap.
- `src/ChecklistView.lua`: the three row buttons, the text lines, and
  `RenderPinned(parent, width, rows)` reusing `PlaceItem`.
- `src/Pinned.lua` (after `Window.lua`): pin state, chain following, the panel.
- `Init.lua`: defaults, `/why pinned`, `/why help` line.
- New files go in the `.toc`; the player needs a full restart, not `/reload`.
- `.luacheckrc`: every new API (`GetQuestLogQuestText`, `UiMapPoint`,
  `C_SuperTrack`, `OpenWorldMap`, `WorldMapFrame`...).

## Tests

Smoke-level, in the mock: quest text from the log and from the database;
NextStep for a ready quest (turn-in NPC), an unfinished item objective (the
dropper's spawn) and a quest with nothing (zone only); ShowOnMap calls the
waypoint API; pin/unpin; chain follow on turn-in; unpin on abandon; panel
status chips; old saves without `pinned` still load.

## Left to check in game

Everything visual and every API above: Nothing here can run the game.
