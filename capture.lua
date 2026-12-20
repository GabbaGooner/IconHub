-- Takes over addon buttons so their addons can't move them back, and gives them back intact (Lua 5.0).
IconHub = IconHub or {}
IconHub.collected = IconHub.collected or {}
IconHub.state = IconHub.state or {}

-- Filled in by later files; defined here only until they are loaded.
IconHub.layout = IconHub.layout or function() end
IconHub.apply_pins = IconHub.apply_pins or function() end
IconHub.drag_start = IconHub.drag_start or function() end
IconHub.drag_stop = IconHub.drag_stop or function() end

local function nothing() end
local sequence = 0

local function remove_from(list, frame)
	for i = 1, table.getn(list) do
		if list[i] == frame then table.remove(list, i); return end
	end
end

-- Same order as candidates(): named by name, then unnamed in the order they were collected.
local function sort_collected()
	table.sort(IconHub.collected, function(a, b)
		local sa, sb = IconHub.state[a], IconHub.state[b]
		if sa.key and sb.key then return sa.key < sb.key end
		if sa.key then return true end
		if sb.key then return false end
		return sa.seq < sb.seq
	end)
end

function IconHub.collect(frame)
	if IconHub.state[frame] or not IconHub.is_frame(frame) then return end
	local points = {}
	for i = 1, frame:GetNumPoints() do
		points[i] = { frame:GetPoint(i) }
	end
	sequence = sequence + 1
	-- A user-placed frame gets its position saved by the game at logout and restored at the next login,
	-- before IconHub runs. Keep the hub grid position out of that file while the frame is collected.
	local user_placed
	if type(frame.IsUserPlaced) == 'function' then user_placed = frame:IsUserPlaced() and true or false end
	IconHub.state[frame] = {
		parent = frame:GetParent(), points = points,
		drag_start = frame:GetScript('OnDragStart'), drag_stop = frame:GetScript('OnDragStop'),
		key = frame:GetName(), seq = sequence, user_placed = user_placed,
		strata = frame:GetFrameStrata(), level = frame:GetFrameLevel(),
		SetParent = frame.SetParent, SetPoint = frame.SetPoint,
		ClearAllPoints = frame.ClearAllPoints, SetAllPoints = frame.SetAllPoints,
	}
	frame.SetPoint, frame.ClearAllPoints, frame.SetAllPoints = nothing, nothing, nothing
	if user_placed then frame:SetUserPlaced(false) end
	frame:RegisterForDrag('LeftButton')
	frame:SetScript('OnDragStart', function() IconHub.drag_start() end)
	frame:SetScript('OnDragStop', function() IconHub.drag_stop() end)
	table.insert(IconHub.collected, frame)
	sort_collected()
end

-- The only way the addon moves a frame. Works on collected frames and on any other frame.
function IconHub.place(frame, parent, point, relative, relpoint, x, y)
	local state = IconHub.state[frame]
	local set_parent = state and state.SetParent or frame.SetParent
	local clear = state and state.ClearAllPoints or frame.ClearAllPoints
	local set_point = state and state.SetPoint or frame.SetPoint
	set_parent(frame, parent)
	clear(frame)
	set_point(frame, point, relative, relpoint, x, y)
end

-- Re-anchors without SetParent or a strata change: what a drag may do (see pin.lua).
function IconHub.move(frame, point, relative, relpoint, x, y)
	local state = IconHub.state[frame]
	local clear = state and state.ClearAllPoints or frame.ClearAllPoints
	local set_point = state and state.SetPoint or frame.SetPoint
	clear(frame)
	set_point(frame, point, relative, relpoint, x, y)
end

function IconHub.release(frame)
	local state = IconHub.state[frame]
	if not state then return end
	frame.SetPoint, frame.ClearAllPoints, frame.SetAllPoints = nil, nil, nil
	if state.parent then frame:SetParent(state.parent) end
	frame:ClearAllPoints()
	for _, p in ipairs(state.points) do
		frame:SetPoint(p[1], p[2], p[3], p[4], p[5])
	end
	frame:SetFrameStrata(state.strata); frame:SetFrameLevel(state.level)
	frame:SetScript('OnDragStart', state.drag_start)
	frame:SetScript('OnDragStop', state.drag_stop)
	if state.user_placed then frame:SetUserPlaced(true) end
	IconHub.state[frame] = nil
	remove_from(IconHub.collected, frame)
end

function IconHub.scan()
	for _, frame in ipairs(IconHub.candidates()) do
		IconHub.collect(frame)
	end
	IconHub.layout()
	IconHub.apply_pins()
end

-- PLAYER_ENTERING_WORLD fires again on every zone change; rescans are cheap and idempotent.
local watcher = CreateFrame('Frame')
watcher:RegisterEvent('PLAYER_ENTERING_WORLD')
watcher:SetScript('OnEvent', function()
	IconHub.after(2, function() IconHub.scan() end)
	IconHub.after(10, function() IconHub.scan() end)
end)
