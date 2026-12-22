-- Sandcastle's game_mvm: Mann vs. Machine as a game class. Few defenders hold against a
-- population's invaders, human or bot: its team caps, its bot quota, and how its rounds end.
local T = dofile ("tests/harness.lua")

local SOURCE = "addons/sandcastle/gamemodes/sandcastle/gamemode/gamerules/game_mvm.lua"
local RED, BLU = TEAM_RED, TEAM_BLUE

local function Player (name, teamIndex, bot)
	local ply = { name = name, team = teamIndex, bot = bot == true, kicked = false, alive = true }
	function ply:Team () return self.team end
	function ply:SetTeam (t) self.team = t end
	function ply:IsBot () return self.bot end
	function ply:Nick () return self.name end
	function ply:Kick () self.kicked = true end
	function ply:KillSilent () self.alive = false end
	return ply
end

-- game_mvm as the server loads it. w: players, settings (convars by name), maxPlayers, applies,
-- now, and what it records: wins, the populator's calls, hooks.
local function Load (w)
	w.players = w.players or {}
	w.settings = w.settings or {}
	w.maxPlayers = w.maxPlayers or 32
	w.now = w.now or 0
	w.wins, w.calls, w.hooks, w.holds = {}, {}, {}, {}
	if w.applies == nil then w.applies = true end
	local game
	local populator = {}
	for _, method in ipairs ({ "BeginWave", "LoseWave", "ResetRound" }) do
		populator [method] = function () w.calls [#w.calls + 1] = method end
	end
	function populator:GetOrder (ply) return w.holds [ply] end
	local function Convar (name, default)
		local function Value () return w.settings [name] or tonumber (default) end
		return { GetInt = Value, GetFloat = Value }
	end
	local function OnTeam (t)
		local on = {}
		for _, ply in ipairs (w.players) do
			if ply.team == t and not ply.kicked then on [#on + 1] = ply end
		end
		return on
	end
	local env = setmetatable (
		{
			SERVER = true,
			FCVAR_REPLICATED = 0,
			FCVAR_NOTIFY = 0,
			CreateConVar = Convar,
			CurTime = function () return w.now end,
			IsValid = function (v) return v ~= nil end,
			game = { MaxPlayers = function () return w.maxPlayers end },
			GAMEMODE = { IsGameplay = function () return true end, GetRoundState = function () return "active" end, RoundInPlay = function () return true end },
			ROUND_ACTIVE = "active",
			team = { GetPlayers = OnTeam },
			ents = { FindByClass = function () return { not w.noPopulator and populator or nil } end },
			hook = { Add = function (event, _, fn) w.hooks [event] = fn end, Run = function () end },
			game_manager =
			{
				-- a bot player on its team, or none on a full server
				CreateBot = function (bot)
					if w.full then return nil end
					local ply = Player (bot.name, bot.team or 0, true)
					w.players [#w.players + 1] = ply
					return ply
				end,
				RegisterClass = function (_, tab) game = tab end,
				RunClass = function (_, method, ...) return game [method] (game, ...) end
			},
			round_manager = { EndRound = function (outcome) w.wins [#w.wins + 1] = outcome end }
		}, { __index = _G })
	setfenv (assert (loadfile (SOURCE)), env) ()
	function game:Applies () return w.applies end
	w.populator = populator
	return game
end

local function Names (players)
	local names = {}
	for i, ply in ipairs (players) do names [i] = ply.name end
	return table.concat (names, " ")
end

-- Team caps

T.test ("the caps: the defenders' team size, and for the invaders every slot it leaves", function ()
	local game = Load ({})
	local caps = game.Caps (32, 6, 0)
	T.eq (caps [RED],                  6,  "defenders")
	T.eq (caps [BLU],                  26, "the rest: 6 against 26 on a server of 32")
	T.eq (game.Caps (32, 6, 22) [BLU], 22, "tf_mvm_max_invaders, when set")
	T.eq (game.Caps (10, 6, 22) [BLU], 4,  "never more than the server has left")
	T.eq (game.Caps (4, 6, 0) [RED],   4,  "nor more defenders than the server holds")
	T.eq (game.Caps (4, 6, 0) [BLU],   0,  "which leaves no invaders")
end)

T.test ("its rules: the caps, defenders filled first, and the invaders' dead left to the populator", function ()
	local game = Load ({ maxPlayers = 24, settings = { tf_mvm_defenders_team_size = 4 } })
	local rules = game:GetRules ()
	T.eq (rules.TeamCaps [RED],     4,     "defenders")
	T.eq (rules.TeamCaps [BLU],     20,    "invaders")
	T.eq (rules.TeamFill [1],       RED,   "auto joins the defenders first")
	T.eq (rules.TeamFill [2],       BLU,   "then the invaders")
	T.eq (rules.RespawnTeams [BLU], false, "no respawn waves for invaders")
	T.eq (rules.PopulationTeam,     BLU,   "the populator's team")
end)

-- The bot quota

T.test ("the quota is the invaders' cap less the invaders there are", function ()
	local game = Load ({})
	T.eq (game.Quota (26, 0, 0),  26, "an empty team")
	T.eq (game.Quota (26, 3, 20), 3,  "three short")
	T.eq (game.Quota (26, 3, 23), 0,  "full")
	T.eq (game.Quota (26, 4, 23), -1, "a human joined a full team")
end)

T.test ("each upkeep adds one bot while the invaders are short, on their team and dead", function ()
	local w = { maxPlayers = 8, settings = { tf_mvm_defenders_team_size = 6 }, players = { Player ("human", BLU) } }
	local game = Load (w)
	game:Upkeep ()
	T.eq (#w.players,                   2,         "one bot made")
	T.eq (w.players [2].team,           TEAM_GREY, "a robot: grey, on the invaders' side")
	T.eq (w.players [2].alive,          false,     "dead until the populator spawns it")
	T.eq (game.IsRobot (w.players [2]), true,      "known as the game's own")
	game:Upkeep ()
	T.eq (#w.players, 2, "the cap of 2 is met by a human and a bot")
end)

T.test ("a full server makes no bot, and the upkeep goes on", function ()
	local w = { full = true }
	local game = Load (w)
	game:Upkeep ()
	T.eq (#w.players, 0, "none")
end)

T.test ("a human joining a full team puts a bot out: one holding no spawn before one that does", function ()
	local w = { maxPlayers = 8 }
	local game = Load (w)
	game:Upkeep ()
	game:Upkeep ()
	local first, second = w.players [1], w.players [2]
	w.holds [first] = {}
	w.players [3] = Player ("human", BLU)
	game:Upkeep ()
	T.eq (second.kicked, true,  "the bot waiting for a spawn")
	T.eq (first.kicked,  false, "not the one in the fight")
	w.players [4] = Player ("another", BLU)
	game:Upkeep ()
	T.eq (first.kicked,      true,                            "unless there is no other")
	T.eq (Names (w.players), "Robot 1 Robot 2 human another", "its bots are named in turn")
end)

T.test ("a bot thinks only when told to: its commands go to the hook, else it is held still", function ()
	local game = Load ({})
	local bot = Player ("Robot 1", BLU, true)
	T.eq (game.BotThinks (bot), false, "inert as made")
	game.SetBotThinking (bot, true)
	T.eq (game.BotThinks (bot), true, "told to think")
	game.SetBotThinking (bot, false)
	T.eq (game.BotThinks (bot), false, "and to stop")
end)

-- Rounds

T.test ("a round's start begins the wave, and its preparation resets the populator", function ()
	local w = {}
	local game = Load (w)
	game:RoundPrepare ()
	game:RoundStart ()
	T.eq (table.concat (w.calls, " "), "ResetRound BeginWave", "in turn")
end)

T.test ("a map with no populator yet plays its round without one", function ()
	local w = { noPopulator = true }
	local game = Load (w)
	game:RoundPrepare ()
	game:RoundStart ()
	T.eq (#w.calls, 0, "nothing asked")
end)

T.test ("the invaders win when their bomb is delivered; the defenders' captures end nothing", function ()
	local w = {}
	local game = Load (w)
	game:TeamScored ({ team = RED, event = "flag_capture" })
	game:TeamScored ({ team = BLU, event = "round_win" })
	T.eq (#w.wins, 0, "neither ends the round")
	game:TeamScored ({ team = BLU, event = "flag_capture" })
	T.eq (#w.wins,                     1,          "the bomb")
	T.eq (w.wins [1].team,             BLU,        "the invaders'")
	T.eq (w.wins [1].forceMapReset,    true,       "the map reset")
	T.eq (w.wins [1].switchTeams,      false,      "the teams kept")
	T.eq (table.concat (w.calls, " "), "LoseWave", "and the wave is lost")
end)

T.test ("the defenders win when the last wave ends; a wave before it is followed by the next", function ()
	local w = { settings = { mp_mvm_wave_break = 10 }, now = 100 }
	local game = Load (w)
	w.hooks.PopulationWaveDone (w.populator, 1, false)
	T.eq (#w.wins, 0, "more waves")
	w.now = 109
	game:Think ()
	T.eq (#w.calls, 0, "the break is not over")
	w.now = 110
	game:Think ()
	game:Think ()
	T.eq (table.concat (w.calls, " "), "BeginWave", "the next wave, once")
	w.hooks.PopulationWaveDone (w.populator, 2, true)
	T.eq (#w.wins,         1,   "the schedule is over")
	T.eq (w.wins [1].team, RED, "the defenders'")
end)

T.test ("a round's preparation forgets a wave that was to follow", function ()
	local w = { settings = { mp_mvm_wave_break = 10 }, now = 100 }
	local game = Load (w)
	w.hooks.PopulationWaveDone (w.populator, 1, false)
	game:RoundPrepare ()
	w.calls = {}
	w.now = 200
	game:Think ()
	T.eq (#w.calls, 0, "no wave begins of itself")
end)

T.test ("on a map that plays no MvM its hooks answer nothing", function ()
	local w = { applies = false }
	Load (w)
	w.hooks.PopulationWaveDone (w.populator, 1, true)
	T.eq (#w.wins,              0,   "no round ended")
	T.eq (w.hooks.FlagRules (), nil, "the flags are left to the gamemode")
end)

T.test ("the bomb's rules: the invaders carry their own flag, while the round is on", function ()
	local w = {}
	Load (w)
	local rules = w.hooks.FlagRules ()
	T.eq (rules.ownersCarry, true, "a team carries its own")
	T.eq (rules.mayBeCapped, true, "while the round is on")
	T.eq (rules.invaders,    BLU,  "the invaders")
	T.eq (rules.scores,      true, "a capture is scored")
end)

T.finish ()
