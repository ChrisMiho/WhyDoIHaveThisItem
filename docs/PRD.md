# Why Do I Have This Item? Product requirements

What the addon is for, the rules it follows, and where the lines are drawn.
This is the intent; the code is the detail. When the two disagree, one of them
is a bug: fix the code or change this document, but do not leave them apart.

How the code is laid out and how to build it is in the README's Development
section, not here.

## The problem

You quest in a zone and collect a bag of items. Guildies ask you to a dungeon,
so you dump everything in the bank. Afterwards you no longer know which items
go with which of your (up to 40) quests, which to take back out, and which are
safe to destroy. You fly out, find you left something behind, and fly back.

The addon answers one question for every quest item: **why do I have this?**

## What it does, in one paragraph

Every quest in the log holds a number until it is turned in or abandoned. Items
that belong to a quest in the log carry that quest's number. Quest items that
belong to nothing in the log carry a mark that says what to do with them.
Tooltips, a checklist window and a one-line bank reminder say the same thing in words.
Map markers, off until turned on, show on the map where each quest in the log
needs you next and where to take the quest items you hold.

## Two kinds of label, and which items get them

| Label | Which items | When |
|---|---|---|
| **Number** | Any item at all, cloth and meat included | A quest in your log asks for it |
| **Mark** | Quest items: filed as one (item class 12), or labelled "Quest Item" on the tooltip (bind type 4) whatever the game files them as; and items on the hand-picked list | It matches no quest in your log |

This is the main line the addon draws. A stack of Runecloth is not marked just
because a repeatable hand-in exists for it somewhere; it gets a number only if
a quest sitting in your log needs it. Gear is never marked for being a quest
reward. The "Quest Item" label counts because some quest items are filed as
gear: Torch of Retribution, used in "Set Them Ablaze!", is armor (class 4) to
the game and had no mark before. The one way an item without that label or
class gets a mark is by being on the hand-picked list (below).

## Numbers

- A quest takes the lowest free number when it is accepted and keeps it until
  it leaves the log. Other quests never shift.
- The quest log shows the number on the quest's title row only, in the margin
  to the left of the title, with a banker icon under it when one of the
  quest's items is in the bank. The margin is where the game puts a quest's
  map pin and is nearly always empty in this client. Putting the number there
  leaves the title its full width, so it wraps no more than it would without
  the addon.
- Where a map pin does sit in the margin, the number goes in front of the
  title instead. The game sizes a row before that is added, so when it pushes
  the title onto another line, the addon grows the row by the same amount and
  has the list laid out again; otherwise the quest's objectives run into the
  next quest.
- Questie's tracker shows the same number in front of each quest title. The
  addon adds it inside the one Questie function that names a quest there, so
  that Questie measures and wraps the title with the number in it. The
  tracker's tooltip and menu use that function too and show the number as
  well. The addon never moves or resizes anything of Questie's.
- An item used by two quests shows both numbers (`3/7`); more than two shows a
  trailing `+`.
- The numbers on items can be switched off (the "Numbers on your items" setting, or
  `/why bags`). An item for a quest in the log then carries no stamp at all:
  never a mark in the number's place. The quest log, the checklist and the
  tooltip still show the number. Marks on other items are a separate switch
  and stay as they are.
- Numbers and marks on items come in three sizes: small, normal (the default)
  and large (the "Size on items" dropdown, or `/why size <name>`). The size
  changes how a stamp is drawn, never which stamp an item gets.
- Numbers are not freed during the first seconds after login, when the client
  may report an incomplete quest log.

How the addon learns that an item belongs to a quest in the log, in order:

1. QuestieDB: the quest's item objectives, the item a spell objective is cast
   with, the item the quest hands you, and its other required items.
2. The quest's own objective text: `Item Name: 0/8`.
3. A quest item whose name appears in any objective line of the quest
   ("Parcel of Mail delivered to...").
4. A quest item that lands in your bags within a moment of accepting the quest.
5. Any other tie QuestieDB makes between the item and the quest.

## Marks

`!` keep (the color says why), `?` no data, and a warning triangle for "not
sure" or "research".

**There is no red `X`.** The owner turned it off on 2026-12-20, before 1.9.0
shipped, after it told players to destroy the Amulet of Draconic Subversion
while they still needed it for the Test of Skulls quests. The addon still works
out when every quest that used an item is finished (the "finished" answer, the
rules for which are below). It cannot know that an item is useless, only that
no quest data says it is still needed, so it asks the player to look it up:
the warning triangle with "Research · no quest data says you
still need it". A `safe` line on the hand-picked list shows "Research before
destroying · players report it's no longer needed". The addon never tells a
player to destroy anything; that call is the player's. Wherever this document
still says `X`, read "the finished answer, research".
Bringing a destroy mark back needs the owner's say.

| Mark | Meaning | Rule |
|---|---|---|
| warning triangle | Research | The finished answer. Only on evidence, never on the addon's own guess. Either the quest database names the quests that use the item, at least one of them is finished, no later quest in the chain of a finished one is still to do (see "The chain goes on" below), and every other one is finished too or closed to this character (wrong race or class, or the exclusive alternative was completed; see "Closed to this character" below), or a player has confirmed the item is junk and it is on the hand-picked list as `safe`. Never given to an access item, nor to an item whose look you have not collected. Given to a quest reward only when the reward can be worn for its look and that look is in your collection (see "Looks" below). |
| yellow `!` | Keep | A quest you do not have still uses it, or the item starts a quest. Also the leftover of a quest you abandoned. |
| blue `!` | Keep | It is a hand-in for a repeatable or daily quest, by the database or by the hand-picked list. Such a quest is never "finished". |
| purple `!` | Keep | It is for a holiday or seasonal event quest. Needs Questie, which knows the events; with QuestieDB alone these show yellow. |
| green `!` | Keep | It is an access item on the hand-picked list, or it is a quest item that a quest gave as a reward and that would otherwise be `X`, `?` or the triangle, or it can be worn for its look and that look is not in your collection yet. |
| warning triangle | Not sure | A quest is known for the item, but the addon cannot tell whether you still need it, so it says neither destroy nor keep. This happens when every quest that uses the item is closed to this character and none is finished, when the hand-picked list doubts an `X` (an `unsure` line), or when the quest database lists the quest but the quest is on Questie's do-not-show list. That list (`hiddenQuests` in Questie's code, built from its quest blacklist) is nothing secret: the data is open. It names quests Questie chooses not to put on the map or tracker, because they were withdrawn, are not released yet, are duplicates, or cannot be completed. A quest on it may or may not be doable, which is exactly why the addon will not say destroy or keep. The tooltip names the quest. It is the game's own alert icon, the one mark that is not a letter, because it is the one case where the player should go and read. The wording shown to players is about the item ("not whether you still need it"), never about the game: saying the quest "may not be in this game" read as if the addon were not made for Forever. |
| gray `?` | No data | No quest is known for the item at all. Kept quiet and gray on purpose: it is the common case for Forever's own quests, and a bag full of warning icons would cry wolf. |

No mark is shown while the quest database is still loading.

### Which answer wins

An item can be tied to several quests. The most "keep it" answer wins, in this
order:

1. On the hand-picked list: the mark its line names (green or blue).
2. Any quest still open to you: yellow.
3. Any repeatable quest: blue.
4. Any seasonal quest: purple.
5. No quest known: gray `?`, unless the addon itself remembers the item as the
   leftover of a quest. See "Leftovers" below.
6. A quest known, but the addon cannot tell whether it is still open to you
   (it is on Questie's do-not-show list): the warning triangle.
7. Every quest is closed to this character and none is finished: the warning
   triangle.
8. At least one quest is finished and the rest are finished or closed, but a
   later quest in the chain of a finished one is still to do: yellow `!`, "a
   later quest in the same chain isn't finished". See "The chain goes on".
9. Otherwise: the finished answer, research. An `unsure`
   line makes it "not sure" with its note instead.

### The chain goes on

The database ties an item to the quests whose objectives, start or required
items name it, and nothing more. An item can be needed by a later quest that
does not name it: the Amulet of Draconic Subversion is worn to speak with
Emberstrife, and the database ties it to "Emberstrife" alone, not to the Test
of Skulls quests he gives next. The chain is in the data even where the item is
not: the Test of Skulls quests list "Emberstrife" as their prerequisite. So
before the finished answer, the addon walks the chain from each finished quest
(the chain link on each quest, and every quest that lists it as a
prerequisite), past finished quests, and keeps the item while it finds one that
is still to do. It is the same walk the addon makes for its own leftovers. The
price is a keep on items that really are done until their whole chain is.

Then, if the result is `X`, `?` or the triangle:

- and the item can be worn for its look and that look is not in your
  collection, it becomes green ("you haven't collected its look yet");
- otherwise, if the item is a quest reward, it becomes green, unless the
  result is `X` and the item's look is in your collection: then the `X` stands.

An `unsure` line on the hand-picked list still turns any `X` into the triangle.

### Looks

Forever has the modern appearance collection (`C_TransmogCollection`; Bagnon
uses it on this client too). An item that can be worn for its look
(`C_Item.IsDressableItemByID`) has one more possible use after its quests: its
look. So:

- **Look not collected:** a reason to keep. The item is green, never `X`.
  If the game will not say, the look counts as not collected.
- **Look collected:** the look is no reason to keep it, and the other rules
  decide. That is also what lets a finished quest reward be `X`: the rule that
  keeps rewards green is there for keys, tools and attunement pieces, which
  cannot be worn for a look. Owner's decision, December 2026, after Torch of
  Retribution.

The check asks whether this exact item's look is collected
(`PlayerHasTransmog`). The same look from another item does not count, which
errs towards keeping.

### Closed to this character

A quest counts as closed when the database limits it to another race or class.

**Closed is not finished.** An `X` needs at least one quest the character has
actually finished. An item whose quests are all closed, with none finished,
shows the warning triangle: "its quests aren't open to your race or class".
The `X` would rest on the database's limits alone, which are wrong often
enough for Forever's quests, and the item may be worth something to another
player (an Ahn'Qiraj idol only other classes hand in). A sweep of the database
found 422 quest items of Forever-only quests that would otherwise show `X` to
a whole faction on a race limit alone.

One exception: **the class limit of a Forever quest (ID above 90000) is not
believed.** The database has some of them wrong. "The Eyes of the Spire" comes
in three versions, one per group of three classes; the database lists one of
them for warlocks alone although it is also the warrior's and the shaman's, so
a warrior's Eye of Blackhand showed an `X` the moment it dropped. With the
class limit ignored, such an item shows a yellow keep until the character has
finished the quest. The price is a wrong keep on a spare after the quest is
done, when another class's version of the same quest also uses the item. Race
limits are still believed: Forever copies many classic quests for the other
faction, and ignoring those would keep every such item forever.

### Leftovers

The addon remembers which quest an item belonged to when that quest leaves the
log. This matters when the database has no record of the item at all, which is
common for Forever's own quests. Its memory alone is never enough for an `X`:
a stack that outlives its quest is as likely to be wanted by the next quest as
to be junk. (The example that set this rule: a stack of Parcel of Mail left
after "Mending Communications", whose chain ends in another mail delivery, with
two different items in the database both called Parcel of Mail.)

For a remembered leftover the database knows nothing about:

1. The quest was abandoned: yellow `!`, "from a quest you abandoned".
2. The quest was turned in, and a later quest in the same chain is not
   finished: yellow `!`, naming that quest. "Later" follows the chain link on
   each quest and every quest that lists it as a prerequisite; the database
   knows chains even where it knows no items.
3. The quest was turned in and the chain is finished, or has no later quest:
   research. If another item in the database has the same
   name, it is "not sure" instead, and the tooltip says why.

It becomes an `X` only when a player confirms it and a `safe` line is added to
the hand-picked list.

### The rule behind the rules

**A red `X` must be earned.** A wrong "keep" costs a bag slot. A wrong `X`
costs the player a quest item. Whenever the data is missing, unsure or
contradictory, the answer is a keep or a `?`, never an `X`.

**Any doubt means no `X`.** "Probably junk" is not enough. When there is a
known reason to doubt an `X` the database would give, the item goes on the
hand-picked list as `unsure` and shows the warning triangle until a player
has settled it. A doubt is never just written down while the `X` stays.

**The addon never deletes or destroys anything.** It labels. The player decides.
The only thing it moves is quest items between the bank and the bags, and only
when the player clicks for it in the checklist (below).

## The hand-picked list

`KnownItems.lua` is a short, hand-picked list of items the quest database
cannot explain by itself. Each line names the mark the item gets and carries a
one-line note that the tooltip shows.

Four kinds of line:

- **`access` (green `!`)**: the item opens a dungeon, summons a boss, or is
  reused long after its quest: the Seal of Ascension, the Drakefire Amulet, the
  Scepter of Celebras and the like. These get the mark whatever kind of item
  they are. Nothing in the game's data says "this ring opens a dungeon", and
  marking every quest reward would mark every quest weapon and armor piece.
  Two more uses of the same mark:
  - *Tools a quest leaves with you.* The database ties the warlock's Black
    Lodestone, Xorothian Glyphs and J'eevee's Jar to "Dreadsteed of Xoroth"
    alone, so they would turn `X` when it is done, although the ritual can be
    run again for another warlock. A helper the database ties to no quest at
    all (the Shadowy Potion for Jaedenar) is listed the same way.
  - *Hand-ins for a Forever quest the database does not have.* There is no
    quest to tie them to, so they would show a gray `?`. The note names the
    quest. A spare keeps its green mark after the quest; the line comes out
    when the database gains the quest.
- **`again` (blue `!`)**: the item is a hand-in for a repeatable quest that the
  database does not know. Forever's own reputation hand-ins are the usual case:
  the Deadwood Tribal Beads for the Barkskin furbolgs showed a gray `?` until
  they were listed.

- **`safe` (research, "players report it's no longer
  needed")**: a player has confirmed the item is junk once its quest is done,
  and the database cannot say so itself. There is no red `X`, so this only
  changes the tooltip's reason. The bar is that
  someone actually checked: the whole chain is finished and the item is still
  there. The note names the quest.

- **`unsure` (warning triangle)**: the database would call the item safe to
  destroy once its quest is done, and there is a reason to doubt it that
  nobody has settled: Lord Grayson's Satchel, which still holds a Divination
  Scryer if it was never opened. An `X` on doubt breaks the rule that an `X`
  must be earned; the triangle is the mark for doubt. The note gives the
  reason. Unlike the other three, this line does not decide the mark. It only
  turns an `X` into the triangle; a number or any keep answer stands.

Any line may also name quests the database does not tie to the item
(`quests = { ... }`), and the item counts as used by them as well: it gets
their number while one is in the log, is listed under them in the checklist
(with its bank tag and Take button, so a player who must wear it to hand a
quest in sees that it is in the bank), and is kept while any is still to do.
Only a line with an item ID is listed in the checklist.
The Amulet of Draconic Subversion is the case: the database ties it only to
"Emberstrife", but Emberstrife speaks only to a player wearing it, and he gives
and takes the four Test of Skulls quests and gives "Ascension...". Without the
line it showed `X` while those quests were in the log. It is also `unsure`, so
once they are done it shows the triangle rather than `X`.

Apart from `unsure`, a listed item wins over everything the database says
about it.

What belongs on it:

- Items that open or summon something, or that you use again and again.
- Repeatable hand-ins that show a gray `?` although you know what they are for.
- Leftovers that show the triangle and that you have confirmed are junk.
- Not real keys: they live in the keyring and explain themselves.
- Not consumables you simply use up, not gear that is merely good, and not
  trade goods such as cloth (see the number-versus-mark line above).
- Not class tools that are no quest item and that nobody would throw away: the
  shaman's four totems, Thieves' Tools, the priest's Eye of Divinity. They get
  no mark at all, which is right.

How to add an item: one line in `KnownItems.lua` with its exact English name,
the mark, a short note, and its item ID when known. On an English client the
name decides: an item with a listed name is marked whatever ID is written, and
an ID whose name disagrees is ignored, so a wrong ID never marks the wrong
item. The ID is what makes a line work in other languages. A line can start
out with a name only: the review script below looks the name up and prints the
ID to write.

The list knows classic content and whatever has been reported since. It is
expected to grow: each time a guildie finds a `?` on something they can
explain, that is a line to add.

### Keeping the list honest

A hand-picked line is a patch over a gap in the quest database. QuestieDB keeps
growing, and when it fills the gap the line should go, so that the database's
answer (which knows the quest's name, zone and state) is used instead.

This is checked at build time, not in game. Players never run anything. Every
build compares each line with the installed QuestieDB and says which lines are
still needed, which the database has caught up with, and which carry a wrong
or missing item ID. The upkeep: update QuestieDB, run a build, act on the
lines it flags. The README ("Reviewing the hand-picked list") says how the
review works and what it cannot see.

## The checklist

`/why` (or `/why list`) opens the checklist, the addon's main window. It shows
the same information as the stamps, as a list of themed rows. The guide (what
the marks mean) and the settings live in a drawer that slides out of the
window's right side; `/why guide` and `/why options` open it on that page.
A third button in the title bar, a round arrow, numbers every quest again
from 1, as `/why reset` does. It takes two clicks: the first lights the button
and its tooltip asks for the second, and moving the mouse away forgets it.

The settings are split over three tabs, so no page is a long scroll:

- **Look**: how the addon shows itself. The theme, the size of the numbers and
  marks on items, where the quest numbers show (items, the quest log, Questie's
  tracker), the mark on other quest items, the chat lines and the minimap
  button. The version sits at its foot.
- **Pinned**: everything about the Pinned quests panel.
- **Quests**: the map and minimap markers, which is what shows where a quest
  needs you next.

The tab used last is the one the settings open on. Look has three groups
(Theme and size, Numbers and marks, Chat and minimap), and each one's heading
folds it on a click, like a zone in the checklist, and stays folded. Both are
saved per character. A heading is only there to fold something worth folding:
a tab with one group shows no heading, and no group holds a single setting. Anything that opens the settings at a named group (the
world map button, the what's-new popup) lands on that group's tab with the
group unfolded. A new setting goes on the tab that fits it, in a group of its
own or an existing one, never on a fourth tab without the owner's say.
Five themes color the window, the drawer and the body and edge of the map markers
(see "Map markers"). They never change a mark or a quest number on an item: the
marks mean the same in every theme.

- **One section per zone**, named as in the quest log, the zone you are standing
  in first. A section collapses on a click, and stays collapsed between
  sessions. Its header sums it up: how many quests, how many still need items,
  how many items are sitting in the bank.
- **Per item:** its icon, how far along it is (a bar and `3/8`, from the
  quest's own objective), how many are in the bank (a red "in bank" tag), and, when you still need some and none are in the
  bank, where it comes from: what drops, holds or sells it, and the zone
  ("Wormwing Harpy +6 more, Mount Hyjal"). That is zone-level guidance from the
  quest database; Show on map (below) puts the quest's next step on the map.
- **Used items are crossed out.** Some quests hand you an item that turns into
  another (an empty vial you fill). The quest database lists both, but does not
  say that one becomes the other. An item the quest's objectives do not count,
  which you held while on the quest and now hold none of, gets a line through
  its name, a faded icon and "used". It no longer says where it comes from, and
  the quest no longer counts as needing items because of it. If it is in your
  bags or bank again, the row is back to normal. An item you never held stays
  "none yet": the addon remembers what it saw you hold, per character and per
  quest. The one thing it takes on trust is the item the quest database says
  the quest hands over when you accept it: being on the quest means you were
  given it, so it counts as held even if the addon never saw it. An item that left your bags some other way (handed
  to an NPC, taken by the quest) also reads as used.
- **A destroyed item is not a used one.** When you destroy the last of such an
  item, its row says "none left" in red, is not crossed out, and keeps saying
  where the item comes from.
- **Take from the bank.** While the bank is open, the red "in bank" tag on a
  quest's item becomes a **Take 3** button that moves every bank stack of that
  item into the bags, and a zone header with items in the bank gets a
  **Take all** button for every item under that zone's quests. Stacks move one
  at a time, whole. When the bags have no empty slot it stops and says so in
  chat; one line says how many stacks were taken. Items with no active quest
  never get a button: the point is fetching what a quest in the log needs.
  Once a quest's item is in the bags and none is left in the bank, the same
  place shows a green "3 in bags" tag while the bank is open, so it is plain
  what is already with you.
- **Put all in bank.** While the bank is open, a strip at the top of the list
  has a **Put all in bank** button. It moves the quest items in the bags into
  empty slots of the bank, in this order, so that a bank too small for all of
  them keeps the ones that matter most: green `!` (keys, reused rewards, looks
  to collect); items for quests in the log, and yellow `!` (a quest not picked
  up yet); blue `!` (repeatable); purple `!` (seasonal); `?`, the triangle and
  "still checking", finished items among them, last. Items of a quest that is ready to turn in stay
  in the bags. When the bank is full it stops and says in chat how many stacks
  are left and from which group on. Items that are not quest items never move.
- **Every quest is listed**, in number order, whether or not it has items. One
  with none says "No items to collect" under its title. The checklist is the
  player's whole quest log by zone, and a quest left out of it reads as lost.
- **Quest text.** A button on each quest row opens the quest's own text under
  its title: the short objective first, the story under it. It comes from the
  game's quest log, so it is right even where the database is not; without it,
  the database's objective line. A second click closes it.
- **Show on map.** A button on each quest row puts the game's map pin on the
  quest's *next* step and opens the map there: the turn-in NPC once the quest
  is ready (or when it has no objectives), else what the first unfinished
  objective needs (the creature, the object, or what drops the item), from the
  quest database. Where the database knows no spot, a remembered one is used
  (see "Remembered spots"). Spawns in your own zone come first. A target inside a
  dungeon opens the map outside it and says which dungeon. One line in chat
  says what the pin is for. With nothing known, the map opens on the quest's
  zone and chat says no spot is known; when that zone is itself a dungeon, the
  pin goes to the dungeon's door instead, and a map the client cannot draw is
  never opened (the game's own map code raises an error on one). This came from a player sent to Upper
  Blackrock Spire while the quest in the log ("Ascension...") was to find
  Rexxar in Desolace first.
- **Pin to screen.** A third button on each quest row pins it to the Pinned
  quests panel (below).
- **Quest items with no active quest** (items for no quest in your log) come last, under a plain label, with one
  collapsible section per mark (each kind of keep, not sure, no data), so the kinds you do not care about can be folded away.

### Pinned quests

A small panel that stays on screen with the quests the player pinned from the
checklist: a reminder, before heading out, that their items are with you. It
moves, resizes, is not closed by Escape, and hides when nothing is pinned.
`/why pinned` and a setting show or hide it; pins are kept while it is off.
A slider in the settings, or `/why pinned <0-100>`, sets how much of its
background and edge is drawn, so the game shows through it; its text and tags
stay fully drawn, to stay readable. With less than half the background drawn,
its text turns light (white, with a shadow) whatever the theme. **Text only**
(a setting, or `/why pinned text`) draws no background or edge at all, with the
light text, as on Questie's tracker; the slider has nothing to set then.

- **It collapses.** A click anywhere on its title bar, or on the button beside
  the close button, rolls it up to the bar, which then says how many quests it
  holds ("Tracked quests (7)"), and opens it again at the size the player
  chose. Kept between sessions. A drag of the bar moves the panel and is not a
  click.
- **The title bar is its anchor.** The list grows and shrinks downward from
  the bar, and the bar never moves on a change of height. All of the bar stays
  on screen and stops at the screen's edges on a drag. Low on the screen the
  list is no taller than the room under the bar, and scrolls; the size the
  player chose is kept for when there is room again.
- **A line per zone** above that zone's quests, named as in the quest log and
  the checklist, the zone you are standing in first. Within a zone the quests
  are in number order. It says which quest is for where; it does not collapse.
- **One line per quest:** its number, its title, and one status, the first
  that applies: "Ready to turn in", "3 in bank" (red), "2 to get", "All on
  you" (green), "No items".
- **A click opens the line:** the quest's items as in the checklist (with the
  Take button while the bank is open, and where to get what is missing), and
  the quest text and Show on map buttons.
- **"In dungeon"** on a small chip before the status, in the checklist's quest
  row and on the Pinned quests line, when the quest's next step (the one Show
  on map would pin) is inside an instance. Hovering names the dungeon: "Next
  step is inside Blackrock Spire." It tells the player, before they travel,
  that the map pin is only the door. A label, not a mark. No chip means the
  database does not say so, not that the step is outdoors.
- **A pin follows its chain.** When a pinned quest is turned in, the next
  quest of its chain is pinned as soon as it is in the log, so one pin covers
  an attunement. A quest that is abandoned loses its pin.
- **Tracked quests** (a setting, or `/why pinned tracked`): the pins are the
  quests the player tracks, not the starred ones. The panel is titled "Tracked
  quests", the star tracks and untracks (through the game's watch list, which
  Questie's tracker follows on this client), and a right-click on the panel
  untracks. While Questie's tracker is on, it says what is tracked: it can
  track every quest by itself. A tracked quest follows its chain like a pin:
  turned in, the next quest of its chain is tracked once it is in the log. The
  starred pins are kept for when the setting is turned off.
- **Hide the game's tracker** (a setting, or `/why pinned hidetracker`; off by
  default): for players who use this panel as their quest tracker. The game
  shows its own tracker again on every update and forgets across a `/reload`
  that it was minimized, so while the setting is on the addon hides it each
  time it shows, with everything the game lists in it, not only quests.
  Turned off, the tracker is shown again at once. In combat the
  tracker is never hidden or shown, only made invisible; the rest happens when
  the fight ends. While Questie's tracker is on, Questie hides the game's
  tracker itself and the setting does nothing.
- Only quests in the log can be pinned. The panel reads the checklist's own
  rows: it never answers differently from the checklist.

### Map markers

Numbered markers on the world map and the minimap, for a player who quests with
this addon alone. The number on a marker is the number stamped on the quest's
items and shown in the quest log and on the panel: the map answers "where" in
the same words the bags answer "why". Off by default: a player who did not ask
for markers never sees one.

#### What gets a marker

| Marker | When | Where | Shows |
|---|---|---|---|
| Objective | A quest in the log has an unfinished objective the database can place | The creature, the object, or what drops or holds the item | The quest's number |
| Turn-in | The game says the quest is ready, or lists no objectives for it | The quest's turn-in NPC or object; where the database knows none, a spot the addon remembers (see "Remembered spots") | The quest's number, with a gold `?` badge |
| Repeatable hand-in | An item in bags or bank is blue `!` and a quest is known for it | That quest's turn-in NPC or object | A blue `!` |
| Quest for an item held | An item in bags or bank is yellow `!` and a quest is known for it | Where that quest starts; when the item itself starts the quest, where the quest is turned in | A yellow `!` |

- **Every quest in the log** gets markers, not only the tracked or pinned ones,
  and every unfinished objective, not only the next one.
- **A turn-in marker never guesses.** "Lists no objectives" only counts once the
  quest log has settled after login, because a quest whose data has not loaded
  looks the same; until then that quest has no marker. A quest whose remaining
  objectives are inside a dungeon, or unknown to the database, has no marker at
  all until the game says it is ready: a `?` on a quest that cannot be handed
  in yet would send the player somewhere for nothing.
- **Item markers need a quest ID.** An item kept by a hand-picked line that names
  no quest, or an item left over from an abandoned quest that only the addon's
  own memory knows about, gets no marker.
- **An item with several quests** gets a marker for each quest that has a spot. A
  yellow item kept because a later quest of its chain is still to do gets its
  marker where that later quest starts.
- **An NPC that walks** has its path drawn as a line on the world map, in the
  marker's two colors, for every marker that points at it. The marker stays on
  the spawn the database names. A zone the path crosses with no spawn in it
  gets a marker where the path starts there, so the line is never without a
  number. The minimap shows the marker only. Hovering the marker says the NPC
  walks. Paths come from the database's `waypoints`; an object has none.
- **A quest in the log with an item in the bank** has the banker icon on its
  numbered markers, the one the quest log puts under its number, and hovering
  says what and how many, a line per item ("Gromsblood: 6 in bank"). One item
  is enough, also on a marker shared by several quests. The marker stays where
  the quest needs the player, even when the bank already holds everything an
  objective needs; banks get no markers. With the bank not yet known there is
  no badge.
- **When every copy of an item held is in the bank**, its `!` marker has the
  same banker icon.
- **A yellow marker for a quest the player cannot start yet is faded**, and its
  tooltip says what is needed: a level above the player's ("Needs level 58") or
  an earlier quest not finished ("After: ..."), including a group of earlier
  quests that must all be finished. With no such data the marker is drawn
  normally. The player still learns where the item goes, and is not sent there
  in vain.
- **Spots are thinned**, so a creature with a hundred spawn points does not
  become a hundred markers: nearby spawns of one target make one marker, and one
  objective adds at most twelve, spread over where the target lives.
- **Markers on one spot become one marker**, numbered as an item with two quests is:
  `3/7`, and `3+` for more than two. The tooltip lists every quest and item.
  An objective and a turn-in on the same spot show the `?` badge. A numbered
  marker wins over an item marker on the same spot, and the tooltip still lists the
  item. An item marker is faded, or has the banker icon, only when that goes for
  everything it lists; a numbered marker has the icon by its quests alone.
- **Where neither the database nor the addon's memory knows a spot there is no
  marker.** That includes every target inside a dungeon (no marker on the
  entrance either), and a map the map library has no position for.
- **Markers follow the log and the bags.** An objective is finished and its markers
  go; a quest becomes ready and its turn-in marker appears; an item is handed in
  and its marker goes.
- **Hovering a marker** shows the quest's number and title, the objective with its
  progress or "Turn in", and the name of the NPC or object. For an item marker:
  the item, how many are in bags and in the bank, and the quest.
- **Which maps:** the zone map the spot is on, and the minimap when the player
  is near. Not the continent or world maps, and no markers stuck to the minimap's
  edge.
- **A click on a marker does nothing.** The owner asked for markers, not buttons.

#### The button on the world map

Markers sit over things on the map, place names above all, and the owner
wanted to clear them in one click instead of going to the settings.

- **Where:** the world map's top-left column of buttons, under the game's map
  pin button. When another addon has loaded the Krowi_WorldMapButtons library
  (Questie does), the button is added through it, so the column stacks and
  nothing overlaps. That library is not bundled: its license reserves all
  rights. The look is the minimap button's: the addon's icon in the round
  tracking border, gray while the world map markers are off.
- **Click:** the world map markers off or on. It is the **On the world map**
  setting itself, so the settings and `/why map world` always agree.
- **Right-click:** the game's menu, with five tick boxes that apply at once and
  leave the menu open: Quest objectives, Turn-ins, Items you hold, Walking
  paths, Minimap markers, then a Settings button. Without the game's menu, a
  right-click opens the settings at Map markers.
- **The filters.** Objectives and turn-ins are left out before markers on one
  spot are joined, so a joined marker keeps what is still wanted (without the
  `?` badge if turn-ins are off). With Walking paths off no line is drawn and
  hovering no longer says the NPC walks. All on by default.
- **When it shows:** only once the player has had markers on, on either map
  (a player who never asked for markers sees nothing new), and from then on
  even with both maps off, so the click can bring them back; only while
  markers can be drawn (QuestieDB and the map library); and while **Button on
  the world map** is ticked (on by default).

#### Remembered spots

The database is thin for Forever's own quests (IDs above 90000), and at level
60 those are most of what a player does: a weekly quest it does not know had
no marker at all. So the addon remembers where the player has been.

- **What is remembered:** when a quest is accepted and when it is turned in,
  the player's map and position at that moment, and the name of the NPC or
  object being talked to. It is the player's position, a few steps from the
  NPC, not the NPC's exact place.
- **Only with someone to talk to.** With no NPC or object named by the game (a
  quest shared by another player, a quest started from an item), nothing is
  remembered: the player's position would mean nothing. Nothing is remembered
  either where the game gives no position (inside a dungeon) or keeps it
  secret.
- **Shared by the account's characters.** The spots are facts about the world,
  so they are kept in one account-wide save, not per character. Each spot is
  kept with the faction of the character that saw it and is used only by
  characters of that faction. The 500 quests seen most recently are kept.
- **The database always wins.** Memory is used only for a turn-in marker, only
  for a quest the game says is ready (or that lists no objectives), and only
  when the database gives that quest no turn-in spot. A quest that is not
  ready gets no marker from memory.
- **A remembered turn-in** gets the turn-in marker where the player handed the
  quest in before: for a weekly or repeatable quest that is exactly where to
  go. The tooltip says "Where you turned this in last time".
- **An NPC may walk**, so the last three spots are kept for each step of a
  quest, not one. A new spot within three map percent of a known one replaces
  it. Each remembered turn-in spot gets a marker; the earlier ones say "Where
  you turned this in before". A remembered spot is only where the player met
  the NPC, and the words say so.
- **Keeping the memory honest.** Once the database knows a step of a quest in
  the log, it is the one source for that step, and the memory cleans itself
  up:
  - The database has one spot and a remembered spot is on the same map within
    five map percent of it: they agree, the remembered spot is dropped.
  - The database has several spots (a patrol path or several spawns): the
    remembered spots are dropped however far they are, measured to the nearest
    of the database's spots. One point where the player met a walker is the
    weaker data. `/why dump` has a line with the distance.
  - The database has one spot and a remembered spot is on another map or
    farther away: they disagree. The database's spot is drawn, the remembered
    one is kept (the database is sometimes wrong for Forever's own quests),
    and `/why dump` has a line, once a session, so it can be reported.
  A quest that is not in the log is not checked; the 500-quest limit covers
  those.
- **With only the pick-up spot remembered** (the first time through a quest),
  the marker is put there, and the tooltip says "Picked up here", then a
  warning: "Turn-in spot unknown. Look this quest up." The data is incomplete
  and the player must be told so; many quests go back to their giver, not all.
- **Same look as any turn-in marker.** The tooltip alone says where the spot
  comes from (owner's choice: no new mark to learn).
- **Show on map** uses the same memory when the database has no next step, and
  its line in chat says the same words.

#### The look

The owner settled it over three rounds of mockups.

- **One shape in every theme:** a rounded square with a point at the bottom
  that marks the spot. The face fills most of it. A label longer than two
  characters (`3/7`, `12+`, `12/34`) makes the marker wider.
- **Two color treatments.** *Light:* a pale face, a strong edge in the theme's
  color and a dark number; a `!` marker's face is the mark's own yellow or blue,
  with a dark `!`. *Dark:* the theme's dark title-bar color as the body, the
  theme's edge and a cream number; a `!` marker keeps the dark body and shows its
  `!` in yellow or light blue. Only light writing on a dark marker has a thin
  black outline: around dark ink it fills the letters in.
- **Marker style:** light and dark markers both take their body and edge from the
  current theme's colors. "Match theme" (the default) only chooses which of the
  two a theme gets: it gives Parchment the light marker and
  Stone, Night, Horde and Alliance the dark one, so a marker looks like a piece of
  its theme's window. "Light" and "Dark" override it.
- **Numbers are one ink**, not the per-quest colors of the checklist's chips,
  which were hard to read on a small dark marker.
- **Digits must read on a small marker:** quest numbers run to 40, on a marker about
  24 pixels high on the world map and 18 on the minimap. The writing is half the
  marker's height, a little smaller for a label longer than two characters (on a
  wider marker), and light writing is outlined.
- **Mark colors keep their meaning in every theme:** yellow `!`, blue `!`, gold
  `?` badge. The bank badge is the game's banker icon, untinted, top
  left, in every theme. The colors of a marker's body and edge are theme
  colors, covered by the contrast test.

#### Settings and the popup

- A "Map markers" group in the settings: **On the world map** and **On the
  minimap** (both off by default), **For items you hold** (on by default; it
  matters only while one of the first two is on, and turns off the blue and
  yellow item markers for a player who wants only their log's quests), **Button
  on the world map** (on by default) and **Marker style**. `/why map` and its
  sub-commands do the same, and `/why map objectives`, `turnins`, `paths` and
  `button` toggle what the button's menu and the settings set.
- Without QuestieDB and its zone tables there are no spots, and without the map
  library nothing can be placed: the three tick boxes are grayed out, the first
  says why, `/why map` says it in chat when it turns something on, and no marker
  is drawn. `/why dump` has a line when the number of markers changes, and one
  with the reason when none can be drawn.
- **A what's-new popup** tells a player who updated that the markers exist, and
  is the key to them: a line saying what they are, one row per kind of marker (a
  sample in the player's theme and marker style, and what it means), and that
  they are off until turned on. It comes about two seconds after entering the
  world, never in combat (it waits for the fight to end), once a session. Its
  three buttons, **Turn on** (the one that stands out), **Settings** (at the
  Map markers group) and **No thanks**, or its close button answer it for
  good; it does not close on Escape. Left unanswered it comes back at one
  later login and no more: the second showing counts as seen. It is not shown, and
  not counted as seen, while the markers cannot work, and not shown on a fresh
  install. An answer counts for every character of the account: it is kept in
  an account-wide save. A character made after the feature is never shown it,
  and does not answer for the others. A later feature adds an
  entry and gets the same popup.
- **The key can be found again** on the guide page, under "Map markers", with
  the same rows. Without the map library there are no markers to show, and the
  guide leaves the key out.

### The record of destroyed items

When the player destroys an item the addon says something about (a numbered
quest item, or one that can carry a mark), the addon writes down the time, the
item, how many, and what it was showing on that item at that moment: the quest
number, or the mark and why. A finished item the player later needed is a
gap in the data, and this is how it is found. The last 50 are kept per
character and printed in `/why dump`.

The addon only records. It never blocks or warns on a destroy, never destroys
anything itself, and sends nothing anywhere: the record reaches the author
only when a player pastes a dump into a report.

### Wording

Every line the addon shows follows one set of rules:

- **Verdict first, then the reason**, joined by `·`: "Keep · for a quest you
  haven't picked up". Each mark has one fixed phrase, used everywhere: "Keep",
  "Not sure", "Research", "No data". No line the player reads says to delete,
  destroy or get rid of an item, or calls one junk: the addon labels, the
  player decides (the owner's call, 2026-12-21). There is no "Safe to
  destroy" or "Probably safe".
- Plain, friendly sentences, correct plurals, no dashes as separators and no
  trailing colons on headlines.
- Each message carries the next useful fact: progress, which items, or where
  to get them.
- Chat stays quiet: a short blue `Why?` tag (gold is what most addons use),
  and one line at login. That line
  is the welcome (the addon's full name, its version, "Type /why to get
  started"), which a setting turns off. Both login lines open with the full name; on the first login after an update it
  is replaced by what the update brings, which always shows.
- A standing problem is said once, not at every login: the missing QuestieDB
  warning shows once per version.
- It is about the player's item, never about the game.

Grouping by "what to do next" (grab from the bank, still to get, ready) was the
other layout considered. Zones won because they match the quest log; a switch
between the two is a possible later addition.

## Where the data comes from

| Source | Needed? | Gives |
|---|---|---|
| The game's quest log | always | Quests, objective and quest text, the zone header a quest sits under |
| QuestieDB | required, installed separately | Which items every quest uses, repeatable flags, rewards, race and class limits, quest chains, what drops or holds each item, and where NPCs and objects stand (for Show on map and the map markers) |
| HereBeDragons | bundled in `libs` | Puts a map marker at its place on the world map and the minimap |
| Questie | optional | Seasonal events, its do-not-show list of quests, and a tracker to put the numbers on |
| Bagnon | optional | Numbers on Bagnon's buttons, and the bank contents it remembers between sessions |
| The addon's own memory | always | Bank contents from your last visit, items a quest handed you, leftovers of quests that left the log; and, shared by the account's characters, where each quest was picked up and turned in |

QuestieDB is required and never bundled. It is listed as a required dependency
on CurseForge, which installs and updates it alongside this addon, so players
always have its newest data without a release of this addon. In the `.toc` it
is an optional dependency (this is also how Questie declares it): that still
loads QuestieDB first, and it lets the addon load and explain itself when
QuestieDB is missing, instead of being silently disabled by the game. In that
case numbers still work for items named in a quest's objectives, and every
other quest item shows the gray `?`. Questie itself is not needed.

## Known gaps

- **Forever's own quests** (IDs above 90000) are thin in QuestieDB. An item for
  one of them can show a gray `?` although it is needed. The Parcel of Mail of
  "Mending Communications" is the example that started this.
- **Class quests were checked once, class by class** (December 2026), against
  the database and the other installed addons, not in game. What that left
  open: see "Class quest items still unexplained" below.
- **A reward that is in fact junk** shows green instead of `X`, unless it can
  be worn for its look and the look is collected. That is the price of never
  calling a real key junk.
- **A leftover is only ever "research".** The chain check
  cannot see a later quest that the database does not list, or one
  outside the chain that reuses the item.
- **Without Bagnon**, the bank is unknown until it has been opened once.
- **Item names** in objective text are only matched in the client's own
  language, and the hand-picked list's names are English.
- **Map markers are missing inside dungeons**, and for the objectives of many
  of Forever's own quests, which the database often cannot place. Their
  turn-in gets a marker only once the player has picked the quest up or turned
  it in with this version or a later one.
- **A remembered spot is only as good as the visit.** A quest turned in to a
  different NPC next time, or picked up from an item whose giver the game
  still names, is marked at the old spot.
- **Dungeon entrances get no marker** for a target inside.
- **No markers for quests the player could pick up** and holds no item for;
  that is out of scope.
- **A wide marker** is the square art stretched.
- **The Marker style dropdown is not grayed out** when the markers cannot work.

### Class quest items still unexplained

Found by the class-by-class check and left alone, because nobody could say for
certain what they are for. Each shows a gray `?` (keep if unsure), which is
safe. A player who knows one can turn it into a line on the hand-picked list.

- Pyrewood Blacksmith's Hammer (267362): probably the Horde paladin weapon
  quest "A Moon-Kissed Blade", which does not list it.
- Charger's Lost Soul (276784): probably the Horde paladin epic mount quest
  "Justice and Retribution", which does not list it.
- Windshaper Ritual Dagger (281331), Token of the Wild King (268967), Druidic
  Amulet (238802), the four "Concoction of Cleansing" items and the
  Neutralizing Concoction (272314): no quest known.

Five items the database would mark `X` after their quest are listed as
`unsure` and show the triangle until a player settles them:

- Lord Grayson's Satchel (18804) and Danitha's Satchel (276785), from the
  paladin epic mount quest. An unopened one still holds a Divination Scryer.
- Glowing Recall Crystal (282416, mage) and Squall-breakers Potion (212982,
  shaman). Nothing says whether they are of any use after their quest.
- Amulet of Draconic Subversion (16787), the Horde Onyxia disguise. Kept
  while a quest Emberstrife gives or takes is still to do; nobody has
  confirmed it is junk after "Ascension...".

## Out of scope

- Deleting, destroying or selling items. Moving them anywhere but between
  bank and bags, or without the player's click.
- Tracking attunement steps, reputation totals or how much cloth you still owe.
  Attune and similar addons do that.
- Marking gear, trade goods or reagents, other than by number for a quest in
  the log, or by a line on the hand-picked list.
- Guiding you to quests you have not picked up and hold no item for, routes and
  arrows. Questie does that. The addon marks where the quests in the log and
  the quest items you hold need you (see "Map markers"), and puts the game's
  map pin on a quest's next step on a click.

## Ideas not built

- Letting players add their own lines in game, instead of editing the file.
- Asking the game itself which quest an item starts. The client's bag code
  reads `C_Container.GetContainerItemQuestInfo(bag, slot)`, which gives a quest
  ID for quest-starting items and whether that quest is active. It would cover
  starter items the database does not know, Forever's own included.
- Putting the quest log number in the empty gutter left of the title (the
  title text starts 31 pixels in) instead of prefixing Blizzard's text, which
  can make a long title wrap.
- Per-account rather than per-character memory of the bank.
- Other bag addons (Baganator, AdiBags, ElvUI bags).
- Localized names for the hand-picked list.
