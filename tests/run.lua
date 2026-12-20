-- Offline tests. Run from the addon folder: lua tests/run.lua
-- Every test starts a fresh copy of the addon in its own Lua process.
local tests, order = {}, {}
local function test(name, run) tests[name] = run; table.insert(order, name) end

local wow
local function start(options)
	wow = dofile('tests/wow.lua')
	wow.start(options or {})
end
local function equal(actual, expected)
	if actual ~= expected then
		error('expected "' .. tostring(expected) .. '", got "' .. tostring(actual) .. '"', 2)
	end
end
local function near(a, b)
	if not a or math.abs(a - b) > .001 then error('expected ' .. tostring(b) .. ', got ' .. tostring(a), 2) end
end
-- Anchors are compared by contents: restoring one builds a new table.
local function same_anchor(a, b)
	if a == b then return true end
	if not a or not b then return false end
	for i = 1, 5 do
		if a[i] ~= b[i] then return false end
	end
	return true
end

test('loads and fills the defaults', function()
	start()
	equal(IconHubDB.hub_angle, 200)
	equal(IconHubDB.shape, 'auto')
	equal(type(IconHubDB.pins), 'table')
end)
test('keeps saved values over a reload', function()
	start()
	IconHubDB.hub_angle = 90
	wow.reload()
	equal(IconHubDB.hub_angle, 90)
end)
test('after runs once at the right time', function()
	start()
	local n = 0
	IconHub.after(2, function() n = n + 1 end)
	wow.run(1.9); equal(n, 0)
	wow.run(0.2); equal(n, 1)
	wow.run(5); equal(n, 1)
end)

test('angles go counterclockwise from the right', function()
	start()
	near(IconHub.angle_of(1, 0), 0); near(IconHub.angle_of(0, 1), 90)
	near(IconHub.angle_of(-1, 0), 180); near(IconHub.angle_of(0, -1), 270)
end)
test('round edge is a circle of radius 80', function()
	start()
	local x, y = IconHub.edge_offset(45, 'round')
	near(x, 56.5685); near(y, 56.5685)
end)
test('square edge reaches the corner', function()
	start()
	local x, y = IconHub.edge_offset(45, 'square')
	near(x, 80); near(y, 80)
	x, y = IconHub.edge_offset(0, 'square')
	near(x, 80); near(y, 0)
end)
test('shape: setting, then GetMinimapShape, then ShaguTweaks, then round', function()
	start(); equal(IconHub.shape(), 'round')
	ShaguTweaks_config = { ['MiniMap Square'] = 1 }; equal(IconHub.shape(), 'square')
	GetMinimapShape = function() return 'ROUND' end; equal(IconHub.shape(), 'round')
	IconHubDB.shape = 'square'; equal(IconHub.shape(), 'square')
end)

local function names(list) local r = {} for _, f in ipairs(list) do tinsert(r, f:GetName() or '?') end return table.concat(r, ',') end
test('finds addon buttons on the edge, sorted', function()
	start(); wow.button('ZedButton', 10); wow.button('AlphaButton', 100)
	equal(names(IconHub.candidates()), 'AlphaButton,ZedButton')
end)
test('skips game frames, pins inside the map and the square border', function()
	start(); wow.button('QuestPin', 30, { distance = 20 })
	equal(names(IconHub.candidates()), '')
end)
test('finds a button on UIParent placed at the edge', function()
	start(); wow.button('LooseButton', 300, { parent = UIParent })
	equal(names(IconHub.candidates()), 'LooseButton')
end)
test('ignored names are skipped, added names are found anywhere', function()
	start(); wow.button('A', 10); wow.button('Far', 10, { distance = 400 })
	IconHubDB.ignored.A = true; IconHubDB.added.Far = true
	equal(names(IconHub.candidates()), 'Far')
end)
test('unnamed buttons are found too', function()
	start(); wow.button(nil, 10)
	equal(table.getn(IconHub.candidates()), 1)
end)

test('NEVER wins over names added by hand', function()
	start(); IconHubDB.added.MiniMapTrackingFrame = true
	equal(names(IconHub.candidates()), '')
end)

test('a collected button ignores its addon moving it', function()
	start(); local b = wow.button('PfLike', 10); IconHub.scan()
	local before = b.anchor
	b:ClearAllPoints(); b:SetPoint('CENTER', Minimap, 'CENTER', 0, 0)
	equal(same_anchor(b.anchor, before), true)
end)
test('release restores position and the addon drag scripts', function()
	start(); local b = wow.button('Dragger', 10, { drags = true })
	local start_script, anchor = b:GetScript('OnDragStart'), b.anchor
	IconHub.scan(); IconHub.release(b)
	equal(b:GetScript('OnDragStart'), start_script); equal(same_anchor(b.anchor, anchor), true)
	b:SetPoint('CENTER', Minimap, 'CENTER', 1, 2); equal(b.anchor[4], 1)
end)
test('clicks still reach the addon', function()
	start(); local b = wow.button('Clicky', 10); IconHub.scan()
	wow.call(b, 'OnClick'); equal(b.clicks, 1)
end)
test('a button made after login is collected by the rescan', function()
	start(); wow.run(1); local b = wow.button('Late', 10)
	wow.run(10)
	equal(IconHub.state[b] ~= nil, true)
end)

test('the hub button sits on the edge at its saved angle', function()
	start()
	local x, y = IconHub.edge_offset(200, 'round')
	near(IconHubButton.center[1], 800 + x); near(IconHubButton.center[2], 600 + y)
end)
test('clicking the hub button opens and closes the panel', function()
	start(); equal(IconHubPanel:IsShown(), false)
	wow.call(IconHubButton, 'OnClick'); equal(IconHubPanel:IsShown(), true)
	wow.call(IconHubButton, 'OnClick'); equal(IconHubPanel:IsShown(), false)
end)
test('collected buttons fill the grid in order, five per row', function()
	start()
	for i = 1, 6 do wow.button('B' .. i, i * 10) end
	wow.call(IconHubButton, 'OnClick')
	equal(wow.button_named('B1'):GetParent(), IconHubPanel)
	equal(wow.cell_of('B6'), '2,1') -- row 2, column 1
end)
test('a button its addon hides leaves no gap', function()
	start()
	for i = 1, 3 do wow.button('B' .. i, i * 10) end
	wow.call(IconHubButton, 'OnClick'); B2:Hide(); wow.run(0.6)
	equal(wow.cell_of('B3'), '1,2')
end)
test('the hub button is never collected', function()
	start(); IconHub.scan(); equal(IconHub.state[IconHubButton], nil)
end)
test('a button hidden when collected and shown later stays in the closed panel', function()
	start(); local b = wow.button('Sleeper', 10); b:Hide(); IconHub.scan()
	b:Show()
	equal(b:GetParent(), IconHubPanel); equal(b:IsVisible(), false)
end)
test('collected buttons take the panel strata and give back their own', function()
	start(); local b = wow.button('Layered', 10); b:SetFrameStrata('LOW'); b:SetFrameLevel(3)
	IconHub.scan()
	equal(b:GetFrameStrata(), IconHubPanel:GetFrameStrata())
	equal(b:GetFrameLevel(), IconHubPanel:GetFrameLevel() + 2)
	IconHub.release(b)
	equal(b:GetFrameStrata(), 'LOW'); equal(b:GetFrameLevel(), 3)
end)

local function drag(frame, angle, distance)
	wow.call(frame, 'OnDragStart'); wow.cursor_at(angle, distance); wow.run(0.1); wow.call(frame, 'OnDragStop')
end
test('dragging a button to the edge pins it there and saves it', function()
	start(); local b = wow.button('Fav', 10); IconHub.scan()
	drag(b, 135, 75)
	near(IconHubDB.pins.Fav, 135); equal(b:GetParent(), Minimap)
	local x, y = IconHub.edge_offset(135, 'round'); near(b.center[1], 800 + x); near(b.center[2], 600 + y)
end)
test('dragging a pinned button away puts it back into the hub', function()
	start(); local b = wow.button('Fav', 10); IconHub.scan(); drag(b, 135, 75)
	drag(b, 135, 300)
	equal(IconHubDB.pins.Fav, nil); equal(b:GetParent(), IconHubPanel)
end)
test('pins come back after a reload', function()
	start(); wow.button('Fav', 10); IconHub.scan(); drag(Fav, 135, 75)
	wow.reload(); wow.button('Fav', 10); wow.run(11)
	equal(Fav:GetParent(), Minimap)
end)
test('pins are square on a square map', function()
	start(); IconHubDB.shape = 'square'; local b = wow.button('Fav', 10); IconHub.scan()
	drag(b, 45, 75)
	near(b.center[1], 880); near(b.center[2], 680)
end)
test('a saved pin for a missing addon causes no error and is kept', function()
	IconHubDB = { pins = { Gone = 90 }, game = { MiniMapMeetingStoneFrame = true } }
	start(); wow.run(11)
	equal(IconHubDB.pins.Gone, 90)
end)
test('an allowed battleground icon moves to its spot but keeps its own visibility', function()
	start(); IconHub.set_game('MiniMapBattlefieldFrame', true)
	local x, y = IconHub.edge_offset(175, 'round')
	near(MiniMapBattlefieldFrame.center[1], 800 + x)
	equal(MiniMapBattlefieldFrame:IsShown(), false)
	MiniMapBattlefieldFrame:Show(); equal(MiniMapBattlefieldFrame:IsShown(), true)
	equal(MiniMapBattlefieldFrame:GetParent(), Minimap)
end)
test('not allowing the battleground icon again puts it back', function()
	start(); local anchor = MiniMapBattlefieldFrame.anchor
	IconHub.set_game('MiniMapBattlefieldFrame', true); IconHub.set_game('MiniMapBattlefieldFrame', false)
	equal(same_anchor(MiniMapBattlefieldFrame.anchor, anchor), true)
end)
test('dragging the hub button along the edge saves its angle', function()
	start(); drag(IconHubButton, 30, 72); near(IconHubDB.hub_angle, 30)
end)

test('the open panel does not pull a dragged grid button back', function()
	start(); local b = wow.button('Fav', 10); IconHub.scan(); IconHub.toggle()
	wow.call(b, 'OnDragStart'); wow.cursor_at(135, 75); wow.run(0.6)
	equal(b:GetParent() == IconHubPanel, false); equal(b:GetFrameStrata(), 'TOOLTIP')
	wow.call(b, 'OnDragStop')
	near(IconHubDB.pins.Fav, 135); equal(b:GetParent(), Minimap)
end)
test('a drag whose frame gets hidden ends by itself', function()
	start(); IconHub.set_game('MiniMapBattlefieldFrame', true)
	local f = MiniMapBattlefieldFrame; f:Show()
	wow.call(f, 'OnDragStart'); wow.cursor_at(10, 300); wow.run(0.1); f:Hide(); wow.run(0.2)
	equal(f:GetParent(), Minimap)
	local x = IconHub.edge_offset(175, 'round'); near(f.center[1], 800 + x)
	local b = wow.button('Fav', 10); IconHub.scan(); drag(b, 135, 75)
	near(IconHubDB.pins.Fav, 135)
end)

if arg[1] then
	tests[arg[1]]()
	return
end
local failed = 0
for _, name in ipairs(order) do
	local pipe = io.popen(string.format('"%s" tests/run.lua "%s" 2>&1', arg[-1], name))
	local output = pipe:read('a')
	local ok = pipe:close()
	print((ok and 'ok    ' or 'FAIL  ') .. name)
	if not ok then failed = failed + 1; print(output) end
end
print(failed == 0 and #order .. ' tests passed' or failed .. ' of ' .. #order .. ' tests failed')
os.exit(failed == 0)
