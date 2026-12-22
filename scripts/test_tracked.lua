-- Tracked quests: with the setting on, the Pinned quests panel shows the quests the player tracks,
-- the star tracks and untracks, and a tracked quest's pin follows its chain like a starred one
local M = dofile((arg[1] or ".") .. "/scripts/mock.lua")
local ns, env = M.Load(arg[1] or ".")
local fire = env.fire

-- the game's watch list
local watched, adds, removes, full = {}, 0, 0, false
C_QuestLog.GetQuestWatchType = function(q) return watched[q] and 0 or nil end
C_QuestLog.AddQuestWatch = function(q)
	if full then return false end
	adds = adds + 1
	watched[q] = true
	return true
end
C_QuestLog.RemoveQuestWatch = function(q) removes = removes + 1; watched[q] = nil end

fire("ADDON_LOADED", "WhyDoIHaveThisItem"); fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD"); fire("QUEST_LOG_UPDATE")
env.runTimers()
local db = WhyDoIHaveThisItemDB

env.ok("off by default: the stars are the pins", db.opts.pinTracked == false and not ns.PinsAreTracked())
watched[100] = true
env.ok("off: a tracked quest is not pinned", not ns.IsPinned(100))

SlashCmdList.WHYDOIHAVETHISITEM("pinned tracked")
env.ok("the command turns it on", db.opts.pinTracked == true and env.printed[#env.printed]:find("tracked quests"))
env.ok("on: a tracked quest is pinned", ns.IsPinned(100) and not ns.IsPinned(101))
local panel = ns.PinnedPanel()
env.ok("the panel shows, titled for it", panel and panel:IsShown() and panel.title:GetText() == "Tracked quests")

-- the star tracks and untracks, through the game's watch list
ns.TogglePin(101)
env.ok("the star tracks", watched[101] and adds == 1 and ns.IsPinned(101))
ns.TogglePin(101)
env.ok("again, it untracks", not watched[101] and removes == 1 and not ns.IsPinned(101))
full = true
ns.TogglePin(101)
env.ok("the game tracks no more: it says so", not watched[101] and env.printed[#env.printed]:find("no more quests"))
full = false

-- tracked elsewhere (the quest log): the panel follows on the next frame
local refreshed = 0
local refresh = ns.RefreshList
ns.RefreshList = function(...) refreshed = refreshed + 1; return refresh(...) end
watched[100] = nil
fire("QUEST_WATCH_LIST_CHANGED"); fire("QUEST_WATCH_LIST_CHANGED")
env.ok("a change waits for the next frame", refreshed == 0)
env.runTimers()
env.ok("then one refresh", refreshed == 1 and not ns.IsPinned(100))

-- a tracked quest turned in: the next of its chain (601 follows 600) is tracked once it is in the log
db.slots[8] = { id = 600 }
watched[600] = true
ns.FollowChains() -- what is tracked now is noted: by the turn-in, the game has forgotten
watched[600] = nil
db.slots[8] = nil
ns.OnQuestGone(600, true)
env.ok("the pin waits for the chain", db.pinNext[601] == 600)
db.slots[9] = { id = 601 }
local before = adds
ns.FollowChains()
env.ok("the next quest is tracked", watched[601] and adds == before + 1 and next(db.pinNext) == nil)
-- an untracked quest turned in leaves nothing waiting
db.slots[8] = { id = 600 }
ns.FollowChains()
db.slots[8] = nil
ns.OnQuestGone(600, true)
env.ok("an untracked quest's chain is left alone", next(db.pinNext) == nil)
db.slots[9] = nil

-- Questie's tracker, when it is on, says what is tracked: it can track every quest by itself
local questieTracked = { [101] = true }
local untrack = 0
local module = QuestieLoader:ImportModule("QuestieTracker")
module.IsTrackedByQuestie = function(q) return questieTracked[q] == true end
module.UntrackQuestId = function() untrack = untrack + 1 end
module.AQW_Insert = function() end
Questie = { db = { profile = { trackerEnabled = true } } }
env.ok("Questie's tracker says what is tracked", ns.IsPinned(101) and not ns.IsPinned(601))
ns.RefreshPinned() -- the panel hears Questie's tracking from here on
refreshed = 0
module:UntrackQuestId(101)
env.runTimers()
env.ok("untracking on Questie's tracker refreshes the panel", untrack == 1 and refreshed == 1)
Questie.db.profile.trackerEnabled = false
env.ok("Questie's tracker off: the game's watch list again", ns.IsPinned(601) and not ns.IsPinned(101))

-- off again: the stars are back
ns.RefreshList = refresh
db.pins[101] = true
ns.SetOption("pinTracked", false)
env.ok("off: the stars again", ns.IsPinned(101) and not ns.IsPinned(601) and panel.title:GetText() == "Pinned quests")

local errors = 0
for _, l in ipairs(env.printed) do if l:find("wrong") then errors = errors + 1; env.realprint("  " .. l) end end
env.ok("no errors", errors == 0)
env.Finish()
