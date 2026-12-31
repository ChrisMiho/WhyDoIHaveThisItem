# World map button: hide the markers, filter them

Approved by the owner in chat on 2026-12-30 ("Build left-click hide plus the five tick boxes as suggested").

## Why

The map markers sit over things on the map, like place names. Switching them off now means the
settings page or `/why map`. The owner wants a quick switch on the map itself, as other addons have.

## What

- A small round button in the world map's top-left column of buttons, under the game's map pin
  button. Same look as the minimap button (the addon's icon in the tracking border).
- **Left-click:** world map markers on or off. This is the existing "On the world map" setting, so
  the settings page and `/why map world` always agree with it. Remembered.
- **Right-click:** a menu of tick boxes, applied at once, the menu stays open:
  Quest objectives, Turn-ins, Items you hold, Walking paths, Minimap markers.
  "Items you hold" and "Minimap markers" are the existing settings; the other three are new
  (`mapObjectives`, `mapTurnIns`, `mapPaths`, all on by default).
- **Hover:** the addon's name, what left and right click do, and whether markers are shown.
- **When it shows:** only to a player who has turned markers on at some time (`mapUsed`), so a player
  who never asked for markers sees nothing new; and only while the markers can work. A settings tick
  box "Button on the world map" (`mapButton`, on by default) removes it.
- `/why map objectives`, `/why map turnins`, `/why map paths`, `/why map button` toggle the new ones.

## Approaches

1. Bundle Krowi_WorldMapButtons, as Questie does. Rejected: its license is All Rights Reserved.
2. **Own button** (picked). When another addon has loaded that library (Questie does), our button is
   placed through it so the buttons stack and never overlap; otherwise it is anchored where that
   library would put the first button (TOPLEFT of the canvas container, 3, -32).
3. A button on the minimap only. Rejected: the owner asked for one on the map.

## Filters, how

- Objectives and turn-ins are dropped in `MapSpots` before spots are merged, so a merged marker keeps
  the part that is still wanted. Paths are skipped in `Draw`, and the "walks" tooltip line goes with them.
- Without the game's menu (`MenuUtil`), right-click opens the settings at the Map markers group.

## Left to the builder

Wording of the tooltip and menu (short, plain), the exact pixel offsets.
