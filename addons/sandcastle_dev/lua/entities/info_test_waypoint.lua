-- info_test_waypoint: one point of an info_test_case's route, the next named by `next`; its
-- bot reaching it (within `tolerance`, default 48) fires OnReached. The dev workbench's test kit.
ENT.Type = "point"
ENT.Base = "base_point"

local DEFAULT_TOLERANCE = 48

function ENT:KeyValue (key, value)
	if key == "next" then
		self.next = value
	elseif key == "tolerance" then
		self.tolerance = tonumber (value)
	elseif key == "OnReached" then
		self:StoreOutput (key, value)
	end
end

function ENT:Next () return self.next end
function ENT:Tolerance () return self.tolerance or DEFAULT_TOLERANCE end

-- Its bot reached it.
function ENT:Reached (bot) self:TriggerOutput ("OnReached", bot, self:GetName ()) end
