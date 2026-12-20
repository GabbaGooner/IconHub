-- A small simulated 1.12 client, enough to run IconHub outside the game.
-- Layout is fixed, there is no layout engine: Minimap centre (800, 600), 140 x 140, all scales 1.
local wow = { now = 1000, clock = 1700000000, chat = {} }

-- Lua 5.0 names that newer versions dropped, and the globals the client adds.
table.getn = function(t) return #t end
math.mod = math.fmod
math.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
unpack = table.unpack
format, strfind, strlower, strupper = string.format, string.find, string.lower, string.upper
tinsert, tremove, sort = table.insert, table.remove, table.sort
date = os.date
string.gfind = string.gmatch
getglobal = function(name) return _G[name] end
function GetTime() return wow.now end
function time() return wow.clock end

local MINIMAP_X, MINIMAP_Y = 800, 600

-- Frames. Only methods that exist in 1.12 are allowed, so typos fail the tests.
local METHODS = {}
local visible
for name in string.gmatch([[
	SetScript RegisterEvent SetWidth SetHeight SetPoint ClearAllPoints SetAllPoints SetFrameStrata SetAlpha
	SetMovable SetClampedToScreen StartMoving StopMovingOrSizing EnableMouse RegisterForDrag RegisterForClicks
	SetBackdrop SetBackdropColor SetBackdropBorderColor SetID SetText SetTextColor SetJustifyH SetFont
	SetTexture SetTexCoord SetVertexColor SetBlendMode Disable Enable SetFrameLevel SetNormalTexture
	SetPushedTexture SetHighlightTexture SetDisabledTexture SetCheckedTexture SetFontString SetOwner]], '%S+') do
	METHODS[name] = function() end
end
-- Textures and fontstrings are regions: they have no scripts, like in the client.
local FRAME_ONLY = { SetScript = true, GetScript = true, RegisterForDrag = true, RegisterEvent = true,
	EnableMouse = true, RegisterForClicks = true }
local frames, objects = {}, {}
function METHODS:SetScript(name, handler) self.scripts[name] = handler end
function METHODS:GetScript(name) return self.scripts[name] end
function METHODS:RegisterEvent(name) self.events[name] = true end
-- Showing a frame refreshes the visibility of everything under it.
local function refresh(frame)
	frame.stale = nil
	if frame.children then for _, child in ipairs(frame.children) do refresh(child) end end
end
function METHODS:Show() self.shown = true; refresh(self) end
function METHODS:Hide() self.shown = false; self.stale = nil end
function METHODS:IsShown() return self.shown end
function METHODS:IsVisible() if self.stale then return nil end return visible(self) end
function METHODS:GetParent() return self.parent end
function METHODS:GetID() return self.id end
function METHODS:SetID(id) self.id = id end
function METHODS:SetText(text) self.text_value = text end
function METHODS:SetBackdrop(backdrop) self.backdrop = backdrop end
function METHODS:GetFrameLevel() return self.level or 1 end
function METHODS:SetFrameLevel(level) self.level = level end
function METHODS:SetWidth(width) self.width = width end
function METHODS:SetHeight(height) self.height = height end
function METHODS:GetWidth() return self.width or 100 end
function METHODS:GetHeight() return self.height or 100 end
function METHODS:SetFrameStrata(strata) self.strata = strata end
function METHODS:SetChecked(value) self.checked = value end
function METHODS:GetChecked() return self.checked end
function METHODS:IsUserPlaced() return self.user_placed or false end
function METHODS:SetUserPlaced(value) self.user_placed = value and true or false end
function METHODS:GetFrameStrata() return self.strata or 'MEDIUM' end
function METHODS:GetEffectiveScale() return 1 end
function METHODS:GetObjectType() return self.kind end
local KINDS = { Button = true, CheckButton = true, Slider = true, ScrollFrame = true, Frame = true }
function METHODS:IsObjectType(kind)
	return self.kind == kind or kind == 'Frame' and KINDS[self.kind] or kind == 'Region' or kind == 'Object' or false
end
function METHODS:GetCenter()
	if self.center then return self.center[1], self.center[2] end
end
-- wow.rect(frame, left, bottom, right, top) fixes the edges; without it they are unknown (nil).
function wow.rect(frame, left, bottom, right, top) frame.edges = { left, bottom, right, top } end
function METHODS:GetLeft() return self.edges and self.edges[1] end
function METHODS:GetBottom() return self.edges and self.edges[2] end
function METHODS:GetRight() return self.edges and self.edges[3] end
function METHODS:GetTop() return self.edges and self.edges[4] end
function METHODS:GetNumChildren() return table.getn(self.children) end
function METHODS:GetChildren() return unpack(self.children) end
-- An anchor is { point, relative frame, relative point, x, y }. A CENTER anchor on a frame with a
-- known centre also moves the simulated centre, so tests can read positions back.
function METHODS:SetPoint(point, a, b, c, d)
	assert(type(point) == 'string')
	local rel, relpoint, x, y
	if type(a) == 'number' then
		rel, relpoint, x, y = self.parent, point, a, b
	else
		rel, relpoint, x, y = a or self.parent, b or point, c, d
	end
	if type(rel) == 'string' then rel = _G[rel] end
	self.anchor = { point, rel, relpoint, x or 0, y or 0 }
	if point == 'CENTER' and relpoint == 'CENTER' and rel and rel.center then
		self.center = { rel.center[1] + (x or 0), rel.center[2] + (y or 0) }
	elseif point == 'CENTER' and relpoint == 'BOTTOMLEFT' and rel == UIParent then
		self.center = { x or 0, y or 0 }
	end
end
function METHODS:ClearAllPoints() self.anchor = nil end
function METHODS:SetAllPoints() self.anchor = nil end
function METHODS:GetNumPoints() return self.anchor and 1 or 0 end
function METHODS:GetPoint()
	if self.anchor then return unpack(self.anchor, 1, 5) end
end
local function detach(frame)
	local parent = frame.parent
	if not parent or not parent.children then return end
	for i, child in ipairs(parent.children) do
		if child == frame then table.remove(parent.children, i); return end
	end
end
function METHODS:SetParent(parent)
	-- Confirmed in the game (2026-12-21): a shown frame that was invisible because its parent was hidden
	-- stays invisible after moving to a visible parent, until it is hidden and shown again.
	if self.shown and not visible(self) then self.stale = true end
	detach(self)
	self.parent = parent
	if parent and parent.children then table.insert(parent.children, self) end
	-- The 1.12 client re-derives strata and level from the new parent.
	if parent and parent.children and not rawget(self, 'region') then
		self.strata = parent.strata or 'MEDIUM'; self.level = (parent.level or 0) + 1
	end
end
function METHODS:GetName() return self.global_name end

local function object(parent)
	local result = setmetatable({ scripts = {}, events = {}, shown = true, parent = parent, children = {} }, {
		__index = function(_, key)
			if rawget(_, 'region') and FRAME_ONLY[key] then return nil end
			if METHODS[key] then return METHODS[key] end
			if string.find(key, '^[A-Z]') then error('not a known 1.12 method: ' .. key, 2) end
		end,
	})
	table.insert(objects, result)
	return result
end
local function region(parent)
	local result = object(parent)
	result.region = true
	return result
end
function METHODS:CreateTexture() return region(self) end
function METHODS:CreateFontString() return region(self) end
-- Templates only add the named children the addon reads back: UICheckButtonTemplate has <name>Text,
-- UIDropDownMenuTemplate has <name>Text and <name>Button.
local TEMPLATE_CHILDREN = { UICheckButtonTemplate = { 'Text' }, UIDropDownMenuTemplate = { 'Text', 'Button' },
	FauxScrollFrameTemplate = { 'ScrollBar' } }
function CreateFrame(kind, name, parent, template)
	local frame = object(parent)
	frame.kind = kind
	table.insert(frames, frame)
	if parent then table.insert(parent.children, frame) end
	if name then _G[name] = frame; frame.global_name = name end
	if name and template then
		for _, suffix in ipairs(TEMPLATE_CHILDREN[template] or {}) do
			_G[name .. suffix] = suffix == 'Text' and region(frame) or object(frame)
		end
	end
	return frame
end

function visible(frame)
	while frame do
		if not frame.shown then return false end
		frame = frame.parent
	end
	return true
end
function wow.call(frame, name)
	local previous = this
	this = frame
	frame.scripts[name]()
	this = previous
end
function wow.fire(name, value)
	event, arg1 = name, value
	for _, frame in ipairs(frames) do
		if frame.events[name] and frame.scripts.OnEvent then wow.call(frame, 'OnEvent') end
	end
end
-- OnUpdate gets the time since the last call in arg1, in 0.1 second steps.
function wow.run(seconds)
	for _ = 1, math.floor(seconds * 10 + .5) do
		wow.now = wow.now + .1
		wow.clock = wow.clock + .1
		for _, frame in ipairs(frames) do
			if frame.scripts.OnUpdate and visible(frame) then
				arg1 = .1
				wow.call(frame, 'OnUpdate')
			end
		end
	end
end

function wow.button_named(name) return _G[name] end
-- 'row,column' of a frame in the panel grid, from its TOPLEFT anchor (8 px padding, 34 px cells).
function wow.cell_of(name)
	local a = _G[name].anchor
	if not a or a[1] ~= 'TOPLEFT' or a[2] ~= IconHubPanel then return nil end
	return math.floor((-a[5] - 8) / 34 + 1.5) .. ',' .. math.floor((a[4] - 8) / 34 + 1.5)
end

DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) table.insert(wow.chat, msg) end }
function wow.count_chat(text)
	local n = 0
	for _, line in ipairs(wow.chat) do if line == text then n = n + 1 end end
	return n
end

-- GameTooltip with only the 1.12 methods the addon uses; wow.tooltip_has(text) looks for a line.
wow.tooltip = { lines = {}, shown = false }
GameTooltip = {
	SetOwner = function(_, owner, anchor) wow.tooltip = { lines = {}, shown = false, owner = owner, anchor = anchor } end,
	SetText = function(_, text) table.insert(wow.tooltip.lines, text) end,
	AddLine = function(_, text) table.insert(wow.tooltip.lines, text) end,
	Show = function() wow.tooltip.shown = true end,
	Hide = function() wow.tooltip.shown = false end,
}
function wow.tooltip_has(text)
	if not wow.tooltip.shown then return false end
	for _, line in ipairs(wow.tooltip.lines) do if line == text then return true end end
	return false
end
function ReloadUI() wow.reloads = (wow.reloads or 0) + 1 end

-- Pick mode reads these: the frame under the cursor and whether Ctrl is held.
function GetMouseFocus() return wow.mouse_focus end
function IsControlKeyDown() return wow.ctrl and 1 or nil end

-- The drop down helpers (1.12 argument order). Initialize runs the init function at once;
-- wow.menu lists what it added, as the info tables.
function UIDropDownMenu_Initialize(frame, init) wow.menu = {}; init() end
function UIDropDownMenu_AddButton(info) table.insert(wow.menu, info) end
function UIDropDownMenu_SetText(text, frame) frame.dropdown_text = text end
function UIDropDownMenu_SetWidth(width, frame) frame.width = width end

-- FauxScrollFrame helpers (1.12 signatures). OnVerticalScroll reads this and arg1 like the client:
-- the scroll value in pixels becomes the offset in rows.
function FauxScrollFrame_Update(frame, items, shown, step)
	-- Like UIPanelTemplates.lua: nothing happens (no range, no bar) while the frame isn't visible,
	-- and the offset is never clamped here.
	if not frame:IsVisible() then return end
	frame.range = items > shown and (items - shown) * step or 0
	return items > shown
end
function FauxScrollFrame_GetOffset(frame) return frame.offset or 0 end
function FauxScrollFrame_OnVerticalScroll(step, update)
	this.offset = math.floor(arg1 / step + .5)
	update()
end

function GetScreenWidth() return 1600 end
function GetScreenHeight() return 1200 end

-- The cursor, in screen pixels (every scale is 1).
local cursor = { MINIMAP_X, MINIMAP_Y }
function GetCursorPosition() return cursor[1], cursor[2] end
function wow.cursor_xy(x, y) cursor = { x, y } end
function wow.cursor_at(angle, distance)
	local radians = math.rad(angle)
	cursor = { MINIMAP_X + distance * math.cos(radians), MINIMAP_Y + distance * math.sin(radians) }
end

-- Places a frame on the edge of a circle around the minimap centre, anchored like an addon would.
local function place_on_circle(frame, parent, angle, distance)
	local radians = math.rad(angle)
	local cx, cy = MINIMAP_X + distance * math.cos(radians), MINIMAP_Y + distance * math.sin(radians)
	local pc = parent.center or { MINIMAP_X, MINIMAP_Y }
	frame:SetPoint('CENTER', parent, 'CENTER', cx - pc[1], cy - pc[2])
	frame.center = { cx, cy }
end
-- The check button whose label text is `label`.
function wow.check_named(label)
	for _, frame in ipairs(frames) do
		local text = frame.global_name and _G[frame.global_name .. 'Text']
		if frame.kind == 'CheckButton' and text and text.text_value == label then return frame end
	end
	error('no check button labelled ' .. label)
end
-- An addon-style minimap button.
function wow.button(name, angle, options)
	options = options or {}
	local button = CreateFrame('Button', name, options.parent or Minimap)
	button:SetWidth(options.size or 31); button:SetHeight(options.size or 31)
	place_on_circle(button, button.parent, angle, options.distance or 80)
	button.clicks = 0
	button.user_placed = options.user_placed
	button:SetScript('OnClick', function() this.clicks = this.clicks + 1 end)
	if options.drags then
		button.drag_starts, button.drag_stops = 0, 0
		button:SetScript('OnDragStart', function() this.drag_starts = this.drag_starts + 1 end)
		button:SetScript('OnDragStop', function() this.drag_stops = this.drag_stops + 1 end)
	end
	return button
end

-- The frames the client always has around the minimap.
local NEVER_ON_MINIMAP = { 'MiniMapTrackingFrame', 'MinimapZoomIn', 'MinimapZoomOut', 'MinimapPing' }
local NEVER_ON_CLUSTER = { 'GameTimeFrame', 'MinimapZoneTextButton', 'MinimapToggleButton', 'MinimapBorder',
	'MinimapBorderTop', 'MinimapBackdrop', 'MiniMapWorldMapButton' }
local function build_client()
	UIParent = object()
	UIParent.kind = 'Frame'
	-- The screen is 1600 x 1200. Like the real client (UI scale 0.9 on a 1920x1080 screen: GetWidth 1365,
	-- GetRight 1517), UIParent:GetWidth/GetHeight report less than that; GetScreenWidth/Height are right.
	UIParent.width, UIParent.height, UIParent.center = 1440, 1080, { 800, 600 }
	WorldFrame = object()
	MinimapCluster = CreateFrame('Frame', 'MinimapCluster', UIParent)
	Minimap = CreateFrame('Frame', 'Minimap', MinimapCluster)
	for _, frame in ipairs { MinimapCluster, Minimap } do frame.center = { MINIMAP_X, MINIMAP_Y } end
	MinimapCluster.width, MinimapCluster.height = 190, 190
	Minimap.width, Minimap.height = 140, 140
	local angle = 20
	for _, list in ipairs { { NEVER_ON_MINIMAP, Minimap }, { NEVER_ON_CLUSTER, MinimapCluster } } do
		for _, name in ipairs(list[1]) do
			local frame = CreateFrame('Button', name, list[2])
			frame.width, frame.height = 30, 30
			place_on_circle(frame, list[2], angle, 78)
			angle = angle + 25
		end
	end
	-- ShaguTweaks' clock: a frame named 'Clock' on the minimap, kept in the global MinimapClock.
	MinimapClock = CreateFrame('Frame', 'Clock', Minimap)
	MinimapClock.width, MinimapClock.height = 40, 14
	place_on_circle(MinimapClock, Minimap, 270, 70)
	-- Game icons: both hidden until the game shows them.
	for _, name in ipairs { 'MiniMapBattlefieldFrame', 'MiniMapMailFrame' } do
		local frame = CreateFrame('Button', name, MinimapCluster)
		frame.width, frame.height = 33, 33
		place_on_circle(frame, MinimapCluster, angle, 78)
		frame.shown = false
		angle = angle + 25
	end
	-- Like ShaguTweaks' square border: unnamed, as big as the map, same centre.
	local border = CreateFrame('Frame', nil, Minimap)
	border.width, border.height = 140, 140
	border:SetPoint('CENTER', Minimap, 'CENTER', 0, 0)
end
-- Every global that exists now belongs to the client; reload drops the rest (except the saved variables).
local baseline = {}
for key in pairs(_G) do baseline[key] = true end
baseline.IconHubDB = true
-- Plain Lua tables the client owns; they are emptied again at a reload.
local RESET_TABLES = { 'UISpecialFrames', 'SlashCmdList' }
for _, name in ipairs(RESET_TABLES) do _G[name] = {}; baseline[name] = true end

build_client()

function wow.start(options)
	options = options or {}
	-- The saved variables belong to the test; the addon only fills what is missing.
	if options.db then IconHubDB = options.db end
	local toc = assert(io.open('IconHub.toc'))
	for line in toc:lines() do
		if string.find(line, '^[^#].*%.lua') then assert(loadfile((string.gsub(line, '%s+$', ''))))() end
	end
	toc:close()
	wow.fire('ADDON_LOADED', 'IconHub')
	wow.fire('PLAYER_LOGIN')
	wow.fire('PLAYER_ENTERING_WORLD')
	wow.run(1)
end

-- Like /reload: the saved variables stay, every frame and global the addon made is gone.
function wow.reload()
	local saved = IconHubDB
	for key in pairs(_G) do
		if not baseline[key] then _G[key] = nil end
	end
	for _, name in ipairs(RESET_TABLES) do _G[name] = {} end
	frames, objects = {}, {}
	build_client()
	IconHubDB = saved
	wow.chat = {}
	wow.start()
end

return wow
