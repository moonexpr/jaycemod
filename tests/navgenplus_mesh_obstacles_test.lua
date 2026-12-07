-- The physics props over the mesh, judged on GMod (navgenplus.mesh.obstacles), loaded as the server
-- loads it against fakes of navmesh, ents, hook, timer and the convars: which props count, when
-- one is kept (settled) and let go (woken, removed, no longer counting), each area whose props
-- changed judged again and told only when its judgement changed, the links' repairs judging the
-- judged areas again, and NavGen+'s own Obstructed for a host without one, its blocks owned.
-- docs/navgenplus-obstacles-plan.md §3, step 5.
local T = dofile ("tests/harness.lua")

local Vec = {}
Vec.__index = Vec
local function V (x, y, z) return setmetatable ({ x = x, y = y, z = z or 0 }, Vec) end
Vec.__add = function (a, b) return V (a.x + b.x, a.y + b.y, a.z + b.z) end
Vec.__sub = function (a, b) return V (a.x - b.x, a.y - b.y, a.z - b.z) end

local GO_NORTH, GO_EAST, GO_SOUTH, GO_WEST, GO_LADDER_UP, GO_LADDER_DOWN = 0, 1, 2, 3, 4, 5
local LADDER_UP, LADDER_DOWN = 0, 1
local NAV_MESH_NAV_BLOCKER = 0x80000000

-- A nav area from (x0, y0) to (x1, y1) at height z.
local function Area (id, x0, y0, x1, y1, z)
	z = z or 0
	local a = { id = id, sides = {}, incoming = {}, ladders = {}, attributes = 0, blocked = false, marks = 0 }
	function a:GetID () return self.id end
	function a:GetExtentInfo () return { lo = V (x0, y0, z), hi = V (x1, y1, z) } end
	function a:GetCorner () return V (0, 0, z) end
	function a:GetAdjacentAreasAtSide (how) return self.sides [how] or {} end
	function a:GetIncomingConnectionsAtSide (how) return self.incoming [how] or {} end
	function a:GetLaddersAtSide (side) return self.ladders [side] or {} end
	function a:GetAttributes () return self.attributes end
	function a:IsBlocked () return self.blocked end
	function a:MarkAsBlocked ()
		self.blocked = true
		self.marks = self.marks + 1
	end
	function a:MarkAsUnblocked () self.blocked = false end
	return a
end

local function Link (a, how, b)
	a.sides [how] = a.sides [how] or {}
	table.insert (a.sides [how], b)
end

-- A ladder from foot (its bottom at bottom) up to head (its top at top), listed only by the areas
-- named in listedBy (GMod's need not be listed by the area at its head).
local function Ladder (id, foot, bottom, head, top, listedBy)
	local l = { id = id }
	function l:GetID () return self.id end
	function l:GetBottomArea () return foot end
	function l:GetBottom () return bottom end
	function l:GetTop () return top end
	function l:GetTopForwardArea () return head end
	function l:GetTopLeftArea () return nil end
	function l:GetTopRightArea () return nil end
	function l:GetTopBehindArea () return nil end
	for _, area in ipairs (listedBy) do
		local side = area == foot and LADDER_UP or LADDER_DOWN
		area.ladders [side] = area.ladders [side] or {}
		table.insert (area.ladders [side], l)
	end
	return l
end

-- A corridor 400 long and 80 wide (7), between 1 at its west end and 2 at its east, linked both
-- ways.
local function Corridor ()
	local west, corridor, east = Area (1, -100, 0, 0, 80), Area (7, 0, 0, 400, 80), Area (2, 400, 0, 500, 80)
	Link (corridor, GO_WEST, west)
	Link (west,     GO_EAST, corridor)
	Link (corridor, GO_EAST, east)
	Link (east,     GO_WEST, corridor)
	return { west, corridor, east }
end

-- A box convex about its own origin, as GetMeshConvexes gives one: 12 triangles of { pos }s.
local function Convex (hx, hy, hz)
	local p =
	{
		{ -hx, -hy, -hz }, { hx, -hy, -hz }, { hx, hy, -hz }, { -hx, hy, -hz },
		{ -hx, -hy, hz }, { hx, -hy, hz }, { hx, hy, hz }, { -hx, hy, hz }
	}
	local faces =
	{
		{ 1, 3, 2 }, { 1, 4, 3 }, { 5, 6, 7 }, { 5, 7, 8 }, { 1, 2, 6 }, { 1, 6, 5 },
		{ 2, 3, 7 }, { 2, 7, 6 }, { 3, 4, 8 }, { 3, 8, 7 }, { 4, 1, 5 }, { 4, 5, 8 }
	}
	local soup = {}
	for _, face in ipairs (faces) do
		for _, i in ipairs (face) do soup [#soup + 1] = { pos = V (p [i] [1], p [i] [2], p [i] [3]) } end
	end
	return soup
end

-- A physics prop, a box from (x0, y0, z0) to (x1, y1, z1), settled unless told otherwise; o.sphere:
-- its physics object no mesh (PhysicsInitSphere), o.origin: its model's origin that far off its box's
-- centre.
local function Prop (index, x0, y0, z0, x1, y1, z1, o)
	o = o or {}
	local hx, hy, hz = (x1 - x0) / 2, (y1 - y0) / 2, (z1 - z0) / 2
	local e =
	{
		index = index, class = o.class or "prop_physics", held = o.held or false,
		centre = V (x0 + hx, y0 + hy, z0 + hz), size = { hx, hy, hz }
	}
	local phys = { mass = o.mass or 50, asleep = o.asleep ~= false, motion = o.motion ~= false }
	function phys:GetMass () return self.mass end
	function phys:IsAsleep () return self.asleep end
	function phys:IsMotionEnabled () return self.motion end
	function phys:GetMeshConvexes ()
		if o.sphere then return nil end
		return { Convex (hx, hy, hz) }
	end
	e.phys = phys
	function e:EntIndex () return self.index end
	function e:GetMoveType () return 6 end
	function e:GetPhysicsObject () return self.phys end
	function e:GetClass () return self.class end
	function e:GetModel () return string.format ("box_%g_%g_%g", hx, hy, hz) end
	function e:IsPlayerHolding () return self.held end
	function e:GetPos () return self.centre + (o.origin or V (0, 0, 0)) end
	function e:WorldSpaceCenter () return self.centre end
	function e:WorldSpaceAABB ()
		local c = self.centre
		return V (c.x - hx, c.y - hy, c.z - hz), V (c.x + hx, c.y + hy, c.z + hz)
	end
	function e:GetWorldTransformMatrix ()
		local c = self.centre
		local rows = { { 1, 0, 0, c.x }, { 0, 1, 0, c.y }, { 0, 0, 1, c.z }, { 0, 0, 0, 1 } }
		return { ToTable = function () return rows end }
	end
	return e
end

-- A func_nav_blocker over a box.
local function Blocker (mins, maxs)
	return
	{
		class = "func_nav_blocker",
		WorldSpaceAABB = function () return mins, maxs end,
		GetMoveType = function () return 7 end
	}
end

local function load (t)
	local s = { hooks = {}, timers = {}, told = {}, ran = {} }
	s.entities, s.areas = t.entities or {}, t.areas or Corridor ()
	s.convars = { obstacles = "1", obstacle_mass = "20", obstacle_poll = "1", obstacle_step = "8" }
	s.host =
	{
		PlayerAllowed = function () return true end,
		BeginRun = function () return true end,
		FinishRun = function () end,
		RunProgress = function () end,
		MapFile = function () return { ENTITIES = {}, BRUSHES = {} } end,
		TraceMasks = function () return { solid = 1, brushes = 2 } end,
		WalkerHull = function () return { hullMin = V (-16, -16, 0), hullMax = V (16, 16, 72), jump = 56 } end,
		IsFloor = function () return false end,
		AreaObstructed = function (id, judgement) s.told [#s.told + 1] = { id = id, judgement = judgement } end
	}
	if t.host then t.host (s.host) end
	local function Value (name, default) return s.convars [string.sub (name, 8)] or default end
	local env = setmetatable (
		{
			Vector = V,
			IsValid = function (x) return x ~= nil end,
			CurTime = function () return 0 end,
			MOVETYPE_VPHYSICS = 6, FCVAR_ARCHIVE = 128, MASK_NPCSOLID_BRUSHONLY = 4, NAV_MESH_STAIRS = 4096,
			bit = { band = function (a, b) return (math.floor (a / b) % 2) * b end },
			file =
			{
				Read = function () end,
				Write = function () end,
				Time = function () return 5 end,
				CreateDir = function () end
			},
			GetConVar = function () return { GetFloat = function () return 800 end } end,
			CreateConVar = function (name, default)
				return
				{
					GetFloat = function () return tonumber (Value (name, default)) end,
					GetInt = function () return tonumber (Value (name, default)) end,
					GetBool = function () return Value (name, default) ~= "0" end,
					GetName = function () return name end
				}
			end,
			concommand = { Add = function () end },
			net = { Receive = function () end },
			print = function () end,
			util = { AddNetworkString = function () end },
			game = { GetMap = function () return "dev_obstacles" end },
			ents =
			{
				GetAll = function () return s.entities end,
				FindByClass = function (class)
					local found = {}
					for _, e in ipairs (s.entities) do if e.class == class then found [#found + 1] = e end end
					return found
				end
			},
			hook =
			{
				Add = function (event, name, fn)
					s.hooks [event] = s.hooks [event] or {}
					s.hooks [event] [name] = fn
				end,
				Run = function (event, ...) s.ran [#s.ran + 1] = { event = event, args = { ... } } end
			},
			timer =
			{
				Create = function (name, _, _, fn) s.timers [name] = fn end,
				Remove = function (name) s.timers [name] = nil end,
				Simple = function () end
			},
			navmesh =
			{
				IsLoaded = function () return true end,
				GetNavAreaCount = function () return #s.areas end,
				GetAllNavAreas = function () return s.areas end,
				GetNavAreaByID = function (id)
					for _, area in ipairs (s.areas) do if area:GetID () == id then return area end end
				end,
				FindInBox = function (mins, maxs)
					local found = {}
					for _, area in ipairs (s.areas) do
						local e = area:GetExtentInfo ()
						if e.lo.x <= maxs.x and e.hi.x >= mins.x and e.lo.y <= maxs.y and e.hi.y >= mins.y
							and e.lo.z <= maxs.z and e.hi.z >= mins.z then
							found [#found + 1] = area
						end
					end
					return found
				end
			}
		}, { __index = _G })
	T.LoadServerInit (T.NAVGENPLUS_INIT, env)
	navgenplus.host.InstallHost (s.host)
	s.Obstacles = navgenplus.mesh.obstacles
	function s.Poll () s.timers [s.Obstacles.POLL_TIMER] () end
	function s.Remove (e)
		for i, held in ipairs (s.entities) do if held == e then table.remove (s.entities, i) end end
		for _, fn in pairs (s.hooks.EntityRemoved) do fn (e) end
	end
	function s.Linked () for _, fn in pairs (s.hooks.NavGenPlusLinked) do fn () end end
	-- what was told since the last call, as "id:components" a line
	function s.Told ()
		local out = {}
		for _, told in ipairs (s.told) do
			out [#out + 1] = told.id .. ":" .. (told.judgement and told.judgement.components or "nil")
		end
		s.told = {}
		return table.concat (out, " ")
	end
	return s
end

-- A crate across the corridor's middle: its two ends apart.
local function Across (index, o) return Prop (index, 180, -10, 0, 220, 90, 40, o) end

T.test ("a prop settling across an area tells the host once, and the hook with it", function ()
	local s = load ({ entities = { Across (40) } })
	s.Poll ()
	T.eq (s.Told (),                     "7:2")
	T.eq (#s.ran,                        1)
	T.eq (s.ran [1].event,               "NavGenPlusObstructed")
	T.eq (s.ran [1].args [1],            7)
	T.eq (s.ran [1].args [2].components, 2)
	s.Poll ()
	T.eq (s.Told (), "", "the same prop where it was: nothing")
	T.eq (#s.ran, 1)
end)

-- A ball on the map (a prop made spherical) has no mesh: it is no obstacle, and the poll goes on.
T.test ("a prop whose physics is no mesh never counts, and the props after it are judged", function ()
	local s = load ({ entities = { Across (30, { sphere = true }), Across (40) } })
	s.Poll ()
	T.eq (s.Told (),                          "7:2")
	T.eq (s.Obstacles.JudgementOf (7) ~= nil, true)
end)

T.test ("a prop's floor is read under its box's centre, not its model's origin", function ()
	local prop = Across (40, { origin = V (30, 0, 0) })
	local s = load ({ entities = { prop } })
	local at = s.Obstacles.PropShape (prop, prop.phys).at
	T.eq (at.x, 200)
	T.eq (at.y, 40)
end)

T.test ("a prop settling again a little further on is judged again, and tells nothing alike", function ()
	local prop = Across (40)
	local s = load ({ entities = { prop } })
	s.Poll ()
	s.Told ()
	prop.centre = prop.centre + V (2, 0, 0)
	s.Poll ()
	T.eq (s.Told (), "", "severed still: the same judgement")
	T.eq (s.Obstacles.JudgementOf (7).components, 2)
end)

T.test ("a prop waking is let go: its area told cleared", function ()
	local prop = Across (40)
	local s = load ({ entities = { prop } })
	s.Poll ()
	s.Told ()
	prop.phys.asleep = false
	s.Poll ()
	T.eq (s.Told (),                   "7:nil")
	T.eq (#s.Obstacles.JudgedAreas (), 0)
	prop.phys.motion = false
	s.Poll ()
	T.eq (s.Told (), "7:2", "frozen (its motion off) is settled, awake or not")
end)

T.test ("a prop removed is let go at once, not at the next look", function ()
	local prop = Across (40)
	local s = load ({ entities = { prop } })
	s.Poll ()
	s.Told ()
	s.Remove (prop)
	T.eq (s.Told (), "7:nil")
end)

T.test ("two props over one area, one removed: judged again on the other", function ()
	-- side by side, 20 between them: together they close the corridor, either alone leaves it open
	local a, b = Prop (40, 180, -10, 0, 220, 30, 40), Prop (41, 180, 50, 0, 220, 90, 40)
	local s = load ({ entities = { a, b } })
	s.Poll ()
	T.eq (s.Told (), "7:2")
	s.Remove (a)
	T.eq (s.Told (), "7:1")
	T.eq (#s.Obstacles.JudgedAreas (), 1, "still judged, on the other")
end)

T.test ("a prop under mp_nav_obstacle_mass, or held, is never judged", function ()
	local light, held = Across (40, { mass = 5 }), Across (41, { held = true })
	local s = load ({ entities = { light, held } })
	s.Poll ()
	T.eq (s.Told (), "")
	held.held = false
	s.Poll ()
	T.eq (s.Told (), "7:2", "let go by the player, it counts")
	held.held = true
	s.Poll ()
	T.eq (s.Told (), "7:nil", "picked up again, it is let go")
end)

T.test ("the host's Obstacle decides which props count, told whether NavGen+'s class rule would", function ()
	local asked = {}
	local cart, crate = Across (40, { class = "item_teamflag" }), Across (41, { class = "prop_physics_multiplayer" })
	local s = load (
		{
			entities = { cart, crate },
			host = function (host)
				host.IsObstacle = function (ent, byClass)
					asked [ent:EntIndex ()] = byClass
					return ent == cart
				end
			end
		}
	)
	s.Poll ()
	T.eq (asked [40], false)
	T.eq (asked [41], true)
	T.eq (s.Told (), "7:2", "the cart counts, the crate the host refused does not")
	T.eq (#s.Obstacles.JudgedAreas (), 1)
end)

T.test ("without a host's Obstacle, only prop_physics* count", function ()
	local s = load ({ entities = { Across (40, { class = "item_teamflag" }) } })
	s.Poll ()
	T.eq (s.Told (), "")
end)

T.test ("a repair linking a judged area judges it again: its new link named", function ()
	local areas = Corridor ()
	local s = load ({ areas = areas, entities = { Across (40) } })
	s.Poll ()
	s.Told ()
	local north = Area (9, 300, -100, 400, 0)
	table.insert (s.areas, north)
	Link (areas [2], GO_NORTH, north)
	s.Linked ()
	T.eq (s.Told (), "7:2")
	local judgement = s.Obstacles.JudgementOf (7)
	T.eq (table.concat (judgement.links [navgenplus.obstruction.Link (9, GO_NORTH)], ","), "2", "its east half's")
end)

T.test ("a link one way into a judged area is named by the way back", function ()
	local areas = Corridor ()
	local drop = Area (11, 0, 80, 100, 180, 30)
	table.insert (areas, drop)
	-- 11 drops into the corridor across its south side; the corridor has no way back
	Link (drop, GO_NORTH, areas [2])
	areas [2].incoming [GO_SOUTH] = { drop }
	local s = load ({ areas = areas, entities = { Across (40) } })
	s.Poll ()
	local judgement = s.Obstacles.JudgementOf (7)
	T.eq (table.concat (judgement.links [navgenplus.obstruction.Link (11, GO_SOUTH)], ","), "1")
end)

-- gm_construct's one ladder: its foot lists it, the area at its head does not, and the engine
-- climbs it into the head all the same; the way in is named by the way back, down to the foot.
T.test ("a ladder up into a judged area is named, though only its foot lists it", function ()
	local areas = Corridor ()
	local foot = Area (12, 250, -200, 350, -100, -150)
	table.insert (areas, foot)
	Ladder (1, foot, V (300, -100, -150), areas [2], V (300, 40, 0), { foot })
	local s = load ({ areas = areas, entities = { Across (40) } })
	s.Poll ()
	local judgement = s.Obstacles.JudgementOf (7)
	local link = navgenplus.obstruction.Link (12, GO_LADDER_DOWN)
	T.eq (table.concat (judgement.links [link] or { "unnamed" }, ","), "2", "east of the crate")
end)

T.test ("a ladder down from a judged area is named, though only its head lists it", function ()
	local areas = Corridor ()
	local foot = Area (12, 250, -200, 350, -100, -150)
	table.insert (areas, foot)
	Ladder (1, foot, V (300, -100, -150), areas [2], V (60, 40, 0), { areas [2] })
	local s = load ({ areas = areas, entities = { Across (40) } })
	s.Poll ()
	local judgement = s.Obstacles.JudgementOf (7)
	local link = navgenplus.obstruction.Link (12, GO_LADDER_DOWN)
	T.eq (table.concat (judgement.links [link] or { "unnamed" }, ","), "1", "west of the crate")
end)

-- The ladders are indexed once, not each judgement (a walk of every area): a ladder built later
-- reaches the index by the links' hook, which NavGen+ runs for a ladder as for any repair.
T.test ("a ladder built after a judgement is named once the links' hook runs", function ()
	local areas = Corridor ()
	local foot = Area (12, 250, -200, 350, -100, -150)
	table.insert (areas, foot)
	local s = load ({ areas = areas, entities = { Across (40) } })
	s.Poll ()
	local link = navgenplus.obstruction.Link (12, GO_LADDER_DOWN)
	T.eq (s.Obstacles.JudgementOf (7).links [link], nil, "no ladder yet")
	Ladder (1, foot, V (300, -100, -150), areas [2], V (300, 40, 0), { foot })
	s.Linked ()
	T.eq (table.concat (s.Obstacles.JudgementOf (7).links [link] or { "unnamed" }, ","), "2")
end)

T.test ("mp_nav_obstacles off lets every prop go, each area told cleared", function ()
	local s = load ({ entities = { Across (40) } })
	s.Poll ()
	s.Told ()
	s.convars.obstacles = "0"
	s.Poll ()
	T.eq (s.Told (), "7:nil")
	s.Poll ()
	T.eq (s.Told (), "")
end)

-- NavGen+'s own Obstructed, for a host without one.

local function Bare (host) host.AreaObstructed = nil end

-- A crate over the whole corridor.
local function Over (index) return Prop (index, -20, -20, 0, 420, 100, 40) end

T.test ("without a host's Obstructed, a wholly covered area is blocked, and unblocked as it clears", function ()
	local prop = Over (40)
	local s = load ({ host = Bare, entities = { prop } })
	s.Poll ()
	T.eq (s.areas [2].blocked, true)
	T.eq (s.areas [1].blocked, false, "its neighbour, its one link covered, has floor still")
	s.Remove (prop)
	T.eq (s.areas [2].blocked, false)
end)

T.test ("an area severed, not wholly covered, is not blocked: its ends still lead somewhere", function ()
	local s = load ({ host = Bare, entities = { Across (40) } })
	s.Poll ()
	T.eq (s.areas [2].blocked, false)
end)

T.test ("an area blocked before is not NavGen+'s: left blocked when its prop goes", function ()
	local prop = Over (40)
	local areas = Corridor ()
	areas [2].blocked = true
	local s = load ({ host = Bare, areas = areas, entities = { prop } })
	s.Poll ()
	T.eq (areas [2].marks, 0)
	s.Remove (prop)
	T.eq (areas [2].blocked, true)
end)

T.test ("an area a func_nav_blocker marks, or whose box one overlaps, is never blocked", function ()
	local areas = Corridor ()
	areas [2].attributes = NAV_MESH_NAV_BLOCKER
	local s = load ({ host = Bare, areas = areas, entities = { Over (40) } })
	s.Poll ()
	T.eq (areas [2].marks, 0, "its flag set")
	local overlapped = load (
		{
			host = Bare,
			entities = { Over (40), Blocker (V (100, 10, -10), V (150, 60, 100)) }
		}
	)
	overlapped.Poll ()
	T.eq (overlapped.areas [2].marks, 0, "under one's box")
end)

T.finish ()
