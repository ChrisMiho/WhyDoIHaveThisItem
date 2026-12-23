-- Hide the game's tracker: with the setting on, the game's own quest tracker is hidden again every
-- time the game shows it, never hidden or shown in combat, and left to Questie while Questie's
-- tracker is on
local M = dofile((arg[1] or ".") .. "/scripts/mock.lua")
local ns, env = M.Load(arg[1] or ".")
local fire = env.fire

-- the game's tracker, counting what is done to it; combat can be switched on
local tracker = env.widget("tracker")
ObjectiveTrackerFrame = tracker
local hides, shows, combat = 0, 0, false
rawset(tracker, "Hide", function(self) hides = hides + 1; self._shown = false end)
rawset(tracker, "Show", function(self) shows = shows + 1; self._shown = true end)
function InCombatLockdown() return combat end
-- the game shows its tracker by itself: on an update that finds something to list
local function GameShows()
	tracker._shown = true
	local onShow = tracker._scripts.OnShow
	if onShow then onShow(tracker) end
end

fire("ADDON_LOADED", "WhyDoIHaveThisItem"); fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD"); fire("QUEST_LOG_UPDATE")
env.runTimers()
local db = WhyDoIHaveThisItemDB

-- off by default: the game's tracker is not touched
env.ok("off by default", db.opts.hideTracker == false)
env.ok("off: the tracker is left alone", tracker:IsShown() and hides == 0 and tracker._scripts.OnShow == nil)

-- on: hidden at once, and again whenever the game shows it
SlashCmdList.WHYDOIHAVETHISITEM("pinned hidetracker")
env.ok("the command turns it on", db.opts.hideTracker == true and env.printed[#env.printed]:find("quest tracker"))
env.ok("on: hidden at once", not tracker:IsShown() and hides == 1)
GameShows()
env.ok("the game shows it: hidden again", not tracker:IsShown() and hides == 2)
tracker._shown = true -- a /reload or a loading screen brings it back
fire("PLAYER_ENTERING_WORLD")
env.ok("after a loading screen: hidden again", not tracker:IsShown() and hides == 3)

-- in combat it is never hidden: made invisible, and hidden once the fight ends
combat = true
GameShows()
env.ok("in combat: not hidden, but invisible", tracker:IsShown() and hides == 3 and tracker:GetAlpha() == 0)
local function Invisible()
	local n = 0
	for _, line in ipairs(db.log) do
		if line:find("game tracker: invisible", 1, true) then n = n + 1 end
	end
	return n
end
GameShows()
GameShows()
env.ok("one log line for the fight, not one a show", Invisible() == 1)
combat = false
fire("PLAYER_REGEN_ENABLED")
env.ok("the fight ends: hidden", not tracker:IsShown() and hides == 4)

-- off: shown again at once
ns.SetOption("hideTracker", false)
env.ok("off: shown again at once", tracker:IsShown() and shows == 1 and tracker:GetAlpha() == 1)
GameShows()
env.ok("off: it stays shown", tracker:IsShown() and hides == 4)
ns.SetOption("hideTracker", false)
env.ok("off again: nothing more to give back", shows == 1)

-- turned off in combat: visible again where it only was invisible, shown after the fight where it was hidden
ns.SetOption("hideTracker", true)
combat = true
ns.SetOption("hideTracker", false)
env.ok("off in combat: not shown yet", not tracker:IsShown() and shows == 1 and tracker:GetAlpha() == 1)
combat = false
fire("PLAYER_REGEN_ENABLED")
env.ok("the fight ends: shown", tracker:IsShown() and shows == 2)

-- Questie's tracker is on: Questie hides the game's tracker itself, the addon does nothing
Questie = { db = { profile = { trackerEnabled = true } } }
local hidesBefore, showsBefore = hides, shows
SlashCmdList.WHYDOIHAVETHISITEM("pinned hidetracker")
env.ok("Questie's tracker on: the command says so", db.opts.hideTracker == true and env.printed[#env.printed]:find("Questie"))
GameShows()
fire("PLAYER_ENTERING_WORLD")
env.ok("Questie's tracker on: not hidden", tracker:IsShown() and hides == hidesBefore)
ns.SetOption("hideTracker", false)
env.ok("Questie's tracker on: not shown either", shows == showsBefore)
-- Questie's tracker is switched off while the setting is on: Questie shows the game's tracker, the addon hides it
ns.SetOption("hideTracker", true)
Questie.db.profile.trackerEnabled = false
GameShows()
env.ok("Questie's tracker off again: hidden", not tracker:IsShown() and hides == hidesBefore + 1)
Questie = nil

-- the next fight gets its own log line
local before = Invisible()
ns.SetOption("hideTracker", true)
tracker._shown = true
combat = true
GameShows()
GameShows()
env.ok("the next fight logs once again", Invisible() == before + 1 and tracker:GetAlpha() == 0)
-- Questie's tracker switched on while the game's is invisible, then the setting off: not left invisible
Questie = { db = { profile = { trackerEnabled = true } } }
ns.SetOption("hideTracker", false)
env.ok("Questie's tracker on: the game's is not left invisible", tracker:GetAlpha() == 1)
combat = false
Questie = nil

-- no such frame on this client: nothing breaks
ObjectiveTrackerFrame = nil
ns.SetOption("hideTracker", false)
ns.SetOption("hideTracker", true)
fire("PLAYER_REGEN_ENABLED")
env.ok("no tracker frame: no error", not env.printed[#env.printed]:find("error"))

-- an old save without the option loads with it off
local _, env2 = M.Load(arg[1] or ".")
WhyDoIHaveThisItemDB.opts = { pinTracked = true }
env2.fire("ADDON_LOADED", "WhyDoIHaveThisItem")
env.ok("an old save: off", WhyDoIHaveThisItemDB.opts.hideTracker == false)

env.Finish()
