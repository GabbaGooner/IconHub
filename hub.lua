-- The hub's own button on the minimap edge, and the panel with the grid of collected buttons (Lua 5.0).
IconHub = IconHub or {}

local COLUMNS, CELL, PAD = 5, 34, 8

local hub = CreateFrame('Button', 'IconHubButton', Minimap)
local panel = CreateFrame('Frame', 'IconHubPanel', UIParent)
IconHub.own = IconHub.own or {}
IconHub.own[hub] = true
IconHub.own[panel] = true

hub:SetWidth(31); hub:SetHeight(31)
local function raise_hub()
	-- SetParent resets strata and level, so this runs after every placement.
	hub:SetFrameStrata('MEDIUM')
	hub:SetFrameLevel(Minimap:GetFrameLevel() + 6)
end
raise_hub()
hub:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
hub:RegisterForDrag('LeftButton')
hub:SetHighlightTexture('Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight')
local icon = hub:CreateTexture(nil, 'BACKGROUND')
icon:SetTexture('Interface\\Icons\\INV_Misc_Bag_08')
icon:SetWidth(20); icon:SetHeight(20)
icon:SetPoint('CENTER', hub, 'CENTER', 0, 0)
icon:SetTexCoord(.07, .93, .07, .93)
local border = hub:CreateTexture(nil, 'OVERLAY')
border:SetTexture('Interface\\Minimap\\MiniMap-TrackingBorder')
border:SetWidth(52); border:SetHeight(52)
border:SetPoint('TOPLEFT', hub, 'TOPLEFT', 0, 0)

panel:SetFrameStrata('DIALOG')
panel:SetBackdrop({
	bgFile = 'Interface\\DialogFrame\\UI-DialogBox-Background',
	edgeFile = 'Interface\\DialogFrame\\UI-DialogBox-Border',
	tile = true, tileSize = 32, edgeSize = 16,
	insets = { left = 4, right = 4, top = 4, bottom = 4 },
})
panel:EnableMouse(true)
panel:Hide()

function IconHub.position_hub()
	local saved = IconHubDB.hub_pos
	if saved then
		local x, y = IconHub.clamp(hub, saved.x, saved.y)
		IconHub.place(hub, UIParent, 'CENTER', UIParent, 'BOTTOMLEFT', x, y)
	else
		IconHub.place(hub, Minimap, 'CENTER', Minimap, 'CENTER', IconHub.edge_offset(IconHubDB.hub_angle, IconHub.shape()))
	end
	raise_hub()
end
IconHub.on_ready(function() IconHub.position_hub() end)

-- The panel hangs off the hub button's corner and grows toward the screen center.
local function anchor_panel()
	local x, y = hub:GetCenter()
	panel:ClearAllPoints()
	if not x then
		panel:SetPoint('TOPRIGHT', hub, 'BOTTOMLEFT', 0, 0)
		return
	end
	local right = x > UIParent:GetWidth() / 2
	local top = y > UIParent:GetHeight() / 2
	local own = (top and 'TOP' or 'BOTTOM') .. (right and 'RIGHT' or 'LEFT')
	local theirs = (top and 'BOTTOM' or 'TOP') .. (right and 'LEFT' or 'RIGHT')
	panel:SetPoint(own, hub, theirs, 0, 0)
end

function IconHub.layout()
	local n = 0
	for _, frame in ipairs(IconHub.collected) do
		local state = IconHub.state[frame]
		if state and not state.pinned and not state.game and frame ~= (IconHub.dragging and IconHub.dragging()) then
			-- Every collected frame lives in the panel, so a hidden one can't reappear on the map.
			if frame:IsShown() then
				local row, col = math.floor(n / COLUMNS) + 1, math.mod(n, COLUMNS) + 1
				IconHub.place(frame, panel, 'TOPLEFT', panel, 'TOPLEFT', PAD + (col - 1) * CELL, -(PAD + (row - 1) * CELL))
				n = n + 1
			else
				IconHub.place(frame, panel, 'TOPLEFT', panel, 'TOPLEFT', 0, 0)
			end
			frame:SetFrameStrata(panel:GetFrameStrata())
			frame:SetFrameLevel(panel:GetFrameLevel() + 2)
		end
	end
	if n < 1 then n = 1 end
	local rows = math.floor((n - 1) / COLUMNS) + 1
	local cols = n < COLUMNS and n or COLUMNS
	panel:SetWidth(PAD * 2 + cols * CELL - 2)
	panel:SetHeight(PAD * 2 + rows * CELL - 2)
end

function IconHub.toggle()
	if panel:IsShown() then
		panel:Hide()
	else
		anchor_panel()
		IconHub.scan()
		panel:Show()
	end
end

-- While open, pick up buttons their addons show or hide.
local waited = 0
panel:SetScript('OnUpdate', function()
	waited = waited + arg1
	if waited >= .5 then
		waited = 0
		IconHub.layout()
	end
end)

hub:SetScript('OnClick', function()
	if arg1 == 'RightButton' then IconHub.start_pick() else IconHub.toggle() end
end)
hub:SetScript('OnEnter', function()
	GameTooltip:SetOwner(this, 'ANCHOR_LEFT')
	GameTooltip:SetText('IconHub')
	GameTooltip:AddLine('Left-click: open or close the hub')
	GameTooltip:AddLine('Right-click: add a button')
	GameTooltip:AddLine('Drag: move')
	GameTooltip:Show()
end)
hub:SetScript('OnLeave', function() GameTooltip:Hide() end)
hub:SetScript('OnDragStart', function() GameTooltip:Hide(); IconHub.drag_start() end)
hub:SetScript('OnDragStop', function() IconHub.drag_stop() end)
