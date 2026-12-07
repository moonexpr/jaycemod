-- NavGen+ obstacles, the trace probe: whether the walker's standing trace (smooth.lua's
-- Standable: the floor traced down, then the body above a step, the host's solid mask, no
-- filter) meets a settled prop. Run once to drop a crate on area 1, then again once it sleeps
-- (NAVGENPLUS_TRACE.crate:GetPhysicsObject ():IsAsleep ()): the second run samples a line out
-- from the crate's centre and takes the crate away.
local probe = NAVGENPLUS_TRACE
if not probe then
	local area = navmesh.GetNavAreaByID (1)
	if not IsValid (area) then return "no nav area 1 on this map" end
	local crate = ents.Create ("prop_physics")
	crate:SetModel ("models/props_junk/wood_crate001a.mdl")
	crate:SetPos (area:GetCenter () + Vector (0, 0, 30))
	crate:Spawn ()
	NAVGENPLUS_TRACE = { crate = crate, z = area:GetCenter ().z }
	return "dropped; run again once it sleeps"
end
local Walker = navgenplus.mesh.walker
local mask, body, step = Walker.TraceMasks ().solid, Walker.SweptBody (), 18
local function Stand (x, y, z)
	local tr = util.TraceLine ({ start = Vector (x, y, z + 64), endpos = Vector (x, y, z - 64), mask = mask })
	if not tr.Hit or tr.StartSolid then return { floor = false } end
	local at = Vector (x, y, tr.HitPos.z)
	local hull = util.TraceHull (
		{
			start = at, endpos = at, mask = mask,
			mins = Vector (body.crossMins.x, body.crossMins.y, step), maxs = body.bodyMaxs
		}
	)
	return
	{
		floor = tr.HitPos.z - z, floorOn = tr.Entity:GetClass (),
		body = hull.Hit or hull.StartSolid, bodyOn = IsValid (hull.Entity) and hull.Entity:GetClass () or nil
	}
end
local at, report = probe.crate:GetPos (), {}
for _, dx in ipairs ({ 0, 24, 40, 56, 120 }) do report [tostring (dx)] = Stand (at.x + dx, at.y, probe.z) end
probe.crate:Remove ()
NAVGENPLUS_TRACE = nil
return util.TableToJSON (report)
