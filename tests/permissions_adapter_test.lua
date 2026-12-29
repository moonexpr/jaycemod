-- sh_permissions.lua: registers Wetsands' own privileges through Sandcastle's privileges library,
-- beside the ones Sandcastle registered itself, and answers WS.Can(ply, privilege) with the admin
-- mod's answer (CAMI's, asked at once) under games.system.permissions. Run against a fake admin
-- mod and fake replicated state.
local T = dofile ("tests/harness.lua")
local FakeCami = dofile ("tests/fake_cami.lua")
local Permissions = system.permissions
local PlayMode = system.play_mode

local NAME = "^sandcastle_[a-z]+[A-Z][A-Za-z0-9]*$"

local function Load (state)
	local cami = FakeCami.New ()
	local convars = {}
	local library = FakeCami.LoadPrivileges (cami, state, convars)
	local env = setmetatable (
		{
			WS =
			{
				require = T.require,
				Active = function () return state.roundsActive end,
				GameplayStopped = function () return state.gameplayStopped end,
				Match = system.match.New (function () end)
			},
			CreateConVar = FakeCami.ConVars (state, convars),
			GetGlobal2Bool = function (name, default)
				if name == "ws_round_arena" then return state.arena end
				return default
			end,
			IsValid = function (v) return v ~= nil end
		}, { __index = _G })
	setfenv (assert (loadfile ("addons/sandcastle/gamemodes/wetsands/gamemode/sh_permissions.lua")), env) ()
	return env.WS, cami, convars, library
end

local function State (over)
	local s =
	{
		roundsActive = true,
		gameplayStopped = false,
		aiwar = false,
		arena = false
	}
	for k, v in pairs (over or {}) do s [k] = v end
	return s
end

local function Ply (...)
	return FakeCami.Player ({ ... })
end

T.test ("Wetsands' privileges reach CAMI at their default ranks, beside Sandcastle's own, each once", function ()
	local _, cami, _, library = Load (State ())
	for _, p in ipairs (Permissions.PRIVILEGES) do
		T.eq (cami.registered [p.name] ~= nil,      true,          p.name)
		T.eq (cami.registered [p.name].MinAccess,   p.rank,        p.name)
		T.eq (cami.registered [p.name].Description, p.description, p.name)
	end
	T.eq (#cami.order, #library.GetAll (), "CAMI holds what the library lists")
	local seen = {}
	for _, name in ipairs (cami.order) do
		T.eq (name:match (NAME) ~= nil, true, name .. " is named sandcastle_<domain><Permission>")
		T.eq (seen [name],              nil,  "registered once: " .. name)
		seen [name] = true
	end
	T.eq (#cami.order, 12, "the twelve of main, none lost")
end)

T.test ("what Wetsands calls Sandcastle's four privileges are the names Sandcastle registered", function ()
	local _, cami, _, library = Load (State ())
	T.eq (Permissions.TAMPER,  library.TAMPER)
	T.eq (Permissions.ROUND,   library.ROUND)
	T.eq (Permissions.MATCH,   library.MATCH)
	T.eq (Permissions.PLAYERS, library.PLAYERS)
	for _, name in ipairs ({ Permissions.TAMPER, Permissions.ROUND, Permissions.MATCH, Permissions.PLAYERS }) do
		T.eq (cami.registered [name] ~= nil, true, name)
	end
end)

T.test ("WS.Can asks CAMI synchronously, for the privilege named", function ()
	local W, cami = Load (State ())
	T.eq (W.Can (Ply (Permissions.MATCH), Permissions.MATCH), true)
	T.eq (W.Can (Ply (), Permissions.MATCH),                  false)
	T.eq (cami.asked [1].name,                                Permissions.MATCH)
	T.eq (cami.asked [1].callback, nil, "no callback: CAMI answers at once")
end)

T.test ("WS.Can is the admin mod's answer for every privilege, never an admin's rank", function ()
	local W, _, _, library = Load (State ())
	for _, privilege in ipairs (library.GetAll ()) do
		local name = privilege.name
		T.eq (W.Can (FakeCami.Player ({}, "superadmin"), name), false, "a superadmin not given " .. name)
		T.eq (W.Can (Ply (name), name),                         true,  "a plain player given " .. name)
	end
end)

T.test ("the server console may do anything", function ()
	local W, cami = Load (State ())
	T.eq (W.Can (nil, Permissions.ECONOMY), true)
	T.eq (#cami.asked, 0, "nothing to ask an admin mod about")
end)

T.test ("mp_tampering_enabled 0 refuses tampering to every player, superadmins too", function ()
	local state = State ({ mp_tampering_enabled = false })
	local W, _, convars = Load (state)
	T.eq (convars.mp_tampering_enabled ~= nil, true, "the switch is a convar")
	T.eq (W.Can (Ply (Permissions.TAMPER), Permissions.TAMPER), false, "an admin")
	T.eq (W.Can (Ply (Permissions.TAMPER, Permissions.GAMEPLAY), Permissions.TAMPER), false, "a superadmin")
	T.eq (W.Can (nil, Permissions.TAMPER), true, "the server console")
	T.eq (W.Can (Ply (Permissions.ROUND), Permissions.ROUND), false, "the round's controls with it")
	T.eq (W.Can (Ply (Permissions.PLAYERS), Permissions.PLAYERS), false, "the players' with it")
	T.eq (W.Can (Ply (Permissions.MATCH), Permissions.MATCH), true, "the match's are not the switch's")
	state.mp_tampering_enabled = true
	T.eq (W.Can (Ply (Permissions.TAMPER), Permissions.TAMPER), true)
end)

T.test ("a broken AI war leaves the play mode and permissions standing", function ()
	local state = State ({ roundsActive = true })
	local W = Load (state)
	T.eq (W.PlayMode (), PlayMode.GAMEPLAY, "no AI war subscribed: it failed to load")
	W.Match:Subscribe (PlayMode.AIWAR, function () error ("no war", 0) end)
	T.eq (W.PlayMode (), PlayMode.GAMEPLAY, "subscribed and breaking")
	T.eq (W.Can (Ply (), Permissions.SPAWN), false)
end)

T.test ("WS.PlayMode reads the replicated state; everyone spawns in Sandbox mode", function ()
	local state = State ({ roundsActive = false })
	local W = Load (state)
	T.eq (W.PlayMode (),                     PlayMode.SANDBOX)
	T.eq (W.Can (Ply (), Permissions.SPAWN), true)
	state.roundsActive = true
	T.eq (W.PlayMode (),                     PlayMode.GAMEPLAY)
	T.eq (W.Can (Ply (), Permissions.SPAWN), false)
	W.Match:Subscribe (PlayMode.AIWAR, function () return state.aiwar end)
	state.aiwar = true
	T.eq (W.PlayMode (), PlayMode.AIWAR)
	state.aiwar, state.arena = false, true
	T.eq (W.PlayMode (), PlayMode.ARENA)
end)

T.finish ()
