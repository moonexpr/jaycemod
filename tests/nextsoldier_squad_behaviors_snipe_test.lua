-- nextsoldier.squad.behaviors.snipe: a sniper's legs on its mission (TF2's CTFBotSniperLurk's
-- moves, as L4D2's legs carry a survivor): drawn by its odds, dominate (hold over an open zone), roam
-- it (on at a walk from spot to spot) or lurk over the objective; never a run but to get away.
local T = dofile ("tests/harness.lua")
local Snipe = nextsoldier.squad.behaviors.snipe
local GIB = nextsoldier.behavior.gib_behaviors
local Lease = world.lease
local F = dofile ("tests/fake_legs.lua")

local function P (x, y, z) return { x = x, y = y, z = z or 0 } end
local function Spot (x, y) return { vantage = P (x, y), theater = P (x + 2000, y) } end

-- A sniper told a mission's order; draw, the legs' draws (LegsDraw), 0 unless given.
local function Sniper (missions, draw, claims)
	local order = Snipe.Snipe ({ point = P (0, 0), claims = claims or Lease.New () })
	order:Offer (missions, { dominate = 1, roam = 1, objective = 1 })
	local me, _, legs = F.OnOrder (order, nil)
	me.at = P (0, 0)
	me.draw = draw or 0
	function me:LegsDraw () return self.draw end
	return me, legs, order
end

local function Run (me, legs, seconds, step)
	for _ = 1, math.ceil (seconds / step) do
		me.now = me.now + step
		legs:Update (me)
	end
end

T.test ("a mission is drawn by its odds", function ()
	local odds = { dominate = 2, roam = 1, objective = 1 }
	T.eq (Snipe.Draw (odds, 0),    "dominate",  "the first half")
	T.eq (Snipe.Draw (odds, 0.6),  "roam",      "the next quarter")
	T.eq (Snipe.Draw (odds, 0.99), "objective", "the last")
end)

T.test ("told a snipe, a sniper walks to a spot of its mission, then stands there, holding it", function ()
	local spot = Spot (500, 500)
	local me, legs, order = Sniper ({ dominate = { spots = { spot } } })
	T.eq (legs.name, "LegsSnipe", "its legs on the mission")
	legs:OnStart (me)
	legs:Update (me)
	T.eq (order:Mission (), "dominate",    "drawn")
	T.eq (me.spot,          spot.vantage,  "to its spot")
	T.eq (me.gait,          GIB.GAIT.WALK, "at a walk")
	T.eq (order:Holding (), false,         "not yet holding")
	me.at = P (500, 500)
	legs:Update (me)
	T.eq (me.gait,          GIB.GAIT.REST, "standing")
	T.eq (order:Holding (), true,          "holding its spot")
	T.eq (order:Home (),    spot,          "its home")
end)

T.test ("with no spot found, it walks to its mission's point; with none (the objective's), it stays", function ()
	local me, legs = Sniper ({ dominate = { spots = {}, point = P (3000, 0) } })
	legs:OnStart (me)
	legs:Update (me)
	T.eq (me.spot.x, 3000,          "to the zone")
	T.eq (me.gait,   GIB.GAIT.WALK, "at a walk")
	local still, stillLegs = Sniper ({ objective = { spots = {} } }, 0.99)
	stillLegs:OnStart (still)
	stillLegs:Update (still)
	T.eq (still.spot, still.at,      "where it is: no rush to the objective")
	T.eq (still.gait, GIB.GAIT.REST, "standing")
end)

T.test ("holding, bored after its patience with no enemy, it walks to another spot", function ()
	local first, second = Spot (500, 500), Spot (500 + Snipe.NEAR_SPOT - 1, 500)
	local me, legs = Sniper ({ dominate = { spots = { first, second } } })
	legs:OnStart (me)
	legs:Update (me)
	local home = me.spot
	me.at = P (home.x, home.y)
	Run (me, legs, Snipe.PATIENCE * (1 + GIB.TIMER_SPREAD) + 1, 0.5)
	T.eq (me.spot ~= home, true,          "on to the other")
	T.eq (me.gait,         GIB.GAIT.WALK, "at a walk")
end)

T.test ("roaming, it moves on sooner: ROAM_PATIENCE", function ()
	local first, second = Spot (500, 500), Spot (3000, -500)
	local me, legs, order = Sniper ({ roam = { spots = { first, second } } }, 0.5)
	legs:OnStart (me)
	T.eq (order:Mission (), "roam", "drawn")
	legs:Update (me)
	local home = me.spot
	me.at = P (home.x, home.y)
	Run (me, legs, Snipe.ROAM_PATIENCE * (1 + GIB.TIMER_SPREAD) + 1, 0.5)
	T.eq (me.spot ~= home, true, "on before a lurker would be")
end)

T.test ("an enemy far off: it stands where it is, and is not bored", function ()
	local me, legs, order = Sniper ({ dominate = { spots = { Spot (500, 500), Spot (900, 500) } } })
	legs:OnStart (me)
	legs:Update (me)
	me.at = P (500, 500)
	me.contact, me.enemyAt = true, P (3000, 0)
	Run (me, legs, Snipe.PATIENCE * 2, 0.5)
	T.eq (me.spot,          me.at,         "standing its ground")
	T.eq (me.gait,          GIB.GAIT.REST, "still")
	T.eq (order:Holding (), true,          "holding")
end)

T.test ("an enemy within FLEE_RANGE: it runs from it, then walks to a new spot once clear", function ()
	local first, second = Spot (500, 500), Spot (3000, 500)
	local me, legs, order = Sniper ({ dominate = { spots = { first, second } } })
	legs:OnStart (me)
	legs:Update (me)
	me.at = P (first.vantage.x, first.vantage.y)
	me.contact, me.enemyAt, me.wayFrom = true, P (700, 500), P (100, 500)
	legs:Update (me)
	T.eq (me.spot,          me.wayFrom,   "away, where the mesh lets it")
	T.eq (me.gait,          GIB.GAIT.RUN, "running")
	T.eq (order:Holding (), false,        "not holding")
	me.contact, me.enemyAt, me.at = false, nil, me.wayFrom
	legs:Update (me)
	T.eq (me.spot, second.vantage, "a new spot, the enemy knows the last")
	T.eq (me.gait, GIB.GAIT.WALK,  "walking")
end)

T.test ("two snipers take different spots", function ()
	local spots = { Spot (500, 500), Spot (3000, 500) }
	local claims = Lease.New ()
	local a, aLegs = Sniper ({ dominate = { spots = spots } }, 0, claims)
	local b, bLegs = Sniper ({ dominate = { spots = spots } }, 0, claims)
	aLegs:OnStart (a)
	aLegs:Update (a)
	bLegs:OnStart (b)
	bLegs:Update (b)
	T.eq (a.spot ~= b.spot, true, "apart")
end)

T.test ("its order changed, it takes the new one up", function ()
	local me, legs = Sniper ({ dominate = { spots = { Spot (500, 500) } } })
	legs:OnStart (me)
	me.order = nil
	local result = legs:Update (me)
	T.eq (result.action and result.action.name, "LegsAtEase", "at ease")
end)

T.test ("Pick: a first home where the draw lands among the free; bored once, near the last; twice, anywhere", function ()
	local spots = { Spot (0, 0), Spot (Snipe.NEAR_SPOT - 1, 0), Spot (Snipe.NEAR_SPOT * 3, 0) }
	local free = function () return false end
	T.eq (Snipe.Pick (spots, nil, 0, function (s) return s == spots [1] end, 0), spots [2], "the first free")
	T.eq (Snipe.Pick (spots, nil, 0, function () return true end, 0),            spots [1], "all taken: doubled up")
	T.eq (Snipe.Pick (spots, spots [1], 1, free, 0),                             spots [2], "near its last")
	T.eq (Snipe.Pick ({ spots [1], spots [3] }, spots [1], 1, free, 0),          nil,       "nothing near")
	T.eq (Snipe.Pick ({ spots [1], spots [3] }, spots [1], 2, free, 0.9),        spots [3], "anywhere")
	T.eq (Snipe.Pick ({}, nil, 0, free, 0),                                      nil,       "none")
end)

T.test ("the tuning is defined", function ()
	for _, name in ipairs ({ "PATIENCE", "ROAM_PATIENCE", "HOME_REACH", "NEAR_SPOT", "FLEE_RANGE", "FLEE_CLEAR",
		"CLAIM_TERM" }) do
			T.defined (Snipe [name], name)
		end
end)

T.finish ()
