-- What every NextBot2 does unless its class says otherwise (base_nextbot2's LocomotionDefaults):
-- it climbs what its path prices as a climb (ClimbLedges; its path's clearance climbs with it, an
-- obstacle the mesh lacks included) and goes round a small top its path would climb past its jump
-- (PassBeside). dev_nb2_lake's cases passed for its case walker, which turned both on, and failed
-- for npc_pathfollower, which kept the base's: the base is what a case tests.
local T = dofile ("tests/harness.lua")

local ENTITIES = T.ADDON_TREES.nextbot2 .. "entities/"

local function Shared (class)
	local ENT = {}
	local env = setmetatable (
		{
			ENT           = ENT,
			Vector        = function (x, y, z) return { x = x, y = y, z = z } end,
			FindMetaTable = function () return {} end,
			AddCSLuaFile  = function () end
		},
		{ __index = _G }
	)
	env.include = function (file)
		local chunk = assert (loadfile (ENTITIES .. class .. "/" .. file))
		setfenv (chunk, env)
		chunk ()
	end
	env.include ("shared.lua")
	return ENT
end

local function Code (path)
	local file = assert (io.open (path))
	local text = file:read ("*a")
	file:close ()
	return (text:gsub ("%-%-[^\n]*", ""))
end

T.test ("a NextBot2 climbs ledges and goes round small tops by default", function ()
	local base = Shared ("base_nextbot2").LocomotionDefaults
	T.eq (base.ClimbLedges, true, "climbs what its path prices as a climb")
	T.eq (base.PassBeside,  true, "round a small top its path would climb past its jump")
	T.defined (base.ClimbLedgesMaxHeight, "how high it climbs")
end)

T.test ("the soldier, the path follower and the case walker take the base's way of moving", function ()
	for _, path in ipairs (
		{
			ENTITIES .. "base_nextsoldier/shared.lua",
			ENTITIES .. "npc_pathfollower/shared.lua",
			"addons/sandcastle_dev/lua/entities/nb2_case_walker.lua"
		}
	) do
		local code = Code (path)
		T.eq (code:match ("ClimbLedges%s*=%s*false"), nil, path .. " climbs as the base does")
		T.eq (code:match ("PassBeside%s*=%s*false"),  nil, path .. " goes round as the base does")
	end
	local walker = Code ("addons/sandcastle_dev/lua/entities/nb2_case_walker.lua")
	T.eq (walker:match ("ClimbLedges%s*="), nil, "the case walker is a plain NextBot2: no climbing of its own")
	T.eq (walker:match ("PassBeside%s*="),  nil, "nor going round of its own")
end)

-- Legs are a responder a bot equips (engine.InsertGroup, as NextSoldier's group_identity.Give
-- does), not a part of every NextBot2: the base names none, makes none and inserts none.
T.test ("the base NextBot2 has no legs of its own", function ()
	local code = Code (ENTITIES .. "base_nextbot2/init.lua")
	T.eq (code:match ("ENT%.Legs"),         nil, "no legs named by its class")
	T.eq (code:match ("LegsAction"),        nil, "no hook making them")
	T.eq (code:match ("InsertGroup"),       nil, "none inserted at its spawn")
	T.eq (code:match ("self%.Legs"),        nil, "no component needed for them")
	T.eq (Shared ("base_nextbot2").Legs,    nil, "nor in what clients share")
end)

T.finish ()
