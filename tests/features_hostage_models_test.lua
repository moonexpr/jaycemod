-- The hostages' models (npc_civilian's) and what the class preloads as the
-- map's first civilian is made: the same models, each a path under models/
-- that ends in .mdl, none named twice.
local T = dofile ("tests/harness.lua")

-- The class under stubbed GMod globals: what it precaches as its first is made, and the model a
-- civilian of each entity index is given.
local precached = {}
local env = setmetatable (
	{
		SERVER = true,
		CLIENT = false,
		AddCSLuaFile = function () end,
		WS = { require = T.require },
		baseclass = { Get = function () return { CustomInitialize = function () end } end },
		resource = { AddWorkshop = function () end },
		util = { PrecacheModel = function (path) precached [#precached + 1] = path end }
	},
	{ __index = _G }
)
local ENT = T.LoadEntity ("addons/sandcastle/gamemodes/wetsands/entities/entities/npc_civilian.lua", env)

local function ModelOf (index)
	local civilian = setmetatable ({}, { __index = function () return function () end end })
	function civilian:EntIndex () return index end
	function civilian:SetModel (path) self.model = path end
	ENT.CustomInitialize (civilian)
	return civilian.model
end

local Models = {}
function Models.Pick (n) return ModelOf (n) end
function Models.All ()
	local all = {}
	for n = 1, #precached do all [n] = ModelOf (n) end
	return all
end
ModelOf (1)
local resources = { models = precached }

local function Sorted (list)
	local copy = {}
	for i, path in ipairs (list) do copy [i] = path end
	table.sort (copy)
	return copy
end

-- The Classified Civilian addon's npc_civilian models (its friendly
-- civilians, one a team colour), which animate; the Female Civilian, a
-- player model with only a reference pose, is not among them.
T.test ("the hostages are the four npc_civilian models", function ()
	T.eq (#Models.All (), 4, "four")
	for _, path in ipairs (Models.All ()) do
		T.eq (path:match ("^models/player/team/fortress/npc_arces_%l+_civilian%.mdl$") ~= nil, true, path)
	end
end)

T.test ("every model is a lower-case .mdl path under models/", function ()
	for _, path in ipairs (Models.All ()) do
		T.eq (path:match ("^models/[%l%d_/]+%.mdl$") ~= nil, true, path)
	end
end)

T.test ("no model is named twice", function ()
	local seen = {}
	for _, path in ipairs (Models.All ()) do
		T.eq (seen [path], nil, path .. " twice")
		seen [path] = true
	end
end)

T.test ("a hostage's look is drawn from all models by a number the caller gives", function ()
	local all = Models.All ()
	T.eq (Models.Pick (1),        all [1],    "the first")
	T.eq (Models.Pick (#all),     all [#all], "the last")
	T.eq (Models.Pick (#all + 1), all [1],    "it wraps")
end)

T.test ("the class preloads exactly its models", function ()
	local names = Sorted (resources.models)
	local expected = Sorted (Models.All ())
	T.eq (#names, #expected, "how many")
	for i = 1, #names do T.eq (names [i], expected [i], "model " .. i) end
end)

T.finish ()
