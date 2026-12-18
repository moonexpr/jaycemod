-- sv_teams_conditions.lua's think (WS.ThinkRoundConditions, from GM:Think): it keeps every team
-- member's round conditions, and hides a loser's weapon (CTFPlayerShared's SetWeaponVisible( false )). A team
-- member may hold no weapon at all (NextSoldier's path follower, sent along a lane on a team by
-- ns_lanes_probe): it is passed over, never an error, for an error in GM:Think stops the war's
-- tick behind it.
local T = dofile ("tests/harness.lua")

local EF_NODRAW = 32

-- A weapon, keeping its effects.
local function Weapon ()
	local weapon = { effects = 0 }
	function weapon:AddEffects (e) self.effects = bit.bor (self.effects, e) end
	function weapon:RemoveEffects (e) self.effects = bit.band (self.effects, bit.bnot (e)) end
	return weapon
end

-- A soldier (an NPC holding weapon), or with no weapon a body holding none.
local function Member (weapon)
	local ent = { health = 100 }
	function ent:IsPlayer () return false end
	function ent:Health () return self.health end
	function ent:WaterLevel () return 0 end
	function ent:InCondition () return false end
	function ent:AddCondition () end
	function ent:RemoveCondition () end
	if weapon then function ent:GetActiveWeapon () return weapon end end
	return ent
end

-- The file loaded over a round whose losers are `losers`, its team members `members`; its think.
local function Think (members, losers)
	local WS =
	{
		PlayerRules = gameplay.players,
		TeamRules = gameplay.teams,
		TEAM_RED = 2,
		TEAM_BLUE = 3,
		require = T.require,
		State = function () return {} end,
		Winner = function () return nil end,
		TeamMembers = function (t) return t == 2 and { unpack (members) } or {} end,
		IsLoser = function (ent) return losers [ent] == true end
	}
	local env = setmetatable (
		{
			WS = WS,
			EF_NODRAW = EF_NODRAW,
			CurTime = function () return 100 end,
			IsValid = function (value) return value ~= nil end,
			conditions = conditions,
			team = { GetPlayers = function () return {} end },
			player = { GetAll = function () return {} end },
			GetGlobal2Bool = function (_, default) return default end
		}, { __index = _G })
	setfenv (assert (loadfile (T.ROOT .. "sv_teams_conditions.lua")), env) ()
	return function () WS.ThinkRoundConditions (100) end
end

T.test ("a loser soldier's weapon is hidden", function ()
	local weapon = Weapon ()
	local soldier = Member (weapon)
	Think ({ soldier }, { [soldier] = true }) ()
	T.eq (bit.band (weapon.effects, EF_NODRAW) ~= 0, true, "not drawn")
end)

T.test ("a team member holding no weapon is passed over, and the others still kept", function ()
	local weapon = Weapon ()
	local soldier, follower = Member (weapon), Member (nil)
	local think = Think ({ follower, soldier }, { [soldier] = true, [follower] = true })
	local ok, err = pcall (think)
	T.eq (ok and "ran" or err,                       "ran", "no error")
	T.eq (bit.band (weapon.effects, EF_NODRAW) ~= 0, true,  "the soldier's weapon hidden all the same")
end)

T.finish ()
