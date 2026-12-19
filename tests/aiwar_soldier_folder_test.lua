-- The soldier's folder (Wetsands' entities/soldier/): the war's behaviours as the soldier's own,
-- beside both of its bodies (entities/entities/npc_nextsoldier/, entities/nextbots/player_beachbot/).
-- Its files are modules named entities.soldier.<file>, which the gamemode's require and the
-- harness's find under entities/ and load without making a global of that name.
local T = dofile ("tests/harness.lua")

local WETSANDS = "addons/sandcastle/gamemodes/wetsands/"
local FOLDER = WETSANDS .. "entities/soldier/"
-- The folder's files, each the module entities.soldier.<file>.
-- In the order they may require one another: a file requires only files before it.
local PARTS =
{
	"doctrine", "situation", "travel", "objective", "retreat", "carnage", "sniper", "intention"
}
-- The war's models the folder reads, which are features' and make the global features as they load.
local FEATURES = { "battle_brawlers.model", "battle_brawlers.health", "battle_brawlers.sniper", "includes.nbdebug.model" }

-- The lines a shell command prints.
local function Lines (command)
	local pipe = assert (io.popen (command))
	local lines = {}
	for line in pipe:lines () do lines [#lines + 1] = line end
	pipe:close ()
	return lines
end

local function Read (path)
	local file = assert (io.open (path))
	local text = file:read ("*a")
	file:close ()
	return text
end

local function Sorted (set)
	local list = {}
	for item in pairs (set) do list [#list + 1] = item end
	table.sort (list)
	return list
end

-- The folder's modules package.loaded has, sorted.
local function LoadedParts ()
	local loaded = {}
	for name in pairs (package.loaded) do
		if name:find ("^entities%.soldier%.") then loaded [name] = true end
	end
	return Sorted (loaded)
end

-- shared_loader.lua run over fakes of what the game gives it, as Wetsands: its WS, and the LUA
-- paths it compiled. compile (path) gives a path's chunk, or nil for an empty one.
local function Loader (compile)
	local compiled = {}
	local env
	env = setmetatable (
		{
			GM = { FolderName = "wetsands" },
			SERVER = false,
			CLIENT = false,
			WS = { Logger = function () return function () end end },
			include = function () end,
			CompileFile = function (path)
				compiled [#compiled + 1] = path
				return compile and compile (path) or function () end
			end
		}, { __index = _G })
	env._G = env
	setfenv (assert (loadfile (T.ROOT .. "shared_loader.lua")), env) ()
	return env.WS, compiled
end

T.test ("a module named entities.<...> is a file of the gamemode's entities/, in the harness and the game", function ()
	T.eq (T.Path ("entities.soldier.doctrine"), FOLDER .. "doctrine.lua", "the harness's path")
	local WS = Loader ()
	T.eq (WS.ModuleFile ("entities.soldier.doctrine"), "wetsands/entities/soldier/doctrine.lua", "the game's")
	T.eq (WS.ModuleFile ("battle_brawlers.model"), "wetsands/gamemode/battle_brawlers/model.lua", "a feature's model")
	T.eq (WS.ModuleFile ("games.gameplay.teams"), "wetsands/gamemode/includes/gameplay/teams.lua", "a games module")
end)

-- Lua's module builds a new module's dotted name in the globals, as features and includes are
-- built; it takes the table package.loaded already has for the name without doing so.
T.test ("the game's require loads a module of entities/ without making a global of its name", function ()
	local NAME = "entities.fake_folder.fake_part"
	local WS = Loader (function (path)
		if path ~= "wetsands/entities/fake_folder/fake_part.lua" then return nil end
		return assert (loadstring ("module (...)\nVALUE = 7"))
	end)
	local before = {}
	for key in pairs (_G) do before [key] = true end
	local module = WS.require (NAME)
	package.loaded [NAME] = nil
	T.eq (module.VALUE,            7,    "the module, loaded")
	T.eq (module._NAME,            NAME, "named as module names one")
	T.eq (rawget (_G, "entities"), nil,  "no global entities")
	for key in pairs (_G) do T.eq (before [key], true, "the global " .. tostring (key) .. " was there before") end
end)

-- Neither body requires an action's file as it registers: a map with no war loads none of the folder.
-- Run before anything here requires the folder.
T.test ("the soldier's bodies load none of the folder as they register", function ()
	local env = setmetatable (
		{
			WS =
			{
				require = T.require,
				PlayerModels = { For = function () return { "models/player/soldier.mdl" } end }
			},
			util = setmetatable ({ PrecacheModel = function () end }, { __index = util }),
			FindMetaTable = function () return {} end,
			scripted_ents = { GetStored = function () end },
			CreateConVar = function () return {} end,
			GetConVar = function () return { GetBool = function () return false end } end,
			Vector = function (x, y, z) return { x = x or 0, y = y or 0, z = z or 0 } end
		}, { __index = _G })
	T.LoadEntity (WETSANDS .. "entities/entities/npc_nextsoldier/init.lua", env)
	T.eq (table.concat (LoadedParts (), " "), "", "after npc_nextsoldier")
	nextbot2.player.LoadClass (T.NextBotLoader (env), "wetsands/entities/nextbots/", "player_beachbot")
	T.eq (table.concat (LoadedParts (), " "), "", "after player_beachbot")
end)

T.test ("loading the soldier's folder adds no key to the globals", function ()
	for _, name in ipairs (FEATURES) do T.require (name) end
	local before = {}
	for key in pairs (_G) do before [key] = true end
	for _, part in ipairs (PARTS) do T.require ("entities.soldier." .. part) end
	local added = {}
	for key in pairs (_G) do
		if not before [key] then added [tostring (key)] = true end
	end
	T.eq (table.concat (Sorted (added), " "), "",     "globals added")
	T.eq (rawget (_G, "entities"),            nil,    "no global entities")
	T.eq (#LoadedParts (),                    #PARTS, "each part is in package.loaded")
end)

T.test ("the war's old folder of behaviours is gone, and nothing names it", function ()
	local old = WETSANDS .. "gamemode/battle_brawlers/" .. "nextsoldier/"
	local folder = io.open (old .. ".")
	if folder then folder:close () end
	T.eq (folder, nil, old .. " exists")
	local roots = "addons/sandcastle addons/sandcastle_dev addons/wartactics tests .workbench/bin"
	local names = "-e 'battle_brawlers." .. "nextsoldier' -e 'battle_brawlers/" .. "nextsoldier'"
	T.eq (table.concat (Lines ("grep -rIlF --exclude-dir=.git " .. names .. " " .. roots), " "), "", "files naming it")
end)

-- Every name the war's one module of behaviours had before it became this folder, and its type.
-- Values are not compared: the move is word for word, and a tuning is no contract.
local RECORDED =
{
	AMBUSH_LOOKOUT = "number", AMBUSH_PATIENCE = "number", AMBUSH_RADIUS = "number", Across = "function",
	BLOCK_COLUMNS = "number", BLOCK_DEPTH = "number", BLOCK_LEAD = "number", BLOCK_SPREAD = "number",
	BOUND_RADIUS = "number", BREACH_LEAD = "number", Behind = "function", CALL_MEDIC_COOLDOWN = "number",
	CHASES = "table", CHASE_COOLDOWN = "number", CHASE_LEASH = "number", CHASE_LOST = "number",
	COVER_CLAIM = "number", COVER_RADIUS = "number", ChaseWanted = "function", DEFEND_ARRIVE = "number",
	DEFEND_DEPTH = "number", DEFEND_LEAD = "number", DEFEND_LEASH = "number", DEFEND_ROWS = "number",
	DETOUR_TIME = "number", DoctrineOf = "function", ESCORT_ARRIVE = "number", ESCORT_LEAD = "number",
	ESCORT_LEASH = "number", ESCORT_SPHERE_LEAD = "number", EXPLORE_ROLE = "table", EnemyLine = "function",
	EntryPoint = "function", FIND_HEALTH_TIME = "number", FLANK_ARRIVE = "number", FLANK_TIME = "number",
	FOLLOW_SLACK = "number", FOLLOW_SPACING = "number", Focus = "function", GADGET_INTERVAL = "number",
	GADGET_RANGE = "number", GATE_ROW = "number", GATE_SPACING = "number", GATE_STANDOFF = "number",
	GLANCES = "table", GLANCE_TIME = "number", GateSpot = "function", Goal = "function", HEALED = "number",
	HEAL_RANGE = "number", HEARD_MEMORY = "number", HOP_DISTANCE = "number", HUNT_CLOSE = "number",
	Hunting = "function", InSphere = "function", InitialAction = "function", JobOf = "function", KIND = "string",
	LATERAL = "number", LATERAL_STEPS = "number", LYING_IN_WAIT = "string", Lateral = "function",
	MAX_REPATHS = "number", MEDIC_LOSE = "number", MEDIC_STANDOFF = "number", MEDIC_TREATING = "number",
	MUSTER_ARRIVE = "number", MUSTER_PATIENCE = "number", MUSTER_WALK_LIMIT = "number", NewState = "function",
	PANIC = "string", PATIENT_HURT = "number", PATROL_GIVE_UP = "number", PATROL_RADIUS = "number",
	PATROL_REST = "number", PATROL_SHIFT = "number", PAYLOAD = "table", PUSH_ARRIVE = "number",
	PUSH_LEASH = "number", PUSH_RING = "number", PickPatient = "function", RAID_ARRIVE = "number",
	RAID_LEASH = "number", RAID_ROAM = "number", RAID_SHIFT = "number", REGROUP_RANGE = "number",
	REPATH_AGAIN = "number", RETREAT_COOLDOWN = "number", RETREAT_COVER = "number", RETREAT_DISTANCE = "number",
	RETREAT_RECOVER = "number", RETREAT_TIME = "number", RETRY_WAIT = "number", ROAM_REST = "number",
	ROLES = "table", RUN = "string", RUSH = "string", Ring = "function", SCAN_PERIOD = "number",
	SIDESTEP_DISTANCE = "number", SIDESTEP_TIME = "number", SPECIAL_KINDS = "table", SPHERE_ENTER = "number",
	SPHERE_HEIGHT = "number", SPOT_ARRIVE = "number", SPRING_GRACE = "number", SPRING_RANGE = "number",
	SQUAD_SPACING = "number", STACK_BACK = "number", STACK_GATHER = "number", STACK_PATIENCE = "number",
	STATION = "number", STUCK_PROGRESS = "number", STUCK_TIME = "number", SUPPORT_ARRIVE = "number",
	SUPPORT_BEHIND = "number", SUPPORT_LEASH = "number", SUPPORT_SPHERE = "number", Snipes = "function",
	SupportSphere = "function", TeamContact = "function", WALK = "string", WANDER_ARRIVE = "number",
	WANDER_GIVE_UP = "number", WANDER_REST = "number", WAYPOINT_RADIUS = "number", WatchPoint = "function",
	ZONE_SHUFFLE = "number"
}

T.test ("every name the old module had is a name, of its type, of exactly one module of the folder", function ()
	local problems = {}
	for name, kind in pairs (RECORDED) do
		local holders = {}
		for _, part in ipairs (PARTS) do
			local value = rawget (T.require ("entities.soldier." .. part), name)
			if value ~= nil then holders [#holders + 1] = part .. " (" .. type (value) .. ")" end
		end
		local held = table.concat (holders, ", ")
		if #holders ~= 1 or not held:find ("(" .. kind .. ")", 1, true) then
			problems [#problems + 1] = name .. ", a " .. kind .. ": " .. (held == "" and "nowhere" or held)
		end
	end
	table.sort (problems)
	T.eq (table.concat (problems, "; "), "", "names lost, doubled or changed")
end)

-- The actions the folder registers, each with what it derives from.
local ACTIONS =
{
	Travel = "Action", BeachBotChase = "Action", Objective = "Action", BeachBotIdle = "Action",
	BeachBotWeakTravel = "Travel", BeachBotHumiliated = "Action", BBotSeekAndDestroy = "Action",
	BBotRetreatToCover = "Action", BeachBotFindHealth = "Action", BeachBotCallMedic = "Action",
	BeachBotOpenDoor = "Action", BBotStrategyMonitor = "Action", BeachBotMonitor = "Action",
	BeachBotSniperLurk = "Action", BeachBotSniperAttack = "Action"
}

-- The file of the folder that extends each.
local ACTION_FILES =
{
	Travel = "travel", BeachBotChase = "travel", BeachBotOpenDoor = "travel", Objective = "objective",
	BeachBotIdle = "objective", BBotRetreatToCover = "retreat", BeachBotFindHealth = "retreat",
	BeachBotCallMedic = "retreat", BeachBotHumiliated = "carnage", BBotSeekAndDestroy = "carnage",
	BeachBotWeakTravel = "carnage", BeachBotSniperLurk = "sniper", BeachBotSniperAttack = "sniper",
	BBotStrategyMonitor = "intention", BeachBotMonitor = "intention"
}

T.test ("the folder registers the war's fifteen actions by the names and bases they had", function ()
	T.require ("entities.soldier.intention")
	for name, base in pairs (ACTIONS) do
		T.eq (action_registry.Exists (name), true, name .. " is registered")
		T.eq (action_registry.BaseOf (name), base, name .. "'s base")
		local class = action_registry.Get (name)
		local defined = debug.getinfo (rawget (class, "Update") or rawget (class, "Init"), "S").short_src
		T.eq (defined:match ("entities/soldier/([%w_]+)%.lua$"), ACTION_FILES [name], name .. "'s file")
	end
	action_registry.Check ()
end)

T.test ("the folder is exactly its ten files", function ()
	local found = Lines ("find " .. FOLDER .. " -mindepth 1 | sort")
	local expected = {}
	for _, part in ipairs (PARTS) do expected [#expected + 1] = FOLDER .. part .. ".lua" end
	table.sort (expected)
	T.eq (table.concat (found, " "), table.concat (expected, " "), "the folder's files")
end)

-- A file's code: its text less its comments.
local function Code (path)
	local lines = {}
	for line in io.lines (path) do lines [#lines + 1] = (line:gsub ("%-%-.*$", "")) end
	return table.concat (lines, "\n")
end

-- The folder's modules a file's code names (entities.soldier.<part>), sorted, each once.
local function PartsNamed (path)
	local named = {}
	for part in Code (path):gmatch ("entities%.soldier%.([%w_]+)") do named [part] = true end
	return table.concat (Sorted (named), " ")
end

T.test ("a file of the folder requires only files before it, and the doctrine none", function ()
	local place = {}
	for index, part in ipairs (PARTS) do place [part] = index end
	for index, part in ipairs (PARTS) do
		for named in PartsNamed (FOLDER .. part .. ".lua"):gmatch ("[%w_]+") do
			T.eq (place [named] ~= nil and place [named] < index, true, part .. ".lua names " .. named)
		end
	end
	local doctrine = Code (FOLDER .. "doctrine.lua")
	T.eq (PartsNamed (FOLDER .. "doctrine.lua"),      "",  "doctrine.lua names no file of the folder")
	T.eq (doctrine:find ("action_registry", 1, true), nil, "doctrine.lua names no registry")
	T.eq (doctrine:find ("%f[%w_]Extend%f[^%w_]"),    nil, "doctrine.lua extends no action")
	T.eq (PartsNamed (FOLDER .. "intention.lua"), "carnage doctrine objective retreat situation sniper travel",
		"intention.lua requires the folder's seven other parts, so requiring it registers every action")
end)

local AIWAR = WETSANDS .. "gamemode/battle_brawlers/"

T.test ("the war reads the folder for its doctrine and its intention alone", function ()
	local readers = {}
	for _, path in ipairs (Lines ("find " .. AIWAR .. " -name '*.lua' | sort")) do
		local named = PartsNamed (path)
		if named ~= "" then readers [#readers + 1] = path:sub (#AIWAR + 1) .. ": " .. named end
		if path:find ("/scenario/", 1, true) and named ~= "" then T.eq (named, "doctrine", path) end
	end
	T.eq (table.concat (readers, "; "), table.concat (
		{
			"inspect.lua: doctrine", "scenario/control_points.lua: doctrine", "scenario/ctf.lua: doctrine",
			"scenario/defuse.lua: doctrine", "scenario/freeform.lua: doctrine", "scenario/hostage.lua: doctrine",
			"scenario/mvm.lua: doctrine", "scenario/payload.lua: doctrine",
			"sv_commands.lua: doctrine", "sv_enlist.lua: doctrine", "sv_missions.lua: doctrine",
			"sv_report.lua: doctrine intention"
		}, "; "), "the war's readers")
end)

-- Each body makes its own directed intention as it enlists, so each names the tree's root.
T.test ("neither body names an action's file: the NPC the intention alone, the bot class its doctrine too", function ()
	local function Named (folder)
		local named = {}
		for _, path in ipairs (Lines ("find " .. WETSANDS .. folder .. " -name '*.lua'")) do
			for part in PartsNamed (path):gmatch ("[%w_]+") do named [part] = true end
		end
		return table.concat (Sorted (named), " ")
	end
	T.eq (Named ("entities/entities/npc_nextsoldier/"), "intention",          "npc_nextsoldier")
	T.eq (Named ("entities/nextbots/player_beachbot/"), "doctrine intention", "player_beachbot")
end)

-- The actions reach the war through their state's war alone, and name neither body, no hook, no
-- convar and nothing of the gamemode's WS: what they ask of the war is the port its director gives.
T.test ("the folder names no body and no gamemode glue, and asks the war three things", function ()
	local features, asked = {}, {}
	for _, part in ipairs (PARTS) do
		local code = Code (FOLDER .. part .. ".lua")
		for _, pattern in ipairs ({ "npc_nextsoldier", "player_beachbot", "%f[%w_]WS%.", "%f[%w_]hook%.", "%f[%w_]Controller%f[^%w_]", "GetConVar" }) do
			T.eq (code:match (pattern), nil, part .. ".lua names " .. pattern)
		end
		for name in code:gmatch ("battle_brawlers%.[%w_]+") do features [name] = true end
		for name in code:gmatch ("includes%.[%w_]+%.[%w_]+") do features [name] = true end
		for name in code:gmatch ("%f[%w_]war:([%w_]+)") do asked [name] = true end
	end
	T.eq (table.concat (Sorted (features), " "),
		"battle_brawlers.health battle_brawlers.model battle_brawlers.sniper includes.nbdebug.model", "the war's models read")
	T.eq (table.concat (Sorted (asked), " "), "Field FireTeamMembers Member", "asked of the war")
end)

T.test ("clients are sent none of the folder", function ()
	local Realms = system.realms
	local port = {}
	function port:Find (dir)
		local function Names (kind)
			local names = {}
			for _, path in ipairs (Lines ("find " .. T.File (dir) .. " -mindepth 1 -maxdepth 1 -type " .. kind)) do
				names [#names + 1] = path:match ("([^/]+)$")
			end
			return names
		end
		return Names ("f"), Names ("d")
	end
	local sent = {}
	for _, path in ipairs (Realms.ClientFiles (port, Realms.CLIENT_DIRS)) do
		if path:find ("soldier/", 1, true) and not path:find ("nextsoldier/", 1, true) then sent [#sent + 1] = path end
		if path:find ("^entities/") then sent [#sent + 1] = path end
	end
	T.eq (table.concat (sent, " "), "", "files of the folder sent")
end)

-- In a module (...) file a name that is neither a local nor the module's own is a nil global,
-- with no error until its line runs: a helper or constant a cut left in another file would fail
-- only where it is used, on paths (the ambush, the assault, the carnage) no other test may reach.
-- Read from the file's bytecode, never run: each global it reads (GGET) after its module (...),
-- at its top level or in a function, that it does not set at its top level (GSET), as "name:line".
local function FreeNames (path)
	local util, vmdef, bit = require ("jit.util"), require ("jit.vmdef"), require ("bit")
	local moduleLine, number = nil, 0
	for line in io.lines (path) do
		number = number + 1
		if line:match ("^module %(") then
			moduleLine = number
			break
		end
	end
	assert (moduleLine, path .. " is no module (...) file")
	local own, reads = { _M = true, _NAME = true, _PACKAGE = true }, {}
	local function Walk (fn, isTopLevel)
		local info = util.funcinfo (fn)
		for pc = 1, info.bytecodes - 1 do
			local instruction = util.funcbc (fn, pc)
			local op = bit.band (instruction, 0xff)
			local opName = vmdef.bcnames:sub (op * 6 + 1, op * 6 + 6):gsub ("%s", "")
			if opName == "GGET" or opName == "GSET" then
				local name = util.funck (fn, -bit.rshift (instruction, 16) - 1)
				local line = util.funcinfo (fn, pc).currentline
				if opName == "GSET" and isTopLevel and line > moduleLine then own [name] = true end
				if opName == "GGET" and line > moduleLine then reads [#reads + 1] = { name = name, line = line } end
			end
		end
		for index = -1, -info.gcconsts, -1 do
			local constant = util.funck (fn, index)
			if type (constant) == "proto" then Walk (constant, false) end
		end
	end
	Walk (assert (loadfile (path)), true)
	local free = {}
	for _, read in ipairs (reads) do
		if not own [read.name] then free [#free + 1] = read.name .. ":" .. read.line end
	end
	return free
end

T.test ("the bytecode reader finds a name a file reads and does not set", function ()
	local path = os.tmpname ()
	local file = assert (io.open (path, "w"))
	file:write ("local print = print\nmodule (...)\nOWN = 1\nfunction Show () print (OWN, LEFT_BEHIND) end\n")
	file:close ()
	local free = FreeNames (path)
	os.remove (path)
	T.eq (table.concat (free, " "), "LEFT_BEHIND:4", "free names")
end)

T.test ("no file of the folder reads a name it neither sets nor holds in a local", function ()
	for _, part in ipairs (PARTS) do
		T.eq (table.concat (FreeNames (FOLDER .. part .. ".lua"), " "), "", part .. ".lua's free names")
	end
end)

-- The constants the war's tuner sets while it runs (wartactics.tuning's "orders"), from its text.
local function TunedNames ()
	local names = {}
	for name in Read ("addons/wartactics/lua/wartactics/tuning.lua"):gmatch ('%("orders",%s*"([%u_]+)"') do
		names [#names + 1] = name
	end
	return names
end

T.test ("the tuner's constants are the doctrine's, and a value set is read at the next call", function ()
	local Doctrine = T.require ("entities.soldier.doctrine")
	local tuned = TunedNames ()
	T.eq (#tuned > 0, true, "the tuner declares constants for orders")
	for _, name in ipairs (tuned) do T.eq (type (rawget (Doctrine, name)), "number", "doctrine.lua's " .. name) end
	local tuner = wartactics.tuning.Tuner.New (
		{
			tactics = wartactics.fireteam,
			lanes = wartactics.lanes,
			orders = Doctrine,
			squad = wartactics.squad
		}
	)
	local default = Doctrine.LATERAL
	T.eq (tuner:Set ("orders.LATERAL", tostring (default + 10)), true,         "set")
	T.eq (Doctrine.LATERAL,                                      default + 10, "the module's value")
	T.eq (Doctrine.Lateral (1),                                  default + 10, "a function of the doctrine reads it")
	T.eq (tuner:Reset ("orders.LATERAL"),                        true,         "reset")
	T.eq (Doctrine.LATERAL,                                      default,      "back to its default")
end)

-- A tuned constant a file copied into a local as it loaded (a top-level local made from it) would
-- stop following the tuner, with no error.
T.test ("no file of the folder copies a tuned constant into a local", function ()
	for _, part in ipairs (PARTS) do
		local text = Read (FOLDER .. part .. ".lua")
		for _, name in ipairs (TunedNames ()) do
			T.eq (text:match ("\nlocal [%w_, ]+=[^\n]*Doctrine%." .. name .. "%f[^%w_]"), nil, part .. ".lua binds " .. name)
		end
	end
end)

T.finish ()
