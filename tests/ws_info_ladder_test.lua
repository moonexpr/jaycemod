local T = dofile ("tests/harness.lua")

-- info_ladder is Wetsands', on Sandcastle's inert point
local SANDCASTLE_ENTITIES = "addons/sandcastle/gamemodes/sandcastle/entities/entities/"
local WETSANDS_ENTITIES   = "addons/sandcastle/gamemodes/wetsands/entities/entities/"

local function Load (path, entity, globals)
	local env = { ENT = entity }
	for key, value in pairs (globals or {}) do env [key] = value end
	setmetatable (env, { __index = _G })
	setfenv (assert (loadfile (path)), env) ()
	return env.ENT
end

-- loaded as GMod registers it: its include (the teamplay trait) is GMod's
local base = T.LoadEntity (SANDCASTLE_ENTITIES .. "point_inert.lua", setmetatable ({ TRANSMIT_NEVER = 7 }, { __index = _G }))
local ladder = setmetatable ({}, { __index = base })
Load (WETSANDS_ENTITIES .. "info_ladder.lua", ladder)

T.test ("info_ladder inherits the inert point behavior: its keyvalues parsed, its outputs kept", function ()
	T.eq (ladder.Type, "point",       "entity type")
	T.eq (ladder.Base, "point_inert", "entity base")

	local outputs = {}
	local entity = setmetatable (
		{
			StoreOutput = function (_, key, value) outputs [key] = value end
		}, { __index = ladder })
	for key, value in pairs (
		{
			["mins.x"]    = "-16",
			StartDisabled = "1",
			TeamNum       = "3",
			onuser1       = "target,Open,,0,-1"
		}
	) do
		entity:KeyValue (key, value)
	end

	T.eq (entity.kv.startdisabled,       true, "StartDisabled, however spelled")
	T.eq (entity.kv.teamnum,             3, "TeamNum as a number")
	T.eq (entity.kv ["mins.x"],          nil, "the BSP's bounds are the nav generator's, read from the BSP")
	T.eq (outputs.OnUser1,               "target,Open,,0,-1", "a map's output, under the name it fires by")
	T.eq (entity:UpdateTransmitState (), 7, "point entity is not transmitted")
end)

T.finish ()
