-- func_nogrenades (CNoGrenadesZone, InNoGrenadeZone): while enabled, a grenade game_manager
-- tracks fizzles as it is found inside, if the zone is any team's (TeamNum 0) or the grenade's.
-- A grenade with no team of its own is its owner's.
local T = dofile ("tests/harness.lua")

local UNASSIGNED, RED, BLU = 0, 2, 3
local BASE_FILE = "addons/sandcastle/gamemodes/sandcastle/entities/entities/base_brush2.lua"
local FILE = "addons/sandcastle/gamemodes/sandcastle/entities/entities/func_nogrenades.lua"

local effects = {}
local env = setmetatable (
	{
		TF_TEAM_UNASSIGNED = UNASSIGNED,
		Vector = function (x, y, z) return { x = x, y = y, z = z } end,
		CurTime = function () return 10 end,
		EffectData = function ()
			local data = {}
			function data:SetOrigin (origin) self.origin = origin end
			return data
		end,
		util = { Effect = function (name, data) effects [#effects + 1] = { name = name, origin = data.origin } end },
		IsValid = function (value) return value ~= nil and value:IsValid () end
	},
	{ __index = _G }
)
local BASE = T.LoadEntity (BASE_FILE, env)
env.baseclass = { Get = function () return BASE end }
local ENT = T.LoadEntity (FILE, env)

local function Games ()
	package.loaded.game_manager, game_manager = nil, nil
	baseclass = { Set = function () end }
	dofile ("addons/sandcastle/gamemodes/sandcastle/gamemode/includes/modules/game_manager.lua")
	env.game_manager = package.loaded.game_manager
	return env.game_manager
end

-- A point on a line: inside the zone between 0 and 10.
local function Point (x)
	return { x = x, WithinAABox = function (self, mins, maxs) return self.x >= mins and self.x <= maxs end }
end

local function Entity (class, x, team, owner)
	local ent = { removed = false }
	function ent:GetClass () return class end
	function ent:IsValid () return not self.removed end
	function ent:GetPos () return Point (x) end
	function ent:WorldSpaceCenter () return Point (x) end
	function ent:Team () return team or UNASSIGNED end
	function ent:GetOwner () return owner end
	function ent:Remove () self.removed = true end
	return ent
end

local function Zone (fields)
	local zone = setmetatable (fields, { __index = function (_, key) return ENT [key] or BASE [key] end })
	function zone:WorldToLocal (pos) return pos end
	function zone:OBBMins () return 0 end
	function zone:OBBMaxs () return 10 end
	function zone:NextThink (at) self.nextThink = at end
	return zone
end

T.test ("an enabled zone of any team fizzles every grenade inside it, and none outside", function ()
	local Games = Games ()
	local inside, outside = Entity ("npc_grenade_frag", 5, RED), Entity ("hegrenade_projectile", 20, BLU)
	local prop = Entity ("prop_physics", 5)
	for _, ent in ipairs ({ inside, outside, prop }) do Games.Track (ent) end
	effects = {}
	Zone ({ enabled = true, team = UNASSIGNED }):Think ()
	T.eq (inside.removed,  true,  "the grenade inside")
	T.eq (outside.removed, false, "the grenade outside")
	T.eq (prop.removed,    false, "what is no grenade")
	T.eq (#effects,        1,     "a fizzle shown")
end)

T.test ("a disabled zone fizzles nothing", function ()
	local Games = Games ()
	local mine = Entity ("npc_tripmine", 5)
	Games.Track (mine)
	Zone ({ enabled = false, team = UNASSIGNED }):Think ()
	T.eq (mine.removed, false, "kept")
end)

T.test ("a team's zone fizzles that team's grenades alone, an unteamed grenade its owner's", function ()
	local Games = Games ()
	local red, blu = Entity ("bmesa_satchel", 5, RED), Entity ("bmesa_satchel", 5, BLU)
	local owned = Entity ("npc_satchel", 5, UNASSIGNED, Entity ("player", 0, RED))
	for _, ent in ipairs ({ red, blu, owned }) do Games.Track (ent) end
	Zone ({ enabled = true, team = RED }):Think ()
	T.eq (red.removed,   true,  "the zone's team")
	T.eq (blu.removed,   false, "the other team")
	T.eq (owned.removed, true,  "its owner's team")
end)

T.test ("a zone looks again the next tick", function ()
	Games ()
	local zone = Zone ({ enabled = false, team = UNASSIGNED })
	T.eq (zone:Think (),  true, "thinks again")
	T.eq (zone.nextThink, 10,   "at once")
end)

T.finish ()
