-- Finds the frames the hub should take (Lua 5.0).
IconHub = IconHub or {}

local function set(list)
	local result = {}
	for _, name in ipairs(list) do result[name] = true end
	return result
end

IconHub.NEVER = set { 'MiniMapTrackingFrame', 'GameTimeFrame', 'MinimapZoomIn', 'MinimapZoomOut',
	'MinimapZoneTextButton', 'MinimapToggleButton', 'MinimapBorder', 'MinimapBorderTop', 'MinimapBackdrop',
	'MiniMapWorldMapButton', 'MinimapPing', 'MinimapClock' }
IconHub.GAME = { 'MiniMapBattlefieldFrame', 'MiniMapMailFrame', 'MiniMapMeetingStoneFrame' }
IconHub.own = IconHub.own or {}
IconHub.left_alone = IconHub.left_alone or {} -- unnamed frames the user gave back, this session only

local GAME_SET = set(IconHub.GAME)
local MAX_LOOSE_SIZE = 40

local function allowed(frame, name)
	if IconHub.own[frame] or IconHub.left_alone[frame] then return false end
	if name and (IconHub.NEVER[name] or GAME_SET[name] or IconHubDB.ignored[name]) then return false end
	return true
end

local function on_edge(frame)
	local distance = IconHub.distance_from_minimap(frame)
	if not distance then return false end
	local r = Minimap:GetWidth() / 2
	return distance >= 0.75 * r and distance <= r + 40
end

function IconHub.candidates()
	local seen, named, unnamed = {}, {}, {}
	local function take(frame)
		if seen[frame] then return end
		seen[frame] = true
		if frame:GetName() then table.insert(named, frame) else table.insert(unnamed, frame) end
	end

	local parents = { Minimap, MinimapCluster }
	for _, parent in ipairs(parents) do
		local children = { parent:GetChildren() }
		for i = 1, table.getn(children) do
			local frame = children[i]
			if allowed(frame, frame:GetName()) and on_edge(frame) then take(frame) end
		end
	end

	local loose = { UIParent:GetChildren() }
	for i = 1, table.getn(loose) do
		local frame = loose[i]
		if frame:GetObjectType() == 'Button' and frame:GetWidth() <= MAX_LOOSE_SIZE
			and frame:GetHeight() <= MAX_LOOSE_SIZE
			and allowed(frame, frame:GetName()) and on_edge(frame) then
			take(frame)
		end
	end

	-- Added by hand: found by name, wherever they are.
	for name in pairs(IconHubDB.added) do
		local frame = getglobal(name)
		if type(frame) == 'table' and frame.GetName and not IconHub.own[frame] and not IconHub.NEVER[name] then
			take(frame)
		end
	end

	table.sort(named, function(a, b) return a:GetName() < b:GetName() end)
	for _, frame in ipairs(unnamed) do table.insert(named, frame) end
	return named
end
