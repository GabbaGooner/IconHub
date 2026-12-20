-- Slash commands, pick mode and the options window (Lua 5.0).
IconHub = IconHub or {}

local MAX_ROWS = 12 -- rows per list; more entries are not shown (no scroll frame)
local PICK_SECONDS = 15
local GAME_LABELS = { 'Battleground icon', 'Mail icon', 'Meeting stone icon' }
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
	local name = frame:GetName()
	if name then
		if IconHub.NEVER[name] then return true end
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
	IconHub.collect(frame)
	IconHub.layout()
	IconHub.apply_pins()
	say('IconHub: added ' .. (name or 'an unnamed button') .. '.')
	stop_pick()
	refresh()
end

local function start_pick()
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
for i, game in ipairs(IconHub.GAME) do
	local box = CreateFrame('CheckButton', 'IconHubOptionsGame' .. i, options, 'UICheckButtonTemplate')
	box:SetWidth(24); box:SetHeight(24)
	box:SetPoint('TOPLEFT', options, 'TOPLEFT', 16, -50 - i * 24)
	getglobal('IconHubOptionsGame' .. i .. 'Text'):SetText(GAME_LABELS[i] or game)
	box:SetScript('OnClick', function()
		IconHub.set_game(game, this:GetChecked() and true or false)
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
local function choose_shape()
	IconHubDB.shape = this.value
	UIDropDownMenu_SetSelectedValue(dropdown, this.value)
	UIDropDownMenu_SetText(shape_text(), dropdown)
	IconHub.position_hub()
	IconHub.apply_pins()
end
local function fill_menu()
	for _, shape in ipairs(SHAPES) do
		UIDropDownMenu_AddButton({ text = shape[2], value = shape[1], func = choose_shape, checked = IconHubDB.shape == shape[1] })
	end
end
local menu_ready = false -- the saved variables exist only after this file has loaded
UIDropDownMenu_SetWidth(100, dropdown)

-- The two lists share one kind of row: a label and one button.
local function make_row()
	local row = CreateFrame('Frame', nil, options)
	row:SetWidth(288); row:SetHeight(22)
	row.label = row:CreateFontString(nil, 'ARTWORK', 'GameFontHighlightSmall')
	row.label:SetPoint('LEFT', row, 'LEFT', 0, 0)
	row.label:SetJustifyH('LEFT')
	row.button = CreateFrame('Button', nil, row, 'UIPanelButtonTemplate')
	row.button:SetWidth(90); row.button:SetHeight(20)
	row.button:SetPoint('RIGHT', row, 'RIGHT', 0, 0)
	row.button:SetScript('OnClick', function() row.action(row.target) end)
	return row
end

local collected_rows, ignored_rows = {}, {}
options.collected_rows, options.ignored_rows = collected_rows, ignored_rows
local collected_title = label(options, 'Collected buttons', 16, -184)
local ignored_title = label(options, 'Left alone', 16, -184)

local function show_rows(pool, entries, y, text, action)
	local count = table.getn(entries)
	if count > MAX_ROWS then count = MAX_ROWS end
	for i = 1, count do
		local row = pool[i]
		if not row then row = make_row(); pool[i] = row end
		row:SetPoint('TOPLEFT', options, 'TOPLEFT', 16, y)
		row.label:SetText(entries[i].name)
		row.button:SetText(text)
		row.target, row.action = entries[i].target, action
		row:Show()
		y = y - 22
	end
	for i = count + 1, table.getn(pool) do pool[i]:Hide() end
	return y
end

local function leave(frame) IconHub.leave_alone(frame); refresh() end
local function collect_again(name)
	IconHubDB.ignored[name] = nil
	IconHub.scan()
	refresh()
end

function refresh()
	if not menu_ready then
		menu_ready = true
		UIDropDownMenu_Initialize(dropdown, fill_menu)
	end
	for i, game in ipairs(IconHub.GAME) do
		boxes[i]:SetChecked(IconHubDB.game[game] and 1 or nil)
	end
	UIDropDownMenu_SetSelectedValue(dropdown, IconHubDB.shape)
	UIDropDownMenu_SetText(shape_text(), dropdown)

	local entries = {}
	for _, frame in ipairs(IconHub.collected) do
		local state = IconHub.state[frame]
		if state and not state.game then
			table.insert(entries, { name = state.key or '(unnamed)', target = frame })
		end
	end
	local y = -206
	y = show_rows(collected_rows, entries, y, 'Leave alone', leave)

	entries = {}
	for name in pairs(IconHubDB.ignored) do table.insert(entries, { name = name, target = name }) end
	table.sort(entries, function(a, b) return a.name < b.name end)
	y = y - 8
	ignored_title:SetPoint('TOPLEFT', options, 'TOPLEFT', 16, y)
	y = show_rows(ignored_rows, entries, y - 22, 'Collect again', collect_again)
	options:SetHeight(-y + 16)
end

local function toggle_options()
	if options:IsShown() then
		options:Hide()
	else
		refresh()
		options:Show()
	end
end

---------------------------------------------------------------- slash commands

local function reset()
	IconHubDB.pins, IconHubDB.ignored, IconHubDB.added = {}, {}, {}
	IconHubDB.game, IconHubDB.game_angles = {}, {}
	IconHubDB.hub_angle = 200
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
		start_pick()
	elseif word == 'reset' then
		reset()
	else
		say('IconHub: /iconhub (options), /iconhub add (pick a button), /iconhub reset')
	end
end
