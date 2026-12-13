-- func_respawnroomvisualizer (CFuncRespawnRoomVisualizer): at round start it takes its room's team
-- and active state (InputRoundActivate), so its forcefield stops that team's enemies. A room keeps
-- its team as any teamplay entity does, on Entity:Team (trait_teamplay), and no field of its own.
local T = dofile ("tests/harness.lua")

local UNASSIGNED, RED, BLU = 0, 2, 3
local FILE = "addons/sandcastle/gamemodes/sandcastle/entities/entities/func_respawnroomvisualizer.lua"

local named = {}
local env = setmetatable (
	{
		SERVER = true,
		CLIENT = false,
		TF_TEAM_UNASSIGNED = UNASSIGNED,
		TEAM_RED = RED,
		TEAM_BLUE = BLU,
		RENDERGROUP_BOTH = 0,
		MOVETYPE_NONE = 0,
		SOLID_BSP = 6,
		AddCSLuaFile = function () end,
		hook = { Add = function () end },
		IsValid = function (value) return value ~= nil and value:IsValid () end,
		ents = { FindByName = function (name) return named [name] or {} end }
	},
	{ __index = _G }
)
local ENT = T.LoadEntity (FILE, env)

-- A visualizer as GMod makes it: its keyvalues, its network vars, then Initialize.
local function Visualizer (kv)
	local viz = setmetatable ({ vars = {} }, { __index = ENT })
	function viz:NetworkVar (_, _, name)
		self ["Get" .. name] = function (s) return s.vars [name] end
		self ["Set" .. name] = function (s, value) s.vars [name] = value end
	end
	function viz:IsValid () return true end
	function viz:SetModel () end
	function viz:SetMoveType () end
	function viz:SetSolid () end
	function viz:SetCustomCollisionCheck () end
	function viz:CollisionRulesChanged () end
	viz:SetupDataTables ()
	for key, value in pairs (kv) do viz:KeyValue (key, value) end
	viz:Initialize ()
	return viz
end

-- A func_respawnroom of a team, as trait_teamplay leaves one: its team on Team, no team field.
local function Room (name, team, active)
	local room = { active = active, visualizers = {} }
	function room:IsValid () return true end
	function room:GetClass () return "func_respawnroom" end
	function room:Team () return team end
	function room:AddVisualizer (viz) self.visualizers [#self.visualizers + 1] = viz end
	named [name] = { room }
	return room
end

T.test ("at round start a visualizer takes its room's team and stops that team's enemies", function ()
	local room = Room ("red_spawn", RED, true)
	local viz = Visualizer ({ respawnroomname = "red_spawn" })
	T.eq (viz:GetRoomTeam (), UNASSIGNED, "nobody's before the round, as the map left it")
	viz:RoundActivate ()
	T.eq (viz:GetRoomTeam (),   RED,  "its room's team")
	T.eq (viz:GetRoomActive (), true, "its room's active state")
	T.eq (viz:GetFieldOn (),    true, "solid to enemies")
	T.eq (viz:CollisionTeam (), RED,  "the team whose enemies it stops")
	T.eq (room.visualizers [1], viz,  "the room tells it of later changes")
end)

T.test ("a visualizer of an inactive BLU room takes its team, its field down", function ()
	Room ("blu_spawn", BLU, false)
	local viz = Visualizer ({ respawnroomname = "blu_spawn" })
	viz:RoundActivate ()
	T.eq (viz:GetRoomTeam (),   BLU,   "its room's team")
	T.eq (viz:GetRoomActive (), false, "its room inactive")
end)

T.test ("a visualizer naming no room keeps the map's team", function ()
	local viz = Visualizer ({ respawnroomname = "nowhere", teamnum = "3" })
	viz:RoundActivate ()
	T.eq (viz:GetRoomTeam (), BLU, "its own TeamNum")
end)

T.finish ()
