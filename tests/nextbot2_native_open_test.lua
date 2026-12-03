-- NextBot2's binary (gmsv_nextbot2, addons/nextsoldier/native) opened as GMod opens it
-- (gmod13_open), built for a server its engine binding cannot read: every build but win64's,
-- whose binding reads server.dll's MSVC classes. It still loads, as the Linux server in a
-- container loads it (srcds.py --runtime docker): its engine says why it is not bound, as a
-- binding a GMod update broke says, and its native modules are published, all at nextbot2.*
-- and none at NextSoldier's (addons/nextsoldier/docs/nextbot2-split-plan.md).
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

T.test ("the engine is published at nextbot2.engine, refused, saying it binds only win64's server", function ()
	local engine = Opened ().nextbot2.engine
	T.eq (type (engine),         "table",  "nextbot2.engine")
	T.eq (type (engine.refused), "string", "refused")
	assert (engine.refused:find ("win64", 1, true), engine.refused)
	T.eq (engine.Insert, nil, "Insert, which needs the binding")
end)

T.test ("on Linux its refusal says the Linux binding is not built yet", function ()
	if not Built ():find ("%.so$") then return end
	local refused = Opened ().nextbot2.engine.refused
	assert (refused:find ("the Linux binding is not built yet", 1, true), refused)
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
