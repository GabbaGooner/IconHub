-- Dragging: pin buttons anywhere on screen, move the hub button, and place the allowed game icons (Lua 5.0).
IconHub = IconHub or {}

local drag = nil -- { frame, kind, strata, level } while a drag is running
local driver = CreateFrame('Frame')

local function game_index(name)
	for i, game in ipairs(IconHub.GAME) do
		if game == name then return i end
	end
end

-- Keeps the centre of a frame on the screen.
function IconHub.clamp(frame, x, y)
	local halfw, halfh = (frame:GetWidth() or 0) / 2, (frame:GetHeight() or 0) / 2
	-- Not UIParent:GetWidth(): in the game it is smaller than the screen when the UI scale is not 1.
	local maxx, maxy = GetScreenWidth() - halfw, GetScreenHeight() - halfh
	if x > maxx then x = maxx end
	if x < halfw then x = halfw end
	if y > maxy then y = maxy end
	if y < halfh then y = halfh end
	return x, y
end

-- True while the open panel is under the cursor (cursor in UIParent units).
function IconHub.over_panel()
	if not IconHubPanel:IsShown() then return false end
	local left, right, bottom, top = IconHubPanel:GetLeft(), IconHubPanel:GetRight(), IconHubPanel:GetBottom(), IconHubPanel:GetTop()
	if not (left and right and bottom and top) then return false end
	local scale = IconHubPanel:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local x, y = GetCursorPosition()
	x, y = x / UIParent:GetEffectiveScale(), y / UIParent:GetEffectiveScale()
	return x >= left * scale and x <= right * scale and y >= bottom * scale and y <= top * scale
end

local function on_screen(frame, x, y, strata, level)
	x, y = IconHub.clamp(frame, x, y)
	IconHub.place(frame, UIParent, 'CENTER', UIParent, 'BOTTOMLEFT', x, y)
	-- Confirmed in the game: a frame that came out of the closed panel stays invisible on UIParent
	-- until it is hidden and shown again. Only for shown frames, so an addon's own Hide is kept.
	if frame:IsShown() and not frame:IsVisible() then frame:Hide(); frame:Show() end
	if strata then frame:SetFrameStrata(strata) end
	if level then frame:SetFrameLevel(level) end
end

local function pin(frame, x, y)
	local state = IconHub.state[frame]
	state.pinned, state.pin_pos = true, { x = x, y = y }
	on_screen(frame, x, y, state.strata, state.level)
end

-- Default spot of an allowed game icon: left of the hub button, 34 px apart.
local function game_default(name)
	local i = 0
	for _, game in ipairs(IconHub.GAME) do
		if IconHubDB.game[game] and type(getglobal(game)) == 'table' then i = i + 1 end
		if game == name then break end
	end
	if i < 1 then i = 1 end
	local x, y = IconHubButton:GetCenter()
	if not x then
		local ox, oy = IconHub.edge_offset(IconHubDB.hub_angle, IconHub.shape())
		local mx, my = Minimap:GetCenter()
		x, y = (mx or 0) + ox, (my or 0) + oy
	end
	return x - 34 * i, y
end

local function place_game(name)
	local frame = getglobal(name)
	if type(frame) ~= 'table' or not frame.GetName then return end
	IconHub.collect(frame)
	local state = IconHub.state[frame]
	if not state then return end
	state.game = true
	if drag and drag.frame == frame then return end
	local saved = IconHubDB.game_pos[name]
	local x, y
	if saved then x, y = saved.x, saved.y else x, y = game_default(name) end
	on_screen(frame, x, y, state.strata, state.level)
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
	drag = nil
	driver:SetScript('OnUpdate', nil)

	local cx, cy = cursor_in_ui()
	local state = IconHub.state[frame]
	if not state and kind ~= 'hub' then return end -- released mid-drag
	if kind == 'hub' then
		if not cancel then
			local x, y = IconHub.clamp(frame, cx, cy)
			IconHubDB.hub_pos = { x = x, y = y }
		end
		IconHub.position_hub()
		IconHub.apply_pins() -- game icons on their default spot follow the hub
	elseif kind == 'game' then
		local name = frame:GetName()
		if not cancel then
			local x, y = IconHub.clamp(frame, cx, cy)
			IconHubDB.game_pos[name] = { x = x, y = y }
		end
		place_game(name)
	elseif cancel then
		if state.pinned and state.pin_pos then pin(frame, state.pin_pos.x, state.pin_pos.y) else IconHub.layout() end
	elseif IconHub.over_panel() then
		state.pinned, state.pin_pos = nil, nil
		if state.key then IconHubDB.pins[state.key] = nil end
		IconHub.layout()
	else
		local x, y = IconHub.clamp(frame, cx, cy)
		pin(frame, x, y)
		if state.key then IconHubDB.pins[state.key] = { x = x, y = y } end
	end
end

function IconHub.drag_stop() finish(false) end

function IconHub.dragging() return drag and drag.frame end

-- Runs after every scan: idempotent, and leaves a frame alone while it is being dragged.
function IconHub.apply_pins()
	for _, frame in ipairs(IconHub.collected) do
		local state = IconHub.state[frame]
		if state and not state.game and not (drag and drag.frame == frame) then
			local saved = state.key and IconHubDB.pins[state.key] or state.pin_pos
			if type(saved) == 'number' then
				IconHubDB.pins[state.key] = nil -- old data: an angle on the minimap edge
				state.pinned, state.pin_pos = nil, nil
				IconHub.layout()
			elseif saved then
				pin(frame, saved.x, saved.y)
			end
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
