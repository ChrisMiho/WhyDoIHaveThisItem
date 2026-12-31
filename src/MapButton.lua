--[[
	The button on the world map: a click turns the world map markers on or off, a right-click
	opens a menu of what the markers show. It changes nothing but settings, through SetOption, so
	the settings page and /why map always say the same.
--]]

local _, ns = ...
if ns.disabled then return end -- unsupported client, see Util.lua

local Safe = ns.Safe

local NAME = "Why Do I Have This Item?"
local ART = "Interface\\AddOns\\WhyDoIHaveThisItem\\media\\minimap.png"
-- Another addon's library for buttons on the world map (Questie has one): when it is loaded, our
-- button joins its column so the two never overlap. Its license does not let us bundle it.
local KROWI = "Krowi_WorldMapButtons-1.4"
-- Without it: where that library puts its first button in Forever, under the game's map pin button
local X, Y = 3, -32

-- The menu's tick boxes, in order. off: the option counts as off while unset.
local FILTERS = {
	{ key = "mapObjectives", text = "Quest objectives" },
	{ key = "mapTurnIns", text = "Turn-ins" },
	{ key = "mapItems", text = "Items you hold" },
	{ key = "mapPaths", text = "Walking paths" },
	{ key = "mapMinimap", text = "Minimap markers", off = true },
}

local button, icon, krowi

local function IsOn(row)
	local value = ns.db.opts[row.key]
	if row.off then return value == true end
	return value ~= false
end

local function ShowTip(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:AddLine(NAME)
	GameTooltip:AddLine(ns.db.opts.mapWorld and "Click: hide the map markers" or "Click: show the map markers",
		1, 1, 1)
	GameTooltip:AddLine("Right-click: what the markers show", 1, 1, 1)
	GameTooltip:Show()
end

-- The game's menu calls these. Safe returns xpcall's true first, and the menu takes anything a
-- callback returns as its response, in place of the default (redraw the ticks, or close): so the
-- wrappers below return the answer alone, or nothing.
local isSelected = Safe("map button menu", function(row) return IsOn(row) end)
local toggle = Safe("map button menu", function(row) ns.SetOption(row.key, not IsOn(row)) end)
local settings = Safe("map button menu", function() ns.ShowSettings("Map markers") end)
local function setSelected(row) toggle(row) end
local function openSettings() settings() end

local function BuildMenu(_, root)
	root:CreateTitle(NAME)
	for _, row in ipairs(FILTERS) do
		local box = root:CreateCheckbox(row.text, function(data)
			local ran, on = isSelected(data)
			return ran and on or false
		end, setSelected, row)
		-- ticking one shows the new state and leaves the menu open, to tick the next (the game's
		-- default for a tick box, said here in case a client differs)
		if box and box.SetResponse and MenuResponse then box:SetResponse(MenuResponse.Refresh) end
	end
	root:CreateDivider()
	root:CreateButton("Settings", openSettings)
end

local function OnClick(self, mouseButton)
	if mouseButton == "RightButton" then
		if MenuUtil and MenuUtil.CreateContextMenu then
			MenuUtil.CreateContextMenu(self, Safe("map button menu", BuildMenu))
		else
			ns.ShowSettings("Map markers")
		end
		return
	end
	ns.SetOption("mapWorld", not ns.db.opts.mapWorld)
	if GameTooltip.IsOwned and GameTooltip:IsOwned(self) then ShowTip(self) end
end

-- Shown to a player who has had markers on (one who never asked for them sees nothing new), while
-- the setting keeps it and while markers can be drawn at all
local function UpdateMapButton()
	if not button then return end
	local opts = ns.db and ns.db.opts
	local wanted = opts and opts.mapButton ~= false and opts.mapUsed == true and ns.MapPinsAvailable() == true
	if wanted ~= button:IsShown() then
		button:SetShown(wanted)
		if krowi and krowi.SetPoints then krowi.SetPoints() end -- the column closes up, or makes room
	end
	if icon.SetDesaturated then
		icon:SetDesaturated(not (opts and opts.mapWorld)) -- gray while the markers are hidden
	end
end

-- The button itself, through the other addon's library when it is there
local function NewButton()
	krowi = LibStub and LibStub(KROWI, true)
	if krowi and krowi.Add then
		local made, b = pcall(krowi.Add, krowi, nil, "Button")
		if made and b then
			b.Refresh = function() end -- the library calls it when the map changes
			return b
		end
		krowi = nil
	end
	local b = CreateFrame("Button", "WhyDoIHaveThisItemMapButton", WorldMapFrame)
	local container = WorldMapFrame.GetCanvasContainer and WorldMapFrame:GetCanvasContainer() or WorldMapFrame
	b:SetPoint("TOPLEFT", container, "TOPLEFT", X, Y)
	return b
end

-- Made once, at login or when the world map loads, whichever comes later
local function CreateMapButton()
	if button or not WorldMapFrame then return end
	local b = NewButton()
	b:SetSize(32, 32)
	b:SetFrameStrata("HIGH") -- with the game's own map buttons
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	local back = b:CreateTexture(nil, "BACKGROUND")
	back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	back:SetSize(25, 25)
	back:SetPoint("TOPLEFT", 2, -4)

	icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(ART)
	icon:SetSize(20, 20)
	icon:SetPoint("TOPLEFT", 6, -6)

	local border = b:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(54, 54)
	border:SetPoint("TOPLEFT")

	b:SetScript("OnClick", Safe("map button", OnClick))
	b:SetScript("OnEnter", Safe("map button", ShowTip))
	b:SetScript("OnLeave", Safe("map button", function() GameTooltip:Hide() end))

	button = b
	button:Hide()
	-- the database can finish loading after login: look again each time the map opens
	WorldMapFrame:HookScript("OnShow", Safe("map button", UpdateMapButton))
	UpdateMapButton()
end


-- Shared with the other files
ns.CreateMapButton = CreateMapButton
ns.UpdateMapButton = UpdateMapButton
ns.MapButton = function() return button end -- for the tests
