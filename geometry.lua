-- Minimap edge geometry (pure math, Lua 5.0).
function IconHub.angle_of(dx, dy)
	local a = math.deg(math.atan2(dy, dx))
	if a < 0 then a = a + 360 end
	if a >= 360 then a = a - 360 end
	return a
end

function IconHub.edge_offset(angle, shape)
	local r = Minimap:GetWidth() / 2 + 10
	local c, s = math.cos(math.rad(angle)), math.sin(math.rad(angle))
	if shape == 'square' then
		local m = math.max(math.abs(c), math.abs(s))
		return r * c / m, r * s / m
	end
	return r * c, r * s
end

function IconHub.shape()
	local setting = IconHubDB.shape
	if setting and setting ~= 'auto' then return setting end
	if GetMinimapShape then
		if GetMinimapShape() == 'SQUARE' then return 'square' end
		return 'round'
	end
	if ShaguTweaks_config and ShaguTweaks_config['MiniMap Square'] == 1 then
		return 'square'
	end
	return 'round'
end

function IconHub.distance_from_minimap(frame)
	local fx, fy = frame:GetCenter()
	if not fx then return nil end
	local mx, my = Minimap:GetCenter()
	if not mx then return nil end
	local fs, ms = frame:GetEffectiveScale(), Minimap:GetEffectiveScale()
	local dx, dy = fx * fs - mx * ms, fy * fs - my * ms
	return math.sqrt(dx * dx + dy * dy)
end
