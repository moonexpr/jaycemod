-- Hot swapping on the dedicated server (server_root.py): code edited while
-- the server runs, loaded without a restart, where lua_refresh_file cannot
-- reach (it re-runs included files, and modules and libraries' roots are compiled).
-- From the server console (srcds.py rcon) or a superadmin:
--   ws_hotswap_module <games.gameplay.capture.area>   runs the module's file
--     again; module(...) keeps its table, so the new functions are where
--     every holder of the module has them, and its state stays
--   sand_hotswap_library <capture> <Method|Table.Method> [...]   runs the
--     library's server root (includes/<name>/sv.lua, or the Battle Brawlers
--     unit's battle_brawlers/sv.lua) again, and through it every sv_ part, with
--     its side effects stubbed (hooks, timers, commands, convar callbacks, net,
--     WS.Events.Listen and Ignore, other libraries), and copies only the
--     methods named onto the live controller, whose state stays.
--     Soldier.Move copies onto live.Soldier, so instances whose metatable
--     it is see the new method. All or nothing: if any name is missing from
--     the fresh run, names a table the live controller lacks, or closes
--     over the fresh controller or a table on it (which would act on the
--     unused fresh run, not the live state), nothing is copied and each
--     refused name is printed with its reason.
--   sand_hotswap_library <capture>   copies nothing; prints the methods a swap
--     would take and the ones it would refuse, with the reasons
-- A new sv_ part is picked up by a swap. A new cl_ or sh_ part, or a change
-- to a local the live code already holds, still needs the map to change.

-- sh_core's WS.require keeps the gamemode's root and the modules'
-- environment as upvalues.
local function RequireUpvalue (wanted)
	for i = 1, math.huge do
		local name, value = debug.getupvalue (WS.require, i)
		if not name then return nil end
		if name == wanted then return value end
	end
end

local function Tell (ply, text)
	if IsValid (ply) then ply:ChatPrint (text) else print (text) end
end

local function Allowed (ply)
	if not IsValid (ply) or ply:IsSuperAdmin () then return true end
	Tell (ply, "hotswap: superadmins only")
	return false
end

concommand.Add ("ws_hotswap_module", function (ply, _, args)
	if not Allowed (ply) then return end
	local name = args [1]
	local chunk = CompileFile (WS.ModuleFile (name))
	setfenv (chunk, RequireUpvalue ("CHUNK_ENV")) (name)
	Tell (ply, "hotswap: " .. name .. " reloaded")
end)

-- Stands for anything a library's file reaches at load: every field and
-- call is itself, so nothing outside the rerun changes.
local INERT = setmetatable ({}, {})
getmetatable (INERT).__index = function () return INERT end
getmetatable (INERT).__call = function () return INERT end

local STUBBED = { hook = INERT, timer = INERT, concommand = INERT, cvars = INERT, net = INERT }

-- The environment a library's root reruns in; its parts get the same one
-- through WS.IncludeParts(getfenv(1), ...). GAMEMODE:Include answers INERT for
-- every other library, and battle_brawlers.RegisterDirector does nothing. WS.Events keeps Define and the
-- rest, but Listen and Ignore do nothing, so a listener stays the live one
-- and never becomes a closure over the unused fresh controller. Every read
-- of WS.Events in the rerun, a load-time alias included, gets this table.
local function RerunEnv ()
	local events = setmetatable ({ Listen = INERT, Ignore = INERT }, { __index = WS.Events })
	local ws = setmetatable ({ Events = events }, { __index = WS })
	local gamemode = setmetatable ({ Include = function () return INERT end }, { __index = GAMEMODE })
	local door = setmetatable ({ RegisterDirector = function (director) return director end }, { __index = battle_brawlers })
	return setmetatable ({ WS = ws, GAMEMODE = gamemode, battle_brawlers = door }, { __index = function (_, key)
		if STUBBED [key] then return STUBBED [key] end
		if key == "util" then return setmetatable ({ AddNetworkString = INERT }, { __index = util }) end
		return _G [key]
	end })
end

-- The tables a copied method must not hold: the fresh controller and every
-- table on it (its ports, its state). They belong to the fresh run, which
-- nothing live uses, so a method holding one would read or change the
-- wrong state.
local function Forbidden (fresh)
	local set = { [fresh] = true }
	for _, value in pairs (fresh) do
		if type (value) == "table" then set [value] = true end
	end
	return set
end

-- How fn reaches a forbidden table, as upvalue names joined by " > ", or
-- nil. Follows function upvalues and the direct function fields of table
-- upvalues, transitively, each once; never a table's nested tables, so the
-- walk stays out of WS and the libraries. Matches tables by identity, and
-- reads upvalues only (the server has no debug.setupvalue to rebind them).
local Through

local function Reach (fn, forbidden, seen)
	if seen [fn] or debug.getinfo (fn, "S").what == "C" then return nil end
	seen [fn] = true
	for i = 1, math.huge do
		local name, value = debug.getupvalue (fn, i)
		if name == nil then return nil end
		local path = Through (name, value, forbidden, seen)
		if path then return path end
	end
end

function Through (name, value, forbidden, seen)
	if type (value) == "function" then
		local rest = Reach (value, forbidden, seen)
		return rest and name .. " > " .. rest
	end
	if type (value) ~= "table" then return nil end
	if forbidden [value] then return name end
	if seen [value] then return nil end
	seen [value] = true
	for key, field in pairs (value) do
		if type (field) == "function" then
			local rest = Reach (field, forbidden, seen)
			if rest then return name .. "." .. tostring (key) .. " > " .. rest end
		end
	end
end

-- A requested name, resolved: { name, into, key, fn } to copy fn to
-- into[key], or { name, reason } when it is refused.
local function Resolve (name, fresh, live, forbidden)
	local tableName, key = name:match ("^([^.]+)%.([^.]+)$")
	local from, into = fresh, live
	if tableName then
		from, into = fresh [tableName], live [tableName]
		if type (from) ~= "table" or type (into) ~= "table" then return { name = name, reason = "not a table" } end
	else
		key = name
	end
	local fn = from [key]
	if fn == nil then return { name = name, reason = "missing" } end
	if type (fn) ~= "function" then return { name = name, reason = "not a function" } end
	local path = Reach (fn, forbidden, {})
	if path then return { name = name, reason = "closes over the controller through " .. path } end
	return
	{
		name = name,
		into = into,
		key = key,
		fn = fn
	}
end

-- Every name a swap could be asked for: the fresh controller's methods,
-- the methods of each table on it as Table.Method, and the live methods
-- the fresh run no longer has. Sorted.
local function AllNames (fresh, live)
	local names, seen = {}, {}
	local function Add (name)
		if not seen [name] then
			seen [name] = true
			names [#names + 1] = name
		end
	end
	for key, value in pairs (fresh) do
		if type (key) == "string" and type (value) == "function" then Add (key) end
		if type (key) == "string" and type (value) == "table" then
			for method, fn in pairs (value) do
				if type (method) == "string" and type (fn) == "function" then Add (key .. "." .. method) end
			end
		end
	end
	for key, value in pairs (live) do
		if type (key) == "string" and type (value) == "function" and fresh [key] == nil then Add (key) end
	end
	table.sort (names)
	return names
end

local function ResolveAll (names, fresh, live)
	local forbidden = Forbidden (fresh)
	local swappable, refused = {}, {}
	for _, name in ipairs (names) do
		local resolved = Resolve (name, fresh, live, forbidden)
		if resolved.reason then refused [#refused + 1] = resolved else swappable [#swappable + 1] = resolved end
	end
	return swappable, refused
end

local function TellRefused (ply, heading, refused)
	Tell (ply, heading)
	for _, item in ipairs (refused) do Tell (ply, "  " .. item.name .. ": " .. item.reason) end
end

-- One name a line: the console cuts a long line short.
local function TellListing (ply, feature, swappable, refused)
	if #swappable == 0 then
		Tell (ply, "hotswap: " .. feature .. " swappable: none")
	else
		Tell (ply, "hotswap: " .. feature .. " swappable:")
		for _, item in ipairs (swappable) do Tell (ply, "  " .. item.name) end
	end
	if #refused == 0 then
		Tell (ply, "hotswap: " .. feature .. " refused: none")
	else
		TellRefused (ply, "hotswap: " .. feature .. " refused:", refused)
	end
end

-- The live controller of a library the map has included, and its server root's path; the Battle
-- Brawlers unit's is its director.
local function LiveRoot (name)
	if name == "battle_brawlers" then return battle_brawlers.FindDirector (), "battle_brawlers/sv.lua" end
	if not GAMEMODE:IsIncluded (name) then return nil end
	return GAMEMODE:Include (name), "includes/" .. name .. "/sv.lua"
end

concommand.Add ("sand_hotswap_library", function (ply, _, args)
	if not Allowed (ply) then return end
	local feature = args [1]
	local live, rootPath = LiveRoot (feature)
	if not live then
		Tell (ply, "hotswap: " .. tostring (feature) .. " is not loaded on this map")
		return
	end
	local chunk = CompileFile (WS.LoaderFile (rootPath))
	local fresh = setfenv (chunk, RerunEnv ()) ()
	if #args < 2 then
		TellListing (ply, feature, ResolveAll (AllNames (fresh, live), fresh, live))
		return
	end
	local swappable, refused = ResolveAll ({ unpack (args, 2) }, fresh, live)
	if #refused > 0 then
		TellRefused (ply, "hotswap: " .. feature .. " refused, nothing copied:", refused)
		return
	end
	for _, item in ipairs (swappable) do item.into [item.key] = item.fn end
	Tell (ply, "hotswap: " .. feature .. " " .. table.concat (args, " ", 2) .. " swapped")
end)
