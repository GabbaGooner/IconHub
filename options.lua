-- Slash commands, pick mode and the options window (Lua 5.0).
IconHub = IconHub or {}

local PICK_SECONDS = 15
local SHAPES = { { 'auto', 'Automatic' }, { 'round', 'Round' }, { 'square', 'Square' } }

local function say(text) DEFAULT_CHAT_FRAME:AddMessage(text) end

-- Give a collected button back and remember not to collect it again (named buttons only).
function IconHub.leave_alone(frame)
	local state = IconHub.state[frame]
	local name = state and state.key or frame:GetName()
	if name then
		IconHubDB.pins[name] = nil
		IconHubDB.added[name] = nil
		IconHubDB.ignored[name] = true
	else
		IconHub.left_alone[frame] = true -- this session only: there is nothing to save it under
	end
	IconHub.release(frame)
	IconHub.layout()
end

local options = CreateFrame('Frame', 'IconHubOptions', UIParent)
IconHub.own[options] = true
local refresh

---------------------------------------------------------------- pick mode

local picker = CreateFrame('Frame')
picker:Hide()
local waited, last_refused = 0, nil

local function inside_own(frame)
	while frame do
		if IconHub.own[frame] then return true end
		frame = frame:GetParent()
	end
	return false
end

local function refused(frame)
	if frame == WorldFrame or frame == UIParent or frame == Minimap or frame == MinimapCluster then return true end
	if type(frame.SetScript) ~= 'function' or type(frame.RegisterForDrag) ~= 'function' then return true end
	if inside_own(frame) then return true end
	if IconHub.never(frame) then return true end
	local name = frame:GetName()
	if name then
		for _, game in ipairs(IconHub.GAME) do
			if game == name then return true end
		end
	end
	return false
end

local function stop_pick() picker:Hide(); picker:SetScript('OnUpdate', nil) end

local function pick(frame)
	local name = frame:GetName()
	if name then
		IconHubDB.added[name] = true
		IconHubDB.ignored[name] = nil
	end
	IconHub.left_alone[frame] = nil
	IconHub.collect(frame)
	IconHub.layout()
	IconHub.apply_pins()
	say('IconHub: added ' .. (name or 'an unnamed button') .. '.')
	stop_pick()
	refresh()
end

function IconHub.start_pick()
	waited, last_refused = 0, nil
	say('IconHub: hover the button and press Ctrl.')
	picker:SetScript('OnUpdate', function()
		waited = waited + arg1
		if waited >= PICK_SECONDS - 0.000001 then
			stop_pick()
			say('IconHub: nothing picked.')
			return
		end
		if not IsControlKeyDown() then return end
		local frame = GetMouseFocus()
		if not frame then return end
		if refused(frame) then
			if frame ~= last_refused then
				last_refused = frame
				say("IconHub: can't take that one, hover another.")
			end
		else
			pick(frame)
		end
	end)
	picker:Show()
end

---------------------------------------------------------------- options window

options:SetWidth(320)
options:SetHeight(400)
options:SetPoint('CENTER', UIParent, 'CENTER', 0, 0)
options:SetFrameStrata('DIALOG')
options:SetBackdrop({
	bgFile = 'Interface\\DialogFrame\\UI-DialogBox-Background',
	edgeFile = 'Interface\\DialogFrame\\UI-DialogBox-Border',
	tile = true, tileSize = 32, edgeSize = 16,
	insets = { left = 4, right = 4, top = 4, bottom = 4 },
})
options:SetMovable(true)
options:SetClampedToScreen(true)
options:EnableMouse(true)
options:RegisterForDrag('LeftButton')
options:SetScript('OnDragStart', function() this:StartMoving() end)
options:SetScript('OnDragStop', function() this:StopMovingOrSizing() end)
options:Hide()
table.insert(UISpecialFrames, 'IconHubOptions')

local function label(parent, text, x, y)
	local fs = parent:CreateFontString(nil, 'ARTWORK', 'GameFontNormal')
	fs:SetPoint('TOPLEFT', parent, 'TOPLEFT', x, y)
	fs:SetJustifyH('LEFT')
	fs:SetText(text)
	return fs
end

label(options, 'IconHub', 16, -14)
local close = CreateFrame('Button', 'IconHubOptionsClose', options, 'UIPanelButtonTemplate')
close:SetWidth(60); close:SetHeight(22)
close:SetPoint('TOPRIGHT', options, 'TOPRIGHT', -12, -10)
close:SetText('Close')
close:SetScript('OnClick', function() options:Hide() end)

-- Game icons: one check button each.
label(options, 'Game icons on the minimap edge', 16, -40)
local boxes = {}
for i, each in ipairs(IconHub.GAME_SETTINGS) do
	-- Lua 5.0: a closure sees a for-loop variable as nil once the loop ends, so copy it.
	local setting = each
	local box = CreateFrame('CheckButton', 'IconHubOptionsGame' .. i, options, 'UICheckButtonTemplate')
	box:SetWidth(24); box:SetHeight(24)
	box:SetPoint('TOPLEFT', options, 'TOPLEFT', 16, -50 - i * 24)
	getglobal('IconHubOptionsGame' .. i .. 'Text'):SetText(setting.label)
	box:SetScript('OnClick', function()
		local on = this:GetChecked() and true or false
		for _, name in ipairs(setting.names) do IconHub.set_game(name, on) end
		refresh()
	end)
	boxes[i] = box
end

-- Shape.
label(options, 'Minimap shape', 16, -154)
local dropdown = CreateFrame('Frame', 'IconHubOptionsShape', options, 'UIDropDownMenuTemplate')
dropdown:SetPoint('TOPLEFT', options, 'TOPLEFT', 120, -144)
local function shape_text()
	for _, shape in ipairs(SHAPES) do
		if shape[1] == IconHubDB.shape then return shape[2] end
	end
end
local function choose_shape(value)
	IconHubDB.shape = value
	UIDropDownMenu_SetText(shape_text(), dropdown)
	IconHub.position_hub()
	IconHub.apply_pins()
end
local function fill_menu()
	for _, shape in ipairs(SHAPES) do
		local key = shape[1]
		UIDropDownMenu_AddButton({ text = shape[2], func = function() choose_shape(key) end,
			checked = IconHubDB.shape == key and 1 or nil })
	end
end
local menu_ready = false -- the saved variables exist only after this file has loaded

-- The two lists share one kind of row (a label and one button) and one scroll frame each.
local ROW_H, VISIBLE = 20, 8
local LIST_W = 270 -- row width; the scroll bar sits to the right of it

local function make_row(parent_list)
	local row = CreateFrame('Frame', nil, options)
	row:SetWidth(LIST_W); row:SetHeight(ROW_H)
	row.label = row:CreateFontString(nil, 'ARTWORK', 'GameFontHighlightSmall')
	row.label:SetPoint('LEFT', row, 'LEFT', 0, 0)
	row.label:SetJustifyH('LEFT')
	row.button = CreateFrame('Button', nil, row, 'UIPanelButtonTemplate')
	row.button:SetWidth(90); row.button:SetHeight(ROW_H)
	row.button:SetPoint('RIGHT', row, 'RIGHT', 0, 0)
	row.button:SetScript('OnClick', function() parent_list.action(row.target) end)
	return row
end

local function make_list(name, title, button_text, action, y)
	local list = { rows = {}, entries = {}, text = button_text, action = action, y = y }
	list.title = label(options, title, 16, y)
	list.scroll = CreateFrame('ScrollFrame', 'IconHubOptions' .. name .. 'Scroll', options, 'FauxScrollFrameTemplate')
	list.scroll:SetWidth(LIST_W + 6); list.scroll:SetHeight(VISIBLE * ROW_H)
	list.scroll:SetPoint('TOPLEFT', options, 'TOPLEFT', 16, y - 20)
	for i = 1, VISIBLE do
		local row = make_row(list)
		row:SetPoint('TOPLEFT', options, 'TOPLEFT', 16, y - 20 - (i - 1) * ROW_H)
		row:Hide()
		list.rows[i] = row
	end
	return list
end

local function update_list(list)
	local count = table.getn(list.entries)
	FauxScrollFrame_Update(list.scroll, count, VISIBLE, ROW_H)
	local offset = FauxScrollFrame_GetOffset(list.scroll)
	if offset > count - VISIBLE then offset = count - VISIBLE end
	if offset < 0 then offset = 0 end
	for i = 1, VISIBLE do
		local row, entry = list.rows[i], list.entries[i + offset]
		if entry then
			row.label:SetText(entry.name)
			row.button:SetText(list.text)
			row.target = entry.target
			row:Show()
		else
			row:Hide()
		end
	end
end

local function leave(frame) IconHub.leave_alone(frame); refresh() end
local function collect_again(name)
	IconHubDB.ignored[name] = nil
	IconHub.scan()
	refresh()
end

local collected = make_list('Collected', 'Collected buttons', 'Leave alone', leave, -184)
local ignored = make_list('Ignored', 'Left alone', 'Collect again', collect_again, -372)
options.collected_rows, options.ignored_rows = collected.rows, ignored.rows
options.collected_scroll, options.ignored_scroll = collected.scroll, ignored.scroll
collected.scroll:SetScript('OnVerticalScroll', function()
	FauxScrollFrame_OnVerticalScroll(ROW_H, function() update_list(collected) end)
end)
ignored.scroll:SetScript('OnVerticalScroll', function()
	FauxScrollFrame_OnVerticalScroll(ROW_H, function() update_list(ignored) end)
end)
options:SetHeight(570)

function refresh()
	if not menu_ready then
		menu_ready = true
		UIDropDownMenu_Initialize(dropdown, fill_menu)
		UIDropDownMenu_SetWidth(100, dropdown)
	end
	for i, setting in ipairs(IconHub.GAME_SETTINGS) do
		local on
		for _, name in ipairs(setting.names) do
			if IconHubDB.game[name] then on = 1 end
		end
		boxes[i]:SetChecked(on)
	end
	UIDropDownMenu_SetText(shape_text(), dropdown)

	collected.entries = {}
	for _, frame in ipairs(IconHub.collected) do
		local state = IconHub.state[frame]
		if state and not state.game then
			table.insert(collected.entries, { name = state.key or '(unnamed)', target = frame })
		end
	end
	ignored.entries = {}
	for name in pairs(IconHubDB.ignored) do table.insert(ignored.entries, { name = name, target = name }) end
	table.sort(ignored.entries, function(a, b) return a.name < b.name end)
	update_list(collected)
	update_list(ignored)
end

local function toggle_options()
	if options:IsShown() then
		options:Hide()
	else
		options:Show() -- first: FauxScrollFrame_Update sets the range only on a visible frame
		refresh()
	end
end

---------------------------------------------------------------- slash commands

local function reset()
	IconHubDB.pins, IconHubDB.ignored, IconHubDB.added = {}, {}, {}
	IconHubDB.game, IconHubDB.game_pos = {}, {}
	IconHubDB.hub_angle, IconHubDB.hub_pos = 200, nil
	ReloadUI()
end

SLASH_ICONHUB1 = '/iconhub'
SlashCmdList.ICONHUB = function(msg)
	local word = string.lower(msg or '')
	word = string.gsub(word, '^%s+', '')
	word = string.gsub(word, '%s+$', '')
	if word == '' then
		toggle_options()
	elseif word == 'add' then
		IconHub.start_pick()
	elseif word == 'reset' then
		reset()
	else
		say('IconHub: /iconhub (options), /iconhub add (pick a button), /iconhub reset')
	end
end
