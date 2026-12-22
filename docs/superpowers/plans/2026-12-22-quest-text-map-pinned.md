# Quest text, Show on map, Pinned quests Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Quest text and a next-step map pin on each checklist quest row, and an on-screen Pinned quests panel that follows quest chains.

**Architecture:** `src/Steps.lua` does lookups (quest text, next step, map pin). ChecklistView gets three row buttons, the text lines and a `RenderPinned` that reuses `PlaceItem`. `src/Pinned.lua` holds pin state, chain following and the panel, which reads `ChecklistData()` rows.

**Tech Stack:** Lua 5.1, WoW Forever client API, QuestieDB contract 6, mock-based tests (`scripts/run_tests.sh`).

**Spec:** `docs/superpowers/specs/2026-12-22-quest-text-map-pinned-design.md`

## Global Constraints

- Every handler, hook, timer and slash command through `Safe()`.
- Every value read from the game through `Secret()` before use as key, comparison or string.
- Check each API before calling it; prefer `C_` versions.
- No fields on Blizzard frames; our own frames are fine.
- New files in the `.toc`; new saved fields defaulted in `ADDON_LOADED`.
- Every new API in `.luacheckrc` `read_globals`.
- Player wording: short, verdict first, `·` separator, no dashes, no trailing colons.

## Review Focus

- A quest whose QuestieDB row is missing (Forever quests): NextStep returns nil, ShowOnMap says "No map spot known for this quest." and does not error.
- `GetQuestLogQuestText` absent or returning nothing: falls back to the database objective line.
- A pinned quest turned in whose follower never shows up: `pinNext` stays, no error; abandoning removes the pin.
- Old saves without `pinned`/`pinNext`/`pinWindow` load.
- Panel with zero pins stays hidden even if the option is on.

---

### Task 1: Steps.lua — quest text and next step

**Files:** Create `src/Steps.lua` (after `src\Database.lua` in the `.toc`); modify `scripts/mock.lua`, `.luacheckrc`; test `scripts/test_steps.lua`.

**Interfaces:**
- Produces: `ns.QuestText(questID) -> objective|nil, story|nil`; `ns.NextStep(questID) -> { name, mapID, x, y, zone, inside, why, turnIn } | nil, zoneMapID|nil`; `ns.ShowOnMap(questID) -> boolean` (pin placed).

- [ ] Mock: `GetQuestLogQuestText(i)`, `C_QuestLog.GetLogIndexForQuestID`, `C_QuestLog.IsComplete`, objectives with `finished`, `C_Map.SetUserWaypoint/CanSetUserWaypointOnMap`, `UiMapPoint.CreateFromCoordinates`, `C_SuperTrack`, `OpenWorldMap`; QuestieDB `finishedBy`, `spawns`, `Support.Get("ZoneDB")`.
- [ ] Tests: text from the log; DB fallback; ready quest -> turn-in NPC; item objective -> dropper spawn; nothing -> nil and chat line; ShowOnMap sets a waypoint with x/100.
- [ ] Implement, run `bash scripts/run_tests.sh`, lint.

### Task 2: Checklist row buttons and text

**Files:** Modify `src/ChecklistView.lua`; test `scripts/test_checklist_view.lua`.

- [ ] Quest row: three small icon chips right of the title (text, map, pin), left of Ready.
- [ ] `openText[questID]` (session) shows objective (TEXT) and story (MUTED) wrapped lines under the title.
- [ ] Tests: click text button shows objective line; map button calls `ns.ShowOnMap`; pin button calls `ns.TogglePin`.

### Task 3: Pinned.lua — state, chain, panel

**Files:** Create `src/Pinned.lua` (after `src\Window.lua`); modify `src/Quests.lua` (Sync calls `ns.OnQuestGone(questID, done)` and `ns.OnQuestArrived(questID)`), `src/Init.lua` (defaults, `/why pinned`), `src/Window.lua` (setting), `src/ChecklistView.lua` (`RenderPinned`); test `scripts/test_pinned.lua`.

**Interfaces:**
- Produces: `ns.TogglePin(questID)`, `ns.IsPinned(questID)`, `ns.RefreshPinned()`, `ns.PinnedStatus(row) -> text`.
- Status order: `Ready to turn in`, `N in bank`, `N to get`, `All on you`, `No items`.

- [ ] Tests: pin/unpin; turn-in moves pin to follower on arrival; abandon unpins; status chips; hidden with no pins; old save loads.
- [ ] Implement; run tests; lint.

### Task 4: Docs

- [ ] CHANGELOG `[Unreleased]`, README, `WHATS_NEW`, help lines; note CurseForge text is stale.
