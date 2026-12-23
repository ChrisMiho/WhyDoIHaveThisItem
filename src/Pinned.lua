--[[
	Pinned quests: the quests the player pinned from the checklist, on a small
	panel that stays on screen, each saying whether its items are on you. A pin
	follows its quest chain: turn a pinned quest in, and the next quest of the
	chain is pinned as soon as it is in the log.
--]]

local _, ns = ...
if ns.disabled then return end -- unsupported client, see Util.lua

local Safe, Log, PREFIX, Skin, Themes = ns.Safe, ns.Log, ns.PREFIX, ns.Skin, ns.Themes
local GetQuestieDB, QuestieQuery, ScrollArea = ns.GetQuestieDB, ns.QuestieQuery, ns.ScrollArea
local Throttle, ShareChecklistData = ns.Throttle, ns.ShareChecklistData

local TITLE, TRACKED_TITLE = "Pinned quests", "Tracked quests"
local TRACK_FULL = "The game tracks no more quests at once: untrack one first."
local WIDTH, MAX_HEIGHT = 360, 360        -- until the player resizes it
local MIN_WIDTH, MIN_HEIGHT = 260, 60
local MAX_WIDTH, MAX_TALL = 700, 900
local MARGIN = 6                          -- around the list, inside the panel
local RELAYOUT_TIME = 0.15                -- while the corner is dragged, the lines are re-laid at most this often
local HIDDEN = "Pinned quests hidden. Type /why pinned to show them again."
local OPACITY_LINE = "Pinned quests background: %d%%."
local LIGHT_BELOW = 50 -- with less of the background drawn than this, in percent, the text turns light
local COLLAPSE, EXPAND = "\226\128\147", "+" -- the button beside the close button: a dash, a plus
local COLLAPSE_TIP, EXPAND_TIP = "Collapse", "Expand"
local CLICK_SLACK = 4 -- the cursor may move this little, in pixels, and a press on the title bar is still a click
local COUNTED = "%s (%d)" -- the title while collapsed: how many quests it is hiding

local panel, scroll, child
local sizing = false -- the player is dragging the corner: a redraw must not change the size under them


--[[ Tracked quests: with the setting on, the pins are the quests the player tracks ]]--

-- The pins are the tracked quests (db.opts.pinTracked), not the starred ones
local function PinsAreTracked()
	return ns.db and ns.db.opts.pinTracked == true or false
end

-- Questie's tracker is switched on in Questie's settings
local function QuestieTrackerOn()
	local Questie = _G.Questie
	return type(Questie) == "table" and type(Questie.db) == "table" and type(Questie.db.profile) == "table"
		and Questie.db.profile.trackerEnabled and true or false
end

-- Questie's tracker, while it is on: it keeps its own list, which can track a quest the game's
-- watch list does not hold (its "track every quest" mode)
local function QuestieTracker()
	local loader = _G.QuestieLoader
	if not (QuestieTrackerOn() and type(loader) == "table" and type(loader.ImportModule) == "function") then
		return nil
	end
	local ok, tracker = pcall(loader.ImportModule, loader, "QuestieTracker")
	if ok and type(tracker) == "table" and type(tracker.IsTrackedByQuestie) == "function" then
		return tracker
	end
end

local function IsTracked(questID)
	local tracker = QuestieTracker()
	if tracker then
		local ok, tracked = pcall(tracker.IsTrackedByQuestie, questID)
		if ok then return tracked and true or false end
	end
	if C_QuestLog and C_QuestLog.GetQuestWatchType then
		return C_QuestLog.GetQuestWatchType(questID) ~= nil
	end
	return false
end

-- Tracks or untracks through the game's watch list, which Questie's tracker follows on this client.
-- Returns false when the game refuses: it tracks only so many quests at once.
local function SetTracked(questID, on)
	if not (C_QuestLog and C_QuestLog.AddQuestWatch and C_QuestLog.RemoveQuestWatch) then return false end
	if on then
		local added = C_QuestLog.AddQuestWatch(questID)
		if added == false then
			print(PREFIX .. TRACK_FULL)
			return false
		end
		Log("tracked quest", questID)
	else
		C_QuestLog.RemoveQuestWatch(questID)
		Log("untracked quest", questID)
	end
	return true
end

-- questID -> true: tracked at the last look, so a quest turned in can still say it was
local trackedSeen = {}

-- Tracking changed, in the game's quest log or on Questie's tracker: the panel and the stars follow,
-- once a frame however many quests changed (Questie tracks every quest one by one at login)
local WatchChanged = Throttle(0, "tracked quests", function()
	if PinsAreTracked() then ns.RefreshList() end
end)

-- Questie's tracker can untrack a quest the game's watch list never held, with no event: hear it
local questieHooked = false
local function HookQuestieTracking()
	if questieHooked then return end
	local tracker = QuestieTracker()
	if not tracker then return end
	questieHooked = true
	for _, name in ipairs({ "UntrackQuestId", "AQW_Insert" }) do
		if type(tracker[name]) == "function" then
			hooksecurefunc(tracker, name, Safe("tracked quests", WatchChanged))
		end
	end
	Log("Questie tracker's tracking heard")
end


--[[ The game's own tracker: kept hidden while the setting is on (db.opts.hideTracker) ]]--

-- The game shows its tracker again by itself, on every update that finds something to list, and it
-- forgets across a /reload that it was minimized. So it is hidden again each time it shows. In
-- combat the frame may be protected and is never hidden or shown: it is made invisible, which is
-- allowed, and the rest waits for the end of the fight (PLAYER_REGEN_ENABLED, in Init.lua).
-- While Questie's tracker is on, Questie hides the game's tracker itself: it is left alone.
local gameTrackerHooked = false
local gameTrackerHidden = false -- hidden or made invisible by this addon, so it is the addon's to give back
local combatLogged = false      -- this fight's "invisible" line is in the log

local ApplyGameTracker
ApplyGameTracker = Safe("game tracker", function()
	local tracker = _G.ObjectiveTrackerFrame
	if not ns.db or type(tracker) ~= "table" or type(tracker.Hide) ~= "function" then return end
	local combat = InCombatLockdown and InCombatLockdown() and true or false
	if not combat then combatLogged = false end
	if QuestieTrackerOn() then
		-- Questie hides it now: it must not stay invisible if this addon made it so
		if gameTrackerHidden then tracker:SetAlpha(1) end
		return
	end

	if ns.db.opts.hideTracker then
		if not gameTrackerHooked then
			gameTrackerHooked = true
			tracker:HookScript("OnShow", ApplyGameTracker)
			Log("game tracker: its OnShow is heard")
		end
		if not tracker:IsShown() then return end
		gameTrackerHidden = true
		tracker:SetAlpha(0)
		if combat then
			if not combatLogged then -- it can show on every update of a long fight
				combatLogged = true
				Log("game tracker: invisible, hidden once the fight ends")
			end
		else
			tracker:Hide()
		end
	elseif gameTrackerHidden then
		tracker:SetAlpha(1)
		if not tracker:IsShown() then
			if combat then return end -- shown once the fight ends
			-- with nothing to list it shows its bare header, until the game's next update hides it
			tracker:Show()
		end
		gameTrackerHidden = false
		Log("game tracker: given back")
	end
end)


--[[ Which quests are pinned ]]--

local function IsPinned(questID)
	if PinsAreTracked() then return IsTracked(questID) end
	return ns.db and ns.db.pins[questID] == true or false
end

local function TogglePin(questID)
	if type(questID) ~= "number" then return end
	if PinsAreTracked() then
		local on = not IsTracked(questID)
		if SetTracked(questID, on) then
			trackedSeen[questID] = on or nil
			if on and not ns.db.opts.pinned then ns.SetOption("pinned", true) end
		end
		ns.RefreshList()
		return
	end
	if ns.db.pins[questID] then
		ns.db.pins[questID] = nil
		Log("unpinned quest", questID)
	else
		ns.db.pins[questID] = true
		Log("pinned quest", questID)
		if not ns.db.opts.pinned then -- pinning is asking to see it
			ns.SetOption("pinned", true)
		end
	end
	ns.RefreshList()
end

-- The quests that come after questID: its chain link, and every quest that names it as a prerequisite
local function Later(questID)
	local list = {}
	local QuestieDB = GetQuestieDB()
	local nextID = QuestieDB and QuestieQuery(QuestieDB, questID, "nextQuestInChain")
	if type(nextID) == "number" and nextID > 0 then
		list[#list + 1] = nextID
	end
	for _, follower in ipairs(ns.followers and ns.followers[questID] or {}) do
		list[#list + 1] = follower
	end
	return list
end

-- A quest left the log, turned in (done) or abandoned. Its pin goes; turned in, the pin waits
-- for the next quest of its chain. With the pins the tracked quests, a tracked quest's does the same.
local function OnQuestGone(questID, done)
	local pinned = ns.db.pins[questID]
	if PinsAreTracked() then pinned = trackedSeen[questID] end
	trackedSeen[questID] = nil
	ns.db.pins[questID] = nil
	if not pinned then return end
	if done then
		for _, laterID in ipairs(Later(questID)) do
			ns.db.pinNext[laterID] = questID
		end
		Log("pinned quest", questID, "turned in, the pin waits for the next in its chain")
	else
		Log("pinned quest", questID, "abandoned, unpinned")
	end
end

-- A quest the pin waits for is in the log: it is pinned (tracked, with the pins the tracked quests),
-- and the other quests that pin waited for are let go
local function FollowChains()
	local tracking = PinsAreTracked()
	for _, slot in pairs(ns.db.slots) do
		local from = ns.db.pinNext[slot.id]
		if from then
			if not tracking then
				ns.db.pins[slot.id] = true
			elseif not IsTracked(slot.id) then
				SetTracked(slot.id, true)
			end
			for laterID, origin in pairs(ns.db.pinNext) do
				if origin == from then
					ns.db.pinNext[laterID] = nil
				end
			end
			Log("pin followed the chain from quest", from, "to", slot.id)
		end
	end
	-- which quests are tracked now: by the time one is turned in, the game has forgotten
	wipe(trackedSeen)
	if tracking then
		for _, slot in pairs(ns.db.slots) do
			trackedSeen[slot.id] = IsTracked(slot.id) or nil
		end
	end
end


--[[ The panel ]]--

local function SavePosition(self)
	self:StopMovingOrSizing()
	if self.SetUserPlaced then
		self:SetUserPlaced(false) -- the addon keeps the position, per character
	end
	local left, top = self:GetLeft(), self:GetTop()
	if left and top then
		local saved = ns.db.pinWindow
		saved.left, saved.top = left, top
	end
end

local function Clamp(value, low, high, default)
	value = tonumber(value)
	if not value then return default end
	return math.min(math.max(value, low), high)
end

local function ListWidth()
	local inset = (Themes.Current().textures or {}).inset or 1
	local width = panel and tonumber(panel:GetWidth()) or WIDTH
	return math.floor(width - 2 * inset - 2 * MARGIN - 4)
end

-- How much of the panel's background is drawn, in percent: the game shows through the rest
local function Opacity()
	local value = tonumber(ns.db and ns.db.opts.pinOpacity) or 100
	return math.max(0, math.min(100, value))
end

-- Text only: no background or edge at all, and light text, as on Questie's tracker
local function TextOnly()
	return ns.db and ns.db.opts.pinTextOnly == true or false
end

-- The panel's background, and whether its text is light: over the world (Text only, or less
-- than half the background drawn) it is, so it stays readable. Repaints only on a change.
local shownAlpha, shownLight = nil, false -- pieces start in the theme's ink
local function ApplyLook()
	if not (panel and child) then return end
	local alpha = TextOnly() and 0 or Opacity() / 100
	local light = TextOnly() or Opacity() < LIGHT_BELOW
	if alpha ~= shownAlpha then
		shownAlpha = alpha
		panel.SetBackgroundAlpha(alpha)
	end
	if light ~= shownLight then
		shownLight = light
		ns.SetOverWorld(child, light)
		Themes.Set(Themes.Current().id) -- every piece repaints in its new ink
	end
end

-- The settings' slider and /why pinned <percent>. A number out of 0 to 100 is refused.
local function SetPinOpacity(percent, quiet)
	percent = tonumber(percent)
	if not percent or percent < 0 or percent > 100 then return false end
	ns.db.opts.pinOpacity = math.floor(percent + 0.5)
	ApplyLook()
	if not quiet then print(PREFIX .. OPACITY_LINE:format(Opacity())) end
	return true
end

-- Collapsed (db.pinWindow.collapsed): only the title bar shows, with how many quests it hides.
-- The size the player chose is kept for when it opens again.
local function Collapsed()
	return ns.db and ns.db.pinWindow.collapsed == true or false
end

-- the quests in the log that are pinned
local function PinnedCount()
	local count = 0
	for _, slot in pairs(ns.db.slots) do
		if IsPinned(slot.id) then count = count + 1 end
	end
	return count
end

-- how short the panel may get: the game holds SetHeight to the resize bounds too
local function SetMinHeight(f, minHeight)
	if f.SetResizeBounds then
		f:SetResizeBounds(MIN_WIDTH, minHeight, MAX_WIDTH, MAX_TALL)
	elseif f.SetMinResize then -- the classic name
		f:SetMinResize(MIN_WIDTH, minHeight)
		f:SetMaxResize(MAX_WIDTH, MAX_TALL)
	end
end

-- The title bar is the panel's anchor: the list grows down from it, and the bar never moves on a
-- change of height. The game re-anchors a frame it has moved or sized by a point of its own
-- choosing, so the top left corner is pinned again before every change. Not during a drag, which
-- a new anchor would end.
local moving = false -- the title bar is held down
local function SetPanelHeight(height)
	if not (moving or sizing) then
		local left, top = panel:GetLeft(), panel:GetTop()
		if left and top then
			panel:ClearAllPoints()
			panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
		end
	end
	panel:SetHeight(height)
	panel.fitClamp()
end

-- How tall the panel may be where it is: from its top to the bottom of the screen, so the list
-- scrolls instead of running off it. Nil before the panel has a place.
local function Room()
	local top = panel:GetTop()
	if top then return math.max(MIN_HEIGHT, top - (UIParent:GetBottom() or 0)) end
end

local Draw
local follows = false -- the lines last drawn follow a change of width with no redraw
local drawnWidth -- the width they were last drawn at

local function Build()
	if panel then return end
	local f = Skin.Window("WhyDoIHaveThisItemPinned", TITLE, WIDTH, MAX_HEIGHT)
	panel = f
	-- an ornament: Escape leaves it, and it sits under the game's windows
	for i = #UISpecialFrames, 1, -1 do
		if UISpecialFrames[i] == "WhyDoIHaveThisItemPinned" then
			table.remove(UISpecialFrames, i)
		end
	end
	f:SetFrameStrata("MEDIUM")
	f:SetToplevel(false)
	if f.SetResizable then f:SetResizable(true) end
	SetMinHeight(f, MIN_HEIGHT)

	local saved = ns.db.pinWindow
	f:SetWidth(Clamp(saved.width, MIN_WIDTH, MAX_WIDTH, WIDTH))
	if tonumber(saved.left) and tonumber(saved.top) then
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", tonumber(saved.left), tonumber(saved.top))
	else
		f:ClearAllPoints()
		f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -260, -220)
	end
	-- The whole title bar stays on screen, and stops at its edges on a drag; the list under it is
	-- held to the room there is (Room). Skin.Window refits this before every drag.
	function f.fitClamp()
		if not f.SetClampRectInsets then return end
		f:SetClampRectInsets(0, 0, 0, math.max(0, (f:GetHeight() or 0) - Skin.TITLE_HEIGHT))
	end
	f.fitClamp()
	f.onMoved = function(self)
		moving = false
		SavePosition(self)
		Draw(true) -- the list fits the room at the new place
	end

	-- A click anywhere on the title bar rolls the panel up, and opens it again; a drag moves it.
	-- The two are told apart by how far the cursor went while the button was down.
	local downX, downY
	f.titleBar:SetScript("OnMouseDown", Safe("pinned panel", function(_, mouseButton)
		if mouseButton ~= "LeftButton" then return end
		moving = true
		downX, downY = GetCursorPosition()
	end))
	f.titleBar:SetScript("OnMouseUp", Safe("pinned panel", function(_, mouseButton)
		if mouseButton ~= "LeftButton" or not downX then return end
		moving = false
		local x, y = GetCursorPosition()
		local still = x and y and math.abs(x - downX) < CLICK_SLACK and math.abs(y - downY) < CLICK_SLACK
		downX, downY = nil, nil
		if still then ns.TogglePinnedCollapsed() end
	end))
	f.closeButton:SetScript("OnClick", Safe("pinned panel", function()
		ns.SetOption("pinned", false)
		print(PREFIX .. HIDDEN)
	end))

	-- beside the close button: rolls the panel up to its title bar, and back
	local toggle = CreateFrame("Button", nil, f.titleBar)
	toggle:SetSize(Skin.TITLE_HEIGHT - 4, Skin.TITLE_HEIGHT - 4)
	toggle:SetPoint("RIGHT", f.closeButton, "LEFT", 0, 0)
	local sign = toggle:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	sign:SetPoint("CENTER", 0, 1)
	f.title:SetPoint("RIGHT", toggle, "LEFT", -6, 0)
	local toggleHover = false
	local function PaintToggle()
		Themes.Ink(sign, toggleHover and "ACCENT" or "TITLE", toggleHover and 1 or 0.8)
	end
	toggle:SetScript("OnClick", Safe("pinned panel", function() ns.TogglePinnedCollapsed() end))
	toggle:SetScript("OnEnter", Safe("pinned panel", function(self)
		toggleHover = true
		PaintToggle()
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(Collapsed() and EXPAND_TIP or COLLAPSE_TIP, 1, 1, 1, 1, true)
		GameTooltip:Show()
	end))
	toggle:SetScript("OnLeave", Safe("pinned panel", function()
		toggleHover = false
		PaintToggle()
		GameTooltip:Hide()
	end))
	Themes.Register(PaintToggle)
	f.collapseSign = sign -- our own frame

	scroll, child = ScrollArea(f.body, ListWidth())
	scroll:SetPoint("TOPLEFT", MARGIN, -4)
	scroll:SetPoint("BOTTOMRIGHT", -MARGIN - 4, MARGIN)
	ApplyLook()

	-- A resize never reads the bags: the lines are re-laid from the data they were drawn from, and
	-- only when the width changes. They follow the width by themselves, so during a corner drag only
	-- wrapped text or a crossed-out name is re-laid, a few times a second; letting go re-lays exactly.
	local function Relayout()
		if drawnWidth ~= ListWidth() then
			Draw(true)
		end
	end

	-- the corner grip sets the width, and how tall the panel may grow before it scrolls
	local grip = CreateFrame("Button", nil, f)
	grip:SetSize(14, 14)
	grip:SetFrameLevel(f:GetFrameLevel() + 20)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip:SetPoint("BOTTOMRIGHT", -2, 2)
	f.grip = grip -- our own frame
	grip:SetScript("OnMouseDown", Safe("pinned panel", function(_, mouseButton)
		if mouseButton == "LeftButton" and f.StartSizing then
			sizing = true
			f:StartSizing("BOTTOMRIGHT")
		end
	end))
	grip:SetScript("OnMouseUp", Safe("pinned panel", function()
		if not sizing then return end
		sizing = false
		f:StopMovingOrSizing()
		ns.db.pinWindow.width = math.floor((f:GetWidth() or WIDTH) + 0.5)
		ns.db.pinWindow.height = math.floor((f:GetHeight() or MAX_HEIGHT) + 0.5)
		SavePosition(f)
		Draw(true) -- one redraw, at the width and the height let go at
	end))

	local RelayoutSoon = Throttle(RELAYOUT_TIME, "pinned panel", function()
		if sizing then Relayout() end -- once the drag ends, its own redraw has done this
	end)
	f:SetScript("OnSizeChanged", Safe("pinned panel", function()
		if not sizing then
			Relayout()
			return
		end
		child:SetWidth(ListWidth()) -- the lines follow it
		if not follows then
			RelayoutSoon()
		end
	end))
	Themes.Register(function()
		if child then
			Draw(true)
		end
	end)
end

-- Redraws the panel: shown while the option is on and a pinned quest is in the log. Once the
-- player has resized it, it keeps the height they chose and scrolls; before that it fits its lines.
-- reuse: draw from the data of the last draw, for a change of width alone.
function Draw(reuse)
	if not ns.db then return end
	local tracking = PinsAreTracked()
	if tracking then HookQuestieTracking() end
	if not (ns.db.opts.pinned and (tracking or next(ns.db.pins))) then
		if panel then panel:Hide() end
		return
	end
	Build()
	ApplyLook() -- Text only may have just been switched
	local title = tracking and TRACKED_TITLE or TITLE
	local collapsed = Collapsed()
	panel.collapseSign:SetText(collapsed and EXPAND or COLLAPSE)
	scroll:SetShown(not collapsed)
	panel.grip:SetShown(not collapsed)
	if collapsed then
		local count = PinnedCount()
		if count == 0 then
			panel:Hide()
			return
		end
		local inset = (Themes.Current().textures or {}).inset or 1
		local height = Skin.TITLE_HEIGHT + 2 * inset
		panel.title:SetText(COUNTED:format(title, count))
		SetMinHeight(panel, height)
		SetPanelHeight(height)
		panel:Show()
		return
	end
	SetMinHeight(panel, MIN_HEIGHT)
	panel.title:SetText(title)
	local width = ListWidth()
	child:SetWidth(width)
	local height, fits = ns.RenderPinned(child, width, ns.db.pinWindow.open, reuse)
	follows, drawnWidth = fits and true or false, width
	height = tonumber(height) or 0
	if height <= 0 then
		panel:Hide()
		return
	end
	child:SetHeight(height)
	if not sizing then
		local chosen = tonumber(ns.db.pinWindow.height)
		local tall
		if chosen then
			tall = Clamp(chosen, MIN_HEIGHT, MAX_TALL, MAX_HEIGHT)
		else
			local chrome = Skin.TITLE_HEIGHT + 4 + MARGIN + 2
			tall = math.min(height + chrome, MAX_HEIGHT)
		end
		SetPanelHeight(math.min(tall, Room() or tall))
	end
	panel:Show()
	scroll.update()
end

local function RefreshPinned()
	Draw(false)
end

local function TogglePinnedCollapsed()
	ns.db.pinWindow.collapsed = not Collapsed() or nil
	Log("pinned panel", Collapsed() and "collapsed" or "opened")
	Draw(false)
end

-- Every redraw of the checklist redraws the panel too, also while the checklist is closed;
-- the two read the bags once between them
local RefreshChecklist = ns.RefreshList
local function RefreshBoth(...)
	RefreshChecklist(...)
	RefreshPinned()
end
ns.RefreshList = function(...)
	ShareChecklistData(RefreshBoth, ...)
end


-- Shared with the other files
ns.IsPinned = IsPinned
ns.TogglePin = TogglePin
ns.OnQuestGone = OnQuestGone
ns.FollowChains = FollowChains
ns.RefreshPinned = RefreshPinned
ns.TogglePinnedCollapsed = TogglePinnedCollapsed
ns.SetPinOpacity = SetPinOpacity
ns.PinOpacity = Opacity
ns.PinTextOnly = TextOnly
ns.PinsAreTracked = PinsAreTracked
ns.WatchChanged = WatchChanged
ns.ApplyGameTracker = ApplyGameTracker
ns.QuestieTrackerOn = QuestieTrackerOn
ns.PinnedPanel = function() return panel end -- for the tests
