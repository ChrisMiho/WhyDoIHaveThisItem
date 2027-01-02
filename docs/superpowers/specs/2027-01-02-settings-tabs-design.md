# Settings in three tabs, with headings that fold

## Why

The settings page in the checklist's drawer has grown into one long scroll:
two pickers, six groups, 15 ticks, a slider, a dropdown and the reset button.
The owner wants it organised so each part is short and easy to find.

## Goals

- Three tabs across the top of the settings page, each short enough that it
  rarely scrolls.
- Headings inside a tab fold on a click.
- No setting changes its meaning, its default, its saved key or its slash
  command. Only where it sits changes.

Not in this change: new settings, a wider drawer, changes to the guide page.

## The tabs (the owner's split, 2027-01-02)

| Tab | Heading | Settings |
|-----|---------|----------|
| **Look** | Theme and size | the theme picker, Size on items (Small / Normal / Large) |
| | Numbers and marks | Numbers on your items (`bags`), in the quest log (`questlog`), on the tracker (`tracker`); Marks on other items (`unknown`) |
| | Chat and minimap | Welcome line at login (`welcome`), Items left in the bank (`warn`), Minimap button (`minimap`) |
| | (footer) | version |
| **Pinned** | (none) | Show the panel, Tracked quests, Hide the game's tracker, Text only, Background slider |
| **Quests** | (none) | On the world map, On the minimap, For items you hold, Button on the world map, Marker style |

Calls made by the builder, not the owner:

- The tab labels are "Look", "Pinned" and "Quests": three short words fit the
  188px page.
- The minimap button's tick sits on Look (it is the addon's own button, not a
  quest marker). The reset button and version sit at the foot of Look.
- The owner corrected a first draft: every number setting (items, quest log,
  Questie's tracker) is Look. Quests is only for turning on the markers and
  paths, "basically a replacement for Questie".
- Every group keeps its old heading, so "in the settings under Map markers"
  in the what's-new popup and the changelog still reads true.
- Every heading starts open, so nothing is hidden until the player folds it.

Changed after the owner tried it (same day): a heading that folds one setting,
or the only group on a tab, is noise. Pinned and Quests lost their headings,
Look's six groups became three, and the re-number button moved from Look's
foot to the window's title bar.

## Behaviour

- The tab row sits under the drawer's "Settings" title and does not scroll
  with the page. The active tab is drawn in the theme's accent. The guide page
  has no tab row.
- The tab last used is remembered (`db.settingsTab`), and so is each folded
  heading (`db.settingsFolded[heading]`), per character like every other save.
  Both are defaulted in `ADDON_LOADED`; an unknown saved tab falls back to Look.
- A heading shows the same chevron as the checklist's zone sections. Folding
  hides its controls and the ones below move up; the scroll range follows.
- `ns.ShowSettings("Map markers")` (the map button's menu, the what's-new
  popup) opens the Quests tab, unfolds Map markers if it was folded, and
  scrolls to it. `ShowSettings()` with no group opens the tab last used.
- `/why options` opens the tab last used.

## Approaches

1. **Tabs inside the settings page (picked).** One drawer page, a tab row, one
   scroll child per tab. The drawer, its title, the gear button and
   `DrawerPage() == "settings"` stay as they are.
2. Each tab as its own drawer page beside "guide". Rejected: the gear button,
   `OpenWindow` and every test that asks for the "settings" page would need to
   know three names.
3. Folding headings only, no tabs. Rejected: the owner asked for tabs, and a
   page of folded headings still hides where things are.

## Left to the builder

- `OPTIONS` in `src/Window.lua` gains a tab level; each heading's controls are
  built into their own frame so a fold can restack them.
- A tab-row piece in `src/Skin.lua`, themed like the other pieces, every click
  through `Safe()`.
- Tests in `scripts/test_window.lua`: tab switch, remembered tab, fold and
  unfold moving the controls below, `ShowSettings("Map markers")` landing on
  Quests with the heading open.
- `docs/PRD.md`, `README.md` and `CHANGELOG.md` updated in the same change.
  No new file, so `/reload` is enough. The CurseForge images of the settings
  go stale.
