-- MapSpots.lua: the pins for the quests in the log and the quest items held, thinned and merged
local M = dofile((arg[1] or ".") .. "/scripts/mock.lua")
local ns, env = M.Load(arg[1] or ".")
env.AddMapQuests()
env.AddMapItems()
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

-- a quest in the log with an item in the bank. The game forgets ns.bankSpots when it reads the bank.
local function Bank(counts)
	ns.db.bank, ns.bankSpots = counts, nil
	Read()
end
Bank({ [501] = 1 })
local bear = Find("objective", N[100])
env.ok("a quest in the log with an item in the bank: its pins carry the bank flag", bear and bear.bank == true)
env.ok("and say what is in the bank, after the quest's own lines",
	bear and bear.lines[1]:match("\nBear Paw: 1 in bank$") ~= nil and bear.lines[1]:find("^#") ~= nil)
-- the altar: quest 102 alone
env.ok("a quest with nothing in the bank has no flag", not At(70, 70).bank
	and not Lines(At(70, 70)):find("in bank", 1, true))
Bank({})
bear = Find("objective", N[100])
env.ok("moved out of the bank: the flag and the line go at the next call",
	bear.bank ~= true and not Lines(bear):find("in bank", 1, true))
-- an item of the quest whose name the client has not loaded
ns.db.slots[N[100]].items[999999] = true
ns.RebuildIndex()
Bank({ [999999] = 2, [501] = 6 })
env.ok("a line for each item, in ID order; one with no name yet goes by its number",
	Lines(Find("objective", N[100])):find("\nBear Paw: 6 in bank\nItem 999999: 2 in bank", 1, true) ~= nil)
ns.db.slots[N[100]].items[999999] = nil
ns.RebuildIndex()
Bank({})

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

-- the quest items held: blue at the turn-in, yellow where the quest starts
ns.db.bank = { [550] = 3 }
Read()

-- the pin of one kind on the spot of a mock NPC
local NPCS = { ["Token Taker"] = { 30, 30 }, ["Letter Writer"] = { 25, 35 }, ["Map Reader"] = { 45, 25 },
	["Chain Master"] = { 55, 15 }, ["Map Giver"] = { 65, 45 } }
local function Named(kind, name)
	local p = At(NPCS[name][1], NPCS[name][2])
	return p and p.kind == kind and p or nil
end
local function ItemPins()
	local found = {}
	for _, p in ipairs(pins) do
		if p.kind == "again" or p.kind == "future" then found[#found + 1] = p end
	end
	return found
end
local function NoPinFor(item)
	for _, p in ipairs(pins) do
		-- an item's name has its own line, unlike in an objective's "Bear Paw: 0/5"
		if Lines(p):find(item .. "\n", 1, true) then return false end
	end
	return true
end
local function Letter() return Named("future", "Letter Writer") end

local token = Named("again", "Token Taker")
env.ok("a blue item is pinned where its quest is handed in", token ~= nil and token.bank == false
	and token.faded == false and #token.numbers == 0 and ns.PinLabel(token) == "!")
env.ok("item tooltip lines: item, count, quest", token ~= nil and #token.lines == 1
	and env.strip(token.lines[1]) == "Rep Token\n2 in bags\nRep Turn-in")
env.ok("a yellow item is pinned where its quest starts", Letter() ~= nil)
env.ok("in the bank only: the bank flag", Letter() and Letter().bank == true)
env.ok("a quest above the player's level is faded and says so",
	Letter() and Letter().faded == true and Lines(Letter()):find("\nNeeds level 70", 1, true) ~= nil)
env.ok("an item that starts its quest is pinned at the turn-in",
	Named("future", "Map Reader") ~= nil and Named("future", "Map Reader").faded == false)
env.ok("and not where that quest starts", At(65, 45) == nil)
local chain = Named("future", "Chain Master")
env.ok("a chain leftover is pinned where the later quest starts; two items share the pin",
	chain ~= nil and #chain.lines == 2 and Lines(chain):find("Chain Badge", 1, true) ~= nil
	and Lines(chain):find("Chain Leftover", 1, true) ~= nil)
env.ok("no quest ID, no pin", ns.Classify(552).kind == "again" and NoPinFor("Hand-in Token"))
ns.KnownEntry(552).quests = { 203 } -- the same line, now naming its quest
Read()
env.ok("a hand-picked line's quests give its pin", Lines(At(10, 20)):find("Hand-in Token\n", 1, true) ~= nil)
ns.KnownEntry(552).quests = nil
Read()
env.ok("an item of a quest in the log adds no item pin", NoPinFor("Bear Paw") and NoPinFor("Wolf Fang"))

env.ok("an item whose hand-in or start is inside a dungeon gets no pin", ns.Classify(554).kind == "again"
	and ns.Classify(555).kind == "future" and NoPinFor("Deep Token") and NoPinFor("Deep Note") and At(30, 40) == nil)

local shared = At(10, 20)
env.ok("a numbered pin wins a shared spot and still lists the item", shared and shared.kind == "turnin"
	and Lines(shared):find("Keeper Charm", 1, true) ~= nil)

pins = ns.MapSpots(false)
env.ok("the setting off: only the log's pins", #ItemPins() == 0 and #pins > 0 and NoPinFor("Keeper Charm"))
pins = ns.MapSpots(true)
env.ok("the setting on: item pins", #ItemPins() > 0)

ns.db.bank = { [550] = 3, [502] = 3 }
Read()
env.ok("copies in both places: both counted, no bank flag", Named("again", "Token Taker").bank == false
	and Lines(Named("again", "Token Taker")):find("2 in bags, 3 in bank", 1, true) ~= nil)

-- what a yellow pin is faded for follows the character
env.level = 70
Read()
env.ok("the level reached: no longer faded", Letter().faded == false and not Lines(Letter()):find("Needs", 1, true))
env.quests[201].preQuestSingle = { 302 }
Read()
env.ok("an unfinished earlier quest fades and names it", Letter().faded == true
	and env.strip(Lines(Letter())):find("After: Dungeon Turn-in", 1, true) ~= nil)
env.quests[201].preQuestSingle = { 302, 301 } -- any one of them will do
Read()
env.ok("one finished earlier quest is enough", Letter().faded == false)

-- a group of earlier quests: all of them are needed
env.quests[201].preQuestSingle = nil
local function After(group)
	env.quests[201].preQuestGroup = group
	Read()
	return Letter().faded, env.strip(Lines(Letter())):match("After: [^\n(]*[^\n( ]")
end
local faded, after = After({ 301, 302, 103 })
env.ok("one unfinished quest of a group fades and the first is named", faded == true and after == "After: Dungeon Turn-in")
faded, after = After({ 301, 600 })
env.ok("a finished group does not fade", faded == false and after == nil)
faded, after = After({ -301, -302 })
env.ok("a negative entry is that quest", faded == true and after == "After: Dungeon Turn-in")
env.quests[302].exclusiveTo = { 300 }
env.ok("a finished other branch counts for a group entry", After({ 301, 302 }) == false)
env.ok("but not for a negative one", After({ -302 }) == true)
env.quests[302].exclusiveTo, env.quests[201].preQuestGroup = nil, nil

-- a database still being indexed gives no pin, and the pin comes once it is ready
local index = ns.needIndex
ns.needIndex, ns.indexBuilding = nil, true
wipe(ns.classCache); wipe(ns.lookupCache)
Read()
env.ok("no item pins while the item index builds", #ItemPins() == 0)
ns.needIndex, ns.indexBuilding = index, false
wipe(ns.lookupCache)
Read()
env.ok("the item pins come once it is built", Letter() ~= nil and Named("again", "Token Taker") ~= nil)

-- one spot: quest 100 (ready) and quest 103 hand in to the Bear Keeper, and the Keeper Charm goes there
local function Keeper() return At(10, 20) end
Bank({ [501] = 1 })
env.ok("merged pin: flagged when any of its quests has an item in the bank",
	Keeper().bank == true and #Keeper().numbers >= 2)
local mine
for i, n in ipairs(Keeper().numbers) do
	if n == N[100] then mine = i end
end
env.ok("and the bank line sits under its own quest",
	mine ~= nil and Keeper().lines[mine]:find("Bear Paw: 1 in bank", 1, true) ~= nil
	and select(2, Lines(Keeper()):gsub("Bear Paw: 1 in bank", "")) == 1)
Bank({ [553] = 1 })
ns.CountBags()[553] = nil
env.ok("merged pin: an item pin wholly in the bank does not flag a numbered one",
	Lines(Keeper()):find("Keeper Charm", 1, true) ~= nil and Keeper().bank ~= true)

env.Finish()
