-- info_test_playerstart: where an info_test_case spawns its bot, and of what class (default
-- nb2_case_walker, which walks the points it is given). The dev workbench's test kit.
ENT.Type = "point"
ENT.Base = "base_point"

local DEFAULT_CLASS = "nb2_case_walker"

function ENT:KeyValue (key, value)
	if key == "class" then self.class = value end
end

-- The class a case spawns here.
function ENT:BotClass () return self.class or DEFAULT_CLASS end
