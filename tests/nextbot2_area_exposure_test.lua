-- nextbot2.body.area_exposure: the areas a bot is exposed to and has not yet looked at, as L4D2's
-- survivors keep them (SurvivorBot::OnNavAreaChanged, LookAround): entering an area adds what is
-- completely visible from it, newest last; idle looking aims at the newest and clears an area
-- once it is near, or in view with the head steady long enough for its size; every PRUNE
-- seconds the areas no longer potentially visible are dropped. The exposed area left is what
-- pace reads.
local T = dofile ("tests/harness.lua")
local Exposure = nextbot2.body.area_exposure

local EYE_HEIGHT = 54

local function Area (id, x, y, size)
	return { id = id, center = { x = x, y = y, z = 0 }, size = size or 2500 }
end

local function At (x, y) return { x = x, y = y, z = EYE_HEIGHT } end
local AHEAD = { x = 1, y = 0, z = 0 }

T.test ("the tuning is defined", function ()
	for _, name in ipairs ({ "NEAR_RANGE", "VIEW_CONE", "PRUNE_INTERVAL", "CLEAR_RATE", "CLEAR_MAX" }) do T.defined (Exposure [name], name) end
	T.eq (Exposure.NEAR_RANGE, 100, "an area within 100 of the eyes is seen without looking")
	T.eq (Exposure.VIEW_CONE,  0.8, "in view: the dot from the view direction above 0.8")
end)

T.test ("entering an area adds what is visible from it, newest last, each area once", function ()
	local exposure = Exposure.New (EYE_HEIGHT)
	T.eq (exposure:Size (), 0)
	exposure:EnterArea ({ Area (1, 500, 0), Area (2, 500, 500) })
	exposure:EnterArea ({ Area (2, 500, 500), Area (3, 0, 500) })
	T.eq (exposure:Size (), 3, "area 2 is kept once")
	T.eq (exposure:NewestArea ().id, 3)
	T.eq (exposure:ExposedArea (), 7500, "the areas' sizes summed")
end)

T.test ("looking aims at the newest area, at eye height over its centre", function ()
	local exposure = Exposure.New (EYE_HEIGHT)
	exposure:EnterArea ({ Area (1, 500, 0), Area (2, 0, 500) })
	local spot = exposure:LookAround (0, At (0, 0), AHEAD, 0)
	T.eq (spot.x, 0) T.eq (spot.y, 500) T.eq (spot.z, EYE_HEIGHT)
	T.eq (exposure:LookAround (0, At (0, 0), AHEAD, 0).id, nil, "a spot, not the area")
end)

T.test ("with nothing exposed there is nowhere to look", function ()
	local exposure = Exposure.New (EYE_HEIGHT)
	T.eq (exposure:LookAround (0, At (0, 0), AHEAD, 10), nil)
end)

T.test ("an area within NEAR of the eyes is cleared by the look", function ()
	local exposure = Exposure.New (EYE_HEIGHT)
	exposure:EnterArea ({ Area (1, 50, 0), Area (2, 0, 800) })
	exposure:LookAround (0, At (0, 0), { x = 0, y = -1, z = 0 }, 0)
	T.eq (exposure:Size (), 1)
	T.eq (exposure:NewestArea ().id, 2, "the far one stays")
end)

T.test ("an area in view is cleared once the head has been steady long enough for its size", function ()
	local size = 40000 -- 200 x 200: 0.005 * 200 = 1 s, held to CLEAR_MAX
	local exposure = Exposure.New (EYE_HEIGHT)
	exposure:EnterArea ({ Area (1, 800, 0, size) })
	exposure:LookAround (0, At (0, 0), AHEAD, 0.5)
	T.eq (exposure:Size (), 1, "not steady long enough")
	exposure:LookAround (1, At (0, 0), AHEAD, 1.01)
	T.eq (exposure:Size (), 0, "cleared")
end)

T.test ("a small area clears sooner; none takes longer than CLEAR_MAX", function ()
	T.near (Exposure.ClearTime (2500), 0.25, 1e-9, "50 x 50")
	T.eq (Exposure.ClearTime (1e9), Exposure.CLEAR_MAX)
	T.eq (Exposure.ClearTime (0),   0)
end)

T.test ("an area out of the view cone is not cleared however steady the head", function ()
	local exposure = Exposure.New (EYE_HEIGHT)
	exposure:EnterArea ({ Area (1, 0, 800) })
	exposure:LookAround (0, At (0, 0), AHEAD, 10)
	T.eq (exposure:Size (), 1)
	exposure:LookAround (1, At (0, 0), { x = 0, y = 1, z = 0 }, 10)
	T.eq (exposure:Size (), 0, "turned to it, cleared")
end)

T.test ("every PRUNE seconds the areas no longer potentially visible are dropped", function ()
	local exposure = Exposure.New (EYE_HEIGHT)
	exposure:EnterArea ({ Area (1, 500, 0), Area (2, 0, 500), Area (3, -500, 0) })
	local visible = function (id) return id ~= 2 end
	exposure:PruneHidden (0, visible)
	T.eq (exposure:Size (), 2, "pruned at once the first time")
	exposure:EnterArea ({ Area (2, 0, 500) })
	exposure:PruneHidden (Exposure.PRUNE_INTERVAL / 2, visible)
	T.eq (exposure:Size (), 3, "too soon to prune again")
	exposure:PruneHidden (Exposure.PRUNE_INTERVAL, visible)
	T.eq (exposure:Size (), 2)
	T.eq (exposure:NewestArea ().id, 3, "the order of the rest is kept")
end)

T.test ("clearing forgets everything", function ()
	local exposure = Exposure.New (EYE_HEIGHT)
	exposure:EnterArea ({ Area (1, 500, 0) })
	exposure:ClearAll ()
	T.eq (exposure:Size (),        0)
	T.eq (exposure:ExposedArea (), 0)
end)

T.finish ()
