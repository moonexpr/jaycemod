-- cs_logic_hostage: a map's hostage settings, parsed from its keyvalues as they arrive: the class
-- of entity each hostage_entity spawns as the hostage it observes, the model it is given, and
-- whether one hostage a round is armed. A map without the entity, or a key left out or empty,
-- takes the defaults (the body's class then the hostage_entity's own choice); a value that is not
-- one is refused, naming the key, and the default stands.
local T = dofile ("tests/harness.lua")

local FILE = "addons/sandcastle/gamemodes/sandcastle/entities/entities/cs_logic_hostage/init.lua"
local ENT = T.LoadEntity (FILE, setmetatable ({}, { __index = _G }))

-- A logic given keyvalues as a map gives them: each one GMod hands KeyValue, an error in one
-- reported and the rest still set.
local function Logic (keyvalues)
	local logic = setmetatable ({}, { __index = ENT })
	for key, value in pairs (keyvalues) do pcall (logic.KeyValue, logic, key, value) end
	return logic
end

local function Config (keyvalues) return Logic (keyvalues):Config () end

-- Whether KeyValue refuses text for key, naming the key, and leaves it unset.
local function Refused (key, text)
	local logic = setmetatable ({}, { __index = ENT })
	local ok, err = pcall (logic.KeyValue, logic, key, text)
	return not ok and tostring (err):find (key, 1, true) ~= nil and logic.kv [key] == nil
end

T.test ("no keyvalues: the defaults", function ()
	local config = Config ({})
	T.eq (config.bodyClass, nil,  "the body left to the hostage_entity (its npc_civilian)")
	T.eq (config.pistol,    true, "one armed")
end)

T.test ("the body may be any entity class", function ()
	T.eq (Config ({ bodyclass = "prop_physics" }).bodyClass, "prop_physics", "a prop")
	T.eq (Config ({ BodyClass = "prop_physics" }).bodyClass, "prop_physics", "in any case")
	T.eq (Config ({ bodyclass = "" }).bodyClass,             nil,            "empty: the default")
end)

T.test ("a body's model is given, or left to the body", function ()
	T.eq (Config ({}).bodyModel,                                                nil, "left out: the body's own")
	T.eq (Config ({ bodymodel = "" }).bodyModel,                                nil, "empty: the body's own")
	T.eq (Config ({ bodymodel = "models/props_c17/oildrum001.mdl" }).bodyModel, "models/props_c17/oildrum001.mdl", "given")
	T.eq (Refused ("bodymodel", "props/drum"),                                  true, "not a .mdl: refused")
end)

T.test ("pistol is 0 or 1", function ()
	T.eq (Config ({ pistol = "0" }).pistol, false, "0: none armed")
	T.eq (Config ({ pistol = "1" }).pistol, true,  "1: one armed")
	T.eq (Config ({ pistol = "" }).pistol,  true,  "empty: the default")
	T.eq (Refused ("pistol", "yes"),        true,  "anything else refused")
end)

T.test ("a class with characters no entity class has is refused", function ()
	T.eq (Refused ("bodyclass", "npc civilian;"), true, "refused")
end)

T.finish ()
