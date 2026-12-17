-- The host NextBot2 and NextSoldier run on where the mode installs none of its own
-- (nextsoldier.host.DEFAULT, which the addon's autorun installs): GMod's own answers, whole, so
-- a NextBot or a soldier works on plain Sandcastle or Sandbox.
local T = dofile ("tests/harness.lua")
local Host = nextsoldier.host

-- GMod's: its gravity, and the unassigned team
local gravity = 600
GetConVar = function (name)
	if name == "sv_gravity" then return { GetFloat = function () return gravity end } end
end
TEAM_UNASSIGNED = 1001

T.test ("the default answers a soldier's whole port, NextBot2's with it", function ()
	T.eq (Host.PORT:Check (Host.DEFAULT),             Host.DEFAULT, "every method")
	T.eq (nextbot2.host.NEXTBOT:Check (Host.DEFAULT), Host.DEFAULT, "NextBot2's")
end)

T.test ("installed, it is NextBot2's host and a soldier's", function ()
	local before = nextbot2.host.current
	Host.Install (Host.DEFAULT)
	T.eq (nextbot2.host.current, Host.DEFAULT, "NextBot2's")
	T.eq (Host.Soldier (),       Host.DEFAULT, "a soldier's")
	if before then Host.Install (before) end
end)

T.test ("it steps a stair and crouch jumps as GMod's player_default on the map's gravity", function ()
	local step, jump = Host.DEFAULT:Movement ()
	T.eq (step, 18, "a stair step")
	-- sv_gravity 600 (GMod's): 200 squared over 1200, and 36 tucked
	T.near (jump, 200 * 200 / 1200 + 36, 1e-9, "a crouch jump")
	gravity = 800
	local _, heavier = Host.DEFAULT:Movement ()
	T.near (heavier, 200 * 200 / 1600 + 36, 1e-9, "lower on a heavier gravity")
	gravity = 600
end)

T.test ("no factions, no enemy, and every area fits", function ()
	T.eq (#Host.DEFAULT:PlayerFactions ({}),    0,   "no faction")
	T.eq (Host.DEFAULT:FactionEnemy ("anyone"), nil, "no enemy")
	T.eq (Host.DEFAULT:PathClearance ({}),      nil, "no clearance to price by")
end)

T.test ("a player is on its team, anything else on none", function ()
	local ply = { IsPlayer = function () return true end, Team = function () return 2 end }
	local npc = { IsPlayer = function () return false end }
	T.eq (Host.DEFAULT:TeamOf (ply), 2,    "a player's")
	T.eq (Host.DEFAULT:TeamOf (npc), 1001, "none")
end)

-- GMod's entities by class, a trailing * matching any ending, as ents.FindByClass does.
local function Item (class, x, y, z)
	return { class = class, GetPos = function () return { x = x, y = y, z = z } end }
end

local function WithItems (items, run)
	local saved = ents
	ents =
	{
		FindByClass = function (pattern)
			local found = {}
			local prefix = pattern:match ("^(.*)%*$")
			for _, item in ipairs (items) do
				local matches = prefix and item.class:sub (1, #prefix) == prefix or item.class == pattern
				if matches then found [#found + 1] = item end
			end
			return found
		end
	}
	local ok, why = pcall (run)
	ents = saved
	if not ok then error (why, 0) end
end

local function Soldier (x, y, z)
	return { GetPos = function () return { x = x, y = y, z = z } end }
end

T.test ("the nearest health is the nearest of HL2's health kits and vials, wherever it lies", function ()
	local far, near = Item ("item_healthkit", 900, 0, 0), Item ("item_healthvial", 0, 0, 300)
	WithItems ({ far, near, Item ("item_ammo_smg1", 10, 0, 0), Item ("item_healthcharger", 5, 0, 0) }, function ()
		local where = Host.DEFAULT:NearestHealth (Soldier (0, 0, 0))
		T.eq (where.x, 0, "the vial's place, not the nearer ammo's or the wall charger's")
		T.eq (where.z, 300, "height counted")
		T.eq (Host.DEFAULT:NearestHealth (Soldier (800, 0, 0)).x, 900, "the nearest to the soldier asking")
	end)
end)

T.test ("the nearest ammo is the nearest of HL2's ammo items", function ()
	local items =
	{
		Item ("item_ammo_pistol", 400, 0, 0),
		Item ("item_box_buckshot", 0, 200, 0),
		Item ("item_rpg_round", 0, 0, 600),
		Item ("item_healthkit", 1, 0, 0)
	}
	WithItems (items, function ()
		T.eq (Host.DEFAULT:NearestAmmo (Soldier (0, 0, 0)).y,   200, "a box of buckshot, not the nearer health kit")
		T.eq (Host.DEFAULT:NearestAmmo (Soldier (500, 0, 0)).x, 400, "any item_ammo_* class")
		T.eq (Host.DEFAULT:NearestAmmo (Soldier (0, 0, 700)).z, 600, "an RPG round")
	end)
end)

T.test ("with none on the map there is nowhere to go", function ()
	WithItems ({}, function ()
		T.eq (Host.DEFAULT:NearestHealth (Soldier (0, 0, 0)), nil, "no health")
		T.eq (Host.DEFAULT:NearestAmmo (Soldier (0, 0, 0)),   nil, "no ammo")
	end)
end)

T.finish ()
