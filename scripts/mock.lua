-- Mock of the game API, shared by smoke_test.lua and the scripts/test_*.lua files.
--   local M = dofile(repo .. "/scripts/mock.lua")
--   local ns, env = M.Load(repo)
-- Load() installs a fresh mock game into the globals, loads the files the .toc lists and
-- returns the addon's namespace and a helper table (frames, printed, timers, fire, runTimers,
-- strip, ok, Finish, plus bag, ITEMS, widget, layouts and the quest log rows).

local M = {}
local realprint = print


-- The game (and LuaJIT) pass extra arguments through xpcall; plain Lua 5.1 does not.
do
	local _, echoed = xpcall(function(value) return value end, function() end, 1)
	if echoed ~= 1 then
		local plain = xpcall
		function xpcall(fn, handler, ...)
			local args, count = { ... }, select("#", ...)
			return plain(function() return fn(unpack(args, 1, count)) end, handler)
		end
	end
end

function M.Load(repo)
	repo = repo or "."
	local env = { realprint = realprint, failed = 0 }
	local printed, frames = {}, {}
	env.printed, env.frames, env.timers = printed, frames, {}
	env.lines = {}
	local strings = {} -- the font strings made, for a heading that no frame holds
	env.strings = strings
	function print(...) local t = {} for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end printed[#printed + 1] = table.concat(t, " ") end
	
	local FIELDS = { _color = true, _lines = true, _link = true, _text = true, TitleText = true, Text = true, text = true, info = true, isBag = true, questID = true,
		_shadow = true, _disabledChecked = true, _w = true, _h = true, _alpha = true,
		_texture = true, _font = true, _lineColors = true, _textColor = true, _point = true, inside = true,
		_from = true, _to = true, _thickness = true, _level = true, _clamp = true }
	local function widget(kind)
		local o = { _kind = kind, _scripts = {}, _shown = true }
		return setmetatable(o, { __index = function(t, k)
			if FIELDS[k] then return nil end
			if k == "SetScript" or k == "HookScript" then return function(self, name, fn) self._scripts[name] = fn end end
			if k == "GetScript" then return function(self, name) return self._scripts[name] end end
			if k == "SetText" then return function(self, v, ...) self._text = v; self._textColor = table.concat({ ... }, ",") end end
			if k == "GetText" then return function(self) return self._text end end
			if k == "AddLine" then return function(self, v, ...)
				self._lines, self._lineColors = self._lines or {}, self._lineColors or {}
				self._lines[#self._lines + 1] = v
				self._lineColors[#self._lines] = table.concat({ ... }, ",")
			end end
			if k == "Show" then return function(self) self._shown = true end end
			if k == "Hide" then return function(self) self._shown = false end end
			if k == "SetShown" then return function(self, v) self._shown = v and true or false end end
			if k == "IsShown" or k == "IsVisible" then return function(self) return self._shown end end
			if k == "SetAlpha" then return function(self, a) self._alpha = a end end
			if k == "GetAlpha" then return function(self) return rawget(self, "_alpha") or 1 end end
			if k == "GetFrameLevel" then return function() return 1 end end
			-- sizes are remembered, so the window's resize can be tested; an unsized frame is 100 wide
			if k == "SetSize" then return function(self, w, h) self._w, self._h = w, h end end
			if k == "SetWidth" then return function(self, w) self._w = w end end
			if k == "SetHeight" then return function(self, h) self._h = h end end
			if k == "GetWidth" then return function(self) return rawget(self, "_w") or 100 end end
			if k == "GetHeight" then return function(self) return rawget(self, "_h") or 100 end end
			if k == "GetStringHeight" or k == "GetEffectiveScale" then return function() return 100 end end
			if k == "GetCenter" then return function() return 50, 50 end end
			if k == "HasScript" then return function() return true end end
			if k == "GetChecked" then return function() return true end end
			if k == "CreateFontString" then return function() local fs = widget(k); strings[#strings + 1] = fs; return fs end end
			if k == "CreateTexture" or k == "CreateAnimationGroup" then return function() return widget(k) end end
			-- a line, as the walking paths on the world map draw them
			if k == "CreateLine" then return function() local line = widget(k); env.lines[#env.lines + 1] = line; return line end end
			if k == "SetStartPoint" then return function(self, ...) self._from = { ... } end end
			if k == "SetEndPoint" then return function(self, ...) self._to = { ... } end end
			if k == "SetThickness" then return function(self, t) self._thickness = t end end
			if k == "SetFrameLevel" then return function(self, level) self._level = level end end
			if k == "SetClampRectInsets" then return function(self, ...) self._clamp = { ... } end end
			if k == "SetColorTexture" or k == "SetTextColor" or k == "SetVertexColor" then return function(self, ...) self._color = { ... } end end
			if k == "SetPoint" then return function(self, ...) self._point = { ... } end end
			if k == "SetTexture" then return function(self, t) self._texture = t end end
			if k == "SetFont" then return function(self, ...) self._font = { ... } end end
			if k == "SetShadowOffset" then return function(self, x, y) self._shadow = { x, y } end end
			if k == "SetDisabledCheckedTexture" then return function(self, t) self._disabledChecked = t end end
			if k == "GetStringWidth" then return function() return 100 end end
			if k == "GetItem" then return function(self) return "x", self._link end end
			return function() end
		end })
	end
	function CreateFrame(kind, name) local f = widget(kind); frames[#frames + 1] = f; if name then _G[name] = f end; return f end
	UIParent, Minimap, GameTooltip, ChatFontNormal = widget("ui"), widget("minimap"), widget("tip"), widget("font")
	UISpecialFrames, SlashCmdList, STANDARD_TEXT_FONT, WOW_PROJECT_ID = {}, {}, "font", 18
	function hooksecurefunc(a, b, c)
		if type(a) == "table" then
			local old = a[b]; a[b] = function(...) old(...); c(...) end
		else
			local old = _G[a]; _G[a] = function(...) old(...); b(...) end
		end
	end
	function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
	tinsert, sort, date = table.insert, table.sort, os.date
	function wipe(t) for k in pairs(t) do t[k] = nil end return t end
	function tContains(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
	function GetTime() return os.clock() end
	function GetLocale() return "enUS" end
	function GetRealZoneText() return "Mount Hyjal" end
	function GetBuildInfo() return "1.60.1", "71346", "", 16001 end
	function GetCursorPosition() return 10, 10 end
	function InCombatLockdown() return env.combat == true end
	function UnitLevel() return env.level or 60 end
	-- who the quest window belongs to and where the player stands: env.talker = { name, guid, player },
	-- env.position = { x, y } from 0 to 1 (nil inside a dungeon), env.secrets = values the game hides
	time = os.time
	function issecretvalue(value) return value ~= nil and env.secrets ~= nil and env.secrets[value] == true end
	function UnitName(unit)
		if unit == "questnpc" and env.talker then return env.talker.name end
	end
	function UnitGUID(unit)
		if unit == "questnpc" and env.talker then return env.talker.guid end
	end
	function UnitIsPlayer(unit) return unit == "questnpc" and env.talker ~= nil and env.talker.player == true end
	function UnitFactionGroup() return env.faction or "Horde" end
	function UnitRace() return "Orc", "Orc", 2 end
	function UnitClass() return "Warlock", "WARLOCK", 9 end
	function debugstack() return debug.traceback("", 2) end
	C_AddOns = { GetAddOnMetadata = function(_, key) return key == "Version" and "@project-version@" or nil end }
	Settings = {
		RegisterCanvasLayoutCategory = function(panel, name) return { panel = panel, name = name } end,
		RegisterAddOnCategory = function(category) env.optionsCategory = category end,
	}
	C_Timer = { After = function(_, fn) env.timers[#env.timers + 1] = fn end }
	
	local ITEMS = { [501] = { "Bear Paw", 12 }, [502] = { "Rep Token", 12 }, [503] = { "Old Thing", 12 }, [504] = { "Mystery", 12 },
		[505] = { "Hidden Quest Thing", 12 }, [506] = { "Kept Reward", 12 }, [507] = { "Linen Cloth", 7 },
		[263439] = { "Deadwood Tribal Beads", 12 }, [12344] = { "Seal of Ascension", 4 }, [508] = { "Future Thing", 12 },
		-- leftovers the database knows nothing about: only the addon's own memory ties them to a quest
		[509] = { "Plain Leftover", 12 }, [510] = { "Chain Leftover", 12 }, [511] = { "Twin Leftover", 12 },
		[512] = { "Confirmed Junk", 12 },
		-- 514 is for a classic quest of another class, 515 for one of Forever's own; 18629 is on the hand-picked list
		[514] = { "Warrior Thing", 12 }, [515] = { "Forever Class Thing", 12 }, [18629] = { "Black Lodestone", 12 },
		[516] = { "Doubted Thing", 12 }, [517] = { "Doubted But Wanted", 12 },
		-- doubted lines that name quests the database does not tie to the item, as the Onyxia disguise does
		[540] = { "Disguise Amulet", 12 }, [541] = { "Spent Disguise", 12 },
		-- used by a finished quest whose chain goes on, with no hand-picked line: kept by the chain alone
		[542] = { "Chain Badge", 12 },
		[513] = { "Wolf Fang", 12 },
		[518] = { "Handed Over Vial", 12 }, -- quest 101 gives it on accept; it is gone, so it was used up -- needed by quest 101, not in the bags: the checklist says where to get it
		-- gear labelled "Quest Item" (bind type 4), the way Torch of Retribution is armor: { name, class, bind, look }
		-- look: true = in the appearance collection, false = not yet, nil = cannot be worn for its look
		[530] = { "Torch Like", 4, 4, true }, [531] = { "Uncollected Torch", 4, 4, false },
		[532] = { "Wearable Leftover", 12, 4, false }, [533] = { "Plain Armor", 4, 1, false } }
	local NOT_HELD = { [513] = true, [518] = true }
	C_Item = {
		GetItemInfo = function(id)
			local i = ITEMS[id]
			if i then return i[1], "[" .. i[1] .. "]", nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, i[3] end
		end,
		GetItemInfoInstant = function(id) local i = ITEMS[id]; return id, nil, nil, nil, nil, i and i[2] end,
		IsDressableItemByID = function(id) local i = ITEMS[id]; return i ~= nil and i[4] ~= nil end,
	}
	C_TransmogCollection = { PlayerHasTransmog = function(id) local i = ITEMS[id]; return i ~= nil and i[4] == true end }
	local bag = {}
	env.bag, env.ITEMS, env.widget = bag, ITEMS, widget
	for id in pairs(ITEMS) do if not NOT_HELD[id] then bag[#bag + 1] = id end end
	table.sort(bag)
	-- bag 0 is the backpack; bag 5 is the first bank bag (4 equipped bags in this mock) and holds a Bear Paw
	-- sizes: a container's slot count when it has empty slots (env.sizes[1] = 4 gives bag 1 four)
	local containers, sizes = { [0] = bag, [5] = { 501 } }, {}
	local cursor -- { b, s, id }: the item picked up and not yet put down
	env.containers, env.sizes = containers, sizes
	env.cursor = function() return cursor end
	local function size(b) return sizes[b] or (containers[b] and #containers[b]) or 0 end
	C_Container = {
		GetContainerNumSlots = size,
		GetContainerNumFreeSlots = function(b)
			local free = 0
			for s = 1, size(b) do if not (containers[b] and containers[b][s]) then free = free + 1 end end
			return free, 0
		end,
		GetContainerItemInfo = function(b, s)
			local id = containers[b] and containers[b][s]
			return id and { itemID = id, stackCount = 2 } or nil
		end,
		GetContainerItemID = function(b, s) return containers[b] and containers[b][s] or nil end,
		-- an empty cursor picks the stack up; a full one puts it into an empty slot
		PickupContainerItem = function(b, s)
			containers[b] = containers[b] or {}
			if not cursor then
				if containers[b][s] then cursor = { b, s, containers[b][s] }; containers[b][s] = nil end
			elseif not containers[b][s] then
				containers[b][s] = cursor[3]; cursor = nil
			end
		end,
	}
	function GetCursorInfo() if cursor then return "item", cursor[3] end end
	function ClearCursor() if cursor then containers[cursor[1]][cursor[2]] = cursor[3]; cursor = nil end end
	local LOG = { { title = "Mount Hyjal", isHeader = true }, { title = "Bear Necessities", questID = 100 }, { title = "Other", questID = 101 } }
	local function InLog(q)
		for _, entry in ipairs(LOG) do if entry.questID == q then return true end end
		return false
	end
	local completed = { [300] = true, [301] = true, [600] = true }
	C_QuestLog = {
		GetNumQuestLogEntries = function() return #LOG end,
		GetInfo = function(i) return LOG[i] end,
		IsOnQuest = function(q) return InLog(q) end,
		GetTitleForQuestID = function(q) return "Quest " .. q end,
		GetQuestObjectives = function(q)
			if env.objectives[q] then return env.objectives[q] end
			if q == 100 then return { { type = "item", text = "Bear Paw: 0/5" } } end
			if q == 101 then return { { type = "item", text = "Wolf Fang: 1/3" } } end
			return {}
		end,
		IsQuestFlaggedCompleted = function(q) return completed[q] or false end,
		GetLogIndexForQuestID = function(q) return (q == 100 and 2) or (q == 101 and 3) or nil end,
		IsComplete = function(q) return env.complete[q] == true end,
	}
	env.complete = {} -- questID -> true: ready to turn in
	env.log = LOG -- a test may add its own quests
	env.objectives = {} -- questID -> the game's objective list, in place of the mock's own
	-- the quest log's text: (story, objective) for quest 100 only; 101 falls back to the database
	function GetQuestLogQuestText(i) if i == 2 then return "The bears are angry.", "Collect 5 Bear Paws." end end
	local QUESTS = {
		[100] = { name = "Bear Necessities", objectives = { nil, nil, { { 501 } } }, zoneOrSort = 616, finishedBy = { { 7100 } } },
		[101] = { name = "Other", objectives = { nil, nil, { { 513 } } }, zoneOrSort = 616, sourceItemId = 518,
			objectivesText = { "Bring back 3 fangs." } },
		[200] = { name = "Rep Turn-in", objectives = { nil, nil, { { 502 } } }, specialFlags = 1 },
		[300] = { name = "Done Quest", objectives = { nil, nil, { { 503 }, { 506 }, { 18629 }, { 516 }, { 540 }, { 541 }, { 530 }, { 531 }, { 532 } } } },
		[700] = { name = "Warriors Only", objectives = { nil, nil, { { 514 } } }, requiredClasses = 1 },
		[95000] = { name = "Forever, Listed For Warriors", objectives = { nil, nil, { { 515 } } }, requiredClasses = 1 },
		[400] = { name = "Hidden", objectives = { nil, nil, { { 505 } } } },
		[500] = { name = "Later Quest", objectives = { nil, nil, { { 508 }, { 517 } } } },
		-- a chain: 600 is finished, 601 follows it and is not
		[301] = { name = "Done Turn-in", finishedBy = { { 7100 } } }, -- finished, and no quest follows it
		-- handed in to someone inside a dungeon: the map pin goes to the dungeon's door
		[302] = { name = "Dungeon Turn-in", finishedBy = { { 7200 } } },
		-- nothing the database can place: only a zone, which is a dungeon (303) or has a map the
		-- client cannot draw (304)
		[303] = { name = "Somewhere In The Spire", zoneOrSort = 1583 },
		[304] = { name = "Somewhere Undrawn", zoneOrSort = 617 },
		[600] = { name = "Chain Start", objectives = { nil, nil, { { 542 } } } },
		[601] = { name = "Chain Second", preQuestSingle = { 600 } },
		-- for the map pins: in the log only after env.AddMapQuests()
		[102] = { name = "Two Things", objectives = { { { 7001 } }, { { 8001 } } } },
		[103] = { name = "Ready One", finishedBy = { { 7100 } } },
		[104] = { name = "Deep One", objectives = { { { 7200 } } }, finishedBy = { { 7100 } } },
		[105] = { name = "Wolf Cull", objectives = { { { 7300 } } } },
		[106] = { name = "Keeper Talk", objectives = { { { 7100 } } }, startedBy = { { 7100 } } },
		-- the database has a second objective the game does not list, and no spawns for the first
		[107] = { name = "Sleepy Cull", objectives = { { { 7003 }, { 7001 } } } },
		-- handed in to an NPC with many spawns; in the log only when a test adds it
		[109] = { name = "Walker Hand-in", finishedBy = { { 7300 } } },
		[108] = { name = "Listen Closely", extraObjectives = { { { [616] = { { 80, 80 } } }, 1, "Listen here" } } },
	}
	-- more quests in the log, for the map pins; 103 is ready to turn in
	function env.AddMapQuests()
		for _, q in ipairs({ 102, 103, 104, 105, 106, 107, 108 }) do
			LOG[#LOG + 1] = { title = QUESTS[q].name, questID = q }
		end
		env.complete[103] = true
		env.objectives[102] = { { type = "monster", text = "Angry Bear slain: 0/8" },
			{ type = "object", text = "Altar used: 0/1" } }
		env.objectives[104] = { { type = "monster", text = "Deep Keeper slain: 0/1" } }
		env.objectives[105] = { { type = "monster", text = "Many Wolves slain: 0/60" } }
		env.objectives[106] = { { type = "monster", text = "Bear Keeper found: 0/1" } }
		env.objectives[107] = { { type = "monster", text = "Sleepy Bear slain: 0/1" } }
		env.objectives[108] = { { type = "event", text = "Listen to the wind" } }
	end
	-- two different items are both called "Twin Leftover"
	local DBITEMS = { [506] = { questRewards = { 300 } }, [530] = { questRewards = { 300 } }, [531] = { questRewards = { 300 } }, [511] = { name = "Twin Leftover" }, [9511] = { name = "Twin Leftover" },
		[501] = { npcDrops = { 7001, 7002, 7003 } }, [513] = { npcDrops = { 7001, 7002, 7003 } }, -- two kinds of bear
		[519] = { itemDrops = { 520 } } } -- found inside a box whose item data has not arrived
	local DBNPCS = { [7001] = { name = "Angry Bear", zoneID = 616, spawns = { [616] = { { 40, 50 }, { 41, 51 } } } },
		[7100] = { name = "Bear Keeper", zoneID = 616, spawns = { [616] = { { 10, 20 } } } },
		[7200] = { name = "Deep Keeper", zoneID = 1583, spawns = { [1583] = { { 50, 50 } } } }, [7002] = { name = "Angry Bear", zoneID = 616 },
		[7003] = { name = "Sleepy Bear", zoneID = 616 } }
	-- 60 spawns in six rows of ten, far enough apart that none merge
	local wolves = {}
	for i = 0, 59 do wolves[#wolves + 1] = { 5 + (i % 10) * 9, 7 + math.floor(i / 10) * 15 } end
	DBNPCS[7300] = { name = "Many Wolves", zoneID = 616, spawns = { [616] = wolves } }
	local DBOBJECTS = { [8001] = { name = "Odd Altar", spawns = { [616] = { { 70, 70 } } } } }
	-- the Bear Keeper walks: a path where it spawns, with points close together, one through an area
	-- it has no spawn in, and one inside a dungeon
	function env.AddWalker()
		DBNPCS[7100].waypoints = { [616] = { { { 10, 20 }, { 10.1, 20.1 }, { 20, 20 }, { 20.1, 20 }, { 20, 30 } }, { { 1, 1 } } },
			[617] = { { { 5, 6 }, { 7, 8 } } }, [1583] = { { { 1, 1 }, { 9, 9 } } } }
	end
	-- quest items held, for the map pins: call before ADDON_LOADED, so the item index sees their quests
	function env.AddMapItems()
		local function npc(id, name, x, y)
			DBNPCS[id] = { name = name, zoneID = 616, spawns = { [616] = { { x, y } } } }
		end
		npc(7400, "Token Taker", 30, 30)
		npc(7500, "Letter Writer", 25, 35)
		npc(7600, "Map Reader", 45, 25)
		npc(7700, "Chain Master", 55, 15)
		npc(7800, "Map Giver", 65, 45)
		-- blue: quest 200 is repeatable and uses the Rep Token (502), already in the bags
		QUESTS[200].finishedBy = { { 7400 } }
		-- blue, handed in where quest 103 is: the two pins share the spot
		QUESTS[203] = { name = "Keeper Hand-in", objectives = { nil, nil, { { 553 } } }, specialFlags = 1,
			finishedBy = { { 7100 } } }
		-- yellow: not picked up, above the player's level; its item is only ever in the bank
		QUESTS[201] = { name = "Distant Letter", objectives = { nil, nil, { { 550 } } }, startedBy = { { 7500 } },
			requiredLevel = 70 }
		-- yellow: the item itself starts the quest, so the pin goes to the turn-in
		QUESTS[202] = { name = "Torn Map", startedBy = { { 7800 } }, finishedBy = { { 7600 } } }
		DBITEMS[551] = { startQuest = 202 }
		-- yellow by the chain: 600 is done and 601 follows it (items 510 and 542)
		QUESTS[601].startedBy = { { 7700 } }
		-- a blue and a yellow item whose NPC stands only inside a dungeon: no pin
		QUESTS[204] = { name = "Deep Hand-in", objectives = { nil, nil, { { 554 } } }, specialFlags = 1,
			finishedBy = { { 7200 } } }
		QUESTS[205] = { name = "Deep Errand", objectives = { nil, nil, { { 555 } } }, startedBy = { { 7200 } } }
		ITEMS[554], ITEMS[555] = { "Deep Token", 12 }, { "Deep Note", 12 }
		bag[#bag + 1], bag[#bag + 2] = 554, 555
		ITEMS[550], ITEMS[551] = { "Sealed Letter", 12 }, { "Torn Map", 12 }
		ITEMS[552], ITEMS[553] = { "Hand-in Token", 12 }, { "Keeper Charm", 12 }
		for _, id in ipairs({ 551, 552, 553 }) do bag[#bag + 1] = id end
		env.quests = QUESTS
	end
	function GetLibQuestieDB() return {
		Quest = { Get = function(id, key) return QUESTS[id] and QUESTS[id][key] end,
			GetAllIds = function() local t = {} for id in pairs(QUESTS) do t[id] = true end return t end },
		Item = { Get = function(id, key) return DBITEMS[id] and DBITEMS[id][key] end,
			GetAllIds = function() local t = {} for id in pairs(DBITEMS) do t[id] = true end return t end },
		Npc = { Get = function(id, key) return DBNPCS[id] and DBNPCS[id][key] end },
		Object = { Get = function(id, key) return DBOBJECTS[id] and DBOBJECTS[id][key] end },
		-- Questie's zone tables as QuestieDB ships them: Mount Hyjal (area 616) is map 198, and the
		-- dungeon (1583) has a map of its own, so only the dungeon rule keeps a pin off it
		Support = { Get = function(name)
			if name == "ZoneDB" then return { private = { areaIdToUiMapId = "return { [616] = 198, [617] = 250, [1583] = 250 }",
				dungeons = { [1583] = { "Blackrock Spire", nil, 616, { { 616, 30, 40 } } } } } } end
		end },
	} end
	-- Questie's tracker: the function that names a quest on it, and the redraw
	questieTrackerUpdates = 0
	questieTrackerData = { GetColoredQuestName = function(quest) return "[58] " .. quest.name end }
	questieTrackerModule = { Update = function() questieTrackerUpdates = questieTrackerUpdates + 1 end }
	QuestieLoader = { ImportModule = function(_, name)
		if name == "QuestieCorrections" then return { hiddenQuests = { [400] = true } } end
		if name == "QuestiePlayer" then return { HasRequiredRace = function() return true end, HasRequiredClass = function(mask) return not mask or mask == 0 or mask % 512 >= 256 end } end
		if name == "QuestieEvent" then return { IsEventQuest = function() return false end, GetEventNameFor = function() return "" end } end
		if name == "TrackerData" then return questieTrackerData end
		if name == "QuestieTracker" then return questieTrackerModule end
		return {}
	end }
	env.waypoints, env.openedMaps = {}, {}
	C_Map = { GetAreaInfo = function() return "Mount Hyjal" end,
		GetMapInfo = function(id) return { name = id == 198 and "Mount Hyjal" or "Somewhere" } end,
		GetMapArtLayers = function(id) if id ~= 250 then return { {} } end end, -- 250 has no art
		GetBestMapForUnit = function() return env.playerMap or 198 end,
		GetPlayerMapPosition = function()
			local at = env.position
			if at then return { x = at[1], y = at[2], GetXY = function(self) return self.x, self.y end } end
		end,
		CanSetUserWaypointOnMap = function() return true end,
		SetUserWaypoint = function(point) env.waypoints[#env.waypoints + 1] = point end }
	UiMapPoint = { CreateFromCoordinates = function(map, x, y) return { map = map, x = x, y = y } end }
	C_SuperTrack = { SetSuperTrackedUserWaypoint = function(on) env.superTracked = on end }
	-- the world map: its canvas is 1000 by 600, and half that size on screen
	env.canvas, env.shownMap, env.canvasScale = widget("canvas"), 198, 0.5
	env.canvas:SetSize(1000, 600)
	WorldMapFrame = widget("worldmap")
	rawset(WorldMapFrame, "GetCanvas", function() return env.canvas end)
	rawset(WorldMapFrame, "GetMapID", function() return env.shownMap end)
	rawset(WorldMapFrame, "GetCanvasScale", function() return env.canvasScale end)
	function OpenWorldMap(map)
		if not C_Map.GetMapArtLayers(map) then error("attempt to index local 'layers' (a nil value)") end
		env.openedMaps[#env.openedMaps + 1] = map
	end
	Bagnon = { Item = { Update = function() end } }
	
	-- the quest list beside the world map: one title row and one objective row for quest 100
	local titleRow, objectiveRow = widget("title"), widget("objective")
	rawset(titleRow, "questID", 100); rawset(titleRow, "Text", widget("fs")); titleRow.Text:SetText("[58] Bear Necessities")
	rawset(objectiveRow, "questID", 100); rawset(objectiveRow, "Text", widget("fs")); objectiveRow.Text:SetText("0/5 Bear Paw")
	QuestScrollFrame = widget("questlist")
	-- a second title row, for quest 101, with a map pin in its left margin
	local pinnedRow, pin = widget("title"), widget("pin")
	rawset(pinnedRow, "questID", 101); rawset(pinnedRow, "Text", widget("fs")); pinnedRow.Text:SetText("[57] Other")
	rawset(pin, "parent", pinnedRow)
	rawset(QuestScrollFrame, "titleFramePool", { EnumerateActive = function() return pairs({ [titleRow] = true, [pinnedRow] = true }) end })
	-- the font strings the addon adds to a row's margin, in the order it makes them: number, bank icon
	local margin = {}
	rawset(titleRow, "CreateFontString", function() local fs = widget("fs"); margin[#margin + 1] = fs; return fs end)
	function QuestLogQuests_Update() end
	-- a numbered title needs a second line: the row has to grow with it, and the list be laid out again
	local listLayouts = 0
	env.layouts = function() return listLayouts end
	for _, row in ipairs({ titleRow, pinnedRow }) do
		rawset(row.Text, "GetHeight", function(self) return (self._text or ""):find("#", 1, true) and 28 or 14 end)
		rawset(row, "_height", 40)
		rawset(row, "GetHeight", function(self) return rawget(self, "_height") end)
		rawset(row, "SetHeight", function(self, h) rawset(self, "_height", h) end)
	end
	rawset(QuestScrollFrame, "Contents", { Layout = function() listLayouts = listLayouts + 1 end,
		GetChildren = function() return titleRow, pinnedRow, pin end })


	-- the map pin libraries: the real ones need the game, so these record the pins they are given
	env.worldPins, env.miniPins = {}, {}
	local function Recorder(list)
		return function(_, _, icon, mapID, x, y)
			-- the real library refuses a map it has no position data for
			if mapID == env.refusedMap then return false end
			list[#list + 1] = { icon = icon, mapID = mapID, x = x, y = y }
			return true
		end
	end
	local libs = {
		["HereBeDragons-2.0"] = {},
		["HereBeDragons-Pins-2.0"] = {
			AddWorldMapIconMap = Recorder(env.worldPins), AddMinimapIconMap = Recorder(env.miniPins),
			RemoveAllWorldMapIcons = function() wipe(env.worldPins) end,
			RemoveAllMinimapIcons = function() wipe(env.miniPins) end,
		},
	}
	function LibStub(name) if not env.noMapLibs then return libs[name] end end

	-- load the files the .toc lists, in its order, the way the game does (the libraries are faked above)
	local ns, loaded = {}, 0
	for line in io.lines(repo .. "/WhyDoIHaveThisItem.toc") do
		line = line:gsub("\r", "")
		if line ~= "" and not line:find("^#") then
			-- a mistyped path would cost every player that file without a word, the libraries too
			local file = io.open(repo .. "/" .. line:gsub("\\", "/"))
			assert(file, "the .toc lists a missing file: " .. line)
			file:close()
		end
		if line ~= "" and not line:find("^#") and not line:find("^libs") then
			assert(loadfile(repo .. "/" .. line:gsub("\\", "/")))("WhyDoIHaveThisItem", ns)
			loaded = loaded + 1
			if line:find("KnownItems") then -- a hand-confirmed safe line, as a player report would add one
				table.insert(ns.KnownItems, { name = "Confirmed Junk", mark = "safe", note = "Confirmed left over." })
				-- doubted lines: one whose only quest is done, one whose quest is still open
				table.insert(ns.KnownItems, { name = "Doubted Thing", mark = "unsure", note = "Nobody has checked." })
				table.insert(ns.KnownItems, { name = "Doubted But Wanted", mark = "unsure", note = "Nobody has checked." })
				-- kept by the list alone: no quest ID, so no map pin
				table.insert(ns.KnownItems, { name = "Hand-in Token", mark = "again" })
				-- lines that name more quests: one still in the log, one finished
				table.insert(ns.KnownItems, { id = 540, name = "Disguise Amulet", mark = "unsure", quests = { 101 }, note = "Worn to hand in." })
				table.insert(ns.KnownItems, { id = 541, name = "Spent Disguise", mark = "unsure", quests = { 301 }, note = "Worn to hand in." })
			end
		end
	end
	assert(loaded > 1, "the .toc lists no files")

	-- what the addon remembers from earlier sessions: leftovers of quests that were turned in
	WhyDoIHaveThisItemDB = { history = {
		[509] = { id = 300, title = "Done Quest", done = true },   -- no later quest: probably safe, not an X
		[510] = { id = 600, title = "Chain Start", done = true },  -- quest 601 follows and is not finished: keep
		[511] = { id = 300, title = "Done Quest", done = true },   -- shares its name with another item
	} }


	env.ns = ns
	env.bag, env.ITEMS, env.widget = bag, ITEMS, widget
	env.titleRow, env.objectiveRow, env.pinnedRow, env.pin, env.margin = titleRow, objectiveRow, pinnedRow, pin, margin
	env.questieTrackerData, env.questieTrackerModule = questieTrackerData, questieTrackerModule

	local eventFrame
	for _, f in ipairs(frames) do if f._scripts.OnEvent then eventFrame = f end end
	assert(eventFrame, "no event frame")
	function env.fire(...)
		-- entering the world, the game closes every window Escape would (CloseAllWindows), before addons hear of it
		if ... == "PLAYER_ENTERING_WORLD" then
			for _, name in ipairs(UISpecialFrames) do
				local f = _G[name]
				if f and f:IsShown() then
					f:Hide()
					local onHide = f:GetScript("OnHide")
					if onHide then onHide(f) end
				end
			end
		end
		eventFrame._scripts.OnEvent(eventFrame, ...)
	end
	function env.runTimers()
		for _ = 1, 400 do
			local batch = env.timers
			env.timers = {}
			if #batch == 0 then break end
			for _, fn in ipairs(batch) do fn() end
		end
	end
	function env.strip(s) return s and (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "<icon>")) end
	function env.ok(name, passed)
		if not passed then env.failed = env.failed + 1 end
		realprint((passed and "ok   " or "FAIL ") .. name)
	end
	function env.Finish() os.exit(env.failed > 0 and 1 or 0) end
	return ns, env
end

return M
