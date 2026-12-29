-- A fake admin mod behind CAMI, and Sandcastle's privileges library (includes/modules/privileges.lua)
-- loaded over it, for the tests of what asks who may do what. The fake answers from each player's
-- own held set and keeps what it was asked and told, so a test reads which privilege a control
-- asked for. Its players answer IsAdmin and IsSuperAdmin as they are made, so a test can show that
-- neither stands in for the admin mod's answer.
local FakeCami = {}

local SANDCASTLE = "addons/sandcastle/gamemodes/sandcastle/gamemode/"
FakeCami.PRIVILEGES = SANDCASTLE .. "includes/modules/privileges.lua"
FakeCami.CAMI = SANDCASTLE .. "sh_cami.lua"
FakeCami.SWITCH = "mp_tampering_enabled"

-- A player holding the privileges named, of the rank given ("admin", "superadmin"; a plain player
-- when left out).
function FakeCami.Player (held, rank)
	local ply = { held = {}, said = {} }
	for _, name in ipairs (held or {}) do ply.held [name] = true end
	function ply:IsAdmin () return rank == "admin" or rank == "superadmin" end
	function ply:IsSuperAdmin () return rank == "superadmin" end
	function ply:IsPlayer () return true end
	function ply:Nick () return "Player" end
	function ply:ChatPrint (text) self.said [#self.said + 1] = text end
	return ply
end

-- An admin mod: registered, the privileges it was told of, by name and in order; asked, each
-- { ply, name, callback } it was asked.
function FakeCami.New ()
	local cami = { registered = {}, order = {}, asked = {} }

	function cami.RegisterPrivilege (privilege)
		if not cami.registered [privilege.Name] then cami.order [#cami.order + 1] = privilege.Name end
		cami.registered [privilege.Name] = privilege
		return privilege
	end

	function cami.GetPrivilege (name) return cami.registered [name] end

	function cami.PlayerHasAccess (ply, name, callback)
		cami.asked [#cami.asked + 1] = { ply = ply, name = name, callback = callback }
		return ply.held [name] == true, "fake"
	end

	return cami
end

-- The convars made while a file loads: each answers state [name] where a test set it, else its
-- default. convars (optional) collects them by name.
function FakeCami.ConVars (state, convars)
	return function (name, default)
		local convar = { name = name, default = default }
		local function Value ()
			if state [name] == nil then return default end
			return state [name]
		end
		function convar:GetBool ()
			local value = Value ()
			if type (value) == "boolean" then return value end
			return tonumber (value) ~= 0
		end
		function convar:GetInt () return tonumber (Value ()) end
		if convars then convars [name] = convar end
		return convar
	end
end

-- The library, loaded afresh over cami as the gamemode loads it: the global privileges. state
-- holds the convars a test sets (state.mp_tampering_enabled = false switches tampering off).
function FakeCami.LoadPrivileges (cami, state, convars)
	package.loaded.privileges, privileges = nil, nil
	local env = setmetatable (
		{
			CAMI = cami,
			CreateConVar = FakeCami.ConVars (state or {}, convars),
			IsValid = function (v) return v ~= nil end,
			FCVAR_REPLICATED = 1,
			FCVAR_NOTIFY = 2,
			FCVAR_ARCHIVE = 4
		}, { __index = _G })
	setfenv (assert (loadfile (FakeCami.PRIVILEGES)), env) ()
	return package.loaded.privileges
end

-- Sandcastle's bundled CAMI itself, with no admin mod hooked into it: what a server without one
-- answers by.
function FakeCami.Bundled ()
	local env = setmetatable (
		{
			-- hook.Call with no hook added runs the gamemode table's own function: CAMI's default handler
			hook = { Call = function (name, handlers, ...)
				if handlers then return handlers [name] (handlers, ...) end
			end },
			table = setmetatable ({ Copy = function (t)
				local copy = {}
				for k, v in pairs (t) do copy [k] = v end
				return copy
			end }, { __index = table }),
			IsValid = function (v) return v ~= nil end
		}, { __index = _G })
	setfenv (assert (loadfile (FakeCami.CAMI)), env) ()
	return env.CAMI
end

return FakeCami
