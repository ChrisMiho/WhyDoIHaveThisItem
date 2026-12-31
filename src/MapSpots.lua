--[[
	Where the map pins go, as plain data: a pin for every unfinished objective of
	a quest in the log, or for its turn-in once it is ready, and a pin for a quest
	item held that is for a repeatable hand-in or a quest not picked up yet, with
	nearby spawns thinned and pins on one spot merged. No drawing here.
--]]

local _, ns = ...
if ns.disabled then return end -- unsupported client, see Util.lua

local GetQuestieDB, Secret = ns.GetQuestieDB, ns.Secret
local ObjectiveSpots, PlaceSpot = ns.ObjectiveSpots, ns.PlaceSpot
local TurnInSpots, StartSpots = ns.TurnInSpots, ns.StartSpots
local QuestIsReady, QuestieQuery, QuestLabel = ns.QuestIsReady, ns.QuestieQuery, ns.QuestLabel
local Classify, IsMarkable, KnownEntry, Lookup = ns.Classify, ns.IsMarkable, ns.KnownEntry, ns.Lookup
local CountBags, IsCompleted, ItemName = ns.CountBags, ns.IsCompleted, ns.ItemName
local BankSpots = ns.BankSpots
local PLACE_WORDS, RememberedTurnIn = ns.PLACE_WORDS, ns.RememberedTurnIn
local ForgetPlace, Log, PlaceSpots = ns.ForgetPlace, ns.Log, ns.PlaceSpots

local WARNING = "|cffff9933" -- orange: the data is incomplete

local MERGE = 3          -- spots of one target closer than this, in map percent, make one pin
local SAME_SPOT = 1      -- pins closer than this merge into one
local PER_OBJECTIVE = 12 -- the most pins one objective adds
local MAX_PINS = 400
local AGREE = 5          -- a remembered spot this close to the database's one spot is the same place

local cache = {} -- questID -> { signature, pins }: a quest's own pins, before merging
local giverCache = { turnin = {}, start = {} } -- questID -> places, for the item pins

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

-- What a quest's pins rest on: whether it is turned in next (and the spots remembered then, which
-- may stand in for the database's), and which objectives are finished
local function Signature(turnIn, objectives)
	if turnIn then return "turnin" .. ns.placesVersion end
	local parts = {}
	for i, objective in ipairs(objectives or {}) do
		local kind, finished
		if type(objective) == "table" then kind, finished = objective.type, objective.finished end
		parts[i] = (Secret(kind) and "?" or tostring(kind)) .. (not Secret(finished) and finished == true and "+" or "-")
	end
	return table.concat(parts, ",")
end

-- Where a quest is handed in ("turnin") or picked up ("start"), thinned
local function GiverPlaces(questID, which)
	local places = giverCache[which][questID]
	if places then return places end

	places = {}
	Thin(places, (which == "turnin" and TurnInSpots or StartSpots)(questID), which)
	if GetQuestieDB() and ns.ZonesReady() then
		giverCache[which][questID] = places
	end
	return places
end

local disagreed = {} -- "questID which" -> true: said in the log once a session

-- Keeps the memory honest once the database knows a step of a quest ("start" or "turnin"; places
-- is where the database puts it, thinned). The database is the one source then: a remembered spot
-- is dropped when it agrees with the database's one spot, and whenever the database has several
-- (a path or several spawns: one point where the player met a walker is the weaker data). Against
-- a single spot of the database that is far off or on another map, the remembered one is kept,
-- since the database is sometimes wrong for Forever's own quests, and the log says so.
local function TidyPlaces(questID, which, places)
	if #places == 0 then return end
	for _, spot in ipairs(PlaceSpots(questID, which)) do
		local nearest
		for _, place in ipairs(places) do
			if place.mapID == spot.mapID then
				local dx, dy = place.x - spot.x, place.y - spot.y
				local distance = math.sqrt(dx * dx + dy * dy)
				if not nearest or distance < nearest then nearest = distance end
			end
		end
		local far = nearest and ("%.1f map percent from the nearest"):format(nearest) or "on another map"
		if #places > 1 then
			ForgetPlace(questID, which, spot)
			Log("place dropped: quest", questID, which, "- the database has", #places, "spots, ours was", far)
		elseif nearest and nearest < AGREE then
			ForgetPlace(questID, which, spot)
			Log("place dropped: quest", questID, which, "- the database knows the same spot now")
		elseif not disagreed[questID .. which] then
			disagreed[questID .. which] = true
			Log("place disagrees with the database: quest", questID, which, "- ours is", far,
				"- map", spot.mapID, spot.x, spot.y, "- kept, the database's is drawn")
		end
	end
end

local function QuestPins(questID, turnIn, objectives)
	local signature = Signature(turnIn, objectives)
	local known = cache[questID]
	if known and known.signature == signature then return known.pins end

	local pins = {}
	if turnIn then
		Thin(pins, TurnInSpots(questID), "turnin")
		-- the database knows no spot (only once it is there to ask): where the player turned the
		-- quest in before, else where they picked it up
		if #pins == 0 and GetQuestieDB() and ns.ZonesReady() then
			for _, place in ipairs(RememberedTurnIn(questID)) do
				place.kind = "turnin"
				pins[#pins + 1] = place
			end
		end
	else
		for _, entry in ipairs(ObjectiveSpots(questID)) do
			Thin(pins, entry.spots, "objective", entry.index, entry.text)
		end
	end
	-- an empty answer is only worth keeping once the database and its zone tables are there
	if GetQuestieDB() and ns.ZonesReady() then
		cache[questID] = { signature = signature, pins = pins }
		TidyPlaces(questID, "turnin", GiverPlaces(questID, "turnin"))
		TidyPlaces(questID, "start", GiverPlaces(questID, "start"))
	end
	return pins
end

local function Readable(value)
	if type(value) == "string" and not Secret(value) and value ~= "" then return value end
end

-- The tooltip's words for one of a quest's pins: the objective as the game has it now (it
-- carries the progress) or "Turn in", then the target's name. A remembered spot says where it
-- comes from, and a pick-up spot warns that the turn-in itself is not known.
local function Words(pin, objectives)
	local words = {}
	if pin.from == "start" then
		words[1] = PLACE_WORDS.start
		words[#words + 1] = pin.name
		words[#words + 1] = WARNING .. PLACE_WORDS.warning .. "|r"
		return table.concat(words, "\n")
	elseif pin.from == "turnin" then
		words[1] = "Turn in"
		words[#words + 1] = pin.name
		words[#words + 1] = pin.older and PLACE_WORDS.before or PLACE_WORDS.turnin
		return table.concat(words, "\n")
	elseif pin.kind == "turnin" then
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

-- The pin already on this spot, or a new one while there is room for it
local function PinAt(pins, place, kind)
	for _, pin in ipairs(pins) do
		if Near(pin, place, SAME_SPOT) then return pin end
	end
	if #pins < MAX_PINS then
		local pin = { mapID = place.mapID, x = place.x, y = place.y, kind = kind, ready = false, numbers = {}, lines = {} }
		pins[#pins + 1] = pin
		return pin, true
	end
end

-- The path the NPC on this spot walks, kept once on the pin: pin.walks, for the drawing
local function AddWalk(pin, walk)
	if not walk then return end
	pin.walks = pin.walks or {}
	for _, known in ipairs(pin.walks) do
		if known.id == walk.id then return end
	end
	pin.walks[#pin.walks + 1] = walk
end

-- Whether an entry of preQuestGroup is met: that quest finished, or the other branch it closes
-- with. A negative entry is the quest itself, with no other branch.
local function GroupEntryDone(QuestieDB, entry)
	if entry < 0 then return IsCompleted(-entry) end
	if IsCompleted(entry) then return true end
	local exclusive = QuestieQuery(QuestieDB, entry, "exclusiveTo")
	for _, otherID in ipairs(type(exclusive) == "table" and exclusive or {}) do
		if IsCompleted(otherID) then return true end
	end
	return false
end

-- What a quest still asks for before it can be started, one line each, or nil when the
-- database names nothing the character lacks
local function Needs(questID)
	local QuestieDB = GetQuestieDB()
	if not QuestieDB then return end
	local needs = {}

	local level = QuestieQuery(QuestieDB, questID, "requiredLevel")
	local mine = UnitLevel and UnitLevel("player")
	if type(level) == "number" and not Secret(mine) and type(mine) == "number" and level > mine then
		needs[#needs + 1] = "Needs level " .. level
	end

	-- any one of these earlier quests will do
	local earlier = QuestieQuery(QuestieDB, questID, "preQuestSingle")
	if type(earlier) == "table" and earlier[1] then
		local done = false
		for _, earlierID in ipairs(earlier) do
			done = done or IsCompleted(earlierID)
		end
		if not done then needs[#needs + 1] = "After: " .. QuestLabel(earlier[1]) end
	end

	-- every one of this group is needed
	local group = QuestieQuery(QuestieDB, questID, "preQuestGroup")
	for _, entry in ipairs(type(group) == "table" and group or {}) do
		if type(entry) == "number" and not GroupEntryDone(QuestieDB, entry) then
			needs[#needs + 1] = "After: " .. QuestLabel(math.abs(entry))
			break
		end
	end

	if #needs > 0 then return table.concat(needs, "\n") end
end

-- The quests a held item's pins are for, and the pins' kind: "again" for a repeatable hand-in,
-- "future" for a quest not picked up. Nil for any other item, or with no quest ID to go by.
local function ItemQuests(itemID)
	local class = Classify(itemID) -- "wait" while the database is indexing: no pin this time
	if class.kind ~= "again" and class.kind ~= "future" then return end

	local quests = class.quests
	if not quests and class.kind == "again" then -- a line of the hand-picked list may name them
		local known = KnownEntry(itemID)
		quests = known and known.quests
	end
	return quests, class.kind, class.starts
end

-- "2 in bags, 3 in bank", leaving out the place with none
local function Counts(inBags, inBank)
	local parts = {}
	if inBags > 0 then parts[#parts + 1] = inBags .. " in bags" end
	if inBank > 0 then parts[#parts + 1] = inBank .. " in bank" end
	return table.concat(parts, ", ")
end

local function Name(itemID)
	return Readable(ItemName(itemID)) or ("Item " .. itemID)
end

-- A quest in the log with an item in the bank: its pins say so, one line per item under the
-- quest's own. Added to the finished pins, never to the remembered ones: the bank changes while
-- the objectives do not. The bank is only walked while some quest has something there.
local function AddBankLines(pins)
	local spots = BankSpots()
	if not next(spots) then return end

	local items = {}
	for itemID in pairs(ns.db.bank) do
		items[#items + 1] = itemID
	end
	table.sort(items)
	local lines = {} -- spot number -> "\nName: 6 in bank" for each of its items
	for _, itemID in ipairs(items) do
		for _, n in ipairs(Lookup(itemID) or {}) do
			lines[n] = (lines[n] or "") .. "\n" .. Name(itemID) .. ": " .. ns.db.bank[itemID] .. " in bank"
		end
	end

	for _, pin in ipairs(pins) do
		-- so far the lines are the quests' only, in step with the numbers
		for i, n in ipairs(pin.numbers) do
			if spots[n] then
				pin.bank = true -- one quest is enough: for a quest in the log the badge is a warning
				pin.lines[i] = pin.lines[i] .. (lines[n] or "")
			end
		end
	end
end

-- Adds one held item's pins to the log's. A numbered pin keeps its look and bank flag and gains
-- the item's lines. An item pin is faded, or has the bank flag, only when that goes for all it
-- lists, and shows a quest that can be started before one that cannot, then yellow before blue.
local function AddItemPins(pins, itemID, inBags, inBank)
	local quests, kind, starts = ItemQuests(itemID)
	local heading
	local lineOf = {} -- pin -> where this item's entry is in its lines

	for _, questID in ipairs(quests or {}) do
		-- an item that starts its quest is taken to where that quest is handed in
		local which = (kind == "again" or questID == starts) and "turnin" or "start"
		local places = GiverPlaces(questID, which)
		local needs, words
		if #places > 0 then
			needs = kind == "future" and Needs(questID) or nil
			words = QuestLabel(questID) .. (needs and ("\n" .. needs) or "")
			heading = heading or Name(itemID) .. "\n" .. Counts(inBags, inBank)
		end

		for _, place in ipairs(places) do
			local pin, new = PinAt(pins, place, kind)
			if pin then
				AddWalk(pin, place.walk)
				local faded = needs ~= nil
				if new then
					pin.faded, pin.bank = faded, inBags == 0
				elseif #pin.numbers == 0 then
					if (pin.faded and not faded) or (pin.faded == faded and kind == "future") then
						pin.kind, pin.faded = kind, faded
					end
					pin.bank = pin.bank and inBags == 0
				end

				local at = lineOf[pin]
				if not at then
					at = #pin.lines + 1
					lineOf[pin], pin.lines[at] = at, heading .. "\n" .. words
				elseif not pin.lines[at]:find(words, 1, true) then
					pin.lines[at] = pin.lines[at] .. "\n" .. words
				end
			end
		end
	end
end

-- Every markable item held, in bags or bank, that no quest in the log claims, in ID order
local function AddHeldItems(pins)
	local bags, bank = CountBags(), ns.db.bank
	local items = {}
	for itemID in pairs(bags) do
		items[#items + 1] = itemID
	end
	for itemID in pairs(bank) do
		if not bags[itemID] then items[#items + 1] = itemID end
	end
	table.sort(items)

	for _, itemID in ipairs(items) do
		if IsMarkable(itemID) and not Lookup(itemID) then
			AddItemPins(pins, itemID, bags[itemID] or 0, bank[itemID] or 0)
		end
	end
end

-- All the pins. filter is the settings (ns.db.opts): mapItems, mapObjectives and mapTurnIns false each
-- leave that kind of pin out, nil keeps it. A boolean is the older form: whether to add the items.
-- The second value is how many quests got no pin because the quest log cannot be trusted yet.
local function MapSpots(filter)
	if type(filter) ~= "table" then filter = { mapItems = filter } end
	local wanted = { objective = filter.mapObjectives ~= false, turnin = filter.mapTurnIns ~= false }
	local numbers = {}
	for n in pairs(ns.db.slots) do
		numbers[#numbers + 1] = n
	end
	table.sort(numbers)

	local pins, waitingQuests = {}, 0
	for _, n in ipairs(numbers) do
		local slot = ns.db.slots[n]
		local objectives = GameObjectives(slot.id)
		local ready = QuestIsReady(slot.id)
		-- "lists no objectives" also is what a quest whose data has not loaded looks like, so it only
		-- counts once the quest log can be trusted; until then such a quest gets no pin at all
		local empty = objectives ~= nil and #objectives == 0
		local waiting = empty and not ready and not ns.settled
		ready = ready or (empty and ns.settled)
		if waiting then waitingQuests = waitingQuests + 1 end
		local header = "#" .. n .. " " .. (Readable(slot.title) or ("Quest " .. slot.id))

		for _, own in ipairs(waiting and {} or QuestPins(slot.id, ready, objectives)) do
			local pin = wanted[own.kind] and PinAt(pins, own, own.kind)
			if pin then
				AddWalk(pin, own.walk)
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
	AddBankLines(pins)
	-- after the log's pins, so a numbered pin wins a shared spot
	if filter.mapItems ~= false then AddHeldItems(pins) end
	return pins, waitingQuests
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
