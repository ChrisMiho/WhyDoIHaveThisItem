-- Steps.lua: a quest's own text, its next step, and the map pin
local M = dofile((arg[1] or ".") .. "/scripts/mock.lua")
local ns, env = M.Load(arg[1] or ".")
local fire = env.fire
fire("ADDON_LOADED", "WhyDoIHaveThisItem"); fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD"); fire("QUEST_LOG_UPDATE")
env.runTimers()

-- quest text: from the quest log, else the database's objective line
local objective, story = ns.QuestText(100)
env.ok("text from the log", objective == "Collect 5 Bear Paws." and story == "The bears are angry.")
objective, story = ns.QuestText(101)
env.ok("text from the database", objective == "Bring back 3 fangs." and story == nil)
env.ok("no text", ns.QuestText(99999) == nil)

-- next step of an unfinished item objective: what drops the item, in the player's map
local place = ns.NextStep(100)
env.ok("objective step", place and place.name == "Angry Bear" and place.mapID == 198 and place.x == 40 and place.y == 50
	and place.why == "Bear Paw: 0/5" and not place.turnIn)

-- a quest with no objectives ("Ascension...": find Rexxar): its next step is the turn-in
place = ns.NextStep(301)
env.ok("no objectives means turn in", place and place.turnIn and place.name == "Bear Keeper")

-- someone inside a dungeon: the dungeon's door, and the dungeon named
place = ns.NextStep(302)
env.ok("inside a dungeon", place and place.inside == "Blackrock Spire" and place.mapID == 198 and place.x == 30
	and place.name == "Deep Keeper")

-- a ready quest: the turn-in NPC
env.complete[100] = true
place = ns.NextStep(100)
env.ok("turn-in step", place and place.name == "Bear Keeper" and place.turnIn and place.x == 10)

-- the pin: the game's waypoint at the spot, the map opened on it, one line in chat
local printed = #env.printed
env.ok("pin placed", ns.ShowOnMap(100) == true)
local point = env.waypoints[#env.waypoints]
env.ok("pin spot", point and point.map == 198 and math.abs(point.x - 0.10) < 1e-9 and math.abs(point.y - 0.20) < 1e-9)
env.ok("map opened", env.openedMaps[#env.openedMaps] == 198 and env.superTracked == true)
local line = env.strip(env.printed[printed + 1] or "")
env.ok("chat line", line == "Why? Map pin: Bear Keeper, Mount Hyjal \194\183 turn in")
if line ~= "Why? Map pin: Bear Keeper, Mount Hyjal \194\183 turn in" then env.realprint("  got " .. line) end
env.complete[100] = nil

-- nothing known: no pin, the zone's map when the database names one, and a line saying so
printed = #env.printed
env.ok("no spot", ns.ShowOnMap(99999) == false and env.strip(env.printed[printed + 1]) == "Why? No map spot known for this quest.")

-- only a zone is known and it is a dungeon: the pin goes to the dungeon's door, as for anyone
-- inside one (the dungeon's own map has no art in this client, and opening it is a Lua error)
place = ns.NextStep(303)
env.ok("dungeon zone means its door", place and place.inside == "Blackrock Spire" and place.mapID == 198 and place.x == 30)
printed = #env.printed
env.ok("dungeon zone pinned", ns.ShowOnMap(303) == true and env.openedMaps[#env.openedMaps] == 198)
line = env.strip(env.printed[printed + 1] or "")
env.ok("dungeon zone chat line", line == "Why? Map pin: inside Blackrock Spire")
if line ~= "Why? Map pin: inside Blackrock Spire" then env.realprint("  got " .. line) end

-- a zone whose map the client cannot draw is never opened
local opened = #env.openedMaps
printed = #env.printed
env.ok("undrawn zone map stays shut", ns.ShowOnMap(304) == false and #env.openedMaps == opened
	and env.strip(env.printed[printed + 1]) == "Why? No map spot known for this quest.")

local errors = 0
for _, l in ipairs(env.printed) do if l:find("wrong") then errors = errors + 1; env.realprint("  " .. l) end end
env.ok("no errors", errors == 0)
env.Finish()
