-- Wetsands' standard mounts (gamemode/sh_mounts.lua) on vfs, run by the harness over the repo as
-- the game runs them over its disk (T.CreateFilePort): each mount names a folder that is there,
-- the short paths the docs write reach their files, and T.File takes a virtual path.
local T = dofile ("tests/harness.lua")

local function Raises (fn, ...)
	local ok, err = pcall (fn, ...)
	T.eq (ok, false, "raises")
	return tostring (err)
end

local function IsRepoFolder (path)
	local folder = io.open (path .. ".")
	if folder then folder:close () end
	return folder ~= nil
end

T.test ("the standard mounts are the gamemodes, the war, the soldier's folder, foundation and NextSoldier", function ()
	local names = {}
	for name in vfs.ListMounts () do names [#names + 1] = name end
	T.eq (table.concat (names, " "), "A E F F/lua G NB NB/lua S SO", "names")
end)

T.test ("every standard mount names a folder of the repo, under each path ID it has", function ()
	for name, roots in vfs.ListMounts () do
		for pathId in pairs (roots) do
			local what = name .. " under " .. pathId
			T.eq (vfs.IsDir (name .. "/", pathId),             true, what .. ", by the port")
			T.eq (IsRepoFolder (T.File (name .. "/", pathId)), true, what .. ", by T.File")
		end
	end
end)

T.test ("the short paths reach their files", function ()
	T.eq (vfs.Exists ("A/sv_lanes.lua"),                    true,  "the war's lanes")
	T.eq (vfs.Exists ("NB/lua/nextbot2/player.lua"),        true,  "NextBot2's player, on the LUA path")
	T.eq (vfs.Exists ("NB/lua/nextbot2/player.lua", "MOD"), true,  "and in its addon")
	T.eq (vfs.Exists ("F/lua/foundation/sh_init.lua"),      true,  "foundation's loader")
	T.eq (vfs.Exists ("S/shared.lua"),                      true,  "Sandcastle's")
	T.eq (vfs.IsDir ("E/entities/npc_nextsoldier"),         true,  "an entity's folder")
	T.eq (vfs.IsDir ("NB/native/", "MOD"),                  true,  "NextSoldier's crates")
	T.eq (vfs.Exists ("A/no_such_file.lua"),                false, "a file that is not there")
end)

T.test ("a mount resolves as the game's paths are written", function ()
	local real, pathId = vfs.ResolvePath ("A/sv_lanes.lua")
	T.eq (real,                                       "wetsands/gamemode/battle_brawlers/sv_lanes.lua", "the LUA path")
	T.eq (pathId,                                     "LUA", "its path ID")
	T.eq (vfs.ResolvePath ("A/sv_lanes.lua", "GAME"), "gamemodes/wetsands/gamemode/battle_brawlers/sv_lanes.lua", "GAME")
	T.eq (vfs.ResolvePath ("S/shared.lua"),           "sandcastle/gamemode/shared.lua", "Sandcastle")
	T.eq (vfs.ResolvePath ("NB/native/"),             "addons/nextsoldier/native/", "a repo folder")
	T.eq (vfs.ResolvePath ("SO/sniper.lua", "LUA"),   "wetsands/entities/soldier/sniper.lua", "the soldier's folder")
end)

T.test ("the same file is read under LUA and under GAME", function ()
	local text = vfs.Read ("G/sh_mounts.lua", "LUA")
	T.eq (type (text),                          "string", "read")
	T.eq (vfs.Read ("G/sh_mounts.lua", "GAME"), text,     "GAME's is the same file")
end)

T.test ("NextSoldier's crates have no LUA root", function ()
	local refusal = Raises (vfs.ResolvePath, "NB/native/", "LUA")
	T.eq (refusal:find ("NB has no LUA root", 1, true) ~= nil, true, refusal)
end)

T.test ("T.File takes a virtual path", function ()
	T.eq (T.File ("A/sv_lanes.lua"), T.File ("wetsands/gamemode/battle_brawlers/sv_lanes.lua"), "the war's lanes")
	T.eq (T.File ("NB/lua/nextbot2/player.lua"), T.File ("nextbot2/player.lua"), "an addon's tree")
	T.eq (T.File ("NB/native/Cargo.toml"), "addons/nextsoldier/native/Cargo.toml", "a repo path, under MOD")
	T.eq (T.File ("G/sh_core.lua", "GAME"), T.ROOT .. "sh_core.lua", "by path ID")
end)

T.test ("the port lists a folder as file.Find does, and walks it", function ()
	local files, folders = vfs.Find ("A/sv_l*")
	T.eq (#files + #folders > 0, true, "a pattern")
	files, folders = vfs.Find ("E/*")
	T.eq (table.concat (folders, " "):find ("entities", 1, true) ~= nil, true, "folders")
	local walked = {}
	for vpath in vfs.WalkFiles ("NB/lua/nextbot2/") do walked [vpath] = true end
	T.eq (walked ["NB/lua/nextbot2/player.lua"],  true, "a file")
	T.eq (walked ["NB/lua/nextbot2/sh_init.lua"], true, "its loader")
end)

T.test ("the mounts are sent to clients and included on both realms", function ()
	local function Source (name)
		local file = assert (io.open (T.ROOT .. name))
		local text = file:read ("*a")
		file:close ()
		return text
	end
	T.eq (Source ("shared.lua"):find ('Include%s*%(%s*"sh_mounts.lua"%s*%)') ~= nil,    true, "shared.lua includes it")
	T.eq (Source ("init.lua"):find ('AddCSLuaFile%s*%(%s*"sh_mounts.lua"%s*%)') ~= nil, true, "init.lua sends it")
end)

T.finish ()
