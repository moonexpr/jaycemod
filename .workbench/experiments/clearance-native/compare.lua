-- Measures bodies' clearance over the whole nav mesh twice, by NavGen+'s Lua (navgenplus.clearance, as it was
-- before the binary's took its place) and by engine.HullClearance, and says where the two differ.
local Engine, LuaClearance = nextbot2.engine, navgenplus.clearance
local clock = SysTime

ClearanceCompare = {}

local function Agent (body)
	local agent =
	{
		GetHull = function () return Vector (-body.half, -body.half, 0), Vector (body.half, body.half, body.height) end
	}
	agent.CrouchHeight = body.crouch
	return agent
end

local function MeasureInLua (body, areas, mask)
	LuaClearance.Clear ()
	local clearance = LuaClearance.New (Agent (body), mask, util.TraceHull, Vector, body.climb)
	local began = clock ()
	clearance:WarmUp (areas, clock, 600)
	return clearance, clock () - began
end

local function MeasureNatively (body, areas, mask)
	local mins, maxs = Agent (body).GetHull ()
	local clearance = Engine.HullClearance (mins, maxs, mask, body.crouch, body.climb)
	local began = clock ()
	Engine.ReadNavAreas (areas)
	local read = clock () - began
	Engine.ForgetClearances ()
	began = clock ()
	Engine.MeasureClearances (600)
	return clearance, clock () - began, read
end

-- body: { name, half, height, crouch?, climb? }
function ClearanceCompare.Run (body)
	local areas, mask = navmesh.GetAllNavAreas (), WS.ClipMasks ().brushes
	local old, luaSeconds = MeasureInLua (body, areas, mask)
	local new, nativeSeconds, readSeconds = MeasureNatively (body, areas, mask)
	local told =
	{
		body = body.name, areas = #areas, links = 0, blockedAreas = 0, blockedLinks = 0, unmeasured = 0,
		luaMs = luaSeconds * 1000, nativeMs = nativeSeconds * 1000, readMs = readSeconds * 1000,
		warm = new:IsWarm (), differences = {}
	}
	local function Hold (was, fits, measured, from, to)
		if not measured then told.unmeasured = told.unmeasured + 1 end
		if was == fits and measured then return end
		local center = (to or from):GetCenter ()
		told.differences [#told.differences + 1] =
		{
			from = from:GetID (), to = to and to:GetID (), lua = was, native = fits, measured = measured,
			at = { math.Round (center.x), math.Round (center.y), math.Round (center.z) }
		}
	end
	for _, area in ipairs (areas) do
		local was = old:Area (area)
		if not was then told.blockedAreas = told.blockedAreas + 1 end
		local fits, measured = new:Area (area)
		Hold (was, fits, measured, area)
		for _, other in ipairs (area:GetAdjacentAreas ()) do
			was = old:Link (area, other)
			told.links = told.links + 1
			if not was then told.blockedLinks = told.blockedLinks + 1 end
			fits, measured = new:Link (area, other)
			Hold (was, fits, measured, area, other)
		end
	end
	LuaClearance.Clear ()
	told.differing = #told.differences
	for i = 21, #told.differences do told.differences [i] = nil end
	return util.TableToJSON (told)
end
