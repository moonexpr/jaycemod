-- NextBot2's binary (gmsv_nextbot2, addons/nextsoldier/native) opened as GMod opens it
-- (gmod13_open) in a process that is no server: LuaJIT's, with no server library in it. It
-- still loads: its engine says why it is not bound, as a binding a GMod update broke says, and
-- its native modules are published, all at nextbot2.* and none at NextSoldier's
-- (addons/nextsoldier/docs/nextbot2-split-plan.md). Why depends on the build (native/build.rs's
-- engine_bound): linux64's has a binding, which looks for server.so among the process's
-- libraries and finds none (engine/module.rs's Library.find); any other build made here
-- (macOS's, arm64's) has no binding at all and says which servers it binds
-- (engine/unbound.rs's REFUSAL).
local T = dofile ("tests/harness.lua")

local CRATE = "addons/nextsoldier/native/target/release/libnextbot2"

local function Built ()
	for _, extension in ipairs ({ ".so", ".dylib" }) do
		local file = io.open (CRATE .. extension)
		if file then
			file:close ()
			return CRATE .. extension
		end
	end
	error ("addons/nextsoldier/native is not built: cargo build --release --workspace in it")
end

-- gmod13_open writes globals: run it on fresh ones, and put the harness's back
local function Opened ()
	local saved = { nextbot2 = nextbot2, nextsoldier = nextsoldier, player = player }
	nextbot2, nextsoldier, player = nil, nil, {}
	local open = assert (package.loadlib (Built (), "gmod13_open"))
	local ok, err = pcall (open)
	local opened = { nextbot2 = nextbot2, nextsoldier = nextsoldier, player = player }
	nextbot2, nextsoldier, player = saved.nextbot2, saved.nextsoldier, saved.player
	assert (ok, err)
	return opened
end

-- What nextbot2.engine.refused says, whole, by whether this host's build has a binding
local NOT_LOADED = "server.so is not loaded"
local NO_BINDING = "nextbot2.engine binds win64's server.dll and linux64's server.so (their classes and "
	.. "vtables); this build has no binding for the server it runs in"

local function BuiltBound ()
	return jit.os == "Linux" and jit.arch == "x64"
end

local function Refusal ()
	return BuiltBound () and NOT_LOADED or NO_BINDING
end

T.test ("the engine is published at nextbot2.engine, refused, saying why this process has no binding", function ()
	local engine = Opened ().nextbot2.engine
	T.eq (type (engine),  "table",    "nextbot2.engine")
	T.eq (engine.refused, Refusal (), "refused")
end)

T.test ("a refused engine publishes nothing that needs the binding", function ()
	local engine = Opened ().nextbot2.engine
	for key in pairs (engine) do
		T.eq (key, "refused", "the engine's one key")
	end
	T.eq (engine.Insert, nil, "Insert, which needs the binding")
end)

T.test ("its native modules are published at nextbot2.*", function ()
	local opened = Opened ().nextbot2
	T.eq (type (opened.body.attention.New),       "function", "nextbot2.body.attention.New")
	T.eq (type (opened.locomotion.path_cost.New), "function", "nextbot2.locomotion.path_cost.New")
end)

T.test ("it writes nothing of NextSoldier's", function ()
	local opened = Opened ()
	T.eq (opened.nextsoldier,              nil, "the nextsoldier global")
	T.eq (opened.player.CreateNextSoldier, nil, "player.CreateNextSoldier")
end)

T.finish ()
