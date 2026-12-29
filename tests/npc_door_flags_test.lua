local T = dofile ("tests/harness.lua")

-- The gameplay unit's Npcs' blockers (gameplay/npcs_blockers.lua) over a fake of the nav mesh: the
-- engine's blocked flag under a door, which its path search refuses before asking any price.
local Vec
local Meta = { __sub = function (a, b) return Vec (a.x - b.x, a.y - b.y, a.z - b.z) end }
Vec = function (x, y, z) return setmetatable ({ x = x, y = y, z = z }, Meta) end

local function Area (id)
	local area = { id = id, flagged = true }
	function area:GetID () return self.id end
	function area:MarkAsUnblocked () self.flagged = false end
	return area
end

local door = {}
function door:WorldSpaceAABB () return Vec (0, 0, 0), Vec (100, 16, 100) end
function door:GetInternalVariable () return nil end
function door:GetSpawnFlags () return 0 end
function door:GetName () return "door" end

local brush = { solid = true }
function brush:IsSolid () return self.solid end
function brush:EntIndex () return 7 end
function brush:MapCreationID () return 1668 end
function brush:WorldSpaceCenter () return Vec (300, 0, 50) end
function brush:BoundingRadius () return 90 end
local brushes = { brush }  -- the map's func_brush entities as they stand
local rebuilds = 0

local under, beside = Area (1), Area (2)
local environment = setmetatable (
	{
		Vector = Vec,
		SortedPairs = pairs,
		gameplay_system = { Hook = function () end },
		navmesh = { FindInBox = function () return { under } end },
		ents =
		{
			FindByClass = function (class)
				if class == "func_door*" then return { door } end
				if class == "func_brush" then return brushes end
				return {}
			end
		},
		WS =
		{
			TEAM_UNASSIGNED = 0,
			TEAM_RED = 2,
			TEAM_BLUE = 3,
			BridgeNavGaps = function () rebuilds = rebuilds + 1 end
		}
	}, { __index = _G })

-- An info_annotator as the blockers meet it: the real annotations (nav_notes),
-- its areas always given, never found.
local function Annotator ()
	local set = nav_notes.New ({ areasNear = function () error ("a closure's areas are given") end })
	local annotator = { set = set }
	function annotator:Drop (spec) return set:Drop (spec, 0) end
	function annotator:BriefBot (who) return set:BriefBot (who) end
	return annotator
end

-- nav_notes with an annotator in it, as info_annotator's file puts one there.
local annotator = Annotator ()
environment.nav_notes = setmetatable ({ Annotator = function () return annotator end }, { __index = nav_notes })
environment.navmesh.GetAllNavAreas = function () return {} end
function door:EntIndex () return 12 end
function door:WorldSpaceCenter () return Vec (50, 8, 50) end
function door:BoundingRadius () return 71 end

local controller = { nextBlockerRefresh = 0, navDisabled = {}, navBlocked = {}, blockerGeneration = 0, blockerLog = {} }
setfenv (assert (loadfile (T.ROOT .. "gameplay/npcs_blockers.lua")), environment) () (controller)
controller.BrushAreas = function () return {} end

T.test ("the engine's flag lets go of an area under a door, and of no other", function ()
	controller:RefreshBlockers (1)
	T.eq (under.flagged,  false, "under the door: the search may price it")
	T.eq (beside.flagged, true,  "the map's own blockers still count")
end)

-- cp_dustbowl's stages: a capture's outputs switch gate_2nd_spawn off and cap1_fence_brush on,
-- and what was measured against them is wrong from then on.
T.test ("a brush switched on or off has what was measured against it measured again", function ()
	local at = 100
	local function Refresh ()
		at = at + 10
		controller:RefreshBlockers (at)
	end
	Refresh ()
	local settled = rebuilds
	Refresh ()
	T.eq (rebuilds, settled, "nothing changed: nothing measured again")
	brush.solid = false
	Refresh ()
	T.eq (rebuilds, settled + 1, "switched off")
	Refresh ()
	T.eq (rebuilds, settled + 1, "once, not every look")
	brush.solid = true
	Refresh ()
	T.eq (rebuilds, settled + 2, "and on again")
end)

-- A map clean-up (a round's or a war's start) makes the map's entities again, each with another
-- entity index: the same brushes, as solid as they were, and nothing measured against them wrong.
T.test ("a brush made again by a map clean-up, as solid as before, has nothing measured again", function ()
	controller:RefreshBlockers (1000)
	local settled = rebuilds
	function brush:EntIndex () return 1407 end
	controller:RefreshBlockers (1010)
	T.eq (rebuilds, settled, "the map's same brush under another entity index")
	function brush:EntIndex () return 7 end
end)

-- A brush a script spawned has no map id (-1, every one of them), so it is known by its index.
T.test ("a script's brush in another's place is a switch; the same one standing is none", function ()
	local function Spawned (index)
		return setmetatable (
			{
				EntIndex = function () return index end,
				MapCreationID = function () return -1 end
			}, { __index = brush })
	end
	brushes = { brush, Spawned (500) }
	controller:RefreshBlockers (2000)
	local settled = rebuilds
	controller:RefreshBlockers (2010)
	T.eq (rebuilds, settled, "the same one standing")
	brushes = { brush, Spawned (501) }
	controller:RefreshBlockers (2020)
	T.eq (rebuilds, settled + 1, "another in its place")
	brushes = { brush }
end)

T.test ("a map's first look at its brushes changes nothing", function ()
	local fresh = { nextBlockerRefresh = 0, navDisabled = {}, navBlocked = {}, blockerGeneration = 0, blockerLog = {} }
	setfenv (assert (loadfile (T.ROOT .. "gameplay/npcs_blockers.lua")), environment) () (fresh)
	fresh.BrushAreas = function () return {} end
	local before = rebuilds
	fresh:RefreshBlockers (1)
	T.eq (rebuilds, before, "the mesh was measured as the map loaded")
end)

-- Blockers as annotations ---------------------------------------------------------------------
-- A mesh of four areas (1 under the door, 2 under the brush, 3 and 4 apart), a func_door and a
-- func_brush, and a controller over them publishing to an annotator of its own.
local RED, BLUE = 2, 3
local TS_AT_TOP, TS_AT_BOTTOM = 0, 1

local function BlockerWorld ()
	local world = { annotator = Annotator (), at = 0, engineBlocked = {}, areas = {} }
	for id = 1, 4 do
		local area = Area (id)
		function area:IsBlocked (team) return (world.engineBlocked [team] or {}) [id] == true end
		world.areas [id] = area
	end
	local gate = { toggle = TS_AT_BOTTOM, locked = true }
	function gate:WorldSpaceAABB () return Vec (0, 0, 0), Vec (100, 16, 100) end
	function gate:WorldSpaceCenter () return Vec (50, 8, 50) end
	function gate:BoundingRadius () return 71 end
	function gate:GetInternalVariable (name)
		if name == "m_toggle_state" then return self.toggle end
		if name == "m_bLocked" then return self.locked end
		return nil
	end
	function gate:GetSpawnFlags () return 0 end
	function gate:GetName () return "gate" end
	function gate:EntIndex () return 12 end
	local wall = { solid = false }
	function wall:IsSolid () return self.solid end
	function wall:EntIndex () return 7 end
	function wall:MapCreationID () return 1668 end
	function wall:WorldSpaceCenter () return Vec (300, 0, 50) end
	function wall:BoundingRadius () return 90 end
	world.door, world.brush = gate, wall
	local env = setmetatable (
		{
			navmesh =
			{
				FindInBox = function () return { world.areas [1] } end,
				GetAllNavAreas = function () return world.areas end,
				GetNavAreaByID = function (id) return world.areas [id] end
			},
			ents =
			{
				FindByClass = function (class)
					if class == "func_door*" then return { gate } end
					if class == "func_brush" then return { wall } end
					return {}
				end
			},
			IsValid = function (value) return value ~= nil end,
			CurTime = function () return world.at end,
			nextbot2 = setmetatable (
				{
					world = setmetatable (
						{
							doors = setmetatable (
								{
									BlockedTeam = function (state)
										if world.shutTo and state.closed then return world.shutTo end
										return nextbot2.world.doors.BlockedTeam (state)
									end
								}, { __index = nextbot2.world.doors })
						}, { __index = nextbot2.world })
				}, { __index = nextbot2 }),
			nav_notes = setmetatable ({ Annotator = function () return world.annotator end }, { __index = nav_notes })
		}, { __index = environment })
	local blockers = { nextBlockerRefresh = 0, navDisabled = {}, navBlocked = {}, blockerGeneration = 0 }
	blockers.blockerLog, blockers.closedFor, blockers.engineClosedFor = {}, {}, {}
	setfenv (assert (loadfile (T.ROOT .. "gameplay/npcs_blockers.lua")), env) () (blockers)
	blockers.BrushAreas = function () return { world.areas [2] } end
	world.blockers = blockers
	function world:Refresh ()
		self.at = self.at + 10
		blockers:RefreshBlockers (self.at)
	end
	-- the notes by name, and each one's areas as a sorted, joined list
	function world:Notes ()
		local notes, count = {}, 0
		for _, note in ipairs (self.annotator.set:Notes ()) do
			T.eq (notes [note.name], nil, note.name .. " once")
			local ids = {}
			for i, id in ipairs (note.areas) do ids [i] = id end
			table.sort (ids)
			notes [note.name] = { kind = note.kind, areas = table.concat (ids, " ") }
			count = count + 1
		end
		return notes, count
	end
	function world:ClosedTo (team, class)
		return self.annotator:BriefBot ({ class = class or "npc_nextsoldier", team = team, player = false }).closed
	end
	return world
end

T.test ("a door shut to one team is one no_pass note over its areas, binding that team's bots", function ()
	local world = BlockerWorld ()
	world.shutTo = RED
	world:Refresh ()
	local notes, count = world:Notes ()
	T.eq (count,                       1,    "one note")
	T.eq (notes ["ws_door:12"] ~= nil, true, "named for the door")
	T.eq (notes ["ws_door:12"].kind,  "no_pass")
	T.eq (notes ["ws_door:12"].areas, "1")
	T.eq (world:ClosedTo (RED) [1],                     true, "RED's bots")
	T.eq (world:ClosedTo (BLUE) [1],                    nil,  "not BLUE's")
	T.eq (world:ClosedTo (RED, "npc_pathfollower") [1], true, "every bot of the team, the war's or not")
end)

T.test ("opened, a door's note is removed", function ()
	local world = BlockerWorld ()
	world:Refresh ()
	T.eq (world:ClosedTo (RED) [1], true, "shut and locked")
	world.door.toggle = TS_AT_TOP
	world:Refresh ()
	local _, count = world:Notes ()
	T.eq (count, 0, "no note left")
	T.eq (world:ClosedTo (RED) [1], nil)
end)

T.test ("a refresh with nothing changed drops and removes nothing: the annotations' version holds", function ()
	local world = BlockerWorld ()
	world.brush.solid = true
	world.blockers.navDisabled = { [3] = true }
	world.engineBlocked [BLUE] = { [4] = true }
	world:Refresh ()
	local version = world.annotator.set:Version ()
	T.eq (version > 0, true, "published")
	world:Refresh ()
	world:Refresh ()
	T.eq (world.annotator.set:Version (), version)
end)

T.test ("a door shut to everyone and a solid brush bind every team", function ()
	local world = BlockerWorld ()
	world.brush.solid = true
	world:Refresh ()
	local notes, count = world:Notes ()
	T.eq (count,                      2)
	T.eq (notes ["ws_door:12"].areas, "1")
	T.eq (notes ["ws_brush:7"].areas, "2", "named for the brush")
	for _, team in ipairs ({ RED, BLUE, 0 }) do
		T.eq (world:ClosedTo (team) [1], true, "the door, team " .. team)
		T.eq (world:ClosedTo (team) [2], true, "the brush, team " .. team)
	end
	world.brush.solid = false
	world:Refresh ()
	T.eq (world:ClosedTo (RED) [2], nil,  "switched off: its note removed")
	T.eq (world:ClosedTo (RED) [1], true, "the door's kept")
end)

T.test ("a changed closure's note is dropped again with its new areas", function ()
	local world = BlockerWorld ()
	world.brush.solid = true
	world:Refresh ()
	world.blockers.BrushAreas = function () return { world.areas [2], world.areas [3] } end
	world:Refresh ()
	local notes, count = world:Notes ()
	T.eq (count, 2, "still one a closure")
	T.eq (notes ["ws_brush:7"].areas, "2 3")
end)

T.test ("the disabled hazard areas are one note for every team, the engine's blocked areas one a team", function ()
	local world = BlockerWorld ()
	world.door.toggle = TS_AT_TOP
	world.blockers.navDisabled = { [3] = true }
	world.engineBlocked [RED] = { [1] = true, [4] = true }
	world:Refresh ()
	local notes, count = world:Notes ()
	T.eq (count,                 2)
	T.eq (notes.ws_hazard.areas, "3")
	T.eq (notes ["ws_engine:2"].areas, "4", "the engine's flag under a door is the door's to judge")
	T.eq (notes ["ws_engine:3"],       nil, "nothing blocked to BLUE: no note")
	T.eq (world:ClosedTo (RED) [4], true)
	T.eq (world:ClosedTo (BLUE) [4], nil,  "the engine's, by team")
	T.eq (world:ClosedTo (BLUE) [3], true, "a hazard, every team's")
	world.blockers:SetDisabledAreas ({})
	T.eq (world:ClosedTo (BLUE) [3], nil, "enabled again: removed at once")
end)

T.test ("a new annotator, made again after a cleanup, is given every closure anew", function ()
	local world = BlockerWorld ()
	world:Refresh ()
	world.annotator = Annotator ()
	world:Refresh ()
	T.eq (world:ClosedTo (RED) [1], true, "on the new one")
end)

T.test ("what the whole-mesh readers are told is unchanged: ClosedFor still merges the closures", function ()
	local world = BlockerWorld ()
	world.brush.solid = true
	world.engineBlocked [RED] = { [4] = true }
	world:Refresh ()
	local closed = world.blockers:ClosedFor (RED)
	T.eq (closed [1], true, "the door")
	T.eq (closed [2], true, "the brush")
	T.eq (closed [4], true, "the engine's")
	T.eq (closed [3], nil)
end)

T.finish ()
