-- team_train_watcher's cart HUD: each active watcher networks its cart in its place among them
-- (CartHud.Order: BLU's above RED's, then by entity index). A watcher keeps its team as any
-- teamplay entity does, on Entity:Team (trait_teamplay), and no field of its own.
local T = dofile ("tests/harness.lua")

local RED, BLU = 2, 3
local FILE = "addons/sandcastle/gamemodes/sandcastle/entities/entities/team_train_watcher/init.lua"

local watchers, globals = {}, {}
local function Set (key, value) globals [key] = value end
local env = setmetatable (
	{
		SERVER = true,
		CLIENT = false,
		TEAM_RED = RED,
		TEAM_BLUE = BLU,
		GAMEMODE = T.GAMEMODE,
		AddCSLuaFile = function () end,
		CreateConVar = function () return { GetFloat = function () return 0 end } end,
		ents = { FindByClass = function (class) return class == "team_train_watcher" and watchers or {} end },
		SetGlobal2Int = Set,
		SetGlobal2Float = Set,
		SetGlobal2Bool = Set,
		SetGlobal2String = Set
	},
	{ __index = _G }
)
local ENT = T.LoadEntity (FILE, env)

-- An active watcher of a team at an entity index, its HUD state its team's.
local function Watcher (team, index)
	local watcher = setmetatable ({ activated = true }, { __index = ENT })
	function watcher:Team () return team end
	function watcher:EntIndex () return index end
	function watcher:HudState ()
		return
		{
			team = team, progress = 0, speed = 0, cappers = 0, recedeAt = 0, canRecede = false, alarm = false,
			cps = {}, owners = {}
		}
	end
	watchers [#watchers + 1] = watcher
	return watcher
end

T.test ("in a race BLU's cart is published first, whichever watcher has the lower index", function ()
	local red, blu = Watcher (RED, 10), Watcher (BLU, 20)
	red:PublishHud ()
	blu:PublishHud ()
	T.eq (globals.sc_cart_count,  2,   "both carts")
	T.eq (globals.sc_cart_1_team, BLU, "BLU's cart in the first place")
	T.eq (globals.sc_cart_2_team, RED, "RED's in the second")
end)

T.finish ()
