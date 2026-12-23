-- ns.ChecklistData: the checklist as plain values, against the smoke test's fixture
local M = dofile((arg[1] or ".") .. "/scripts/mock.lua")
local ns, env = M.Load(arg[1] or ".")
local fire = env.fire
fire("ADDON_LOADED", "WhyDoIHaveThisItem"); fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD"); fire("QUEST_LOG_UPDATE")
env.runTimers()
fire("BAG_UPDATE_DELAYED"); fire("QUEST_ACCEPTED", 2, 100); fire("QUEST_TURNED_IN", 300); fire("BANKFRAME_OPENED"); fire("BANKFRAME_CLOSED")
fire("GET_ITEM_INFO_RECEIVED", 501, true)
env.runTimers()

local data = ns.ChecklistData and ns.ChecklistData()
env.ok("data", type(data) == "table")
data = data or { zones = {}, loose = {} }

local zone = data.zones[1] or {}

-- a quest whose next step is inside a dungeon says which; the others say nothing
do
	local step = ns.NextStep
	ns.NextStep = function(questID) if questID == 100 then return { inside = "Blackrock Spire" } end end
	local named, others = nil, 0
	for _, z in ipairs(ns.ChecklistData().zones) do
		for _, row in ipairs(z.rows) do
			if row.questID == 100 then named = row.dungeon elseif row.dungeon then others = others + 1 end
		end
	end
	ns.NextStep = step
	env.ok("next step in a dungeon", named == "Blackrock Spire" and others == 0)
	local none = 0
	for _, z in ipairs(data.zones) do
		for _, row in ipairs(z.rows) do if row.dungeon then none = none + 1 end end
	end
	env.ok("no dungeon for outdoor steps", none == 0)
end
env.ok("zone first", zone.name == "Mount Hyjal")
env.ok("zone counts", zone.quests == 2 and zone.needing == 1 and zone.inBank == 1)

local function find(name)
	for _, row in ipairs(zone.rows or {}) do
		for _, item in ipairs(row.items) do
			if item.name == name then return item end
		end
	end
end
local fang = find("Wolf Fang") or {}
env.ok("progress", fang.have == 1 and fang.need == 3 and fang.missing == true
	and type(fang.source) == "string" and fang.source:find("Angry Bear", 1, true) ~= nil)
env.ok("bank", (find("Bear Paw") or {}).inBank == 2)
-- a hand-picked line that names a quest lists its item under that quest, as the Onyxia disguise is
-- listed under the Test of Skulls quests: worn to hand them in, so the player must bring it
local amulet = find("Disguise Amulet")
env.ok("hand-picked item under its quest", amulet ~= nil and amulet.inBags == 2)

local bad
local function walk(v)
	if type(v) == "string" and v:find("|c", 1, true) then bad = v
	elseif type(v) == "table" then for _, x in pairs(v) do walk(x) end end
end
walk(data)
env.ok("no formatting", bad == nil)
env.ok("loose groups", data.loose[1] and data.loose[1].kind == "future" and #data.loose >= 4)

-- an item whose data has not loaded yet: no name, still listed, no error
local real = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id) if id == 501 then return nil end return real(id) end
local ok, loading = pcall(ns.ChecklistData)
C_Item.GetItemInfo = real
local found
if ok and loading then
	for _, z in ipairs(loading.zones) do for _, row in ipairs(z.rows) do for _, item in ipairs(row.items) do
		if item.itemID == 501 then found = item end
	end end end
end
env.ok("loading item", ok and found ~= nil and found.name == nil)
env.Finish()
