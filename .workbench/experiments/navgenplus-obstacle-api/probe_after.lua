-- NavGen+ obstacles, the API probe's second half: did the block hold, has the crate slept, its
-- convexes; then both taken back.
local probe = NAVGENPLUS_PROBE
if not probe then return "run probe.lua first" end
local report = { blocked = { id = probe.blocked:GetID (), still = probe.blocked:IsBlocked () } }
local phys = IsValid (probe.crate) and probe.crate:GetPhysicsObject ()
if IsValid (phys) then
	local convexes = phys.GetMeshConvexes and phys:GetMeshConvexes () or nil
	local points = 0
	for _, convex in ipairs (convexes or {}) do points = points + #convex end
	local first = convexes and convexes [1] and convexes [1] [1]
	report.crate =
	{
		asleep = phys:IsAsleep (), motion = phys:IsMotionEnabled (), mass = phys:GetMass (),
		convexes = convexes and #convexes, points = points,
		-- whether a point is a table with pos (local space) or a bare vector
		pointKind = first and (type (first) == "table" and table.concat (table.GetKeys (first), ",") or type (first)),
		firstPos = first and tostring (type (first) == "table" and first.pos or first)
	}
	probe.crate:Remove ()
end
local unmark = probe.blocked.MarkAsUnblocked
report.blocked.unmark = unmark and (pcall (unmark, probe.blocked) and "ok" or "error") or "absent"
report.blocked.afterUnmark = probe.blocked:IsBlocked ()
NAVGENPLUS_PROBE = nil
return util.TableToJSON (report)
