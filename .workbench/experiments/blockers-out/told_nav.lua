-- What GMod tells Lua of the engine's own blocked flag: a func_nav_blocker made over an area, told to
-- block and to let go, then removed while it blocks; a solid prop stood on an area and taken away.
TOLD = {}
local function Hear (...) TOLD [#TOLD + 1] = string.format ("%.2f ", CurTime ()) .. table.concat ({ ... }, " ") end
gameevent.Listen ("nav_blocked")
hook.Add ("nav_blocked", "told", function (data) Hear ("nav_blocked", util.TableToJSON (data)) end)
hook.Add ("AcceptInput", "told", function (ent, input)
	if ent:GetClass () == "func_nav_blocker" then Hear ("AcceptInput", input) end
end)
local brush = ents.FindByClass ("func_brush") [1]
local function Flagged ()
	local ids = {}
	for _, area in ipairs (navmesh.GetAllNavAreas ()) do
		if area:IsBlocked (2) or area:IsBlocked (3) then ids [#ids + 1] = area:GetID () .. ":" .. tostring (area:IsBlocked (2)) .. tostring (area:IsBlocked (3)) end
	end
	return "flagged " .. #ids .. " " .. table.concat (ids, " ", 1, math.min (#ids, 12))
end
Hear (Flagged ())
local blocker = ents.Create ("func_nav_blocker")
blocker:SetModel (brush:GetModel ())
local target = navmesh.GetAllNavAreas () [100]
blocker:SetPos (target:GetCenter () + Vector (0, 0, 16) - brush:OBBCenter ())
blocker:SetKeyValue ("teamToBlock", "-2")
blocker:SetKeyValue ("affectsFlow", "0")
blocker:Spawn ()
blocker:Activate ()
Hear ("spawned", tostring (blocker), Flagged ())
blocker:Fire ("BlockNav", "", 0.2)
timer.Simple (0.5, function () Hear ("after BlockNav", Flagged ()) blocker:Fire ("UnblockNav") end)
timer.Simple (1, function () Hear ("after UnblockNav", Flagged ()) blocker:Fire ("BlockNav") end)
timer.Simple (1.5, function () Hear ("again", Flagged ()) blocker:Remove () end)
timer.Simple (2, function () Hear ("after Remove", Flagged ()) end)
local prop
timer.Simple (2.5, function ()
	prop = ents.Create ("prop_dynamic")
	prop:SetModel ("models/props_c17/oildrum001.mdl")
	prop:SetPos (target:GetCenter ())
	prop:Spawn ()
	prop:PhysicsInit (SOLID_VPHYSICS)
end)
timer.Simple (5, function () Hear ("under a prop", Flagged ()) prop:Remove () end)
timer.Simple (7.5, function () Hear ("prop gone", Flagged ()) hook.Remove ("nav_blocked", "told") hook.Remove ("AcceptInput", "told") end)
