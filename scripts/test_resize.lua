-- Dragging a corner never reads the bags: the rows follow the width by themselves, and are only
-- re-laid (from the data they were drawn from) when wrapped text or a crossed-out name needs it,
-- a few times a second, then once more at the width let go at. A refresh after a game event
-- reads the bags once for the checklist and the Pinned quests panel together.
local M = dofile((arg[1] or ".") .. "/scripts/mock.lua")
local ns, env = M.Load(arg[1] or ".")
local fire = env.fire
fire("ADDON_LOADED", "WhyDoIHaveThisItem"); fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD"); fire("QUEST_LOG_UPDATE")
env.runTimers()
fire("BAG_UPDATE_DELAYED")
env.runTimers()

-- every build of the checklist's data asks once for the zone the player is in
local builds = 0
local realZone = GetRealZoneText
function GetRealZoneText()
	builds = builds + 1
	return realZone()
end
local renders, widths, follows, listChild = 0, {}, nil, nil
local realRender = ns.RenderChecklist
ns.RenderChecklist = function(parent, width, reuse)
	renders = renders + 1
	widths[#widths + 1] = width
	listChild = parent
	local height, fits = realRender(parent, width, reuse)
	if follows ~= nil then fits = follows end -- the test decides whether the rows follow the width
	return height, fits
end
local pinRenders = 0
local realPinned = ns.RenderPinned
ns.RenderPinned = function(...)
	pinRenders = pinRenders + 1
	return realPinned(...)
end

SlashCmdList.WHYDOIHAVETHISITEM("")
ns.TogglePin(100)
env.runTimers()
local frame, panel = _G.WhyDoIHaveThisItemFrame, ns.PinnedPanel()
env.ok("window and panel open", frame and frame:IsShown() and panel and panel:IsShown())

-- a refresh after a game event reads the bags afresh, once for both
builds = 0
ns.RefreshList()
env.ok("checklist and panel share one read", builds == 1)

local function Grip(size)
	for _, f in ipairs(env.frames) do
		if f._kind == "Button" and rawget(f, "_w") == size and f._scripts.OnMouseDown and f._scripts.OnMouseUp then
			return f
		end
	end
end
local inset = (ns.Themes.Current().textures or {}).inset or 1
local function ListWidth() return math.floor(frame:GetWidth() - 2 * inset - 28) end

-- 65 frames of dragging the window's corner, a timer tick every 10 (the last 5 after the last tick)
local grip = Grip(16)
env.ok("window has a grip", grip ~= nil)
local cursorX = 0
GetCursorPosition = function() return cursorX, 0 end -- the mock's effective scale is 100
local function Drag(each)
	grip._scripts.OnMouseDown(grip, "LeftButton")
	for i = 1, 65 do
		cursorX = cursorX + 200 -- 2 wider each frame
		grip._scripts.OnUpdate(grip)
		frame._scripts.OnSizeChanged(frame)
		if each then each() end
		if i % 10 == 0 then env.runTimers() end
	end
end

-- rows that cannot follow the width alone (the mock's list has a crossed-out item)
builds, renders = 0, 0
Drag()
env.ok("a drag re-lays a few times, not every frame", renders == 6)
grip._scripts.OnMouseUp(grip)
env.ok("let go re-lays at once, at the final width", renders == 7 and widths[#widths] == ListWidth())
env.runTimers()
env.ok("nothing left over after let go", renders == 7)
env.ok("a drag never reads the bags", builds == 0)

-- rows that follow the width: nothing is re-laid during the drag, the list's width keeps up
follows = true
ns.RefreshList()
builds, renders = 0, 0
local keptUp = true
Drag(function()
	if listChild:GetWidth() ~= ListWidth() then keptUp = false end
end)
env.ok("rows that follow the width are not re-laid mid-drag", renders == 0 and keptUp)
grip._scripts.OnMouseUp(grip)
env.ok("let go lays them out exactly once", renders == 1 and widths[#widths] == ListWidth() and builds == 0)
follows = nil

-- a size change that is not a drag (a theme, /why size) re-lays at once, from the same data
builds, renders = 0, 0
frame:SetWidth(frame:GetWidth() - 20)
frame._scripts.OnSizeChanged(frame)
env.ok("other size changes re-lay at once", renders == 1 and builds == 0)

-- the Pinned quests panel: its lines are closed, so they follow the width and nothing is re-laid
local pinGrip = Grip(14)
env.ok("panel has a grip", pinGrip ~= nil)
builds, pinRenders = 0, 0
pinGrip._scripts.OnMouseDown(pinGrip, "LeftButton")
for i = 1, 65 do
	panel:SetSize(panel:GetWidth() + 2, 300) -- StartSizing does this in the game
	panel._scripts.OnSizeChanged(panel)
	if i % 10 == 0 then env.runTimers() end
end
env.ok("panel lines follow the drag with no redraw", pinRenders == 0)
pinGrip._scripts.OnMouseUp(pinGrip)
env.runTimers()
env.ok("panel let go redraws once", pinRenders == 1 and builds == 0
	and panel:GetHeight() == 300 and ns.db.pinWindow.height == 300)

-- an open pinned quest with a crossed-out item: re-laid a few times a second, never read afresh
ns.TogglePin(101)
ns.db.pinWindow.open[101] = true
ns.RefreshPinned()
builds, pinRenders = 0, 0
pinGrip._scripts.OnMouseDown(pinGrip, "LeftButton")
for i = 1, 65 do
	panel:SetSize(panel:GetWidth() - 2, 300)
	panel._scripts.OnSizeChanged(panel)
	if i % 10 == 0 then env.runTimers() end
end
env.ok("open panel re-lays a few times", pinRenders == 6 and builds == 0)
pinGrip._scripts.OnMouseUp(pinGrip)
env.ok("open panel let go redraws once", pinRenders == 7 and builds == 0)

local errors = 0
for _, l in ipairs(env.printed) do if l:find("wrong") then errors = errors + 1; env.realprint("  " .. l) end end
env.ok("no errors", errors == 0)
env.Finish()
