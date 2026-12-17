-- What GMod tells Lua of a change to a door, a brush and an area's blocked flag: listens, changes
-- each, and leaves what it heard in TOLD for told_read.lua a few seconds after.
TOLD = {}
local function Hear (...) TOLD [#TOLD + 1] = string.format ("%.2f ", CurTime ()) .. table.concat ({ ... }, " ") end
gameevent.Listen ("nav_blocked")
hook.Add ("nav_blocked", "told", function (data) Hear ("nav_blocked", util.TableToJSON (data)) end)
hook.Add ("EntityKeyValue", "told", function (ent, key, value)
	if string.find (tostring (value), "Told") then Hear ("EntityKeyValue", tostring (ent), key, value) end
end)
hook.Add ("AcceptInput", "told", function (ent, input, _, caller, value)
	local class = ent:GetClass ()
	if string.StartWith (class, "func_door") or class == "func_brush" then Hear ("AcceptInput", tostring (ent), input, tostring (value), "solid " .. tostring (ent:IsSolid ()), tostring (ent:GetInternalVariable ("m_toggle_state"))) end
	if string.StartWith (input, "Told") then return true end
end)
local area = navmesh.GetAllNavAreas () [100]
Hear ("area", tostring (area:GetID ()), tostring (area:IsBlocked (2)), tostring (area:IsBlocked (3)))
area:MarkAsBlocked (2)
Hear ("blocked to 2", tostring (area:IsBlocked (2)), tostring (area:IsBlocked (3)), tostring (area:IsBlocked (0)), tostring (area:IsBlocked ()))
timer.Simple (0.5, function () area:MarkAsUnblocked () Hear ("unblocked", tostring (area:IsBlocked (2))) end)
local door = ents.FindByClass ("func_door*") [1]
door:SetKeyValue ("OnOpen", "!self,ToldOpen,,0,-1")
door:SetKeyValue ("OnClose", "!self,ToldClose,,0,-1")
door:SetKeyValue ("OnFullyOpen", "!self,ToldFullyOpen,,0,-1")
door:SetKeyValue ("OnFullyClosed", "!self,ToldFullyClosed,,0,-1")
door:Fire ("Unlock")
door:Fire ("Open", "", 0.2)
door:Fire ("Close", "", 3)
local brush = ents.FindByClass ("func_brush") [1]
local was = brush:IsSolid ()
brush:Fire (was and "Disable" or "Enable", "", 0.3)
brush:Fire (was and "Enable" or "Disable", "", 1)
return tostring (door) .. " " .. tostring (brush)
