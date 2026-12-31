# World map button Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** A button on the world map: left-click turns the world map markers on or off, right-click opens five tick boxes.

**Architecture:** Three new options filter what `MapSpots` returns and what `Draw` gathers; a new file `src/MapButton.lua` makes the button and its menu and only calls `ns.SetOption`.

**Tech Stack:** Lua 5.1, WoW Forever API (`MenuUtil`, `WorldMapFrame`), the mock in `scripts/mock.lua`.

**Spec:** `docs/superpowers/specs/2026-12-30-map-button-design.md`

## Global Constraints

- Every handler through `Safe()`. No fields written on Blizzard frames.
- Old saves keep loading: new options defaulted in `ADDON_LOADED`.
- Every WoW API read is in `.luacheckrc` `read_globals`.
- The new file is listed in the `.toc` after `src/MapPins.lua`; the player must restart the game.

## Review Focus

- No `MenuUtil` in the client: right-click opens settings at "Map markers", no error.
- Map library or QuestieDB missing: no button at all.
- A player who never turned markers on: no button.
- Left-click turning world markers off while minimap markers are off: the button stays.
- An objective and a turn-in on one spot with objectives filtered out: the turn-in marker remains.

---

### Task 1: Filters in MapSpots and Draw

**Files:** Modify `src/MapSpots.lua` (`MapSpots`), `src/MapPins.lua` (`Draw`, `Signature`, tooltip `WALKS` line), `src/Init.lua` (defaults, `/why map ...`), test `scripts/test_map_pins.lua`.

**Interfaces:** Produces `ns.MapSpots(filter)` where `filter` is `nil`, a boolean (old form: with items), or a table `{ items = bool, objectives = bool, turnins = bool }`; `false` leaves that kind out, `nil` keeps it. Options `mapObjectives`, `mapTurnIns`, `mapPaths` default `true`.

- [ ] Tests: `mapObjectives = false` leaves no objective-only pin; `mapTurnIns = false` leaves no `?` pin; `mapPaths = false` draws no path line and no "walks" tooltip line; `/why map objectives|turnins|paths` toggle and say so; an old save gets the three as `true`.
- [ ] Implement, run `bash scripts/run_tests.sh`, expect pass.

### Task 2: The button and its menu

**Files:** Create `src/MapButton.lua`; modify `WhyDoIHaveThisItem.toc`, `src/Window.lua` (`SetOption` sets `mapUsed`; settings tick box `mapButton` "Button on the world map"), `src/Init.lua` (defaults `mapButton = true`, `mapUsed = mapWorld or mapMinimap`; `/why map button`; call `ns.CreateMapButton()` at login), `.luacheckrc`, `scripts/mock.lua` (canvas container, `MenuUtil` recorder), new test `scripts/test_map_button.lua`.

**Interfaces:** Produces `ns.CreateMapButton()`, `ns.UpdateMapButton()` (shows or hides by `mapButton`, `mapUsed`, `MapPinsAvailable()`), `ns.MapButton()` for tests. `SetOption` calls `ns.UpdateMapButton` when the key starts with `map`.

- [ ] Tests: no button for a fresh save; button after markers turned on; left-click flips `mapWorld` and the world pins go and come back; with minimap off too the button stays; right-click builds a menu of the five labels and ticking "Turn-ins" sets `mapTurnIns = false`; without `MenuUtil` right-click opens settings; without the map libs no button; `mapButton = false` hides it; when Krowi's library is present the button goes through its `Add`.
- [ ] Implement, run tests, lint.

### Task 3: Words

- [ ] PRD "Map markers" (button, filters, settings), README (button, commands), CHANGELOG Unreleased line.
- [ ] Lint, tests, `scripts/build.sh`.
