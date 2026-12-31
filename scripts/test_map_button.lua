-- The button on the world map, and the filters its menu sets: which kinds of marker are drawn
local M = dofile((arg[1] or ".") .. "/scripts/mock.lua")

local envs = {}

-- the game's menu: records the tick boxes it is given, and what they say
local menu
local function FakeMenu()
	MenuResponse = { Open = 1, Refresh = 2, Close = 3, CloseAll = 4 }
	MenuUtil = { CreateContextMenu = function(owner, generator)
		menu = { owner = owner, boxes = {}, buttons = {} }
		local root = {}
		function root.CreateCheckbox(_, text, isSelected, setSelected, data)
			local box = { text = text, isSelected = isSelected, setSelected = setSelected, data = data }
			function box.SetResponse(self, response) self.response = response end
			menu.boxes[#menu.boxes + 1] = box
			return box
		end
		function root.CreateButton(_, text, callback)
			menu.buttons[#menu.buttons + 1] = { text = text, callback = callback }
		end
		function root.CreateTitle(_, text) menu.title = text end
		function root.CreateDivider() end
		generator(owner, root)
	end }
end

-- krowi: another addon's library for buttons on the world map; nil leaves it out
local function Load(opts)
	opts = opts or {}
	local ns, env = M.Load(arg[1] or ".")
	envs[#envs + 1] = env
	env.AddMapQuests()
	env.AddMapItems()
	env.AddWalker()
	if opts.krowi then
		local real = LibStub
		function LibStub(name, silent)
			if name == "Krowi_WorldMapButtons-1.4" then return opts.krowi end
			return real(name, silent)
		end
	end
	if opts.save then WhyDoIHaveThisItemDB.opts = opts.save end
	env.fire("ADDON_LOADED", "WhyDoIHaveThisItem"); env.fire("PLAYER_LOGIN"); env.fire("PLAYER_ENTERING_WORLD")
	env.fire("QUEST_LOG_UPDATE")
	env.runTimers()
	return ns, env
end

local function Errors(env)
	local n = 0
	for _, line in ipairs(env.printed) do
		if line:find("went wrong", 1, true) then n = n + 1; env.realprint("  " .. line) end
	end
	return n
end
local function Click(b, mouse) b:GetScript("OnClick")(b, mouse) end
local function Shown(b) return b ~= nil and b:IsShown() end
local function Kinds(pins)
	local kinds = {}
	for _, pin in ipairs(pins) do kinds[pin.kind] = (kinds[pin.kind] or 0) + 1 end
	return kinds
end
local function Box(text)
	for _, box in ipairs(menu and menu.boxes or {}) do
		if box.text == text then return box end
	end
end
local function Ticked(text) local box = Box(text); return box and box.isSelected(box.data) end
-- the game's menu takes anything the callback returns as the response, in place of the box's own
local function Tick(text) local box = Box(text); box.returned = box.setSelected(box.data) end

FakeMenu()

--[[ The filters ]]--

local ns, env = Load()
local db = ns.db
db.opts.mapWorld = true
local all = Kinds(ns.MapSpots(db.opts))
env.ok("the test data has objectives, turn-ins and items", (all.objective or 0) > 0 and (all.turnin or 0) > 0
	and ((all.future or 0) + (all.again or 0)) > 0)
env.ok("the old form still works: MapSpots(false) has no item", (Kinds(ns.MapSpots(false)).future or 0) == 0)

db.opts.mapObjectives = false
local some = Kinds(ns.MapSpots(db.opts))
env.ok("objectives off: no objective pin, turn-ins stay", (some.objective or 0) == 0 and (some.turnin or 0) > 0)
db.opts.mapObjectives, db.opts.mapTurnIns = true, false
some = Kinds(ns.MapSpots(db.opts))
env.ok("turn-ins off: no turn-in pin, objectives stay", (some.turnin or 0) == 0 and (some.objective or 0) > 0)
local ready = false
for _, pin in ipairs(ns.MapSpots(db.opts)) do ready = ready or pin.ready end
env.ok("and no ? badge left on a shared spot", not ready)
db.opts.mapTurnIns = nil
env.ok("unset means on", (Kinds(ns.MapSpots(db.opts)).turnin or 0) > 0)
db.opts.mapTurnIns = true

-- paths: the NPC that walks (quest 103) gets no line with them off, and its tooltip does not say it walks
ns.RefreshMapPins(); env.runTimers()
local function Walker()
	for _, pin in ipairs(env.worldPins) do
		if pin.mapID == 198 and pin.x == 0.1 and pin.y == 0.2 then return pin.icon end
	end
end
local function SaysWalks()
	local icon = Walker()
	GameTooltip._lines = nil
	icon:GetScript("OnEnter")(icon)
	return table.concat(GameTooltip._lines or {}, "\n"):find("Walks the path", 1, true) ~= nil
end
env.ok("paths on: the tooltip says the NPC walks", Walker() and SaysWalks())
local logged = function(text)
	for _, line in ipairs(db.log) do if line:find(text, 1, true) then return true end end
end
env.ok("and the paths are counted", logged("2 paths"))
ns.SetOption("mapPaths", false)
env.runTimers()
env.ok("paths off: no path counted, the marker stays", logged("0 paths") and Walker() ~= nil)
env.ok("and the tooltip no longer says it walks", not SaysWalks())
ns.SetOption("mapPaths", true)

-- commands
local function why(msg) SlashCmdList.WHYDOIHAVETHISITEM(msg) end
local function Said(text) return env.strip(env.printed[#env.printed] or ""):find(text, 1, true) ~= nil end
why("map objectives")
env.ok("/why map objectives", db.opts.mapObjectives == false and Said("Map markers for quest objectives: off"))
why("map turnins")
env.ok("/why map turnins", db.opts.mapTurnIns == false and Said("Map markers for turn-ins: off"))
why("map paths")
env.ok("/why map paths", db.opts.mapPaths == false and Said("Walking paths on the map: off"))
why("map objectives"); why("map turnins"); why("map paths")
env.ok("and back on", db.opts.mapObjectives and db.opts.mapTurnIns and db.opts.mapPaths)
env.ok("no error", Errors(env) == 0)

-- an old save gets the new options on, and a button only if it had markers on
ns, env = Load({ save = { bags = true, mapWorld = true } })
env.ok("an old save: the filters are on", ns.db.opts.mapObjectives == true and ns.db.opts.mapTurnIns == true
	and ns.db.opts.mapPaths == true and ns.db.opts.mapButton == true)
env.ok("markers were on: the button shows", ns.db.opts.mapUsed == true and Shown(ns.MapButton()))


--[[ The button ]]--

ns, env = Load()
db = ns.db
local b = ns.MapButton()
env.ok("a fresh save: no button on the map", not Shown(b) and db.opts.mapUsed == false)
why = function(msg) SlashCmdList.WHYDOIHAVETHISITEM(msg) end
why("map")
b = ns.MapButton()
env.ok("markers turned on: the button shows", Shown(b) and db.opts.mapUsed == true)
env.ok("placed under the game's map pin button, without another addon's library", b._point
	and b._point[1] == "TOPLEFT" and b._point[4] == 3 and b._point[5] == -32)

env.runTimers()
local before = #env.worldPins
Click(b, "LeftButton")
env.runTimers()
env.ok("a click hides the world map markers", db.opts.mapWorld == false and #env.worldPins == 0 and before > 0)
env.ok("the minimap markers stay", db.opts.mapMinimap == true and #env.miniPins > 0)
Click(b, "LeftButton")
env.runTimers()
env.ok("a second click brings them back", db.opts.mapWorld == true and #env.worldPins == before)

why("map minimap")
Click(b, "LeftButton")
env.ok("both maps off: the button stays, to bring them back", Shown(b) and not db.opts.mapWorld
	and not db.opts.mapMinimap)
Click(b, "LeftButton")

GameTooltip._lines = nil
b:GetScript("OnEnter")(b)
local tip = table.concat(GameTooltip._lines or {}, "\n")
env.ok("hovering says what each click does", tip:find("Click: hide the map markers", 1, true)
	and tip:find("Right-click", 1, true))

Click(b, "RightButton")
env.ok("a right-click opens the menu, on the button", menu and menu.owner == b and #menu.boxes == 5)
local labels = {}
for i, box in ipairs(menu.boxes) do labels[i] = box.text end
env.ok("its five tick boxes, in order", table.concat(labels, ",")
	== "Quest objectives,Turn-ins,Items you hold,Walking paths,Minimap markers")
env.ok("each shows its setting", Ticked("Quest objectives") and Ticked("Turn-ins") and Ticked("Items you hold")
	and Ticked("Walking paths") and not Ticked("Minimap markers"))
env.ok("and keeps the menu open when ticked", Box("Turn-ins").response == MenuResponse.Refresh)
Tick("Turn-ins")
env.ok("ticking Turn-ins turns them off", db.opts.mapTurnIns == false and not Ticked("Turn-ins"))
env.ok("and returns nothing, so the menu redraws the tick", Box("Turn-ins").returned == nil)
Tick("Turn-ins")
Tick("Minimap markers")
env.ok("ticking Minimap markers turns them on", db.opts.mapMinimap == true)
Tick("Items you hold")
env.ok("ticking Items you hold", db.opts.mapItems == false)
Tick("Items you hold")
env.ok("the menu has a way to the settings", menu.buttons[1] and menu.buttons[1].text == "Settings")
local returned = menu.buttons[1].callback()
env.ok("which opens them, returning nothing so the menu closes", ns.DrawerPage() == "settings" and returned == nil)

why("map button")
env.ok("/why map button hides it", db.opts.mapButton == false and not Shown(b) and Said("Button on the world map: off"))
why("map button")
env.ok("and shows it again", Shown(b))
env.ok("no error", Errors(env) == 0)

-- no menu in the client: a right-click opens the settings instead
local savedMenu = MenuUtil
MenuUtil = nil
ns, env = Load({ save = { mapWorld = true } })
Click(ns.MapButton(), "RightButton")
env.ok("without the game's menu, a right-click opens the settings", ns.DrawerPage() == "settings"
	and Errors(env) == 0)
MenuUtil = savedMenu

-- without the map libraries there is no button
ns, env = M.Load(arg[1] or ".")
envs[#envs + 1] = env
env.noMapLibs = true
WhyDoIHaveThisItemDB.opts = { mapWorld = true }
env.fire("ADDON_LOADED", "WhyDoIHaveThisItem"); env.fire("PLAYER_LOGIN")
env.ok("no map library: no button, no error", not Shown(ns.MapButton()) and Errors(env) == 0)

-- another addon's library for map buttons: ours joins its column
local krowi = { added = 0 }
function krowi.Add(_, template, kind)
	krowi.added = krowi.added + 1
	krowi.template = template
	return CreateFrame(kind)
end
function krowi.SetPoints() krowi.stacked = (krowi.stacked or 0) + 1 end
ns, env = Load({ krowi = krowi, save = { mapWorld = true } })
env.ok("with the library: added through it, once", krowi.added == 1 and krowi.template == nil
	and Shown(ns.MapButton()))
local stacked = krowi.stacked or 0
SlashCmdList.WHYDOIHAVETHISITEM("map button")
env.ok("hiding it restacks the column", (krowi.stacked or 0) > stacked and not Shown(ns.MapButton()))
env.ok("no error", Errors(env) == 0)

for _, earlier in ipairs(envs) do
	if earlier ~= env then env.failed = env.failed + earlier.failed end
end
env.Finish()
