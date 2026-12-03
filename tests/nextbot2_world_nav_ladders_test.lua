-- nextbot2.world.nav_ladders: NextBot2's nav ladders, built from the map's func_simpleladders as
-- Valve's CNavMesh::BuildLadders builds them (GMod's generator makes none), once, then saved.
local T = dofile ("tests/harness.lua")
local Ladders = nextbot2.world.nav_ladders

local function V (x, y, z) return { x = x, y = y, z = z } end

-- ladder_crouch on dev_nb2_lake: 40 wide along x, 16 thin along y, against a wall at +y
local MINS, MAXS = V (1680, 3184, 0), V (1720, 3200, 256)

T.test ("a ladder faces along its thin axis, toward the side it is climbed from", function ()
	local spec = Ladders.Spec (MINS, MAXS, -1)
	T.eq (spec.normal.x, 0,    "not across x")
	T.eq (spec.normal.y, -1,   "out toward the climber, at -y")
	T.eq (spec.width,    40,   "its width, across it")
	T.eq (spec.bottom.z, 0,    "its foot")
	T.eq (spec.top.z,    256,  "its top")
	T.eq (spec.bottom.y, 3184, "on its climbed face")
	T.eq (spec.bottom.x, 1700, "centred across it")
end)

T.test ("the climbed side decides the face and the normal", function ()
	local spec = Ladders.Spec (MINS, MAXS, 1)
	T.eq (spec.normal.y, 1,    "out at +y")
	T.eq (spec.top.y,    3200, "on the +y face")
end)

T.test ("a ladder thin along x faces along x", function ()
	local spec = Ladders.Spec (V (0, 0, 0), V (16, 48, 128), 1)
	T.eq (spec.normal.x, 1,  "along x")
	T.eq (spec.width,    48, "across y")
	T.eq (spec.top.x,    16, "on its +x face")
end)

T.test ("a mark a nav ladder already stands at is not missing", function ()
	local marks = { { mins = MINS, maxs = MAXS, open = -1 }, { mins = V (0, 0, 0), maxs = V (16, 48, 128), open = 1 } }
	local existing = { { bottom = V (1700, 3184, 0) } }
	local missing = Ladders.Missing (marks, existing)
	T.eq (#missing,    1,         "one")
	T.eq (missing [1], marks [2], "the other")
end)

-- Ports that record what a build does.
local function Ports (areas)
	local made = { created = {}, connected = {}, saved = 0 }
	made.ports =
	{
		Create = function (spec)
			local ladder = { spec = spec, id = #made.created + 1 }
			made.created [#made.created + 1] = ladder
			return ladder
		end,
		AreaNear = function (pos) return areas (pos) end,
		Connect = function (ladder, area, role) made.connected [#made.connected + 1] = { ladder.id, area, role } end,
		Save = function () made.saved = made.saved + 1 end
	}
	return made
end

T.test ("a build makes each missing ladder, joins its foot and its top both ways, and saves once", function ()
	local made = Ports (function (pos) return pos.z < 100 and "floor" or "plateau" end)
	local marks = { { mins = MINS, maxs = MAXS, open = -1 } }
	T.eq (Ladders.Build (marks, {}, made.ports), 1, "one built")
	local roles = {}
	for _, joined in ipairs (made.connected) do roles [#roles + 1] = joined [3] .. ":" .. joined [2] end
	table.sort (roles)
	T.eq (table.concat (roles, " "), "bottom:floor top:plateau", "its foot on the floor, its top on the plateau")
	T.eq (made.saved,                1,                          "saved")
end)

T.test ("the top's area is the one beyond the ladder's top, off its face", function ()
	local asked
	local made = Ports (function (pos)
		if pos.z > 100 then asked = pos end
		return "area"
	end)
	Ladders.Build ({ { mins = MINS, maxs = MAXS, open = -1 } }, {}, made.ports)
	T.eq (asked.y > 3200, true, "past the wall, onto the plateau")
end)

T.test ("with none missing, a build makes nothing and saves nothing", function ()
	local made = Ports (function () return "area" end)
	local marks = { { mins = MINS, maxs = MAXS, open = -1 } }
	T.eq (Ladders.Build (marks, { { bottom = V (1700, 3184, 0) } }, made.ports), 0, "none")
	T.eq (made.saved,                                                            0, "nothing saved")
end)

T.test ("a ladder whose foot or top has no area near is not made", function ()
	local made = Ports (function (pos) return pos.z < 100 and "floor" or nil end)
	T.eq (Ladders.Build ({ { mins = MINS, maxs = MAXS, open = -1 } }, {}, made.ports), 0, "none")
	T.eq (#made.created,                                                               0, "nothing created")
	T.eq (made.saved,                                                                  0, "nothing saved")
end)

T.test ("a mark without a side is climbed from the side with an area at its foot", function ()
	-- floor at the foot on +y alone, the side tried second
	local made = Ports (function (pos)
		if pos.z < 100 then return pos.y > 3200 and "floor" or nil end
		return "top"
	end)
	T.eq (Ladders.Build ({ { mins = MINS, maxs = MAXS } }, {}, made.ports), 1, "built")
	T.eq (made.created [1].spec.normal.y,                                   1, "facing +y")
end)

-- GMod's own func_simpleladder (a built-in class: a Lua entity of the name never spawns), as
-- NextBot2 reads it: its Open keyvalue through EntityKeyValue, the build once the mesh has loaded
local function Installed (loadedAfter)
	local world = { hooks = {}, timers = {}, ensured = 0, checks = 0 }
	local hooks =
	{
		Add = function (name, id, fn) world.hooks [name] = fn end
	}
	local timers =
	{
		Create = function (id, delay, reps, fn) world.timers [id] = fn end,
		Remove = function (id) world.timers [id] = nil end
	}
	local saved = Ladders.Ensure
	Ladders.Ensure = function ()
		world.checks = world.checks + 1
		if world.checks <= loadedAfter then return nil end
		world.ensured = world.ensured + 1
		return 0
	end
	Ladders.Install (hooks, timers)
	world.Restore = function () Ladders.Ensure = saved end
	return world
end

local function Entity (class)
	return { GetClass = function () return class end }
end

T.test ("a func_simpleladder's Open is read whatever case its key comes in", function ()
	local world = Installed (0)
	for _, key in ipairs ({ "Open", "open", "OPEN" }) do
		local ent = Entity ("func_simpleladder")
		world.hooks.EntityKeyValue (ent, key, "-1")
		T.eq (Ladders.OpenOf (ent), -1, key)
	end
	world.Restore ()
end)

T.test ("only a func_simpleladder's Open is kept, and only 1 or -1", function ()
	local world = Installed (0)
	local door, odd = Entity ("func_door"), Entity ("func_simpleladder")
	world.hooks.EntityKeyValue (door, "Open", "1")
	world.hooks.EntityKeyValue (odd,  "Open", "2")
	T.eq (Ladders.OpenOf (door), nil, "not a ladder")
	T.eq (Ladders.OpenOf (odd),  nil, "not a side")
	world.Restore ()
end)

T.test ("a keyvalue hook answers nothing, so the entity's own keyvalue still applies", function ()
	local world = Installed (0)
	T.eq (world.hooks.EntityKeyValue (Entity ("func_simpleladder"), "Open", "-1"), nil, "nothing")
	world.Restore ()
end)

T.test ("the build waits for the mesh to load, then runs once", function ()
	local world = Installed (2)
	world.hooks.InitPostEntity ()
	T.eq (world.ensured, 0, "not loaded at InitPostEntity")
	local retry = world.timers ["nextbot2.world.nav_ladders"]
	T.eq (retry ~= nil, true, "retried")
	retry ()
	T.eq (world.ensured, 0, "still not loaded")
	retry ()
	T.eq (world.ensured,                               1,   "built once loaded")
	T.eq (world.timers ["nextbot2.world.nav_ladders"], nil, "and stops retrying")
	world.Restore ()
end)

T.test ("Ensure answers nil while no mesh is loaded, not 0", function ()
	local saved = navmesh
	navmesh = { IsLoaded = function () return false end }
	local ok, result = pcall (Ladders.Ensure)
	navmesh = saved
	T.eq (ok,     true, "no error")
	T.eq (result, nil,  "nothing known yet")
end)

T.finish ()
