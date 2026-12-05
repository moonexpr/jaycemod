-- sh_core.lua's WS.TeamOf: the playable team an entity fights for, else UNASSIGNED. A player's
-- is GMod's; any other entity's is its Entity:Team (Sandcastle's entity extension, loaded here
-- as a client runs it), whether or not it is a soldier. A NextBot that is no soldier (a path
-- follower sent along a lane, a bot player's navigator) has no Team of its own, and is answered
-- all the same: NextSoldier's sight asks every body it keeps.
local T = dofile ("tests/harness.lua")

-- sh_core.lua does much as it loads (events, convars, hooks) that needs the game; its
-- WS.TeamOf, with the PLAYABLE set it reads, is taken from its text and run on its own.
local function Core ()
	local text = io.open (T.ROOT .. "sh_core.lua"):read ("*a")
	local playable = assert (text:match ("\n(local PLAYABLE = [^\n]+)\n"), "sh_core.lua's PLAYABLE")
	local teamOf = assert (text:match ("\n(function WS%.TeamOf %(ent%).-\nend)\n"), "sh_core.lua's WS.TeamOf")
	local Teams = gameplay.teams
	local WS = { TEAM_UNASSIGNED = Teams.UNASSIGNED, TEAM_RED = Teams.RED, TEAM_BLUE = Teams.BLUE }
	local env = setmetatable ({ WS = WS, IsValid = function (v) return v ~= nil end }, { __index = _G })
	setfenv (assert (loadstring (playable .. "\n" .. teamOf)), env) ()
	return WS
end

local WS = Core ()

-- Sandcastle's Entity:Team, on a client: the networked TeamNum.
local ENTITY = {}
do
	local path = "addons/sandcastle/gamemodes/sandcastle/gamemode/includes/extensions/entity/team.lua"
	local env = setmetatable ({ CLIENT = true, FindMetaTable = function () return ENTITY end }, { __index = _G })
	setfenv (assert (loadfile (path)), env) ()
end

local function Entity (fields)
	local ent = setmetatable ({ nw = fields.nw or {} }, { __index = ENTITY })
	function ent:IsPlayer () return fields.player == true end
	function ent:GetNW2Int (key, default)
		local v = self.nw [key]
		if v == nil then return default end
		return v
	end
	-- a player's Team is GMod's own, on the Player metatable
	if fields.player then function ent:Team () return fields.team end end
	return ent
end

T.test ("a player's team is its own", function ()
	T.eq (WS.TeamOf (Entity ({ player = true, team = WS.TEAM_RED })), WS.TEAM_RED, "RED")
end)

T.test ("a NextBot that is no soldier is on the team set on it", function ()
	local follower = Entity ({ nw = { TeamNum = WS.TEAM_BLUE } })
	T.eq (WS.TeamOf (follower), WS.TEAM_BLUE, "BLU")
end)

T.test ("one set on no team is on none", function ()
	T.eq (WS.TeamOf (Entity ({})), WS.TEAM_UNASSIGNED, "unassigned")
end)

T.finish ()
