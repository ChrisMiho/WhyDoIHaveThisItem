--[[
	What a quest in the log says, and where its next step is: the quest's own
	text from the game, and one map pin on what the quest needs next (the turn-in
	NPC once it is ready, else what its first unfinished objective needs), from
	the quest database.
--]]

local _, ns = ...
if ns.disabled then return end -- unsupported client, see Util.lua

local GetQuestieDB, QuestieQuery, Secret, Log, PREFIX = ns.GetQuestieDB, ns.QuestieQuery, ns.Secret, ns.Log, ns.PREFIX
local DOT = ns.DOT

local NO_SPOT = "No map spot known for this quest."
local ZONE_ONLY = "No map spot known for this quest. The map shows its zone."


--[[ The quest's own text ]]--

local function Text(value)
	if type(value) == "string" and not Secret(value) then
		value = strtrim(value)
		if value ~= "" then return value end
	end
end

local function LogIndex(questID)
	if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
		local ok, index = pcall(C_QuestLog.GetLogIndexForQuestID, questID)
		if ok and type(index) == "number" and not Secret(index) and index > 0 then
			return index
		end
	end
end

-- The quest's objective line and its story, as the quest log has them; without the log's text,
-- the database's objective lines and no story. Either may be nil.
local function QuestText(questID)
	local index = LogIndex(questID)
	if index and GetQuestLogQuestText then
		local ok, story, objective = pcall(GetQuestLogQuestText, index)
		if ok and (Text(objective) or Text(story)) then
			return Text(objective), Text(story)
		end
	end

	local QuestieDB = GetQuestieDB()
	local lines = QuestieDB and QuestieQuery(QuestieDB, questID, "objectivesText")
	if type(lines) == "table" then
		local parts = {}
		for _, line in ipairs(lines) do
			line = Text(line)
			if line then parts[#parts + 1] = line end
		end
		if #parts > 0 then return table.concat(parts, "\n\n"), nil end
	elseif Text(lines) then
		return Text(lines), nil
	end
end


--[[ From the database's area IDs to the game's maps ]]--

local zones -- { map = areaID -> uiMapID, dungeonOf = areaID -> dungeon entry }, read once

-- Questie's zone tables, shipped in QuestieDB: some are kept as "return {...}" text
local function Table(value)
	if type(value) == "table" then return value end
	if type(value) == "string" and loadstring then
		local chunk = loadstring(value)
		if chunk then
			local ok, t = pcall(chunk)
			if ok and type(t) == "table" then return t end
		end
	end
	return {}
end

local function Zones()
	if zones then return zones end
	local QuestieDB = GetQuestieDB()
	local support = QuestieDB and QuestieDB.Support
	local zoneDB
	if type(support) == "table" and type(support.Get) == "function" then
		local ok, module = pcall(support.Get, "ZoneDB")
		zoneDB = ok and type(module) == "table" and module or nil
	end
	if not zoneDB then return { map = {}, dungeonOf = {} } end -- QuestieDB not there yet: ask again next time

	local private = type(zoneDB.private) == "table" and zoneDB.private or {}
	local map = {}
	for areaID, mapID in pairs(Table(private.areaIdToUiMapId)) do
		map[areaID] = mapID
	end
	for areaID, mapID in pairs(Table(private.areaIdToUiMapIdOverride)) do
		map[areaID] = mapID ~= 0 and mapID or nil
	end
	local dungeonOf = {}
	for areaID, entry in pairs(Table(private.dungeons)) do
		if type(entry) == "table" then
			dungeonOf[areaID] = entry
			for _, other in ipairs(type(entry[2]) == "table" and entry[2] or {}) do
				dungeonOf[other] = entry
			end
		end
	end
	zones = { map = map, dungeonOf = dungeonOf }
	Log("zone tables read for map pins")
	return zones
end

local function ZoneName(areaID, mapID)
	if mapID and C_Map and C_Map.GetMapInfo then
		local info = C_Map.GetMapInfo(mapID)
		if type(info) == "table" and Text(info.name) then return Text(info.name) end
	end
	if C_Map and C_Map.GetAreaInfo then
		return Text(C_Map.GetAreaInfo(areaID))
	end
end

local function PlayerMap()
	if C_Map and C_Map.GetBestMapForUnit then
		local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
		if ok and type(mapID) == "number" and not Secret(mapID) then return mapID end
	end
end


--[[ What the next step needs, and where that stands ]]--

-- spots: { name, areaID, x, y } added for every spawn of an NPC or object
local function AddSpawns(spots, name, spawns)
	if type(spawns) ~= "table" then return end
	for areaID, list in pairs(spawns) do
		if type(areaID) == "number" and type(list) == "table" then
			for _, point in ipairs(list) do
				local x, y = type(point) == "table" and point[1], type(point) == "table" and point[2]
				if type(x) == "number" and type(y) == "number" and x >= 0 and y >= 0 then
					spots[#spots + 1] = { name = name, areaID = areaID, x = x, y = y }
				end
			end
		end
	end
end

local function AddTarget(QuestieDB, spots, kind, id)
	local query = kind == "object" and QuestieDB.QueryObjectSingle or QuestieDB.QueryNPCSingle
	if type(id) ~= "number" or not query then return end
	local okName, name = pcall(query, id, "name")
	local okSpawns, spawns = pcall(query, id, "spawns")
	if okSpawns then
		AddSpawns(spots, okName and Text(name) or nil, spawns)
	end
end

local function AddItem(QuestieDB, spots, itemID)
	if type(itemID) ~= "number" or not QuestieDB.QueryItemSingle then return end
	for kind, key in pairs({ npc = "npcDrops", object = "objectDrops" }) do
		local ok, ids = pcall(QuestieDB.QueryItemSingle, itemID, key)
		for _, id in ipairs(ok and type(ids) == "table" and ids or {}) do
			AddTarget(QuestieDB, spots, kind, id)
		end
	end
end

-- The id of entry n of one of the database's objective lists ({ id, text } rows)
local function EntryID(list, n)
	local entry = type(list) == "table" and list[n]
	if type(entry) == "table" then return entry[1] end
	return entry
end

-- Spots for one objective of the database: kind is "monster", "object", "item" or "extra"
local function AddObjective(QuestieDB, spots, objectives, kind, n)
	if kind == "monster" then
		AddTarget(QuestieDB, spots, "npc", EntryID(objectives[1], n))
		local credit = type(objectives[5]) == "table" and objectives[5][n] -- kill credit: { { npc, ... }, root }
		for _, id in ipairs(type(credit) == "table" and type(credit[1]) == "table" and credit[1] or {}) do
			AddTarget(QuestieDB, spots, "npc", id)
		end
	elseif kind == "object" then
		AddTarget(QuestieDB, spots, "object", EntryID(objectives[2], n))
	elseif kind == "item" then
		AddItem(QuestieDB, spots, EntryID(objectives[3], n))
	end
end

local GAME_KIND = { monster = "monster", object = "object", item = "item" }

-- The quest's turn-in NPCs, then objects
local function TurnInSpots(QuestieDB, questID)
	local spots = {}
	local finishers = QuestieQuery(QuestieDB, questID, "finishedBy")
	if type(finishers) == "table" then
		for _, id in ipairs(type(finishers[1]) == "table" and finishers[1] or {}) do
			AddTarget(QuestieDB, spots, "npc", id)
		end
		if #spots == 0 then
			for _, id in ipairs(type(finishers[2]) == "table" and finishers[2] or {}) do
				AddTarget(QuestieDB, spots, "object", id)
			end
		end
	end
	return spots
end

-- Spots for the first unfinished objective, and the game's text for it
local function ObjectiveSpots(QuestieDB, questID)
	local objectives = QuestieQuery(QuestieDB, questID, "objectives")
	objectives = type(objectives) == "table" and objectives or {}
	local extra = QuestieQuery(QuestieDB, questID, "extraObjectives")
	extra = type(extra) == "table" and extra or {}

	local game = {}
	if C_QuestLog and C_QuestLog.GetQuestObjectives then
		local ok, list = pcall(C_QuestLog.GetQuestObjectives, questID)
		game = ok and type(list) == "table" and list or {}
	end

	-- the game's objectives, matched to the database's by kind and place among that kind
	local seen = {}
	for _, objective in ipairs(game) do
		local kind = type(objective) == "table" and GAME_KIND[objective.type] or nil
		if kind then
			seen[kind] = (seen[kind] or 0) + 1
		end
		if type(objective) == "table" and objective.finished ~= true then
			local spots = {}
			if kind then
				AddObjective(QuestieDB, spots, objectives, kind, seen[kind])
			end
			if #spots > 0 then
				return spots, Text(objective.text)
			end
		end
	end

	-- the game's objectives told nothing: the first database objective with spawns
	do
		for _, kind in ipairs({ "monster", "object", "item" }) do
			local list = objectives[kind == "monster" and 1 or kind == "object" and 2 or 3]
			for n in ipairs(type(list) == "table" and list or {}) do
				local spots = {}
				AddObjective(QuestieDB, spots, objectives, kind, n)
				if #spots > 0 then return spots, nil end
			end
		end
		for _, entry in ipairs(extra) do -- { spawns, icon, text, index, { { "monster" | "object", id } } }
			if type(entry) == "table" then
				local spots = {}
				AddSpawns(spots, nil, entry[1])
				for _, target in ipairs(type(entry[5]) == "table" and entry[5] or {}) do
					if type(target) == "table" then
						AddTarget(QuestieDB, spots, target[1] == "object" and "object" or "npc", target[2])
					end
				end
				if #spots > 0 then return spots, Text(entry[3]) end
			end
		end
	end
	return {}, nil
end

-- Turns the spots into one place: in the player's own map first, else the map with the most spots.
-- A spot inside a dungeon becomes the dungeon's entrance.
local function Choose(spots)
	local z = Zones()
	local byMap, order = {}, {}
	for _, spot in ipairs(spots) do
		local dungeon = z.dungeonOf[spot.areaID]
		local place = spot
		if dungeon then
			local doors = type(dungeon[4]) == "table" and dungeon[4] or {}
			local door = type(doors[1]) == "table" and doors[1] or nil
			place = door and { name = spot.name, areaID = door[1], x = door[2], y = door[3], inside = Text(dungeon[1]) }
				or nil
		end
		local mapID = place and z.map[place.areaID]
		if mapID then
			place.mapID = mapID
			if not byMap[mapID] then
				byMap[mapID] = {}
				order[#order + 1] = mapID
			end
			table.insert(byMap[mapID], place)
		end
	end
	if #order == 0 then return end

	local here, best = PlayerMap(), nil
	for _, mapID in ipairs(order) do
		if mapID == here then
			best = mapID
			break
		end
		if not best or #byMap[mapID] > #byMap[best] then
			best = mapID
		end
	end
	local place = byMap[best][1]
	place.zone = ZoneName(place.areaID, place.mapID)
	return place
end

local function IsReady(questID)
	return ns.QuestIsReady and ns.QuestIsReady(questID) or false
end

-- The quest's next step: { name, mapID, x, y, zone, inside, why, turnIn } or nil. With no step,
-- the second value is the map of the quest's zone, when the database names one.
local function NextStep(questID)
	local QuestieDB = GetQuestieDB()
	if not QuestieDB or type(questID) ~= "number" then return end

	local place
	if IsReady(questID) then
		place = Choose(TurnInSpots(QuestieDB, questID))
		if place then place.turnIn = true end
	else
		local spots, why = ObjectiveSpots(QuestieDB, questID)
		if #spots > 0 then
			place = Choose(spots)
			if place then place.why = why end
		else -- no objectives the database can place: the next step is the turn-in
			place = Choose(TurnInSpots(QuestieDB, questID))
			if place then place.turnIn = true end
		end
	end
	if place then return place end

	local zone = QuestieQuery(QuestieDB, questID, "zoneOrSort")
	return nil, type(zone) == "number" and zone > 0 and Zones().map[zone] or nil
end

local function OpenMap(mapID)
	if OpenWorldMap then
		OpenWorldMap(mapID)
	elseif WorldMapFrame then
		if not WorldMapFrame:IsShown() and ToggleWorldMap then ToggleWorldMap() end
		if WorldMapFrame.SetMapID then WorldMapFrame:SetMapID(mapID) end
	end
end

-- "Rexxar, Desolace · turn in"
local function Describe(place)
	local where = place.inside and ("inside " .. place.inside) or place.zone
	local what = place.name and where and (place.name .. ", " .. where) or place.name or where or "the spot"
	local why = place.turnIn and "turn in" or place.why
	return why and (what .. DOT .. why) or what
end

-- Puts the game's map pin on the quest's next step and opens the map there. Returns true when
-- a pin was placed. One line in chat says what it is for.
local function ShowOnMap(questID)
	local place, zoneMap = NextStep(questID)
	if not place then
		if zoneMap then
			OpenMap(zoneMap)
			print(PREFIX .. ZONE_ONLY)
		else
			print(PREFIX .. NO_SPOT)
		end
		Log("map pin: nothing known for quest", questID)
		return false
	end

	local pinned = false
	local canPin = C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates
	if canPin and (not C_Map.CanSetUserWaypointOnMap or C_Map.CanSetUserWaypointOnMap(place.mapID)) then
		C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(place.mapID, place.x / 100, place.y / 100))
		if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
			C_SuperTrack.SetSuperTrackedUserWaypoint(true)
		end
		pinned = true
	end
	OpenMap(place.mapID)
	print(PREFIX .. "Map pin: " .. Describe(place))
	Log("map pin for quest", questID, place.mapID, place.x, place.y, pinned and "pinned" or "map only")
	return pinned
end


-- Shared with the other files
ns.QuestText = QuestText
ns.NextStep = NextStep
ns.ShowOnMap = ShowOnMap
