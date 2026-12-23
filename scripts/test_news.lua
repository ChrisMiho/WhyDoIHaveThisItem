-- The what's-new popup: shown once per character to someone who had the addon before, first for the map markers
local repo = arg[1] or "."
local M = dofile(repo .. "/scripts/mock.lua")

-- each Load counts its own failures, and this file loads several: add them up for the exit code
local envs = {}
local ns, env

-- A login. saved: what an earlier session left; before(env): what is different about this one
local function Login(saved, before)
	ns, env = M.Load(repo)
	envs[#envs + 1] = env
	if saved then WhyDoIHaveThisItemDB = saved end
	if before then before(env) end
	env.fire("ADDON_LOADED", "WhyDoIHaveThisItem"); env.fire("PLAYER_LOGIN"); env.fire("PLAYER_ENTERING_WORLD")
	env.runTimers()
	return { ns = ns, env = env, db = ns.db, window = ns.NewsWindow and ns.NewsWindow() }
end

local function Updating(before) return Login({ seenVersion = "1.0.0" }, before) end
local function FreshInstall() return Login({}) end
local function Relog(before) return Login(WhyDoIHaveThisItemDB, before) end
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

local function NotNow()
	Updating()
	Click("Not now")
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
env.ok("a fresh install sees no popup, and the news counts as seen",
	fresh.window == nil and fresh.db.news ~= nil and fresh.db.news.mapPins == true)
local later = Relog()
env.ok("nor at the login after it", not Shown(later))

-- the mock closes windows on entering the world as the game does: the checklist shows that it does
Login({})
SlashCmdList.WHYDOIHAVETHISITEM("")
env.fire("PLAYER_ENTERING_WORLD")
env.ok("the game's close-all runs on entering the world", not _G.WhyDoIHaveThisItemFrame:IsShown())

local update = Updating()
env.ok("an update shows it once, still there after the game closed its windows",
	Shown(update) and update.db.news.mapPins == nil)
env.ok("a save from 1.2.0, with no version in it, counts as an update",
	Shown(Login({ slots = { [1] = { id = 100 } }, opts = { minimap = true } })))

update = Updating()
local window = update.window
if window then
	env.ok("the title", window.title._text == "New: map markers")
	local lines = {}
	for i, line in ipairs(window.lines) do lines[i] = line._text end
	env.ok("the three lines", table.concat(lines, "|") == table.concat({
		"Numbered markers on your map and minimap show where each quest in your log needs you next.",
		"Quest items you hold get a marker too, where they are handed in.",
		"They are off until you turn them on, in the settings under Map markers." }, "|"))
	local pins = {}
	for _, f in ipairs(env.frames) do
		if rawget(f, "pin") then pins[#pins + 1] = f end
	end
	env.ok("three sample pins: a number, a number ready to hand in, a blue !", #pins == 3
		and pins[1].label._text == "7" and not pins[1].badge:IsShown()
		and pins[2].label._text == "27" and pins[2].badge:IsShown() and pins[2].badgeText:IsShown()
		and pins[3].label._text == "!" and pins[3].pin.kind == "again")
	env.ok("about 340 wide", window:GetWidth() == 340)
	env.ok("not a window the game or Escape closes", not tContains(UISpecialFrames, "WhyDoIHaveThisItemNews"))
	local made = #env.frames
	env.ns.ShowNews()
	env.ok("shown again, it makes no new frames", #env.frames == made)
	HiddenFromOutside(window)
	env.ok("hidden from outside, it does not count as seen", ns.db.news.mapPins == nil)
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
	and not ns.NewsWindow():IsShown() and db.news.mapPins == true)
env.runTimers() -- a redraw waits a frame
env.ok("and the pins draw at once", #env.worldPins > 0 and #env.miniPins == #env.worldPins)
env.ok("it does not come back at the next login", not Shown(Relog()))

local notNow = NotNow()
env.ok("Not now leaves the settings off and counts as seen", notNow.opts.mapWorld == false
	and notNow.opts.mapMinimap == false and notNow.news.mapPins == true)
env.ok("and it does not come back", not Shown(Relog()))

update = Updating()
window = update.window
if window then window.closeButton:GetScript("OnClick")(window.closeButton) end
env.ok("the close button counts as seen", window ~= nil and not window:IsShown() and ns.db.news.mapPins == true)
env.ok("and it does not come back", not Shown(Relog()))

update = Updating()
local opened = Click("Open settings")
env.ok("Open settings opens the drawer on the settings page", opened and ns.DrawerPage() == "settings"
	and not ns.NewsWindow():IsShown() and ns.db.news.mapPins == true and ns.db.opts.mapWorld == false)
local scrolled
for _, f in ipairs(env.frames) do
	if f._kind == "ScrollFrame" then
		rawset(f, "GetVerticalScrollRange", function() return 10000 end)
		rawset(f, "SetVerticalScroll", function(_, at) scrolled = at end)
	end
end
env.runTimers()
env.ok("scrolled down to the Map markers group", (scrolled or 0) > 0)
env.ok("opening the settings again from the game's options does not close them", pcall(function()
	ns.ShowSettings()
	assert(ns.DrawerPage() == "settings" and _G.WhyDoIHaveThisItemFrame:IsShown())
end))

env.ok("nor after Open settings at the next login", not Shown(Relog()))

-- at login the game is still loading: nothing is shown until after entering the world
ns, env = M.Load(repo)
envs[#envs + 1] = env
WhyDoIHaveThisItemDB = { seenVersion = "1.0.0" }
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
env.ns.db.news.mapPins = true
ns.NewsWindow():Hide()
env.fire("PLAYER_REGEN_ENABLED")
env.ok("the end of a later fight does not bring it back", not ns.NewsWindow():IsShown())

local without = Updating(function() GetLibQuestieDB = nil end)
env.ok("without the quest database: no popup, and not counted as seen",
	without.window == nil and without.db.news.mapPins == nil and Errors() == 0)
env.ok("it appears at a later login, once the database is there", Shown(Relog()))
env.ok("no errors", Errors() == 0)

for _, earlier in ipairs(envs) do
	if earlier ~= env then env.failed = env.failed + earlier.failed end
end
env.Finish()
