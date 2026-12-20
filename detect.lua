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
-- The server's battleground finder (TWMiniMapBattlefieldFrame) is always shown, so it is not here:
-- it goes into the hub like an addon button.
IconHub.GAME = { 'MiniMapBattlefieldFrame', 'MiniMapMailFrame', 'MiniMapMeetingStoneFrame' }
-- One check box each in the options window.
IconHub.GAME_SETTINGS = {
	{ label = 'Battleground icon', names = { 'MiniMapBattlefieldFrame' } },
	{ label = 'Mail icon', names = { 'MiniMapMailFrame' } },
	{ label = 'Meeting stone icon', names = { 'MiniMapMeetingStoneFrame' } },
}
IconHub.own = IconHub.own or {}
IconHub.left_alone = IconHub.left_alone or {} -- unnamed frames the user gave back, this session only

local GAME_SET = set(IconHub.GAME)
local MAX_LOOSE_SIZE = 40

-- Frames the hub must never take: the NEVER names, the objects behind them (ShaguTweaks' clock is
-- named 'Clock' but stored in the global MinimapClock), and anything with Tracking in its name.
function IconHub.never(frame)
	local name = frame:GetName()
	if name and (IconHub.NEVER[name] or string.find(name, 'Tracking')) then return true end
	for never in pairs(IconHub.NEVER) do
		if getglobal(never) == frame then return true end
	end
	return false
end

local function is_frame(frame)
	return type(frame) == 'table' and type(frame.SetScript) == 'function' and type(frame.GetNumPoints) == 'function'
end
IconHub.is_frame = is_frame

local function allowed(frame, name)
	if IconHub.own[frame] or IconHub.left_alone[frame] or IconHub.never(frame) then return false end
	if name and (GAME_SET[name] or IconHubDB.ignored[name]) then return false end
	return true
end

-- Addon buttons sit on the rim (about r + 4). pfQuest's 14 px pins on the map are far smaller and
-- sit well inside it, so a small frame or one inside r - 4 is not a button.
local function on_edge(frame, parent)
	local distance = IconHub.distance_from_minimap(frame)
	if not distance then return false end
	if parent and frame:GetWidth() < 18 then return false end
	local r = Minimap:GetWidth() / 2
	return distance >= r - 4 and distance <= r + 40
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
			if allowed(frame, frame:GetName()) and on_edge(frame, true) then take(frame) end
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
		if is_frame(frame) and frame.GetName and not IconHub.own[frame] and not IconHub.never(frame) then
			take(frame)
		end
	end

	table.sort(named, function(a, b) return a:GetName() < b:GetName() end)
	for _, frame in ipairs(unnamed) do table.insert(named, frame) end
	return named
end
