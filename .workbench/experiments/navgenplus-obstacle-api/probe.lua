-- NavGen+ obstacles, the API probe's first half: what exists, an area blocked, a crate dropped.
local area_meta, phys_meta = FindMetaTable ("CNavArea"), FindMetaTable ("PhysObj")
local report = { map = game.GetMap (), areas = navmesh.GetNavAreaCount (), has = {} }
for _, name in ipairs ({ "MarkAsBlocked", "MarkAsUnblocked", "IsBlocked", "SplitEdit", "MergeEdit", "MarkObstacleToAvoid" }) do
	report.has ["CNavArea." .. name] = area_meta [name] ~= nil
end
for _, name in ipairs ({ "GetMeshConvexes", "GetMesh", "IsAsleep", "IsMotionEnabled", "GetMass" }) do
	report.has ["PhysObj." .. name] = phys_meta [name] ~= nil
end
local all = navmesh.GetAllNavAreas ()
if #all < 2 then
	report.why = "no nav mesh: generate one (mp_nav_generate) or change to a map with one"
	return util.TableToJSON (report)
end
-- the largest two areas: one blocked, one under the crate
table.sort (all, function (a, b) return a:GetSizeX () * a:GetSizeY () > b:GetSizeX () * b:GetSizeY () end)
local blocked, floor = all [1], all [2]
report.blocked = { id = blocked:GetID (), before = blocked:IsBlocked () }
local ok, err = pcall (blocked.MarkAsBlocked, blocked)
report.blocked.mark = ok and "ok" or tostring (err)
report.blocked.after = blocked:IsBlocked ()
report.blocked.anyTeam = blocked:IsBlocked (-2)
local crate = ents.Create ("prop_physics")
crate:SetModel ("models/props_junk/wood_crate001a.mdl")
crate:SetPos (floor:GetCenter () + Vector (0, 0, 48))
crate:Spawn ()
report.crate = { ent = crate:EntIndex (), area = floor:GetID () }
NAVGENPLUS_PROBE = { blocked = blocked, crate = crate, ready = false }
timer.Simple (8, function () NAVGENPLUS_PROBE.ready = true end)
return util.TableToJSON (report)
