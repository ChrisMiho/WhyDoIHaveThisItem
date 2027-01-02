--[[
	The addon's window: the checklist (its rows are drawn by ChecklistView.lua),
	the drawer that slides out of its right edge with the guide and settings
	pages, the options and SetOption, the debug dump, the minimap button, the
	addon list button and the entry in the game's own options. OpenWindow is the
	one way in for every command and button.
--]]

local _, ns = ...
if ns.disabled then return end -- unsupported client, see Util.lua

local CountKeys, ItemName, Safe, VERSION = ns.CountKeys, ns.ItemName, ns.Safe, ns.VERSION
local Log, PREFIX, Sync, Throttle = ns.Log, ns.PREFIX, ns.Sync, ns.Throttle
local buttons, status, Classify = ns.buttons, ns.status, ns.Classify
local IsMarkable, KnownReport, MARKS, MARK_ORDER = ns.IsMarkable, ns.KnownReport, ns.MARKS, ns.MARK_ORDER
local Lookup, CountBags, RefreshButtons = ns.Lookup, ns.CountBags, ns.RefreshButtons
local BANK_ICON, StampQuestLog, RefreshQuestieTracker = ns.BANK_ICON, ns.StampQuestLog, ns.RefreshQuestieTracker
local Color, Tag, Skin, Themes = ns.Color, ns.Tag, ns.Skin, ns.Themes
local SIZE_ORDER, StampSize, DestroyedLine = ns.SIZE_ORDER, ns.StampSize, ns.DestroyedLine

local WIDTH, HEIGHT = 460, 706 -- the window's size until it is resized; the settings page fits this height
local MIN_WIDTH, MIN_HEIGHT = 360, 240
local MAX_WIDTH, MAX_HEIGHT = 1000, 1100
local GRIP = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-" -- -Up, -Down, -Highlight
local LIST_LEFT, LIST_RIGHT = 12, 16 -- the list's margins in the window's body; the right one holds the scroll thumb
local DRAWER_WIDTH = 220
local PAGE_WIDTH = 188
local SLIDE_TIME = 0.15
local RELAYOUT_TIME = 0.15 -- while the corner is dragged, the rows are re-laid at most this often
local BOOK = "Campaign-QuestLog-LoreBook" -- atlases: the quest log's lore book and its settings gear
local GEAR = "questlog-icon-setting"
local RENUMBER = "Interface\\Buttons\\UI-RefreshButton" -- a texture: the round arrow
local PAGE_TITLE = { guide = "What the marks mean", settings = "Settings" }
local NAME = "Why Do I Have This Item?"
local VERSION_LINE = "Version " .. VERSION:gsub("^v", "") -- the tag is "v1.6.0"
local RESET_LABEL, RESET_CONFIRM = "Re-number quests from 1", "Click again to confirm"

local frame, listScroll, listChild, minimapButton, dumpFrame
local drawer, drawerTitle, book, gear
local pages = {}
local page -- the drawer page that is out, or nil
local RefreshSettings -- set once the settings page is built
local resizing = false -- the corner grip is held: re-lay the rows a few times a second, not every frame
local Relayout -- re-lays the rows at the list's width, if they were drawn at another; set with the window


--[[ Small themed pieces ]]--

local function Text(parent, template, slot, alpha)
	local text = parent:CreateFontString(nil, "OVERLAY", template)
	text:SetJustifyH("LEFT")
	Themes.Register(function()
		Themes.Ink(text, slot, alpha)
	end)
	return text
end

local function Line(parent, slot, layer)
	local line = parent:CreateTexture(nil, layer or "BORDER")
	Themes.Register(function()
		local r, g, b = Themes.RGB(slot)
		line:SetColorTexture(r, g, b, 1)
	end)
	return line
end

-- A scroll frame turned by the mouse wheel, with a thin thumb on its right that shows where you are
local function ScrollArea(parent, width)
	local scroll = CreateFrame("ScrollFrame", nil, parent)
	local child = CreateFrame("Frame", nil, scroll)
	child:SetSize(width, 1)
	scroll:SetScrollChild(child)

	local thumb = Line(parent, "MUTED", "OVERLAY")
	thumb:SetWidth(3)
	thumb:Hide()
	scroll.thumb = thumb -- our own frame: a field here taints nothing

	local function Update()
		local range = scroll:GetVerticalScrollRange() or 0
		local view = scroll:GetHeight() or 0
		local at = scroll:GetVerticalScroll() or 0
		if at > range then
			at = math.max(range, 0)
			scroll:SetVerticalScroll(at)
		end
		-- the thumb is drawn on the parent, outside the scroll's clipping: a hidden page must hide its own
		if range <= 0 or view <= 0 or not scroll:IsShown() then
			thumb:Hide()
			return
		end
		local size = math.max(16, view * view / (view + range))
		thumb:SetHeight(size)
		thumb:ClearAllPoints()
		thumb:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 3, -(view - size) * at / range)
		thumb:Show()
	end

	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", Safe("scroll", function(self, delta)
		local range = self:GetVerticalScrollRange() or 0
		self:SetVerticalScroll(math.min(math.max((self:GetVerticalScroll() or 0) - delta * 40, 0), math.max(range, 0)))
		Update()
	end))
	scroll:SetScript("OnScrollRangeChanged", Safe("scroll", Update))
	scroll:SetScript("OnSizeChanged", Safe("scroll", Update))
	scroll.update = Update
	return scroll, child, Update
end

-- A group heading with a thin line under it; returns the y under it
local function Heading(parent, text, y)
	local label = Text(parent, "GameFontNormal", "TEXT")
	label:SetPoint("TOPLEFT", 0, y)
	label:SetText(text)
	local line = Line(parent, "DIVIDER")
	line:SetHeight(1)
	line:SetPoint("TOPLEFT", 0, y - 17)
	line:SetPoint("TOPRIGHT", 0, y - 17)
	return y - 26
end


--[[ The checklist ]]--

-- the scroll area's width: the window's inside (its edge is thicker in some themes) less the margins
local function ListWidth()
	local inset = (Themes.Current().textures or {}).inset or 1
	local width = frame and tonumber(frame:GetWidth()) or WIDTH
	return math.floor(width - 2 * inset - LIST_LEFT - LIST_RIGHT)
end

local listFollows = false -- the rows last drawn follow a change of width with no redraw
local drawnWidth -- the width they were last drawn at

-- reuse: draw from the data of the last draw, for a change of width alone
local function DrawList(reuse)
	if not (frame and frame:IsShown()) then return end
	local width = ListWidth()
	listChild:SetWidth(width)
	local height, follows = ns.RenderChecklist(listChild, width, reuse)
	listFollows, drawnWidth = follows and true or false, width
	listChild:SetHeight(math.max(tonumber(height) or 0, 1))
	listScroll.update()
end

local function RefreshList()
	DrawList(false)
end


--[[ Guide page ]]--

local GUIDE_CHIP = 34
local KEY_PIN, KEY_ROW = 24, 34 -- a sample marker's height, and its row's: room for the badges and two lines

local function GuideRow(parent, chipText, meaning, y)
	local chip = Skin.Chip(parent)
	chip.text:SetFontObject(GameFontHighlightLarge)
	chip:SetChip(chipText)
	chip:SetSize(GUIDE_CHIP, 22)
	chip:SetPoint("TOPLEFT", 0, y)
	local text = Text(parent, "GameFontHighlightSmall", "TEXT")
	text:SetWidth(PAGE_WIDTH - GUIDE_CHIP - 8)
	text:SetPoint("TOPLEFT", GUIDE_CHIP + 8, y - 4)
	text:SetText(meaning)
	return y - math.max(22, (text:GetStringHeight() or 12) + 6) - 8
end

-- The map markers' key, a sample marker and its meaning a row; returns the y under it
local function GuideMarkers(parent, y)
	y = Heading(parent, "Map markers", y)
	for _, entry in ipairs(ns.MAP_KEY) do -- MapPins.lua loads after this file
		local middle = y - KEY_ROW / 2
		ns.SamplePin(parent, entry.pin, KEY_PIN):SetPoint("CENTER", parent, "TOPLEFT", GUIDE_CHIP / 2, middle)
		local text = Text(parent, "GameFontHighlightSmall", "TEXT")
		text:SetWidth(PAGE_WIDTH - GUIDE_CHIP - 8)
		text:SetPoint("LEFT", parent, "TOPLEFT", GUIDE_CHIP + 8, middle)
		text:SetText(entry.text)
		y = y - KEY_ROW
	end
	return y
end

local function BuildGuide(parent)
	local y = Heading(parent, "On your items", -4)
	y = GuideRow(parent, "|cff" .. Color(3) .. "3|r", "This item is for quest #3 in your quest log.", y)
	y = GuideRow(parent, "|cff" .. Color(3) .. "3|r|cffaaaaaa/|r|cff" .. Color(5) .. "5|r",
		"This item is for both quest #3 and quest #5.", y)
	for _, kind in ipairs(MARK_ORDER) do
		y = GuideRow(parent, MARKS[kind].mark, MARKS[kind].guide, y)
	end

	y = Heading(parent, "In your quest log", y - 6)
	y = GuideRow(parent, Tag(3), "The quest's number, kept until you turn in or drop the quest.", y)
	y = GuideRow(parent, BANK_ICON, "One of the quest's items is in your bank.", y)

	local hint = Text(parent, "GameFontHighlightSmall", "MUTED")
	hint:SetWidth(PAGE_WIDTH)
	hint:SetPoint("TOPLEFT", 0, y - 6)
	hint:SetText("Hover over any item for its quest.")
	y = y - 6 - (hint:GetStringHeight() or 12)

	-- with the map library missing there are no marker frames to sample
	local hasPins, missing = ns.MapPinsAvailable()
	if hasPins or missing ~= "library" then
		y = GuideMarkers(parent, y - 12)
	end
	return -y + 8
end


--[[ Options and the settings page ]]--

local function UpdateMinimapButton()
	if not minimapButton then return end

	local angle = math.rad(tonumber(ns.db.opts.minimapAngle) or 215)
	local radius = (Minimap:GetWidth() or 140) / 2 + 6
	minimapButton:ClearAllPoints()
	minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
	minimapButton:SetShown(ns.db.opts.minimap)
end

local function SetOption(key, value)
	ns.db.opts[key] = value and true or false
	if value and (key == "mapWorld" or key == "mapMinimap") then
		ns.db.opts.mapUsed = true -- from now on the world map has its button, to turn them on again
	end
	RefreshButtons()
	StampQuestLog()
	RefreshQuestieTracker()
	UpdateMinimapButton()
	if key:find("^map") then
		ns.RefreshMapPins() -- MapPins.lua and MapButton.lua load after this file
		ns.UpdateMapButton()
	end
	if ns.RefreshPinned then -- Pinned.lua loads after this file
		ns.RefreshPinned()
		ns.ApplyGameTracker()
	end
	if RefreshSettings then
		RefreshSettings()
	end
end

-- Every quest gives up its number and is numbered again from 1: /why reset, and the title bar's button
local function ResetNumbers()
	wipe(ns.db.slots)
	Log("reset: all spots cleared by the player")
	Sync()
	print(PREFIX .. "Every quest is numbered again from 1.")
end

-- The size of the numbers and marks on items: "small", "normal" or "large". Anything else is refused.
local function SetSize(size)
	if not tContains(SIZE_ORDER, size) then return false end
	ns.db.opts.size = size
	RefreshButtons()
	if RefreshSettings then
		RefreshSettings()
	end
	return true
end

local MAP_STYLES = { "theme", "light", "dark" }
local MAP_STYLE_LABELS = { "Match theme", "Light", "Dark" } -- in the same order

-- How the map pins look: one of MAP_STYLES. Anything else is refused.
local function SetMapStyle(style)
	if not tContains(MAP_STYLES, style) then return false end
	ns.db.opts.mapStyle = style
	ns.RepaintPins() -- MapPins.lua loads after this file
	if RefreshSettings then
		RefreshSettings()
	end
	return true
end

-- Every option, by tab, in the order the settings page shows them: a tab is { id, label, groups },
-- a group a heading, then { key, label, what it does }. A tab's only group shows no heading: the
-- tab names it. Where there are several, a heading folds its group, so no group holds one setting.
-- The page cannot be widened, so each note must fit one line: about 32 characters.
local TRACKER_NOTE = "On each quest you track."
local WORLD_PINS_NOTE = "Markers for your quests."
local NO_PINS = { database = "Needs QuestieDB.", library = "The map library did not load." }
local HIDE_NOTE, HIDE_QUESTIE_NOTE = "Use this panel in its place.", "Questie's tracker hides it."
local TABS = {
	{ "look", "Look",
		{ "Theme and size",
			{ "theme", "Theme", picker = true },
			{ "size", "Size on items", picker = true } },
		{ "Numbers and marks",
			{ "bags", "Numbers on your items", "In your bags and bank." },
			{ "questlog", "Numbers in the quest log", "Beside each quest's title." },
			{ "tracker", "Numbers on the tracker", TRACKER_NOTE },
			{ "unknown", "Marks on other items", "Items no quest in your log uses." } },
		{ "Chat and minimap",
			{ "welcome", "Welcome line at login", "The addon's name and version." },
			{ "warn", "Items left in the bank", "Says which ones in chat." },
			{ "minimap", "Minimap button", "Right-click it for the settings." } } },
	{ "pinned", "Pinned",
		{ "Pinned quests",
			{ "pinned", "Show the panel", "Pin quests from the list." },
			{ "pinTracked", "Tracked quests", "Shows the quests you track." },
			{ "hideTracker", "Hide the game's tracker", HIDE_NOTE },
			{ "pinTextOnly", "Text only", "No background, light text." },
			{ "pinOpacity", "Background", slider = true } } },
	{ "quests", "Quests",
		{ "Map markers",
			{ "mapWorld", "On the world map", WORLD_PINS_NOTE },
			{ "mapMinimap", "On the minimap", "The same markers, near you." },
			{ "mapItems", "For items you hold", "Blue and yellow quest items." },
			{ "mapButton", "Button on the world map", "Hide or filter the markers." },
			{ "mapStyle", "Marker style", dropdown = true } } },
}
local FIRST_TAB = TABS[1][1]
local HEADER_STEP, GROUP_GAP = 26, 4 -- from a heading's top to its controls, and under them
local NO_TRACKER = "Needs Questie's tracker."
local SIZE_LABEL = { small = "Small", normal = "Normal", large = "Large" }

local groupTop = {} -- how far down its tab each group starts, by its heading
local groupTab = {} -- the tab each group is on, by its heading
local tabs = {} -- by id: { index, frame, groups = { { name, header or nil, body, height } }, footer, footerHeight }
local tabRow, settingsChild

-- the tab the settings open on: the one used last
local function SettingsTab()
	local id = ns.db.settingsTab
	return tabs[id] and id or FIRST_TAB
end

-- Shows a tab, laid out again: a folded heading takes its controls off the page and the rest move up.
-- keepScroll: stay where the page is scrolled to (a fold), instead of going back to the top.
local function ShowTab(id, keepScroll)
	if not tabs[id] then id = FIRST_TAB end
	ns.db.settingsTab = id
	for other, tab in pairs(tabs) do
		tab.frame:SetShown(other == id)
	end
	local tab = tabs[id]
	local y = -4
	for _, group in ipairs(tab.groups) do
		local header = group.header -- none: the tab's only group, which cannot fold
		local folded = header and ns.db.settingsFolded[group.name] and true or false
		groupTop[group.name] = -y
		if header then
			header:ClearAllPoints()
			header:SetPoint("TOPLEFT", 0, y)
			header:SetCollapsed(folded)
			y = y - HEADER_STEP
		end
		group.body:SetShown(not folded)
		if not folded then
			group.body:ClearAllPoints()
			group.body:SetPoint("TOPLEFT", 0, y)
			y = y - group.height - GROUP_GAP
		end
	end
	if tab.footer then
		y = y - 4
		tab.footer:ClearAllPoints()
		tab.footer:SetPoint("TOPLEFT", 0, y)
		y = y - tab.footerHeight
	end
	local height = -y + 8
	tab.frame:SetHeight(height)
	settingsChild:SetHeight(height)
	tabRow:SetValue(tab.index)
	local scroll = pages.settings -- not there yet while the page is being built
	if scroll then
		if not keepScroll then
			scroll:SetVerticalScroll(0)
		end
		scroll.update()
	end
	return height
end

local function BuildSettings(parent)
	settingsChild = parent
	local checks, sliders = {}, {}
	local sizes, styles -- the stamp size's dropdown, and the pin style's under the map ticks
	-- the tabs sit above the page and do not scroll with it
	local tabLabels = {}
	for i, spec in ipairs(TABS) do
		tabLabels[i] = spec[2]
	end
	tabRow = Skin.Tabs(drawer.content, PAGE_WIDTH, tabLabels, function(i)
		ShowTab(TABS[i][1])
	end)
	tabRow:SetPoint("TOPLEFT", drawer.strip, "BOTTOMLEFT", 14, -8)

	local function BuildGroup(body, group)
		local y = 0
		for i = 2, #group do
			local key, label, note = group[i][1], group[i][2], group[i][3]
			if key == "theme" then
				y = Heading(body, label, y)
				local picker = Skin.ThemePicker(body, PAGE_WIDTH, Themes.Set)
				picker:SetPoint("TOPLEFT", 0, y)
				y = y - Skin.PICKER_HEIGHT - 10
			elseif key == "size" then
				y = Heading(body, label, y)
				local labels = {}
				for n, size in ipairs(SIZE_ORDER) do
					labels[n] = SIZE_LABEL[size]
				end
				sizes = Skin.Dropdown(body, PAGE_WIDTH, labels, function(n)
					SetSize(SIZE_ORDER[n])
				end)
				sizes:SetPoint("TOPLEFT", 0, y)
				y = y - Skin.PICKER_HEIGHT - 8
			elseif group[i].slider then
				-- the Pinned quests panel's background: Pinned.lua loads after this file
				local slider = Skin.Slider(body, PAGE_WIDTH - 4, label, 0, 100, 5, function(value)
					ns.SetPinOpacity(value, true)
				end)
				slider:SetPoint("TOPLEFT", 0, y)
				sliders[key] = slider
				y = y - 34 - 12
			elseif group[i].dropdown then
				y = Heading(body, label, y)
				styles = Skin.Dropdown(body, PAGE_WIDTH, MAP_STYLE_LABELS, function(picked)
					SetMapStyle(MAP_STYLES[picked])
				end)
				styles:SetPoint("TOPLEFT", 0, y)
				y = y - Skin.PICKER_HEIGHT - 8
			else
				local check = Skin.Check(body, label, note, function(_, checked)
					SetOption(key, checked)
				end)
				check:SetPoint("TOPLEFT", 2, y - 1)
				check.caption:SetWidth(PAGE_WIDTH - 26)
				check.note:SetWidth(PAGE_WIDTH - 26)
				checks[key] = check
				y = y - 16 - (check.note:GetStringHeight() or 12) - 12
			end
		end
		return y
	end

	for index, spec in ipairs(TABS) do
		local id = spec[1]
		local tabFrame = CreateFrame("Frame", nil, parent)
		tabFrame:SetPoint("TOPLEFT")
		tabFrame:SetSize(PAGE_WIDTH, 1)
		local tab = { index = index, frame = tabFrame, groups = {} }
		tabs[id] = tab
		for g = 3, #spec do
			local name = spec[g][1]
			groupTab[name] = id
			-- the heading folds its group on a click, like a zone in the checklist, and stays folded
			local header
			if #spec > 3 then
				header = Skin.Header(tabFrame, PAGE_WIDTH)
				header.title:SetText(name)
				header:SetScript("OnClick", Safe("settings heading", function()
					ns.db.settingsFolded[name] = not ns.db.settingsFolded[name] or nil
					ShowTab(id, true)
				end))
			end
			local body = CreateFrame("Frame", nil, tabFrame)
			local height = -BuildGroup(body, spec[g])
			body:SetSize(PAGE_WIDTH, math.max(height, 1))
			tab.groups[#tab.groups + 1] = { name = name, header = header, body = body, height = height }
		end
	end

	-- the footer of the first tab: the version
	local footer = CreateFrame("Frame", nil, tabs[FIRST_TAB].frame)
	local rule = Line(footer, "DIVIDER")
	rule:SetHeight(1)
	rule:SetPoint("TOPLEFT")
	rule:SetPoint("TOPRIGHT")
	local version = Text(footer, "GameFontHighlightSmall", "MUTED")
	version:SetPoint("TOPLEFT", 0, -10)
	version:SetText(VERSION_LINE)
	local footerHeight = 10 + 14
	footer:SetSize(PAGE_WIDTH, footerHeight)
	tabs[FIRST_TAB].footer, tabs[FIRST_TAB].footerHeight = footer, footerHeight

	function RefreshSettings()
		for key, check in pairs(checks) do
			check:SetChecked(ns.db.opts[key] and true or false)
		end
		if sliders.pinOpacity and ns.PinOpacity then
			sliders.pinOpacity:SetValue(ns.PinOpacity())
			sliders.pinOpacity:SetEnabled(not ns.db.opts.pinTextOnly) -- Text only draws no background
		end
		-- nothing to number without Questie's tracker: show the option, but grayed out
		local hasTracker = status.questieTracker and true or false
		checks.tracker:SetEnabled(hasTracker)
		checks.tracker.note:SetText(hasTracker and TRACKER_NOTE or NO_TRACKER)
		-- while Questie's tracker is on, Questie hides the game's tracker and this setting does nothing
		local questieHides = ns.QuestieTrackerOn and ns.QuestieTrackerOn()
		checks.hideTracker.note:SetText(questieHides and HIDE_QUESTIE_NOTE or HIDE_NOTE)
		for i, size in ipairs(SIZE_ORDER) do
			if size == StampSize() then sizes:SetValue(i) end
		end
		-- no pins without the database or the map library: the ticks are grayed out, the first says why
		local hasPins, missing = ns.MapPinsAvailable()
		for _, key in ipairs({ "mapWorld", "mapMinimap", "mapItems", "mapButton" }) do
			checks[key]:SetEnabled(hasPins)
		end
		checks.mapWorld.note:SetText(hasPins and WORLD_PINS_NOTE or NO_PINS[missing])
		for i, style in ipairs(MAP_STYLES) do
			if style == ns.db.opts.mapStyle then styles:SetValue(i) end
		end
	end
	return ShowTab(SettingsTab())
end


--[[ The drawer ]]--

local slideFrom, slideTo, slideTime = 0, 0, 0

local SlideStep = Safe("drawer", function(self, elapsed)
	slideTime = slideTime + (tonumber(elapsed) or SLIDE_TIME)
	local t = math.min(slideTime / SLIDE_TIME, 1)
	local eased = 1 - (1 - t) ^ 3
	self:SetWidth(math.max(1, slideFrom + (slideTo - slideFrom) * eased))
	if t >= 1 then
		self:SetScript("OnUpdate", nil)
		if slideTo <= 0 then
			self:Hide()
			self:SetWidth(DRAWER_WIDTH)
		end
	end
end)

-- The drawer grows out of the window's right edge, its pages sliding out from behind it.
-- Without clipping the pages would spill over the window, so it simply appears instead.
local function Slide(open)
	if not drawer.SetClipsChildren then
		drawer:SetScript("OnUpdate", nil)
		drawer:SetWidth(DRAWER_WIDTH)
		drawer:SetShown(open)
		return
	end
	local from = drawer:IsShown() and (drawer:GetWidth() or 1) or 1
	if not drawer:IsShown() and not open then return end
	slideFrom, slideTo, slideTime = from, open and DRAWER_WIDTH or 0, 0
	drawer:SetWidth(math.max(1, from))
	drawer:Show()
	drawer:SetScript("OnUpdate", SlideStep)
end

-- the drawer shut at once, as it is whenever the window opens or closes
local function ResetDrawer()
	page = nil
	if not drawer then return end
	drawer:SetScript("OnUpdate", nil)
	drawer:Hide()
	drawer:SetWidth(DRAWER_WIDTH)
	slideTo = 0
	book:SetActive(false)
	gear:SetActive(false)
end

-- a window near the right edge of the screen moves left, so the drawer fits
local function MakeRoom()
	local right, screen = frame:GetRight(), UIParent:GetRight()
	if right and screen and right + DRAWER_WIDTH > screen then
		local x, y = frame:GetCenter()
		if x and y then
			frame:ClearAllPoints()
			frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x - (right + DRAWER_WIDTH - screen), y)
		end
	end
end

local function BuildPage(name)
	if pages[name] then return pages[name] end
	local scroll, child, update = ScrollArea(drawer.content, PAGE_WIDTH)
	-- the settings page starts under its row of tabs
	scroll:SetPoint("TOPLEFT", drawer.strip, "BOTTOMLEFT", 14, name == "settings" and -(16 + Skin.TAB_HEIGHT) or -10)
	scroll:SetPoint("BOTTOMRIGHT", -12, 10)
	child:SetHeight((name == "guide" and BuildGuide or BuildSettings)(child))
	update()
	pages[name] = scroll
	return scroll
end

local function ShowPage(name)
	BuildPage(name)
	for id, scroll in pairs(pages) do
		scroll:SetShown(id == name)
		scroll.update()
	end
	if tabRow then
		tabRow:SetShown(name == "settings")
	end
	page = name
	drawerTitle:SetText(PAGE_TITLE[name])
	book:SetActive(name == "guide")
	gear:SetActive(name == "settings")
	if name == "settings" then
		ShowTab(SettingsTab(), true)
		RefreshSettings()
	end
	if not drawer:IsShown() or slideTo <= 0 then
		MakeRoom()
		Slide(true)
	end
end

local function ClosePage()
	page = nil
	book:SetActive(false)
	gear:SetActive(false)
	Slide(false)
end

local function TogglePage(name)
	if page == name then
		ClosePage()
	else
		ShowPage(name)
	end
end

local function BuildDrawer()
	local d = CreateFrame("Frame", "WhyDoIHaveThisItemDrawer", frame)
	d:SetWidth(DRAWER_WIDTH)
	d:EnableMouse(true) -- clicks on it must not fall through to the world
	if d.SetClipsChildren then
		d:SetClipsChildren(true)
	end

	local bg = Line(d, "DRAWER_BG", "BACKGROUND")
	bg:SetAllPoints()
	local edge = Line(d, "ACCENT")
	edge:SetPoint("TOPLEFT")
	edge:SetPoint("BOTTOMLEFT")
	edge:SetWidth(1)
	local top, right, bottom = Line(d, "BORDER"), Line(d, "BORDER"), Line(d, "BORDER")
	top:SetPoint("TOPLEFT", 1, 0)
	top:SetPoint("TOPRIGHT")
	top:SetHeight(1)
	bottom:SetPoint("BOTTOMLEFT", 1, 0)
	bottom:SetPoint("BOTTOMRIGHT")
	bottom:SetHeight(1)
	right:SetPoint("TOPRIGHT")
	right:SetPoint("BOTTOMRIGHT")
	right:SetWidth(1)

	-- the pages keep their full width and ride on the drawer's right edge
	local content = CreateFrame("Frame", nil, d)
	content:SetPoint("TOPRIGHT")
	content:SetPoint("BOTTOMRIGHT")
	content:SetWidth(DRAWER_WIDTH)

	local strip = CreateFrame("Frame", nil, content)
	strip:SetPoint("TOPLEFT", 1, -1)
	strip:SetPoint("TOPRIGHT", -1, -1)
	strip:SetHeight(Skin.TITLE_HEIGHT - 1)
	local stripBg = Line(strip, "TITLE_BG", "BACKGROUND")
	stripBg:SetAllPoints()
	local stripLine = Line(strip, "DIVIDER")
	stripLine:SetPoint("BOTTOMLEFT")
	stripLine:SetPoint("BOTTOMRIGHT")
	stripLine:SetHeight(1)
	drawerTitle = Text(strip, "GameFontNormal", "TITLE")
	drawerTitle:SetPoint("LEFT", 12, 0)

	-- level with the window's inside, so the two title bars line up in every theme
	Themes.Register(function(theme)
		local inset = (theme.textures or {}).inset or 1
		d:ClearAllPoints()
		d:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, -inset)
		d:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 0, inset)
	end)

	d.content, d.strip = content, strip
	d:Hide()
	drawer = d
end


--[[ The window ]]--

local function SavePosition(self)
	self:StopMovingOrSizing()
	if self.SetUserPlaced then
		self:SetUserPlaced(false) -- the addon keeps the position, per character
	end
	local x, y = self:GetCenter()
	if x and y then
		local saved = ns.db.window
		saved.point, saved.relativePoint, saved.x, saved.y = "CENTER", "BOTTOMLEFT", x, y
	end
end

local function Clamp(value, low, high, default)
	value = tonumber(value)
	if not value then return default end
	return math.min(math.max(value, low), high)
end

local function SaveSize(self)
	self:StopMovingOrSizing()
	ns.db.window.width = math.floor((self:GetWidth() or WIDTH) + 0.5)
	ns.db.window.height = math.floor((self:GetHeight() or HEIGHT) + 0.5)
	self.fitClamp() -- OnSizeChanged does this too, but the next drag must not depend on it
	SavePosition(self) -- sizing from a corner moves the window's center
end

local function CursorXY(f)
	local x, y = GetCursorPosition()
	local scale = f:GetEffectiveScale() or 1
	return x / scale, y / scale
end

-- A corner grip on host that resizes the window f by however far the mouse moves, so it works
-- from the drawer's corner too, a drawer-width right of the window's own. place(grip, theme)
-- anchors it; it is redone on every theme change, as the window's edge thickness changes.
local function AddGrip(host, f, place)
	local grip = CreateFrame("Button", nil, host)
	grip:SetSize(16, 16)
	grip:SetFrameLevel(host:GetFrameLevel() + 20) -- above the lists, which reach into the corner
	grip:SetNormalTexture(GRIP .. "Up")
	grip:SetPushedTexture(GRIP .. "Down")
	grip:SetHighlightTexture(GRIP .. "Highlight")

	local startX, startY, startW, startH
	local step = Safe("window resize", function()
		local x, y = CursorXY(f)
		f:SetSize(Clamp(startW + x - startX, MIN_WIDTH, MAX_WIDTH, WIDTH),
			Clamp(startH + startY - y, MIN_HEIGHT, MAX_HEIGHT, HEIGHT))
	end)
	grip:SetScript("OnMouseDown", Safe("window resize", function(self, mouseButton)
		if mouseButton ~= "LeftButton" then return end
		-- the window is kept by its center: pin its top-left, so only the bottom-right moves
		local left, top = f:GetLeft(), f:GetTop()
		if left and top then
			f:ClearAllPoints()
			f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
		end
		startX, startY = CursorXY(f)
		startW, startH = f:GetWidth() or WIDTH, f:GetHeight() or HEIGHT
		resizing = true
		self:SetScript("OnUpdate", step)
	end))
	local function Stop(self)
		self:SetScript("OnUpdate", nil)
		resizing = false
		SaveSize(f)
		if Relayout then Relayout() end -- the rows exactly at the width let go at, without waiting
	end
	grip:SetScript("OnMouseUp", Safe("window resize", function(self)
		if not self:GetScript("OnUpdate") then return end
		Stop(self)
	end))
	grip:SetScript("OnHide", Safe("window resize", function(self) -- closed mid-drag: keep what was reached
		if self:GetScript("OnUpdate") then
			Stop(self)
		end
	end))

	Themes.Register(function(theme)
		grip:ClearAllPoints()
		place(grip, theme)
		local r, g, b = Themes.RGB("MUTED")
		for _, texture in ipairs({ grip:GetNormalTexture(), grip:GetPushedTexture() }) do
			if texture then texture:SetVertexColor(r, g, b, 1) end
		end
	end)
	return grip
end

local function PlaceWindow()
	local saved = ns.db.window
	frame:SetSize(Clamp(saved.width, MIN_WIDTH, MAX_WIDTH, WIDTH), Clamp(saved.height, MIN_HEIGHT, MAX_HEIGHT, HEIGHT))
	frame.fitClamp()
	if type(saved.point) == "string" and tonumber(saved.x) and tonumber(saved.y) then
		frame:ClearAllPoints()
		frame:SetPoint(saved.point, UIParent, type(saved.relativePoint) == "string" and saved.relativePoint or saved.point,
			tonumber(saved.x), tonumber(saved.y))
	end
end

local function BuildWindow()
	if frame then return frame end

	local f = Skin.Window("WhyDoIHaveThisItemFrame", "Why Do I Have This Item?", WIDTH, HEIGHT)
	frame = f
	PlaceWindow()
	f.onMoved = SavePosition
	f:RegisterForDrag("LeftButton") -- the empty part of the list moves it too
	f:SetScript("OnDragStart", Safe("window drag", function(self)
		self.fitClamp()
		self.LogDrag("before (list)")
		self:StartMoving()
		self.LogDrag("after (list)")
	end))
	f:SetScript("OnDragStop", Safe("window drag", function(self)
		self.LogDrag("stop")
		SavePosition(self)
	end))
	f:SetScript("OnHide", Safe("window", ResetDrawer))

	book = Skin.IconButton(f.titleBar, BOOK, "What the marks mean", function() TogglePage("guide") end)
	gear = Skin.IconButton(f.titleBar, GEAR, "Settings", function() TogglePage("settings") end)
	gear:SetPoint("RIGHT", f.closeButton, "LEFT", -2, 0)
	book:SetPoint("RIGHT", gear, "LEFT", -2, 0)
	-- every quest numbered again from 1, as /why reset does. It takes two clicks: the first lights
	-- the button and asks, and is forgotten when the mouse leaves.
	local armed = false
	local renumber
	local function Arm(on)
		armed = on
		renumber:SetActive(on)
		renumber:SetTip(on and RESET_CONFIRM or RESET_LABEL)
	end
	renumber = Skin.IconButton(f.titleBar, RENUMBER, RESET_LABEL, function()
		if armed then ResetNumbers() end
		Arm(not armed)
	end)
	renumber.onLeave = function() Arm(false) end
	renumber:SetPoint("RIGHT", book, "LEFT", -2, 0)
	f.title:SetPoint("RIGHT", renumber, "LEFT", -6, 0)

	listScroll, listChild = ScrollArea(f.body, ListWidth())
	listScroll:SetPoint("TOPLEFT", LIST_LEFT, -8)
	listScroll:SetPoint("BOTTOMRIGHT", -LIST_RIGHT, 8)
	Themes.Register(function() -- the window's edge, and so the list's width, changes with the theme
		DrawList(true)
	end)

	-- A resize never reads the bags: the rows are re-laid from the data they were drawn from, and only
	-- when the width changes; a taller window just scrolls less. Rows follow the width by themselves,
	-- so during a corner drag only a list with wrapped text or a crossed-out name is re-laid, a few
	-- times a second. Letting go re-lays it exactly.
	Relayout = function()
		if drawnWidth ~= ListWidth() then
			DrawList(true)
		end
	end
	local RelayoutSoon = Throttle(RELAYOUT_TIME, "window resize", function()
		if resizing then Relayout() end -- once the drag ends, its own relayout has done this
	end)
	f:SetScript("OnSizeChanged", Safe("window resize", function()
		f.fitClamp()
		if not resizing then
			Relayout()
			return
		end
		listChild:SetWidth(ListWidth()) -- the rows follow it
		if not listFollows then
			RelayoutSoon()
		end
	end))

	BuildDrawer()

	-- one grip in whichever corner is the bottom-right of what is showing: the window's, or the drawer's when it is out
	local windowGrip = AddGrip(f, f, function(grip, theme)
		local inset = (theme.textures or {}).inset or 1
		grip:SetPoint("BOTTOMRIGHT", -inset - 1, inset + 1)
	end)
	AddGrip(drawer, f, function(grip)
		grip:SetPoint("BOTTOMRIGHT", -2, 2) -- inside the drawer's 1px edge
	end)
	drawer:HookScript("OnShow", function() windowGrip:Hide() end)
	drawer:HookScript("OnHide", function() windowGrip:Show() end)
	return f
end

-- The one way in. page: nil for the checklist alone, "guide" or "settings" for the drawer too.
-- Each call toggles: the window closes when it already shows what was asked for.
local function OpenWindow(want)
	if want ~= "guide" and want ~= "settings" then
		want = nil
	end
	BuildWindow()
	if frame:IsShown() and (want == nil or want == page) then
		ResetDrawer()
		frame:Hide()
		return
	end
	if not frame:IsShown() then
		ResetDrawer()
		frame:Show()
		RefreshList()
	end
	if want then
		ShowPage(want)
	end
end

-- The settings page, opened and never closed (OpenWindow toggles), in front; on the tab of the group
-- under that heading when one is named, with the group unfolded and scrolled to
local function ShowSettings(group)
	if not (frame and frame:IsShown() and page == "settings") then
		OpenWindow("settings")
	end
	frame:Raise()
	if not groupTab[group] then return end
	ns.db.settingsFolded[group] = nil
	ShowTab(groupTab[group])
	local top = math.max(groupTop[group] - 4, 0)
	-- a frame later: a page just built does not know its scroll range yet
	ns.After(0, "settings scroll", function()
		local scroll = pages.settings
		scroll:SetVerticalScroll(math.min(top, math.max(scroll:GetVerticalScrollRange() or 0, 0)))
		scroll.update()
	end)
end


--[[ Debug dump (text that can be selected and copied) ]]--

-- the keys of a table of item IDs as "1,2,3"; a missing or damaged table is ""
local function SortedKeys(t)
	local keys = {}
	for key in pairs(type(t) == "table" and t or {}) do
		keys[#keys + 1] = tostring(key)
	end
	sort(keys)
	return table.concat(keys, ",")
end

local function BuildDumpText()
	local out = {}
	local version, build, _, interface = GetBuildInfo()

	out[#out + 1] = ("WhyDoIHaveThisItem %s | client %s (%s) interface %s | project %s"):format(VERSION,
		tostring(version), tostring(build), tostring(interface), tostring(WOW_PROJECT_ID))
	out[#out + 1] = ("Questie: %s | Bagnon: %s | default bags: %s | quest log: %s"):format(tostring(status.questie),
		tostring(status.bagnon), tostring(status.blizzard), tostring(status.questLog))
	out[#out + 1] = ("quest log buttons numbered: %s | item buttons tracked: %d | settled: %s | secret values: %s"):format(
		tostring(status.stampCount), CountKeys(buttons), tostring(ns.settled), tostring(issecretvalue ~= nil))
	out[#out + 1] = "theme: " .. Themes.Current().id
	local knownLine, knownProblems = KnownReport()
	out[#out + 1] = knownLine
	for _, problem in ipairs(knownProblems) do
		out[#out + 1] = "   " .. problem
	end
	out[#out + 1] = "item index: " .. (ns.needIndex and (CountKeys(ns.needIndex) .. " items")
		or ns.indexBuilding and "building" or ns.indexFailed and "failed" or "not built")
	for _, source in ipairs({ CountBags(), ns.db.bank }) do
		for itemID in pairs(source) do
			if IsMarkable(itemID) and not Lookup(itemID) then
				local class = Classify(itemID)
				out[#out + 1] = ("unmatched quest item %d %s -> %s (quests: %s)"):format(itemID, tostring(ItemName(itemID)),
					class.kind, class.states or "")
			end
		end
	end
	out[#out + 1] = ""

	local order = {}
	for n in pairs(ns.db.slots) do
		order[#order + 1] = n
	end
	sort(order)
	for _, n in ipairs(order) do
		local slot = ns.db.slots[n]
		local ids = {}
		for itemID in pairs(slot.items or {}) do
			ids[#ids + 1] = itemID
		end
		sort(ids)
		local names = {}
		for name in pairs(slot.names or {}) do
			names[#names + 1] = name
		end
		sort(names)
		out[#out + 1] = ("#%d quest %d [%s] %s | ids: %s | names: %s | held: %s | removed: %s"):format(n, slot.id,
			tostring(slot.zone), tostring(slot.title), table.concat(ids, ","), table.concat(names, "; "),
			SortedKeys(slot.held), SortedKeys(slot.destroyed))
	end

	out[#out + 1] = ""
	out[#out + 1] = "--- items removed from your bags (oldest first), and what the addon said about each ---"
	for _, entry in ipairs(ns.db.destroyed) do
		if type(entry) == "table" then
			out[#out + 1] = DestroyedLine(entry)
		end
	end
	if #ns.db.destroyed == 0 then
		out[#out + 1] = "none recorded"
	end

	out[#out + 1] = ""
	out[#out + 1] = "--- log (oldest first) ---"
	for _, line in ipairs(ns.db.log) do
		out[#out + 1] = line
	end
	return table.concat(out, "\n")
end

local function ShowDump()
	if not dumpFrame then
		local f = Skin.Window("WhyDoIHaveThisItemDump", "Debug report \194\183 Ctrl+A, then Ctrl+C to copy", 620, 460)
		f:SetPoint("CENTER", 0, 40)

		local scroll = CreateFrame("ScrollFrame", "WhyDoIHaveThisItemDumpScroll", f.body, "UIPanelScrollFrameTemplate")
		scroll:SetPoint("TOPLEFT", 12, -8)
		scroll:SetPoint("BOTTOMRIGHT", -32, 10)

		local edit = CreateFrame("EditBox", nil, scroll)
		edit:SetMultiLine(true)
		edit:SetAutoFocus(false)
		edit:SetFontObject(ChatFontNormal)
		edit:SetWidth(560)
		edit:SetScript("OnEscapePressed", Safe("debug report", function() f:Hide() end))
		scroll:SetScrollChild(edit)
		Themes.Register(function()
			Themes.Ink(edit, "TEXT")
		end)

		f.edit = edit
		dumpFrame = f
	end

	dumpFrame.edit:SetText(BuildDumpText())
	dumpFrame:Show()
	dumpFrame.edit:SetFocus()
	dumpFrame.edit:HighlightText()
end


--[[ Minimap button and the addon list button ]]--

local function OnShortcutClick(mouseButton)
	if mouseButton == "RightButton" then
		OpenWindow("settings")
	else
		OpenWindow()
	end
end

-- what the minimap button and the addon list button say when hovered; only the first can be dragged
local function ShortcutTooltip(owner, canDrag)
	GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
	GameTooltip:AddLine(NAME)
	GameTooltip:AddLine("Click: your quest items", 1, 1, 1)
	GameTooltip:AddLine("Right-click: settings", 1, 1, 1)
	if canDrag then
		GameTooltip:AddLine("Drag: move this button", .6, .6, .6)
	end
	GameTooltip:Show()
end

local function CreateMinimapButton()
	if minimapButton or not Minimap then return end

	local b = CreateFrame("Button", "WhyDoIHaveThisItemMinimapButton", Minimap)
	b:SetSize(31, 31)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(8)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	local icon = b:CreateTexture(nil, "BACKGROUND")
	-- round, with clear corners; drawn by scripts/make_listing_images.py
	icon:SetTexture("Interface\\AddOns\\WhyDoIHaveThisItem\\media\\minimap.png")
	icon:SetSize(20, 20)
	icon:SetPoint("TOPLEFT", 7, -5)

	local border = b:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(53, 53)
	border:SetPoint("TOPLEFT")

	b:SetScript("OnClick", Safe("minimap button", function(_, mouseButton)
		OnShortcutClick(mouseButton)
	end))
	b:SetScript("OnEnter", Safe("minimap button", function(self)
		ShortcutTooltip(self, true)
	end))
	b:SetScript("OnLeave", Safe("minimap button", function()
		GameTooltip:Hide()
	end))

	-- dragging slides the button around the edge of the minimap
	local follow = Safe("minimap drag", function()
		local mx, my = Minimap:GetCenter()
		local px, py = GetCursorPosition()
		local scale = Minimap:GetEffectiveScale()
		if mx and my and px and py and scale and scale > 0 then
			ns.db.opts.minimapAngle = math.deg(math.atan2(py / scale - my, px / scale - mx))
			UpdateMinimapButton()
		end
	end)
	b:SetScript("OnDragStart", Safe("minimap button", function(self)
		self:SetScript("OnUpdate", follow)
	end))
	b:SetScript("OnDragStop", Safe("minimap button", function(self)
		self:SetScript("OnUpdate", nil)
	end))

	minimapButton = b
	UpdateMinimapButton()
end

-- the addon list button next to the minimap (named in the .toc)
local compartmentClick = Safe("addon list button", OnShortcutClick)
function WhyDoIHaveThisItem_OnAddonCompartmentClick(_, mouseButton)
	if not ns.db then return end
	compartmentClick(mouseButton)
end


local compartmentEnter = Safe("addon list button", function(owner)
	if type(owner) == "table" then -- the list's own button for this addon
		ShortcutTooltip(owner)
	end
end)
function WhyDoIHaveThisItem_OnAddonCompartmentEnter(_, owner)
	compartmentEnter(owner)
end

WhyDoIHaveThisItem_OnAddonCompartmentLeave = Safe("addon list button", function()
	GameTooltip:Hide()
end)


--[[ The entry in the game's own options (Options, then AddOns) ]]--

-- Players look there first. The settings stay in the addon's own window: the entry names the
-- addon, says where they are and has a button that opens them.
local optionsPanel

local function RegisterOptionsPanel()
	if optionsPanel then return end
	local modern = Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory
	if not modern and not InterfaceOptions_AddCategory then return end

	local panel = CreateFrame("Frame")
	panel:Hide()
	local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 16, -16)
	title:SetText(NAME)
	local version = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	version:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
	version:SetText(VERSION_LINE)
	local about = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	about:SetPoint("TOPLEFT", version, "BOTTOMLEFT", 0, -16)
	about:SetWidth(520)
	about:SetJustifyH("LEFT")
	about:SetText("Shows which quest every quest item in your bags and bank is for. "
		.. "Its settings are in its own window, beside the checklist.")

	local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	open:SetSize(180, 24)
	open:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -16)
	open:SetText("Open the settings")
	open:SetScript("OnClick", Safe("options entry", function()
		ShowSettings() -- in front: the game's options panel is on the same layer
	end))
	local hint = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	hint:SetPoint("LEFT", open, "RIGHT", 12, 0)
	hint:SetText("or type /why options")

	if modern then
		Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(panel, NAME))
	else
		panel.name = NAME
		InterfaceOptions_AddCategory(panel)
	end
	optionsPanel = panel
end


-- Shared with the other files
ns.ScrollArea = ScrollArea
ns.RegisterOptionsPanel = RegisterOptionsPanel
ns.ResetNumbers = ResetNumbers
ns.OpenWindow = OpenWindow
ns.ShowSettings = ShowSettings
ns.RefreshList = RefreshList
ns.SetOption = SetOption
ns.SetSize = SetSize
ns.SetMapStyle = SetMapStyle
-- why no map marker can be drawn, in the settings page's words; nil when they can
ns.MapPinsNote = function()
	local hasPins, missing = ns.MapPinsAvailable() -- MapPins.lua loads after this file
	return not hasPins and NO_PINS[missing] or nil
end
ns.ShowDump = ShowDump
ns.CreateMinimapButton = CreateMinimapButton
ns.DrawerPage = function() return page end -- for the tests
ns.SettingsTabShown = function(id) return tabs[id] ~= nil and tabs[id].frame:IsShown() end -- for the tests too
