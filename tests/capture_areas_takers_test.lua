-- gameplay/capture_areas.lua, the capture part's areas, by what they do with who stands in one:
-- a player whose class takes no objectives (its TakesObjectives false: Wetsands' headcrab) is not
-- counted, blocks nothing and is no capper, and an ordinary player in the same place is, as
-- before. The file, the area's model (capture/area) and util's extension
-- (includes/extensions/util_gameplay.lua) are the real ones; the host, the point set, the rounds
-- and the entities are fakes.
local T = dofile ("tests/harness.lua")
local Area = T.require ("games.gameplay.capture.area")
local Teams = gameplay.teams

local S = "addons/sandcastle/gamemodes/sandcastle/gamemode/"
local NOBODY, RED, BLUE = Teams.UNASSIGNED, Teams.RED, Teams.BLUE
local CAP_TIME = 2

local Vec = {}
Vec.__index = Vec
local function V (x, y, z) return setmetatable ({ x = x, y = y, z = z }, Vec) end
Vec.__add = function (a, b) return V (a.x + b.x, a.y + b.y, a.z + b.z) end
Vec.__sub = function (a, b) return V (a.x - b.x, a.y - b.y, a.z - b.z) end
function Vec:WithinAABox (mins, maxs)
	return self.x >= mins.x and self.x <= maxs.x and self.y >= mins.y and self.y <= maxs.y and self.z >= mins.z
		and self.z <= maxs.z
end

-- The classes players are of: one says its players take no objectives.
local CLASSES = { soldier = {}, creature = { TakesObjectives = false } }

local function Player (name, team, class, pos)
	local ply = { name = name, team = team, class = class, pos = pos, alive = true }
	function ply:IsPlayer () return true end
	function ply:Alive () return self.alive end
	function ply:GetObserverMode () return 0 end
	function ply:WorldSpaceCenter () return self.pos end
	function ply:Nick () return self.name end
	function ply:Team () return self.team end
	return ply
end

local ON_POINT, ELSEWHERE = V (0, 0, 40), V (5000, 0, 40)

-- A capture area of a point RED owns, which BLU may capture alone in CAP_TIME seconds, with
-- players in the world. Think (seconds) moves the clock on and runs the area's think.
local function World (players)
	local world = { now = 0, players = players, hooks = {}, events = {} }
	local point = { EmitSound = function () end }
	local area = { outputs = {} }
	function area:OBBMins () return V (-100, -100, 0) end
	function area:OBBMaxs () return V (100, 100, 100) end
	function area:WorldToLocal (pos) return pos end
	function area:TriggerOutput (name, _, value) self.outputs [#self.outputs + 1] = name .. " " .. tostring (value) end
	local host =
	{
		TeamOf = function (ply) return ply.team end,
		TeamNumber = function (ent) return ent.team end,
		MembersInside = function () return world.members or {} end,
		EnemyOf = function (team) return team == RED and BLUE or RED end,
		Event = function (name, fields) world.events [#world.events + 1] = { name = name, fields = fields } end,
		FindByName = function () return nil end,
		TeamName = function (team) return tostring (team) end
	}
	local set =
	{
		owner = RED,
		Owner = function (self) return self.owner end,
		Has = function () return true end,
		Spawnflags = function () return 0 end,
		Sounds = function () return {} end,
		Index = function () return 0 end,
		PrintName = function () return "the point" end,
		CaptureStarted = function () return {} end,
		SetOwner = function (self, _, team, _, _, cappers)
			self.owner, world.cappers = team, cappers
			return {}
		end
	}
	local rounds =
	{
		PointsMayBeCaptured = function () return true end,
		InOvertime = function () return false end,
		CapSounds = function () end,
		ProxyInput = function () end
	}
	local Capture = { areas = {}, loops = {}, rounds = rounds, set = set }
	function Capture:Set () return self.set end
	function Capture:TeamMayCapture () return true end
	local libraries = { round_host = host, ["capture/model"] = gameplay.capture, ["capture/area"] = Area }
	local env = setmetatable (
		{
			GAMEMODE = { Include = function (_, name) return assert (libraries [name], name) end },
			TF_TEAM_UNASSIGNED = NOBODY, TEAM_RED = RED, TEAM_BLUE = BLUE,
			OBS_MODE_NONE = 0,
			NULL = nil,
			Vector = V,
			IsValid = function (ent) return ent ~= nil end,
			CurTime = function () return world.now end,
			CreateSound = function () return { Play = function () end, Stop = function () end } end,
			util = {},
			-- the blast's convars, which the same file reads as it loads
			GetConVar = function () return { GetBool = function () return false end } end,
			player = { GetAll = function () return world.players end },
			player_manager = { GetPlayerClass = function (ply) return ply.class end },
			baseclass = { Get = function (class) return CLASSES [class] end },
			hook =
			{
				Run = function (name, ...) world.hooks [#world.hooks + 1] = { name = name, args = { ... } } end
			}
		}, { __index = _G }
	)
	setfenv (assert (loadfile (S .. "includes/extensions/util_gameplay.lua")), env) ()
	local points =
	{
		PointByName = function () return point end,
		AreasOf = function () return {} end,
		PlayLines = function () end,
		FireTeamOutput = function (_, name, team) area.outputs [#area.outputs + 1] = name .. " team " .. team end,
		ApplyPointEvents = function () end
	}
	local function Flag (value)
		return { GetBool = function () return value end, GetInt = function () return value end }
	end
	local build = setfenv (assert (loadfile (S .. "gameplay/capture_areas.lua")), env) ()
	local deteriorate = { GetFloat = function () return 90 end }
	build (Capture, { RED, BLUE }, Flag (true), Flag (Area.BLOCKSTYLE_PAUSE), deteriorate, points)
	Capture:BindArea (area, { area_cap_point = "cp", area_time_to_cap = tostring (CAP_TIME), team_cancap_2 = "0" })
	function world.Think (seconds)
		world.now = world.now + (seconds or 0.1)
		Capture:AreaThink (area)
		return Capture.areas [area]
	end
	-- the hooks run so far of one name
	function world.Heard (name)
		local heard = {}
		for _, entry in ipairs (world.hooks) do
			if entry.name == name then heard [#heard + 1] = entry.args end
		end
		return heard
	end
	world.Capture, world.area, world.set = Capture, area, set
	return world
end

local function Names (list)
	local names = {}
	for i, ent in ipairs (list) do names [i] = ent.name end
	return table.concat (names, ", ")
end

T.test ("an ordinary player on the point is counted, and a capture starts", function ()
	local world = World ({ Player ("Blu", BLUE, "soldier", ON_POINT), Player ("Away", BLUE, "soldier", ELSEWHERE) })
	local a = world.Think ()
	T.eq (a.lastInput.counts [BLUE],                1,    "the one on the point, not the one elsewhere")
	T.eq (a.lastInput.counts [RED],                 0,    "no defender")
	T.eq (world.Capture:AreaCapturing (world.area), true, "a capture is under way")
end)

T.test ("a player whose class takes no objectives is not counted, and captures nothing", function ()
	local world = World ({ Player ("Crab", BLUE, "creature", ON_POINT) })
	local a = world.Think ()
	T.eq (a.lastInput.counts [BLUE], 0, "not counted")
	world.Think (CAP_TIME * 3)
	T.eq (world.Capture:AreaCapturing (world.area),  false, "no capture begun, however long it stands there")
	T.eq (world.set.owner,                           RED,   "and the point is still its owner's")
	T.eq (#world.Heard ("ControlPointCaptureStart"), 0,     "nothing told of a capture")
end)

T.test ("it blocks nothing: a capture goes on past a defender who takes no objectives", function ()
	local world = World ({ Player ("Blu", BLUE, "soldier", ON_POINT), Player ("Crab", RED, "creature", ON_POINT) })
	local a = world.Think ()
	T.eq (a.lastInput.counts [RED],               0,     "the defender is not counted")
	T.eq (world.Capture:AreaBlocked (world.area), false, "the capture is not blocked")
	for _ = 1, 100 do world.Think () end
	T.eq (world.set.owner,                      BLUE, "and completes")
	T.eq (#world.Heard ("ControlPointBlocker"), 0,    "no blocker named")
end)

T.test ("an ordinary defender in the same place blocks, and is the blocker named", function ()
	local defender = Player ("Red", RED, "soldier", ON_POINT)
	local world = World ({ Player ("Blu", BLUE, "soldier", ON_POINT) })
	world.Think ()
	table.insert (world.players, 1, Player ("Crab", RED, "creature", ON_POINT))
	table.insert (world.players, defender)
	local a = world.Think ()
	T.eq (a.lastInput.counts [RED],               1,    "one defender counted: the ordinary one")
	T.eq (world.Capture:AreaBlocked (world.area), true, "blocked")
	local blocks = world.Heard ("ControlPointBlocker")
	T.eq (#blocks,                         1,        "one block told")
	T.eq (blocks [1] [3],                  defender, "the ordinary defender, though the other stands before it")
	T.eq (world.events [1].fields.blocker, "Red",    "and named to the clients")
	for _ = 1, 100 do world.Think () end
	T.eq (world.set.owner, RED, "the point is held while it stands there")
end)

T.test ("a block by the one who takes objectives stays told once though the other leaves", function ()
	local crab = Player ("Crab", RED, "creature", ON_POINT)
	local world = World ({ Player ("Blu", BLUE, "soldier", ON_POINT), crab, Player ("Red", RED, "soldier", ON_POINT) })
	world.Think ()
	world.Think ()
	crab.pos = ELSEWHERE
	world.Think ()
	T.eq (#world.Heard ("ControlPointBlocker"), 1, "one block, the defender's")
end)

T.test ("the cappers of a finished capture are those who take objectives", function ()
	local world = World (
		{
			Player ("Crab", BLUE, "creature", ON_POINT),
			Player ("Blu", BLUE, "soldier", ON_POINT),
			Player ("Other", BLUE, "soldier", ON_POINT)
		}
	)
	local a = world.Think ()
	T.eq (a.lastInput.counts [BLUE], 2, "two counted of the three")
	for _ = 1, 100 do world.Think () end
	T.eq (world.set.owner, BLUE, "captured")
	local cappers = world.Heard ("ControlPointCappers")
	T.eq (#cappers,                           1,            "its cappers told once")
	T.eq (Names (cappers [1] [3]),            "Blu, Other", "the two, in the order they stand")
	T.eq (table.concat (world.cappers, ", "), "Blu, Other", "and so named to the point")
end)

T.test ("a player of no class, and what is no player, take objectives as before", function ()
	local world = World ({ Player ("Classless", BLUE, nil, ON_POINT) })
	world.members = { { team = BLUE, name = "soldier" } }
	local a = world.Think ()
	T.eq (a.lastInput.counts [BLUE], 2, "both counted")
end)

T.finish ()
