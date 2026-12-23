-- Map pins: the pin libraries, and the numbered pins drawn on the world map and minimap
local M = dofile((arg[1] or ".") .. "/scripts/mock.lua")

-- each Load counts its own failures, and this file loads several: add them up for the exit code
local envs = {}
local function Fresh()
	local ns, env = M.Load(arg[1] or ".")
	envs[#envs + 1] = env
	return ns, env
end

local function Load()
	local ns, env = Fresh()
	env.AddMapQuests()
	env.AddMapItems()
	local fire = env.fire
	fire("ADDON_LOADED", "WhyDoIHaveThisItem"); fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD")
	fire("QUEST_LOG_UPDATE")
	env.runTimers()
	return ns, env
end

local ns, env = Load()
local db = ns.db
db.bank = { [550] = 3 } -- the Sealed Letter is only in the bank

local function Errors()
	local n = 0
	for _, line in ipairs(env.printed) do
		if line:find("went wrong", 1, true) then n = n + 1; env.realprint("  " .. line) end
	end
	return n
end
local function Draw() ns.RefreshMapPins(); env.runTimers() end
local function Color(region) return table.concat(region._color or {}, ",") end
local function Hex(hex) return table.concat({ ns.Themes.ToRGB(hex) }, ",") end
local function Find(test)
	for _, pin in ipairs(env.worldPins) do
		if test(pin.icon) then return pin.icon end
	end
end
local function Labelled(text) return Find(function(icon) return icon.label._text == text end) end
local function Outline(region) return region._font and region._font[3] end
-- the frame and the art stretched over it are both this size
local function Sized(frame, w, h)
	return frame:GetWidth() == w and frame:GetHeight() == h and frame.body:GetWidth() == w
		and frame.body:GetHeight() == h and frame.edge:GetWidth() == w and frame.edge:GetHeight() == h
end

env.ok("libraries found", ns.MapLibs() ~= nil)
env.ok("the pins are available", ns.MapPinsAvailable() == true)

db.opts.mapWorld, db.opts.mapMinimap = nil, nil
Draw()
env.ok("unset settings: no pin anywhere", #env.worldPins == 0 and #env.miniPins == 0)
db.opts.mapWorld, db.opts.mapMinimap = false, false
Draw()
env.ok("both settings off: no pin anywhere", #env.worldPins == 0 and #env.miniPins == 0)
db.opts.mapWorld = true
Draw()
local all = ns.MapSpots(true)
env.ok("world map on: pins on the world map only", #env.worldPins > 0 and #env.miniPins == 0)
env.ok("one world pin per spot, item pins included", #env.worldPins == #all)
env.ok("coordinates handed over in 0..1", env.worldPins[1].x <= 1 and env.worldPins[1].y <= 1
	and env.worldPins[1].x == all[1].x / 100 and env.worldPins[1].y == all[1].y / 100)
env.ok("on the spot's map", env.worldPins[1].mapID == all[1].mapID)
db.opts.mapMinimap = true
Draw()
env.ok("minimap on too: the same pins there", #env.miniPins == #env.worldPins)
env.ok("each map has its own frame", env.miniPins[1].icon ~= env.worldPins[1].icon)
env.ok("24 on the world map, 18 on the minimap",
	env.worldPins[1].icon:GetWidth() == 24 and env.miniPins[1].icon:GetWidth() == 18)
local first, made = env.worldPins[1].icon, #env.frames
Draw()
env.ok("drawing again keeps the pins and makes no new frame",
	#env.worldPins == #all and env.worldPins[1].icon == first and #env.frames == made)
local placed, miniPlaced = env.worldPins[1], env.miniPins[1]
Draw()
env.ok("an unchanged redraw adds no pin again", env.worldPins[1] == placed and env.miniPins[1] == miniPlaced)
env.objectives[102] = { { type = "monster", text = "Angry Bear slain: 1/8" }, { type = "object", text = "Altar used: 0/1" } }
Draw()
env.ok("a changed quest is drawn again", env.worldPins[1] ~= placed and #env.worldPins == #all
	and env.worldPins[1].icon == first and #env.frames == made)

-- the look, Parchment first
local numbered = Find(function(icon) return icon.label._text ~= "!" and not icon.badge:IsShown() end)
local yellow = Find(function(icon)
	return icon.label._text == "!" and Color(icon.body) == Hex("ffd100")
end)
local blue = Find(function(icon)
	return icon.label._text == "!" and Color(icon.body) == Hex("4da6ff")
end)
local light = ns.Themes.LIST[1].colors
env.ok("light numbered pin: pale face, strong edge, number in the edge color", numbered
	and Color(numbered.body) == Hex(light.PIN_LIGHT_FACE) and Color(numbered.edge) == Hex(light.PIN_LIGHT_EDGE)
	and Color(numbered.label) == Hex(light.PIN_LIGHT_EDGE) .. ",1")
env.ok("light mark pins: the face is the mark's color", yellow ~= nil and blue ~= nil)
env.ok("a ready quest has the gold badge with a question mark", Find(function(icon)
	return icon.badge:IsShown() and Color(icon.badge) == Hex("ffd100") and icon.badgeText._text == "?"
		and icon.badgeText:IsShown()
end) ~= nil)
local banked = Find(function(icon) return icon.label._text == "!" and icon.bank:IsShown() end)
env.ok("the bank badge is the banker icon, not a tinted circle", banked
	and banked.bank._texture == "Interface\\Minimap\\Tracking\\Banker" and banked.bank._color == nil
	and not banked.badge:IsShown() and not banked.badgeText:IsShown())
env.ok("a quest that cannot be started yet is faded", banked and banked:GetAlpha() == 0.5)
env.ok("other pins are not", numbered and numbered:GetAlpha() == 1)
env.ok("the art comes from media", numbered and numbered.body._texture:find("media\\pin%-body")
	and numbered.edge._texture:find("media\\pin%-edge") and numbered.badge._texture:find("media\\pin%-badge"))

env.ok("dark writing on a light pin has no outline", numbered and yellow and blue
	and Outline(numbered.label) == "" and Outline(yellow.label) == "" and Outline(blue.label) == "")
env.ok("nor has the dark ? on the gold badge", numbered and Outline(numbered.badgeText) == "")

-- hover
local ready = Find(function(icon) return icon.badgeText:IsShown() end)
ready:GetScript("OnEnter")(ready)
env.ok("hovering: the title has the number", (GameTooltip._text or ""):find("#%d+ ") ~= nil)
env.ok("hovering: then the pin's lines", table.concat(GameTooltip._lines or {}, "\n"):find("Turn in", 1, true))
yellow:GetScript("OnEnter")(yellow)
env.ok("an item pin's title starts with its mark", (GameTooltip._text or ""):find("^!  %a"))
ready:GetScript("OnLeave")(ready)

-- a pin two quests share: each quest's own title line is gold, what is under it white
GameTooltip._lines, GameTooltip._lineColors = nil, nil
local shared = ns.SamplePin(env.widget("parent"), { numbers = { 1 } }, 24)
shared.pin = { numbers = { 3, 7 }, lines = { "#3 First\nOne to find\nSomeone", "#7 Second\nTwo to find" } }
env.worldPins[1].icon:GetScript("OnEnter")(shared)
local tipColors = {}
for i, line in ipairs(GameTooltip._lines or {}) do tipColors[line] = GameTooltip._lineColors[i] end
env.ok("a merged pin: the second quest's title is gold, as the first line",
	tipColors["#7 Second"] == "1,0.82,0" and GameTooltip._textColor == "1,0.82,0")
env.ok("and the detail lines are white", tipColors["Two to find"] == "1,1,1"
	and tipColors["One to find\nSomeone"] == "1,1,1")

-- style
env.ok("match theme: Parchment is light, Night is dark", ns.PinStyle() == "light" and (function()
	ns.Themes.Set("night")
	local s = ns.PinStyle()
	ns.Themes.Set("parchment")
	return s
end)() == "dark")
db.opts.mapStyle = "dark"
env.ok("the setting overrides the theme", ns.PinStyle() == "dark")
db.opts.mapStyle = "light"
ns.Themes.Set("night")
env.ok("also the other way", ns.PinStyle() == "light")
db.opts.mapStyle = "theme"
local drawn = #env.worldPins
ns.Themes.Set("night")
local dark = ns.Themes.LIST[3].colors
env.ok("a style change repaints shown pins without a new draw", #env.worldPins == drawn
	and Color(numbered.body) == Hex(dark.PIN_DARK_BODY) and Color(numbered.edge) == Hex(dark.PIN_DARK_EDGE))
env.ok("dark numbered pin: a cream number", Color(numbered.label) == Hex("fff4d6") .. ",1")
env.ok("dark mark pins: dark body, the mark's color on the !", Color(yellow.body) == Hex(dark.PIN_DARK_BODY)
	and Color(yellow.label) == Hex("ffd100") .. ",1" and Color(blue.label) == Hex("7cc4ff") .. ",1")
env.ok("light writing on a dark pin is outlined", Outline(numbered.label) == "OUTLINE"
	and Outline(yellow.label) == "OUTLINE" and Outline(blue.label) == "OUTLINE")
env.ok("the dark ? stays without one", Outline(numbered.badgeText) == "")
ns.Themes.Set("parchment")
env.ok("and the outline goes again on a light pin", Outline(numbered.label) == "" and Outline(yellow.label) == "")

db.opts.mapItems = false
Draw()
env.ok("items off: no item pin", #env.worldPins > 0 and Labelled("!") == nil)
db.opts.mapItems = nil
Draw()
env.ok("items unset means on", Labelled("!") ~= nil)

-- a sample for the popup: painted like the real ones, on no map
local parent, onMap = env.widget("parent"), #env.worldPins
local sample = ns.SamplePin(parent, { numbers = { 3, 7 }, ready = true }, 32)
env.ok("a sample pin carries the pin's label", sample.label._text == ns.PinLabel({ numbers = { 3, 7 } }))
env.ok("at the asked size, with its badge", Sized(sample, 48, 32) and sample.badge:IsShown())
env.ok("and on no map", #env.worldPins == onMap)

-- ready and in the bank: both badges, on opposite top corners, on a square and on a wide pin
for _, case in ipairs({ { { 7 }, "square" }, { { 3, 7 }, "wide" } }) do
	local both = ns.SamplePin(parent, { numbers = case[1], ready = true, bank = true }, 24)
	local ready, bank = both.badge._point, both.bank._point
	env.ok("ready and in the bank, " .. case[2] .. ": both badges, on opposite corners",
		both.badge:IsShown() and both.badgeText:IsShown() and both.bank:IsShown()
		and ready[4] > 0 and bank[4] == -ready[4] and bank[5] == ready[5] and bank[5] > 0)
	-- the round badge's disc is 40 of the art's 64 across, on a texture 0.75 of the pin's height
	env.ok("the bank badge covers no more than the round one, " .. case[2],
		both.bank:GetWidth() == both.badge:GetWidth() * 40 / 64 and both.bank:GetHeight() == both.bank:GetWidth())
end

-- an item of a quest in the log moved into the bank: drawn again, with the badge
local function Banked()
	return Find(function(icon) return icon.label._text ~= "!" and icon.bank:IsShown() end)
end
env.ok("no numbered pin has the bank badge yet", Banked() == nil)
local before = env.worldPins[1]
ns.db.bank, ns.bankSpots = { [550] = 3, [501] = 1 }, nil
Draw()
env.ok("a bank change redraws, and the quest's pins get the badge", env.worldPins[1] ~= before and Banked() ~= nil)
ns.db.bank, ns.bankSpots = { [550] = 3 }, nil
Draw()
env.ok("and loses it again when the item leaves the bank", Banked() == nil)

-- the pins follow the checklist's redraws
ns.db.slots = { [12] = { id = 103, title = "Ready One" }, [34] = { id = 106, title = "Keeper Talk" } }
ns.RefreshList()
env.runTimers()
local two = Labelled("12/34")
env.ok("a redraw of the list redraws the pins", two ~= nil and Labelled("1") == nil)
local miniTwo
for _, pin in ipairs(env.miniPins) do
	if pin.icon.label._text == "12/34" then miniTwo = pin.icon end
end
env.ok("a long label widens the pin, on both maps", two and miniTwo and Sized(two, 36, 24) and Sized(miniTwo, 27, 18))
env.ok("and is written smaller", two and miniTwo and two.label._font[2] == 10 and miniTwo.label._font[2] == 8)
local square, short = true, 0
for _, pin in ipairs(env.worldPins) do
	if #pin.icon.label._text <= 2 then
		short = short + 1
		square = square and Sized(pin.icon, 24, 24) and pin.icon.label._font[2] == 12
	end
end
env.ok("a label of one or two characters keeps the square pin", short > 0 and square)
env.ok("a two-digit number is square too", Sized(ns.SamplePin(parent, { numbers = { 40 } }, 24), 24, 24))
env.ok("12+ is wide", Sized(ns.SamplePin(parent, { numbers = { 12, 13, 14 } }, 24), 36, 24))
ns.db.slots = { [1] = { id = 103, title = "Ready One" } }
Draw()
local reused = true
for _, pin in ipairs(env.worldPins) do reused = reused and Sized(pin.icon, 24, 24) end
env.ok("a frame that was wide is square again for a short label", Labelled("1") ~= nil and reused)

env.ok("turning both off removes the pins", (function()
	db.opts.mapWorld, db.opts.mapMinimap = false, false
	Draw()
	return #env.worldPins == 0 and #env.miniPins == 0
end)())
env.ok("no errors", Errors() == 0)

env.noMapLibs = true
env.ok("without the library: not available, and no error",
	select(2, ns.MapPinsAvailable()) == "library" and Errors() == 0)

-- without the database there are no spots
ns, env = Fresh()
GetLibQuestieDB = nil
env.fire("ADDON_LOADED", "WhyDoIHaveThisItem")
local available, why = ns.MapPinsAvailable()
env.ok("without the database: not available", available == false and why == "database")

-- a database with no zone tables (QuestieDB read through Questie) cannot place a pin
ns, env = Fresh()
env.AddMapQuests()
env.AddMapItems()
local queries, full = 0, GetLibQuestieDB
function GetLibQuestieDB(...)
	local database = full(...)
	local npc = database.Npc.Get
	database.Npc.Get = function(...) queries = queries + 1; return npc(...) end
	database.Support = nil
	return database
end
env.fire("ADDON_LOADED", "WhyDoIHaveThisItem"); env.fire("PLAYER_LOGIN"); env.fire("PLAYER_ENTERING_WORLD")
env.fire("QUEST_LOG_UPDATE")
env.runTimers()
available, why = ns.MapPinsAvailable()
env.ok("without the zone tables: not available", available == false and why == "database")
ns.db.opts.mapWorld, ns.db.opts.mapMinimap = true, true
queries = 0
Draw(); Draw(); Draw()
env.ok("without the zone tables: no pin, and the database is not asked again and again",
	#env.worldPins == 0 and #env.miniPins == 0 and queries == 0)

-- the log: one line when the numbers change, with the time of the draw
ns, env = Load()
local clock = 0
function debugprofilestop() clock = clock + 2; return clock end
local function Lines()
	local found = {}
	for _, line in ipairs(ns.db.log) do
		if line:find("map pins: ", 1, true) then found[#found + 1] = line end
	end
	return found
end
ns.db.opts.mapWorld = true
Draw()
local lines, total = Lines(), #env.worldPins
env.ok("a draw logs once: pins, refused, waiting, paths, time", #lines == 1
	and lines[1]:find(total .. " on the world map, 0 on the minimap, 0 refused, 0 quests waiting, 0 paths, 2.0 ms", 1, true))
Draw()
env.ok("an unchanged redraw does not log again", #Lines() == 1)
ns.db.opts.mapMinimap = true
Draw()
env.ok("changed numbers log again", #Lines() == 2 and Lines()[2]:find(total .. " on the minimap", 1, true))
env.refusedMap = 198
ns.db.opts.mapMinimap = false
Draw()
env.ok("refused pins are counted", Lines()[3] and Lines()[3]:find("0 on the world map, 0 on the minimap, " .. total .. " refused", 1, true))

-- a map the library has no position data for: the pin is not kept, its frame is used again
ns, env = Load()
env.refusedMap = 198
made = #env.frames
ns.db.opts.mapWorld, ns.db.opts.mapMinimap = true, true
Draw()
env.ok("a refused pin is not kept", #env.worldPins == 0 and #env.miniPins == 0 and #env.frames == made + 2)
env.ok("and no error", Errors() == 0)

-- without the libraries nothing is placed and nothing breaks
ns, env = Fresh()
env.noMapLibs = true
env.fire("ADDON_LOADED", "WhyDoIHaveThisItem")
ns.db.opts.mapWorld = true
Draw()
env.ok("no libraries", ns.MapLibs() == nil)
env.ok("no pins without them", #env.worldPins == 0 and Errors() == 0)

-- settings and commands: an old save, from before the markers
ns, env = Fresh()
WhyDoIHaveThisItemDB.opts = { bags = true, theme = "parchment" }
env.fire("ADDON_LOADED", "WhyDoIHaveThisItem")
local fresh = WhyDoIHaveThisItemDB
env.ok("an old save gets the defaults: off, off, items on, match theme", fresh.opts.mapWorld == false
	and fresh.opts.mapMinimap == false and fresh.opts.mapItems == true and fresh.opts.mapStyle == "theme")

ns, env = Load()
db = ns.db
local function why(msg) SlashCmdList.WHYDOIHAVETHISITEM(msg) end
local function Said(text) return env.strip(env.printed[#env.printed] or ""):find(text, 1, true) ~= nil end
local function RedrawsAfter(change)
	env.runTimers()
	local library = LibStub("HereBeDragons-Pins-2.0")
	local remove, count = library.RemoveAllWorldMapIcons, 0
	library.RemoveAllWorldMapIcons = function(...) count = count + 1; remove(...) end
	change()
	env.runTimers()
	library.RemoveAllWorldMapIcons = remove
	return count > 0
end

why("map")
env.ok("/why map turns both on", db.opts.mapWorld and db.opts.mapMinimap and Said("Map markers: on."))
env.runTimers()
env.ok("and the pins appear", #env.worldPins > 0 and #env.miniPins > 0)
why("map")
env.ok("and both off again", not db.opts.mapWorld and not db.opts.mapMinimap and Said("Map markers: off."))
env.runTimers()
env.ok("and the pins go", #env.worldPins == 0 and #env.miniPins == 0)
why("map minimap")
env.ok("/why map minimap toggles one", db.opts.mapMinimap and not db.opts.mapWorld
	and Said("Map markers on the minimap: on"))
why("map")
env.ok("/why map with one on turns both off", not db.opts.mapWorld and not db.opts.mapMinimap)
why("map world")
env.ok("/why map world toggles the other", db.opts.mapWorld and not db.opts.mapMinimap
	and Said("Map markers on the world map: on"))
env.runTimers()
env.ok("item pins are on", Labelled("!") ~= nil)
why("map items")
env.runTimers()
env.ok("/why map items takes the item pins away", db.opts.mapItems == false and Labelled("!") == nil
	and #env.worldPins > 0 and Said("Map markers for items you hold: off"))
why("map items")

env.runTimers()
local shown, sampled = env.worldPins[1].icon, ns.SamplePin(env.widget("parent"), { numbers = { 3 } }, 32)
local darkBody = Hex(ns.Themes.LIST[1].colors.PIN_DARK_BODY)
why("map style dark")
env.ok("/why map style dark", db.opts.mapStyle == "dark" and Said("Map marker style: dark."))
env.ok("and repaints the pins shown, samples too", Color(shown.body) == darkBody and Color(sampled.body) == darkBody)
why("map style plaid")
env.ok("an unknown style explains itself", db.opts.mapStyle == "dark" and Said("theme, light or dark"))
why("map style theme")
env.ok("/why map style theme", db.opts.mapStyle == "theme" and Said("Map marker style: match theme.")
	and Color(shown.body) ~= darkBody)
env.ok("SetMapStyle refuses anything else", ns.SetMapStyle("plaid") == false and ns.SetMapStyle(nil) == false
	and db.opts.mapStyle == "theme" and ns.SetMapStyle("light") == true)

ns.SetOption("mapWorld", false)
env.ok("changing a setting redraws the pins", RedrawsAfter(function() ns.SetOption("mapWorld", true) end)
	and #env.worldPins > 0)

why("help")
local help = env.strip(table.concat(env.printed, "\n"))
env.ok("/why help lists the map commands", help:find("/why map:", 1, true) and help:find("/why map world", 1, true)
	and help:find("/why map minimap", 1, true) and help:find("/why map items", 1, true)
	and help:find("/why map style", 1, true))

-- the settings page: three ticks and the style dropdown
local function Check(caption)
	for _, f in ipairs(env.frames) do
		local text = rawget(f, "caption")
		if text and text._text == caption and rawget(f, "note") then return f end
	end
end
local function Watch(check)
	local enabled = check.SetEnabled
	rawset(check, "SetEnabled", function(self, on) self._on = on; enabled(self, on) end)
	rawset(check, "SetChecked", function(self, on) rawset(self, "_ticked", on) end)
	return check
end
local function Picker()
	for _, f in ipairs(env.frames) do
		local value = rawget(f, "value")
		if value and (value._text == "Match theme" or value._text == "Light" or value._text == "Dark") then
			return f
		end
	end
end

why("settings")
local world, mini, items = Check("On the world map"), Check("On the minimap"), Check("For items you hold")
env.ok("the three ticks are there, with their notes", world and mini and items
	and world.note._text == "Markers for your quests." and mini.note._text == "The same markers, near you."
	and items.note._text == "Blue and yellow quest items.")
local picker = Picker()
env.ok("the style dropdown shows the setting", picker and picker.value._text == "Light")
local headed = false
for _, text in ipairs(env.strings) do
	headed = headed or text._text == "Marker style"
end
env.ok("the dropdown is headed Marker style", headed)
if world and mini and items and picker then
	Watch(world); Watch(mini); Watch(items)
	why("map")
	why("map items")
	why("map style dark")
	env.ok("slash commands keep the ticks in step", rawget(world, "_ticked") == false
		and rawget(mini, "_ticked") == false and rawget(items, "_ticked") == false)
	env.ok("and the dropdown", picker.value._text == "Dark")
	env.ok("the ticks are enabled", world._on and mini._on and items._on)
	local match
	for _, f in ipairs(env.frames) do
		local label = rawget(f, "label")
		if label and label._text == "Match theme" then match = f end
	end
	if match then match:GetScript("OnClick")(match) end
	env.ok("picking in the dropdown sets the style", db.opts.mapStyle == "theme"
		and picker.value._text == "Match theme")
	world:GetScript("OnClick")(world) -- the mock's box always reads as ticked
	env.runTimers()
	env.ok("ticking a box turns the pins on", db.opts.mapWorld == true and #env.worldPins > 0)
end
env.ok("no errors from the settings", Errors() == 0)

-- turned on without QuestieDB, and without the library: nothing drawn, no error, and the page says why
for _, case in ipairs({ { "database", "Needs QuestieDB." }, { "library", "The map library did not load." } }) do
	local missing, note = case[1], case[2]
	ns, env = Fresh()
	if missing == "database" then GetLibQuestieDB = nil else env.noMapLibs = true end
	env.fire("ADDON_LOADED", "WhyDoIHaveThisItem"); env.fire("PLAYER_LOGIN"); env.fire("PLAYER_ENTERING_WORLD")
	why("map")
	-- before the timers: the settling of the quest log has its own line about QuestieDB
	env.ok("without the " .. missing .. ": /why map says why", env.strip(env.printed[#env.printed]):find(note, 1, true)
		and env.strip(env.printed[#env.printed - 1]):find("Map markers: on.", 1, true))
	env.runTimers()
	env.ok("without the " .. missing .. ": nothing drawn, no error", ns.db.opts.mapWorld
		and select(2, ns.MapPinsAvailable()) == missing and #env.worldPins == 0 and #env.miniPins == 0 and Errors() == 0)
	why("settings")
	local ticks = { Check("On the world map"), Check("On the minimap"), Check("For items you hold") }
	local greyed = #ticks == 3
	for _, check in ipairs(ticks) do Watch(check) end
	why("map world")
	for _, check in ipairs(ticks) do greyed = greyed and check._on == false end
	env.ok("without the " .. missing .. ": the ticks are greyed and the note says why",
		greyed and ticks[1].note._text == note and Errors() == 0)

	-- every command that turns something on gives the reason, and one that turns it off does not
	local function Last() return env.strip(env.printed[#env.printed] or "") end
	ns.SetOption("mapWorld", true); ns.SetOption("mapMinimap", false); ns.SetOption("mapItems", true)
	why("map world") -- off
	env.ok("without the " .. missing .. ": turning off gives no reason", not Last():find(note, 1, true))
	for _, command in ipairs({ "map world", "map minimap", "map items" }) do
		if command == "map items" then why(command) end -- it is on: off first
		why(command)
		env.ok("without the " .. missing .. ": /why " .. command .. " says why", Last():find(note, 1, true))
	end
	Draw(); Draw()
	local logged = 0
	for _, line in ipairs(ns.db.log) do
		if line:find("map pins: not available (" .. missing .. ")", 1, true) then logged = logged + 1 end
	end
	env.ok("without the " .. missing .. ": the log says so once", logged == 1)
end

for _, earlier in ipairs(envs) do
	if earlier ~= env then env.failed = env.failed + earlier.failed end
end
env.Finish()
