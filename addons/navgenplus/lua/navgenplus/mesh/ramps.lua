-- The stairs the generator broke, by the map's slanted player clips, each made one ramp
-- (navgenplus.stairs' Slopes and Plan, from the map's brush lumps); the mesh saved when any was,
-- so a map is repaired once. An area removed leaves the mesh after the frame's timers, so the save
-- and then done wait Walker.REMOVED_WAIT for the fragments to go.
--   RepairStairs(done) -> the broken flights made ramps, then done()
local NavStairs = navgenplus.stairs
local Host = navgenplus.host
local Walker = navgenplus.mesh.walker
local format = string.format

local Ramps = {}
navgenplus.mesh.ramps = Ramps

local Point = Walker.ToPoint
-- How far around a clip's bounds a flight's floors are looked for: the mesh's areas
-- stop short of a clip's end, and they stand up to a step or so off its height.
local STAIR_REACH = Vector (NavStairs.END_REACH, NavStairs.END_REACH, 32)
local CORNER_NW, CORNER_NE, CORNER_SE, CORNER_SW = 0, 1, 2, 3

local function StairArea (area)
	local extent, links = area:GetExtentInfo (), {}
	for i, other in ipairs (area:GetAdjacentAreas ()) do links [i] = other:GetID () end
	return
	{
		id = area:GetID (), lo = Point (extent.lo), hi = Point (extent.hi), links = links,
		z =
		{
			nw = area:GetCorner (CORNER_NW).z, ne = area:GetCorner (CORNER_NE).z,
			se = area:GetCorner (CORNER_SE).z, sw = area:GetCorner (CORNER_SW).z
		}
	}
end

-- The ramp a plan lays, in place of the fragments.
local function LayRamp (plan)
	local nw = Vector (plan.lo.x, plan.lo.y, plan.z.nw)
	local se = Vector (plan.hi.x, plan.hi.y, plan.z.se)
	local ramp = navmesh.CreateNavArea (nw, se)
	if not IsValid (ramp) then return false end
	ramp:SetCorner (CORNER_NW, nw)
	ramp:SetCorner (CORNER_NE, Vector (plan.hi.x, plan.lo.y, plan.z.ne))
	ramp:SetCorner (CORNER_SE, se)
	ramp:SetCorner (CORNER_SW, Vector (plan.lo.x, plan.hi.y, plan.z.sw))
	ramp:AddAttributes (NAV_MESH_STAIRS)
	for _, id in ipairs (plan.remove) do navmesh.GetNavAreaByID (id):Remove () end
	for _, id in ipairs (plan.connect) do
		local other = navmesh.GetNavAreaByID (id)
		ramp:ConnectTo (other)
		other:ConnectTo (ramp)
	end
	return true
end

function Ramps.RepairStairs (done)
	local brushes = Host.CurrentHost ().MapFile ({ "BRUSHES", "BRUSHSIDES", "PLANES" }).BRUSHES
	local slopes = NavStairs.BrushSlopes (brushes)
	local repaired = 0
	for _, slope in ipairs (slopes) do
		local mins = Vector (slope.lo.x, slope.lo.y, slope.lo.z) - STAIR_REACH
		local maxs = Vector (slope.hi.x, slope.hi.y, slope.hi.z) + STAIR_REACH
		local areas = {}
		for i, area in ipairs (navmesh.FindInBox (mins, maxs)) do areas [i] = StairArea (area) end
		local plan = NavStairs.PlanRamp (slope, areas)
		if plan and LayRamp (plan) then repaired = repaired + 1 end
	end
	print (format ("Navigation mesh: %d of %d clipped stairs repaired", repaired, #slopes))
	if repaired == 0 then return done () end
	timer.Simple (Walker.REMOVED_WAIT, function ()
		navmesh.Save ()
		done ()
	end)
end
