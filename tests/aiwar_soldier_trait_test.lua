-- The AI war's soldier as a trait (WetSands' gamemode/includes/trait_soldier.lua): the half of the
-- soldier port its two bodies share, copied into each port class, and the methods that keep the
-- war's entry, applied to each holder (an entity, or a NextBot2 input controller). A plain file on no global,
-- loading none of the war's models until a soldier first needs one.
local T = dofile ("tests/harness.lua")

local WETSANDS = "addons/sandcastle/gamemodes/wetsands/"
local TRAIT_PATH = "wetsands/gamemode/includes/trait_soldier.lua"
local TRAIT = T.File (TRAIT_PATH)
local AIWAR = WETSANDS .. "gamemode/features/aiwar/"

local function Exists (path)
	local file = io.open (path)
	if file then file:close () end
	return file ~= nil
end

-- The shared half of the port, read from features/aiwar/sv_soldier.lua and sv_gadgets.lua before
-- the trait took them in: every method a bot player's port inherited, but the route search no
-- soldier's orders ask for (RequestRoute, RouteResult, RouteStale: each body plans its own way).
local SHARED =
{
	"Announce", "Bot", "CallMedic", "CallingMedic", "CoverSpot", "Detour", "DoorAhead", "FindHealthKits", "FollowCart",
	"Gesture", "Heal", "Health", "HeldByDoor", "Hold", "HurtSince", "IsBurning", "IsDisarmed", "IsSeated", "Mark",
	"MaxHealth", "Move", "Now", "PassBlocker", "PatrolSpot", "Position", "RangeTo", "RemoveScript", "RunState",
	"Stand", "Unfollow", "UseGadget", "WanderSpot"
}

local VectorMeta = {}
local function Vector (x, y, z) return setmetatable ({ x = x or 0, y = y or 0, z = z or 0 }, VectorMeta) end
function VectorMeta.__add (a, b) return Vector (a.x + b.x, a.y + b.y, a.z + b.z) end
function VectorMeta.__sub (a, b) return Vector (a.x - b.x, a.y - b.y, a.z - b.z) end

-- The trait loaded as a file including it loads it, under a fresh environment: what it set as a
-- global, and every module it required, kept in order.
local function LoadTrait (fakes)
	local loaded = { globals = {}, required = {} }
	local env = setmetatable (
		{
			WS =
			{
				require = function (name)
					loaded.required [#loaded.required + 1] = name
					return (fakes and fakes [name]) or T.require (name)
				end
			},
			Vector = Vector,
			include = function (path) return setfenv (assert (loadfile (T.File (path))), setmetatable ({}, { __index = _G })) () end
		},
		{
			__index = _G,
			__newindex = function (t, key, value)
				loaded.globals [#loaded.globals + 1] = key
				rawset (t, key, value)
			end
		}
	)
	for key, value in pairs (fakes and fakes.globals or {}) do rawset (env, key, value) end
	loaded.trait = setfenv (assert (loadfile (TRAIT)), env) ()
	loaded.env = env
	return loaded
end

local function Sorted (set)
	local list = {}
	for name in pairs (set) do list [#list + 1] = name end
	table.sort (list)
	return list
end

T.test ("the trait is WetSands', and the war's parts that held its half are gone", function ()
	T.eq (Exists (TRAIT),                     true,  TRAIT)
	T.eq (Exists (AIWAR .. "sv_soldier.lua"), false, "no features/aiwar/sv_soldier.lua")
	T.eq (Exists (AIWAR .. "sv_gadgets.lua"), false, "no features/aiwar/sv_gadgets.lua")
	local loaded = LoadTrait ()
	local trait = loaded.trait
	T.eq (type (trait),                        "table",    "it returns its table")
	T.eq (type (trait.CreatePort),             "function", "CreatePort")
	T.eq (type (trait.CreateEntity),           "function", "CreateEntity")
	T.eq (type (trait.CreateInputController),  "function", "CreateInputController")
	T.eq (trait.ARRIVED,                       64,         "ARRIVED")
	T.eq (table.concat (loaded.globals, ", "), "",         "it sets no global")
end)

T.test ("loaded, it requires no feature; the first door mark reads its model, a punt none", function ()
	local loaded = LoadTrait ({ ["features.nbdebug.model"] = { MARK_DOOR = "door" } })
	for _, name in ipairs (loaded.required) do
		T.eq (name:match ("^features%."), nil, name .. " required as it loads")
	end
	local port = loaded.trait.CreatePort ({})
	local count = #loaded.required
	-- held by a door past its patience: the door marked for its team
	local door = { GetClass = function () return "func_door" end, EntIndex = function () return 7 end }
	port.director = { doors = { OpenFor = function () end, NoteShut = function () end } }
	port.heldBy = { door = door, since = -10 }
	port.ent = { GetPos = function () return Vector () end }
	loaded.env.hook = { Run = function () end }
	loaded.env.CurTime = function () return 0 end
	port:HeldByDoor (door)
	T.eq (loaded.required [count + 1], "features.nbdebug.model", "the first mark reads the debug model")
	-- a punt with no one in reach
	port.ent = { EyePos = function () return Vector () end }
	port.kit = { gadgets = { "punt" } }
	port.director.Map = { ToVector = function (p) return p end }
	loaded.env.ents = { FindInSphere = function () return {} end }
	loaded.env.WS.TeamNumber = function () return 2 end
	loaded.env.WS.TeamRules = { EnemyOf = function () return 3 end }
	T.eq (port:UseGadget (Vector ()), nil,       "no one to punt")
	T.eq (#loaded.required,           count + 1, "the punt reads no model")
end)

T.test ("CreatePort gives a class exactly the shared half; a method the class defines after is its own", function ()
	local trait = LoadTrait ().trait
	local class = {}
	T.eq (trait.CreatePort (class), class, "the class handed back")
	local names = Sorted (class)
	T.eq (table.concat (names, " "), table.concat (SHARED, " "), "the shared names")
	for _, name in ipairs (names) do T.eq (type (class [name]), "function", name) end
	T.eq (getmetatable (class), nil, "copied, not read through")
	function class:LookAt () return "its own" end
	function class:Position () return "its own" end
	T.eq (class:Position (), "its own", "its own replaces the shared one")
end)

T.test ("CreateEntity gives an entity class its entry's three methods; CreateInputController a BOT's", function ()
	local trait = LoadTrait ().trait
	local ENT = {}
	trait.CreateEntity (ENT)
	T.eq (table.concat (Sorted (ENT), " "), "Discharged Enlisted Enlistment", "the entity's")
	for _, method in pairs (ENT) do T.eq (type (method), "function") end
	local ent, entry = setmetatable ({ state = {} }, { __index = ENT }), {}
	ent:Enlisted (entry)
	T.eq (ent:Enlistment (),  entry, "enlisted, its entry")
	T.eq (ent.state.enlisted, entry, "in its state")
	ent:Discharged ()
	T.eq (ent:Enlistment (), nil, "discharged, none")
	local BOT = {}
	trait.CreateInputController (BOT)
	T.eq (table.concat (Sorted (BOT), " "), "Discharged Enlisted Enlistment", "the input controller's")
	local inputController, ply = setmetatable ({ state = {} }, { __index = BOT }), {}
	inputController:Enlisted (ply, entry)
	T.eq (inputController:Enlistment (ply), entry, "enlisted, the input controller's entry")
	T.eq (inputController.state.enlisted,   entry, "in the input controller's state, not the player's")
	inputController:Discharged (ply)
	T.eq (inputController:Enlistment (ply), nil, "discharged, none")
end)

-- A port of a class given the trait, over a body and a controller that record what they are asked.
local function Port (fakes)
	local loaded = LoadTrait (fakes)
	local class = loaded.trait.CreatePort ({})
	class.__index = class
	local told = {}
	local ent = { team = 2 }
	function ent:GetPos () return Vector (1, 2, 3) end
	local controller =
	{
		Map =
		{
			Point = function (v) return { x = v.x, y = v.y, z = v.z } end,
			ToVector = function (p) return Vector (p.x, p.y, p.z) end
		},
		seats = {}
	}
	function controller:IsKitReachable (kit) return kit.reachable end
	function controller:FindSeats (train) return self.seats [train] end
	function controller:Enlistment (who) return who == ent and { soldier = true } or nil end
	function controller:EjectFromCart (who, entry, train, now) told [#told + 1] = { "EjectFromCart", who, train, now } end
	return setmetatable ({ ent = ent, director = controller, team = 2 }, class), told, loaded.env
end

T.test ("its health kits: those of its team it can reach", function ()
	local port, _, env = Port ()
	local function Kit (team, reachable)
		return
		{
			reachable = reachable,
			ValidTouch = function (_, who) return team == nil or team == who.team end,
			GetPos = function () return Vector (team or 0, 0, 0) end
		}
	end
	local mine, theirs, far, anyone = Kit (2, true), Kit (3, true), Kit (2, false), Kit (nil, true)
	env.ents = { FindByClass = function (class) return class == "item_healthkit_small" and { mine, theirs, far, anyone } or {} end }
	local kits = port:FindHealthKits ()
	T.eq (#kits, 2, "its own team's and anyone's, reachable")
	T.eq (kits [1].handle, mine)
	T.eq (kits [2].handle, anyone)
	T.eq (kits [1].pos.x, 2, "where it stands, a point")
end)

T.test ("standing from its seat, it gets off beside the cart", function ()
	local port, told, env = Port ()
	env.IsValid = function (value) return value ~= nil end
	local train = {}
	port.director.seats [train] = { port.ent }
	port.ent.Seated = true
	port.seat = { train = train, index = 1 }
	T.eq (port:IsSeated (), true)
	port:Stand ()
	T.eq (port:IsSeated (),                false, "stood")
	T.eq (port.director.seats [train] [1], nil,   "its seat free")
	T.eq (port.ent.Seated, nil)
	T.eq (told [1] and told [1] [1], "EjectFromCart", "ejected through the war")
	T.eq (told [1] [3], train)
end)

T.test ("with no kit, it uses no gadget", function ()
	local port = Port ()
	T.eq (port:UseGadget ({ x = 0, y = 0, z = 0 }), nil, "no kit")
	port.kit = { gadgets = { "grenade" } }
	port.disarmed = true
	T.eq (port:UseGadget ({ x = 0, y = 0, z = 0 }), nil, "disarmed")
end)

T.test ("no source reads the war's Soldier: the port classes take the shared half from the trait", function ()
	local list, paths = io.popen ("find " .. WETSANDS .. "gamemode " .. WETSANDS .. "entities addons/sandcastle_dev -name '*.lua'"), {}
	for path in list:lines () do paths [#paths + 1] = path end
	list:close ()
	T.eq (#paths > 100, true, "the sources found")
	for _, path in ipairs (paths) do
		local file = assert (io.open (path))
		local text = file:read ("*a")
		file:close ()
		T.eq (text:match ("[Cc]ontroller%.Soldier%f[^%w_]"), nil, path)
	end
end)

-- Names the operator's review retired: NextBot2's per-bot instance of a player class is its input
-- controller, the trait creates rather than applies, and a method that does something says so.
T.test ("no source keeps a retired name: brain, the trait's Apply, Port, ApplyBrain, HealthKits, Burning", function ()
	local roots = { WETSANDS, "addons/sandcastle/gamemodes/sandcastle", "addons/sandcastle_dev", "addons/nextsoldier/lua" }
	local list, paths = io.popen ("find " .. table.concat (roots, " ") .. " -name '*.lua'"), {}
	for path in list:lines () do paths [#paths + 1] = path end
	list:close ()
	T.eq (#paths > 100, true, "the sources found")
	local trait = TRAIT_PATH:gsub ("%.", "%%.")
	for _, path in ipairs (paths) do
		local file = assert (io.open (path))
		local text = file:read ("*a")
		file:close ()
		T.eq (text:lower ():find ("brain", 1, true),       nil, path .. ": brain")
		T.eq (text:match (trait .. "\"%)%.Apply%f[^%w_]"), nil, path .. ": the trait's Apply")
		T.eq (text:match (trait .. "\"%)%.Port%f[^%w_]"),  nil, path .. ": the trait's Port")
		T.eq (text:match ("[:.]HealthKits%f[^%w_]"),       nil, path .. ": HealthKits")
		T.eq (text:match ("[:.]Burning%s*%("),             nil, path .. ": Burning")
	end
	local file = assert (io.open (TRAIT))
	local text = file:read ("*a")
	file:close ()
	T.eq (text:match ("Trait%.Apply%f[^%w_]"), nil, "the trait defines no Apply")
	T.eq (text:match ("Trait%.Port%f[^%w_]"),  nil, "the trait defines no Port")
	T.eq (text:match ("function GADGETS%."),   nil, "the gadgets are named functions")
end)

-- The war's feature models each holder required as it loaded, before it took its entry's methods
-- from the trait.
local HOLDER_FEATURES =
{
	npc_nextsoldier = "features.aiwar.arms features.aiwar.profiles",
	ws_bot_soldier = ""
}

local NPC_INIT = WETSANDS .. "entities/entities/npc_nextsoldier/init.lua"
local BOT_ROOT, BOT_NAME = "wetsands/entities/nextbots/", "ws_bot_soldier"

-- A holder's class loaded as the game loads it, under globals that record the war's feature models
-- it required: its class, and those names, sorted, each once.
local function LoadHolder (load)
	local required = {}
	local env = setmetatable (
		{
			WS =
			{
				require = function (name)
					if name:match ("^features%.") then required [name] = true end
					return T.require (name)
				end,
				PlayerModels = { For = function () return { "models/player/soldier.mdl" } end }
			},
			util = setmetatable ({ PrecacheModel = function () end }, { __index = util }),
			FindMetaTable = function () return {} end,
			scripted_ents = { GetStored = function () end },
			CreateConVar = function () return {} end,
			GetConVar = function () return { GetBool = function () return false end } end,
			Vector = Vector
		}, { __index = _G })
	local class = load (env)
	return class, table.concat (Sorted (required), " ")
end

local HOLDERS =
{
	npc_nextsoldier = function (env) return (T.LoadEntity (NPC_INIT, env)) end,
	ws_bot_soldier = function (env) return nextbot2.player.LoadClass (T.NextBotLoader (env), BOT_ROOT, BOT_NAME) end
}

T.test ("the holders take their entry's methods from the trait, and load no more of the war for it", function ()
	local sources =
	{
		npc_nextsoldier = NPC_INIT,
		ws_bot_soldier = T.File (BOT_ROOT .. BOT_NAME .. "/init.lua")
	}
	for name, load in pairs (HOLDERS) do
		local file = assert (io.open (sources [name]))
		local text = file:read ("*a")
		file:close ()
		local class, required = LoadHolder (load)
		for _, method in ipairs ({ "Enlisted", "Discharged", "Enlistment" }) do
			T.eq (text:match ("function [%w_]+[:.]" .. method .. "%f[^%w_]"), nil,        name .. " defines no " .. method .. " itself")
			T.eq (type (class [method]),                                      "function", name .. " has " .. method)
		end
		T.eq (required, HOLDER_FEATURES [name], name .. ": the war's models required as it loads")
	end
end)

T.finish ()
