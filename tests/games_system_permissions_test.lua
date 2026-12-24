-- games.system.permissions: Wetsands' admin controls as named privileges, each with a default
-- rank and named sandcastle_<domain><PermissionInPascalCase>, beside the four Sandcastle registers itself
-- (its privileges library), which Wetsands knows by name. Who holds a privilege is Sandcastle's
-- answer from the admin mod (the holds port: true, or false and why); the model adds only the
-- rule a rank cannot express: everyone spawns in Sandbox mode.
local T = dofile ("tests/harness.lua")
local Permissions = system.permissions
local PlayMode = system.play_mode

local NAME = "^sandcastle_[a-z]+[A-Z][A-Za-z0-9]*$"
local REFUSED = "refused by the fake"
local OWN =
{
	Permissions.NEXTSOLDIER, Permissions.RULES, Permissions.SERVER_OPTIONS, Permissions.ECONOMY,
	Permissions.GAMEPLAY, Permissions.NPC_DEBUG, Permissions.SPAWN, Permissions.BUILD
}
local SANDCASTLES = { Permissions.ROUND, Permissions.MATCH, Permissions.TAMPER, Permissions.PLAYERS }

local RANKS =
{
	[Permissions.RANK_PLAYER] = true,
	[Permissions.RANK_ADMIN] = true,
	[Permissions.RANK_SUPERADMIN] = true
}

-- A holds port that answers from a set of privilege names.
local function Holding (...)
	local held = {}
	for _, name in ipairs ({ ... }) do held [name] = true end
	return function (name)
		if held [name] then return true end
		return false, REFUSED
	end
end

local function Facts (over)
	local facts = { mode = PlayMode.GAMEPLAY }
	for k, v in pairs (over or {}) do facts [k] = v end
	return facts
end

T.test ("each of Wetsands' own privileges is listed once, with a known default rank and a description", function ()
	T.eq (#Permissions.PRIVILEGES, #OWN, "Permissions.PRIVILEGES lists Wetsands' own")
	local seen = {}
	for _, p in ipairs (Permissions.PRIVILEGES) do
		T.eq (seen [p.name], nil, "listed once: " .. p.name)
		seen [p.name] = true
		T.eq (RANKS [p.rank],                                          true, "a known rank: " .. p.name)
		T.eq (type (p.description) == "string" and #p.description > 0, true, "described: " .. p.name)
	end
	for _, name in ipairs (OWN) do T.eq (seen [name], true, "listed: " .. tostring (name)) end
	for _, name in ipairs (SANDCASTLES) do T.eq (seen [name], nil, "Sandcastle's own to register: " .. tostring (name)) end
end)

T.test ("every privilege is named sandcastle_<domain><PermissionInPascalCase>, no two alike", function ()
	local seen = {}
	for _, list in ipairs ({ OWN, SANDCASTLES }) do
		for _, name in ipairs (list) do
			T.eq (name:match (NAME) ~= nil, true, name)
			T.eq (seen [name],              nil,  "one name, one privilege: " .. name)
			seen [name] = true
		end
	end
end)

T.test ("the superadmin toggles default to superadmins, the rest to admins", function ()
	for _, p in ipairs (Permissions.PRIVILEGES) do
		local superOnly = p.name == Permissions.ECONOMY or p.name == Permissions.GAMEPLAY or p.name == Permissions.NPC_DEBUG
		T.eq (p.rank, superOnly and Permissions.RANK_SUPERADMIN or Permissions.RANK_ADMIN, p.name)
	end
end)

T.test ("a held privilege is allowed; one not held is refused, for the reason its refusal gave", function ()
	for _, list in ipairs ({ OWN, SANDCASTLES }) do
		for _, name in ipairs (list) do
			if name ~= Permissions.SPAWN then
				T.eq (Permissions.Allows (name, Holding (name), Facts ()), true, name)
				local ok, why = Permissions.Allows (name, Holding (), Facts ({ mode = PlayMode.SANDBOX }))
				T.eq (ok,  false,   name)
				T.eq (why, REFUSED, name)
			end
		end
	end
end)

T.test ("everyone spawns in Sandbox mode; in Gameplay mode only holders do", function ()
	T.eq (Permissions.Allows (Permissions.SPAWN, Holding (), Facts ({ mode = PlayMode.SANDBOX })), true)
	for _, mode in ipairs ({ PlayMode.GAMEPLAY, PlayMode.AIWAR, PlayMode.ARENA }) do
		T.eq (Permissions.Allows (Permissions.SPAWN, Holding (), Facts ({ mode = mode })),                  false, mode)
		T.eq (Permissions.Allows (Permissions.SPAWN, Holding (Permissions.SPAWN), Facts ({ mode = mode })), true,  mode)
	end
end)

T.test ("building is held-only in every mode", function ()
	T.eq (Permissions.Allows (Permissions.BUILD, Holding (), Facts ({ mode = PlayMode.SANDBOX })), false)
	T.eq (Permissions.Allows (Permissions.BUILD, Holding (Permissions.BUILD), Facts ({ mode = PlayMode.SANDBOX })), true)
end)

T.test ("asking about an unknown privilege is our bug, not a refusal", function ()
	T.eq (pcall (Permissions.Allows, "sandcastle_testNonsense", Holding (), Facts ()), false)
end)

T.finish ()
