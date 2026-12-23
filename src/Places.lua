--[[
	Where the player picked up and turned in each quest: the map, the position
	and who they were talking to at that moment. It stands in for a turn-in spot
	where the quest database knows none, and is shared by the account's
	characters. A remembered spot is where the player stood, not the NPC's own
	place.
--]]

local _, ns = ...
if ns.disabled then return end -- unsupported client, see Util.lua

local Log, Safe, Secret = ns.Log, ns.Safe, ns.Secret

local LIMIT = 500    -- the most quests remembered; the ones seen longest ago go first
local KEEP = 3       -- the most spots remembered for one step of a quest: an NPC may walk
local SAME = 3       -- a new spot closer than this to an old one, in map percent, replaces it
local GRACE = 2      -- seconds after the quest window closes that its NPC still counts
local STALE = 300    -- a note this old is dropped, should the client never say the window closed
local TALKED_TO = { Creature = true, GameObject = true, Vehicle = true, Pet = true }

-- What the player reads about a remembered spot, on a marker and in chat
local PLACE_WORDS = {
	turnin = "Where you turned this in last time",
	before = "Where you turned this in before",
	start = "Picked up here",
	warning = "Turn-in spot unknown. Look this quest up.",
}

local talking -- { name, at, opened, closed }: who the open quest window belongs to

local function Readable(value)
	if type(value) == "string" and not Secret(value) and value ~= "" then return value end
end

-- The name of the NPC or object the player is talking to, or nil: also for another player (a
-- shared quest) or an item, where the player's position says nothing about the quest
local function Talker()
	if not UnitName then return end
	for _, unit in ipairs({ "questnpc", "npc" }) do
		local ok, name = pcall(UnitName, unit)
		name = ok and Readable(name) or nil
		if name then
			local isPlayer = UnitIsPlayer and UnitIsPlayer(unit)
			if Secret(isPlayer) or isPlayer then return end
			local guid = UnitGUID and UnitGUID(unit)
			if type(guid) == "string" and not Secret(guid) and not TALKED_TO[guid:match("^(%a+)%-") or ""] then
				return
			end
			return name
		end
	end
end

-- The player's map and position, x and y from 0 to 100, or nil where the game gives none (inside
-- a dungeon) or keeps it secret
local function Here()
	if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return end
	local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
	if not ok or Secret(mapID) or type(mapID) ~= "number" then return end

	local okPosition, position = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
	if not okPosition or Secret(position) or type(position) ~= "table" then return end
	local okXY, x, y = pcall(function() return position:GetXY() end)
	if not okXY or Secret(x) or Secret(y) or type(x) ~= "number" or type(y) ~= "number" then return end
	if x <= 0 or y <= 0 or x > 1 or y > 1 then return end -- 0, 0 is "not on this map"
	return { mapID = mapID, x = math.floor(x * 10000 + 0.5) / 100, y = math.floor(y * 10000 + 0.5) / 100 }
end

local function Faction()
	if UnitFactionGroup then
		local ok, faction = pcall(UnitFactionGroup, "player")
		return ok and Readable(faction) or nil
	end
end

-- A quest window opened: the accept or turn-in event may come when it is already closing
local function NoteTalking()
	local name = Talker()
	talking = name and { name = name, at = Here(), opened = GetTime() } or nil
end

local function NoteStoppedTalking()
	if talking and not talking.closed then talking.closed = GetTime() end
end

-- Who the player is talking to now, or was a moment ago, and where that was noted
local function Talking()
	local name = Talker()
	if name then return name end
	if not talking then return end
	local now = GetTime()
	if now - talking.opened < STALE and (not talking.closed or now - talking.closed < GRACE) then
		return talking.name, talking.at
	end
end

-- Keeps the quests seen most recently
local function Trim(quests)
	local ids = {}
	for questID in pairs(quests) do
		ids[#ids + 1] = questID
	end
	if #ids <= LIMIT then return end
	table.sort(ids, function(a, b)
		local seenA, seenB = quests[a].seen or 0, quests[b].seen or 0
		if seenA ~= seenB then return seenA < seenB end
		return a < b
	end)
	for i = 1, #ids - LIMIT do
		quests[ids[i]] = nil
	end
end

-- A saved spot this character may use: whole, and seen by a character of the same faction
local function Usable(spot)
	if type(spot) ~= "table" or type(spot.mapID) ~= "number" or type(spot.x) ~= "number"
		or type(spot.y) ~= "number" then
		return
	end
	local mine = Faction()
	if type(spot.faction) == "string" and mine and spot.faction ~= mine then return end
	return spot
end

-- The saved list of spots for one step of a quest, newest first. A save of the first build held
-- one spot, not a list: it becomes a list of one. Anything else damaged becomes an empty list.
local function Saved(entry, which)
	local list = entry[which]
	if type(list) ~= "table" then
		list = {}
	elseif list.mapID ~= nil then
		list = { list }
	end
	entry[which] = list
	return list
end

-- The spots remembered for one step of a quest ("start" or "turnin") that this character may
-- use, newest first: the saved tables themselves, for ForgetPlace
local function PlaceSpots(questID, which)
	local found = {}
	local entry = ns.places and ns.places.quests[questID]
	if type(entry) == "table" then
		for _, spot in ipairs(Saved(entry, which)) do
			if Usable(spot) then found[#found + 1] = spot end
		end
	end
	return found
end

-- Drops one remembered spot, and the quest's entry once nothing is left of it
local function ForgetPlace(questID, which, spot)
	local entry = ns.places and ns.places.quests[questID]
	if type(entry) ~= "table" then return end
	local list = Saved(entry, which)
	for i = #list, 1, -1 do
		if list[i] == spot then table.remove(list, i) end
	end
	if #Saved(entry, "start") == 0 and #Saved(entry, "turnin") == 0 then
		ns.places.quests[questID] = nil
	end
	ns.placesVersion = ns.placesVersion + 1
end

-- Called when a quest is accepted ("start") or turned in ("turnin")
local function RememberPlace(questID, which)
	local places = ns.places
	if not places or type(questID) ~= "number" or Secret(questID) then return end

	local name, noted = Talking()
	if not name then
		Log("place not remembered: quest", questID, which, "- nobody is being talked to")
		return
	end
	local at = Here() or noted
	if not at then
		Log("place not remembered: quest", questID, which, "- the game gives no position here")
		return
	end

	local entry = places.quests[questID]
	if type(entry) ~= "table" then
		entry = {}
		places.quests[questID] = entry
	end
	-- the newest spot first; one this character saw nearby before is the same spot, seen again
	local list, faction = Saved(entry, which), Faction()
	for i = #list, 1, -1 do
		local old = list[i]
		if type(old) ~= "table" or type(old.x) ~= "number" or type(old.y) ~= "number" then
			table.remove(list, i) -- damaged
		elseif old.mapID == at.mapID and old.faction == faction
			and (old.x - at.x) ^ 2 + (old.y - at.y) ^ 2 < SAME * SAME then
			table.remove(list, i)
		end
	end
	table.insert(list, 1, { mapID = at.mapID, x = at.x, y = at.y, name = name, faction = faction })
	local mine = 0
	for i = #list, 1, -1 do -- the other faction's spots are not this character's to push out
		if list[i].faction == faction then mine = mine + 1 end
	end
	for i = #list, 1, -1 do
		if mine > KEEP and list[i].faction == faction then
			table.remove(list, i)
			mine = mine - 1
		end
	end
	entry.seen = time and time() or 0
	ns.placesVersion = ns.placesVersion + 1
	Trim(places.quests)
	Log("place remembered: quest", questID, which, "map", at.mapID, at.x, at.y, name)
end

-- Where to hand the quest in, as far as the player's own visits tell: a list of
-- { mapID, x, y, name, from, older }, newest first, empty with nothing remembered. from is
-- "turnin" for where it was turned in before, "start" for where it was picked up, which is only
-- a guess at the turn-in. older is set on all but the newest: an NPC that walks is met in
-- several places.
local function RememberedTurnIn(questID)
	local spots, from = PlaceSpots(questID, "turnin"), "turnin"
	if #spots == 0 then
		spots, from = PlaceSpots(questID, "start"), "start"
	end
	local places = {}
	for i, spot in ipairs(spots) do
		places[i] = { mapID = spot.mapID, x = spot.x, y = spot.y, name = Readable(spot.name), from = from,
			older = i > 1 }
	end
	return places
end

-- The account-wide save, made whole: an old or damaged one must still load
local function LoadPlaces()
	WhyDoIHaveThisItemPlaces = type(WhyDoIHaveThisItemPlaces) == "table" and WhyDoIHaveThisItemPlaces or {}
	local saved = WhyDoIHaveThisItemPlaces
	if type(saved.quests) ~= "table" then
		saved.quests = {}
	end
	for questID, entry in pairs(saved.quests) do
		if type(questID) ~= "number" or type(entry) ~= "table" then
			saved.quests[questID] = nil
		end
	end
	ns.places = saved
end


-- Shared with the other files
ns.PLACE_WORDS = PLACE_WORDS
ns.NoteTalking = NoteTalking
ns.NoteStoppedTalking = NoteStoppedTalking
ns.RememberPlace = Safe("places", RememberPlace) -- its caller has more to do, whatever happens here
ns.RememberedTurnIn = RememberedTurnIn
ns.PlaceSpots = PlaceSpots
ns.ForgetPlace = ForgetPlace
ns.LoadPlaces = LoadPlaces
