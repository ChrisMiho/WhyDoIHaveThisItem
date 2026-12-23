-- Map pins: the pin libraries, and the numbered pins drawn on the world map and minimap
local M = dofile((arg[1] or ".") .. "/scripts/mock.lua")

local function Load()
	local ns, env = M.Load(arg[1] or ".")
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
env.ok("drawing again replaces the pins and reuses the frames",
	#env.worldPins == #all and env.worldPins[1].icon == first and #env.frames == made)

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
local banked = Find(function(icon)
	return icon.badge:IsShown() and Color(icon.badge) == Hex("e0281e") and not icon.badgeText:IsShown()
end)
env.ok("an item only in the bank has the red dot", banked ~= nil)
env.ok("a quest that cannot be started yet is faded", banked and banked:GetAlpha() == 0.5)
env.ok("other pins are not", numbered and numbered:GetAlpha() == 1)
env.ok("the art comes from media", numbered and numbered.body._texture:find("media\\pin%-body")
	and numbered.edge._texture:find("media\\pin%-edge") and numbered.badge._texture:find("media\\pin%-badge"))

-- hover
local ready = Find(function(icon) return icon.badgeText:IsShown() end)
ready:GetScript("OnEnter")(ready)
env.ok("hovering: the title has the number", (GameTooltip._text or ""):find("#%d+ ") ~= nil)
env.ok("hovering: then the pin's lines", table.concat(GameTooltip._lines or {}, "\n"):find("Turn in", 1, true))
yellow:GetScript("OnEnter")(yellow)
env.ok("an item pin's title starts with its mark", (GameTooltip._text or ""):find("^!  %a"))
ready:GetScript("OnLeave")(ready)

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
ns.Themes.Set("parchment")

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
env.ok("at the asked size, with its badge", sample:GetWidth() == 32 and sample.badge:IsShown())
env.ok("and on no map", #env.worldPins == onMap)

-- the pins follow the checklist's redraws
ns.db.slots = { [12] = { id = 103, title = "Ready One" }, [34] = { id = 106, title = "Keeper Talk" } }
ns.RefreshList()
env.runTimers()
local two = Labelled("12/34")
env.ok("a redraw of the list redraws the pins", two ~= nil and Labelled("1") == nil)
env.ok("two-digit and merged labels are set as text", two ~= nil)
local short = ns.SamplePin(parent, { numbers = { 7 } }, 24)
env.ok("a long label gets a smaller font", two and two.label._font[2] < short.label._font[2])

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
ns, env = M.Load(arg[1] or ".")
GetLibQuestieDB = nil
env.fire("ADDON_LOADED", "WhyDoIHaveThisItem")
local available, why = ns.MapPinsAvailable()
env.ok("without the database: not available", available == false and why == "database")

-- a map the library has no position data for: the pin is not kept, its frame is used again
ns, env = Load()
env.refusedMap = 198
made = #env.frames
ns.db.opts.mapWorld, ns.db.opts.mapMinimap = true, true
Draw()
env.ok("a refused pin is not kept", #env.worldPins == 0 and #env.miniPins == 0 and #env.frames == made + 2)
env.ok("and no error", Errors() == 0)

-- without the libraries nothing is placed and nothing breaks
ns, env = M.Load(arg[1] or ".")
env.noMapLibs = true
env.fire("ADDON_LOADED", "WhyDoIHaveThisItem")
ns.db.opts.mapWorld = true
Draw()
env.ok("no libraries", ns.MapLibs() == nil)
env.ok("no pins without them", #env.worldPins == 0 and Errors() == 0)

env.Finish()
