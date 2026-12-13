-- logic_sc_teamrules loaded in a fake GMod: Sandcastle's team balance, friendly fire, scrambles
-- and jointeam, played by team_manager's rules.
local T = dofile ("tests/harness.lua")

local SOURCE = "addons/sandcastle/gamemodes/sandcastle/entities/entities/logic_sc_teamrules.lua"

local RED, BLU = TEAM_RED, TEAM_BLUE
local GMOD_SPECTATOR = 1002

local function Player (id, teamIndex, frags)
	local ply = { id = id, team = teamIndex, frags = frags or 0, deaths = 3, said = {} }
	function ply:Team () return self.team end
	function ply:UserID () return self.id end
	function ply:SetTeam (t) self.team = t end
	function ply:Frags () return self.frags end
	function ply:SetFrags (n) self.frags = n end
	function ply:SetDeaths (n) self.deaths = n end
	function ply:IsPlayer () return true end
	function ply:ChatPrint (text) self.said [#self.said + 1] = text end
	function ply:SetNoCollideWithTeammates () end
	function ply:IsSuperAdmin () return true end
	function ply:IsBot () return self.bot == true end
	return ply
end

-- players: the players on the server. settings: convar values by name. Returns the entity,
-- initialized, the hooks it added by event, its console commands by name, and what it printed.
local function Load (players, settings)
	local hooks, commands, printed, requested = {}, {}, {}, {}
	settings = settings or {}
	local function Convar (name)
		return
		{
			GetInt = function () return settings [name] or 0 end,
			GetBool = function () return (settings [name] or 0) ~= 0 end
		}
	end
	local function OnTeam (t)
		local on = {}
		for _, ply in ipairs (players) do if ply.team == t then on [#on + 1] = ply end end
		return on
	end
	local env = setmetatable (
		{
			ENT = {},
			SERVER = true,
			TEAM_SPECTATOR = GMOD_SPECTATOR,
			GetConVar = function (name) return Convar (name) end,
			CreateConVar = function (name) return Convar (name) end,
			FCVAR_REPLICATED = 0,
			FCVAR_NOTIFY = 0,
			FCVAR_ARCHIVE = 0,
			HUD_PRINTTALK = 3,
			round_manager = { Preserve = function () end },
			-- the rules the games being played give: settings.rules, none by default
			game_manager =
			{
				GetCurrentScenario = function ()
					return { GetRules = function () return settings.rules or {} end }
				end
			},
			team = { NumPlayers = function (t) return #OnTeam (t) end, GetPlayers = OnTeam },
			player = { GetAll = function () return players end },
			-- an entity's hook is called with the entity first, as GMod does for a hook added by one
			hook = { Add = function (event, id, fn) hooks [event] = function (...) return fn (id, ...) end end },
			concommand = { Add = function (name, fn) commands [name] = fn end },
			PrintMessage = function (_, text) printed [#printed + 1] = text end,
			RunConsoleCommand = function () end,
			IsValid = function (v) return v ~= nil end,
			GAMEMODE = { PlayerRequestTeam = function (_, ply, t) requested [#requested + 1] = { ply, t } end }
		}, { __index = _G })
	setfenv (assert (loadfile (SOURCE)), env) ()
	local rules = setmetatable ({}, { __index = env.ENT })
	function rules:SetName () end
	rules:Initialize ()
	return rules, hooks, commands, { printed = printed, requested = requested }
end

T.test ("a join that would unbalance the teams past mp_teams_unbalance_limit is refused", function ()
	local joiner = Player (1, 0)
	local players = { joiner, Player (2, RED), Player (3, RED), Player (4, BLU) }
	local _, hooks = Load (players, { mp_teams_unbalance_limit = 1 })
	T.eq (hooks.PlayerCanJoinTeam (joiner, RED),            false, "RED would have 3 to 1")
	T.eq (#joiner.said,                                     1,     "and the player is told")
	T.eq (hooks.PlayerCanJoinTeam (joiner, BLU),            nil,   "BLU is left to the gamemode")
	T.eq (hooks.PlayerCanJoinTeam (joiner, GMOD_SPECTATOR), nil,   "spectating always is")
end)

T.test ("with mp_teams_unbalance_limit 0 any join is left to the gamemode", function ()
	local joiner = Player (1, 0)
	local _, hooks = Load ({ joiner, Player (2, RED), Player (3, RED) }, { mp_teams_unbalance_limit = 0 })
	T.eq (hooks.PlayerCanJoinTeam (joiner, RED), nil)
end)

T.test ("without friendly fire a teammate's harm is spared, never an enemy's or one's own", function ()
	local victim, mate, enemy = Player (1, RED), Player (2, RED), Player (3, BLU)
	local _, hooks = Load ({ victim, mate, enemy }, { mp_friendlyfire = 0 })
	T.eq (hooks.PlayerShouldTakeDamage (victim, mate),   false, "a teammate")
	T.eq (hooks.PlayerShouldTakeDamage (victim, enemy),  nil,   "an enemy")
	T.eq (hooks.PlayerShouldTakeDamage (victim, victim), nil,   "oneself")
end)

T.test ("with friendly fire on, a teammate's harm is the gamemode's to decide", function ()
	local victim, mate = Player (1, RED), Player (2, RED)
	local _, hooks = Load ({ victim, mate }, { mp_friendlyfire = 1 })
	T.eq (hooks.PlayerShouldTakeDamage (victim, mate), nil)
end)

T.test ("a scramble deals the players out best first between the teams, their scores cleared", function ()
	local players = { Player (1, RED, 5), Player (2, RED, 20), Player (3, RED, 10), Player (4, BLU, 1) }
	local rules = Load (players)
	rules:RequestScramble ()
	rules:Scramble ()
	local best, second = players [2], players [3]
	T.eq (best.team ~= second.team,             true, "the best two are split")
	T.eq (best.team == RED or best.team == BLU, true, "onto a playing team")
	local reds = 0
	for _, ply in ipairs (players) do
		if ply.team == RED then reds = reds + 1 end
		T.eq (ply.frags,  0, "frags cleared")
		T.eq (ply.deaths, 0, "deaths cleared")
	end
	T.eq (reds, 2, "two a side")
end)

T.test ("a scramble nobody requested does nothing", function ()
	local players = { Player (1, RED, 5), Player (2, RED, 20) }
	local rules = Load (players)
	rules:Scramble ()
	T.eq (players [1].team, RED, "first left")
	T.eq (players [2].team, RED, "second left")
end)

T.test ("jointeam auto joins the smaller team, BLU on a tie", function ()
	local joiner = Player (1, 0)
	local players = { joiner, Player (2, RED), Player (3, BLU) }
	local _, _, commands, seen = Load (players)
	commands.jointeam (joiner, "jointeam", { "auto" })
	T.eq (seen.requested [1] [2], BLU, "a tie: BLU")
	players [3].team = RED
	commands.jointeam (joiner, "jointeam", { "auto" })
	T.eq (seen.requested [2] [2], BLU, "RED heavier: BLU")
end)

-- Under a game's caps (MvM's few defenders against many invaders)

local function Bot (id, teamIndex)
	local bot = Player (id, teamIndex)
	bot.bot = true
	return bot
end

T.test ("a game's team caps stand in place of the unbalance limit, counting humans alone", function ()
	local joiner = Player (1, 0)
	local players = { joiner, Player (2, RED), Player (3, RED), Bot (4, BLU), Bot (5, BLU), Bot (6, BLU) }
	local caps = { [RED] = 2, [BLU] = 3 }
	local _, hooks = Load (players, { mp_teams_unbalance_limit = 1, rules = { TeamCaps = caps } })
	T.eq (hooks.PlayerCanJoinTeam (joiner, RED), false,                "RED is at its cap")
	T.eq (joiner.said [1],                       "That team is full.", "and the player is told")
	T.eq (hooks.PlayerCanJoinTeam (joiner, BLU), nil,                  "BLU's bots hold no human's place")
	players [#players + 1] = Player (7, BLU)
	players [#players + 1] = Player (8, BLU)
	players [#players + 1] = Player (9, BLU)
	T.eq (hooks.PlayerCanJoinTeam (joiner, BLU), false, "three humans do")
end)

T.test ("under caps, jointeam auto fills the teams in the game's order, and says when all are full", function ()
	local joiner = Player (1, 0)
	local players = { joiner, Player (2, RED) }
	local rules = { TeamCaps = { [RED] = 2, [BLU] = 1 }, TeamFill = { RED, BLU } }
	local _, _, commands, said = Load (players, { rules = rules })
	commands.jointeam (joiner, nil, { "auto" })
	T.eq (said.requested [1] [2], RED, "the first with room")
	players [#players + 1] = Player (3, RED)
	commands.jointeam (joiner, nil, { "auto" })
	T.eq (said.requested [2] [2], BLU, "then the next")
	players [#players + 1] = Player (4, BLU)
	commands.jointeam (joiner, nil, { "auto" })
	T.eq (#said.requested,            2,                     "no team asked for")
	T.eq (joiner.said [#joiner.said], "The teams are full.", "the player is told")
end)

T.finish ()
