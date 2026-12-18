-- nextbot2.player's folders: the bot player classes as GMod's entities/ holds entities, an
-- addon's nextbots/ and a gamemode's <folder>/entities/nextbots/, a class to a file
-- (nextbots/<class>.lua) or to a folder (nextbots/<class>/init.lua and what it includes), each
-- run on the server with the global BOT a fresh table and registered under its name. An input controller is
-- the server's alone: clients simulate none, so nothing of a class is sent. Over a fake LUA tree.
local T = dofile ("tests/harness.lua")
local Player = nextbot2.player

-- A list as text, to compare with T.eq.
local function L (list) return table.concat (list, ", ") end

local function Exists (path)
	local file = io.open (path)
	if file then file:close () end
	return file ~= nil
end

local function ReadFile (path)
	local file = assert (io.open (path))
	local text = file:read ("*a")
	file:close ()
	return text
end

-- A LUA tree: path -> the chunk a file runs (a function given the tree), folders implied.
local function Tree (files)
	local tree = { files = files, included = {}, sent = {} }
	function tree.Find (dir)
		local found, folders, seen = {}, {}, {}
		for path in pairs (files) do
			if string.sub (path, 1, #dir) == dir then
				local rest = string.sub (path, #dir + 1)
				local folder = string.match (rest, "^([^/]+)/")
				if folder then
					if not seen [folder] then folders [#folders + 1], seen [folder] = folder, true end
				else
					found [#found + 1] = rest
				end
			end
		end
		table.sort (found)
		table.sort (folders)
		return found, folders
	end
	function tree.Include (path)
		tree.included [#tree.included + 1] = path
		return assert (files [path], "no file " .. path) (tree)
	end
	function tree.Send (path) tree.sent [#tree.sent + 1] = path end
	return tree
end

-- A class file setting what it is given on BOT.
local function Sets (fields)
	return function ()
		for key, value in pairs (fields) do BOT [key] = value end
	end
end

local count = 0
local function Unique (prefix)
	count = count + 1
	return prefix .. count
end

local WETSANDS = { FolderName = "wetsands", BaseClass = { FolderName = "sandcastle", BaseClass = { FolderName = "base" } } }

T.test ("the folders are the addons', then the gamemode's from its base down", function ()
	T.eq (
		L (Player.Roots (WETSANDS)),
		L ({ "nextbots/", "base/entities/nextbots/", "sandcastle/entities/nextbots/", "wetsands/entities/nextbots/" }),
		"each read in turn, a class again replacing the one before"
	)
	T.eq (L (Player.Roots ({ FolderName = "sandbox" })), L ({ "nextbots/", "sandbox/entities/nextbots/" }), "one with no base")
end)

T.test ("a class of one file is the server's: run there, BOT its table, nothing sent", function ()
	local name = Unique ("test_single_")
	local tree = Tree ({ ["nextbots/" .. name .. ".lua"] = Sets ({ Base = Player.ROOT_CLASS, Answer = 42 }) })
	local loaded = Player.LoadFolders (tree, { FolderName = "none" })
	T.eq (L (loaded),        L ({ name }),                          "loaded by its file's name")
	T.eq (L (tree.sent),     L ({}),                                "nothing sent: clients run no input controller")
	T.eq (L (tree.included), L ({ "nextbots/" .. name .. ".lua" }), "run")
	local class = Player.Get (name)
	T.eq (class.Answer, 42,                  "what it set on BOT")
	T.eq (class.Folder, "nextbots/" .. name, "its folder, as an entity's")
	T.eq (BOT,          nil,                 "BOT gone once it is loaded")
end)

-- Clients simulate no input controller: NextBot2 sends nothing of a class. One that draws something on
-- clients sends its own files from init.lua, as any addon does.
T.test ("a folder class runs its init.lua, which includes and sends its own parts", function ()
	local name = Unique ("test_folder_")
	local dir = "nextbots/" .. name .. "/"
	local files =
	{
		[dir .. "init.lua"] = function (tree)
			tree.Send (dir .. "cl_init.lua")
			tree.Include (dir .. "part.lua")
			BOT.Server = true
		end,
		[dir .. "part.lua"] = Sets ({ Base = Player.ROOT_CLASS, Part = true }),
		[dir .. "cl_init.lua"] = function () error ("a client file run on the server") end
	}
	local tree = Tree (files)
	Player.LoadFolders (tree, { FolderName = "none" })
	T.eq (L (tree.included), L ({ dir .. "init.lua", dir .. "part.lua" }), "init.lua, which includes its part")
	T.eq (L (tree.sent),     L ({ dir .. "cl_init.lua" }),                 "only what init.lua sent itself")
	local class = Player.Get (name)
	T.eq (tostring (class.Server) .. tostring (class.Part), "truetrue",          "the server's parts")
	T.eq (class.Folder,                                     "nextbots/" .. name, "its folder")
end)

T.test ("a folder with no init.lua is refused, naming it", function ()
	local name = Unique ("test_no_init_")
	local tree = Tree ({ ["nextbots/" .. name .. "/shared.lua"] = Sets ({ Base = Player.ROOT_CLASS }) })
	local ok, err = pcall (Player.LoadFolders, tree, { FolderName = "none" })
	T.eq (ok,                                                                    false,  "refused")
	T.eq (string.find (err, "nextbots/" .. name .. "/init.lua", 1, true) ~= nil, true,   "names the file it lacks")
	T.eq (L (tree.included),                                                     L ({}), "nothing run")
end)

T.test ("a gamemode's class replaces an addon's of the same name, its base's before its own", function ()
	local name = Unique ("test_replaced_")
	local tree = Tree (
		{
			["nextbots/" .. name .. ".lua"] = Sets ({ Base = Player.ROOT_CLASS, From = "addon" }),
			["sandcastle/entities/nextbots/" .. name .. ".lua"] = Sets ({ Base = Player.ROOT_CLASS, From = "sandcastle" }),
			["wetsands/entities/nextbots/" .. name .. ".lua"] = Sets ({ Base = Player.ROOT_CLASS, From = "wetsands" })
		}
	)
	T.eq (L (Player.LoadFolders (tree, WETSANDS)), L ({ name, name, name }), "each in turn")
	T.eq (Player.Get (name).From,                  "wetsands",               "the derived gamemode's")
end)

T.test ("a class may load before its base: the base is read when the class is used", function ()
	local base, derived = Unique ("test_zz_base_"), Unique ("test_aa_derived_")
	local tree = Tree (
		{
			["nextbots/" .. derived .. ".lua"] = Sets ({ Base = base }),
			["nextbots/" .. base .. ".lua"] = Sets ({ Base = Player.ROOT_CLASS, Answer = 7 })
		}
	)
	T.eq (L (Player.LoadFolders (tree, { FolderName = "none" })), L ({ derived, base }), "in name order")
	T.eq (Player.Get (derived).Answer,                            7,                     "its base's, once both are in")
end)

T.test ("a name that is both a file and a folder is refused, naming both", function ()
	local name = Unique ("test_both_")
	local tree = Tree (
		{
			["nextbots/" .. name .. ".lua"] = Sets ({ Base = Player.ROOT_CLASS }),
			["nextbots/" .. name .. "/init.lua"] = Sets ({ Base = Player.ROOT_CLASS })
		}
	)
	local ok, err = pcall (Player.LoadFolders, tree, { FolderName = "none" })
	T.eq (ok,                                                               false, "refused")
	T.eq (string.find (err, "nextbots/" .. name .. ".lua", 1, true) ~= nil, true,  "names the file")
	T.eq (string.find (err, "nextbots/" .. name .. "/", 1, true) ~= nil,    true,  "names the folder")
end)

T.test ("a file not ending .lua is no class", function ()
	local tree = Tree ({ ["nextbots/README.txt"] = function () error ("run") end })
	T.eq (L (Player.LoadFolders (tree, { FolderName = "none" })), L ({}), "none")
end)

T.test ("BOT, set by something else while a class loads, is given back after", function ()
	local name = Unique ("test_restored_")
	local tree = Tree ({ ["nextbots/" .. name .. ".lua"] = Sets ({ Base = Player.ROOT_CLASS }) })
	BOT = "outer"
	Player.LoadFolders (tree, { FolderName = "none" })
	T.eq (BOT, "outer", "given back")
	BOT = nil
end)

T.test ("a class loaded again reaches its live bots' input controllers (Refresh)", function ()
	local name = Unique ("test_live_")
	local path = "nextbots/" .. name .. ".lua"
	-- its life left alone: what is tested is the methods reaching the bot
	local function Class (answer)
		return function ()
			BOT.Base, BOT.Initialize = Player.ROOT_CLASS, function () end
			BOT.Answer = function () return answer end
		end
	end
	local tree = Tree ({ [path] = Class (1) })
	Player.LoadFolders (tree, { FolderName = "none" })
	-- a server whose binary makes bot players: none is attached where it does not (Refused)
	Player.Install (
		{
			CreateBot = function () return {} end,
			Engine = { Insert = function () end, DispatchVInputs = function () end, ComputePath = function () end },
			Now = function () return 0 end,
			Angle = function () return {} end,
			RunConCommand = function () return false end,
			AddHook = function () end
		}
	)
	local ply = Player.Attach ({}, name)
	local inputController = Player.InputController (ply)
	T.eq (inputController:Answer (), 1, "as made")
	local again = Tree ({ [path] = Class (20) })
	Player.LoadClass (again, "nextbots/", name)
	T.eq (inputController:Answer (),    20,              "its input controller's, the reloaded method")
	T.eq (Player.InputController (ply), inputController, "the same input controller")
end)

T.test ("NextBot2's own classes are in its addon's nextbots/: the root one file, the walker the server's folder", function ()
	T.eq (Exists ("addons/nextsoldier/lua/nextbots/base_nextbot_player.lua"), true, "base_nextbot_player.lua")
	T.eq (Exists ("addons/nextsoldier/lua/nextbots/nextbot_walker/init.lua"), true, "nextbot_walker/init.lua")
	T.eq (Exists ("addons/nextsoldier/lua/nextbot2/player/base_nextbot_player.lua"), false, "gone from nextbot2/player/")
	T.eq (Exists ("addons/nextsoldier/lua/nextbot2/player/nextbot_walker.lua"), false, "gone from nextbot2/player/")
	T.eq (Player.Get (Player.ROOT_CLASS).Folder, "nextbots/base_nextbot_player", "the harness loads them as the game does")
	T.eq (Player.Get ("nextbot_walker").Folder, "nextbots/nextbot_walker", "and the walker")
end)

T.test ("NextBot2 loads the folders once the gamemode is up (Initialize), never by a line a class", function ()
	local text = ReadFile (T.File (T.NEXTBOT2_INIT))
	T.eq (string.find (text, "base_nextbot_player.lua", 1, true),     nil,  "no line for the root class")
	T.eq (string.find (text, "nextbot_walker.lua", 1, true),          nil,  "nor for the walker")
	T.eq (string.find (text, 'hook%.Add%s*%(%s*"Initialize"') ~= nil, true, "on Initialize")
	T.eq (string.find (text, "LoadFolders", 1, true) ~= nil,          true, "by LoadFolders")
end)

-- The input controller, its keys, its commands and its components are the server's: a client neither runs nor is
-- sent them, and the folders are read on the server alone.
T.test ("the player module and its parts load on the server only, and the folders are read there", function ()
	local text = ReadFile (T.File (T.NEXTBOT2_INIT))
	for _, path in ipairs ({ "player.lua", "player/usercmd.lua", "player/commands.lua", "player/components.lua" }) do
		local quoted = string.gsub ("\"nextbot2/" .. path .. "\"", "[%.%/]", "%%%0")
		T.eq (string.find (text, "LoadServer%s*%(%s*" .. quoted) ~= nil, true, path .. " by LoadServer")
		T.eq (string.find (text, "[^r]Load%s*%(%s*" .. quoted),          nil,  path .. " by no shared Load")
	end
	T.eq (string.find (text, "SERVER and \"server\"", 1, true), nil, "no client realm to read the folders for")
	T.eq (L (Player.LOADER:Methods ()), "Find, Include", "the loader finds and runs, and sends nothing")
end)

T.finish ()
