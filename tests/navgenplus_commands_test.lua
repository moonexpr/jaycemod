-- NavGen+'s console commands: their catalog (sh_commands.lua), the server's registration of each
-- with what it does (commands.lua), refused to whoever the host's Allowed refuses and telling its
-- caller, and a client's copy of each for its console's autocomplete, sent to the server and run
-- there as that player (cl_commands.lua).
local T = dofile ("tests/harness.lua")

local function Env (s, t)
	return setmetatable (
		{
			concommand =
			{
				Add = function (name, fn, _, help)
					s.commands [name], s.help [name] = fn, help
				end
			},
			IsValid = function (x) return x ~= nil end,
			CurTime = function () return s.now end,
			print = function (...) s.printed [#s.printed + 1] = table.concat ({ ... }, " ") end,
			navmesh =
			{
				IsLoaded = function () return t.areas ~= nil end,
				GetNavAreaCount = function () return t.areas or 0 end,
				IsGenerating = function () return false end
			},
			game = { GetMap = function () return "cp_steel" end },
			util = { AddNetworkString = function (name) s.netStrings [#s.netStrings + 1] = name end },
			net =
			{
				Receive = function (name, fn) s.receivers [name] = fn end,
				ReadString = function () return table.remove (s.read, 1) end,
				Start = function (name) s.sent = { name } end,
				WriteString = function (text) s.sent [#s.sent + 1] = text end,
				SendToServer = function () s.sentToServer = s.sent end
			}
		}, { __index = _G })
end

local function Player () return { said = {} } end

-- The server's: the pipeline faked behind navgenplus.mesh, which the commands alone reach it through.
local function load (t)
	local s = { commands = {}, help = {}, calls = {}, printed = {}, netStrings = {}, receivers = {}, read = {}, now = 0 }
	local env = Env (s, t)
	local mesh = navgenplus.mesh or {}
	navgenplus.mesh = mesh
	for _, name in ipairs ({ "GenerateMesh", "RebuildLadders", "SmoothMesh", "RepairStairs", "BridgeGaps" }) do
		mesh [name] = function (...) s.calls [#s.calls + 1] = name return true end
	end
	mesh.MeshUsable = function () return t.areas ~= nil and t.areas > 0 end
	mesh.MeshSmoothed = function () return t.smoothed == true end
	mesh.UnderWay = function () return false end
	mesh.TellPlayer = function (ply, text) if ply then ply.said [#ply.said + 1] = text else s.printed [#s.printed + 1] = text end end
	mesh.PlayerAllowed = function (ply, what)
		if t.refuse then
			mesh.TellPlayer (ply, "Navigation mesh: you may not " .. what)
			return false
		end
		return true
	end
	env.SERVER, env.CLIENT = true, false
	setfenv (assert (loadfile (T.File ("navgenplus/sh_commands.lua"))), env) ()
	setfenv (assert (loadfile (T.File ("navgenplus/commands.lua"))), env) ()
	return s
end

-- A client's: the catalog and its own copies.
local function loadClient ()
	local s = { commands = {}, help = {} }
	local env = Env (s, {})
	env.SERVER, env.CLIENT = false, true
	setfenv (assert (loadfile (T.File ("navgenplus/sh_commands.lua"))), env) ()
	setfenv (assert (loadfile (T.File ("navgenplus/cl_commands.lua"))), env) ()
	return s
end

local COMMANDS = { "mp_nav_generate", "mp_nav_ladders", "mp_nav_smooth", "mp_nav_stairs", "mp_nav_bridge", "mp_nav_status" }

T.test ("the server registers each catalogued command with help, and ALL names them", function ()
	local s = load ({})
	for _, name in ipairs (COMMANDS) do
		T.eq (type (s.commands [name]), "function", name)
		T.eq (#s.help [name] > 20,      true,       name .. " explained")
	end
	T.eq (#navgenplus.commands.ALL,     #COMMANDS)
	T.eq (#navgenplus.commands.CATALOG, #COMMANDS)
end)

T.test ("the repairs run on command, and tell their caller", function ()
	local s = load ({ areas = 10 })
	local ply = Player ()
	s.commands.mp_nav_smooth (ply)
	s.commands.mp_nav_stairs (ply)
	s.commands.mp_nav_bridge (ply)
	T.eq (table.concat (s.calls, ","), "SmoothMesh,RepairStairs,BridgeGaps")
	T.eq (#ply.said, 3, "each told")
end)

T.test ("mp_nav_generate and mp_nav_ladders are the pipeline's own, which judge the caller", function ()
	local s = load ({ areas = 10 })
	s.commands.mp_nav_generate (nil)
	s.commands.mp_nav_ladders (nil)
	T.eq (table.concat (s.calls, ","), "GenerateMesh,RebuildLadders")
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

-- A client's console autocompletes only commands the client knows.
T.test ("a client registers each command too, with its help, and typing one sends it to the server", function ()
	local c = loadClient ()
	for _, name in ipairs (COMMANDS) do
		T.eq (type (c.commands [name]), "function",            name)
		T.eq (c.help [name],            load ({}).help [name], name .. ": the server's help")
	end
	c.commands.mp_nav_status (nil, "mp_nav_status", {}, "")
	T.eq (table.concat (c.sentToServer, "|"), navgenplus.commands.FORWARD .. "|mp_nav_status|")
end)

T.test ("a command a client sent runs on the server as that player; an unknown name is dropped", function ()
	local s = load ({ areas = 2133 })
	T.eq (s.netStrings [1], navgenplus.commands.FORWARD, "the message is registered")
	local ply = Player ()
	s.read = { "mp_nav_status", "" }
	s.receivers [navgenplus.commands.FORWARD] (0, ply)
	T.eq (#ply.said, 1)
	T.eq (ply.said [1]:find ("2133", 1, true) ~= nil, true, ply.said [1])
	s.read = { "rcon_password", "hunter2" }
	s.receivers [navgenplus.commands.FORWARD] (0, ply)
	T.eq (#ply.said, 1, "not a command of ours: nothing")
end)

T.test ("one player's sent commands are held apart; another's are not held by them", function ()
	local s = load ({ areas = 2133 })
	local ply, other = Player (), Player ()
	s.read = { "mp_nav_status", "" }
	s.receivers [navgenplus.commands.FORWARD] (0, ply)
	s.read = { "mp_nav_status", "" }
	s.receivers [navgenplus.commands.FORWARD] (0, ply)
	T.eq (#ply.said, 1, "the second, at once, is dropped")
	s.read = { "mp_nav_status", "" }
	s.receivers [navgenplus.commands.FORWARD] (0, other)
	T.eq (#other.said, 1)
	s.now = 1
	s.read = { "mp_nav_status", "" }
	s.receivers [navgenplus.commands.FORWARD] (0, ply)
	T.eq (#ply.said, 2, "a second later it runs")
end)

T.finish ()
