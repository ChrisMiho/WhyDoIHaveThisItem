-- Pinned quests: pinning, the panel's status per quest, and a pin following its chain
local M = dofile((arg[1] or ".") .. "/scripts/mock.lua")
local ns, env = M.Load(arg[1] or ".")
local fire = env.fire
fire("ADDON_LOADED", "WhyDoIHaveThisItem"); fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD"); fire("QUEST_LOG_UPDATE")
env.runTimers()
fire("BAG_UPDATE_DELAYED"); fire("BANKFRAME_OPENED"); fire("BANKFRAME_CLOSED")
env.runTimers()

local db = WhyDoIHaveThisItemDB
env.ok("old save gets the new tables", type(db.pins) == "table" and type(db.pinNext) == "table"
	and type(db.pinWindow) == "table" and type(db.pinWindow.open) == "table" and db.opts.pinned == true)

-- nothing pinned: no panel
ns.RefreshPinned()
local panel = ns.PinnedPanel()
env.ok("no panel without pins", panel == nil or not panel:IsShown())

-- pin quest 100 (its Bear Paw is in the bank): the panel shows, one line, "1 in bank"
ns.TogglePin(100)
panel = ns.PinnedPanel()
env.ok("pinned", ns.IsPinned(100) and panel and panel:IsShown())

local function Quest(questID)
	for _, zone in ipairs(ns.ChecklistData().zones) do
		for _, quest in ipairs(zone.rows) do
			if quest.questID == questID then return quest end
		end
	end
end
env.ok("status in bank", env.strip(ns.PinnedStatus(Quest(100))) == "1 in bank")
env.ok("status to get", env.strip(ns.PinnedStatus(Quest(101))) == "1 to get")
env.ok("status ready", env.strip(ns.PinnedStatus({ ready = true, items = {} })) == "Ready to turn in")
env.ok("status all on you", env.strip(ns.PinnedStatus({ items = { { inBags = 2, inBank = 0 } } })) == "All on you")
env.ok("status no items", env.strip(ns.PinnedStatus({ items = {} })) == "No items")

-- a line opens on a click, and shows its items
local child = env.frames
local line
for _, f in ipairs(env.frames) do
	if f._shown and rawget(f, "status") and rawget(f, "questID") == 100 then line = f end
end
env.ok("pinned line", line ~= nil)
if line then line._scripts.OnClick(line) end
env.ok("line opens", db.pinWindow.open[100] == true)

-- the option off hides it, and keeps the pin
ns.SetOption("pinned", false)
env.ok("option hides", not panel:IsShown() and ns.IsPinned(100))
ns.SetOption("pinned", true)
env.ok("option shows", panel:IsShown())

-- resizing: a redraw mid-drag leaves the size alone, and the height let go at is kept
local grip
for _, f in ipairs(env.frames) do
	if f._kind == "Button" and f._scripts.OnMouseDown and f._scripts.OnMouseUp and rawget(f, "_w") == 14 then grip = f end
end
env.ok("panel has a grip", grip ~= nil)
if grip then
	grip._scripts.OnMouseDown(grip, "LeftButton")
	panel:SetHeight(500) -- the player drags the corner down
	ns.RefreshPinned()   -- a bag update redraws mid-drag
	env.ok("drag not undone", panel:GetHeight() == 500)
	grip._scripts.OnMouseUp(grip)
	ns.RefreshPinned()
	env.ok("chosen height kept", db.pinWindow.height == 500 and panel:GetHeight() == 500)
end

-- a right-click on a line unpins it
if line then line._scripts.OnClick(line, "RightButton") end
env.ok("right-click unpins", not ns.IsPinned(100))
ns.TogglePin(100)

-- abandoned: the pin goes
ns.OnQuestGone(100, false)
env.ok("abandon unpins", not ns.IsPinned(100) and next(db.pinNext) == nil)

-- turned in: the pin waits for the next quest of the chain (601 follows 600), and takes it when it arrives
db.pins[600] = true
ns.OnQuestGone(600, true)
env.ok("pin waits", not ns.IsPinned(600) and db.pinNext[601] == 600)
db.slots[9] = { id = 601 }
ns.FollowChains()
env.ok("pin follows the chain", ns.IsPinned(601) and next(db.pinNext) == nil)
db.slots[9] = nil

local errors = 0
for _, l in ipairs(env.printed) do if l:find("wrong") then errors = errors + 1; env.realprint("  " .. l) end end
env.ok("no errors", errors == 0)
env.Finish()
