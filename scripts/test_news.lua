-- The what's-new popup: shown once per character to someone who had the addon before, first for the map markers
local repo = arg[1] or "."
local M = dofile(repo .. "/scripts/mock.lua")

-- each Load counts its own failures, and this file loads several: add them up for the exit code
local envs = {}
local ns, env

-- A login. saved: what an earlier session left; before(env): what is different about this one
local function Login(saved, before, account)
	ns, env = M.Load(repo)
	envs[#envs + 1] = env
	if saved then WhyDoIHaveThisItemDB = saved end
	WhyDoIHaveThisItemAccount = account -- nil: the account has no save yet
	if before then before(env) end
	env.fire("ADDON_LOADED", "WhyDoIHaveThisItem"); env.fire("PLAYER_LOGIN"); env.fire("PLAYER_ENTERING_WORLD")
	env.runTimers()
	return { ns = ns, env = env, db = ns.db, news = ns.account.news, window = ns.NewsWindow and ns.NewsWindow() }
end

local function Updating(before) return Login({ seenVersion = "1.0.0" }, before) end
local function FreshInstall() return Login({}) end
local function Relog(before) return Login(WhyDoIHaveThisItemDB, before, WhyDoIHaveThisItemAccount) end
local function Shown(login) return login.window ~= nil and login.window:IsShown() end

local function Errors()
	local n = 0
	for _, line in ipairs(env.printed) do
		if line:find("went wrong", 1, true) then n = n + 1; env.realprint("  " .. line) end
	end
	return n
end

-- hidden by something other than the player's answer; the game runs OnHide then, the mock does not
local function HiddenFromOutside(window)
	window:Hide()
	local onHide = window:GetScript("OnHide")
	if onHide then onHide(window) end
end

local function Button(label)
	for _, f in ipairs(env.frames) do
		local text = rawget(f, "label")
		if text and text._text == label then return f end
	end
end

local function Click(label)
	local window = ns.NewsWindow()
	local button = Button(label)
	if not (window and button) then return false end
	button:GetScript("OnClick")(button)
	return true
end

-- the key: one row each of sample marker and text
local function Rows(window) return rawget(window, "rows") or {} end
local function RowText(window, i) local row = Rows(window)[i]; return row and row.text._text end
local function RowLabel(window, i) local row = Rows(window)[i]; return row and row.pin.label._text end

local function Written(text)
	for _, s in ipairs(env.strings) do
		if s._text == text then return s end
	end
end

local function ButtonLabels()
	local labels = {}
	for _, f in ipairs(env.frames) do
		local text = rawget(f, "label")
		if text and rawget(f, "SetLabel") then labels[#labels + 1] = text._text end
	end
	return table.concat(labels, ",")
end

local function SamplesBuilt()
	local n = 0
	for _, f in ipairs(env.frames) do
		if rawget(f, "pin") then n = n + 1 end
	end
	return n
end

local function NotNow()
	Updating()
	Click("No thanks")
	return ns.db
end

local function InCombat()
	local login = Updating(function(e) e.combat = true end)
	local during = Shown(login)
	env.combat = false
	env.fire("PLAYER_REGEN_ENABLED")
	return { shownDuring = during, shownAfter = ns.NewsWindow and ns.NewsWindow() ~= nil and ns.NewsWindow():IsShown() }
end

local fresh = FreshInstall()
env.ok("a fresh install sees no popup: a new character has nothing to catch up on",
	fresh.window == nil and fresh.db.news.mapPins == "new" and fresh.news.mapPins == nil)
local later = Relog()
env.ok("nor at the login after it", not Shown(later))

-- the mock closes windows on entering the world as the game does: the checklist shows that it does
Login({})
SlashCmdList.WHYDOIHAVETHISITEM("")
env.fire("PLAYER_ENTERING_WORLD")
env.ok("the game's close-all runs on entering the world", not _G.WhyDoIHaveThisItemFrame:IsShown())

local update = Updating()
env.ok("an update shows it once, still there after the game closed its windows",
	Shown(update) and update.news.mapPins == 1)
env.ok("a save from 1.2.0, with no version in it, counts as an update",
	Shown(Login({ slots = { [1] = { id = 100 } }, opts = { minimap = true } })))

update = Updating()
local window = update.window
if window then
	env.ok("the title", window.title._text == "New: map markers")
	local key = ns.MAP_KEY or {}
	env.ok("the popup shows one row per entry of the key", #Rows(window) == #key and #key == 5)
	local texts = {}
	for i = 1, 5 do texts[i] = tostring(RowText(window, i)) end
	env.ok("each row's text comes from the key", RowText(window, 3) == "One of its items is in your bank"
		and table.concat(texts, "|") == table.concat({ "Where a quest needs you next", "Ready to turn in",
			"One of its items is in your bank", "Starts a quest, for an item you hold",
			"Repeatable hand-in, for an item you hold" }, "|"))
	env.ok("each row has its sample marker", RowLabel(window, 1) == "7" and RowLabel(window, 2) == "35"
		and RowLabel(window, 3) == "24" and RowLabel(window, 4) == "!" and RowLabel(window, 5) == "!")
	local rows = Rows(window)
	env.ok("the samples carry their badges and kinds", #rows == 5 and rows[2].pin.badge:IsShown()
		and not rows[1].pin.badge:IsShown() and rows[3].pin.bank:IsShown() and not rows[1].pin.bank:IsShown()
		and rows[4].pin.pin.kind == "future" and rows[5].pin.pin.kind == "again")
	env.ok("the lead and the small line", Written("Markers on your map and minimap, numbered like your quests.") ~= nil
		and Written("Off until you turn them on. Settings, under Map markers.") ~= nil)
	env.ok("three buttons, Turn on first", ButtonLabels() == "Turn on,Settings,No thanks")
	local function InkOf(label)
		local button = Button(label)
		return button and table.concat(button.label._color or {}, ",")
	end
	local title = table.concat({ ns.Themes.RGB("TITLE_BG") }, ",") .. ",1"
	env.ok("Turn on is the main button: its own ink", InkOf("Turn on") == title and InkOf("No thanks") ~= title)
	env.ns.ShowNews()
	env.ok("opening it twice builds the samples once", SamplesBuilt() == 5)
	env.ok("about 340 wide", window:GetWidth() == 340)
	env.ok("not a window the game or Escape closes", not tContains(UISpecialFrames, "WhyDoIHaveThisItemNews"))
	local made = #env.frames
	env.ns.ShowNews()
	env.ok("shown again, it makes no new frames", #env.frames == made)
	HiddenFromOutside(window)
	env.ok("hidden from outside, it does not count as seen", ns.account.news.mapPins == 1)
	env.fire("PLAYER_ENTERING_WORLD")
	env.runTimers()
	env.ok("once a session: a later loading screen does not bring it back", not window:IsShown())
	local again = Relog()
	env.ok("left unanswered, it comes back at the next login", Shown(again))
else
	env.ok("the popup exists", false)
end

update = Updating()
local db = update.db
env.ok("Turn on sets both map settings and closes it", Click("Turn on") and db.opts.mapWorld and db.opts.mapMinimap
	and not ns.NewsWindow():IsShown() and ns.account.news.mapPins == true)
env.runTimers() -- a redraw waits a frame
env.ok("and the pins draw at once", #env.worldPins > 0 and #env.miniPins == #env.worldPins)
env.ok("it does not come back at the next login", not Shown(Relog()))

local notNow = NotNow()
env.ok("No thanks leaves the settings off and counts as seen", notNow.opts.mapWorld == false
	and notNow.opts.mapMinimap == false and ns.account.news.mapPins == true)
env.ok("and it does not come back", not Shown(Relog()))

update = Updating()
window = update.window
if window then window.closeButton:GetScript("OnClick")(window.closeButton) end
env.ok("the close button counts as seen", window ~= nil and not window:IsShown() and ns.account.news.mapPins == true)
env.ok("and it does not come back", not Shown(Relog()))

update = Updating()
local opened = Click("Settings")
env.ok("Settings opens the drawer on the settings page", opened and ns.DrawerPage() == "settings"
	and not ns.NewsWindow():IsShown() and ns.account.news.mapPins == true and ns.db.opts.mapWorld == false)
local scrolled
for _, f in ipairs(env.frames) do
	if f._kind == "ScrollFrame" then
		rawset(f, "GetVerticalScrollRange", function() return 10000 end)
		rawset(f, "SetVerticalScroll", function(_, at) scrolled = at end)
	end
end
env.runTimers()
env.ok("on the Quests tab, at the Map markers group", scrolled == 0 and ns.db.settingsTab == "quests")
env.ok("opening the settings again from the game's options does not close them", pcall(function()
	ns.ShowSettings()
	assert(ns.DrawerPage() == "settings" and _G.WhyDoIHaveThisItemFrame:IsShown())
end))

env.ok("nor after Settings at the next login", not Shown(Relog()))

-- at login the game is still loading: nothing is shown until after entering the world
ns, env = M.Load(repo)
envs[#envs + 1] = env
WhyDoIHaveThisItemDB = { seenVersion = "1.0.0" }
WhyDoIHaveThisItemAccount = nil
env.fire("ADDON_LOADED", "WhyDoIHaveThisItem"); env.fire("PLAYER_LOGIN")
env.runTimers()
env.ok("nothing at PLAYER_LOGIN", ns.NewsWindow() == nil)
env.fire("PLAYER_ENTERING_WORLD")
env.ok("nor the instant the world is entered", ns.NewsWindow() == nil)
env.combat = true -- a fight that starts during the delay
env.runTimers()
env.ok("combat is checked at the moment of showing", ns.NewsWindow() == nil)
env.combat = false
env.fire("PLAYER_REGEN_ENABLED")
env.ok("and it shows when that fight ends", ns.NewsWindow() ~= nil and ns.NewsWindow():IsShown())

local fight = InCombat()
env.ok("in combat it waits for combat to end", fight.shownDuring == false and fight.shownAfter == true)
env.ns.account.news.mapPins = true
ns.NewsWindow():Hide()
env.fire("PLAYER_REGEN_ENABLED")
env.ok("the end of a later fight does not bring it back", not ns.NewsWindow():IsShown())

local without = Updating(function() GetLibQuestieDB = nil end)
env.ok("without the quest database: no popup, and not counted as seen",
	without.window == nil and without.news.mapPins == nil and Errors() == 0)
env.ok("it appears at a later login, once the database is there", Shown(Relog()))
-- never answered: one more login, and then it is left alone
Updating()
local again = Relog()
env.ok("unanswered, it comes back at the next login, and that showing is the last",
	Shown(again) and again.news.mapPins == true)
env.ok("and not at the login after that", not Shown(Relog()))
-- one answer counts for every character of the account
NotNow()
local alt = Login({ seenVersion = "1.0.0" }, nil, WhyDoIHaveThisItemAccount)
env.ok("answered on one character, another does not see it", not Shown(alt))
-- a character made after the feature leaves the account's answer open
Login({}, nil, nil)
local main = Login({ seenVersion = "1.0.0" }, nil, WhyDoIHaveThisItemAccount)
env.ok("a new character does not answer for the account", Shown(main))
-- an answer saved per character, by the build before this one, counts for the account
local old = Login({ seenVersion = "1.0.0", news = { mapPins = true } }, nil, nil)
env.ok("an answer kept per character carries over", not Shown(old) and old.news.mapPins == true)
env.ok("a damaged account save still loads", Shown(Login({ seenVersion = "1.0.0" }, nil, { news = 5 }))
	and ns.account.news.mapPins == 1)
env.ok("no errors", Errors() == 0)

for _, earlier in ipairs(envs) do
	if earlier ~= env then env.failed = env.failed + earlier.failed end
end
env.Finish()
