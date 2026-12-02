-- NextBot2 stands on its own: its library (lua/nextbot2/) and its base entity (base_nextbot2)
-- read nothing of NextSoldier, so a plain NextBot2 set-up runs without any NextSoldier code
-- (addons/nextsoldier/docs/nextbot2-split-plan.md).
local T = dofile ("tests/harness.lua")

local LUA = T.ADDON_TREES.nextbot2
local TREES = { LUA .. "nextbot2/", LUA .. "entities/base_nextbot2/" }

-- The crossings left, each until the phase that ends it: none since the crate was split, its
-- binary gmsv_nextbot2 publishing at nextbot2.* itself.
local PENDING = {}

local function Files ()
	local files = {}
	for _, dir in ipairs (TREES) do
		local list = assert (io.popen ("find " .. dir .. " -name '*.lua' | sort"))
		for path in list:lines () do files [#files + 1] = path end
		list:close ()
	end
	return files
end

local function Code (path)
	local file = assert (io.open (path))
	local text = file:read ("*a")
	file:close ()
	return (text:gsub ("%-%-%[%[.-%]%]", ""):gsub ("%-%-[^\n]*", ""))
end

T.test ("NextBot2's library and base entity are on disk", function ()
	local files = Files ()
	T.eq (#files > 40, true, "found only " .. #files .. " files")
end)

T.test ("NextBot2 reads nothing of NextSoldier, but for the binary's pending crossings", function ()
	for _, path in ipairs (Files ()) do
		local code = Code (path)
		for _, allowed in ipairs (PENDING [path:sub (#LUA + 1)] or {}) do code = code:gsub (allowed, "") end
		T.eq (code:match ("nextsoldier[%.%w_/]*"), nil, path .. " reads NextSoldier")
		T.eq (code:match ("base_nextsoldier"),     nil, path .. " names NextSoldier's soldier")
		T.eq (code:match ("CreateNextSoldier"),    nil, path .. " makes its bot players by NextSoldier's name")
	end
end)

-- The library and the base entity's files loaded in a world where NextSoldier is out of reach:
-- no nextsoldier global, and an include of any of its files refused.
T.test ("NextBot2 loads with NextSoldier out of reach", function ()
	local saved = rawget (_G, "nextsoldier")
	local savedBot = rawget (_G, "nextbot2")
	local env
	local function Include (file)
		if file:match ("^nextsoldier/") then error ("NextBot2 included NextSoldier's " .. file, 2) end
		local chunk = assert (loadfile (T.File (file)))
		setfenv (chunk, env)
		return chunk ()
	end
	env = setmetatable (
		{
			include      = Include,
			AddCSLuaFile = function () end,
			require      = function (name)
				if name == "nextsoldier" then return end
				return T.require (name)
			end
		},
		{
			__index = function (_, key)
				if key == "nextsoldier" then return nil end
				return _G [key]
			end,
			__newindex = _G
		}
	)
	-- module() reuses a loaded module's table without making its global path again: a fresh load
	-- is one with neither library's modules loaded
	local savedModules = {}
	for name, module in pairs (package.loaded) do
		if name:match ("^nextbot2%.") or name:match ("^nextsoldier%.") then
			savedModules [name], package.loaded [name] = module, nil
		end
	end
	_G.nextsoldier, _G.nextbot2 = nil, nil
	local ok, why = pcall (function ()
		T.WhileLoading (function () Include ("nextbot2/sh_init.lua") end)
	end)
	local loaded, soldier = rawget (_G, "nextbot2"), rawget (_G, "nextsoldier")
	_G.nextsoldier, _G.nextbot2 = saved, savedBot
	for name in pairs (package.loaded) do
		if name:match ("^nextbot2%.") or name:match ("^nextsoldier%.") then package.loaded [name] = nil end
	end
	for name, module in pairs (savedModules) do package.loaded [name] = module end
	T.eq (ok,      true, tostring (why))
	T.eq (soldier, nil,  "loading NextBot2 made a nextsoldier global")
	for _, path in ipairs ({ "components", "host", "bots", "behavior", "senses", "world", "player" }) do
		T.eq (type (loaded [path]), "table", "nextbot2." .. path)
	end
	T.eq (type (loaded.behavior.action),  "table", "nextbot2.behavior.action")
	T.eq (type (loaded.behavior.battery), "table", "nextbot2.behavior.battery")
end)

-- GMod's own libraries, as a stand-in that answers anything: what base_nextbot2 reads of the game
-- as it loads (CreateConVar, FindMetaTable, util...) is not what this test is about.
local function Anything ()
	local stub
	stub = setmetatable ({},
		{
			__index = function () return stub end,
			__call = function () return stub end,
			__add = function () return 0 end,
			__sub = function () return 0 end,
			__mul = function () return 0 end,
			__div = function () return 0 end,
			__unm = function () return 0 end,
			__concat = function () return "" end
		}
	)
	return stub
end

-- A plain NextBot's mode: the host NextBot2 asks for, and nothing of a soldier's.
local function PlainHost ()
	local host = {}
	for _, method in ipairs (nextbot2.host.NEXTBOT:Methods ()) do host [method] = function () return 18, 56 end end
	host.Marksmanship = function () return { track = { alpha = 1 }, pan = {} } end
	return host
end

T.test ("base_nextbot2 loads on NextBot2 alone, under a plain NextBot's host", function ()
	local FOLDER = "entities/base_nextbot2/"
	local kept = nextbot2.host.current
	nextbot2.host.Install (PlainHost ())
	local ENT, env = {}, nil
	local stub = Anything ()
	-- GMod's include: beside the including file first, then from the entity's folder
	local dirs = { "" }
	local function Include (file)
		local dir = dirs [#dirs]
		local path = T.File (FOLDER .. dir .. file)
		local found = io.open (path)
		if found then found:close () else dir, path = "", T.File (FOLDER .. file) end
		local chunk = assert (loadfile (path))
		setfenv (chunk, env)
		dirs [#dirs + 1] = dir .. (file:match ("^(.*/)") or "")
		local results = { pcall (chunk) }
		dirs [#dirs] = nil
		if not results [1] then error (results [2], 0) end
		return unpack (results, 2)
	end
	env = setmetatable (
		{
			ENT          = ENT,
			include      = Include,
			AddCSLuaFile = function () end,
			SERVER       = true
		},
		{
			__index = function (_, key)
				if key == "nextsoldier" or key == "base_nextsoldier" then return nil end
				local value = _G [key]
				if value == nil then return stub end
				return value
			end
		}
	)
	local ok, why = pcall (Include, "init.lua")
	nextbot2.host.current = kept
	T.eq (ok,                    true,       tostring (why))
	T.eq (ENT.Behavior,          "NextBot2", "its root, NextBot2's own")
	T.eq (type (ENT.Initialize), "function", "a bot's setup")
end)

T.finish ()
