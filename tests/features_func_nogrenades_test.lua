-- func_nogrenades (CNoGrenadesZone, InNoGrenadeZone): while enabled, a grenade (a class
-- game_manager knows as one) touching it fizzles, if the zone is any team's (TeamNum 0) or the
-- grenade's. A grenade with no team of its own is its owner's.
local T = dofile ("tests/harness.lua")

local UNASSIGNED, RED, BLU = 0, 2, 3
local BASE_FILE = "addons/sandcastle/gamemodes/sandcastle/entities/entities/base_brush2.lua"
local FILE = "addons/sandcastle/gamemodes/sandcastle/entities/entities/func_nogrenades.lua"

local effects, pending = {}, {}
local env = setmetatable (
	{
		TF_TEAM_UNASSIGNED = UNASSIGNED,
		Vector = function (x, y, z) return { x = x, y = y, z = z } end,
		EffectData = function ()
			local data = {}
			function data:SetOrigin (origin) self.origin = origin end
			return data
		end,
		util = { Effect = function (name, data) effects [#effects + 1] = { name = name, origin = data.origin } end },
		IsValid = function (value) return value ~= nil and value:IsValid () end,
		-- removal after the touch, as GMod's timer runs it: the tests run it themselves
		SafeRemoveEntityDelayed = function (ent) pending [#pending + 1] = ent end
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

-- GMod's NULL entity: what GetOwner gives for no owner.
local NULL_ENTITY = { IsValid = function () return false end }

local function Entity (class, team, owner)
	local ent = { removed = false }
	function ent:GetClass () return class end
	function ent:IsValid () return not self.removed end
	function ent:WorldSpaceCenter () return { x = 0, y = 0, z = 0 } end
	function ent:Team () return team or UNASSIGNED end
	function ent:GetOwner () return owner or NULL_ENTITY end
	function ent:Remove () self.removed = true end
	return ent
end

-- What the zone gave to be removed, removed.
local function Settle ()
	for _, ent in ipairs (pending) do ent:Remove () end
	pending = {}
end

local function Zone (fields)
	function fields:Team () return self.team end
	return setmetatable (fields, { __index = function (_, key) return ENT [key] or BASE [key] end })
end

T.test ("an enabled zone of any team fizzles a grenade touching it, and nothing else", function ()
	Games ()
	local frag, prop = Entity ("npc_grenade_frag", RED), Entity ("prop_physics")
	local zone = Zone ({ enabled = true, team = UNASSIGNED })
	effects = {}
	zone:Touch (frag)
	zone:Touch (prop)
	Settle ()
	T.eq (frag.removed, true,  "the grenade")
	T.eq (prop.removed, false, "what is no grenade")
	T.eq (#effects,     1,     "a fizzle shown")
end)

T.test ("a disabled zone fizzles nothing", function ()
	Games ()
	local mine = Entity ("npc_tripmine")
	Zone ({ enabled = false, team = UNASSIGNED }):Touch (mine)
	Settle ()
	T.eq (mine.removed, false, "kept")
end)

T.test ("a team's zone fizzles that team's grenades alone, an unteamed grenade its owner's", function ()
	Games ()
	local red, blu = Entity ("bmesa_satchel", RED), Entity ("bmesa_satchel", BLU)
	local owned = Entity ("npc_satchel", UNASSIGNED, Entity ("player", RED))
	local zone = Zone ({ enabled = true, team = RED })
	for _, ent in ipairs ({ red, blu, owned }) do zone:Touch (ent) end
	Settle ()
	T.eq (red.removed,   true,  "the zone's team")
	T.eq (blu.removed,   false, "the other team")
	T.eq (owned.removed, true,  "its owner's team")
end)

T.test ("a grenade touching again before it is gone fizzles once", function ()
	Games ()
	local frag = Entity ("npc_grenade_frag")
	local zone = Zone ({ enabled = true, team = UNASSIGNED })
	effects, pending = {}, {}
	zone:Touch (frag)
	zone:Touch (frag)
	T.eq (#effects,     1,     "one fizzle")
	T.eq (#pending,     1,     "removed once")
	T.eq (frag.removed, false, "not inside its touch: after it")
end)

T.test ("a class registered as a grenade fizzles too", function ()
	local Games = Games ()
	Games.RegisterGrenade ("ent_projectile_pipe")
	local pipe = Entity ("ent_projectile_pipe", BLU)
	Zone ({ enabled = true, team = UNASSIGNED }):Touch (pipe)
	Settle ()
	T.eq (pipe.removed, true, "fizzled")
end)

T.finish ()
