-- NextSoldier's binary (gmsv_nextsoldier, addons/nextsoldier/native/nextsoldier) opened as GMod
-- opens it (gmod13_open). It adds the soldier's kinds (TacticalMonitor, ScenarioMonitor,
-- NextLegs) to NextBot2's engine through the interface the engine puts in Lua's registry
-- (addons/nextsoldier/docs/nextbot2-split-plan.md, §4); where there is none (no engine bound:
-- every build but win64's, or gmsv_nextbot2 not required first) it still loads, its engine
-- published refused, saying why. It writes nothing of NextBot2's.
local T = dofile ("tests/harness.lua")

local CRATE = "addons/nextsoldier/native/target/release/libnextsoldier"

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
	local saved = { nextbot2 = nextbot2, nextsoldier = nextsoldier, wartactics = wartactics }
	nextbot2, nextsoldier, wartactics = nil, nil, nil
	local open = assert (package.loadlib (Built (), "gmod13_open"))
	local ok, err = pcall (open)
	local opened = { nextbot2 = nextbot2, nextsoldier = nextsoldier, wartactics = wartactics }
	nextbot2, nextsoldier, wartactics = saved.nextbot2, saved.nextsoldier, saved.wartactics
	assert (ok, err)
	return opened
end

T.test ("with no engine in the registry, its engine is published refused, naming the one it needs", function ()
	local engine = Opened ().nextsoldier.engine
	T.eq (type (engine),         "table",  "nextsoldier.engine")
	T.eq (type (engine.refused), "string", "refused")
	assert (engine.refused:find ("NextBot2Interface001", 1, true), engine.refused)
	assert (engine.refused:find ("gmsv_nextbot2", 1, true),        engine.refused)
	T.eq (engine.TacticalMonitor, nil, "TacticalMonitor, which needs the engine")
	T.eq (engine.NextLegs,        nil, "NextLegs, which needs the engine")
end)

T.test ("it writes nothing of NextBot2's", function ()
	T.eq (Opened ().nextbot2, nil, "the nextbot2 global")
end)

T.test ("no wartactics at NextSoldier's level: its binary publishes no scenarios", function ()
	T.eq (Opened ().wartactics, nil, "wartactics.scenarios is the war's own Lua")
end)

T.finish ()
