-- NavGen+'s pipeline on GMod's navmesh (navgenplus.mesh and its parts), loaded as the server
-- loads it, against a fake host and fakes of navmesh, ents, hook, timer, util and the convars. GMod spawns func_simpleladder but its generator builds
-- no nav ladder of it: NavGen+ builds each the mesh lacks once the mesh has loaded, and each
-- after a generation, up the face its Open names (else the side away from its wall).
local T = dofile ("tests/harness.lua")

local Vec = {}
Vec.__index = Vec
local function V (x, y, z) return setmetatable ({ x = x, y = y, z = z }, Vec) end
function Vec:DistToSqr (o)
	local x, y, z = self.x - o.x, self.y - o.y, self.z - o.z
	return x * x + y * y + z * z
end
Vec.__add = function (a, b) return V (a.x + b.x, a.y + b.y, a.z + b.z) end
Vec.__sub = function (a, b) return V (a.x - b.x, a.y - b.y, a.z - b.z) end
Vec.__div = function (a, n) return V (a.x / n, a.y / n, a.z / n) end

-- A nav area standing at (x, y, z), 50 square, holding ladders.
local function Area (id, x, y, z, ladders)
	local a = { id = id, center = V (x, y, z), ladders = ladders or {}, links = {} }
	function a:GetID () return self.id end
	function a:GetCenter () return self.center end
	function a:GetExtentInfo () return { lo = V (x - 25, y - 25, z), hi = V (x + 25, y + 25, z) } end
	function a:GetZ () return z end
	function a:GetClosestPointOnArea (p) return V (p.x, p.y, z) end
	function a:GetLadders () return self.ladders end
	function a:GetHidingSpots () return {} end
	function a:IsConnected () return false end
	function a:ConnectTo (other) self.links [other] = true end
	return a
end

-- A func_simpleladder over (mins, maxs), its map id.
local function SimpleLadder (mins, maxs, id)
	local e = { class = "func_simpleladder" }
	function e:GetClass () return self.class end
	function e:WorldSpaceAABB () return mins, maxs end
	function e:MapCreationID () return id end
	return e
end

-- GMod's NULL CNavArea: what a reference to an area becomes once its removal lands (a tick
-- after Remove, navgenplus.mesh.ramps): not IsValid, and any method on it raises.
local NULL_AREA = { __index = function (_, name) return function () error ("Tried to use a NULL CNavArea! (" .. name .. ")", 2) end end }
local function Null (area)
	for key in pairs (area) do area [key] = nil end
	return setmetatable (area, NULL_AREA)
end

local FOOT, TOP = Area (1, 1700, 3150, 8), Area (2, 1700, 3215, 256)
-- thin across y, climbed from -y: its face at y 3180
local MINS, MAXS = V (1680, 3180, 8), V (1720, 3186, 256)

local function load (t)
	local s = { hooks = {}, timers = {}, ladders = {}, saved = 0, seeds = {}, told = {}, begun = {}, finished = {} }
	s.areas = t.areas or { FOOT, TOP }
	s.loaded = t.loaded ~= false
	s.marker = not t.unsmoothed and "5" or nil
	s.host =
	{
		Allowed = function () return true end,
		Begin = function (ply, idle)
			s.begun [#s.begun + 1] = idle
			if t.refuse then return false, t.refuse end
			return true, idle
		end,
		Finish = function (resume) s.finished [#s.finished + 1] = resume end,
		Progress = function () end,
		MapFile = function () return { ENTITIES = t.mapEntities or {}, BRUSHES = {} } end,
		Masks = function () return { solid = 1, brushes = 2 } end,
		Body = function () return { hullMin = V (-24, -24, 0), hullMax = V (24, 24, 72), jump = 72 } end,
		IsFloor = function () return false end
	}
	local env = setmetatable (
		{
			Vector = V,
			IsValid = function (x) return x ~= nil and getmetatable (x) ~= NULL_AREA end,
			CurTime = function () return 0 end,
			-- data/navgenplus/<map>.txt, and the nav file's time: smoothed for it unless t.unsmoothed
			file =
			{
				Read = function () return s.marker end,
				Write = function (_, text) s.marker = text end,
				Time = function () return 5 end,
				CreateDir = function () end
			},
			GetConVar = function () return { GetFloat = function () return 800 end } end,
			-- the pipeline's mp_nav_* convars, at their defaults
			FCVAR_ARCHIVE = 128,
			CreateConVar = function (name, default)
				return
				{
					GetFloat = function () return tonumber (default) end,
					GetInt = function () return tonumber (default) end,
					GetBool = function () return default ~= "0" end,
					GetName = function () return name end
				}
			end,
			concommand = { Add = function () end },
			net = { Receive = function () end },
			print = function () end,
			MASK_NPCSOLID_BRUSHONLY = 4, NAV_MESH_STAIRS = 4096,
			cleanup = { GetTable = function () return {} end },
			game = { GetMap = function () return "dev_nb2_lake" end, CleanUpMap = function () end },
			ents =
			{
				FindByClass = function (class)
					local found = {}
					for _, e in ipairs (t.entities or {}) do if e.class == class then found [#found + 1] = e end end
					return found
				end
			},
			hook =
			{
				Add = function (event, _, fn) s.hooks [event] = fn end,
				Run = function () end
			},
			timer =
			{
				Create = function (name, _, _, fn) s.timers [name] = fn end,
				Remove = function (name) s.timers [name] = nil end,
				Simple = function (_, fn) fn () end
			},
			util =
			{
				AddNetworkString = function () end,
				TraceLine = function (tr)
					if t.floor and t.floor (tr.start) then
						return { Hit = true, StartSolid = false, HitPos = V (tr.start.x, tr.start.y, 0), HitNormal = V (0, 0, 1) }
					end
					return { Hit = t.wall ~= nil and t.wall (tr.start), StartSolid = false, HitPos = tr.endpos }
				end,
				-- a sweep straight down onto floor hits it; nothing else does
				TraceHull = function (tr)
					local down = tr.start.x == tr.endpos.x and tr.start.y == tr.endpos.y and tr.endpos.z < tr.start.z
					return { Hit = down and t.floor ~= nil and t.floor (tr.endpos) or false, StartSolid = false }
				end
			},
			navmesh =
			{
				IsLoaded = function () return s.loaded end,
				IsGenerating = function () return s.generating == true end,
				BeginGeneration = function () s.generating = true end,
				GetNavAreaCount = function () return s.loaded and #s.areas or 0 end,
				GetAllNavAreas = function () return s.areas end,
				AddWalkableSeed = function (pos) s.seeds [#s.seeds + 1] = pos end,
				FindInBox = function () return {} end,
				ClearSprintJumps = function () end,
				LaySprintJump = function (c) s.sprints = s.sprints or {}; s.sprints [#s.sprints + 1] = c end,
				GetSprintJump = function () end,
				Save = function () s.saved = s.saved + 1 end,
				CreateNavArea = function (corner, opposite)
					local area = t.create (corner, opposite)
					s.areas [#s.areas + 1] = area
					s.created = (s.created or 0) + 1
					return area
				end,
				GetNavAreaByID = function (id)
					for _, area in ipairs (s.areas) do if area:GetID () == id then return area end end
				end,
				GetNearestNavArea = function (pos, _, reach)
					local best, distance
					for _, area in ipairs (s.areas) do
						local d = area:GetClosestPointOnArea (pos):DistToSqr (pos)
						if not distance or d < distance then best, distance = area, d end
					end
					return distance and distance <= reach * reach and best or nil
				end,
				CreateNavLadder = function (top, bottom, width, direction)
					local ladder = { top = top, bottom = bottom, width = width, direction = direction }
					local middle = (top.z + bottom.z) / 2
					function ladder:ConnectTo (area)
						if area:GetCenter ().z > middle then self.topArea = area else self.bottomArea = area end
					end
					function ladder:GetBottomArea () return self.bottomArea end
					function ladder:GetTopForwardArea () return self.topArea end
					function ladder:GetTopLeftArea () end
					function ladder:GetTopRightArea () end
					function ladder:GetTopBehindArea () end
					s.ladders [#s.ladders + 1] = ladder
					return ladder
				end
			}
		}, { __index = _G })
	T.LoadServerInit (T.NAVGENPLUS_INIT, env)
	navgenplus.host.Install (s.host)
	-- the map's keyvalues as its entities spawn, then the mesh loading after them
	for ent, open in pairs (t.opens or {}) do s.hooks.EntityKeyValue (ent, "Open", open) end
	function s.Load ()
		s.hooks.InitPostEntity ()
		s.timers.navgenplus_gaps ()
	end
	return s
end

T.test ("a func_simpleladder the mesh lacks is built up the face its Open names, joined and saved", function ()
	local ent = SimpleLadder (MINS, MAXS, 1234)
	local s = load ({ entities = { ent }, opens = { [ent] = "-1" } })
	s.Load ()
	T.eq (#s.ladders, 1, "built")
	local ladder = s.ladders [1]
	T.eq (ladder.bottom.y, 3180, "on its -y face")
	T.eq (ladder.bottom.x, 1700, "centred across it")
	T.eq (ladder.bottom.z, 8)
	T.eq (ladder.top.z,    256)
	T.eq (ladder.width,       40, "as wide as its volume across")
	T.eq (ladder.direction.y, -1, "out toward the climber")
	T.eq (ladder.bottomArea, FOOT)
	T.eq (ladder.topArea,    TOP)
	T.eq (s.saved, 1, "saved once")
end)

T.test ("its Open is read in any case, and a value neither 1 nor -1 says nothing", function ()
	local ent = SimpleLadder (MINS, MAXS, 1)
	local s = load ({ entities = { ent } })
	s.hooks.EntityKeyValue (ent, "OPEN", "1")
	s.Load ()
	T.eq (s.ladders [1].direction.y, 1,    "climbed from +y")
	T.eq (s.ladders [1].bottom.y,    3186, "on its +y face")
	local other = SimpleLadder (MINS, MAXS, 2)
	local t = load ({ entities = { other }, opens = { [other] = "3" } })
	t.Load ()
	T.eq (#t.ladders, 0, "no Open and no wall: no side, nothing built")
end)

T.test ("with no Open it faces away from its wall", function ()
	local ent = SimpleLadder (MINS, MAXS, 1)
	local s = load ({ entities = { ent }, wall = function (p) return p.y > 3183 end })
	s.Load ()
	T.eq (s.ladders [1].direction.y, -1, "the wall at +y")
end)

T.test ("one with a nav ladder at its foot already is left alone, and nothing is saved", function ()
	local ent = SimpleLadder (MINS, MAXS, 1)
	local existing = { GetBottom = function () return V (1700, 3180, 8) end }
	local s = load ({ entities = { ent }, opens = { [ent] = "-1" }, areas = { Area (1, 1700, 3150, 8, { existing }), TOP } })
	s.Load ()
	T.eq (#s.ladders, 0)
	T.eq (s.saved,    0)
end)

-- GMod's generator changes level when it is done, so what a run does after it never runs: the
-- ladders it lacks are built as the mesh loads, the map file's as well as func_simpleladders.
T.test ("a map file's ladder the mesh lacks is built as the mesh loads, too", function ()
	local ladder =
	{
		{ key = "classname", value = "func_useableladder" },
		{ key = "point0", value = "1700 3180 8" },
		{ key = "point1", value = "1700 3180 256" },
		{ key = "normal", value = "0 -1 0" },
		{ key = "hammerid", value = "7" }
	}
	local s = load ({ mapEntities = { ladder } })
	s.Load ()
	T.eq (#s.ladders,               1)
	T.eq (s.ladders [1].bottomArea, FOOT)
	T.eq (s.ladders [1].topArea,    TOP)
end)

T.test ("a generation seeds a func_simpleladder's ends and builds it after", function ()
	local ent = SimpleLadder (MINS, MAXS, 1)
	local s = load ({ entities = { ent }, opens = { [ent] = "-1" }, loaded = false })
	T.eq (navgenplus.mesh.Generate (nil), true)
	T.eq (#s.seeds, 2, "its top and its foot")
	s.timers.navgenplus_generate ()
	s.generating, s.loaded = false, true
	s.timers.navgenplus_generate ()
	T.eq (#s.ladders, 1, "built after the generation")
end)

-- A nav area by its corners, as the smoothing reads and reshapes it.
local function Sliver (id, x0, x1, all)
	local a = { id = id, out = {}, removed = false }
	if all then
		function a:GetIncomingConnections ()
			local incoming = {}
			for _, other in ipairs (all) do
				if other:IsConnected (self) then incoming [#incoming + 1] = other end
			end
			return incoming
		end
	end
	a.corners = { [0] = V (x0, 0, 0), [1] = V (x1, 0, 0), [2] = V (x1, 100, 0), [3] = V (x0, 100, 0) }
	function a:GetID () return self.id end
	function a:GetCorner (i) return self.corners [i] end
	function a:SetCorner (i, p) self.corners [i] = p end
	function a:GetExtentInfo () return { lo = self.corners [0], hi = self.corners [2] } end
	function a:GetCenter () return (self.corners [0] + self.corners [2]) / 2 end
	function a:GetZ () return 0 end
	function a:GetAttributes () return 0 end
	function a:GetLadders () return {} end
	function a:GetHidingSpots () return {} end
	function a:GetAdjacentAreas () return self.out end
	function a:IsConnected (o) for _, x in ipairs (self.out) do if x == o then return true end end return false end
	function a:ConnectTo (o) if not self:IsConnected (o) then self.out [#self.out + 1] = o end end
	function a:Remove () self.removed = true end
	return a
end

local function Slivers ()
	local a, b, c = Sliver (1, 0, 50), Sliver (2, 50, 100), Sliver (3, 100, 150)
	a:ConnectTo (b) b:ConnectTo (a) c:ConnectTo (b)
	function a:GetIncomingConnections () return { b } end
	function b:GetIncomingConnections () return { a, c } end
	function c:GetIncomingConnections () return {} end
	return { a, b, c }
end

T.test ("a mesh not yet smoothed has its slivers merged as it loads, saved, and is marked", function ()
	local areas = Slivers ()
	-- the floor ends at the slivers' ends: nothing to grow into
	local s = load ({ areas = areas, unsmoothed = true, wall = function () return false end })
	s.Load ()
	T.eq (areas [2].removed, true, "the second taken into the first")
	T.eq (areas [1]:GetCorner (2).x, 100)
	T.eq (areas [3]:IsConnected (areas [1]), true, "what led into the one taken in leads into the merged")
	T.eq (s.saved >= 1, true)
	T.eq (s.marker, "5", "marked smoothed for this nav file")
end)

T.test ("a hole beside a pillar is filled as the mesh loads, the two sides joined on the floor", function ()
	-- a pillar in the gap from y 0 to 70: no side's whole strip is clear, so no notch grows; the
	-- band north of it is the hole
	local areas = {}
	areas [1], areas [2] = Sliver (1, 0, 100, areas), Sliver (2, 140, 240, areas)
	local s = load (
		{
			areas = areas, unsmoothed = true,
			floor = function (p)
				return p.x >= 0 and p.x <= 240 and p.y >= 0 and p.y <= 100 and not (p.x > 110 and p.x < 130 and p.y < 70)
			end,
			create = function (corner, opposite) return Sliver (50 + #areas, corner.x, opposite.x, areas) end
		}
	)
	s.Load ()
	T.eq (s.created ~= nil and s.created >= 1, true, "areas laid in the gap")
	local seen, queue = { [areas [1]] = true }, { areas [1] }
	while #queue > 0 do
		local area = table.remove (queue, 1)
		for _, next in ipairs (area.out) do
			if not seen [next] and not next.removed then
				seen [next] = true
				queue [#queue + 1] = next
			end
		end
	end
	T.eq (seen [areas [2]], true, "west reaches east")
	T.eq (s.saved >= 1, true)
end)

-- A flat area over (x0, y0)-(x1, y1) at height 0.
local function Flat (id, x0, y0, x1, y1)
	local a = Area (id, (x0 + x1) / 2, (y0 + y1) / 2, 0)
	function a:GetExtentInfo () return { lo = V (x0, y0, 0), hi = V (x1, y1, 0) } end
	return a
end

T.test ("a sprint jump is laid from ledge to ledge, wherever the areas stop short of them", function ()
	-- a gap of 160 between ledges at x 1036 and 1196; the areas stop 11 and 4 short
	local west, east = Flat (1, 800, 0, 1025, 100), Flat (2, 1200, 0, 1400, 100)
	local s = load ({ areas = { west, east }, floor = function (p) return p.x <= 1036 or p.x >= 1196 end })
	s.Load ()
	while s.timers.navgenplus_gaps do s.timers.navgenplus_gaps () end
	while s.timers.navgenplus_sprints do s.timers.navgenplus_sprints () end
	local jump
	for _, c in ipairs (s.sprints or {}) do
		if c.a == 1 and c.b == 2 then jump = c end
	end
	T.eq (jump ~= nil, true, "laid")
	T.near (jump.from.x, 1036 - navgenplus.gaps.LEDGE_MARGIN, 1, "off the ledge")
	T.near (jump.to.x,   1196 + navgenplus.gaps.LEDGE_MARGIN, 1, "onto the far ledge")
end)

-- The repairs before the bridging (a flight's fragments under its ramp, slivers merged) remove
-- areas, which leave the mesh a tick later: after Bridge has read it. The sprint jumps are
-- reckoned once the seams are swept, ticks on, on the mesh as it stands then (mvm_decoy).
T.test ("an area removed while the seams are swept is not among the sprint jumps' areas", function ()
	local west, east = Flat (1, 800, 0, 1025, 100), Flat (2, 1200, 0, 1400, 100)
	-- a seam north of the west floor, and in its cells
	local fragment = Flat (3, 800, 130, 1025, 230)
	local areas = { west, east, fragment }
	local s = load ({ areas = areas, floor = function (p) return p.x <= 1036 or p.x >= 1196 end })
	s.Load ()
	table.remove (areas, 3)
	Null (fragment)
	while s.timers.navgenplus_gaps do s.timers.navgenplus_gaps () end
	while s.timers.navgenplus_sprints do s.timers.navgenplus_sprints () end
	local laid = {}
	for _, c in ipairs (s.sprints or {}) do laid [#laid + 1] = c.a .. ">" .. c.b end
	table.sort (laid)
	T.eq (table.concat (laid, " "), "1>2 2>1", "the jumps between the areas still there")
end)

T.test ("a mesh smoothed for this nav file is left as it is", function ()
	local areas = Slivers ()
	local s = load ({ areas = areas })
	s.Load ()
	T.eq (areas [2].removed, false)
	T.eq (s.saved,           0)
end)

T.test ("a run the host's Begin refuses tells why and generates nothing", function ()
	local s = load ({ refuse = "not now", loaded = false })
	local said
	local ply = { ChatPrint = function (_, text) said = text end }
	T.eq (navgenplus.mesh.Generate (ply), false)
	T.eq (said,                           "Navigation mesh: not now")
	T.eq (s.generating,                   nil)
end)

T.test ("an idle server's run tells Begin it is idle, and Finish gets what Begin answered", function ()
	local s = load ({ loaded = false })
	T.eq (navgenplus.mesh.Idle (), true)
	T.eq (s.begun [1],             true)
	s.timers.navgenplus_generate ()
	s.generating, s.loaded = false, true
	s.timers.navgenplus_generate ()
	T.eq (s.finished [1], true, "back to what it left")
	local t = load ({ loaded = false })
	navgenplus.mesh.Generate (nil)
	T.eq (t.begun [1], false, "an admin's is not idle")
end)

T.finish ()
