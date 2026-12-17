-- nextbot2.world.travel: the spatial queries a behaviour asks of a body without moving it or
-- laying a path (CanReach, GetTravelDistance, GetReachableAreas, GetNearestReachableArea),
-- answered by the binary's walk over the mesh (nextbot2.engine.Travel), priced by the body's own
-- spec. Over fakes of its ports.
local T = dofile ("tests/harness.lua")
local Travel = nextbot2.world.travel

-- A mesh of areas by id, each at a point; the engine's walk answered from costs given.
local function Ports (costs)
	local areas = {}
	for id = 1, 5 do areas [id] = { id = id, at = { x = id * 100, y = 0, z = 0 } } end
	local ports = { asked = {}, costs = costs or { [1] = 0, [2] = 100, [3] = 250 } }
	function ports.Travel (start, bot, query, spec)
		ports.asked [#ports.asked + 1] = { start = start, bot = bot, query = query, spec = spec }
		if query.goal then return ports.costs [query.goal.id] end
		if query.near then
			if ports.nearest then return ports.nearest [1], ports.nearest [2], ports.nearest [3] end
			return nil
		end
		local within = {}
		for id, cost in pairs (ports.costs) do
			if not query.range or cost <= query.range then within [id] = cost end
		end
		return within
	end
	function ports.AreaNear (p)
		local id = math.floor (p.x / 100 + 0.5)
		return areas [id]
	end
	function ports.AreaById (id) return areas [id] end
	return ports
end

local BOT = { pos = { x = 100, y = 0, z = 0 } }
function BOT:GetPos () return self.pos end
local SPEC = { jumpHeight = 58 }

T.test ("the travel distance is the walk's cost from where the bot stands to the goal's area", function ()
	local ports = Ports ()
	local queries = Travel.New (ports)
	T.eq (queries:Distance (BOT, SPEC, { x = 300, y = 0, z = 0 }), 250, "its cost")
	local asked = ports.asked [1]
	T.eq (asked.start.id,      1,    "from the bot's area")
	T.eq (asked.bot,           BOT,  "for the bot")
	T.eq (asked.spec,          SPEC, "priced by its spec")
	T.eq (asked.query.goal.id, 3,    "to the goal's area")
end)

T.test ("an entity's goal is where it stands", function ()
	local ports = Ports ()
	local target = { GetPos = function () return { x = 200, y = 0, z = 0 } end }
	T.eq (Travel.New (ports):Distance (BOT, SPEC, target), 100, "its area's cost")
end)

T.test ("no area under the goal, or none reached: no distance and not reachable", function ()
	local ports = Ports ()
	local queries = Travel.New (ports)
	T.eq (queries:Distance (BOT, SPEC, { x = 5000, y = 0, z = 0 }), nil,   "off the mesh")
	T.eq (#ports.asked,                                             0,     "nothing walked")
	T.eq (queries:Distance (BOT, SPEC, { x = 400, y = 0, z = 0 }),  nil,   "not reached")
	T.eq (queries:CanReach (BOT, SPEC, { x = 400, y = 0, z = 0 }),  false, "unreachable")
	T.eq (queries:CanReach (BOT, SPEC, { x = 200, y = 0, z = 0 }),  true,  "reachable")
end)

T.test ("the bot off the mesh reaches nothing", function ()
	local ports = Ports ()
	local lost = { GetPos = function () return { x = 9000, y = 0, z = 0 } end }
	local queries = Travel.New (ports)
	T.eq (queries:Distance (lost, SPEC, { x = 200, y = 0, z = 0 }), nil, "no distance")
	T.eq (next (queries:Areas (lost, SPEC, 500)),                   nil, "no areas")
end)

T.test ("the areas within a range are the walk's, by id with their cost", function ()
	local ports = Ports ()
	local within = Travel.New (ports):Areas (BOT, SPEC, 150)
	T.eq (within [1],                  0,   "its own")
	T.eq (within [2],                  100, "the next")
	T.eq (within [3],                  nil, "past the range")
	T.eq (ports.asked [1].query.range, 150, "the walk cut at it")
end)

T.test ("the nearest reachable area to a goal: the area, its cost, how far it is", function ()
	local ports = Ports ()
	ports.nearest = { 2, 100, 40 }
	local area, cost, away = Travel.New (ports):Nearest (BOT, SPEC, { x = 900, y = 0, z = 0 }, 600)
	T.eq (area.id,                      2,   "the area")
	T.eq (cost,                         100, "its cost")
	T.eq (away,                         40,  "how far")
	T.eq (ports.asked [1].query.near.x, 900, "near the goal itself, on the mesh or not")
	T.eq (ports.asked [1].query.range,  600, "within the range")
	ports.nearest = nil
	T.eq (Travel.New (ports):Nearest (BOT, SPEC, { x = 900, y = 0, z = 0 }), nil, "none")
end)

T.test ("without the binary's walk, a query is refused saying why", function ()
	local ports = Ports ()
	ports.Travel = nil
	ports.Refused = "no walk over the mesh: not bound"
	local ok, why = pcall (Travel.New (ports).Distance, Travel.New (ports), BOT, SPEC, { x = 200, y = 0, z = 0 })
	T.eq (ok,                                                false, "refused")
	T.eq (tostring (why):find ("not bound", 1, true) ~= nil, true,  "saying why")
end)

T.finish ()
