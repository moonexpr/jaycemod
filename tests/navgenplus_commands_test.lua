-- NavGen+'s console commands (navgenplus.commands): mp_nav_generate and the rest, each with help,
-- each refused to whoever the host's Allowed refuses, each telling its caller what it did.
local T = dofile ("tests/harness.lua")

local function load (t)
	local s = { commands = {}, help = {}, calls = {}, printed = {} }
	local env = setmetatable (
		{
			concommand =
			{
				Add = function (name, fn, _, help)
					s.commands [name], s.help [name] = fn, help
				end
			},
			IsValid = function (x) return x ~= nil end,
			print = function (...) s.printed [#s.printed + 1] = table.concat ({ ... }, " ") end,
			navmesh =
			{
				IsLoaded = function () return t.areas ~= nil end,
				GetNavAreaCount = function () return t.areas or 0 end,
				IsGenerating = function () return false end
			},
			game = { GetMap = function () return "cp_steel" end }
		}, { __index = _G })
	-- a fake of navgenplus.mesh (the server's alone, which the harness does not load): the commands
	-- reach the pipeline through it alone
	local mesh = navgenplus.mesh or {}
	navgenplus.mesh = mesh
	for _, name in ipairs ({ "Generate", "RebuildLadders", "Smooth", "RepairStairs", "Bridge" }) do
		mesh [name] = function (...) s.calls [#s.calls + 1] = name return true end
	end
	mesh.Usable = function () return t.areas ~= nil and t.areas > 0 end
	mesh.Smoothed = function () return t.smoothed == true end
	mesh.UnderWay = function () return false end
	mesh.Tell = function (ply, text) if ply then ply.said [#ply.said + 1] = text else s.printed [#s.printed + 1] = text end end
	mesh.Allowed = function (ply, what)
		if t.refuse then
			mesh.Tell (ply, "Navigation mesh: you may not " .. what)
			return false
		end
		return true
	end
	setfenv (assert (loadfile (T.File ("navgenplus/commands.lua"))), env) ()
	return s
end

local function Player () return { said = {} } end

local COMMANDS = { "mp_nav_generate", "mp_nav_ladders", "mp_nav_smooth", "mp_nav_stairs", "mp_nav_bridge", "mp_nav_status" }

T.test ("each command is registered with help, and ALL names them", function ()
	local s = load ({})
	for _, name in ipairs (COMMANDS) do
		T.eq (type (s.commands [name]), "function", name)
		T.eq (#s.help [name] > 20,      true,       name .. " explained")
	end
	T.eq (#navgenplus.commands.ALL, #COMMANDS)
end)

T.test ("the repairs run on command, and tell their caller", function ()
	local s = load ({ areas = 10 })
	local ply = Player ()
	s.commands.mp_nav_smooth (ply)
	s.commands.mp_nav_stairs (ply)
	s.commands.mp_nav_bridge (ply)
	T.eq (table.concat (s.calls, ","), "Smooth,RepairStairs,Bridge")
	T.eq (#ply.said, 3, "each told")
	T.eq (#s.calls, 3)
end)

T.test ("mp_nav_generate and mp_nav_ladders are the pipeline's own, which judge the caller", function ()
	local s = load ({ areas = 10 })
	s.commands.mp_nav_generate (nil)
	s.commands.mp_nav_ladders (nil)
	T.eq (table.concat (s.calls, ","), "Generate,RebuildLadders")
end)

T.test ("one the host refuses is told, and nothing runs", function ()
	local s = load ({ areas = 10, refuse = true })
	local ply = Player ()
	s.commands.mp_nav_smooth (ply)
	s.commands.mp_nav_bridge (ply)
	s.commands.mp_nav_status (ply)
	T.eq (#s.calls,  0)
	T.eq (#ply.said, 3)
	T.eq (ply.said [1]:find ("may not") ~= nil, true, ply.said [1])
end)

T.test ("a repair asked of a map with no mesh is refused, naming mp_nav_generate", function ()
	local s = load ({})
	local ply = Player ()
	s.commands.mp_nav_smooth (ply)
	T.eq (#s.calls, 0)
	T.eq (ply.said [1]:find ("mp_nav_generate", 1, true) ~= nil, true, ply.said [1])
end)

T.test ("mp_nav_status says what stands: the map, its areas, whether smoothed", function ()
	local s = load ({ areas = 2133, smoothed = true })
	local ply = Player ()
	s.commands.mp_nav_status (ply)
	local said = table.concat (ply.said, "\n")
	T.eq (said:find ("cp_steel", 1, true) ~= nil, true, said)
	T.eq (said:find ("2133", 1, true) ~= nil,     true, said)
	T.eq (said:find ("smoothed", 1, true) ~= nil, true, said)
	local none = load ({})
	local console = Player ()
	none.commands.mp_nav_status (console)
	T.eq (table.concat (console.said, "\n"):find ("no navigation mesh", 1, true) ~= nil, true, table.concat (console.said, "\n"))
end)

T.finish ()
