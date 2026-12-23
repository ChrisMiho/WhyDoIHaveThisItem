-- MapSpots.lua: the pins for the quests in the log, thinned and merged
local M = dofile((arg[1] or ".") .. "/scripts/mock.lua")
local ns, env = M.Load(arg[1] or ".")
env.AddMapQuests()
local fire = env.fire
fire("ADDON_LOADED", "WhyDoIHaveThisItem"); fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD"); fire("QUEST_LOG_UPDATE")
env.runTimers()

local N = {}
for q = 100, 108 do N[q] = ns.slotOf[q] end
env.ok("every mock quest has a number", N[100] and N[101] and N[102] and N[103] and N[104] and N[105] and N[106] and N[107] and N[108])

local pins
local function Read() pins = ns.MapSpots() end
local function All(kind, n)
	local found = {}
	for _, p in ipairs(pins) do
		if (not kind or p.kind == kind) and tContains(p.numbers, n) then found[#found + 1] = p end
	end
	return found
end
local function Find(kind, n) return All(kind, n)[1] end
local function At(x, y)
	for _, p in ipairs(pins) do if p.x == x and p.y == y then return p end end
end
local function Lines(pin) return pin and table.concat(pin.lines, "\n") or "" end

Read()

-- the spots, straight from Steps.lua
local two = ns.ObjectiveSpots(102)
env.ok("every unfinished objective gets spots, not only the first",
	#two == 2 and two[1].text == "Angry Bear slain: 0/8" and two[2].spots[1].name == "Odd Altar")
env.ok("turn-in and start spots", ns.TurnInSpots(103)[1].name == "Bear Keeper"
	and ns.StartSpots(106)[1].name == "Bear Keeper" and #ns.StartSpots(103) == 0)
local placed = ns.PlaceSpot(ns.TurnInSpots(103)[1])
env.ok("a spot on its map", placed and placed.mapID == 198 and placed.x == 10 and placed.y == 20
	and placed.name == "Bear Keeper")
env.ok("a spot in a dungeon has no place", ns.PlaceSpot(ns.ObjectiveSpots(104)[1].spots[1]) == nil)

env.ok("a pin for each objective", At(40, 50) ~= nil and At(70, 70) ~= nil and tContains(At(70, 70).numbers, N[102]))
env.ok("nearby spawns of one target merge", #All("objective", N[100]) == 1)
env.ok("a ready quest gets a turn-in pin", Find("turnin", N[103]) ~= nil and Find("turnin", N[103]).ready == true)
env.ok("a quest that is not ready gets no turn-in pin", Find("turnin", N[100]) == nil)
env.ok("a dungeon target gets no pin at all", Find(nil, N[104]) == nil)

local wolves = All("objective", N[105])
local lowest, highest = 100, 0
for _, p in ipairs(wolves) do lowest, highest = math.min(lowest, p.y), math.max(highest, p.y) end
env.ok("one objective adds at most PER_OBJECTIVE pins", #wolves == 12)
env.ok("the ones kept are spread through the list", lowest == 7 and highest == 82)

env.ok("label for one, two and more quests", ns.PinLabel({ numbers = { 7 } }) == "7"
	and ns.PinLabel({ numbers = { 3, 7 } }) == "3/7" and ns.PinLabel({ numbers = { 3, 7, 9 } }) == "3+")

local keeper = At(10, 20)
env.ok("an objective and a turn-in on one spot make one turn-in pin", keeper and keeper.kind == "turnin"
	and keeper.ready == true and #keeper.numbers == 2 and keeper.numbers[1] < keeper.numbers[2])
env.ok("never more than MAX_PINS", #pins <= 400)

env.ok("an objective the game does not list gets no pin", Find(nil, N[107]) == nil)
env.ok("an event objective still gets the database's extra spot",
	At(80, 80) ~= nil and tContains(At(80, 80).numbers, N[108]))
local unlisted = ns.NextStep(107)
env.ok("the next step still falls back on it", unlisted ~= nil and unlisted.name == "Angry Bear")

local altar = At(70, 70)
env.ok("tooltip lines: number and title, objective, target",
	#altar.lines == 1 and altar.lines[1] == "#" .. N[102] .. " Two Things\nAltar used: 0/1\nOdd Altar")
env.ok("turn-in line", Lines(keeper):find("#" .. N[103] .. " Ready One\nTurn in\nBear Keeper", 1, true) ~= nil)

-- progress is read afresh, though the spots are remembered
env.objectives[102][2].text = "Altar used: 0/2"
Read()
env.ok("the objective text follows the game", Lines(At(70, 70)):find("Altar used: 0/2", 1, true) ~= nil)

-- a finished objective loses its pins
env.objectives[102][2].finished = true
Read()
env.ok("a finished objective has no pin", At(70, 70) == nil)

-- nothing the database can place is left: no falling back on what is already done
env.objectives[102] = { { type = "object", text = "Altar used: 1/1", finished = true },
	{ type = "event", text = "Listen to the altar" } }
Read()
env.ok("an unplaceable objective does not pin a finished one", At(70, 70) == nil)
env.objectives[102] = { { type = "monster", text = "Angry Bear slain: 8/8", finished = true },
	{ type = "object", text = "Altar used: 1/1", finished = true }, { type = "event", text = "Listen to the altar" } }
Read()
env.ok("a quest with only unplaceable objectives left has no pin", Find(nil, N[102]) == nil)
local step = ns.NextStep(102)
env.ok("the next step still takes the database's first objective", step ~= nil and step.name == "Angry Bear")

-- quest 100 ready too: two quests share the Bear Keeper
env.complete[100] = true
Read()
keeper = At(10, 20)
env.ok("pins on one spot become one pin, listing every quest",
	keeper and tContains(keeper.numbers, N[100]) and tContains(keeper.numbers, N[103]) and #keeper.lines >= 2)
env.ok("ShowOnMap still pins the next step", ns.ShowOnMap(100) == true)

-- the game lists no objectives: the turn-in, ready or not, once the quest log can be trusted
env.objectives[104] = {}
env.objectives[107] = {} -- the database could still place this one: no pin from that either
ns.settled = false
Read()
env.ok("no pin from an empty list before the log is settled", Find(nil, N[104]) == nil and Find(nil, N[107]) == nil)
env.ok("a ready quest has its turn-in pin even so", Find("turnin", N[103]) ~= nil)
ns.settled = true
Read()
env.ok("no objectives means a turn-in pin", Find("turnin", N[104]) ~= nil)

env.Finish()
