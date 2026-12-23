--[[
	Where the map pins go, as plain data: a pin for every unfinished objective of
	a quest in the log, or for its turn-in once it is ready, with nearby spawns
	thinned and pins on one spot merged. No drawing here.
--]]

local _, ns = ...
if ns.disabled then return end -- unsupported client, see Util.lua

local GetQuestieDB, Secret = ns.GetQuestieDB, ns.Secret
local ObjectiveSpots, TurnInSpots, PlaceSpot = ns.ObjectiveSpots, ns.TurnInSpots, ns.PlaceSpot
local QuestIsReady = ns.QuestIsReady

local MERGE = 3          -- spots of one target closer than this, in map percent, make one pin
local SAME_SPOT = 1      -- pins closer than this merge into one
local PER_OBJECTIVE = 12 -- the most pins one objective adds
local MAX_PINS = 400

local cache = {} -- questID -> { signature, pins }: a quest's own pins, before merging

local function Near(a, b, distance)
	local dx, dy = a.x - b.x, a.y - b.y
	return a.mapID == b.mapID and dx * dx + dy * dy < distance * distance
end

-- Adds the places of one target list to pins: nearby spawns of one target become one, at the
-- first one's place, and of too many the ones kept are spread evenly through the list
local function Thin(pins, spots, kind, index, text)
	local kept = {}
	for _, spot in ipairs(spots) do
		local place = PlaceSpot(spot)
		if place then
			local merged = false
			for _, other in ipairs(kept) do
				if other.name == place.name and Near(other, place, MERGE) then
					merged = true
					break
				end
			end
			if not merged then kept[#kept + 1] = place end
		end
	end

	local count = math.min(#kept, PER_OBJECTIVE)
	for i = 1, count do
		-- from the first to the last, in even steps
		local place = kept[count == #kept and i or math.floor((i - 1) * (#kept - 1) / (count - 1) + 1.5)]
		place.kind, place.index, place.text = kind, index, text
		pins[#pins + 1] = place
	end
end

-- The game's objectives for the quest, or nil when it cannot be asked
local function GameObjectives(questID)
	if C_QuestLog and C_QuestLog.GetQuestObjectives then
		local ok, list = pcall(C_QuestLog.GetQuestObjectives, questID)
		if ok and type(list) == "table" and not Secret(list) then return list end
	end
end

-- What a quest's pins rest on: whether it is turned in next, and which objectives are finished
local function Signature(turnIn, objectives)
	if turnIn then return "turnin" end
	local parts = {}
	for i, objective in ipairs(objectives or {}) do
		local kind, finished
		if type(objective) == "table" then kind, finished = objective.type, objective.finished end
		parts[i] = (Secret(kind) and "?" or tostring(kind)) .. (not Secret(finished) and finished == true and "+" or "-")
	end
	return table.concat(parts, ",")
end

local function QuestPins(questID, turnIn, objectives)
	local signature = Signature(turnIn, objectives)
	local known = cache[questID]
	if known and known.signature == signature then return known.pins end

	local pins = {}
	if turnIn then
		Thin(pins, TurnInSpots(questID), "turnin")
	else
		for _, entry in ipairs(ObjectiveSpots(questID)) do
			Thin(pins, entry.spots, "objective", entry.index, entry.text)
		end
	end
	-- an empty answer is only worth keeping once the database and its zone tables are there
	if GetQuestieDB() and ns.ZonesReady() then
		cache[questID] = { signature = signature, pins = pins }
	end
	return pins
end

local function Readable(value)
	if type(value) == "string" and not Secret(value) and value ~= "" then return value end
end

-- The tooltip's words for one of a quest's pins: the objective as the game has it now (it
-- carries the progress) or "Turn in", then the target's name
local function Words(pin, objectives)
	local words = {}
	if pin.kind == "turnin" then
		words[1] = "Turn in"
	else
		local objective = pin.index and objectives and objectives[pin.index]
		if type(objective) == "table" then
			words[1] = Readable(objective.text)
		else
			words[1] = pin.text -- an entry from the database alone
		end
	end
	words[#words + 1] = pin.name
	return table.concat(words, "\n")
end

local function MapSpots()
	local numbers = {}
	for n in pairs(ns.db.slots) do
		numbers[#numbers + 1] = n
	end
	table.sort(numbers)

	local pins = {}
	for _, n in ipairs(numbers) do
		local slot = ns.db.slots[n]
		local objectives = GameObjectives(slot.id)
		local ready = QuestIsReady(slot.id)
		-- "lists no objectives" also is what a quest whose data has not loaded looks like, so it only
		-- counts once the quest log can be trusted; until then such a quest gets no pin at all
		local empty = objectives ~= nil and #objectives == 0
		local waiting = empty and not ready and not ns.settled
		ready = ready or (empty and ns.settled)
		local header = "#" .. n .. " " .. (Readable(slot.title) or ("Quest " .. slot.id))

		for _, own in ipairs(waiting and {} or QuestPins(slot.id, ready, objectives)) do
			local pin
			for _, other in ipairs(pins) do
				if Near(other, own, SAME_SPOT) then
					pin = other
					break
				end
			end
			if not pin and #pins < MAX_PINS then
				pin = { mapID = own.mapID, x = own.x, y = own.y, kind = own.kind, ready = false, numbers = {}, lines = {} }
				pins[#pins + 1] = pin
			end
			if pin then
				if own.kind == "turnin" then
					pin.kind, pin.ready = "turnin", true
				end
				local words = Words(own, objectives)
				-- quests come in number order, so this quest is either the pin's last or new to it
				local last = #pin.numbers
				if pin.numbers[last] ~= n then
					pin.numbers[last + 1] = n
					pin.lines[last + 1] = words == "" and header or (header .. "\n" .. words)
				elseif words ~= "" and not pin.lines[last]:find(words, 1, true) then
					pin.lines[last] = pin.lines[last] .. "\n" .. words
				end
			end
		end
	end
	return pins
end

-- What is written on a pin: "7", "3/7", "3+" for more than two quests, "!" with no number
local function PinLabel(pin)
	local numbers = pin.numbers or {}
	if #numbers == 0 then return "!" end
	if #numbers == 1 then return tostring(numbers[1]) end
	if #numbers == 2 then return numbers[1] .. "/" .. numbers[2] end
	return numbers[1] .. "+"
end


-- Shared with the other files
ns.MapSpots = MapSpots
ns.PinLabel = PinLabel
