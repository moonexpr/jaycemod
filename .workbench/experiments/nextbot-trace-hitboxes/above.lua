-- Hits on the bot player's hitboxes outside its collision box (above its top or beyond its sides),
-- and whether the binding's trace (mask ABOVE_MASK) agrees with util.TraceLine (MASK_SHOT) on each.
local E = nextbot2.engine
local b = TP.Targets.bot
local p = b:GetPos ()
local mins, maxs = b:OBBMins (), b:OBBMaxs ()
local outside, agree, highest, widest = 0, 0, -1, 0
for h = 0, 90, 1 do
	for off = -40, 40, 2 do
		for _, axis in ipairs ({ { Vector (1, 0, 0), Vector (0, 1, 0) }, { Vector (0, 1, 0), Vector (1, 0, 0) } }) do
			local base = p + Vector (0, 0, h) + axis [2] * off
			local from, to = base - axis [1] * 60, base + axis [1] * 60
			local u = util.TraceLine ({ start = from, endpos = to, mask = MASK_SHOT })
			local f, hit = E.TraceLine (from, to, nil, ABOVE_MASK or MASK_SHOT)
			if u.Entity == b then
				local l = u.HitPos - p
				highest = math.max (highest, l.z)
				widest = math.max (widest, math.abs (l.x), math.abs (l.y))
				if l.z > maxs.z + 0.1 or math.abs (l.x) > maxs.x + 0.1 or math.abs (l.y) > maxs.y + 0.1 then
					outside = outside + 1
					if math.abs (f - u.Fraction) <= 0.0005 and hit == b then agree = agree + 1 end
				end
			end
		end
	end
end
return string.format (
	"model %s box %s..%s, highest hit %.2f widest %.2f, hits outside the box %d, binding agrees on %d",
	b:GetModel (), tostring (mins), tostring (maxs), highest, widest, outside, agree
)
