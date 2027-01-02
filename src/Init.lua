--[[
	Slash commands and game events: where everything is started.
--]]

local ADDON, ns = ...
if ns.disabled then return end -- unsupported client, see Util.lua

local After, Log, PREFIX, Safe, Secret, VERSION = ns.After, ns.Log, ns.PREFIX, ns.Safe, ns.Secret, ns.VERSION
local Throttle = ns.Throttle
local classCache, earlyLog, lookupCache, pending = ns.classCache, ns.earlyLog, ns.lookupCache, ns.pending
local status, turnedIn, wanted, GetQuestieDB = ns.status, ns.turnedIn, ns.wanted, ns.GetQuestieDB
local QueueRefresh, QueueSync, RebuildIndex = ns.QueueRefresh, ns.QueueSync, ns.RebuildIndex
local RememberBags, WatchForGivenItems = ns.RememberBags, ns.WatchForGivenItems
local AdoptBagnonBank, CountBags, HookBagnon = ns.AdoptBagnonBank, ns.CountBags, ns.HookBagnon
local HookBlizzard, ScanBank, WarnLeftInBank = ns.HookBlizzard, ns.ScanBank, ns.WarnLeftInBank
local BANK_ICON, HookQuestLog, HookTooltip = ns.BANK_ICON, ns.HookQuestLog, ns.HookTooltip
local HookQuestieTracker = ns.HookQuestieTracker
local HookDestroy, NoteCursor, NoteHeld = ns.HookDestroy, ns.NoteCursor, ns.NoteHeld
local CreateMinimapButton, OpenWindow = ns.CreateMinimapButton, ns.OpenWindow
local CreateMapButton = ns.CreateMapButton
local SetOption, SetSize, ShowDump = ns.SetOption, ns.SetSize, ns.ShowDump
local SetMapStyle = ns.SetMapStyle
local RegisterOptionsPanel, ResetNumbers = ns.RegisterOptionsPanel, ns.ResetNumbers
local LoadPlaces, RememberPlace = ns.LoadPlaces, ns.RememberPlace

-- What this release brings, for the "Updated to" line at login. Update it every release.
local WHATS_NEW = "the settings are on three tabs, and re-numbering has its own button in the title bar"

local TITLE = "|cff40c8ffWhy Do I Have This Item?|r" -- the welcome line says the full name, in the tag's blue

local oldSave -- a save from before seenVersion existed (1.2.0 and earlier): the player is updating
local NEWS_DELAY = 2 -- seconds after entering the world until a what's-new popup, once the game has settled
local newsAsked -- the popup is asked for once a session, not at every loading screen


--[[ Slash command ]]--

local function Toggle(key, label)
	SetOption(key, not ns.db.opts[key])
	print(PREFIX .. label .. ": " .. (ns.db.opts[key] and "|cff7dff5aon|r" or "|cffff5050off|r"))
end

-- turned on while nothing can be drawn: a second line says why, as the settings page does
local function SayWhyNoMarkers(on)
	local note = on and ns.MapPinsNote()
	if note then print(PREFIX .. note) end
end

local function ToggleMarkers(key, label)
	Toggle(key, label)
	SayWhyNoMarkers(ns.db.opts[key])
end

-- /why map: with either map's pins on, both go off; otherwise both come on
local function ToggleMaps()
	local on = not (ns.db.opts.mapWorld or ns.db.opts.mapMinimap)
	SetOption("mapWorld", on)
	SetOption("mapMinimap", on)
	print(PREFIX .. "Map markers: " .. (on and "|cff7dff5aon|r." or "|cffff5050off|r."))
	SayWhyNoMarkers(on)
end

SLASH_WHYDOIHAVETHISITEM1 = "/why"

SLASH_WHYDOIHAVETHISITEM2 = "/whydoihavethisitem"

SlashCmdList.WHYDOIHAVETHISITEM = Safe("slash command", function(msg)
	msg = strtrim(msg or ""):lower()

	if not ns.db then
		print(PREFIX .. "Not loaded yet. Try again in a moment.")
	elseif msg == "" or msg == "list" or msg == "checklist" then
		OpenWindow()
	elseif msg == "guide" or msg == "key" then
		OpenWindow("guide")
	elseif msg == "options" or msg == "config" or msg == "settings" then
		OpenWindow("settings")
	elseif msg == "bags" or msg == "items" then
		Toggle("bags", "Numbers on your items")
	elseif msg == "size" or msg:find("^size ") then
		local size = msg:match("^size%s+(%a+)$")
		if size == "medium" or size == "default" then size = "normal" end
		if size == "big" then size = "large" end
		if size and SetSize(size) then
			print(PREFIX .. "Numbers and marks on your items: " .. size .. ".")
		else
			print(PREFIX .. "Type /why size small, /why size normal or /why size large.")
		end
	elseif msg == "tracker" or msg == "questie" then
		Toggle("tracker", "Numbers on Questie's tracker")
	elseif msg == "swap" then -- an old command: /why used to open the guide or the checklist
		print(PREFIX .. "/why always opens the checklist now. The guide is behind the book button.")
	elseif msg == "unknown" then
		Toggle("unknown", "Marks on items with no quest in your log")
	elseif msg == "warn" then
		Toggle("warn", "Reminder when quest items stay in the bank")
	elseif msg == "welcome" then
		Toggle("welcome", "Welcome line at login")
	elseif msg == "questlog" or msg == "log" then
		Toggle("questlog", "Numbers in the quest log")
	elseif msg == "pinned" or msg == "pins" or msg == "pin" then
		Toggle("pinned", "Pinned quests panel")
	elseif msg == "pinned text" then
		Toggle("pinTextOnly", "Pinned quests as text only")
	elseif msg == "pinned tracked" or msg == "pinned track" then
		Toggle("pinTracked", "Your tracked quests on the panel")
	elseif msg == "pinned hidetracker" or msg == "pinned hide tracker" then
		Toggle("hideTracker", "Hiding the game's own quest tracker")
		if ns.db.opts.hideTracker and ns.QuestieTrackerOn() then
			print(PREFIX .. "Questie's tracker is on and hides it already.")
		end
	elseif msg:match("^pinned ") then -- the panel's background, in percent
		if not ns.SetPinOpacity(msg:match("^pinned%s+(%S+)")) then
			print(PREFIX .. "Type /why pinned and a number from 0 to 100, like /why pinned 60.")
		end
	elseif msg == "minimap" then
		Toggle("minimap", "Minimap button")
	elseif msg == "map" then
		ToggleMaps()
	elseif msg == "map world" then
		ToggleMarkers("mapWorld", "Map markers on the world map")
	elseif msg == "map minimap" then
		ToggleMarkers("mapMinimap", "Map markers on the minimap")
	elseif msg == "map items" then
		ToggleMarkers("mapItems", "Map markers for items you hold")
	elseif msg == "map objectives" then
		Toggle("mapObjectives", "Map markers for quest objectives")
	elseif msg == "map turnins" or msg == "map turn-ins" then
		Toggle("mapTurnIns", "Map markers for turn-ins")
	elseif msg == "map paths" then
		Toggle("mapPaths", "Walking paths on the map")
	elseif msg == "map button" then
		Toggle("mapButton", "Button on the world map")
	elseif msg == "map style" or msg:find("^map style ") then
		local style = msg:match("^map style%s+(.+)$")
		if style == "match theme" then style = "theme" end
		if SetMapStyle(style) then
			print(PREFIX .. "Map marker style: " .. (style == "theme" and "match theme" or style) .. ".")
		else
			print(PREFIX .. "Type /why map style theme, light or dark.")
		end
	elseif msg == "debug" then
		Toggle("debug", "Debug messages in chat")
	elseif msg == "dump" then
		ShowDump()
	elseif msg == "reset" then
		ResetNumbers()
	else
		print(PREFIX .. VERSION .. " \194\183 /why opens the checklist of your quests and their items")
		print("   /why guide: the checklist, with what the marks mean beside it")
		print("   /why options: the checklist, with every setting and the themes beside it")
		print("   /why pinned: show or hide the Pinned quests panel (pin a quest from the checklist)")
		print("   /why pinned 60: how much of its background shows, from 0 to 100")
		print("   /why pinned text: text only, with no background")
		print("   /why pinned tracked: the panel shows the quests you track, and the star tracks")
		print("   /why pinned hidetracker: keep the game's own quest tracker hidden")
		print("   /why minimap: show or hide the minimap button")
		print("   /why map: quest markers on the world map and minimap, both on or both off")
		print("   /why map world: markers on the world map only, on or off")
		print("   /why map minimap: markers on the minimap only, on or off")
		print("   /why map items: markers for the quest items you hold, on or off")
		print("   /why map objectives, turnins or paths: those markers, or the walking paths, on or off")
		print("   /why map button: the button on the world map, on or off")
		print("   /why map style theme, light or dark: how the markers look")
		print("   /why bags: show or hide the quest numbers on your items")
		print("   /why size small, normal or large: the size of the numbers and marks on your items")
		print("   /why questlog: show or hide numbers in the quest log (" .. BANK_ICON
			.. " means one of its items is in your bank)")
		print("   /why tracker: show or hide numbers on Questie's tracker")
		print("   /why unknown: show or hide marks on items with no quest in your log")
		print("   /why warn: turn the bank reminder on or off")
		print("   /why welcome: turn the welcome line at login on or off")
		print("   /why debug: show or hide debug messages in chat")
		print("   /why dump: open the debug log, to copy when reporting a problem")
		print("   /why reset: number every quest again from 1")
	end
end)


--[[ Events ]]--

local frame = CreateFrame("Frame")

for _, event in ipairs({
	"ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "GET_ITEM_INFO_RECEIVED",
	"QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN",
	"BAG_UPDATE_DELAYED", "PLAYERBANKSLOTS_CHANGED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED",
	"CURSOR_CHANGED", "DELETE_ITEM_CONFIRM", "TRANSMOG_COLLECTION_UPDATED", "TRANSMOG_COLLECTION_SOURCE_ADDED",
	"QUEST_WATCH_LIST_CHANGED", "PLAYER_REGEN_ENABLED",
	"QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_FINISHED",
}) do
	-- an event this client lacks must not break the rest
	if not pcall(frame.RegisterEvent, frame, event) then
		Log("event not available on this client:", event)
	end
end

local handlers = {}

function handlers.ADDON_LOADED(name)
	if name == ADDON then
		WhyDoIHaveThisItemDB = type(WhyDoIHaveThisItemDB) == "table" and WhyDoIHaveThisItemDB or {}
		local saved = WhyDoIHaveThisItemDB
		-- read before the defaults fill in: only a save that was used has spots or options
		oldSave = saved.seenVersion == nil
			and ((type(saved.slots) == "table" and next(saved.slots) ~= nil)
				or (type(saved.opts) == "table" and next(saved.opts) ~= nil))
		for _, key in ipairs({ "slots", "bank", "opts", "log", "history", "collapsed", "window", "destroyed",
			"pins", "pinNext", "pinWindow", "news", "settingsFolded" }) do
			if type(saved[key]) ~= "table" then
				saved[key] = {}
			end
		end
		for key, value in pairs({
			unknown = true, warn = true, questlog = true, debug = false, minimap = true,
			tracker = true, theme = "parchment", bags = true, size = "normal", welcome = true, pinned = true,
			pinOpacity = 100, pinTextOnly = false, pinTracked = false, hideTracker = false,
			mapWorld = false, mapMinimap = false, mapItems = true, mapStyle = "theme",
			mapObjectives = true, mapTurnIns = true, mapPaths = true, mapButton = true,
			-- the button on the world map shows once markers have been on: a save that has them gets it
			mapUsed = saved.opts.mapWorld == true or saved.opts.mapMinimap == true,
		}) do
			if saved.opts[key] == nil then
				saved.opts[key] = value
			end
		end
		if type(saved.pinWindow.open) ~= "table" then
			saved.pinWindow.open = {} -- pinned quests showing their items
		end
		saved.opts.whyList = nil -- /why swap is gone: /why always opens the checklist
		for n, slot in pairs(saved.slots) do -- drop anything damaged rather than erroring on it forever
			if type(n) ~= "number" or type(slot) ~= "table" or type(slot.id) ~= "number" then
				saved.slots[n] = nil
			end
		end

		ns.db = saved
		LoadPlaces() -- the account's save: where quests were picked up and turned in
		ns.LoadNews() -- and which news the account has seen
		Log("---- session start,", VERSION, "----")
		for _, line in ipairs(earlyLog) do
			ns.db.log[#ns.db.log + 1] = line
		end
		wipe(earlyLog)
		RebuildIndex()
	elseif name == "Blizzard_WorldMap" and ns.db then -- the world map, should it load after login
		CreateMapButton()
	elseif name == "Blizzard_ObjectiveTracker" then -- the game's tracker, should it load after this addon
		ns.ApplyGameTracker()
	end
	HookBagnon()
end

function handlers.PLAYER_LOGIN()
	HookBagnon()
	HookBlizzard()
	HookTooltip()
	HookQuestLog()
	HookQuestieTracker()
	HookDestroy()
	CreateMinimapButton()
	CreateMapButton()
	RegisterOptionsPanel()
	if not status.bagnon then
		Log("Bagnon not found, only the default bags get numbers")
	end
	-- one line at most: what is new after an update, the welcome otherwise (a first install included)
	local seen = ns.db.seenVersion
	if seen ~= VERSION and (type(seen) == "string" or oldSave) then
		print(TITLE .. " Updated to " .. VERSION .. ": " .. WHATS_NEW .. ". Type |cffffffff/why|r to open it.")
	elseif ns.db.opts.welcome then
		print(TITLE .. " " .. VERSION .. " \194\183 Type |cffffffff/why|r to get started.")
	end
	ns.db.seenVersion = VERSION
	-- a new character has nothing to catch up on
	if not (type(seen) == "string" or oldSave) then
		ns.SkipNews()
	end
end

function handlers.PLAYER_ENTERING_WORLD()
	ns.ApplyGameTracker() -- login, /reload and every loading screen
	RememberBags()
	QueueSync(1)
	-- not at login: the game closes windows as the world is entered. Every session, not only the
	-- update's: news that could not be shown or was not answered is still due
	if not newsAsked then
		newsAsked = true
		After(NEWS_DELAY, "news popup", ns.ShowNews)
	end
	if not ns.settled then
		After(10, "settle", function()
			ns.settled = true
			Log("quest log settled, spots of finished quests may now be freed")
			if not ns.scannedThisSession then
				AdoptBagnonBank("login")
			end
			if next(ns.db.bank) then -- only once the bank is known, or banked leftovers would be forgotten
				local held = CountBags()
				for itemID in pairs(ns.db.history) do
					if not held[itemID] and not ns.db.bank[itemID] then
						ns.db.history[itemID] = nil
					end
				end
			end
			-- said once per version, not at every login; said again if QuestieDB is removed later
			if GetQuestieDB() then
				ns.db.warnedNoQuestieDB = nil
			elseif ns.db.warnedNoQuestieDB ~= VERSION then
				ns.db.warnedNoQuestieDB = VERSION
				print(PREFIX .. "QuestieDB isn't installed. Numbers still work for items in a quest's objectives, "
					.. "but the Keep and Not sure marks need QuestieDB.")
			end
			QueueSync()
		end)
	end
end

-- a quest tracked or untracked: with the pins the tracked quests, the panel follows
function handlers.QUEST_WATCH_LIST_CHANGED()
	ns.WatchChanged()
end

-- the fight is over: the game's tracker can be hidden or shown again, and a popup may show
function handlers.PLAYER_REGEN_ENABLED()
	ns.ApplyGameTracker()
	ns.ShowWaitingNews()
end

function handlers.QUEST_ACCEPTED(a, b)
	local questID = type(b) == "number" and b or a -- (logIndex, questID) or (questID)
	if type(questID) == "number" then
		pending[questID] = true
		RememberPlace(questID, "start")
		WatchForGivenItems(questID)
	end
	QueueSync()
end

function handlers.QUEST_TURNED_IN(questID)
	if type(questID) == "number" then
		turnedIn[questID] = true
		RememberPlace(questID, "turnin")
	end
	QueueSync()
	-- the server may flag the quest completed a moment after the sync: work every item's answer
	-- out again once it surely has (a sync keeps the answers when the log looks unchanged)
	After(3, "turn-in settle", function()
		RebuildIndex()
		ns.RefreshButtons()
		ns.RefreshList()
	end)
end

-- a quest window opened or closed: who the player talks to is noted for the accept or turn-in
handlers.QUEST_DETAIL = ns.NoteTalking
handlers.QUEST_PROGRESS = ns.NoteTalking
handlers.QUEST_COMPLETE = ns.NoteTalking
handlers.QUEST_FINISHED = ns.NoteStoppedTalking

function handlers.QUEST_LOG_UPDATE()
	QueueSync()
end

handlers.QUEST_REMOVED = handlers.QUEST_LOG_UPDATE

function handlers.BANKFRAME_OPENED()
	ns.bankOpen = true
	ScanBank()
	ns.RefreshList()
end

function handlers.BANKFRAME_CLOSED()
	if ns.bankOpen then
		ns.bankOpen = false
		After(.5, "bank closed", function()
			if not ns.scannedThisSession then -- our own scan saw nothing: Bagnon just saved the bank, use that
				AdoptBagnonBank("own scan found nothing")
			end
			WarnLeftInBank()
			ns.RefreshList()
		end)
	end
end

local bankSlotsChanged = false

function handlers.BAG_UPDATE_DELAYED()
	bankSlotsChanged = false -- this reads the bank too
	if ns.db then
		RememberBags()
		ScanBank()
		NoteHeld()
		ns.RefreshList()
	end
end

-- fires once per bank slot: a sort, or the checklist's Take all, changes many in one frame
local BankSlotsSoon = Throttle(0, "bank slots", function()
	if bankSlotsChanged then
		handlers.BAG_UPDATE_DELAYED()
	end
end)

function handlers.PLAYERBANKSLOTS_CHANGED()
	bankSlotsChanged = true
	BankSlotsSoon()
end

-- the item on the cursor is remembered, so a destroy can be recorded: the game does not say which item went
handlers.CURSOR_CHANGED = NoteCursor

handlers.DELETE_ITEM_CONFIRM = NoteCursor -- the Destroy prompt opens with the item still on the cursor

function handlers.GET_ITEM_INFO_RECEIVED(itemID, success)
	-- fires for every item any addon asks about: only react to the ones we were waiting for
	if type(itemID) ~= "number" or Secret(itemID) or not wanted[itemID] then return end

	if success == false then
		wanted[itemID] = false -- no such item: do not wait for it again
		return
	end
	wanted[itemID] = nil
	lookupCache[itemID], classCache[itemID], ns.bankSpots = nil, nil, nil
	QueueRefresh()
end

-- a look was collected (or the collection finished loading): items kept for their look may change mark
function handlers.TRANSMOG_COLLECTION_UPDATED()
	wipe(classCache)
	QueueRefresh()
end

handlers.TRANSMOG_COLLECTION_SOURCE_ADDED = handlers.TRANSMOG_COLLECTION_UPDATED

for event, handler in pairs(handlers) do
	handlers[event] = Safe(event, handler)
end

HookBagnon() -- as early as possible, before Bagnon builds its first button

frame:SetScript("OnEvent", function(_, event, ...)
	local handler = handlers[event]
	if handler and (ns.db or event == "ADDON_LOADED") then
		handler(...)
	end
end)
