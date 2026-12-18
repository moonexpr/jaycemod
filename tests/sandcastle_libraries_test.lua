-- Sandcastle's library registry (includes/libraries.lua): GAMEMODE:Include (name), each plain
-- library of includes/ loaded once and kept in a private table.
local T = dofile ("tests/harness.lua")

local Libraries = dofile ("addons/sandcastle/gamemodes/sandcastle/gamemode/includes/libraries.lua")

T.test ("a library is included once, by its name, and the same table given after", function ()
	local asked = {}
	local Include = Libraries.New (
		function (path)
			asked [#asked + 1] = path
			return { path = path }
		end,
		function () return true end,
		{ "sandcastle" }
	)
	local popfile = Include ("popfile")
	T.eq (asked [1], "sandcastle/gamemode/includes/popfile.lua")
	T.eq (Include ("popfile"), popfile, "the one table")
	T.eq (#asked,              1,       "its file run once")
	T.eq (Include ("keyvalues") ~= popfile, true)
	T.eq (#asked,                           2)
end)

T.test ("a name that is no library's is refused, naming it", function ()
	local Include = Libraries.New (function () return {} end, function () return false end, { "sandcastle" })
	local ok, err = pcall (Include, "nextbot_manager")
	T.eq (ok,                                                      false)
	T.eq (tostring (err):find ("nextbot_manager", 1, true) ~= nil, true)
end)

T.finish ()
