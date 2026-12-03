-- NextBot2's binary (gmsv_nextbot2, addons/nextsoldier/native) opened as GMod opens it
-- (gmod13_open) outside a server: LuaJIT has no server.so (nor server.dll) loaded, so the
-- binding a linux64 build makes (addons/nextsoldier/docs/nextbot2-linux-plan.md) refuses, naming
-- it, as a binding a GMod update broke says; any other build (no binding at all) names win64.
-- Its native modules are published all the same, all at nextbot2.* and none at NextSoldier's
-- (addons/nextsoldier/docs/nextbot2-split-plan.md).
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

T.test ("the engine is published at nextbot2.engine, refused, with nothing bound", function ()
	local engine = Opened ().nextbot2.engine
	T.eq (type (engine),         "table",  "nextbot2.engine")
	T.eq (type (engine.refused), "string", "refused")
	T.eq (engine.Insert,         nil,      "Insert, which needs the binding")
	T.eq (engine.Adopt,          nil,      "Adopt, which needs the binding")
end)

T.test ("on Linux the binding refuses, saying server.so is not loaded", function ()
	if not Built ():find ("%.so$") then return end
	local refused = Opened ().nextbot2.engine.refused
	assert (refused:find ("server.so is not loaded", 1, true), refused)
end)

T.test ("elsewhere its refusal says it binds only win64's server", function ()
	if Built ():find ("%.so$") then return end
	local refused = Opened ().nextbot2.engine.refused
	assert (refused:find ("win64", 1, true), refused)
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
