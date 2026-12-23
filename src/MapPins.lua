--[[
	Map pins: draws the pins of MapSpots.lua on the world map and the minimap,
	through the HereBeDragons pin library in libs. The art is a few white shapes
	in media (scripts/make_pins.py), tinted here; the number or mark is text.
--]]

local _, ns = ...
if ns.disabled then return end -- unsupported client, see Util.lua

local Log, Safe, Throttle, Themes = ns.Log, ns.Safe, ns.Throttle, ns.Themes
local GetQuestieDB, MapSpots, PinLabel = ns.GetQuestieDB, ns.MapSpots, ns.PinLabel
local BANK_TEXTURE = ns.BANK_TEXTURE

local REF = "WhyDoIHaveThisItem" -- the library files this addon's pins under this name
local WORLD_SIZE, MINI_SIZE = 24, 18 -- a pin's height, and its width with a label of up to two characters
local WIDE = 1.5                     -- times as wide for a longer label ("3/7", "12/34")
local LONG_TEXT = 0.42               -- the longer label's font size, as a share of the height
local ART = "Interface\\AddOns\\WhyDoIHaveThisItem\\media\\"

-- The art is 64 across: a square body whose middle is 8 above the art's, with a point that ends
-- 28 below it. A pin on a map is lifted by those 28, so that the point is on the spot.
local ART_SIZE, BODY_UP, TIP_DOWN, BADGE_OUT, BADGE_UP = 64, 8, 28, 27, 28
-- The round badge is a disc 40 across in the art, on a texture 0.75 of the pin's height. The bank
-- badge takes the same room, so it covers no more of the label than that one.
local BADGE_SIZE, BANK_SIZE = 0.75, 0.75 * 40 / ART_SIZE

-- The marks' colors keep their meaning in every theme, so they are not theme slots
local YELLOW, BLUE, BLUE_ON_DARK, GOLD = "ffd100", "4da6ff", "7cc4ff", "ffd100"
local CREAM, INK = "fff4d6", "1a1208" -- the dark pin's number; the writing on a mark color

local missingLogged
local drawnFrom            -- the signature of the pins on the maps, nil while there are none
local refused = 0          -- pins the library would not take at the last drawing
local loggedCounts         -- the numbers last written to the log
local loggedReason = {}    -- reason -> true: that the pins are not available is logged once
local worldFrames, miniFrames = {}, {} -- the pin frames made so far, used again on the next drawing
local worldUsed, miniUsed = 0, 0       -- how many of them are on a map now
local samples = {}                     -- pins shown outside the maps, repainted with the rest


-- The two pin libraries, or nil when either is missing
local function MapLibs()
	local HBD = LibStub and LibStub("HereBeDragons-2.0", true)
	local pins = LibStub and LibStub("HereBeDragons-Pins-2.0", true)
	if HBD and pins then return HBD, pins end
	if not missingLogged then
		missingLogged = true
		Log("map pin libraries are missing")
	end
end

local function MapPinsAvailable()
	if not MapLibs() then return false, "library" end
	-- without the database's zone tables no spot can be placed on a map
	if not (GetQuestieDB() and ns.ZonesReady()) then return false, "database" end
	return true
end

-- "light" or "dark": the setting, or by the theme when it is left on "Match theme"
local function PinStyle()
	local style = ns.db and ns.db.opts and ns.db.opts.mapStyle
	if style == "light" or style == "dark" then return style end
	return Themes.Current().id == "parchment" and "light" or "dark"
end


--[[ One pin frame ]]--

local function Tint(texture, hex)
	texture:SetVertexColor(Themes.ToRGB(hex))
end

local function SetColor(fontString, hex)
	local r, g, b = Themes.ToRGB(hex)
	fontString:SetTextColor(r, g, b, 1)
end

-- Only light writing is outlined: black around dark ink fills the letters in
local function SetFontSize(fontString, size, outlined)
	fontString:SetFont(STANDARD_TEXT_FONT, size, outlined and "OUTLINE" or "")
	fontString:SetShadowOffset(0, 0)
end

local function Text(frame, size, x, y)
	local text = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	SetFontSize(text, size)
	text:SetPoint("CENTER", frame, "CENTER", x, y)
	return text
end

local function Art(frame, file, layer, sublevel, x, y)
	local texture = frame:CreateTexture(nil, layer, nil, sublevel)
	texture:SetTexture(ART .. file)
	texture:SetPoint("CENTER", frame, "CENTER", x, y)
	return texture
end

-- The frame and the art stretched over it; the badges keep their shape, on the top corners:
-- the gold "?" on the right, the bank on the left
local function SetWidth(frame, width)
	local size = frame.size
	frame:SetSize(width, size)
	frame.body:SetSize(width, size)
	frame.edge:SetSize(width, size)
	local x, y = BADGE_OUT * width / ART_SIZE, frame.lift + BADGE_UP * size / ART_SIZE
	frame.badge:SetPoint("CENTER", frame, "CENTER", x, y)
	frame.badgeText:SetPoint("CENTER", frame, "CENTER", x, y)
	frame.bank:SetPoint("CENTER", frame, "CENTER", -x, y)
end

-- lift raises the art above the frame's middle, which is what a map puts on the spot
local function NewFrame(parent, size, lift)
	local frame = CreateFrame("Frame", nil, parent)
	-- our own frame, so its parts may live on it
	frame.size, frame.lift = size, lift
	frame.body = Art(frame, "pin-body", "ARTWORK", 0, 0, lift)
	frame.edge = Art(frame, "pin-edge", "ARTWORK", 1, 0, lift)
	frame.badge = Art(frame, "pin-badge", "OVERLAY", 0, 0, 0) -- placed by SetWidth
	frame.badge:SetSize(size * BADGE_SIZE, size * BADGE_SIZE)
	frame.bank = frame:CreateTexture(nil, "OVERLAY", nil, 0) -- the game's own art, not tinted
	frame.bank:SetTexture(BANK_TEXTURE)
	frame.bank:SetSize(size * BANK_SIZE, size * BANK_SIZE)
	frame.label = Text(frame, size / 2, 0, lift + BODY_UP * size / ART_SIZE)
	frame.badgeText = Text(frame, size * 0.35, 0, 0)
	frame.badgeText:SetText("?")
	SetWidth(frame, size)
	return frame
end

-- Colors and outline only, for the pin the frame already carries
local function Paint(frame)
	local pin = frame.pin
	local dark = PinStyle() == "dark"
	local marked = #(pin.numbers or {}) == 0 -- a "!" pin for a held item, not a numbered one
	local mark = pin.kind == "again" and BLUE or YELLOW
	local face, edge, ink
	if dark then
		face, edge = Themes.Hex("PIN_DARK_BODY"), Themes.Hex("PIN_DARK_EDGE")
		ink = not marked and CREAM or (mark == BLUE and BLUE_ON_DARK or mark)
	else
		face, edge = marked and mark or Themes.Hex("PIN_LIGHT_FACE"), Themes.Hex("PIN_LIGHT_EDGE")
		ink = marked and INK or edge
	end
	Tint(frame.body, face)
	Tint(frame.edge, edge)
	SetFontSize(frame.label, frame.fontSize, dark) -- every ink on a dark pin is light
	SetColor(frame.label, ink)
	Tint(frame.badge, GOLD)
	SetColor(frame.badgeText, INK)
end

-- Everything the pin says: its label, badges and strength, then the colors
local function Fill(frame, pin)
	frame.pin = pin
	local label = PinLabel(pin)
	local size = frame.size
	-- three characters and more get a wider pin and smaller writing
	local long = #label > 2
	SetWidth(frame, long and size * WIDE or size)
	frame.fontSize = long and math.floor(size * LONG_TEXT + 0.5) or size / 2
	frame.label:SetText(label)
	frame.badge:SetShown(pin.ready or false)
	frame.badgeText:SetShown(pin.ready or false)
	frame.bank:SetShown(pin.bank or false)
	frame:SetAlpha(pin.faded and 0.5 or 1)
	Paint(frame)
end


--[[ Hover ]]--

local TITLE_R, TITLE_G, TITLE_B = 1, 0.82, 0 -- the game's gold

-- A quest's title line and what is under it
local function SplitTitle(entry)
	return entry:match("^([^\n]*)\n?(.*)$")
end

local ShowTip = Safe("map pin tooltip", function(frame)
	local pin = frame.pin
	GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
	for i, entry in ipairs(pin.lines) do
		if i == 1 then
			local first, rest = SplitTitle(entry)
			-- a numbered pin's first line starts with its number already
			if not first:find("^#") then first = PinLabel(pin) .. "  " .. first end
			GameTooltip:SetText(first, TITLE_R, TITLE_G, TITLE_B)
			entry = rest
		elseif entry:find("^#%d") then -- another quest on the same spot
			local title, rest = SplitTitle(entry)
			GameTooltip:AddLine(title, TITLE_R, TITLE_G, TITLE_B)
			entry = rest
		end
		if entry ~= "" then GameTooltip:AddLine(entry, 1, 1, 1) end
	end
	GameTooltip:Show()
end)

local HideTip = Safe("map pin tooltip", function()
	GameTooltip:Hide()
end)

-- a redraw can take the pin away from under the mouse
local DropTip = Safe("map pin tooltip", function(frame)
	if GameTooltip.IsOwned and GameTooltip:IsOwned(frame) then GameTooltip:Hide() end
end)

-- A frame shows in one place only, so the world map and the minimap each need their own
local function PooledFrame(frames, n, size)
	local frame = frames[n]
	if not frame then
		local lift = TIP_DOWN * size / ART_SIZE
		frame = NewFrame(nil, size, lift)
		-- the mouse area follows the lifted art; clicks go through to the map
		frame:SetHitRectInsets(0, 0, -lift, lift)
		if frame.EnableMouse then frame:EnableMouse(true) end -- for the hover
		frame:SetScript("OnEnter", ShowTip)
		frame:SetScript("OnLeave", HideTip)
		frame:SetScript("OnHide", DropTip)
		if frame.SetMouseClickEnabled then frame:SetMouseClickEnabled(false) end
		frames[n] = frame
	end
	return frame
end


--[[ Drawing ]]--

-- A pin frame painted like the ones on the maps, on no map
local function SamplePin(parent, pin, size)
	local frame = NewFrame(parent, size, 0)
	samples[#samples + 1] = frame
	Fill(frame, pin)
	return frame
end

-- The key to the markers, a sample and what it means: the what's-new popup and the guide page draw it
local MAP_KEY = {
	{ pin = { kind = "objective", numbers = { 7 }, lines = {} }, text = "Where a quest needs you next" },
	{ pin = { kind = "turnin", numbers = { 35 }, ready = true, lines = {} }, text = "Ready to turn in" },
	{ pin = { kind = "objective", numbers = { 24 }, bank = true, lines = {} },
		text = "One of its items is in your bank" },
	{ pin = { kind = "future", numbers = {}, lines = {} }, text = "Starts a quest, for an item you hold" },
	{ pin = { kind = "again", numbers = {}, lines = {} }, text = "Repeatable hand-in, for an item you hold" },
}

-- Everything a drawing rests on. The pin style is not part of it: RepaintPins sees to that.
local function Signature(pins, opts)
	local parts = { tostring(opts.mapWorld), tostring(opts.mapMinimap) }
	for _, pin in ipairs(pins) do
		parts[#parts + 1] = table.concat({ pin.mapID, pin.x, pin.y, pin.kind, tostring(pin.ready),
			tostring(pin.bank), tostring(pin.faded), table.concat(pin.numbers, ","),
			table.concat(pin.lines, "\2") }, "\1")
	end
	return table.concat(parts, "\3")
end

local function Clear(library)
	library:RemoveAllWorldMapIcons(REF)
	library:RemoveAllMinimapIcons(REF)
	worldUsed, miniUsed, refused = 0, 0, 0
	drawnFrom = nil
end

local function Place(library, pins, opts)
	for _, pin in ipairs(pins) do
		local x, y = pin.x / 100, pin.y / 100 -- the database counts 0 to 100, the library 0 to 1
		-- the library refuses a pin on a map it has no position data for: the frame is used again
		if opts.mapWorld then
			local frame = PooledFrame(worldFrames, worldUsed + 1, WORLD_SIZE)
			Fill(frame, pin)
			if library:AddWorldMapIconMap(REF, frame, pin.mapID, x, y) == false then
				frame:Hide()
				refused = refused + 1
			else
				worldUsed = worldUsed + 1
			end
		end
		if opts.mapMinimap then
			local frame = PooledFrame(miniFrames, miniUsed + 1, MINI_SIZE)
			Fill(frame, pin)
			-- not on the parent zone's map, and not held at the minimap's edge while out of range
			if library:AddMinimapIconMap(REF, frame, pin.mapID, x, y, false, false) == false then
				frame:Hide()
				refused = refused + 1
			else
				miniUsed = miniUsed + 1
			end
		end
	end
end

local function Draw()
	local _, library = MapLibs()
	local opts = ns.db and ns.db.opts
	local available, reason = false
	if opts and (opts.mapWorld or opts.mapMinimap) then
		available, reason = MapPinsAvailable()
		if reason and not loggedReason[reason] then
			loggedReason[reason] = true
			Log("map pins: not available (" .. reason .. ")")
		end
	end
	if not library then return end
	if not available then
		Clear(library)
		loggedCounts = nil
		return
	end

	local started = debugprofilestop and debugprofilestop()
	local pins, waiting = MapSpots(opts.mapItems ~= false)
	-- the pins already on the maps stay while nothing about them changed
	local signature = Signature(pins, opts)
	if signature ~= drawnFrom then
		Clear(library)
		Place(library, pins, opts)
		drawnFrom = signature
	end

	-- one line in /why dump when the numbers change, not on every drawing
	local counts = ("%d on the world map, %d on the minimap, %d refused, %d quests waiting")
		:format(worldUsed, miniUsed, refused, waiting)
	if counts ~= loggedCounts then
		loggedCounts = counts
		Log("map pins: " .. counts .. (started and (", %.1f ms"):format(debugprofilestop() - started) or ""))
	end
end

local RefreshMapPins = Throttle(0.3, "map pins", Draw)

-- colors the pins where they are: after a change of theme or of pin style
local function RepaintPins()
	for i = 1, worldUsed do Paint(worldFrames[i]) end
	for i = 1, miniUsed do Paint(miniFrames[i]) end
	for _, frame in ipairs(samples) do Paint(frame) end
end

Themes.Register(RepaintPins)

-- Every redraw of the checklist and the Pinned quests panel redraws the pins too
local RefreshLists = ns.RefreshList
ns.RefreshList = function(...)
	RefreshLists(...)
	RefreshMapPins()
end


-- Shared with the other files
ns.MapLibs = MapLibs
ns.MapPinsAvailable = MapPinsAvailable
ns.PinStyle = PinStyle
ns.RefreshMapPins = RefreshMapPins
ns.RepaintPins = RepaintPins
ns.SamplePin = SamplePin
ns.MAP_KEY = MAP_KEY
