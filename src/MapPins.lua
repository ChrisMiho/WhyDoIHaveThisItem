--[[
	Map pins: each quest's next step on the world map and the minimap, through
	the HereBeDragons pin library in libs. For now these are plain test pins,
	placed by /why map test to check that pins land in the right spot.
--]]

local _, ns = ...
if ns.disabled then return end -- unsupported client, see Util.lua

local Log, NextStep = ns.Log, ns.NextStep

local REF = "WhyDoIHaveThisItem" -- the library files this addon's pins under this name
local SIZE = 20
local TEXTURE = "Interface\\COMMON\\Indicator-Yellow" -- a stock dot, centred in the pin's frame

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
		local texture = frame:CreateTexture(nil, "OVERLAY")
		texture:SetAllPoints()
		texture:SetTexture(TEXTURE)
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
	for _, slot in pairs(ns.db.slots) do
		local place = NextStep(slot.id)
		if place then
			placed = placed + 1
			local x, y = place.x / 100, place.y / 100 -- the database counts 0 to 100, the library 0 to 1
			pins:AddWorldMapIconMap(REF, PinFrame(worldFrames, placed), place.mapID, x, y)
			-- shown anywhere in the zone, not held at the minimap's edge while out of range
			pins:AddMinimapIconMap(REF, PinFrame(miniFrames, placed), place.mapID, x, y, true, false)
			Log("test pin for quest", slot.id, place.mapID, place.x, place.y)
		end
	end
	return placed
end


-- Shared with the other files
ns.MapLibs = MapLibs
ns.TestMapPins = TestMapPins
