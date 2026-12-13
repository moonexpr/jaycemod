-- ws/sv_teams.lua loaded in a fake GMod: its hooks are kept and called as
-- the engine and other addons would, timer.Simple's functions run when the
-- test says the tick has passed, and players are fakes.
local T = dofile ("tests/harness.lua")
local Teams = gameplay.teams

local SOURCE = T.ROOT .. "sv_teams.lua"
local RUNNER = 21 -- ULX's team for a user group, as one server has it
local GMOD_SPECTATOR = 1002 -- GMod's TEAM_SPECTATOR, not TF2's

-- active: whether a game is on (WS.Active, and WS.TeamPlay: Gameplay mode);
-- choice: whether players may pick a team (WS.MayPickTeam), as active by
-- default.
local function Load (active, choice)
	if choice == nil then choice = active end
	local hooks, deferred, commands = {}, {}, {}
	local ws =
	{
		TeamRules = Teams,
		UnbalanceLimit = { GetInt = function () return 1 end },
		TEAM_UNASSIGNED = Teams.UNASSIGNED,
		TEAM_SPECTATOR = Teams.SPECTATOR,
		TEAM_RED = Teams.RED,
		TEAM_BLUE = Teams.BLUE,
		Active = function () return active end,
		TeamPlay = function () return active end,
		MayPickTeam = function () return choice end,
		STATE = { GAME_OVER = "game over" },
		State = function () return "between rounds" end,
		MayChooseTeam = function () return true end,
		ForceAutoTeam = { GetBool = function () return false end },
		AllowSpectators = { GetBool = function () return true end },
		JoinTeamFaction = function () end,
		Spectator =
		{
			Enter = function (ply, team)
				ply.playerClass = "player_spectator"
				ply:StripWeapons ()
				ply:Spectate (team == Teams.SPECTATOR and 5 or 1)
			end
		}
	}
	local env = setmetatable (
		{
			WS = ws,
			player_manager = { SetPlayerClass = function (ply, class) ply.playerClass = class end },
			hook =
			{
				Add = function (event, id, fn)
					hooks [event] = hooks [event] or {}
					hooks [event] [id] = fn
				end
			},
			timer =
			{
				Simple = function (_, fn) deferred [#deferred + 1] = fn end,
				Create = function () end
			},
			concommand = { Add = function (name, fn) commands [name] = fn end },
			team = { NumPlayers = function () return 0 end },
			CreateConVar = function () return { GetBool = function () return true end } end,
			FCVAR_NOTIFY = 256,
			IsValid = function (v) return v ~= nil end,
			TEAM_SPECTATOR = GMOD_SPECTATOR,
			OBS_MODE_FIXED = 1,
			OBS_MODE_ROAMING = 5
		}, { __index = _G })
	setfenv (assert (loadfile (SOURCE)), env) ()
	local world = { hooks = hooks, commands = commands, ws = ws }
	-- every hook on event, as GMod calls them
	function world:Call (event, ...)
		for _, fn in pairs (self.hooks [event] or {}) do fn (...) end
	end
	-- the next tick: what timer.Simple(0) deferred runs
	function world:Tick ()
		local due = deferred
		deferred = {}
		for _, fn in ipairs (due) do fn () end
	end
	return world
end

-- A player of Sandcastle's team, moved to another addon's.
local function Player (own, current)
	local ply =
	{
		wsTeam = own,
		team = current
	}
	function ply:Team () return self.team end
	function ply:SetTeam (t) self.team = t end
	function ply:Spectate (mode) self.observerMode = mode end
	function ply:UnSpectate () self.observerMode = nil end
	function ply:StripWeapons () self.stripped = true end
	function ply:Alive () return self.alive == true end
	function ply:KillSilent () self.alive = false end
	-- a kill leaves the engine's ragdoll (hl2mp_ragdoll), which the player holds until they respawn
	function ply:Kill ()
		self.alive = false
		self.ragdoll = { Dissolve = function (ragdoll, kind) ragdoll.dissolved = kind end }
	end
	function ply:GetRagdollEntity () return self.ragdoll end
	return ply
end

T.test ("in a game, a player another addon moves as it spawns is put back a tick later", function ()
	local world = Load (true)
	local ply = Player (Teams.BLUE, RUNNER)
	world:Call ("PlayerSpawn", ply)
	world:Tick ()
	T.eq (ply:Team (), Teams.BLUE, "back on BLU")
end)

-- ULX gives a player its group's team as UCL authenticates them, which can
-- come after their first spawn.
T.test ("in a game, a player ULX moves as it authenticates them is put back a tick later", function ()
	local world = Load (true)
	local ply = Player (Teams.RED, RUNNER)
	world:Call ("UCLAuthed", ply)
	world:Tick ()
	T.eq (ply:Team (), Teams.RED, "back on RED")
end)

T.test ("in Sandbox mode, the other addon's team stays", function ()
	local world = Load (false)
	local ply = Player (Teams.BLUE, RUNNER)
	world:Call ("PlayerSpawn", ply)
	world:Call ("UCLAuthed",   ply)
	world:Tick ()
	T.eq (ply:Team (), RUNNER, "still the Runner")
end)

-- A player picks a team before the round starts: in Sandbox mode and the
-- wait for players (team play off), the team keys and jointeam still work.
T.test ("with team play off but team choice on, jointeam puts a player on the team", function ()
	local world = Load (false, true)
	local ply = Player (Teams.UNASSIGNED, Teams.UNASSIGNED)
	ply.alive = true
	world.commands.jointeam (ply, "jointeam", { "red" })
	T.eq (ply:Team (),      Teams.RED, "on RED")
	T.eq (ply.observerMode, nil,       "leaves native observer mode")
end)

T.test ("unassigned and spectator teams use native fixed and roaming observer modes", function ()
	local world = Load (true)
	local ply = Player (Teams.RED, Teams.RED)
	world.ws.SetPlayerTeam (ply, Teams.UNASSIGNED, true)
	T.eq (ply.playerClass,  "player_spectator", "unassigned spectator class")
	T.eq (ply.observerMode, 1,                  "unassigned fixed observer")
	world.ws.SetPlayerTeam (ply, Teams.SPECTATOR, true)
	T.eq (ply.observerMode, 5, "spectator team roaming observer")
end)

-- GM:PlayerRequestTeam is asked in GMod's team numbers: base's changeteam,
-- and Sandcastle's jointeam (logic_sc_teamrules), which takes the command's name.
T.test ("a team request in GMod's numbers puts a player on that team, GMod's spectators TF2's", function ()
	local world = Load (true)
	local ply = Player (Teams.RED, Teams.RED)
	ply.alive = true
	world.ws.RequestTeam (ply, GMOD_SPECTATOR)
	T.eq (ply:Team (),      Teams.SPECTATOR, "spectating")
	T.eq (ply.observerMode, 5,               "roaming")
	world.ws.RequestTeam (ply, Teams.BLUE)
	T.eq (ply:Team (), Teams.BLUE, "on BLU")
end)

-- CTFPlayer::HandleCommand_JoinTeam kills a live player who joins the spectators: the body they
-- leave dissolves (Source's ENTITY_DISSOLVE_NORMAL), as nobody is left to play it.
T.test ("a live player who joins the spectators leaves no body: its ragdoll dissolves", function ()
	local world = Load (true)
	local ply = Player (Teams.RED, Teams.RED)
	ply.alive = true
	world.ws.SetPlayerTeam (ply, Teams.SPECTATOR)
	T.eq (ply.alive,             false, "killed")
	T.eq (ply.ragdoll.dissolved, 0,     "its ragdoll dissolves")
end)

T.test ("a dead player or a forced move to the spectators kills nobody and dissolves nothing", function ()
	local world = Load (true)
	local dead = Player (Teams.RED, Teams.RED)
	world.ws.SetPlayerTeam (dead, Teams.SPECTATOR)
	T.eq (dead:Team (), Teams.SPECTATOR, "a dead player spectates")
	T.eq (dead.ragdoll, nil,             "and no kill made a body")

	local forced = Player (Teams.BLUE, Teams.BLUE)
	forced.alive = true
	world.ws.SetPlayerTeam (forced, Teams.SPECTATOR, true)
	T.eq (forced.alive,   true, "a forced move kills nobody")
	T.eq (forced.ragdoll, nil,  "and leaves no body")
end)

T.test ("a team request for a team no one may join changes nothing", function ()
	local world = Load (true)
	local ply = Player (Teams.UNASSIGNED, Teams.UNASSIGNED)
	world.ws.RequestTeam (ply, RUNNER)
	T.eq (ply:Team (), Teams.UNASSIGNED, "still unassigned")
end)

T.test ("without team choice, jointeam changes nothing", function ()
	local world = Load (false, false)
	local ply = Player (Teams.UNASSIGNED, Teams.UNASSIGNED)
	world.commands.jointeam (ply, "jointeam", { "red" })
	T.eq (ply:Team (), Teams.UNASSIGNED, "still unassigned")
end)

T.finish ()
