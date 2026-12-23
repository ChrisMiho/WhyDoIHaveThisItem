--[[
	Map pins: each quest's next step on the world map and the minimap, through
	the HereBeDragons pin library in libs. For now these are plain test pins,
	placed by /why map test to check that pins land in the right spot.
--]]

local _, ns = ...
if ns.disabled then return end -- unsupported client, see Util.lua

local Log, NextStep, PREFIX = ns.Log, ns.NextStep, ns.PREFIX

local REF = "WhyDoIHaveThisItem" -- the library files this addon's pins under this name
local SIZE = 26 -- test pins are loud on purpose: a magenta square with the quest's number

local looked, HBD, HBDPins
local worldFrames, miniFrames = {}, {} -- the pin frames made so far, used again on the next placing


-- The two pin libraries, or nil when either is missing. Looked up once.
local function MapLibs()
	if not looked then
		looked = true
		if LibStub then
			HBD = LibStub("HereBeDragons-2.0", true)
			HBDPins = LibStub("HereBeDragons-Pins-2.0", true)
		end
		if not (HBD and HBDPins) then Log("map pin libraries are missing") end
	end
	if HBD and HBDPins then return HBD, HBDPins end
end

-- A frame shows in one place only, so the world map and the minimap each need their own
local function PinFrame(frames, n)
	local frame = frames[n]
	if not frame then
		frame = CreateFrame("Frame")
		frame:SetSize(SIZE, SIZE)
		local edge = frame:CreateTexture(nil, "BACKGROUND")
		edge:SetAllPoints()
		edge:SetColorTexture(0, 0, 0, 1)
		local fill = frame:CreateTexture(nil, "BORDER")
		fill:SetPoint("TOPLEFT", 2, -2)
		fill:SetPoint("BOTTOMRIGHT", -2, 2)
		fill:SetColorTexture(1, 0, 0.9, 1)
		frame.label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal") -- our own frame
		frame.label:SetPoint("CENTER")
		frame.label:SetTextColor(1, 1, 1, 1)
		frames[n] = frame
	end
	return frame
end

-- One plain pin on the next step of every numbered quest that has a known one, in place of any
-- pins placed before. Returns how many quests got one.
local function TestMapPins()
	local _, pins = MapLibs()
	if not pins then return 0 end
	pins:RemoveAllWorldMapIcons(REF)
	pins:RemoveAllMinimapIcons(REF)

	local placed = 0
	local zones, order = {}, {} -- zone name -> { "#7", ... }, to say where to look
	for number, slot in pairs(ns.db.slots) do
		local place = NextStep(slot.id)
		if place then
			placed = placed + 1
			local x, y = place.x / 100, place.y / 100 -- the database counts 0 to 100, the library 0 to 1
			local world, mini = PinFrame(worldFrames, placed), PinFrame(miniFrames, placed)
			world.label:SetText(number)
			mini.label:SetText(number)
			local shown = pins:AddWorldMapIconMap(REF, world, place.mapID, x, y)
			-- shown anywhere in the zone, not held at the minimap's edge while out of range
			pins:AddMinimapIconMap(REF, mini, place.mapID, x, y, true, false)
			local zone = place.zone or ("map " .. tostring(place.mapID))
			if not zones[zone] then
				zones[zone] = {}
				order[#order + 1] = zone
			end
			-- the library refuses a pin when it has no position data for the map
			table.insert(zones[zone], "#" .. tostring(number) .. (shown == false and " (refused)" or ""))
			Log("test pin for quest", slot.id, place.mapID, place.x, place.y, shown == false and "refused" or "")
		end
	end
	table.sort(order)
	for _, zone in ipairs(order) do
		print(PREFIX .. zone .. ": " .. table.concat(zones[zone], ", "))
	end
	return placed
end


-- Shared with the other files
ns.MapLibs = MapLibs
ns.TestMapPins = TestMapPins
