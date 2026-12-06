-- NavGen+ obstacles, the cleanup probe: whether game.CleanUpMap leaves a Lua block standing, and
-- whether it runs EntityRemoved for a prop it sweeps at once. Blocks an area and spawns a crate,
-- cleans the map up, and looks again 5 s on; the area is unblocked after. Its answer is in
-- NAVGENPLUS_CLEANUP (ready once the 5 s check has run).
local area = navmesh.GetAllNavAreas () [1]
if not IsValid (area) then return "no nav mesh on this map" end
local report = { id = area:GetID (), before = area:IsBlocked () }
NAVGENPLUS_CLEANUP = report
local crate = ents.Create ("prop_physics")
crate:SetModel ("models/props_junk/wood_crate001a.mdl")
crate:SetPos (area:GetCenter () + Vector (0, 0, 48))
crate:Spawn ()
local index = crate:EntIndex ()
report.removed = false
hook.Add ("EntityRemoved", "navgenplus_cleanup_probe", function (ent)
	if ent:EntIndex () == index then report.removed = true end
end)
area:MarkAsBlocked ()
report.blocked = area:IsBlocked ()
game.CleanUpMap ()
hook.Remove ("EntityRemoved", "navgenplus_cleanup_probe")
report.crateValidAfter = IsValid (crate)
report.afterCleanup = area:IsBlocked ()
timer.Simple (5, function ()
	report.after5s = area:IsBlocked ()
	area:MarkAsUnblocked ()
	report.unblocked = not area:IsBlocked ()
	report.ready = true
end)
return util.TableToJSON (report)
