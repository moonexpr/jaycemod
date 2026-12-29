-- A world for the vote controller (Sandcastle's entities/vote_controller) and its glue
-- (sv_votes.lua): fake players, convars, events, the rounds and the map cycle, the controller
-- made as GMod makes it, and the console commands players send. With wetsands, Wetsands' issues
-- (sv_vote_issues.lua) are registered too. Used by vote_controller_test and votes_controller_test.
local T = ...

local Votes = {}

local SANDCASTLE = "addons/sandcastle/gamemodes/sandcastle/"
local WETSANDS = "addons/sandcastle/gamemodes/wetsands/gamemode/"
local THINK_STEP = 0.5 -- the controller's think interval

Votes.RED, Votes.BLUE = 2, 3 -- TF2's teams
Votes.PLAYERS = "sandcastle_playersManage"

-- opts: team, held (privilege -> true), bot.
function Votes.Player (name, opts)
	opts = opts or {}
	local p =
	{
		name = name,
		team = opts.team or Votes.RED,
		held = opts.held or {},
		bot = opts.bot == true,
		got = {},
		console = {}
	}
	function p:Nick () return self.name end
	function p:IsPlayer () return true end
	function p:IsBot () return self.bot end
	function p:IsConnected () return true end
	function p:Team () return self.team end
	function p:PrintMessage (_, text) self.console [#self.console + 1] = text end
	return p
end

function Votes.Five ()
	local P = Votes.Player
	return P ("Alice"), P ("Bob"), P ("Carol"), P ("Dave"), P ("Erin")
end

-- The last event of a name a player got: its fields.
function Votes.Last (ply, name)
	for i = #ply.got, 1, -1 do
		if ply.got [i].name == name then return ply.got [i].fields end
	end
	return nil
end

-- Whether a player got an event of a name.
function Votes.Got (ply, name)
	return Votes.Last (ply, name) ~= nil
end

local NULL = setmetatable ({}, { __tostring = function () return "NULL" end })

local function Convars (opts)
	local convars =
	{
		sv_allow_votes = 1,
		sv_vote_command_delay = 2,
		mp_vote_duration = 20,
		mp_vote_cooldown = 120,
		mp_vote_map_enabled = 1,
		mp_vote_reset_enabled = 1,
		mp_vote_scramble_enabled = 1,
		mp_vote_nextmap_enabled = opts.nextmapEnabled == false and 0 or 1,
		mp_vote_support_enabled = 1,
		mp_vote_difficulty_enabled = 1,
		mapcyclefile = "mapcycle.txt",
		nextlevel = opts.nextlevel or "",
		tf_bot_difficulty = 1
	}
	for name, value in pairs (opts.convars or {}) do convars [name] = value end
	return convars
end

local function ConVar (convars, name)
	return
	{
		GetInt = function () return convars [name] end,
		GetFloat = function () return convars [name] end,
		GetString = function () return convars [name] end,
		GetBool = function () return convars [name] ~= 0 end,
		SetInt = function (_, value) convars [name] = value end
	}
end

-- The controller as GMod makes one: its class's methods, its network vars, its Initialize.
local function CreateController (ENT)
	local ent = setmetatable ({ dt = {} }, { __index = ENT })
	function ent:NetworkVar (_, _, name)
		self ["Get" .. name] = function (e) return e.dt [name] or 0 end
		self ["Set" .. name] = function (e, value) e.dt [name] = value end
	end
	function ent:SetNoDraw () end
	function ent:SetSolid () end
	function ent:SetMoveType () end
	function ent:NextThink (at) self.nextThink = at end
	ent:SetupDataTables ()
	ent:Initialize ()
	return ent
end

-- players: the humans (a list the test may change); opts: cycle, maplist, navs, nextlevel,
-- nextmapEnabled, convars, active (the rounds running; true unless false), wetsands.
function Votes.World (players, opts)
	opts = opts or {}
	local s =
	{
		now = 100,
		players = players,
		hooks = {},
		concommands = {},
		commands = {},
		kicked = {},
		restarts = 0,
		scrambles = 0,
		scramblePending = false,
		active = opts.active ~= false,
		cycle = opts.cycle or "cp_dustbowl\n// a comment\n\npl_badwater\n",
		match =
		{
			winlimit = 0,
			maxrounds = 0,
			timelimit = 0,
			roundsPlayed = 0,
			timeLeft = 0,
			scores = { 0, 0 },
			over = false
		},
		maplist = opts.maplist or { "cp_steel", "koth_viaduct", "pl_badwater", "pl_goldrush", "pl_upward" },
		filter = "^pl_|^cp_|^koth_",
		map = "pl_upward",
		handicaps = {},
		supported = 0,
		convars = Convars (opts)
	}
	local meshed = { cp_steel = true, koth_viaduct = true, pl_badwater = true, pl_goldrush = true, pl_upward = true }
	s.navs = opts.navs or meshed
	for _, p in ipairs (players) do
		function p:Kick (reason) s.kicked [#s.kicked + 1] = { ply = self, reason = reason } end
	end

	local function Deliver (ply, name, fields)
		ply.got [#ply.got + 1] = { name = name, fields = fields }
	end

	local host =
	{
		Active = function () return s.active end,
		GameplayStopped = function () return false end
	}
	local GM = {}
	local env
	env = setmetatable (
		{
			GM = GM,
			NULL = NULL,
			CurTime = function () return s.now end,
			IsValid = function (v) return v ~= nil and v ~= NULL and v ~= false end,
			player = { GetHumans = function () return s.players end },
			ents = { FindByClass = function () return { s.controller } end },
			hook = { Add = function (name, _, fn) s.hooks [name] = fn end },
			concommand = { Add = function (name, fn) s.concommands [name] = fn end },
			net2 = { OnReady = function (_, fn) s.ready = fn end },
			game_events =
			{
				Fire = function (name, fields, options)
					local to = options and options.to
					if type (to) == "table" then return Deliver (to, name, fields) end
					for _, p in ipairs (s.players) do
						if to == nil or p:Team () == to then Deliver (p, name, fields) end
					end
				end
			},
			privileges =
			{
				PLAYERS = Votes.PLAYERS,
				HasAccess = function (ply, name) return ply.held [name] == true end
			},
			round_manager = { Preserve = function (class) s.preserved = class end },
			gameplay_system =
			{
				Rounds =
				{
					RestartRound = function () s.restarts = s.restarts + 1 end,
					ScheduleScramble = function () s.scrambles = s.scrambles + 1 end,
					ScramblePending = function () return s.scramblePending end,
					MatchEndFacts = function () return s.match end,
					Maplist = function () return s.maplist, s.filter end
				}
			},
			GetConVar = function (name) return ConVar (s.convars, name) end,
			game = { GetMap = function () return s.map end },
			team = { GetName = function (t) return ({ [Votes.RED] = "RED", [Votes.BLUE] = "BLU" }) [t] end },
			-- a draw is the first of its range
			math = setmetatable ({ random = function (a, b) if b then return a end return 1 end }, { __index = math }),
			file =
			{
				Read = function (path, where)
					assert (path == "cfg/mapcycle.txt" and where == "GAME", path)
					return s.cycle
				end,
				Exists = function (path, where)
					assert (where == "GAME", where)
					local map = assert (path:match ("^maps/(.+)%.nav$"), path)
					return s.navs [map] == true
				end
			},
			RunConsoleCommand = function (...) s.commands [#s.commands + 1] = table.concat ({ ... }, " ") end,
			PrintMessage = function () end,
			print = function () end,
			HUD_PRINTTALK = 3,
			HUD_PRINTCONSOLE = 2,
			SOLID_NONE = 0,
			MOVETYPE_NONE = 0,
			TRANSMIT_ALWAYS = 0,
			WS =
			{
				require = T.require,
				TEAM_RED = Votes.RED,
				TEAM_BLUE = Votes.BLUE,
				Handicap = function () return { Supported = function () return s.supported end } end,
				GrantHandicap = function (t) s.handicaps [#s.handicaps + 1] = t end
			}
		}, { __index = _G })

	-- the running gamemode: Sandcastle's GM, or Wetsands' on it
	local gamemode = GM
	function GM:Include (name)
		if name == "round_host" then return host end
		return T.GAMEMODE:Include (name)
	end
	function GM:VoteController () return s.controller end
	env.GAMEMODE = gamemode
	env.include = T.Include
	setfenv (assert (loadfile (SANDCASTLE .. "gamemode/sv_votes.lua")), env) ()
	if opts.wetsands then
		local wetsands = setmetatable ({ BaseClass = GM }, { __index = GM })
		env.GM = wetsands
		setfenv (assert (loadfile (WETSANDS .. "sv_vote_issues.lua")), env) ()
		env.GM, env.GAMEMODE = GM, wetsands
	end
	local ENT = T.LoadEntity (SANDCASTLE .. "entities/entities/vote_controller/init.lua", env)
	s.ENT = ENT
	s.controller = CreateController (ENT)

	-- Time passes as the server thinks, a think a THINK_STEP.
	function s.Advance (seconds)
		local target = s.now + seconds
		while s.now < target do
			s.now = math.min (target, s.now + THINK_STEP)
			s.controller:Think ()
		end
	end

	-- A player's console commands, as the SDK's.
	function s.CallVote (ply, issue, details)
		s.concommands.callvote (ply, "callvote", { issue, details })
	end

	function s.Vote (ply, option)
		s.concommands.vote (ply, "vote", { "option" .. option })
	end

	function s.ListIssues (ply)
		s.concommands.listissues (ply, "listissues", {})
		return Votes.Last (ply, "sand_vote_issues").issues
	end

	return s
end

return Votes
