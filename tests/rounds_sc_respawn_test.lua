-- logic_sc_respawn loaded in a fake GMod: a team's dead brought back by its respawn waves, but
-- for a team the games being played leave to something else.
local T = dofile ("tests/harness.lua")

local SOURCE = "addons/sandcastle/gamemodes/sandcastle/entities/entities/logic_sc_respawn.lua"
local RED, BLU = TEAM_RED, TEAM_BLUE
local RUNNING = 4

local function Dead (teamIndex)
	local ply = { team = teamIndex, alive = false }
	function ply:Team () return self.team end
	function ply:Alive () return self.alive end
	function ply:Spawn () self.alive = true end
	return ply
end

-- The entity, initialized, on a round under way at a time long after anyone died.
local function Load (players, scenarioRules)
	local env = setmetatable (
		{
			ENT = {},
			GetConVar = function () return { GetFloat = function () return 10 end, GetBool = function () return false end } end,
			GR_STATE_RND_RUNNING = RUNNING,
			TeamplayRoundBasedRules = function ()
				return
				{
					State_Get = function () return RUNNING end,
					GetTeamRespawnWaveTime = function () return -1 end
				}
			end,
			game_manager =
			{
				GetCurrentScenario = function ()
					return { GetRules = function () return scenarioRules end }
				end
			},
			team =
			{
				GetPlayers = function (t)
					local on = {}
					for _, ply in ipairs (players) do if ply.team == t then on [#on + 1] = ply end end
					return on
				end
			},
			hook = { Add = function () end },
			CurTime = function () return 100 end,
			GAMEMODE = { IsGameplay = function () return true end }
		}, { __index = _G })
	setfenv (assert (loadfile (SOURCE)), env) ()
	local ent = setmetatable ({}, { __index = env.ENT })
	function ent:NextThink () end
	ent:Initialize ()
	return ent
end

T.test ("a respawn wave brings back each team's dead", function ()
	local red, blu = Dead (RED), Dead (BLU)
	Load ({ red, blu }, {}):Think ()
	T.eq (red.alive, true)
	T.eq (blu.alive, true)
end)

T.test ("a team the rules leave to something else has no respawn waves", function ()
	local red, blu = Dead (RED), Dead (BLU)
	Load ({ red, blu }, { RespawnTeams = { [BLU] = false } }):Think ()
	T.eq (red.alive, true,  "the other team's go on")
	T.eq (blu.alive, false, "MvM's invaders wait for the populator")
end)

T.test ("with RespawnWaves false nobody is brought back", function ()
	local red = Dead (RED)
	Load ({ red }, { RespawnWaves = false }):Think ()
	T.eq (red.alive, false)
end)

T.finish ()
