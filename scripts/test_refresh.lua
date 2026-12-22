-- Work the addon skips when nothing changed: item answers kept across quest log updates that only
-- move a count, bank slot changes merged into one refresh, hidden bag buttons left until shown,
-- stamps not rewritten when unchanged, and an item's source asked for again once its box loads
local M = dofile((arg[1] or ".") .. "/scripts/mock.lua")
local ns, env = M.Load(arg[1] or ".")
local fire = env.fire
fire("ADDON_LOADED", "WhyDoIHaveThisItem"); fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD"); fire("QUEST_LOG_UPDATE")
env.runTimers()
fire("BAG_UPDATE_DELAYED")
env.runTimers()

-- a kill moves an objective's count: the items' answers are kept
local realObjectives = C_QuestLog.GetQuestObjectives
local paws = 0
C_QuestLog.GetQuestObjectives = function(q)
	if q == 100 then return { { type = "item", text = "Bear Paw: " .. paws .. "/5" } } end
	return realObjectives(q)
end
-- an answer nothing asks for again during the test: it stays only if the cache is kept
ns.lookupCache[777777], ns.classCache[777777] = false, { kind = "unknown" }
paws = 2
fire("QUEST_LOG_UPDATE"); env.runTimers()
env.ok("a count changing keeps the answers", ns.lookupCache[777777] == false and ns.classCache[777777] ~= nil)
-- a new quest in the log: every answer is worked out again
local realOnQuest, realInfo = C_QuestLog.IsOnQuest, C_QuestLog.GetInfo
local realCount = C_QuestLog.GetNumQuestLogEntries
C_QuestLog.GetNumQuestLogEntries = function() return realCount() + 1 end
C_QuestLog.GetInfo = function(i)
	if i == realCount() + 1 then return { title = "Later Quest", questID = 500 } end
	return realInfo(i)
end
C_QuestLog.IsOnQuest = function(q) return q == 500 or realOnQuest(q) end
fire("QUEST_ACCEPTED", 4, 500); env.runTimers()
env.ok("a new quest wipes the answers", ns.lookupCache[777777] == nil and ns.classCache[777777] == nil)
local spot500 = ns.slotOf[500]
env.ok("the new quest has a spot", spot500 ~= nil)
-- its item is answered with the new quest, not the old cached "nothing"
local slots = ns.Lookup(508)
env.ok("the new quest's item finds it", slots ~= nil and slots[1] == spot500)

-- a turn-in: the answers are worked out again a moment later, once the game flags it completed
ns.lookupCache[777777] = false
fire("QUEST_TURNED_IN", 999); env.runTimers()
env.ok("a turn-in wipes the answers afterwards", ns.lookupCache[777777] == nil)

-- twenty bank slots change in one frame: one refresh, next frame
local refreshes = 0
local realRefresh = ns.RefreshList
ns.RefreshList = function(...)
	refreshes = refreshes + 1
	return realRefresh(...)
end
for _ = 1, 20 do fire("PLAYERBANKSLOTS_CHANGED") end
env.ok("bank slots wait for the frame to end", refreshes == 0)
env.runTimers()
env.ok("bank slots refresh once", refreshes == 1)
refreshes = 0
fire("PLAYERBANKSLOTS_CHANGED"); fire("BAG_UPDATE_DELAYED") -- the bag update reads the bank too
env.runTimers()
env.ok("a bag update in the same frame covers the bank slots", refreshes == 1)
ns.RefreshList = realRefresh

-- a button in a closed bag is not stamped until it is shown again
local button = CreateFrame("Button")
ns.buttons[button] = { itemID = 501 }
button:Hide()
ns.RefreshButtons()
env.ok("hidden button left alone", ns.buttons[button].holder == nil)
button:Show()
ns.RefreshButtons()
local state = ns.buttons[button]
env.ok("shown button stamped", state.holder ~= nil and state.text ~= nil)
-- the same stamp again: its text is not set again
local sets = 0
rawset(state.label, "SetText", function(self, v) sets = sets + 1; self._text = v end)
ns.RefreshButtons()
env.ok("an unchanged stamp is not rewritten", sets == 0)

-- an item found inside a box: no source while the box's name loads, then "inside" it
env.ok("no source while the box loads", ns.ItemSource(519) == nil)
env.ITEMS[520] = { "Strange Box", 12 }
env.ok("its source once the box has loaded", ns.ItemSource(519) == "inside Strange Box")

local errors = 0
for _, l in ipairs(env.printed) do if l:find("wrong") then errors = errors + 1; env.realprint("  " .. l) end end
env.ok("no errors", errors == 0)
env.Finish()
