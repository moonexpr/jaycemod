-- info_test_waypoint: one point of an info_test_case's route, the next named by `next`; its
-- bot reaching it (within `tolerance`, default 48) fires OnReached. The dev workbench's test kit.
ENT.Type = "point"
ENT.Base = "base_point"

local DEFAULT_TOLERANCE = 48

local function ParseText (value) return value ~= "" and value or nil end
local function ParseNumber (value) return tonumber (value) end

-- Its keyvalues by their lower-case names (a map's are case-free), each with its parser.
local KEYVALUES =
{
	next      = ParseText,
	tolerance = ParseNumber
}

-- Its outputs by their lower-case names, each to the name it is fired by.
local OUTPUTS = { onreached = "OnReached" }

function ENT:KeyValue (key, value)
	key = string.lower (key)
	-- GMod sets a map's keyvalues before Initialize
	self.keyvalues = self.keyvalues or {}
	if KEYVALUES [key] then
		self.keyvalues [key] = KEYVALUES [key] (value)
	elseif OUTPUTS [key] then
		self:StoreOutput (OUTPUTS [key], value)
	end
end

function ENT:Initialize () self.keyvalues = self.keyvalues or {} end

function ENT:Next () return self.keyvalues.next end
function ENT:Tolerance () return self.keyvalues.tolerance or DEFAULT_TOLERANCE end

-- Its bot reached it.
function ENT:Reached (bot) self:TriggerOutput ("OnReached", bot, self:GetName ()) end
