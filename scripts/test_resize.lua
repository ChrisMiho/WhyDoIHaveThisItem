-- Dragging a corner must not rebuild the checklist every frame: during the drag the rows are re-laid
-- a few times a second, once more at the width let go at, and the checklist and the Pinned quests
-- panel read the bags once per redraw between them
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
local widths = {}
local realRender = ns.RenderChecklist
ns.RenderChecklist = function(parent, width, ...)
	widths[#widths + 1] = width
	return realRender(parent, width, ...)
end

SlashCmdList.WHYDOIHAVETHISITEM("")
ns.TogglePin(100)
env.runTimers()
local frame, panel = _G.WhyDoIHaveThisItemFrame, ns.PinnedPanel()
env.ok("window and panel open", frame and frame:IsShown() and panel and panel:IsShown())

-- one redraw of both reads the bags once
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

-- the main window: 65 frames of dragging, a timer tick every 10 frames
local grip = Grip(16)
env.ok("window has a grip", grip ~= nil)
local cursorX = 0
GetCursorPosition = function() return cursorX, 0 end -- the mock's effective scale is 100
builds, widths = 0, {}
grip._scripts.OnMouseDown(grip, "LeftButton")
for i = 1, 65 do -- the last 5 after the last tick
	cursorX = cursorX + 200 -- 2 wider each frame
	grip._scripts.OnUpdate(grip)
	frame._scripts.OnSizeChanged(frame)
	if i % 10 == 0 then env.runTimers() end
end
env.ok("window drag re-lays a few times, not every frame", builds == 6)
grip._scripts.OnMouseUp(grip)
local inset = (ns.Themes.Current().textures or {}).inset or 1
env.ok("let go re-lays at once, at the final width", builds == 7
	and widths[#widths] == math.floor(frame:GetWidth() - 2 * inset - 28))
env.runTimers()
env.ok("nothing left over after let go", builds == 7)
-- a size change that is not a drag (a theme, /why size) still re-lays at once
builds = 0
frame:SetWidth(frame:GetWidth() - 20)
frame._scripts.OnSizeChanged(frame)
env.ok("other size changes re-lay at once", builds == 1)

-- the Pinned quests panel: the same
local pinGrip = Grip(14)
env.ok("panel has a grip", pinGrip ~= nil)
builds = 0
pinGrip._scripts.OnMouseDown(pinGrip, "LeftButton")
for i = 1, 65 do -- the last 5 after the last tick
	panel:SetSize(panel:GetWidth() + 2, 300) -- StartSizing does this in the game
	panel._scripts.OnSizeChanged(panel)
	if i % 10 == 0 then env.runTimers() end
end
env.ok("panel drag re-lays a few times, not every frame", builds == 6)
pinGrip._scripts.OnMouseUp(pinGrip)
env.runTimers()
env.ok("panel let go redraws once", builds == 7 and panel:GetHeight() == 300 and ns.db.pinWindow.height == 300)

local errors = 0
for _, l in ipairs(env.printed) do if l:find("wrong") then errors = errors + 1; env.realprint("  " .. l) end end
env.ok("no errors", errors == 0)
env.Finish()
