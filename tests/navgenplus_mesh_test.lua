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
	-- the ladders it lists up (0) and down (1), as GMod's GetLaddersAtSide gives them
	a.sides = { [0] = {}, [1] = {} }
	function a:GetLaddersAtSide (side) return self.sides [side] end
	function a:GetHidingSpots () return {} end
	function a:IsConnected (other) return self.links [other] == true end
	-- a ladder is listed down from an area above its middle, up from one below, as Valve's
	-- CNavArea::ConnectTo (CNavLadder) lists it
	function a:ConnectTo (other)
		if other.isLadder then
			local side = z > (other.top.z + other.bottom.z) / 2 and 1 or 0
			table.insert (self.sides [side], other)
			table.insert (self.ladders,      other)
			return
		end
		self.links [other] = true
	end
	function a:Remove () self.removed = true end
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

-- GMod's NULL CNavArea: what a reference to an area becomes once its removal lands (the frame
-- after Remove, past that frame's timers: load's Frame): not IsValid, and any method on it raises.
local NULL_AREA = { __index = function (_, name) return function () error ("Tried to use a NULL CNavArea! (" .. name .. ")", 2) end end }
local function Null (area)
	for key in pairs (area) do area [key] = nil end
	return setmetatable (area, NULL_AREA)
end

local FOOT, TOP = Area (1, 1700, 3150, 8), Area (2, 1700, 3215, 256)
-- thin across y, climbed from -y: its face at y 3180
local MINS, MAXS = V (1680, 3180, 8), V (1720, 3186, 256)

-- A server frame's seconds (66 ticks a second), and how many frames Settle runs at most.
local TICK, SETTLE_FRAMES = 1 / 66, 1000

local function Ids (areas)
	local ids = {}
	for i, area in ipairs (areas) do ids [i] = area:GetID () end
	table.sort (ids)
	return ids
end

local function load (t)
	local s = { hooks = {}, timers = {}, ladders = {}, saved = 0, seeds = {}, told = {}, begun = {}, finished = {} }
	s.queue, s.now, s.marked, s.landed = {}, 0, {}, {}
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
		MapFile = function () return { ENTITIES = t.mapEntities or {}, BRUSHES = t.brushes or {} } end,
		Masks = function () return { solid = 1, brushes = 2 } end,
		Body = function () return { hullMin = V (-24, -24, 0), hullMax = V (24, 24, 72), jump = 72 } end,
		IsFloor = function () return false end
	}
	local env = setmetatable (
		{
			Vector = V,
			IsValid = function (x) return x ~= nil and getmetatable (x) ~= NULL_AREA end,
			CurTime = function () return 0 end,
			SysTime = function () return s.now end,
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
				Run = function (event) if s.Heard then s.Heard (event) end end
			},
			-- a named timer is run by hand (s.timers); a timer.Simple runs in Frame, once due
			timer =
			{
				Create = function (name, _, _, fn) s.timers [name] = fn end,
				Exists = function (name) return s.timers [name] ~= nil end,
				Remove = function (name) s.timers [name] = nil end,
				Simple = function (delay, fn) s.queue [#s.queue + 1] = { at = s.now + delay, fn = fn } end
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
				-- a sweep straight down onto floor hits it; one across hits t.across's entity
				-- unless the trace's filter passes it by; nothing else does
				TraceHull = function (tr)
					local down = tr.start.x == tr.endpos.x and tr.start.y == tr.endpos.y and tr.endpos.z < tr.start.z
					if down then return { Hit = t.floor ~= nil and t.floor (tr.endpos) or false, StartSolid = false } end
					local hits = t.across ~= nil and (tr.filter == nil or tr.filter (t.across))
					return { Hit = hits or false, StartSolid = false, Entity = hits and t.across or nil }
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
				end,
				-- the first thing Bridge does: the mesh it reads is the mesh as it stands here
				ClearSprintJumps = function () s.bridged = Ids (s.areas) end,
				LaySprintJump = function (c) s.sprints = s.sprints or {}; s.sprints [#s.sprints + 1] = c end,
				GetSprintJump = function () end,
				Save = function ()
					s.saved = s.saved + 1
					s.savedIds = Ids (s.areas)
				end,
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
	-- The end of a frame: the areas removed in an earlier one land (leave the mesh, and every
	-- reference to them goes NULL), and those removed in this one are marked to land at the next.
	function s.EndFrame ()
		local kept = {}
		for _, area in ipairs (s.areas) do
			if s.marked [area] then
				s.landed [#s.landed + 1] = area:GetID ()
				Null (area)
			else
				kept [#kept + 1] = area
			end
		end
		if #kept < #s.areas then s.areas = kept end
		s.marked = {}
		for _, area in ipairs (s.areas) do
			if area.removed then s.marked [area] = true end
		end
	end
	-- A frame of TICK: the timer.Simple's due (queued before it began) run, then it ends.
	function s.Frame ()
		s.now = s.now + TICK
		local due, waiting = {}, {}
		for _, entry in ipairs (s.queue) do
			if entry.at <= s.now then due [#due + 1] = entry else waiting [#waiting + 1] = entry end
		end
		s.queue = waiting
		for _, entry in ipairs (due) do entry.fn () end
		s.EndFrame ()
	end
	-- Frames until no timer.Simple waits and no removal is still to land.
	function s.Settle ()
		for _ = 1, SETTLE_FRAMES do
			if #s.queue == 0 and next (s.marked) == nil then return end
			s.Frame ()
		end
		error ("still unsettled after " .. SETTLE_FRAMES .. " frames")
	end
	-- the mesh loading after the map's entities, in the frame it loads, then the frames after
	function s.Load ()
		s.hooks.InitPostEntity ()
		s.timers.navgenplus_gaps ()
		s.EndFrame ()
		s.Settle ()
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
	-- a nav ladder at that foot, joined to no area: nothing at its ends to list it
	local existing = { GetBottom = function () return V (1700, 3180, 8) end, GetID = function () return 1 end }
	local ends = { "GetBottomArea", "GetTopForwardArea", "GetTopLeftArea", "GetTopRightArea", "GetTopBehindArea" }
	for _, name in ipairs (ends) do
		existing [name] = function () end
	end
	local s = load ({ entities = { ent }, opens = { [ent] = "-1" }, areas = { Area (1, 1700, 3150, 8, { existing }), TOP } })
	s.Load ()
	T.eq (#s.ladders, 0)
	T.eq (s.saved,    0)
end)

-- A mesh can hold a ladder whose ends name their areas while an area at an end lists it nowhere
-- (gm_construct's ladder 1: its top area lists no ladder down, so no search took it down).
T.test ("a ladder an area at its end does not list is listed there as the mesh loads, and saved", function ()
	local foot, top = Area (11, 1700, 3150, 8), Area (12, 1700, 3215, 256)
	local ladder = { isLadder = true, top = V (1700, 3180, 256), bottom = V (1700, 3180, 8) }
	function ladder:GetID () return 1 end
	function ladder:GetBottom () return self.bottom end
	function ladder:GetBottomArea () return foot end
	function ladder:GetTopForwardArea () return top end
	function ladder:GetTopLeftArea () end
	function ladder:GetTopRightArea () end
	function ladder:GetTopBehindArea () end
	foot:ConnectTo (ladder)
	local s = load ({ areas = { foot, top } })
	s.Load ()
	T.eq (#top:GetLaddersAtSide (1), 1, "listed down from its top")
	T.eq (top:GetLaddersAtSide (1) [1], ladder)
	T.eq (#foot:GetLaddersAtSide (0),           1, "its foot's own left as it was")
	T.eq (s.saved,                              1, "saved")
	T.eq (navgenplus.mesh.ladders.Reconnect (), 0, "listed once: nothing more to list")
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
	T.eq (table.concat (s.landed, " "), "2", "the second taken into the first, and gone from the mesh")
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
	fragment:Remove ()
	s.Frame ()
	s.Frame ()
	T.eq (table.concat (s.landed, " "), "3", "gone before the seams are swept")
	while s.timers.navgenplus_gaps do s.timers.navgenplus_gaps () end
	while s.timers.navgenplus_sprints do s.timers.navgenplus_sprints () end
	local laid = {}
	for _, c in ipairs (s.sprints or {}) do laid [#laid + 1] = c.a .. ">" .. c.b end
	table.sort (laid)
	T.eq (table.concat (laid, " "), "1>2 2>1", "the jumps between the areas still there")
end)

-- The ids in both lists, as text.
local function Shared (a, b)
	local inB, shared = {}, {}
	for _, id in ipairs (b or {}) do inB [id] = true end
	for _, id in ipairs (a) do if inB [id] then shared [#shared + 1] = id end end
	return table.concat (shared, " ")
end

-- An area removed leaves the mesh after the frame's timers, so a save or a read of the mesh a
-- timer of 0 later still finds it: the repairs wait for what they remove before they save and
-- hand on to the bridging.
T.test ("the slivers merged have left the mesh before it is saved and bridged", function ()
	local s = load ({ areas = Slivers (), unsmoothed = true, wall = function () return false end })
	s.Load ()
	T.eq (table.concat (s.landed, " "),  "2", "one taken in")
	T.eq (Shared (s.landed, s.savedIds), "",  "not saved")
	T.eq (Shared (s.landed, s.bridged),  "",  "not bridged")
end)

-- A nav area of a flight's slope along y, by its corners: z at its low y and at its high y.
local function Piece (id, x0, y0, x1, y1, zLowY, zHighY)
	local a = { id = id, out = {} }
	a.corners = { [0] = V (x0, y0, zLowY), [1] = V (x1, y0, zLowY), [2] = V (x1, y1, zHighY), [3] = V (x0, y1, zHighY) }
	function a:GetID () return self.id end
	function a:GetCorner (i) return self.corners [i] end
	function a:SetCorner (i, p) self.corners [i] = p end
	function a:GetExtentInfo ()
		local c = self.corners
		local lowZ, highZ = math.min (c [0].z, c [1].z, c [2].z, c [3].z), math.max (c [0].z, c [1].z, c [2].z, c [3].z)
		return { lo = V (c [0].x, c [0].y, lowZ), hi = V (c [2].x, c [2].y, highZ) }
	end
	function a:GetZ () return (self.corners [0].z + self.corners [2].z) / 2 end
	function a:AddAttributes () end
	function a:GetLadders () return {} end
	function a:GetAdjacentAreas () return self.out end
	function a:IsConnected (o) for _, x in ipairs (self.out) do if x == o then return true end end return false end
	function a:ConnectTo (o) if not self:IsConnected (o) then self.out [#self.out + 1] = o end end
	function a:Remove () self.removed = true end
	return a
end

-- cp_5gorge's staircase (navgenplus_stairs_test's): treads under a 45 degree player clip,
-- z = 1264 - y, and what the generator left of the flight.
local function GorgeStair ()
	local r, lo, hi = math.sqrt (2) / 2, { x = -6524, y = 1160, z = -96 }, { x = -6404, y = 1360, z = 104 }
	local function Side (x, y, z, dist) return { plane = { normal = { x = x, y = y, z = z }, dist = dist }, bevel = 0 } end
	return
	{
		contents = navgenplus.stairs.PLAYER_CLIP,
		sides =
		{
			Side (1, 0, 0, hi.x), Side (-1, 0, 0, -lo.x), Side (0, 1, 0, hi.y), Side (0, -1, 0, -lo.y),
			Side (0, 0, 1, hi.z), Side (0, 0, -1, -lo.z), Side (0, r, r, 1264 * r)
		}
	}
end

local function GorgeFlight ()
	local byId, links = {}, { [36] = { 38 }, [38] = { 50, 36 }, [50] = { 38 } }
	local areas =
	{
		Piece (36, -6500, 1350, -6425, 1375, -96, -96), -- the floor at the foot
		Piece (38, -6500, 1300, -6425, 1325, -48, -64),
		Piece (50, -6475, 1250, -6450, 1275, 0, -16),
		Piece (42, -6500, 1150, -6425, 1200, 96, 64), -- warped, the flight's last
		Piece (77, -6500, 1125, -6425, 1150, 96, 96), -- the landing
		Piece (80, -6500, 1250, -6450, 1275, -96, -96) -- the floor under the stairs
	}
	for _, area in ipairs (areas) do byId [area.id] = area end
	for id, to in pairs (links) do
		for _, other in ipairs (to) do byId [id]:ConnectTo (byId [other]) end
	end
	return areas
end

T.test ("the fragments a ramp replaces have left the mesh before it is saved and bridged", function ()
	local s = load (
		{
			areas = GorgeFlight (), brushes = { GorgeStair () },
			create = function (corner, opposite) return Piece (500, corner.x, corner.y, opposite.x, opposite.y, corner.z, opposite.z) end
		}
	)
	s.Load ()
	T.eq (s.created,                     1,    "a ramp laid")
	T.eq (#s.landed > 0,                 true, "fragments removed")
	T.eq (Shared (s.landed, s.savedIds), "",   "not saved")
	T.eq (Shared (s.landed, s.bridged),  "",   "not bridged")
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

-- An entity across a seam, by its class.
local function Across (class)
	local e = { class = class }
	function e:GetClass () return self.class end
	return e
end

-- cp_dustbowl's first spawn room: its door's area linked into the room, not out. A door opens
-- and a spawn room's visualizer stops only the other team, both told to routes as they stand
-- (features.npc's blockers, the spawn rooms), so neither keeps a seam from its way back.
T.test ("a seam linked one way is linked back across a door or a spawn room's visualizer, not a wall", function ()
	for class, linked in pairs ({ func_door = true, func_respawnroomvisualizer = true, prop_dynamic = false }) do
		local room, outside = Flat (1, 0, 0, 100, 100), Flat (2, 100, 0, 200, 100)
		outside:ConnectTo (room)
		local s = load ({ areas = { room, outside }, floor = function () return true end, across = Across (class) })
		s.Load ()
		while s.timers.navgenplus_gaps do s.timers.navgenplus_gaps () end
		T.eq (room:IsConnected (outside), linked, class)
	end
end)

-- Who keeps what it measured of the mesh (NextBot2's hulls' clearances) hears the links are being
-- laid again before one is, and that some were once they are.
T.test ("a bridging tells its listeners before it changes a link, and again once it has", function ()
	local room, outside = Flat (1, 0, 0, 100, 100), Flat (2, 100, 0, 200, 100)
	outside:ConnectTo (room)
	local s = load ({ areas = { room, outside }, floor = function () return true end })
	local heard = {}
	s.Heard = function (event) heard [#heard + 1] = event .. " " .. tostring (room:IsConnected (outside)) end
	navgenplus.mesh.Bridge ()
	T.eq (heard [1], navgenplus.mesh.RELINKING .. " false", "before a link is laid")
	while s.timers.navgenplus_gaps do s.timers.navgenplus_gaps () end
	T.eq (heard [2], navgenplus.mesh.LINKED .. " true", "once one is")
end)

T.finish ()
