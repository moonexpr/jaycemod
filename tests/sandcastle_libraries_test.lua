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

T.test ("the most derived gamemode's library of a name stands in for its base's", function ()
	local files =
	{
		["wetsands/gamemode/includes/popfile.lua"]     = { from = "wetsands" },
		["sandcastle/gamemode/includes/popfile.lua"]   = { from = "sandcastle" },
		["sandcastle/gamemode/includes/keyvalues.lua"] = { from = "sandcastle" }
	}
	local Include = Libraries.New (
		function (path) return files [path] end,
		function (path) return files [path] ~= nil end,
		{ "wetsands", "sandcastle", "base" }
	)
	T.eq (Include ("popfile").from,   "wetsands",   "the derived gamemode's first")
	T.eq (Include ("keyvalues").from, "sandcastle", "a base's where the derived has none")
end)

T.test ("the folders are the running gamemode's and its bases', the most derived first", function ()
	local base = { FolderName = "base" }
	local sandcastle = { FolderName = "sandcastle", BaseClass = base }
	local wetsands = { FolderName = "wetsands", BaseClass = sandcastle }
	local folders = Libraries.Folders (wetsands)
	T.eq (table.concat (folders, " "), "wetsands sandcastle base")
end)

T.test ("a library file returning nothing is refused, naming it", function ()
	local Include = Libraries.New (function () return nil end, function () return true end, { "sandcastle" })
	local ok, err = pcall (Include, "popfile")
	T.eq (ok,                                              false)
	T.eq (tostring (err):find ("popfile", 1, true) ~= nil, true)
end)

T.finish ()
