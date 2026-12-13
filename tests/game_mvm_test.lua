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
	function ply:Alive () return self.alive end
	return ply
end

dofile ("addons/sandcastle/gamemodes/sandcastle/gamemode/includes/modules/popfile.lua")
local Popfile = popfile

local function NoBase (name) error ("no base file expected: " .. name) end

-- A popfile's text, WaveSchedule's body, read as tf_populator reads it.
local function Population (body)
	return Popfile.Parse ("WaveSchedule { " .. body .. " }", NoBase, keyvalues.Tree)
end

local ONE_SCOUT = "Wave { WaveSpawn { TotalCount 1 TFBot { Class Scout } } }"

-- The map's tf_populator, the waves' world: what it is asked, as lines in w.did. w.place: where a
-- player fits (nil: nowhere); w.objects: whether it makes what is no player.
local function World (w)
	local world = {}
	local function Did (text) w.did [#w.did + 1] = text end
	function world:GetPopulation () return Population (w.popfile or ONE_SCOUT) end
	function world:GetInvaders ()
		local on = {}
		for _, ply in ipairs (w.players) do
			if ply.team == BLU and not ply.kicked then on [#on + 1] = ply end
		end
		return on
	end
	function world:ClaimSpawnPlace (_, taken)
		for _, place in ipairs (w.places) do
			if not taken [place] then
				taken [place] = true
				return place
			end
		end
	end
	function world:SpawnInvader (order)
		order.slot.alive = true
		Did ("spawn " .. order.slot.name .. " " .. order.spawner.name .. " at " .. order.place)
	end
	function world:SpawnObject (order)
		Did ("object " .. order.id .. " " .. order.spawner.name)
		return w.objects and { id = order.id } or nil
	end
	function world:FireOutput (output) Did ("fire " .. output.target) end
	function world:BroadcastSound (name) Did ("sound " .. name) end
	function world:KillInvader (ply)
		ply.alive = false
		Did ("kill " .. ply.name)
	end
	return world
end

-- game_mvm as the server loads it. w: players, settings (convars by name), maxPlayers, applies,
-- now, round (the round's state), popfile, places, objects; and what it records: wins, did (the
-- world's), hooks, timers.
local function Load (w)
	w.players = w.players or {}
	w.settings = w.settings or {}
	w.maxPlayers = w.maxPlayers or 32
	w.now = w.now or 0
	w.round = w.round or "active"
	w.places = w.places or { "the gate", "the yard", "the dock" }
	w.wins, w.did, w.hooks, w.timers = {}, {}, {}, {}
	if w.applies == nil then w.applies = true end
	local game
	local world = World (w)
	local function Convar (name, default)
		local function Value () return w.settings [name] or tonumber (default) end
		return { GetInt = Value, GetFloat = Value }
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
			GAMEMODE = { IsGameplay = function () return true end, GetRoundState = function () return w.round end },
			ROUND_ACTIVE = "active",
			team = { GetPlayers = function (t) return t == BLU and world:GetInvaders () or {} end },
			ents = { FindByClass = function () return { not w.noPopulator and world or nil } end },
			hook = { Add = function (event, _, fn) w.hooks [event] = fn end, Run = function () end },
			timer = { Simple = function (_, fn) w.timers [#w.timers + 1] = fn end },
			player =
			{
				CreateNextBot = function (name)
					if w.full then return nil end
					local bot = Player (name, 0, true)
					w.players [#w.players + 1] = bot
					return bot
				end
			},
			game_manager =
			{
				RegisterClass = function (_, tab) game = tab end,
				RunClass = function (_, method, ...) return game [method] (game, ...) end
			},
			round_manager = { EndRound = function (outcome) w.wins [#w.wins + 1] = outcome end }
		}, { __index = _G })
	setfenv (assert (loadfile (SOURCE)), env) ()
	function game:Applies () return w.applies end
	w.world = world
	return game
end

-- What the world was asked since last taken, on a line.
local function Did (w)
	local did = table.concat (w.did, ", ")
	w.did = {}
	return did
end

-- A game whose round has begun with the invaders named (no bots of its own beside them), its
-- population popfile's body.
local function Playing (popfile, ...)
	local names = { ... }
	-- the invaders' cap met by those named: no bots of its own
	local w = { popfile = popfile, players = {}, settings = { tf_mvm_max_invaders = math.max (1, #names) } }
	for _, name in ipairs (names) do w.players [#w.players + 1] = Player (name, BLU) end
	for _, ply in ipairs (w.players) do ply.alive = false end
	local game = Load (w)
	game:RoundPrepare ()
	game:RoundStart ()
	return game, w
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
	T.eq (#w.players,                   2,     "one bot made")
	T.eq (w.players [2].team,           BLU,   "an invader")
	T.eq (w.players [2].alive,          false, "dead until the populator spawns it")
	T.eq (game.IsRobot (w.players [2]), true,  "known as the game's own")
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
	game:RoundPrepare ()
	game:RoundStart ()
	game:Think ()
	T.eq (game:GetOrder (first) ~= nil, true, "the first bot spawned")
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

-- The waves

T.test ("a round's start begins the map's waves, spawning its invaders where the world finds room", function ()
	local game, w = Playing (ONE_SCOUT, "a")
	T.eq (Did (w), "", "nothing before the game thinks")
	game:Think ()
	T.eq (Did (w),                                    "spawn a Scout at the gate", "the invader, at a place")
	T.eq (game:GetOrder (w.players [1]).spawner.name, "Scout",                     "holding its order")
end)

T.test ("a think's report is carried out: spawns, outputs and sounds, in that order", function ()
	local game, w = Playing ( [[
		Wave
		{
			StartWaveOutput { Target relay Action Trigger } Sound wave.wav
			WaveSpawn { TotalCount 2 SpawnCount 2 TFBot { Class Scout } }
		}
	]], "a", "b")
	game:Think ()
	T.eq (Did (w), "spawn a Scout at the gate, spawn b Scout at the yard, fire relay, sound wave.wav", "carried out")
end)

T.test ("no two invaders of a think are put at one place, and with none free they wait", function ()
	local game, w = Playing ("Wave { WaveSpawn { TotalCount 3 SpawnCount 3 MaxActive 3 TFBot { Class Scout } } }", "a", "b", "c")
	w.places = { "the gate", "the yard" }
	game:Think ()
	T.eq (Did (w), "spawn a Scout at the gate, spawn b Scout at the yard", "two places, two invaders")
	w.now = 1
	game:Think ()
	T.eq (Did (w), "spawn c Scout at the gate", "the next think claims anew")
end)

T.test ("the waves' slots follow the invaders' team", function ()
	local game, w = Playing ("Wave { WaveSpawn { TotalCount 3 MaxActive 1 TFBot { Class Scout } } }", "a")
	game:Think ()
	T.eq (Did (w), "spawn a Scout at the gate", "the one invader")
	w.players [1].kicked = true
	w.players [2] = Player ("b", BLU)
	w.now = 1
	game:Think ()
	T.eq (Did (w),                       "spawn b Scout at the gate", "a left holding its spawn, so b takes the next")
	T.eq (game:GetOrder (w.players [1]), nil,                         "a holds nothing")
end)

T.test ("an invader's death, however it died, frees its slot for the next spawn", function ()
	local game, w = Playing ("Wave { WaveSpawn { TotalCount 3 MaxActive 1 TFBot { Class Scout } } }", "a")
	local a = w.players [1]
	game:Think ()
	Did (w)
	game:PlayerDeath (a)
	T.eq (game:GetOrder (a), nil, "holds nothing")
	w.now = 1
	game:Think ()
	T.eq (Did (w), "spawn a Scout at the gate", "again")
	w.hooks.PlayerSilentDeath (a)
	w.now = 2
	game:Think ()
	T.eq (Did (w), "spawn a Scout at the gate", "and after a silent death")
end)

T.test ("as a wave ends, the invaders left alive are killed", function ()
	local game, w = Playing ( [[
		Wave
		{
			WaveSpawn { TotalCount 1 TFBot { Class Scout } }
			WaveSpawn { Support 1 WaitBetweenSpawns 5 TFBot { Class Sniper } }
		}
	]], "a", "b")
	game:Think ()
	Did (w)
	game:PlayerDeath (w.players [1])
	w.now = 1
	game:Think ()
	T.eq (Did (w),                       "kill b", "the support left alive")
	T.eq (game:GetOrder (w.players [2]), nil,      "holds nothing")
	T.eq (#w.wins,                       1,        "the schedule over, the defenders' round")
end)

T.test ("what is no player is the world's to make, and lives until GMod says it was killed", function ()
	local game, w = Playing ("Wave { WaveSpawn { TotalCount 1 Tank { } } } Wave { WaveSpawn { TotalCount 1 Tank { } } }")
	w.objects = true
	game:Think ()
	T.eq (Did (w), "object 1 Tank", "asked of the world")
	w.now = 1
	game:Think ()
	T.eq (game.waves.model:State (), "running", "the wave waits on it")
	w.hooks.OnNPCKilled ({ id = 99 })
	game:Think ()
	T.eq (game.waves.model:State (), "running", "a stranger's death is none of its")
	local tank = game.waves.objects
	for made in pairs (tank) do w.hooks.OnNPCKilled (made) end
	game:Think ()
	T.eq (game.waves.model:State (), "between", "its death ends the wave")
	w.objects = false
	game:BeginWave ()
	game:Think ()
	game:Think ()
	T.eq (#w.wins, 1, "one the world could not make is dead at once")
end)

T.test ("the waves stand still while no round is played, as once a team has won it", function ()
	local game, w = Playing ("Wave { WaveSpawn { TotalCount 1 Tank { } } }")
	w.objects = true
	game:Think ()
	w.round = "over"
	for made in pairs (game.waves.objects) do w.hooks.OnNPCKilled (made) end
	game:Think ()
	T.eq (#w.wins, 0, "a tank blown up at the hatch as its team wins ends no wave")
	w.round = "active"
	game:RoundPrepare ()
	game:RoundStart ()
	Did (w)
	game:Think ()
	T.eq (Did (w), "object 2 Tank", "the wave begun again, its tank with it")
end)

T.test ("a dead invader waits for the waves, never respawning by itself", function ()
	local w = { players = { Player ("a", BLU), Player ("d", RED) } }
	Load (w)
	T.eq (w.hooks.PlayerDeathThink (w.players [1]), false, "the invader stays down, whatever the round's state")
	T.eq (w.hooks.PlayerDeathThink (w.players [2]), nil,   "a defender respawns as the gamemode says")
end)

T.test ("an invader who spawns holding no order is put down again", function ()
	local w = { players = { Player ("a", BLU), Player ("d", RED) } }
	Load (w)
	w.hooks.PlayerSpawn (w.players [1])
	w.hooks.PlayerSpawn (w.players [2])
	T.eq (#w.timers, 1, "only the invader")
	w.timers [1] ()
	T.eq (w.players [1].alive, false, "the invaders spawn by the waves alone")
end)

-- Rounds

T.test ("a map with no populator plays its round without waves", function ()
	local w = { noPopulator = true }
	local game = Load (w)
	game:RoundPrepare ()
	game:RoundStart ()
	game:Think ()
	T.eq (Did (w), "", "nothing asked")
end)

T.test ("the invaders win when their bomb is delivered, the wave lost; the defenders' captures end nothing", function ()
	local game, w = Playing ("Wave { WaveSpawn { TotalCount 2 TFBot { Class Scout } } }", "a")
	game:Think ()
	Did (w)
	game:TeamScored ({ team = RED, event = "flag_capture" })
	game:TeamScored ({ team = BLU, event = "round_win" })
	T.eq (#w.wins, 0, "neither ends the round")
	game:TeamScored ({ team = BLU, event = "flag_capture" })
	T.eq (#w.wins,                  1,        "the bomb")
	T.eq (w.wins [1].team,          BLU,      "the invaders'")
	T.eq (w.wins [1].forceMapReset, true,     "the map reset")
	T.eq (w.wins [1].switchTeams,   false,    "the teams kept")
	T.eq (Did (w),                  "kill a", "and the wave lost, its invaders killed")
	game:RoundPrepare ()
	game:RoundStart ()
	game:Think ()
	T.eq (Did (w), "spawn a Scout at the gate", "the same wave again")
end)

T.test ("the defenders win when the last wave ends; a wave before it is followed by the next", function ()
	local game, w = Playing (ONE_SCOUT .. " " .. ONE_SCOUT, "a")
	w.settings.mp_mvm_wave_break = 10
	game:Think ()
	game:PlayerDeath (w.players [1])
	w.now = 100
	game:Think ()
	T.eq (#w.wins, 0, "more waves")
	w.now = 109
	game:Think ()
	T.eq (game.waves.model:State (), "between", "the break is not over")
	w.now = 110
	game:Think ()
	T.eq (game.waves.model:Wave (), 2, "the next wave")
	game:PlayerDeath (w.players [1])
	w.now = 111
	game:Think ()
	T.eq (#w.wins,         1,   "the schedule is over")
	T.eq (w.wins [1].team, RED, "the defenders'")
end)

T.test ("a round's preparation forgets a wave that was to follow", function ()
	local game, w = Playing (ONE_SCOUT .. " " .. ONE_SCOUT, "a")
	w.settings.mp_mvm_wave_break = 10
	game:Think ()
	game:PlayerDeath (w.players [1])
	w.now = 1
	game:Think ()
	game:RoundPrepare ()
	Did (w)
	w.now = 200
	game:Think ()
	T.eq (Did (w), "", "no wave begins of itself")
end)

T.test ("on a map that plays no MvM its hooks answer nothing", function ()
	local w = { applies = false, players = { Player ("a", BLU) } }
	Load (w)
	T.eq (w.hooks.FlagRules (),                     nil, "the flags are left to the gamemode")
	T.eq (w.hooks.PlayerDeathThink (w.players [1]), nil, "and the dead")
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
