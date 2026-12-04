-- info_test_playerstart: where an info_test_case spawns its bot, and of what class (default
-- nb2_case_walker, which walks the points it is given). The dev workbench's test kit.
ENT.Type = "point"
ENT.Base = "base_point"

local DEFAULT_CLASS = "nb2_case_walker"

local function ParseText (value) return value ~= "" and value or nil end

-- Its keyvalues by their lower-case names (a map's are case-free), each with its parser.
local KEYVALUES = { class = ParseText }

function ENT:KeyValue (key, value)
	key = string.lower (key)
	-- GMod sets a map's keyvalues before Initialize
	self.kv = self.kv or {}
	if KEYVALUES [key] then self.kv [key] = KEYVALUES [key] (value) end
end

function ENT:Initialize () self.kv = self.kv or {} end

-- The class a case spawns here.
function ENT:BotClass () return self.kv.class or DEFAULT_CLASS end
