-- math.trajectory: a body's flight under constant gravity, the curve it flies, and the reach of
-- the farthest such flight.
local T = dofile ("tests/harness.lua")
local Trajectory = math.trajectory

local GRAVITY = 800

local function Point (x, y, z) return { x = x, y = y, z = z } end

T.test ("a flight across the flat takes as long as its speed allows, up as gravity needs", function ()
	local flight = Trajectory.Flight (Point (0, 0, 0), Point (60, 80, 0), 50, 1000, GRAVITY)
	T.near (flight.duration, 2,   1e-9, "100 units at 50")
	T.near (flight.across,   50,  1e-9, "as fast across as its speed")
	T.near (flight.up,       800, 1e-9, "up enough to land level: g t / 2")
end)

T.test ("a flight onto a rise takes no less than its peak there", function ()
	local flight = Trajectory.Flight (Point (0, 0, 0), Point (10, 0, 100), 500, 1000, GRAVITY)
	T.near (flight.duration, 0.5, 1e-9, "sqrt (2 rise / g), not 10 units at 500")
	T.near (flight.up,       400, 1e-9, "it peaks as it lands")
end)

T.test ("no flight where it would fall short, cannot move, or goes nowhere", function ()
	T.eq (Trajectory.Flight (Point (0, 0, 0), Point (100, 0, 0), 50, 799, GRAVITY), nil, "too little launch")
	T.eq (Trajectory.Flight (Point (0, 0, 0), Point (100, 0, 0), 0, 1000, GRAVITY), nil, "no speed")
	T.eq (Trajectory.Flight (Point (5, 5, 5), Point (5, 5, 0), 50, 1000, GRAVITY),  nil, "straight down: no time")
end)

T.test ("the curve of a flight leaves from its start and lands on its end", function ()
	local from, to = Point (0, 0, 0), Point (60, 80, 20)
	local flight = Trajectory.Flight (from, to, 50, 1000, GRAVITY)
	local curve = Trajectory.New (from, to, flight, GRAVITY)
	local start, land = curve:At (0), curve:At (1)
	T.near (start.z, 0,  1e-9, "from")
	T.near (land.x,  60, 1e-9, "to: x")
	T.near (land.y,  80, 1e-9, "to: y")
	T.near (land.z,  20, 1e-6, "to: z")
	T.eq (curve:At (0.5).z > 20, true, "above both ends midway")
end)

T.test ("its reach is as far as the flight carries, landing at a rise; none above its apex", function ()
	T.near (Trajectory.Reach (100, 400, GRAVITY, 0), 100, 1e-9, "level: speed 2 launch / g")
	local apex = 400 * 400 / (2 * GRAVITY)
	T.near (Trajectory.Reach (100, 400, GRAVITY, apex), 50, 1e-6, "at its apex: speed launch / g")
	T.eq (Trajectory.Reach (100, 400, GRAVITY, apex + 1), nil, "above its apex")
	T.near (Trajectory.Reach (100, 400, GRAVITY, apex * (1 + 1e-12)), 50, 1e-6, "a hair above: rounding, the apex")
	T.eq (Trajectory.Reach (100, 400, GRAVITY, -100) > 100, true, "a drop carries farther")
end)

-- The Lua twin (the oracle) and the native one, which a server runs, give the same doubles:
-- across sprint-jump candidates (run speeds, a jump's launch, gaps, rises and drops), reaches
-- about the apex, and the curves of the flights.
-- (the Lua twin by its index's name, as the parity test reads it: the global is the native one
-- in the native pass)
local LUA = T.require (T.Published.module ["math.trajectory"])
local NATIVE = T.native ("foundation").math.trajectory

T.test ("the Lua and native twins agree exactly on flights, their curves and reaches", function ()
	local checked = 0
	for _, speed in ipairs ({ 0, 190, 300, 320.5, 520 }) do
		for _, height in ipairs ({ 18, 45, 72 }) do
			local launch = math.sqrt (2 * GRAVITY * height)
			for _, gap in ipairs ({ 0, 37.25, 96, 180, 260 }) do
				for _, rise in ipairs ({ -120, -8.5, 0, 16, 44.75, 90 }) do
					local from, to = Point (10, -20, 5), Point (10 + gap * 0.6, -20 + gap * 0.8, 5 + rise)
					local lua = LUA.Flight (from, to, speed, launch, GRAVITY)
					local native = NATIVE.Flight (from, to, speed, launch, GRAVITY)
					local what = string.format ("speed %s, height %s, gap %s, rise %s", speed, height, gap, rise)
					T.eq (native == nil, lua == nil, what .. ": a flight in both or neither")
					if lua then
						for _, field in ipairs ({ "duration", "across", "up" }) do
							T.eq (native [field], lua [field], what .. ": " .. field)
						end
						local luaCurve = LUA.New (from, to, lua, GRAVITY)
						local nativeCurve = NATIVE.New (from, to, native, GRAVITY)
						for step = 0, 8 do
							local a, b = luaCurve:At (step / 8), nativeCurve:At (step / 8)
							T.eq (b.x == a.x and b.y == a.y and b.z == a.z, true, what .. ": its curve at " .. step / 8)
						end
						checked = checked + 1
					end
					T.eq (NATIVE.Reach (speed, launch, GRAVITY, rise), LUA.Reach (speed, launch, GRAVITY, rise), what .. ": reach")
				end
			end
			local apex = launch * launch / (2 * GRAVITY)
			for _, rise in ipairs ({ apex, apex * (1 + 1e-12), apex * (1 + 1e-6) }) do
				T.eq (NATIVE.Reach (speed, launch, GRAVITY, rise), LUA.Reach (speed, launch, GRAVITY, rise), "reach about the apex")
			end
		end
	end
	T.eq (checked > 100, true, "many flights compared")
end)

T.finish ()
