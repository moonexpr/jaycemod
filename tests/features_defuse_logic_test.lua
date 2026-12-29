-- cs_defuse_logic: a map's bomb defusal settings, parsed from its keyvalues as they arrive (CS:S's
-- own defaults when left out): the round's length, the bomb's timer, how long planting, arming and
-- defusing take, and the blast's radius. A value that is no positive number is refused, naming its
-- key, and the default stands.
local T = dofile ("tests/harness.lua")

local FILE = "addons/sandcastle/gamemodes/sandcastle/entities/entities/cs_defuse_logic/init.lua"
local ENT = T.LoadEntity (FILE, setmetatable ({}, { __index = _G }))
local DEFAULTS = ENT.DEFAULTS

for _, key in ipairs ({ "roundtime", "c4timer", "planttime", "armtime", "defusetime", "bombradius" }) do
	T.defined (DEFAULTS [key], key)
end

-- A logic given keyvalues as a map gives them: each one GMod hands KeyValue, an error in one
-- reported and the rest still set.
local function Logic (keyvalues)
	local logic = setmetatable ({}, { __index = ENT })
	for key, value in pairs (keyvalues) do pcall (logic.KeyValue, logic, key, value) end
	return logic
end

-- The plant is a fast capture, and arming the bomb after it holds those who planted (armtime, the
-- stun it puts on them).
T.test ("planting is quick, arming holds the planters, and both before defusing would end", function ()
	T.eq (Logic ({}):Config ().armTime,                DEFAULTS.armtime, "the default arming")
	T.eq (Logic ({ armtime = "2" }):Config ().armTime, 2,                "set")
	T.eq (DEFAULTS.planttime < DEFAULTS.armtime,       true,             "the capture is quicker than the arming")
end)

T.test ("no keyvalues: CS:S's defaults", function ()
	local c = Logic ({}):Config ()
	T.eq (c.roundTime,  DEFAULTS.roundtime,  "round")
	T.eq (c.c4Timer,    DEFAULTS.c4timer,    "c4")
	T.eq (c.plantTime,  DEFAULTS.planttime,  "plant")
	T.eq (c.defuseTime, DEFAULTS.defusetime, "defuse")
	T.eq (c.bombRadius, DEFAULTS.bombradius, "radius")
end)

T.test ("the bomb is defused more slowly than it is planted, and both before it blows", function ()
	T.eq (DEFAULTS.defusetime > DEFAULTS.planttime, true, "defusing is slower")
	T.eq (DEFAULTS.c4timer > DEFAULTS.defusetime,   true, "there is time to defuse")
end)

T.test ("each is set by its key, in any case, in seconds or units", function ()
	local c = Logic ({ RoundTime = "120", c4timer = "35", planttime = "2", defusetime = "5", bombradius = "400" }):Config ()
	T.eq (c.roundTime,  120, "round")
	T.eq (c.c4Timer,    35,  "c4")
	T.eq (c.plantTime,  2,   "plant")
	T.eq (c.defuseTime, 5,   "defuse")
	T.eq (c.bombRadius, 400, "radius")
end)

T.test ("empty text is left out", function ()
	T.eq (Logic ({ c4timer = "" }):Config ().c4Timer, DEFAULTS.c4timer, "the default")
end)

T.test ("a value that is no positive number is refused, naming the key, and the default stands", function ()
	for _, key in ipairs ({ "roundtime", "c4timer", "planttime", "armtime", "defusetime", "bombradius" }) do
		for _, text in ipairs ({ "soon", "0", "-5" }) do
			local logic = setmetatable ({}, { __index = ENT })
			local ok, err = pcall (logic.KeyValue, logic, key, text)
			T.eq (ok,                                        false, key .. " " .. text .. " refused")
			T.eq (tostring (err):find (key, 1, true) ~= nil, true,  key .. " named")
			T.eq (logic.kv [key],                            nil,   key .. " left unset")
		end
	end
end)

T.finish ()
