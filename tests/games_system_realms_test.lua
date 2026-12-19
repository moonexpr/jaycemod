local T = dofile ("tests/harness.lua")
local Realms = system.realms

local SH, SV, CL = Realms.SHARED, Realms.SERVER, Realms.CLIENT

local function List (t)
	local parts = {}
	for i, v in ipairs (t) do parts [i] = tostring (v) end
	return table.concat (parts, ",")
end

local function ErrorOf (fn)
	local ok, err = pcall (fn)
	T.eq (ok, false, "call errors")
	return tostring (err)
end

-- Realms and shipping --------------------------------------------------------

T.test ("a file's realm is its exact root name or its realm prefix", function ()
	T.eq (Realms.Realm ("sv.lua"),         SV, "sv.lua")
	T.eq (Realms.Realm ("sv_soldier.lua"), SV, "sv_soldier.lua")
	T.eq (Realms.Realm ("sv_.lua"),        SV, "a malformed sv_ name is still server")
	T.eq (Realms.Realm ("cl.lua"),         CL, "cl.lua")
	T.eq (Realms.Realm ("cl_hud.lua"),     CL, "cl_hud.lua")
	T.eq (Realms.Realm ("sh.lua"),         SH, "sh.lua")
	T.eq (Realms.Realm ("sh_events.lua"),  SH, "sh_events.lua")
end)

T.test ("a file with no realm prefix is a module", function ()
	T.eq (Realms.Realm ("model.lua"),       nil, "model.lua")
	T.eq (Realms.Realm ("on_holiday.lua"),  nil, "on_holiday.lua")
	T.eq (Realms.Realm ("sound_paths.lua"), nil, "sound_paths.lua")
	T.eq (Realms.Realm ("svc.lua"),         nil, "svc.lua starts with sv but not sv_")
end)

T.test ("every file ships except a server one", function ()
	T.eq (Realms.Ships ("sv.lua"),         false, "sv.lua")
	T.eq (Realms.Ships ("sv_soldier.lua"), false, "sv_soldier.lua")
	T.eq (Realms.Ships ("cl.lua"),         true,  "cl.lua")
	T.eq (Realms.Ships ("sh_events.lua"),  true,  "sh_events.lua")
	T.eq (Realms.Ships ("model.lua"),      true,  "model.lua")
end)

-- A fake folder port: `tree` maps a folder ("includes/a/") to its file names
-- and its subfolder names, as file.Find returns them.
local function TreePort (tree)
	local port = {}
	function port:Find (dir)
		local entry = tree [dir] or
			{
				files = {},
				dirs = {}
			}
		return entry.files, entry.dirs
	end
	return port
end

T.test ("client files: every shipping .lua file under the folders, recursively, sorted", function ()
	local port = TreePort (
		{
			["foundation/"] =
			{
				files = { "sample.lua" },
				dirs = {}
			},
			["battle_brawlers/"] =
			{
				files = {},
				dirs = { "b" }
			},
			["includes/a/"] =
			{
				files = { "sv.lua", "sv_x.lua", "sh.lua", "cl.lua", "cl_x.lua", "model.lua", "notes.txt" },
				dirs = { "scenario" }
			},
			["includes/a/scenario/"] =
			{
				files = { "koth.lua" },
				dirs = {}
			},
			["battle_brawlers/b/"] =
			{
				files = { "sv.lua" },
				dirs = {}
			},
			["includes/"] =
			{
				files = { "sv_world.lua", "sound_paths.lua", "sh_core.lua" },
				dirs = { "a" }
			}
		}
	)
	T.eq (List (Realms.ClientFiles (port, { "includes/", "battle_brawlers/", "foundation/" })), List (
		{
			"foundation/sample.lua",
			"includes/a/cl.lua",
			"includes/a/cl_x.lua",
			"includes/a/model.lua",
			"includes/a/scenario/koth.lua",
			"includes/a/sh.lua",
			"includes/sh_core.lua",
			"includes/sound_paths.lua"
		}
	))
end)

T.test ("client files walk the gamemode's five folders", function ()
	T.eq (List (Realms.CLIENT_DIRS), "foundation/,includes/,wartactics/,battle_brawlers/,vendor/")
end)

-- Realm parts ----------------------------------------------------------------

T.test ("a part's file sits beside its root", function ()
	T.eq (Realms.PartFile ("battle_brawlers/", "sv_map"),         "battle_brawlers/sv_map.lua")
	T.eq (Realms.PartFile ("includes/boss_timer/", "cl_hud_bar"), "includes/boss_timer/cl_hud_bar.lua")
	T.eq (Realms.PartFile ("includes/rounds/", "sh_events"),      "includes/rounds/sh_events.lua")
end)

T.test ("a name that is not <realm>_<part> is refused as a part", function ()
	for _, part in ipairs ({ "soldier", "../x", "sv_a.b", "sv_", "sv", "on_holiday", "sv_../x" }) do
		T.eq (ErrorOf (function () Realms.PartFile ("battle_brawlers/", part) end), "not a root's part: " .. part, part)
	end
end)

-- A fake compile port: `chunks` maps a path to its chunk; records each path
-- compiled.
local function CompilePort (chunks)
	local port = { compiled = {} }
	function port:Compile (path)
		self.compiled [#self.compiled + 1] = path
		return chunks [path]
	end
	return port
end

T.test ("a part runs its file's chunk in the env it was given, with the arguments, and returns its values", function ()
	local seen = {}
	local chunk = function (...)
		seen.marker = MARKER -- a global: read from the chunk's env
		seen.args = { ... }
		return "map", "extra"
	end
	local port = CompilePort ({ ["battle_brawlers/sv_map.lua"] = chunk })
	local env = { MARKER = "the root's env" }
	local Part = Realms.Parts (port, env, "battle_brawlers/")
	local controller = {}
	local a, b = Part ("sv_map", controller, 7)
	T.eq (List (port.compiled), "battle_brawlers/sv_map.lua", "compiled exactly the part")
	T.eq (seen.marker,          "the root's env",             "ran in the env")
	T.eq (seen.args [1],        controller,                   "first argument")
	T.eq (seen.args [2],        7,                            "second argument")
	T.eq (#seen.args,           2,                            "no other arguments")
	T.eq (a,                    "map",                        "first value")
	T.eq (b,                    "extra",                      "second value")
end)

T.test ("a part whose file is missing or does not compile raises naming its path", function ()
	local Part = Realms.Parts (CompilePort ({}), {}, "battle_brawlers/")
	T.eq (ErrorOf (function () Part ("sv_map") end), "battle_brawlers/sv_map.lua did not compile")
end)

T.test ("a part name is checked before anything compiles", function ()
	local port = CompilePort ({})
	local Part = Realms.Parts (port, {}, "battle_brawlers/")
	T.eq (ErrorOf (function () Part ("map") end), "not a root's part: map")
	T.eq (#port.compiled, 0, "nothing compiled")
end)
T.finish ()
