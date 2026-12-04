-- Rays near each target, across and along it, util.TraceLine (mask) against the binding's trace
-- with `bindMask`: how many differ, and the first that does. Run after probe.lua's TP.Spawn.
local E = nextbot2.engine
local mask, bindMask = SWEEP_MASK, SWEEP_BIND_MASK
local out = {}
for _, name in ipairs (SWEEP_NAMES or { "bot", "pathfollower", "kleiner", "kleiner_wide" }) do
	local t = TP.Targets [name]
	local p = t:GetPos ()
	local n, bad, hits, ex = 0, 0, 0, nil
	for _, axis in ipairs ({ { Vector (1, 0, 0), Vector (0, 1, 0) }, { Vector (0, 1, 0), Vector (1, 0, 0) } }) do
		for h = 2, SWEEP_TOP or 78, 4 do
			for off = -48, 48, 2 do
				local base = p + Vector (0, 0, h) + axis [2] * off
				local from, to = base - axis [1] * 60, base + axis [1] * 60
				local u = util.TraceLine ({ start = from, endpos = to, mask = mask })
				local f, hit, _, endPos = E.TraceLine (from, to, nil, bindMask)
				n = n + 1
				if u.Entity == t then hits = hits + 1 end
				if math.abs (f - u.Fraction) > 0.0005 or (hit or NULL) ~= u.Entity or endPos:Distance (u.HitPos) > 0.01 then
					bad = bad + 1
					ex = ex or string.format ("h %d off %d util %.4f %s bind %.4f %s", h, off, u.Fraction, tostring (u.Entity), f, tostring (hit))
				end
			end
		end
	end
	out [#out + 1] = name .. " rays " .. n .. " hit " .. hits .. " differ " .. bad .. " " .. tostring (ex)
end
return table.concat (out, "\n")
