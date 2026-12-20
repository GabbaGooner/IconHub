-- Dragging: pin buttons to the minimap edge, move the hub button, and place the allowed game icons (Lua 5.0).
IconHub = IconHub or {}

local drag = nil -- { frame, kind, strata, level } while a drag is running
local driver = CreateFrame('Frame')

local function game_index(name)
	for i, game in ipairs(IconHub.GAME) do
		if game == name then return i end
	end
end

local function game_angle(name)
	local saved = IconHubDB.game_angles[name]
	if saved then return saved end
	return IconHubDB.hub_angle - 25 * (game_index(name) or 1)
end

local function on_minimap_edge(frame, angle, strata, level)
	local x, y = IconHub.edge_offset(angle, IconHub.shape())
	IconHub.place(frame, Minimap, 'CENTER', Minimap, 'CENTER', x, y)
	if strata then frame:SetFrameStrata(strata) end
	if level then frame:SetFrameLevel(level) end
end

local function pin(frame, angle)
	local state = IconHub.state[frame]
	state.pinned, state.pin_angle = true, angle
	on_minimap_edge(frame, angle, state.strata, state.level)
end

local function place_game(name)
	local frame = getglobal(name)
	if type(frame) ~= 'table' or not frame.GetName then return end
	IconHub.collect(frame)
	local state = IconHub.state[frame]
	if not state then return end
	state.game = true
	if drag and drag.frame == frame then return end
	on_minimap_edge(frame, game_angle(name), state.strata, state.level)
end

local function cursor_in_ui()
	local x, y = GetCursorPosition()
	local scale = UIParent:GetEffectiveScale()
	return x / scale, y / scale
end

local finish

function IconHub.drag_start()
	local frame = this
	if not frame then return end
	if drag then finish(true) end -- a stale drag whose OnDragStop never came
	local state = IconHub.state[frame]
	local kind = 'button'
	if frame == IconHubButton then kind = 'hub' elseif state and state.game then kind = 'game' elseif not state then return end
	drag = { frame = frame, kind = kind, strata = frame:GetFrameStrata(), level = frame:GetFrameLevel() }
	-- Only move the frame. Confirmed in the game: re-attaching it (SetParent) and raising its strata
	-- while it follows the cursor stops OnDragStop from arriving, so the drag never ends.
	local x, y = cursor_in_ui()
	IconHub.move(frame, 'CENTER', UIParent, 'BOTTOMLEFT', x, y)
	driver:SetScript('OnUpdate', function()
		if not drag then return end
		if not drag.frame:IsVisible() then finish(true); return end -- hidden mid-drag: no OnDragStop will come
		local x, y = cursor_in_ui()
		IconHub.move(drag.frame, 'CENTER', UIParent, 'BOTTOMLEFT', x, y)
	end)
end

function finish(cancel)
	if not drag then return end
	local frame, kind = drag.frame, drag.kind
	local old_strata, old_level = drag.strata, drag.level
	drag = nil
	driver:SetScript('OnUpdate', nil)

	-- Where the cursor is, measured from the minimap centre.
	local cx, cy = cursor_in_ui()
	local mx, my = Minimap:GetCenter()
	local scale = Minimap:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local dx, dy = cx - mx * scale, cy - my * scale
	local distance = math.sqrt(dx * dx + dy * dy)
	local r = Minimap:GetWidth() / 2 * scale
	local angle = IconHub.angle_of(dx, dy)
	local edge = not cancel and distance >= r - 15 and distance <= r + 40

	local state = IconHub.state[frame]
	if not state and kind ~= 'hub' then return end -- released mid-drag
	if kind == 'hub' then
		if edge then IconHubDB.hub_angle = angle end
		on_minimap_edge(frame, IconHubDB.hub_angle, old_strata, old_level)
		IconHub.apply_pins() -- game icons on their default spot follow the hub
	elseif kind == 'game' then
		local name = frame:GetName()
		if edge then IconHubDB.game_angles[name] = angle end
		on_minimap_edge(frame, game_angle(name), old_strata, old_level)
	elseif edge then
		pin(frame, angle)
		if state.key then IconHubDB.pins[state.key] = angle end
	elseif cancel and state.pinned then
		pin(frame, state.pin_angle)
	else
		state.pinned, state.pin_angle = nil, nil
		if state.key then IconHubDB.pins[state.key] = nil end
		IconHub.layout()
	end
end

function IconHub.drag_stop() finish(false) end

function IconHub.dragging() return drag and drag.frame end

-- Runs after every scan: idempotent, and leaves a frame alone while it is being dragged.
function IconHub.apply_pins()
	for _, frame in ipairs(IconHub.collected) do
		local state = IconHub.state[frame]
		if state and not state.game and not (drag and drag.frame == frame) then
			local angle = state.key and IconHubDB.pins[state.key] or state.pin_angle
			if angle then pin(frame, angle) end
		end
	end
	for _, name in ipairs(IconHub.GAME) do
		if IconHubDB.game[name] then place_game(name) end
	end
end

function IconHub.set_game(name, allowed)
	if not game_index(name) then return end
	if allowed then
		IconHubDB.game[name] = true
		place_game(name)
	else
		IconHubDB.game[name] = nil
		local frame = getglobal(name)
		local state = type(frame) == 'table' and IconHub.state[frame]
		if state and state.game then IconHub.release(frame) end
	end
end
