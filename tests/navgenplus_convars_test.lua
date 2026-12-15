-- NavGen+'s console variables (navgenplus.convars): every tunable of the pipeline, created once
-- as mp_nav_* and read as it runs, so an admin sets them in server.cfg or at the console.
local T = dofile ("tests/harness.lua")

local function load ()
	local s = { created = {} }
	local env = setmetatable (
		{
			FCVAR_ARCHIVE = 128,
			CreateConVar = function (name, default, flags, help, min, max)
				local convar = { name = name, default = default, flags = flags, help = help, min = min, max = max, value = default }
				function convar:GetFloat () return tonumber (self.value) end
				function convar:GetInt () return math.floor (tonumber (self.value)) end
				function convar:GetBool () return self.value ~= "0" end
				function convar:GetName () return self.name end
				s.created [#s.created + 1] = convar
				return convar
			end
		}, { __index = _G })
	setfenv (assert (loadfile (T.File ("navgenplus/convars.lua"))), env) ()
	return s, navgenplus.convars
end

T.test ("every convar is mp_nav_*, archived, told about, and held to a range", function ()
	local s, Convars = load ()
	T.eq (#s.created > 0, true)
	T.eq (#s.created, #Convars.ALL, "ALL lists each")
	for _, convar in ipairs (s.created) do
		T.eq (convar.name:match ("^mp_nav_[%l_]+$") ~= nil, true, convar.name)
		T.eq (convar.flags, 128, convar.name .. " archived")
		T.eq (#convar.help > 20, true, convar.name .. " explained")
		T.eq (type (convar.min) == "number" and type (convar.max) == "number", true, convar.name .. " ranged")
		T.eq (tonumber (convar.default) >= convar.min and tonumber (convar.default) <= convar.max, true, convar.name .. " default in range")
	end
end)

T.test ("the pipeline's tunables are each a convar, read live", function ()
	local _, Convars = load ()
	for _, name in ipairs ({ "DOOR_WAIT", "LOAD_WAIT", "BATCH", "CLEARANCE_MS", "SPRINT_RUN", "SPRINT_DROP", "REPAIR", "SMOOTH" }) do
		T.eq (Convars [name] ~= nil, true, name)
		T.eq (Convars [name]:GetName (), "mp_nav_" .. name:lower ())
	end
	T.eq (Convars.REPAIR:GetBool (), true, "repairs run as the mesh loads unless turned off")
	T.eq (Convars.SMOOTH:GetBool (), true)
end)

T.finish ()
