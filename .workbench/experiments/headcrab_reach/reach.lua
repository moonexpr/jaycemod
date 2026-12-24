-- Which strike a level leap from each distance dead astern gives, by the reach rule as built.
-- Run from the repo root: luajit .workbench/experiments/headcrab_reach/reach.lua
-- The crab's own hull swept LATCH_RANGE ahead each tick (66 ticks, 800 gravity) against a TF2
-- body's box; a first contact from behind (by where the crab came from, Headcrab.ApproachPoint)
-- is a latch at any height, from elsewhere a bite. A leap is spent after LEAP_SECONDS.
local T = dofile ("tests/harness.lua")
local Headcrab = T.require ("includes.headcrab")
local BODY = gameplay.movement.TF2
local TICK, GRAVITY = 1 / 66, 800

local function Meets (start, way, reach, mins, maxs, box)
	local entry, exit = 0, 1
	for _, axis in ipairs ({ "x", "y", "z" }) do
		local low, high = box.pos [axis] + box.mins [axis] - maxs [axis], box.pos [axis] + box.maxs [axis] - mins [axis]
		local travel = way [axis] * reach
		if math.abs (travel) < 1e-12 then
			if start [axis] < low or start [axis] > high then return false end
		else
			local a, b = (low - start [axis]) / travel, (high - start [axis]) / travel
			if a > b then a, b = b, a end
			entry, exit = math.max (entry, a), math.min (exit, b)
			if entry > exit then return false end
		end
	end
	return true
end

local function Leap (distance, offset, pitch, victim)
	local pos = { x = -distance, y = offset, z = 0 }
	local aim = { x = math.cos (pitch), y = 0, z = math.sin (pitch) }
	local v = Headcrab.LeapVelocity (aim)
	v = { x = v.x, y = v.y, z = v.z }
	for tick = 1, math.floor (Headcrab.LEAP_SECONDS / TICK) do
		v.z = v.z - GRAVITY * TICK
		pos = { x = pos.x + v.x * TICK, y = pos.y + v.y * TICK, z = pos.z + v.z * TICK }
		local way = math.geometry.Normalize (v)
		if Meets (pos, way, Headcrab.LATCH_RANGE, Headcrab.BODY.hullMin, Headcrab.BODY.hullMax, victim) then
			local from = Headcrab.ApproachPoint (pos, v, Headcrab.APPROACH_BACK)
			local behind = Headcrab.IsBehind (victim.pos, { x = 1, y = 0, z = 0 }, from, Headcrab.BEHIND_DOT)
			return behind and "latch" or "bite", pos.z, pos.x
		end
		-- landed: the weapon swept this tick before its leap ended
		if pos.z <= 0 then return "nothing" end
	end
	return "nothing"
end

local function Victim (half, height, view)
	local mins, maxs = { x = -half, y = -half, z = 0 }, { x = half, y = half, z = height }
	return { pos = { x = 0, y = 0, z = 0 }, mins = mins, maxs = maxs, view = view, half = half }
end

local VICTIMS =
{
	{ "TF2 standing", Victim (BODY.hullMax.x, BODY.hullMax.z, BODY.view) },
	{ "TF2 crouched", Victim (BODY.duckHullMax.x, BODY.duckHullMax.z, BODY.duckView) },
	{ "GMod standing", Victim (16, 72, 64) },
	{ "GMod crouched", Victim (16, 36, 28) }
}
for _, entry in ipairs (VICTIMS) do
	local name, victim = entry [1], entry [2]
	local line, run, from = {}
	for distance = 28, 340, 2 do
		local outcome = Leap (distance, 0, 0, victim)
		if outcome ~= run then
			if run then line [#line + 1] = run .. " " .. from .. "-" .. (distance - 2) end
			run, from = outcome, distance
		end
	end
	line [#line + 1] = run .. " " .. from .. "-340"
	print (name .. ", level leap by distance: " .. table.concat (line, "; "))
	-- the adversary's grid (latch_probe.lua): level ground, dead astern, from the hulls touching to
	-- 400 units every 2, aimed from -40 to 88 degrees every 2
	local function Tally (lowPitch, highPitch, near, far)
		local tally, total = { latch = 0, bite = 0, nothing = 0 }, 0
		for distance = near, far, 2 do
			for degrees = lowPitch, highPitch, 2 do
				local outcome = Leap (distance, 0, math.rad (degrees), victim)
				tally [outcome] = tally [outcome] + 1
				total = total + 1
			end
		end
		return string.format ("latch %d of %d (%.1f%%), bite %d, nothing %d", tally.latch, total, 100 * tally.latch / total,
			tally.bite, tally.nothing)
	end
	local touching = victim.half + Headcrab.UNVERIFIED.HULL_HALF_WIDTH
	print ("   the probe's grid, touching..400 units, pitch -40..88: " .. Tally (-40, 88, touching, 400))
	print ("   in range, 100..200 units, pitch -10..20:             " .. Tally (-10, 20, 100, 200))
end

-- Where a leap from dead astern still bites, if any does: the contact's place, for the standing
-- TF2 body.
do
	local victim, shown = VICTIMS [1] [2], 0
	for distance = 36, 400, 2 do
		for degrees = -40, 88, 2 do
			local outcome, z, x = Leap (distance, 0, math.rad (degrees), victim)
			if outcome == "bite" and shown < 12 then
				shown = shown + 1
				print (string.format ("   bite from %d at pitch %d: crab at x %.1f, z %.1f", distance, degrees, x, z))
			end
		end
	end
end
