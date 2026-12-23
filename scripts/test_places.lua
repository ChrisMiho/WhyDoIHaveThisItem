-- Places.lua: where quests were picked up and turned in, and the markers that memory gives
local M = dofile((arg[1] or ".") .. "/scripts/mock.lua")

-- each Load counts its own failures, and this file loads several: add them up for the exit code
local envs = {}
local WEEKLY = 96087 -- a Forever quest the database does not know

-- saved: what the account's save holds before the addon loads
local function Load(saved)
	local ns, env = M.Load(arg[1] or ".")
	envs[#envs + 1] = env
	WhyDoIHaveThisItemPlaces = saved
	env.AddMapQuests()
	env.log[#env.log + 1] = { title = "In Demand - Plague Records", questID = WEEKLY }
	env.objectives[WEEKLY] = { { type = "item", text = "Plague Record: 0/5" } }
	local fire = env.fire
	fire("ADDON_LOADED", "WhyDoIHaveThisItem"); fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD")
	fire("QUEST_LOG_UPDATE")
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
local function PinOf(ns, questID)
	for _, pin in ipairs((ns.MapSpots())) do
		if tContains(pin.numbers, ns.slotOf[questID]) then return pin end
	end
end
local function Lines(pin) return pin and table.concat(pin.lines, "\n") or "" end

local NPC = { name = "Chromie", guid = "Creature-0-1-2-3-4-5" }


--[[ Remembering ]]--

local ns, env = Load(nil)
local fire = env.fire
local quests = ns.places.quests
env.ok("a save from before the memory existed loads", type(WhyDoIHaveThisItemPlaces) == "table"
	and ns.places == WhyDoIHaveThisItemPlaces and next(quests) == nil and Errors(env) == 0)

env.talker, env.position = NPC, { 0.5012, 0.25 }
fire("QUEST_DETAIL")
fire("QUEST_ACCEPTED", 3, WEEKLY) -- (log index, quest ID)
local start = quests[WEEKLY] and quests[WEEKLY].start[1]
env.ok("accepting a quest remembers the map, the position and who gave it", start and start.mapID == 198
	and start.x == 50.12 and start.y == 25 and start.name == "Chromie" and start.faction == "Horde")
env.ok("and nothing about a turn-in yet", quests[WEEKLY].turnin == nil)

env.talker, env.position = { name = "Archivist", guid = "GameObject-0-1-2-3-4-5" }, { 0.7, 0.3 }
fire("QUEST_COMPLETE")
fire("QUEST_TURNED_IN", WEEKLY)
local turnin = quests[WEEKLY].turnin[1]
env.ok("turning it in remembers that spot too", turnin and turnin.x == 70 and turnin.y == 30
	and turnin.name == "Archivist" and quests[WEEKLY].start[1].name == "Chromie")

-- the window is already closing when the event arrives
quests[WEEKLY] = nil
env.talker, env.position = NPC, { 0.2, 0.2 }
fire("QUEST_COMPLETE")
env.talker = nil
fire("QUEST_FINISHED")
fire("QUEST_TURNED_IN", WEEKLY)
env.ok("the NPC of a window that just closed still counts",
	quests[WEEKLY] and quests[WEEKLY].turnin[1] and quests[WEEKLY].turnin[1].name == "Chromie")

-- an NPC that walks is met in several places: the last few are kept, newest first
local function TurnInAt(x, y)
	env.talker, env.position = NPC, { x, y }
	fire("QUEST_COMPLETE"); fire("QUEST_TURNED_IN", WEEKLY)
end
TurnInAt(0.6, 0.6)
local met = quests[WEEKLY].turnin
env.ok("a turn-in somewhere else is kept beside the earlier one", #met == 2 and met[1].x == 60 and met[2].x == 20)
TurnInAt(0.21, 0.2)
env.ok("one close to a spot already known replaces it", #met == 2 and met[1].x == 21 and met[2].x == 60)
TurnInAt(0.4, 0.8); TurnInAt(0.8, 0.4)
env.ok("at most three spots per step, the newest", #met == 3 and met[1].x == 80 and met[2].x == 40 and met[3].x == 21)

-- nobody to talk to
local function NotRemembered(name, talker, position, secrets)
	local n = {}
	ns, env = Load(nil)
	env.talker, env.position, env.secrets = talker, position, secrets
	env.fire("QUEST_DETAIL")
	env.fire("QUEST_ACCEPTED", WEEKLY)
	env.fire("QUEST_TURNED_IN", WEEKLY)
	env.runTimers()
	n.empty = next(ns.places.quests) == nil
	env.ok(name, n.empty and Errors(env) == 0)
end
NotRemembered("nobody talked to: nothing is remembered", nil, { 0.5, 0.5 })
NotRemembered("a quest shared by another player is not remembered",
	{ name = "Friend", guid = "Player-1-2", player = true }, { 0.5, 0.5 })
NotRemembered("nor one started from an item", { name = "Old Letter", guid = "Item-1-0-2" }, { 0.5, 0.5 })
NotRemembered("no position (inside a dungeon): nothing is remembered", NPC, nil)
NotRemembered("a secret position is skipped without an error", NPC, { 0.31, 0.41 }, { [0.31] = true })
NotRemembered("a secret map too", NPC, { 0.5, 0.5 }, { [198] = true })
NotRemembered("and a secret name", NPC, { 0.5, 0.5 }, { Chromie = true })

-- only the most recent quests are kept
ns, env = Load(nil)
env.talker, env.position = NPC, { 0.5, 0.5 }
for questID = 1, 520 do
	ns.places.quests[questID + 200000] = { seen = questID, start = { mapID = 198, x = 1, y = 1 } }
end
env.fire("QUEST_ACCEPTED", WEEKLY)
local kept = 0
for _ in pairs(ns.places.quests) do kept = kept + 1 end
env.ok("at most 500 quests are remembered, the newest ones", kept == 500 and ns.places.quests[WEEKLY] ~= nil
	and ns.places.quests[200001] == nil and ns.places.quests[200520] ~= nil)


--[[ The marker ]]--

ns, env = Load({ quests = { [WEEKLY] = { seen = 1, start = { mapID = 198, x = 33, y = 44, name = "Chromie", faction = "Horde" } } } })
env.ok("a quest that is not ready gets no marker from memory", PinOf(ns, WEEKLY) == nil)

env.complete[WEEKLY] = true
local pin = PinOf(ns, WEEKLY)
env.ok("ready, the database knows no spot: a turn-in marker where it was picked up",
	pin and pin.kind == "turnin" and pin.ready == true and pin.mapID == 198 and pin.x == 33 and pin.y == 44)
env.ok("its tooltip says so, and warns that the turn-in is not known", env.strip(Lines(pin)) == "#" .. ns.slotOf[WEEKLY]
	.. " In Demand - Plague Records\nPicked up here\nChromie\nTurn-in spot unknown. Look this quest up.")
env.ok("the warning is colored", Lines(pin):find("|cffff9933Turn-in spot unknown", 1, true) ~= nil)

-- turned in once: that spot is the one to go to
env.talker, env.position = { name = "Archivist", guid = "Creature-0-1-2-3-4-6" }, { 0.7, 0.3 }
ns.RememberPlace(WEEKLY, "turnin")
pin = PinOf(ns, WEEKLY)
env.ok("a remembered turn-in wins over the pick-up spot", pin and pin.x == 70 and pin.y == 30 and pin.ready == true)
env.ok("and its tooltip says where the spot comes from", Lines(pin) == "#" .. ns.slotOf[WEEKLY]
	.. " In Demand - Plague Records\nTurn in\nArchivist\nWhere you turned this in last time")

-- met somewhere else the time before: both spots are marked, and say which is which
table.insert(ns.places.quests[WEEKLY].turnin, { mapID = 198, x = 90, y = 90, name = "Archivist", faction = "Horde" })
ns.placesVersion = ns.placesVersion + 1
local older
for _, p in ipairs((ns.MapSpots())) do
	if p.x == 90 and p.y == 90 then older = p end
end
env.ok("an earlier turn-in spot has its own marker, and says it is an earlier one",
	older and older.ready == true and Lines(older):find("\nWhere you turned this in before$") ~= nil
	and Lines(PinOf(ns, WEEKLY)):find("last time", 1, true) ~= nil)
table.remove(ns.places.quests[WEEKLY].turnin)
ns.placesVersion = ns.placesVersion + 1

-- drawn like any turn-in marker, and hovering shows the words
ns.db.opts.mapWorld = true
ns.RefreshMapPins(); env.runTimers()
local icon
for _, drawn in ipairs(env.worldPins) do
	if drawn.x == 0.7 and drawn.y == 0.3 then icon = drawn.icon end
end
env.ok("the marker is drawn with the ? badge", icon ~= nil and icon.badgeText:IsShown())
if icon then
	icon:GetScript("OnEnter")(icon)
	env.ok("hovering it says where the spot comes from",
		table.concat(GameTooltip._lines or {}, "\n"):find("Where you turned this in last time", 1, true) ~= nil)
end

-- the database wins
ns.places.quests[103] = { seen = 2, turnin = { mapID = 198, x = 60, y = 60, name = "Someone Else" } }
ns.placesVersion = ns.placesVersion + 1
pin = PinOf(ns, 103)
env.ok("the database's turn-in spot wins over memory", pin and pin.x == 10 and pin.y == 20
	and Lines(pin):find("Bear Keeper", 1, true) ~= nil and not Lines(pin):find("last time", 1, true))
local step = ns.NextStep(103)
env.ok("for Show on map too", step and step.name == "Bear Keeper" and step.from == nil)

-- keeping the memory honest once the database knows the step
local function Logged(text)
	local n = 0
	for _, line in ipairs(ns.db.log) do
		if line:find(text, 1, true) then n = n + 1 end
	end
	return n
end
env.ok("far from the database's one spot: ours is kept, and the log says they disagree",
	ns.places.quests[103] ~= nil and #ns.places.quests[103].turnin == 1
	and Logged("place disagrees with the database: quest 103 turnin") == 1)
ns.placesVersion = ns.placesVersion + 1
PinOf(ns, 103)
env.ok("said once a session, not at every redraw", Logged("place disagrees with the database: quest 103 turnin") == 1)
ns.places.quests[103] = { seen = 2, turnin = { { mapID = 198, x = 11, y = 21, name = "Bear Keeper" } } }
ns.placesVersion = ns.placesVersion + 1
PinOf(ns, 103)
env.ok("close to the database's one spot: ours is dropped", ns.places.quests[103] == nil
	and Logged("place dropped: quest 103 turnin - the database knows the same spot now") == 1)
-- the database has many spots for the walker quest 109 hands in to
env.log[#env.log + 1] = { title = "Walker Hand-in", questID = 109 }
env.complete[109] = true
env.fire("QUEST_LOG_UPDATE"); env.runTimers()
ns.places.quests[109] = { seen = 3, turnin = { { mapID = 198, x = 99, y = 99, name = "Many Wolves" } },
	start = { { mapID = 198, x = 50, y = 50, name = "Giver" } } }
ns.placesVersion = ns.placesVersion + 1
pin = PinOf(ns, 109)
env.ok("the database has several spots: it wins and ours is dropped, however far",
	pin ~= nil and ns.places.quests[109] ~= nil and #ns.places.quests[109].turnin == 0
	and Logged("place dropped: quest 109 turnin - the database has") == 1)
env.ok("a step the database does not know keeps its memory", #ns.places.quests[109].start == 1)

-- Show on map
wipe(env.printed)
for i = #env.waypoints, 1, -1 do env.waypoints[i] = nil end
env.ok("Show on map puts the pin on the remembered spot", ns.ShowOnMap(WEEKLY) == true
	and env.waypoints[1] and env.waypoints[1].map == 198 and math.abs(env.waypoints[1].x - 0.7) < 1e-9)
env.ok("and says where the spot comes from", env.strip(table.concat(env.printed, "\n"))
	:find("Map pin: Archivist, Mount Hyjal \194\183 where you turned this in last time", 1, true) ~= nil)
ns.places.quests[WEEKLY].turnin = nil
ns.placesVersion = ns.placesVersion + 1
wipe(env.printed)
ns.ShowOnMap(WEEKLY)
env.ok("with only the pick-up spot it warns", env.strip(table.concat(env.printed, "\n"))
	:find("Chromie, Mount Hyjal \194\183 picked up here. Turn-in spot unknown. Look this quest up.", 1, true) ~= nil)

-- a spot seen by the other faction is not this character's
ns.places.quests[WEEKLY].start[1].faction = "Alliance"
ns.placesVersion = ns.placesVersion + 1
env.ok("a spot of the other faction gives no marker", PinOf(ns, WEEKLY) == nil)
env.ok("nor a map pin", ns.NextStep(WEEKLY) == nil)
env.ok("no errors", Errors(env) == 0)


--[[ Damaged saves ]]--

ns, env = Load("junk")
env.ok("a save that is not a table loads", type(ns.places.quests) == "table" and Errors(env) == 0)

ns, env = Load({ quests = { bad = 1, [5] = "x", [WEEKLY] = { turnin = { mapID = "x" }, start = "y" } } })
env.complete[WEEKLY] = true
env.ok("damaged entries are dropped", ns.places.quests.bad == nil and ns.places.quests[5] == nil)
env.ok("and a damaged spot gives no marker and no error", PinOf(ns, WEEKLY) == nil
	and ns.NextStep(WEEKLY) == nil and Errors(env) == 0)

local failed = 0
for _, e in ipairs(envs) do failed = failed + e.failed end
os.exit(failed > 0 and 1 or 0)
