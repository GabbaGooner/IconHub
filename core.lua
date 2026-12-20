-- IconHub: collects addon buttons from the minimap edge into one hub.
IconHub = IconHub or {}

local DEFAULTS = {
	hub_angle = 200, -- degrees, 0 = right, counterclockwise
	pins = function() return {} end,
	ignored = function() return {} end,
	added = function() return {} end,
	game = function() return {} end,
	game_pos = function() return {} end,
	shape = 'auto',
}

local ready_list, ready = {}, false

-- Runs fn at PLAYER_LOGIN, after the DB is set. Later than that it runs at once.
function IconHub.on_ready(fn)
	if ready then fn() else table.insert(ready_list, fn) end
end

-- One OnUpdate frame drives every timer.
local timers, clock = {}, 0
local driver = CreateFrame('Frame')
driver:SetScript('OnUpdate', function()
	clock = clock + arg1
	local due = {}
	local i = 1
	while i <= table.getn(timers) do
		if timers[i].at <= clock + 0.000001 then
			table.insert(due, table.remove(timers, i))
		else
			i = i + 1
		end
	end
	for _, timer in ipairs(due) do timer.fn() end
end)

function IconHub.after(seconds, fn)
	table.insert(timers, { at = clock + seconds, fn = fn })
end

local function load_db()
	IconHubDB = IconHubDB or {}
	for key, default in pairs(DEFAULTS) do
		if IconHubDB[key] == nil then
			if type(default) == 'function' then IconHubDB[key] = default() else IconHubDB[key] = default end
		end
	end
	-- Change 1 briefly treated the server's battleground finder as a game icon; it is a hub button now.
	IconHubDB.game.TWMiniMapBattlefieldFrame = nil
	IconHubDB.game_pos.TWMiniMapBattlefieldFrame = nil
	IconHub.db = IconHubDB
end

local events = CreateFrame('Frame')
events:RegisterEvent('ADDON_LOADED')
events:RegisterEvent('PLAYER_LOGIN')
events:SetScript('OnEvent', function()
	if event == 'ADDON_LOADED' and arg1 == 'IconHub' then
		load_db()
	elseif event == 'PLAYER_LOGIN' then
		ready = true
		for _, fn in ipairs(ready_list) do fn() end
	end
end)
