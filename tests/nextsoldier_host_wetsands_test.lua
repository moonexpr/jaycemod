-- WetSands' host answers a soldier's whole port (sh_nextsoldier_host.lua), and tells a soldier of
-- the war where the nearest health and the nearest ammo it may take are: the health kits the
-- soldier itself finds (its FindHealthKits: touchable and reachable), and the map's ammo packs
-- that would give themselves to its body.
local T = dofile ("tests/harness.lua")

local function LoadHost (packs)
	local installed
	local env = setmetatable (
		{
			WS =
			{
				require = T.require,
				ClipMasks = function () return { brushes = 7, solid = 8 } end
			},
			ents = { FindByClass = function (class) return packs and packs [class] or {} end },
			nextsoldier = { host = { Install = function (host) installed = host end } }
		},
		{ __index = _G }
	)
	setfenv (assert (loadfile (T.ROOT .. "sh_nextsoldier_host.lua")), env) ()
	return installed
end

-- The war's soldier as its tree is inserted with it (trait_soldier.lua): its body, where it
-- stands and the kits it finds.
local function Soldier (at, kits)
	return
	{
		ent = { name = "body" },
		Position = function () return at end,
		FindHealthKits = function () return kits or {} end
	}
end

local function Pack (x, y, z, takers)
	return
	{
		GetPos = function () return { x = x, y = y, z = z } end,
		ValidTouch = function (_, ent) return takers == nil or takers [ent] == true end
	}
end

T.test ("it answers a soldier's whole port", function ()
	local host = LoadHost ()
	T.eq (nextsoldier.host.PORT:Check (host), host, "every method, NearestHealth and NearestAmmo with them")
end)

T.test ("the nearest health is the nearest kit the soldier finds", function ()
	local host = LoadHost ()
	local near, far = { pos = { x = 100, y = 0, z = 0 } }, { pos = { x = 0, y = 500, z = 0 } }
	T.eq (host:NearestHealth (Soldier ({ x = 0, y = 0, z = 0 }, { far, near })),   near.pos, "the nearer kit's place")
	T.eq (host:NearestHealth (Soldier ({ x = 0, y = 450, z = 0 }, { far, near })), far.pos,  "from where it stands")
	T.eq (host:NearestHealth (Soldier ({ x = 0, y = 0, z = 0 }, {})),              nil,      "none it may take")
end)

T.test ("the nearest ammo is the nearest pack that gives itself to the soldier's body", function ()
	local soldier = Soldier ({ x = 0, y = 0, z = 0 })
	local host = LoadHost (
		{
			item_ammopack_small  = { Pack (50, 0, 0, {}) },
			item_ammopack_medium = { Pack (0, 300, 0), Pack (0, 0, 200, { [soldier.ent] = true }) },
			item_ammopack_full   = { Pack (900, 0, 0) }
		}
	)
	local where = host:NearestAmmo (soldier)
	T.eq (where.z, 200, "the nearest it may touch: the small pack nearer is not its team's, or is respawning")
	T.eq (where.x, 0)
	T.eq (LoadHost ({}):NearestAmmo (soldier), nil, "no pack on the map")
end)

T.finish ()
