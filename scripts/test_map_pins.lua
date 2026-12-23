-- Map pins: the pin libraries, and /why map test putting a pin on each quest's next step
local M = dofile((arg[1] or ".") .. "/scripts/mock.lua")
local ns, env = M.Load(arg[1] or ".")

local function Start()
	local fire = env.fire
	fire("ADDON_LOADED", "WhyDoIHaveThisItem"); fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD"); fire("QUEST_LOG_UPDATE")
	env.runTimers()
end
Start()

env.ok("libraries found", ns.MapLibs() ~= nil)
local placed = ns.TestMapPins()
-- the mock log has quests 100 and 101; quest 100's next step is known (Bear Keeper or Angry Bear on map 198)
env.ok("a test pin per quest with a known next step", placed >= 1 and #env.worldPins == placed and #env.miniPins == placed)
env.ok("on the quest's map, in 0..1 coordinates",
	env.worldPins[1].mapID == 198 and env.worldPins[1].x <= 1 and env.worldPins[1].y <= 1)
env.ok("the database's 40, 50 becomes 0.4, 0.5", env.worldPins[1].x == 0.4 and env.worldPins[1].y == 0.5)
env.ok("the minimap pin has its own frame", env.miniPins[1].icon ~= env.worldPins[1].icon)

local first = env.worldPins[1].icon
ns.TestMapPins()
env.ok("placing again replaces the pins", #env.worldPins == placed and #env.miniPins == placed)
env.ok("and reuses the frames", env.worldPins[1].icon == first)

SlashCmdList.WHYDOIHAVETHISITEM("map test")
env.ok("the command says how many", env.printed[#env.printed]:find("test pin"))
env.ok("plural for two", env.printed[#env.printed]:find("2 test pins placed. Open the map to check them.", 1, true))

ns.db.slots = { [1] = { id = 100 } }
SlashCmdList.WHYDOIHAVETHISITEM("map test")
env.ok("singular for one", env.printed[#env.printed]:find("1 test pin placed.", 1, true))

-- without the libraries nothing is placed and nothing breaks
ns, env = M.Load(arg[1] or ".")
env.noMapLibs = true
Start()
env.ok("no libraries", ns.MapLibs() == nil)
env.ok("no pins without them", ns.TestMapPins() == 0 and #env.worldPins == 0 and #env.miniPins == 0)

env.Finish()
