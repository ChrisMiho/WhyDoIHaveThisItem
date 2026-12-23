-- Map pins: the path of an NPC that walks, drawn as a line on the world map
local M = dofile((arg[1] or ".") .. "/scripts/mock.lua")
local ns, env = M.Load(arg[1] or ".")
env.AddMapQuests()
env.AddWalker()
local fire = env.fire
fire("ADDON_LOADED", "WhyDoIHaveThisItem"); fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD")
fire("QUEST_LOG_UPDATE")
env.runTimers()
local db = ns.db

local function Errors()
	local n = 0
	for _, line in ipairs(env.printed) do
		if line:find("went wrong", 1, true) then n = n + 1; env.realprint("  " .. line) end
	end
	return n
end
local function Draw() ns.RefreshMapPins(); env.runTimers() end
-- the frame over the canvas that carries the lines, and one frame of the open world map
local function Holder()
	for _, frame in ipairs(env.frames) do
		if frame._level == 2010 then return frame end
	end
end
local function Frame()
	local holder = Holder()
	if holder then holder:GetScript("OnUpdate")(holder, 0.01) end
end
local function Shown()
	local shown = {}
	for _, line in ipairs(env.lines) do
		if line:IsShown() then shown[#shown + 1] = line end
	end
	return shown
end
local function At(line) return table.concat({ line._from[3], line._from[4], line._to[3], line._to[4] }, " ") end

-- the data: the keeper's spot carries its path, and an area it only walks through gets a spot
local spots = ns.TurnInSpots(103)
env.ok("a walking NPC's spot carries its path", spots[1].walk and spots[1].walk.id == 7100)
env.ok("a path of one point is no path, and areas come in order", #spots[1].walk == 3
	and spots[1].walk[1].areaID == 616 and #spots[1].walk[1].points == 5 and spots[1].walk[2].areaID == 617)
local through
for _, spot in ipairs(spots) do
	if spot.areaID == 617 then through = spot end
end
env.ok("an area it only walks through: a spot where that path starts", through and through.x == 5 and through.y == 6
	and through.walk == spots[1].walk)
env.ok("an NPC that stands still has none", ns.ObjectiveSpots(102)[1].spots[1].walk == nil)

local keeper
for _, pin in ipairs(ns.MapSpots(false)) do
	if pin.mapID == 198 and pin.x == 10 and pin.y == 20 then keeper = pin end
end
env.ok("the pin has the path once, though two quests share the NPC", keeper and #keeper.walks == 1
	and #keeper.numbers > 1)

-- markers off: nothing is drawn, and nothing is made on the world map
Draw()
env.ok("markers off: no frame on the map and no line", Holder() == nil and #env.lines == 0)

db.opts.mapMinimap = true
Draw()
env.ok("minimap only: still none", Holder() == nil and #env.lines == 0)

db.opts.mapWorld = true
Draw()
env.ok("world map on: our own frame over the canvas", Holder() ~= nil)
Frame()
local shown = Shown()
-- 10,20 -> 20,20 -> 20,30: the two points close to the last one drawn are skipped. Two lines each.
env.ok("the path is drawn, close points skipped", #shown == 4)
env.ok("in canvas units, from the top left, y down",
	At(shown[1]) == "100 -120 200 -120" and At(shown[3]) == "200 -120 200 -180")
env.ok("a wide dark line under a thin light one, as wide on screen at any zoom",
	shown[1]._thickness == 8 and shown[2]._thickness == 4)
local light = ns.Themes.LIST[1].colors
local function Hex(hex) local r, g, b = ns.Themes.ToRGB(hex); return table.concat({ r, g, b, 0.85 }, ",") end
env.ok("in the pin's colors", table.concat(shown[1]._color, ",") == Hex(light.PIN_LIGHT_EDGE)
	and table.concat(shown[2]._color, ",") == Hex(light.PIN_LIGHT_FACE))

local made = #env.lines
Frame()
env.ok("a frame with nothing changed draws nothing again", #env.lines == made)

env.canvasScale = 1
Frame()
env.ok("zooming keeps the width on screen", Shown()[1]._thickness == 4 and #env.lines == made)

ns.SetMapStyle("dark")
Frame()
local dark = ns.Themes.Current().colors
env.ok("the pin style colors the path too", table.concat(Shown()[2]._color, ",") == Hex(dark.PIN_DARK_EDGE))

env.shownMap = 250
Frame()
shown = Shown()
env.ok("another map shows its own stretch, and not the dungeon's", #shown == 2
	and At(shown[1]) == "50 -36 70 -48" and #env.lines == made)

env.shownMap = 1
Frame()
env.ok("a map with no path shows no line", #Shown() == 0)

-- hover
env.shownMap = 198
local icon
for _, pin in ipairs(env.worldPins) do
	if pin.mapID == 198 and pin.x == 0.1 and pin.y == 0.2 then icon = pin.icon end
end
icon:GetScript("OnEnter")(icon)
env.ok("hovering says the NPC walks", table.concat(GameTooltip._lines or {}, "\n"):find("Walks the path on the world map", 1, true))

db.opts.mapWorld = false
Draw()
Frame()
env.ok("world map off: the lines go", #Shown() == 0)

local logged = false
for _, line in ipairs(db.log) do
	if line:find("map pins:", 1, true) and line:find("2 paths", 1, true) then logged = true end
end
env.ok("the log counts the paths", logged)
env.ok("no error on the way", Errors() == 0)
env.Finish()
