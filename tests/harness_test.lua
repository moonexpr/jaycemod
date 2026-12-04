local T = dofile ("tests/harness.lua")

T.test ("eq passes on equal values",     function () T.eq (1 + 1, 2) end)
T.test ("eq raises on different values", function ()
	local ok = pcall (T.eq, 1, 2)
	T.eq (ok, false, "pcall result")
end)
T.test ("near tolerates small error", function () T.near (0.1 + 0.2, 0.3, 1e-9) end)

-- T.require resolves the dotted name against T.ROOT; the fixture lives in tests/.
local function requireFixture (name)
	local root = T.ROOT
	T.ROOT = "tests/"
	local ok, result = pcall (T.require, name)
	T.ROOT = root
	assert (ok, result)
	return result
end

T.test ("require loads a module(...) file under its dotted name", function ()
	local Greeting = requireFixture ("fixtures.greeting")
	T.eq (type (Greeting),                      "table",             "module table")
	T.eq (Greeting._NAME,                       "fixtures.greeting", "module name")
	T.eq (Greeting.Greet ("world"),             "hello, world",      "module function")
	T.eq (package.loaded ["fixtures.greeting"], Greeting,            "package.loaded entry")
end)

T.test ("require loads a module once", function ()
	local first = requireFixture ("fixtures.greeting")
	first.GREETING = "hi"
	local second = requireFixture ("fixtures.greeting")
	T.eq (second,               first,     "same table")
	T.eq (second.Greet ("you"), "hi, you", "not reloaded")
end)

T.test ("a module requires a sibling through the same loader", function ()
	package.loaded ["fixtures.greeting"] = nil
	local Farewell = requireFixture ("fixtures.farewell")
	T.eq (Farewell.Greeter (), package.loaded ["fixtures.greeting"], "sibling module")
	T.eq (Farewell.require,    nil,                                  "require stays outside the module")
end)

T.test ("a part loads under its system and nests in the system's table", function ()
	local Formal = requireFixture ("fixtures.greeting.formal")
	T.eq (Formal._NAME,                                "fixtures.greeting.formal", "part name")
	T.eq (package.loaded ["fixtures.greeting"].formal, Formal,                     "part inside the system")
end)

local FIXTURE_ENTITIES = "tests/fixtures/entities/"

T.test ("LoadEntity runs a folder entity's init.lua as the server does, including beside each file first", function ()
	local env = setmetatable ({}, { __index = _G })
	local ENT, class = T.LoadEntity (FIXTURE_ENTITIES .. "ent_fixture/init.lua", env)
	T.eq (class,      "ent_fixture",          "its class, its folder's name")
	T.eq (ENT,        env.ENT,                "the ENT its files filled")
	T.eq (ENT.Folder, "entities/ent_fixture", "its folder, as GMod sets it")
	T.eq (ENT.Type,   "anim",                 "shared.lua, beside init.lua")
	T.eq (ENT.Part,   "part",                 "a part in a subfolder, what include returned")
	T.eq (ENT.Nested, "nested",               "the part's sibling, beside the part")
	T.eq (ENT.Server, true,                   "run on the server")
end)

T.test ("LoadEntity runs an entity on its own as its file's class", function ()
	local ENT, class = T.LoadEntity (FIXTURE_ENTITIES .. "ent_single.lua", setmetatable ({}, { __index = _G }))
	T.eq (class,    "ent_single", "its class, its file's name")
	T.eq (ENT.Type, "brush",      "what its file filled")
end)

T.test ("gamemode root is the gamemode folder", function ()
	T.eq (T.ROOT, "addons/sandcastle/gamemodes/wetsands/gamemode/", "root")
end)

T.finish ()
