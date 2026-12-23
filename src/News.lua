--[[
	The what's-new popup: a small window that tells a player who updated about a
	feature they would not find by themselves. Each entry of NEWS is shown once
	per account (ns.account.news holds the keys already seen), one a session. Seen
	means the player answered it, with one of its buttons or its close button, on
	any character. A
	popup that went unanswered comes back at one later login and no more: the
	second showing counts as seen. A later feature adds an entry and gets the
	same popup.
--]]

local _, ns = ...
if ns.disabled then return end -- unsupported client, see Util.lua

local Safe, Skin, Themes = ns.Safe, ns.Skin, ns.Themes
local SamplePin, MAP_KEY = ns.SamplePin, ns.MAP_KEY

local NAME = "WhyDoIHaveThisItemNews"
local WIDTH, PAD, GAP = 340, 14, 8
local BUTTON_GAP = 6
local LEAD_SIZE, LEAD_HEIGHT = 14, 34 -- the lead's font, and room for its two lines
local NOTE_HEIGHT = 14
local PIN_SIZE, PIN_COLUMN, ROW_HEIGHT = 24, 40, 34 -- the column and row leave room for the badges

local SHOWINGS = 2 -- an unanswered popup is shown at this many logins, then left alone

-- ns.account.news[key]: true once seen, else how many logins it was shown at, on any character.
-- ns.db.news[key]: "new" for a character made after the feature, which has nothing to catch up
-- on; true is an answer from when this was kept per character.
local function Seen(key)
	ns.account.news[key] = true
end

local function IsSeen(key)
	return ns.account.news[key] == true or ns.db.news[key] == "new"
end

-- The account's save, made whole: an old or damaged one must still load. Needs ns.db.
local function LoadNews()
	WhyDoIHaveThisItemAccount = type(WhyDoIHaveThisItemAccount) == "table" and WhyDoIHaveThisItemAccount or {}
	local saved = WhyDoIHaveThisItemAccount
	if type(saved.news) ~= "table" then
		saved.news = {}
	end
	ns.account = saved
	-- an answer given while it was kept per character counts for the account
	for key, value in pairs(ns.db.news) do
		if value == true then saved.news[key] = true end
	end
end

-- { key, title, lead, rows = { { pin, text }, ... }, note, ready = function or nil: false while the
--   feature cannot work yet, buttons = { { label, onClick, main }, ... } }
-- Every button closes the popup and counts as seen, and so does the close button.
local NEWS = {
	{
		key = "mapPins",
		title = "New: map markers",
		lead = "Markers on your map and minimap, numbered like your quests.",
		rows = MAP_KEY,
		note = "Off until you turn them on. Settings, under Map markers.",
		ready = function() return ns.MapPinsAvailable() end,
		buttons = {
			{ "Turn on", function()
				ns.SetOption("mapWorld", true)
				ns.SetOption("mapMinimap", true)
			end, true },
			{ "Settings", function() ns.ShowSettings("Map markers") end },
			{ "No thanks", function() end },
		},
	},
}

local window  -- the popup, built the first time one is shown
local waiting -- a popup is due once the fight is over

local function Build(entry)
	local f = Skin.Window(NAME, entry.title, WIDTH, 100) -- its height follows what is in it, below
	-- not one of the windows Escape closes: the game closes those itself (entering the world, death,
	-- loss of control), and the popup would be gone before the player saw it
	for i = #UISpecialFrames, 1, -1 do
		if UISpecialFrames[i] == NAME then
			table.remove(UISpecialFrames, i)
		end
	end
	-- the player's answer. Hidden any other way, the popup is due once more, at the next login.
	local function Answer()
		Seen(entry.key)
		f:Hide()
	end
	f.closeButton:SetScript("OnClick", Safe("news popup", Answer))
	local y = -PAD

	-- our own frame, so its parts may live on it
	local function Line(slot, template)
		local line = f.body:CreateFontString(nil, "OVERLAY", template)
		line:SetJustifyH("LEFT")
		Themes.Register(function() Themes.Ink(line, slot) end)
		return line
	end

	local lead = Line("TEXT", "GameFontHighlight")
	lead:SetFont(STANDARD_TEXT_FONT, LEAD_SIZE, "")
	lead:SetPoint("TOPLEFT", PAD, y)
	lead:SetWidth(WIDTH - 2 * PAD)
	lead:SetText(entry.lead)
	y = y - LEAD_HEIGHT - GAP

	f.rows = {}
	for i, row in ipairs(entry.rows) do
		local middle = y - ROW_HEIGHT / 2
		local pin = SamplePin(f.body, row.pin, PIN_SIZE)
		pin:SetPoint("CENTER", f.body, "TOPLEFT", PAD + PIN_COLUMN / 2, middle)
		local text = Line("TEXT", "GameFontHighlight")
		text:SetPoint("LEFT", f.body, "TOPLEFT", PAD + PIN_COLUMN + GAP, middle)
		text:SetWidth(WIDTH - 2 * PAD - PIN_COLUMN - GAP)
		text:SetText(row.text)
		f.rows[i] = { pin = pin, text = text }
		y = y - ROW_HEIGHT
	end
	y = y - GAP

	local note = Line("MUTED", "GameFontHighlightSmall")
	note:SetPoint("TOPLEFT", PAD, y)
	note:SetWidth(WIDTH - 2 * PAD)
	note:SetText(entry.note)
	y = y - NOTE_HEIGHT - 2 * GAP

	local count = #entry.buttons
	local width = math.floor((WIDTH - 2 * PAD - (count - 1) * BUTTON_GAP) / count)
	for i, spec in ipairs(entry.buttons) do
		local label, onClick, main = spec[1], spec[2], spec[3]
		local button = Skin.TextButton(f.body, width, label, function()
			Answer()
			onClick()
		end, main)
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
		if not IsSeen(entry.key) and (not entry.ready or entry.ready()) then
			if InCombat() then
				waiting = true
				return
			end
			local shown = (tonumber(ns.account.news[entry.key]) or 0) + 1
			ns.account.news[entry.key] = shown >= SHOWINGS or shown -- the last showing counts as seen
			window = window or Build(entry)
			window:Show()
			return
		end
	end
end

-- a new character: it has nothing to catch up on, whatever the account's other characters saw
local function SkipNews()
	for _, entry in ipairs(NEWS) do
		ns.db.news[entry.key] = "new"
	end
end

local function ShowWaitingNews()
	if not waiting then return end
	waiting = false
	Show()
end

-- Shared with the other files
ns.SkipNews = SkipNews
ns.LoadNews = LoadNews
ns.ShowNews = Show
ns.ShowWaitingNews = ShowWaitingNews
ns.NewsWindow = function() return window end -- for the tests
