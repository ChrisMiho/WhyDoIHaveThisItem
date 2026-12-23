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

-- "In dungeon" on the line of a quest whose next step is inside one, named in the line's tooltip
do
	local step = ns.NextStep
	local function Line100()
		for _, f in ipairs(env.frames) do
			if f._shown and rawget(f, "status") and rawget(f, "questID") == 100 then return f end
		end
	end
	local plain = Line100()
	env.ok("pinned line has no dungeon chip", plain and plain.dungeon._shown == false)
	ns.NextStep = function(questID) if questID == 100 then return { inside = "Blackrock Spire" } end end
	ns.RefreshPinned()
	local deep = Line100()
	GameTooltip._lines = nil
	if deep then deep._scripts.OnEnter(deep); deep._scripts.OnLeave(deep) end
	local lines = GameTooltip._lines or {}
	env.ok("pinned line dungeon chip", deep and deep.dungeon._shown == true
		and lines[#lines] == "Next step is inside Blackrock Spire.")
	ns.NextStep = step
	ns.RefreshPinned()
end

-- a line opens on a click, and shows its items
local child = env.frames
local line
for _, f in ipairs(env.frames) do
	if f._shown and rawget(f, "status") and rawget(f, "questID") == 100 then line = f end
end
env.ok("pinned line", line ~= nil)
if line then line._scripts.OnClick(line) end
env.ok("line opens", db.pinWindow.open[100] == true)

-- a line with the zone's name, and a rule after it, sits above the zone's quests
local function ZoneLines()
	local names = {}
	for _, f in ipairs(env.frames) do
		local text, rule = rawget(f, "text"), rawget(f, "rule")
		-- the checklist names its zones on headers; only the panel does on a line with a rule
		if f._shown and rawget(f, "owner") and type(text) == "table" and rule and rule._shown
			and text._text == "Mount Hyjal" then
			names[#names + 1] = text._text
		end
	end
	return names
end
local zoneLines = ZoneLines()
env.ok("one zone line above its quests", #zoneLines == 1 and zoneLines[1] == "Mount Hyjal")
ns.TogglePin(101) -- a second quest of the same zone: still one zone line
zoneLines = ZoneLines()
env.ok("a zone is named once", #zoneLines == 1 and zoneLines[1] == "Mount Hyjal")
ns.TogglePin(101)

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

-- collapsed: only the title bar, with the count; the chosen height is back when it opens again
ns.TogglePinnedCollapsed()
env.ok("collapses to its title bar", db.pinWindow.collapsed == true and panel:IsShown() and panel:GetHeight() < 40
	and panel.title._text == "Pinned quests (1)" and panel.collapseSign._text == "+")
ns.RefreshPinned()
env.ok("a redraw leaves it collapsed", panel:GetHeight() < 40 and db.pinWindow.height == 500)
ns.TogglePinnedCollapsed()
env.ok("opens again at the chosen height", db.pinWindow.collapsed == nil and panel:GetHeight() == 500
	and panel.title._text == "Pinned quests")

-- the title bar: a click anywhere on it rolls the panel up and opens it, a drag does not
local bar = panel.titleBar
local function Press(button, toX, toY)
	local realCursor = GetCursorPosition
	bar._scripts.OnMouseDown(bar, button)
	if toX then GetCursorPosition = function() return toX, toY end end
	bar._scripts.OnMouseUp(bar, button)
	GetCursorPosition = realCursor
end
Press("LeftButton")
env.ok("a click on the title bar collapses", db.pinWindow.collapsed == true and panel:GetHeight() < 40)
Press("LeftButton")
env.ok("and another opens it", db.pinWindow.collapsed == nil and panel:GetHeight() == 500)
Press("RightButton")
env.ok("a right click does nothing", db.pinWindow.collapsed == nil)
Press("LeftButton", 60, 10)
env.ok("a drag is not a click", db.pinWindow.collapsed == nil)

-- the bar is the anchor: the top left corner is pinned before the height changes, wherever the
-- game anchored the panel after a drag
rawset(panel, "GetLeft", function() return 700 end)
rawset(panel, "GetTop", function() return 900 end)
panel:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 100)
ns.TogglePinnedCollapsed()
local point = panel._point
env.ok("collapsing keeps the bar where it is", point[1] == "TOPLEFT" and point[2] == UIParent
	and point[3] == "BOTTOMLEFT" and point[4] == 700 and point[5] == 900)
env.ok("only the title bar is held on screen, all of its width", panel._clamp[1] == 0 and panel._clamp[2] == 0
	and panel._clamp[3] == 0 and panel._clamp[4] == panel:GetHeight() - 24)
ns.TogglePinnedCollapsed()
env.ok("open: the list may hang under the bar", panel._clamp[4] == 500 - 24)

-- held down for a drag, a redraw leaves the anchor alone: a new one would end the drag
bar._scripts.OnMouseDown(bar, "LeftButton")
panel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
ns.RefreshPinned()
env.ok("no new anchor mid-drag", panel._point[1] == "CENTER")
-- dropped near the bottom of the screen: the list is held to the room under the bar, and scrolls
rawset(panel, "GetTop", function() return 300 end)
bar._scripts.OnDragStop(bar)
env.ok("dropped low: no taller than the room to the screen's bottom", panel:GetHeight() == 300
	and db.pinWindow.height == 500 and panel._point[1] == "TOPLEFT" and panel._point[5] == 300)
rawset(panel, "GetTop", function() return 900 end)
ns.RefreshPinned()
env.ok("with room again it is back at the chosen height", panel:GetHeight() == 500)
bar._scripts.OnMouseUp(bar, "RightButton")
rawset(panel, "GetLeft", nil); rawset(panel, "GetTop", nil)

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

-- the panel's background: 100% by default, set by the settings' slider or /why pinned <percent>
env.ok("opacity defaults to full", db.opts.pinOpacity == 100 and ns.PinOpacity() == 100)
db.pins[100] = true
ns.RefreshPinned()
panel = ns.PinnedPanel()
local drawn
local paint = panel.SetBackgroundAlpha
panel.SetBackgroundAlpha = function(alpha) drawn = alpha; paint(alpha) end
env.ok("opacity set", ns.SetPinOpacity(40, true) and db.opts.pinOpacity == 40 and drawn == 0.4)
env.ok("opacity out of range refused", not ns.SetPinOpacity(140) and not ns.SetPinOpacity("x")
	and db.opts.pinOpacity == 40)
SlashCmdList.WHYDOIHAVETHISITEM("pinned 60")
env.ok("opacity by command", db.opts.pinOpacity == 60 and drawn == 0.6
	and env.printed[#env.printed]:find("60%%"))
SlashCmdList.WHYDOIHAVETHISITEM("pinned lots")
env.ok("opacity command explains itself", db.opts.pinOpacity == 60 and env.printed[#env.printed]:find("0 to 100"))
SlashCmdList.WHYDOIHAVETHISITEM("pinned")
env.ok("plain /why pinned still toggles", db.opts.pinned == false)
SlashCmdList.WHYDOIHAVETHISITEM("pinned")
-- low enough, or Text only, and the text turns light: readable over the world, as on Questie's tracker
local function TitleInk()
	for _, f in ipairs(env.frames) do
		if f._shown and rawget(f, "status") and rawget(f, "questID") == 100 then
			return f.title._color
		end
	end
end
local function White(c) return c and c[1] == 1 and c[2] == 1 and c[3] == 1 end
env.ok("text only defaults to off", db.opts.pinTextOnly == false and not ns.PinTextOnly())
ns.SetPinOpacity(100, true)
env.ok("a full background keeps the theme's ink", drawn == 1 and not White(TitleInk()))
ns.SetPinOpacity(60, true)
env.ok("over half drawn keeps the theme's ink", not White(TitleInk()))
ns.SetPinOpacity(40, true)
env.ok("under half drawn turns the text light", drawn == 0.4 and White(TitleInk()))
ns.SetPinOpacity(100, true)
env.ok("back to full, back to the theme's ink", not White(TitleInk()))
SlashCmdList.WHYDOIHAVETHISITEM("pinned text")
env.ok("text only: no background, light text", db.opts.pinTextOnly == true and drawn == 0 and White(TitleInk())
	and db.opts.pinOpacity == 100 and env.printed[#env.printed]:find("text only"))
local function Drawn()
	local count = 0
	for _, texture in ipairs(panel.backgroundPieces) do
		if texture._shown then count = count + 1 end
	end
	return count
end
ns.Themes.Set("night") -- a flat theme: a shade under the list, which ignores its texture's alpha
env.ok("text only draws no piece of the background, the shade included", drawn == 0 and Drawn() == 0)
ns.Themes.Set("parchment")
env.ok("nor on a textured theme", Drawn() == 0)
ns.SetPinOpacity(80, true)
env.ok("the slider leaves text only alone", drawn == 0 and White(TitleInk()) and db.opts.pinOpacity == 80)
ns.SetOption("pinTextOnly", false)
env.ok("text only off: the background is back", drawn == 0.8 and not White(TitleInk()) and Drawn() >= 3)
db.opts.pinOpacity = 60

db.opts.pinOpacity = "junk" -- a damaged save reads as full
env.ok("damaged opacity reads as full", ns.PinOpacity() == 100)
db.opts.pinOpacity = 100
db.pins[100] = nil

local errors = 0
for _, l in ipairs(env.printed) do if l:find("wrong") then errors = errors + 1; env.realprint("  " .. l) end end
env.ok("no errors", errors == 0)
env.Finish()
