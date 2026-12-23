--[[
	The what's-new popup: a small window that tells a player who updated about a
	feature they would not find by themselves. Each entry of NEWS is shown once
	per character (ns.db.news holds the keys already seen), one a session. Seen
	means the player answered it, with one of its buttons or its close button. A
	later feature adds an entry and gets the same popup.
--]]

local _, ns = ...
if ns.disabled then return end -- unsupported client, see Util.lua

local Safe, Skin, Themes = ns.Safe, ns.Skin, ns.Themes

local NAME = "WhyDoIHaveThisItemNews"
local WIDTH, PAD, GAP = 340, 14, 8
local BUTTON_GAP = 6
local PIN_SIZE, PIN_STEP = 32, 70
local PICTURE_HEIGHT = 44

local function Seen(key)
	ns.db.news[key] = true
end

-- { key, title, lines, ready = function or nil: false while the feature cannot work yet,
--   picture = function(holder) or nil, buttons = { { label, onClick }, ... } }
-- Every button closes the popup and counts as seen, and so does the close button.
local NEWS = {
	{
		key = "mapPins",
		title = "New: map markers",
		lines = {
			"Numbered markers on your map and minimap show where each quest in your log needs you next.",
			"Quest items you hold get a marker too, where they are handed in.",
			"They are off until you turn them on, in the settings under Map markers.",
		},
		ready = function() return ns.MapPinsAvailable() end,
		picture = function(holder)
			local samples = {
				{ kind = "objective", numbers = { 7 }, lines = {} },
				{ kind = "turnin", numbers = { 27 }, ready = true, lines = {} },
				{ kind = "again", numbers = {}, lines = {} },
			}
			for i, pin in ipairs(samples) do
				ns.SamplePin(holder, pin, PIN_SIZE):SetPoint("CENTER", holder, "CENTER", (i - 2) * PIN_STEP, 0)
			end
		end,
		buttons = {
			{ "Turn on", function()
				ns.SetOption("mapWorld", true)
				ns.SetOption("mapMinimap", true)
			end },
			{ "Open settings", function() ns.ShowSettings("Map markers") end },
			{ "Not now", function() end },
		},
	},
}

local window  -- the popup, built the first time one is shown
local waiting -- a popup is due once the fight is over

local function Build(entry)
	local f = Skin.Window(NAME, entry.title, WIDTH, 100) -- its height follows the text, below
	-- not one of the windows Escape closes: the game closes those itself (entering the world, death,
	-- loss of control), and the popup would be gone before the player saw it
	for i = #UISpecialFrames, 1, -1 do
		if UISpecialFrames[i] == NAME then
			table.remove(UISpecialFrames, i)
		end
	end
	-- the player's answer. Hidden any other way, the popup is due again at the next login.
	local function Answer()
		Seen(entry.key)
		f:Hide()
	end
	f.closeButton:SetScript("OnClick", Safe("news popup", Answer))
	local y = -PAD

	if entry.picture then
		local holder = CreateFrame("Frame", nil, f.body)
		holder:SetPoint("TOPLEFT", PAD, y)
		holder:SetSize(WIDTH - 2 * PAD, PICTURE_HEIGHT)
		entry.picture(holder)
		y = y - PICTURE_HEIGHT - GAP
	end

	f.lines = {} -- our own frame, so its parts may live on it
	for i, text in ipairs(entry.lines) do
		local line = f.body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		line:SetPoint("TOPLEFT", PAD, y)
		line:SetWidth(WIDTH - 2 * PAD)
		line:SetJustifyH("LEFT")
		line:SetText(text)
		Themes.Register(function() Themes.Ink(line, "TEXT") end)
		f.lines[i] = line
		y = y - (line:GetStringHeight() or 12) - GAP
	end
	y = y - GAP

	local count = #entry.buttons
	local width = math.floor((WIDTH - 2 * PAD - (count - 1) * BUTTON_GAP) / count)
	for i, spec in ipairs(entry.buttons) do
		local label, onClick = spec[1], spec[2]
		local button = Skin.TextButton(f.body, width, label, function()
			Answer()
			onClick()
		end)
		button:SetPoint("TOPLEFT", PAD + (i - 1) * (width + BUTTON_GAP), y)
	end
	y = y - Skin.PICKER_HEIGHT - PAD

	f:SetHeight(Skin.TITLE_HEIGHT - y)
	f.fitClamp()
	return f
end

local function InCombat()
	return InCombatLockdown and InCombatLockdown()
end

local function Show()
	if window and window:IsShown() then return end
	for _, entry in ipairs(NEWS) do
		if not ns.db.news[entry.key] and (not entry.ready or entry.ready()) then
			if InCombat() then
				waiting = true
				return
			end
			window = window or Build(entry)
			window:Show()
			return
		end
	end
end

-- a new character: everything counts as seen
local function SkipNews()
	for _, entry in ipairs(NEWS) do
		Seen(entry.key)
	end
end

local function ShowWaitingNews()
	if not waiting then return end
	waiting = false
	Show()
end

-- Shared with the other files
ns.SkipNews = SkipNews
ns.ShowNews = Show
ns.ShowWaitingNews = ShowWaitingNews
ns.NewsWindow = function() return window end -- for the tests
