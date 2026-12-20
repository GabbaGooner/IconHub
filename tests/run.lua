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
