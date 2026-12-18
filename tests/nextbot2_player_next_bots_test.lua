-- player.GetNextBots (bIncludeRegularNextBots), beside GMod's player.GetBots: the bot players
-- NextBot2 drives, a new list; with true, also the players GMod's own player.CreateNextBot made.
-- nextbot2.player.NextBots (bots, includeRegular) is what it asks of player.GetBots's list. Only
-- the binary tells GMod's NextBot players from engine bots, by its reader engine.IsNextBotPlayer
-- (.workbench/experiments/gmod-nextbot-players in the addon). Over fakes of the services.
local T = dofile ("tests/harness.lua")
local Player = nextbot2.player

local CLASS = "test_next_bots"
Player.Register (CLASS,
	{
		Initialize = function () end,
		OnRemove = function () end,
		UpdateMove = function () end,
		Think = function () end,
		BodyUpdate = function () end
	}
)

-- A player of a kind: "nextbot2", one player.CreateNextBot2 made; "gmod", one GMod's
-- player.CreateNextBot made; "engine", an engine bot (the bot command).
local function Bot (kind, index) return { kind = kind, index = index } end

-- The binary's reader: a NextBot player is one either library made, by its class.
local function IsNextBotPlayer (ply) return ply.kind == "nextbot2" or ply.kind == "gmod" end

local services

local function Install (engine)
	services = { hooks = {} }
	services.Engine = engine
	function services.CreateBot () return nil end
	function services.Now () return 0 end
	function services.Angle () return {} end
	function services.RunConCommand () return false end
	function services.AddHook (name, _, fn) services.hooks [name] = fn end
	Player.Install (services)
end

local function Engine ()
	return
	{
		Insert = function () end,
		DispatchVInputs = function () end,
		ComputePath = function () end,
		IsNextBotPlayer = IsNextBotPlayer
	}
end

-- A NextBot2 bot player driven by a class, and how to take it away again.
local function Driven (index)
	local ply = Bot ("nextbot2", index)
	Player.Attach (ply, CLASS)
	return ply
end

local function Remove (ply) services.hooks.EntityRemoved (ply) end

local function Names (list)
	local names = {}
	for i, ply in ipairs (list) do names [i] = ply.kind .. ply.index end
	return table.concat (names, " ")
end

T.test ("NextBots lists, of the bots given, those NextBot2 drives, in their order", function ()
	Install (Engine ())
	local first, second = Driven (1), Driven (2)
	local engineBot, gmodBot, unclassed = Bot ("engine", 3), Bot ("gmod", 4), Bot ("nextbot2", 5)
	local bots = { second, engineBot, gmodBot, first, unclassed }
	T.eq (Names (Player.NextBots (bots)),        "nextbot22 nextbot21", "no engine bot, GMod's or one of no class")
	T.eq (Names (Player.NextBots (bots, false)), "nextbot22 nextbot21", "false as nil")
	Remove (first)
	Remove (second)
end)

T.test ("with includeRegular, GMod's own NextBot players too, and still no engine bot", function ()
	Install (Engine ())
	local driven = Driven (1)
	local bots = { Bot ("gmod", 2), Bot ("engine", 3), driven, Bot ("gmod", 4) }
	T.eq (Names (Player.NextBots (bots, true)), "gmod2 nextbot21 gmod4", "in the order given")
	Remove (driven)
end)

T.test ("each call gives a new list, and an empty one where none is driven", function ()
	Install (Engine ())
	local bots = { Bot ("engine", 1) }
	local a, b = Player.NextBots (bots), Player.NextBots (bots)
	T.eq (#a,                          0,    "none")
	T.eq (a ~= b,                      true, "a new table each call")
	T.eq (#Player.NextBots ({}, true), 0,    "no bots at all")
end)

T.test ("a removed bot is no longer listed", function ()
	Install (Engine ())
	local ply = Driven (1)
	Remove (ply)
	T.eq (#Player.NextBots ({ ply }), 0, "its input controller gone with it")
end)

T.test ("with includeRegular, a player of no class the binary made is listed, one Of does not know", function ()
	Install (Engine ())
	local unclassed = Bot ("nextbot2", 1)
	T.eq (Names (Player.NextBots ({ unclassed, Bot ("engine", 2) }, true)), "nextbot21", "listed once")
end)

T.test ("with includeRegular and the binary absent or unbound, NextBots is refused naming why", function ()
	-- what nextbot2/sh_init.lua installs where the binary is missing, and an engine that did not bind
	for _, refused in ipairs ({ "gmsv_nextbot2 is not installed", "the engine's server.dll was not found" }) do
		Install ({ refused = refused })
		local ok, why = pcall (Player.NextBots, { Bot ("gmod", 1) }, true)
		T.eq (ok,                                                      false, "refused")
		T.eq (tostring (why):find ("IsNextBotPlayer", 1, true) ~= nil, true,  "names the reader: " .. tostring (why))
		T.eq (tostring (why):find (refused, 1, true) ~= nil,           true,  "and why: " .. tostring (why))
		T.eq (#Player.NextBots ({ Bot ("gmod", 1) }),                  0,     "false asks nothing of the binary")
	end
end)

T.test ("with includeRegular and a bound binary without the reader, NextBots is refused saying so", function ()
	local engine = Engine ()
	engine.IsNextBotPlayer = nil
	Install (engine)
	local ok, why = pcall (Player.NextBots, { Bot ("gmod", 1) }, true)
	T.eq (ok,                                                         false, "refused")
	T.eq (tostring (why):find ("no IsNextBotPlayer", 1, true) ~= nil, true,  "names what it lacks: " .. tostring (why))
end)

T.test ("nextbot2.player.All is gone", function ()
	T.eq (rawget (Player, "All"), nil, "player.GetNextBots lists them")
end)

T.test ("the server's player.GetNextBots asks NextBots of player.GetBots, as player.CreateNextBot2 is made", function ()
	local file = assert (io.open (T.File (T.NEXTBOT2_INIT)))
	local text = file:read ("*a")
	file:close ()
	local server = text:match ("\nif SERVER then\n(.-)\nend\n")
	T.eq (server ~= nil, true, "a server block")
	local body = server:match ("function player%.GetNextBots %(bIncludeRegularNextBots%)\n(.-)\n\tend")
	T.eq (body ~= nil, true, "defined on GMod's player library, on the server alone")
	T.eq (body:find ("nextbot2.player.NextBots (player.GetBots (), bIncludeRegularNextBots)", 1, true) ~= nil, true,
		"over player.GetBots")
end)

T.finish ()
