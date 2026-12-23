# Map and minimap markers: design

Date: 2026-12-22. Status: waiting for the owner's approval.

## Intent

The owner wants to uninstall Questie and quest with this addon alone. The
Tracked quests panel has replaced Questie's tracker for them. What is missing
is the map: where to go for the quests in the log, and where to hand in the
quest items they are carrying or left in the bank.

The markers are the addon's own art, a numbered pin, and follow the window
theme. The number on a pin is the same number that is stamped on the quest's
items, shown in the quest log and on the panel. That tie is the point: the
map answers "where", in the same words the bags answer "why".

## Goals

- A pin on the world map and on the minimap for every place a quest in the
  log needs the player next.
- A pin on the NPC who takes or gives the quest for a quest item the player
  holds, in bags or bank, that carries a blue `!` or a yellow `!`.
- Pins that are easy to read at real size on any terrain, in all five themes.
- Off by default. A player who did not ask for markers never sees one.
- A popup, shown once, that tells players who update that the feature exists
  and where to turn it on.

## Non-goals

- Pins for quests the player could pick up and holds no item for. That is the
  larger "replace all of Questie" step and stays out of scope.
- Routes, arrows, distance, or an order to do things in.
- Pins on dungeon entrances. A target inside a dungeon gets no pin. (The
  owner: "I don't think we need to mark the doors, but we'll see what Questie
  takes when I turn it off." Revisit after they have played without Questie.)
- The panel's collapse button. The owner asked for it in the same breath; it
  was built separately on 2026-12-22 and is not part of this design.
- Reorganising the settings drawer. The owner noted it is getting long; that
  is its own piece of work, proposed separately.
- Changing what any mark on an item means, or which items get one.

## Anti-goals

- A map buried in pins. A creature with a hundred spawn points must not
  become a hundred pins.
- A Lua error in the player's face, a tainted map, or a slower game. Every
  entry point goes through `Safe()`; nothing is written onto Blizzard frames;
  nothing is recomputed per frame.
- A pin that sends the player somewhere wrong with confidence. Where the
  database does not know a spot, there is no pin. (Changed the same day: see
  "Remembered spots". A spot the player has stood on may stand in, and says
  so.)

## What gets a pin

Decided with the owner unless marked "builder's call".

| Pin | When | Where | Shows |
|---|---|---|---|
| Objective | A quest in the log has an unfinished objective the database can place | The creature, the object, or what drops or holds the item (the spots `Steps.lua` already finds) | The quest's number |
| Turn-in | A quest in the log is ready by the game's own word, or the game lists no objectives for it | The quest's turn-in NPC or object | The quest's number, with a gold `?` badge |
| Repeatable hand-in | An item in bags or bank classifies as `again` (blue `!`) and a quest is known for it | That quest's turn-in NPC or object | A blue `!` |
| Quest for an item held | An item in bags or bank classifies as `future` (yellow `!`) and a quest is known for it | Where that quest starts; when the item itself starts the quest, where the quest is turned in | A yellow `!` |
| In bank (quest in the log) | Any quest on an objective or turn-in pin has one of its items in the bank | Same spot | The same pin with the banker icon badge, and in the tooltip a line per item ("Gromsblood: 6 in bank") |
| In bank (item held) | Either of the two item pins, when every copy of the item is in the bank | Same spot | The same pin with the banker icon badge |

Rules:

- **Every quest in the log**, not only tracked or pinned ones. (Owner's choice.)
- **All unfinished objectives** of a quest get pins, not only the first one.
  `Steps.lua` today stops at the first; it needs a form that returns each.
- **A turn-in pin never guesses.** A quest whose remaining objectives are
  inside a dungeon, or unknown to the database (common for Forever's own
  quests, IDs above 90000), gets no pin at all until the game says it is
  ready. A `?` on a quest that cannot be handed in yet would send the player
  somewhere for nothing. (My call, from the anti-goals.)
- **Several pins on one spot become one pin.** Three quests handed in to the
  same NPC, or two quests at one camp, show one pin with the numbers as an
  item with two quests shows them: `3/7`, and `3+` for more than two. The
  tooltip lists every quest. An objective and a turn-in on the same spot show
  the `?` badge. A numbered pin wins over an item pin on the same spot, and
  the tooltip still lists the item. (My call: it is the commonest case on a
  real map, and the items already set the rule.)
- **An item with several quests** gets a pin for each quest that has a spot,
  through the same thinning as everything else. A yellow item kept because a
  later quest of its chain is still to do gets its pin where that later quest
  starts. (My call.)
- **A yellow pin for a quest the player cannot start yet is drawn faded.**
  The addon's "open" does not check level or earlier quests. Where the
  database gives a required level above the player's, or a prerequisite quest
  that is not finished, the pin is drawn at reduced strength and its tooltip
  says what is needed ("Needs level 58", "After: The Great Ezra Grimm"). With
  no such data the pin is drawn normally. (My call: the player still learns
  where the item goes, and is not sent there in vain.)
- **Item pins need a quest ID.** An item kept by a hand-picked line with no
  `quests`, or a yellow leftover with only the addon's own memory of it, gets
  a pin only when a quest ID is known. No ID, no pin.
- **Pins follow the log and the bags.** An objective completes and its pins
  go; a quest becomes ready and its turn-in pin appears; an item is handed in
  and its pin goes. Recomputed on the events the checklist already redraws
  on, throttled, never per frame.
- **Spots are thinned.** Nearby spawn points of the same target merge into
  one pin. The merge distance and the most pins per objective are the
  builder's call; start from what reads well on a zone map (Questie clusters
  the same way and is installed for reference).
- **Hovering a pin** shows a tooltip: the quest's number and title, the
  objective with progress ("Plagued Flesh Sample: 12/20") or "Turn in", and
  the NPC or object's name. For an item pin: the item, how many are in bags
  and in bank, and the quest.
- **Which maps:** the zone map the spot is on, and the minimap when the
  player is near. Not continent or world maps. No pins that stick to the
  minimap's edge. (Builder's call, to keep the map clean; easy to change.)
- **A click on a pin does nothing in this version.** (My call: the owner
  asked for markers, not interactions.)

The banker badge replaced a red dot and was extended to quests in the log at
the owner's request. The pin does not move to a bank: it still shows where the
quest needs the player, also when the bank already holds everything needed.

## Remembered spots

Added 2026-12-22, after the owner uninstalled Questie and turned in a Forever
weekly, "In Demand - Plague Records" (96087), with no marker anywhere: the
quest is in no database. For Forever's own quests that is the common case, so
the rule "no spot in the database, no pin" left the owner without the markers
they rely on. Decided with the owner unless marked "my call".

- **Remember** the player's map, position and the name of the NPC or object
  talked to, when a quest is accepted and when it is turned in, per quest ID.
- **Only with someone to talk to** (my call). A shared quest or one started
  from an item has no giver at the player's feet; nothing is remembered. Nor
  when the position is missing (a dungeon) or secret.
- **Account-wide** (owner's choice), in a new saved variable
  `WhyDoIHaveThisItemPlaces`, each spot with the faction that saw it. The 500
  quests seen most recently are kept (my call).
- **The database always wins.** Memory only gives a turn-in pin, for a quest
  that is ready, when the database gives no turn-in spot. Still no pin for a
  quest that is not ready.
- **Remembered turn-in:** the turn-in pin there; tooltip "Where you turned
  this in last time".
- **Pick-up spot only:** the pin there (owner: fine, "but we need to place a
  warning so people know they should look up the quest because data is
  incomplete"). Tooltip: "Picked up here", then the warning "Turn-in spot
  unknown. Look this quest up."
- **Same look** as a database pin; the tooltip tells (owner's choice).
- **Self-cleanup** (owner asked: "if we have this list get created, and then
  its eventually found in the questie list, can we have it self cleanup?").
  Once the database knows a step: one database spot and ours agrees (same
  map, within five map percent), ours is dropped; several database spots (a
  path, as with Rexxar), ours is dropped however far, distance logged; one
  database spot and ours is elsewhere, the database's is drawn (owner's
  choice), ours is kept and the disagreement is logged for `/why dump`.
- **A walker the database does not know:** the last three spots per quest
  step are kept, each gets a marker, and the words say they are only where
  the player turned the quest in before. (The owner approved this in the
  session that proposed the work; the cap of three is my call.)
- **Show on map** uses the same memory and says the same words in chat.

Approaches considered:

1. *Remember the player's own visits (chosen).* No data to ship, right for
   exactly the quests the player repeats, and it fits the addon's existing
   "own memory" that fills in where the database knows nothing.
2. *A hand-picked list of spots for Forever's quests*, like `KnownItems.lua`.
   Works on the first visit, but someone has to collect and keep it; the
   owner's own play would be the only source. Can be added later on top.
3. *Read spots from other installed addons.* None of them knows 96087.

How it is built (my calls): a new `src/Places.lua` holds the memory and is
loaded before `Steps.lua`. Who is being talked to is noted when the quest
window opens (`QUEST_DETAIL`, `QUEST_PROGRESS`, `QUEST_COMPLETE`) and
dropped shortly after it closes (`QUEST_FINISHED`), because the window may
already be closing when the accept or turn-in event arrives.

## The look

Settled with the owner over three rounds of mockups (kept in
`.superpowers/brainstorm/`, the scripts that drew them in the session's
scratchpad).

- **One shape for every theme:** a rounded square with a point at the bottom
  that marks the spot. The owner chose this over an emblem per theme and over
  bare glyphs.
- **Two color treatments,** both of which the owner liked:
  - *Light:* a pale face, a strong edge in the theme's color, a dark number.
    For a mark pin the face is the mark's own color (yellow or blue) with a
    dark `!`.
  - *Dark:* the theme's dark title-bar color as the body, the theme's edge,
    a cream number with a thin black outline. A mark pin keeps the dark body
    and shows its `!` in yellow or light blue.
- **Pin style setting:** Match theme (the default), Light, Dark. Match theme
  gives Parchment the light pin and Stone, Night, Horde and Alliance the dark
  pin, so a pin looks like a piece of its theme's window.
- **Numbers are one ink**, not the per-quest color the list's chips use. The
  per-quest colors were hard to read on a small dark pin (owner's feedback).
- **Heavy digits.** One or two digits must read at about 24 pixels on the
  world map and 18 on the minimap. A quest number can be 1 to 40.
- **Mark colors keep their meaning in every theme**, as everywhere else in
  the addon: yellow `!`, blue `!`, gold `?` badge.
- **The bank badge** is the game's banker icon, untinted, the same one the
  quest log puts under a quest's number. It sits top left, so that a pin can
  have it and the `?` badge together.
- Approximate colors from the mockups, to tune in game:

  | Theme | Light face | Light edge | Dark body | Dark edge |
  |---|---|---|---|---|
  | Parchment | `ecdcb2` | `5a3a18` | `3a2612` | `d2bc90` |
  | Stone | `dcd6c8` | `8a6d2a` | `141210` | `c9a24a` |
  | Night | `dcd6f4` | `4a4270` | `0b0a14` | `9c88e8` |
  | Horde | `eed9c0` | `8a1a12` | `3a0d0a` | `c0281e` |
  | Alliance | `dfe7f6` | `1b2d55` | `0a1428` | `b8902e` |

  They belong in `Themes.lua` as new slots, with the contrast test extended
  to them, like `SECTION`.

## Settings

A new "Map markers" group in the settings drawer:

- **On the world map**: off by default.
- **On the minimap**: off by default.
- **For items you hold**: on by default; only matters while one of the two
  above is on. Turns the blue and yellow item pins off for a player who wants
  only their log's quests. (My call: a bank full of kept quest items could
  otherwise add many pins.)
- **Pin style**: Match theme, Light, Dark.

A slash command for each, in the style of `/why pinned` (`/why map`, the
exact words are the builder's call). Old saves get the defaults in
`ADDON_LOADED`.

## The popup

The owner asked for a popup that tells players about the feature and where
to find it.

- Shown once per character, on the first login after updating to the version
  that brings the markers. Not on a fresh install. Never in combat: it waits.
- A small themed window (`Skin.Window`): a title, a picture of the pins, two
  or three plain lines on what they show, and where the setting is.
- Three buttons: **Turn on** (both map settings on), **Open settings** (the
  drawer, at the Map markers group), **Not now**. Any of them, or the close
  button, counts as seen.
- Built to be reused: a later feature adds an entry (a key, its text, its
  buttons) and gets the same once-only popup. What has been seen is saved per
  character, defaulted for old saves.
- The one-line "Updated to ..." message in chat stays as it is.

## Approaches

**Drawing the pins**

1. *Embed upstream HereBeDragons 2.0 and its Pins library (chosen).* It turns
   a zone coordinate into a position on the world map and the minimap,
   handles minimap rotation and zoom, and its current release has a branch
   for this client (`WOW_PROJECT_CAMELOT`). RXPGuides and WhatsTraining ship
   the same copy and run here. Cost: three library folders (LibStub,
   CallbackHandler, HereBeDragons) and new `.toc` lines.
2. *The addon's own pin code on the game's map canvas.* No dependency, but it
   means redoing the minimap math and living with the map's taint rules
   alone. Dropped: more code, more risk, nothing gained.
3. *Questie's copy of the library.* It has extra fixes for this client, but
   it is a Questie module, not a shared library, and goes away with Questie.
   Dropped: removing Questie is the whole point.

**The art**

1. *A few white shapes, tinted in game (chosen).* The pin's body, its edge
   and the badge circle ship as small image files drawn by a script in
   `scripts/`. The game tints them with the theme's colors, and the number or
   mark is drawn as text on top. A new theme or a color change needs no new
   art.
2. *A finished image per theme and kind.* Allows hand-drawn detail, but it is
   dozens of files and every tweak means redrawing them. Dropped; can be
   revisited for one theme if the owner supplies art.

## Constraints

- The three rules in `CLAUDE.md`: nothing is destroyed or moved; no new `X`;
  no Lua error reaches the player.
- Values read from the game may be secret: `Secret()` before using them.
- Pins are the addon's own frames. Nothing is written onto Blizzard frames.
- New files go in the `.toc`; the game needs a full restart to see them, and
  the owner must be told.
- Every API read goes in `.luacheckrc`; a smoke-test case for each new rule.
- Without QuestieDB there are no spots: the settings say so, and no pin is
  drawn.
- The PRD changes in the same change: "Out of scope" (markers for quests in
  the log and items held are now in), a "Map markers" section, the data
  table, and the Pinned quests wording where it mentions Questie.
- The CurseForge text and images go stale; say so when it ships.

## Risks to settle first

- **Pin placement on this client.** Nothing here can run the game. The first
  thing to build is the library plus one test pin on a known NPC, for the
  owner to check on the world map and minimap in two or three zones and in a
  city. If upstream HereBeDragons places pins wrongly, Questie's fixes are
  GPL like this addon and can be studied.
- **Cost of finding spots.** A quest log of 40 quests with item objectives
  can mean many database lookups. Cache per quest and objective, and spread
  the work over frames if `/why dump` timings show a hitch.

## Left to the builder

- How the libraries arrive: packager `externals` in `.pkgmeta` (my lean, the
  usual way) or copies in the repo. The local build and the tests must work
  either way.
- File layout: a new `src/MapPins.lua` (or two files, spots and drawing),
  after `Steps.lua` and `Marks.lua` in the `.toc`.
- The thinning distance, pin sizes, frame levels, and tooltip layout.
- Exact slash command words and setting notes (each note fits one line, about
  32 characters).
- The popup's exact text, within the addon's wording rules in the PRD.

## Order of work

1. The library and one test pin; the owner checks placement in game.
   Drawing (steps 3 on) waits for that answer. Step 2 does not touch the
   library and may be built while waiting.
2. Spots: every unfinished objective, turn-ins, and the two item pins, with
   thinning, and tests against the mock database.
3. The pin art and both treatments in all five themes.
4. The settings group and slash commands.
5. The popup.
6. PRD, README, changelog.
