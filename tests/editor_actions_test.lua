-- The editors' and admins' right-click entries (Sandcastle's tampering.lua and editor_actions.lua,
-- the Game Rules and Round Timer editors' own): each is for holders of its privilege, the
-- tampering privilege unless it names another, as the admin mod answers through CAMI
-- (privileges). A client hides what its player may not do and the server refuses it; being an
-- admin is not holding a privilege; mp_tampering_enabled 0 refuses tampering to everyone; and a
-- console command asks the same privilege as the right-click entry doing the same thing. Run
-- against a fake admin mod, fake properties, events and editors.
local T = dofile ("tests/harness.lua")
local FakeCami = dofile ("tests/fake_cami.lua")

local SANDCASTLE = "addons/sandcastle/gamemodes/sandcastle/"
local RED = TEAM_RED

-- A table whose every method is recorded in calls as it is called, and answers true.
local function Recorder (calls, answers)
	return setmetatable ({}, { __index = function (_, method)
		return function ()
			calls [#calls + 1] = method
			if answers and answers [method] ~= nil then return answers [method] end
			return true
		end
	end })
end

local function Proxy (kind)
	local proxy = { target = {} }
	function proxy:GetClass () return "ws_proxy" end
	function proxy:GetKind () return kind end
	function proxy:GetTarget () return self.target end
	function proxy:GetNW2Entity () return nil end
	function proxy:GetParent () return nil end
	function proxy:GetChildren () return {} end
	return proxy
end

local function Editor (class)
	local editor = {}
	function editor:GetClass () return class end
	function editor:GetNW2Entity () return nil end
	function editor:GetParent () return nil end
	function editor:GetChildren () return {} end
	function editor:GetTimeStep () return 60 end
	function editor:GetRoundTime () return 300 end
	return editor
end

-- The things an editor action shows on: a cart, a control point, the two editors.
local function Things ()
	return { Proxy ("cart"), Proxy ("point"), Editor ("edit_gamerules"), Editor ("edit_roundtimer") }
end

-- Sandcastle as it loads the right-click entries, and with opts.wetsands the commands of
-- Wetsands' Match Control beside them, over one admin mod. s.calls is what reached the editors,
-- the capture part and the rounds; s.effects what was done to a player.
local function Load (opts)
	opts = opts or {}
	local s =
	{
		state = opts.state or {},
		added = {},
		listeners = {},
		commands = {},
		calls = {},
		logged = {},
		effects = {},
		received = {}
	}
	s.cami = FakeCami.New ()
	s.P = FakeCami.LoadPrivileges (s.cami, s.state)
	local gm = { Include = function () return { SetPlayerTeam = function () s.effects [#s.effects + 1] = "team" end } end }
	local env = setmetatable (
		{
			SERVER = true,
			GM = gm,
			GAMEMODE = gm,
			ENT = {},
			AddCSLuaFile = function () end,
			DEFINE_BASECLASS = function () end,
			CreateConVar = FakeCami.ConVars (s.state),
			game_events =
			{
				Fire = function () end,
				Accept = function () end,
				Listen = function (name, _, fn) s.listeners [name] = fn end
			},
			gameplay_system =
			{
				Editors = Recorder (s.calls, { TimeLeft = 0, Paused = false }),
				Capture = Recorder (s.calls),
				Rounds = Recorder (s.calls),
				Tampering = { Log = function (_, name) s.logged [#s.logged + 1] = name end }
			},
			properties = { Add = function (name, def) s.added [name] = def end },
			net =
			{
				ReadEntity = function () return s.received.ent end,
				ReadInt = function () return s.received.value end
			},
			ents = { FindByClass = function () return { {} } end },
			concommand = { Add = function (name, fn) s.commands [name] = fn end },
			hook = { Add = function () end, Run = function () end },
			IsValid = function (v) return v ~= nil end,
			isfunction = function (v) return type (v) == "function" end,
			isstring = function (v) return type (v) == "string" end,
			isnumber = function (v) return type (v) == "number" end,
			GetGlobal2Bool = function (_, default) return default end,
			print = function () end
		}, { __index = _G })
	local function Run (path) setfenv (assert (loadfile (path)), env) () end
	Run (SANDCASTLE .. "gamemode/tampering.lua")
	if opts.actions ~= false then
		Run (SANDCASTLE .. "gamemode/editor_actions.lua")
		Run (SANDCASTLE .. "entities/entities/edit_gamerules.lua")
		Run (SANDCASTLE .. "entities/entities/edit_roundtimer.lua")
	end
	if opts.wetsands then
		env.WS =
		{
			require = T.require,
			Active = function () return true end,
			GameplayStopped = function () return false end,
			Match = system.match.New (function () end),
			State = function () return GR_STATE_RND_RUNNING end,
			STATE = { GAME_OVER = GR_STATE_GAME_OVER },
			TeamOf = function () return RED end,
			Respawn = function () s.calls [#s.calls + 1] = "Respawn" end,
			TEAM_RED = TEAM_RED,
			TEAM_BLUE = TEAM_BLUE,
			TEAM_UNASSIGNED = TF_TEAM_UNASSIGNED,
			TEAM_SPECTATOR = TF_TEAM_SPECTATOR
		}
		env.player = { Iterator = function () return function () end end }
		Run (T.ROOT .. "sh_permissions.lua")
		Run (T.ROOT .. "sv_match_control.lua")
	end
	s.properties = env.properties

	-- The thing an editor action shows on, to one who holds everything.
	function s.ThingOf (name)
		local everything = {}
		for _, privilege in ipairs (s.P.GetAll ()) do everything [#everything + 1] = privilege.name end
		local holder = FakeCami.Player (everything)
		for _, thing in ipairs (Things ()) do
			if s.added [name]:Filter (thing, holder) then return thing end
		end
	end

	-- An editor action's choice as it reaches the server from ply's client.
	function s.Receive (name, ply, ent, value)
		s.received = { ent = ent, value = value or RED }
		s.added [name]:Receive (0, ply)
	end

	-- An admin action's choice as it reaches the server.
	function s.Use (name, ply, target, value)
		s.listeners.sand_admin_action ({ name = name, target = target, value = value or RED }, ply)
	end

	function s.Command (name, ply, ...) s.commands [name] (ply, name, { ... }) end

	-- The privileges CAMI was asked about since the last call.
	function s.Asked ()
		local names = {}
		for _, ask in ipairs (s.cami.asked) do names [#names + 1] = ask.name end
		s.cami.asked = {}
		return table.concat (names, ",")
	end

	return s
end

-- Another player, alive, whom an admin's options act on.
local function Target (s)
	local target = FakeCami.Player ({})
	function target:Alive () return true end
	function target:GetPos () return 0 end
	function target:GetForward () return 1 end
	function target:SetPos () s.effects [#s.effects + 1] = "moved" end
	function target:Spawn () s.effects [#s.effects + 1] = "spawned" end
	function target:Kill () s.effects [#s.effects + 1] = "killed" end
	return target
end

local function Actor (s, held, rank)
	local actor = FakeCami.Player (held, rank)
	function actor:GetPos () return 0 end
	function actor:GetForward () return 1 end
	function actor:SetPos () s.effects [#s.effects + 1] = "moved" end
	return actor
end

local EDITOR_ACTIONS =
{
	"sand_retract_cart", "sand_advance_cart", "sand_point_owner", "sand_point_team", "sand_point_lock",
	"sand_reset_round", "sand_map_respawn", "sand_add_team_time", "sand_remove_time", "sand_set_round_time"
}
local PLAYER_ACTIONS =
{
	"sand_admin_bring", "sand_admin_goto", "sand_admin_respawn", "sand_admin_slay", "sand_admin_team"
}

local function Ent (class, cart) return { GetClass = function () return class end, cart = cart } end

T.test ("an action needs the tampering privilege unless it names another", function ()
	local s = Load ({ actions = false })
	local P = s.P
	s.properties.AddEditorAction ("tamper", { class = "edit_roundtimer", run = function () end })
	s.properties.AddEditorAction ("round",  { class = "edit_gamerules", privilege = P.ROUND, run = function () end })
	local tamperOnly, roundOnly = FakeCami.Player ({ P.TAMPER }), FakeCami.Player ({ P.ROUND })
	T.eq (s.added.tamper:Filter (Ent ("edit_roundtimer"), tamperOnly), true)
	T.eq (s.added.tamper:Filter (Ent ("edit_roundtimer"), roundOnly),  false)
	T.eq (s.added.round:Filter (Ent ("edit_gamerules"), roundOnly),    true)
	T.eq (s.added.round:Filter (Ent ("edit_gamerules"), tamperOnly),   false)
end)

T.test ("an action on a class shows on that class's entities, for holders", function ()
	local s = Load ({ actions = false })
	s.properties.AddEditorAction ("a", { class = "edit_gamerules", run = function () end })
	local holder = FakeCami.Player ({ s.P.TAMPER })
	T.eq (s.added.a:Filter (Ent ("edit_gamerules"), holder), true)
	T.eq (s.added.a:Filter (Ent ("prop_physics"), holder),                 false, "another class")
	T.eq (s.added.a:Filter (Ent ("edit_gamerules"), FakeCami.Player ({})), false, "not a holder")
end)

T.test ("an action with match shows on whatever it accepts, for holders", function ()
	local s = Load ({ actions = false })
	s.properties.AddEditorAction ("b", { match = function (ent) return ent.cart end, run = function () end })
	local holder = FakeCami.Player ({ s.P.TAMPER })
	T.eq (s.added.b:Filter (Ent ("prop_dynamic", true), holder),               true,  "a cart")
	T.eq (s.added.b:Filter (Ent ("prop_dynamic", false), holder),              false, "not a cart")
	T.eq (s.added.b:Filter (Ent ("prop_dynamic", true), FakeCami.Player ({})), false, "not a holder")
end)

T.test ("every editor action is hidden from, and refused by the server to, an admin without its privilege", function ()
	for _, name in ipairs (EDITOR_ACTIONS) do
		local s = Load ()
		local thing = s.ThingOf (name)
		T.eq (thing ~= nil, true, name .. " shows on something, to one who holds everything")
		for _, rank in ipairs ({ "admin", "superadmin" }) do
			local admin = FakeCami.Player ({}, rank)
			T.eq (s.added [name]:Filter (thing, admin), false, name .. " hidden from a " .. rank)
			s.Receive (name, admin, thing)
			T.eq (#s.calls,    0, name .. " refused to a " .. rank)
			T.eq (#s.logged,   0, name)
			T.eq (#admin.said, 0, name)
		end
	end
end)

T.test ("every editor action runs for a plain player the admin mod gave its privilege, and is logged", function ()
	for _, name in ipairs (EDITOR_ACTIONS) do
		local s = Load ()
		local thing = s.ThingOf (name)
		s.Asked ()
		s.added [name]:Filter (thing, FakeCami.Player ({}))
		local privilege = s.Asked ()
		local holder = FakeCami.Player ({ privilege })
		T.eq (s.added [name]:Filter (thing, holder), true, name .. " shows to a holder of " .. privilege)
		s.Receive (name, holder, thing)
		T.eq (#s.calls,     1,    name .. " ran")
		T.eq (s.logged [1], name, "logged")
		T.eq (#holder.said, 1,    name .. " told its player")
	end
end)

T.test ("resetting the round is the round privilege's, every other editor action tampering's", function ()
	local s = Load ()
	for _, name in ipairs (EDITOR_ACTIONS) do
		local thing = s.ThingOf (name)
		s.Asked ()
		s.added [name]:Filter (thing, FakeCami.Player ({}))
		T.eq (s.Asked (), name == "sand_reset_round" and s.P.ROUND or s.P.TAMPER, name)
	end
end)

T.test ("mp_tampering_enabled 0 hides and refuses every editor action, to those who hold everything too", function ()
	for _, name in ipairs (EDITOR_ACTIONS) do
		local s = Load ()
		local P = s.P
		local thing = s.ThingOf (name)
		local holder = FakeCami.Player ({ P.TAMPER, P.ROUND, P.MATCH, P.PLAYERS }, "superadmin")
		s.state.mp_tampering_enabled = false
		T.eq (s.added [name]:Filter (thing, holder), false, name)
		s.Receive (name, holder, thing)
		T.eq (#s.calls, 0, name .. " on the server")
	end
end)

T.test ("Bring, Go To, Respawn, Slay and Switch Team are the players privilege's, on the server too", function ()
	for _, name in ipairs (PLAYER_ACTIONS) do
		local s = Load ()
		local P = s.P
		local target = Target (s)
		for _, rank in ipairs ({ "admin", "superadmin" }) do
			local admin = Actor (s, { P.TAMPER, P.ROUND, P.MATCH }, rank)
			T.eq (s.added [name]:Filter (target, admin), false, name .. " hidden from a " .. rank .. " without it")
			s.Use (name, admin, target)
			T.eq (#s.effects, 0, name .. " refused to a " .. rank .. " without it")
			T.eq (#s.logged,  0, name)
		end
		local holder = Actor (s, { P.PLAYERS })
		T.eq (s.added [name]:Filter (target, holder), true, name .. " shows to a holder")
		s.Use (name, holder, target)
		T.eq (#s.effects,   1,    name .. " ran for a plain player given the privilege")
		T.eq (s.logged [1], name, "logged")
	end
end)

T.test ("an admin action asks the privilege it names, and the server checks its filter again", function ()
	local s = Load ({ actions = false })
	local P = s.P
	local ran = 0
	s.properties.AddAdminAction ("sand_test_match",
		{
			label = "Test",
			privilege = P.MATCH,
			filter = function (ent) return ent.accepted == true end,
			run = function () ran = ran + 1 end
		}
	)
	local matchOnly, playersOnly = FakeCami.Player ({ P.MATCH }), FakeCami.Player ({ P.PLAYERS }, "superadmin")
	local accepted, other = { accepted = true }, {}
	T.eq (s.added.sand_test_match:Filter (accepted, matchOnly),   true)
	T.eq (s.added.sand_test_match:Filter (accepted, playersOnly), false)
	s.Use ("sand_test_match", playersOnly, accepted)
	T.eq (ran, 0, "another privilege's holder")
	s.Use ("sand_test_match", matchOnly, other)
	T.eq (ran, 0, "what its filter refuses")
	s.Use ("sand_test_match", matchOnly, accepted)
	T.eq (ran, 1)
	s.Use ("sand_test_nonsense", matchOnly, accepted)
	T.eq (ran, 1, "an unknown action")
end)

T.test ("switching tampering off takes the players' options from their holders too", function ()
	for _, name in ipairs (PLAYER_ACTIONS) do
		local s = Load ({ state = { mp_tampering_enabled = false } })
		local target, holder = Target (s), Actor (s, { s.P.TAMPER, s.P.ROUND, s.P.MATCH, s.P.PLAYERS }, "superadmin")
		T.eq (s.added [name]:Filter (target, holder), false, name .. " hidden")
		s.Use (name, holder, target)
		T.eq (#s.effects, 0, name .. " refused on the server")
		s.state.mp_tampering_enabled = true
		s.Use (name, holder, target)
		T.eq (#s.effects > 0, true, name .. " runs again once switched back on")
	end
end)

-- A console command and the right-click entry that does the same thing.
local SAME =
{
	{ command = "mp_cart_advance", action = "sand_advance_cart" },
	{ command = "mp_cart_retract", action = "sand_retract_cart" },
	{ command = "mp_respawn_maptimes", action = "sand_map_respawn" },
	{ command = "mp_round_timer_add", args = { "60" }, action = "sand_add_team_time" },
	{ command = "mp_round_restart", action = "sand_reset_round" }
}

T.test ("a console command asks the admin mod for the same privilege as its right-click entry", function ()
	for _, same in ipairs (SAME) do
		local s = Load ({ wetsands = true })
		local thing = s.ThingOf (same.action)
		local admin = FakeCami.Player ({}, "superadmin")
		s.Asked ()
		s.Command (same.command, admin, unpack (same.args or {}))
		local byCommand = s.Asked ()
		s.Receive (same.action, admin, thing)
		local byAction = s.Asked ()
		T.eq (byCommand ~= "", true,      same.command .. " asks the admin mod")
		T.eq (byAction,        byCommand, same.action .. " asks what " .. same.command .. " asks")
		T.eq (#s.calls,        0,         "both refused to a superadmin who holds neither")

		local holder = FakeCami.Player ({ byCommand })
		s.Command (same.command, holder, unpack (same.args or {}))
		local afterCommand = #s.calls
		T.eq (afterCommand > 0, true, same.command .. " runs for its holder")
		s.Receive (same.action, holder, thing)
		T.eq (#s.calls > afterCommand, true, same.action .. " runs for the same holder")
	end
end)

T.test ("mp_tampering_enabled 0 refuses a command and its right-click entry alike", function ()
	for _, same in ipairs (SAME) do
		local s = Load ({ wetsands = true })
		local P = s.P
		local thing = s.ThingOf (same.action)
		local holder = FakeCami.Player ({ P.TAMPER, P.ROUND, P.MATCH, P.PLAYERS }, "superadmin")
		s.state.mp_tampering_enabled = false
		s.Command (same.command, holder, unpack (same.args or {}))
		local afterCommand = #s.calls
		s.Receive (same.action, holder, thing)
		T.eq (afterCommand,            0,     same.command)
		T.eq (#s.calls > afterCommand, false, same.action)
	end
end)

T.test ("the Game Rules Editor no longer moves carts: right-click the cart", function ()
	local s = Load ()
	local rules = Editor ("edit_gamerules")
	local holder = FakeCami.Player ({ s.P.TAMPER, s.P.ROUND })
	T.eq (s.added.sand_retract_cart:Filter (rules, holder), false)
	T.eq (s.added.sand_advance_cart:Filter (rules, holder), false)
	T.eq (s.added.sand_reset_round:Filter (rules, holder), true, "its other actions stay")
end)

-- A value that answers any index and any call with itself: what a file's load reads of GMod and
-- never uses in these tests.
local Inert = setmetatable ({}, { __call = function (self) return self end })
getmetatable (Inert).__index = function () return Inert end

-- A Sandcastle file run over the privileges library, everything else of GMod inert.
local function LoadOverPrivileges (path, over)
	local s = { cami = FakeCami.New (), commands = {} }
	s.P = FakeCami.LoadPrivileges (s.cami)
	local env = { SERVER = true, IsValid = function (v) return v ~= nil end }
	env.concommand = { Add = function (name, fn) s.commands [name] = fn end }
	for k, v in pairs (over or {}) do env [k] = v end
	setmetatable (env, { __index = function (_, name)
		local value = _G [name]
		if value == nil then return Inert end
		return value
	end })
	s.result = setfenv (assert (loadfile (SANDCASTLE .. path)), env) ()
	return s
end

T.test ("Begin Game is the match privilege's, not an admin's", function ()
	local requested = 0
	local s = LoadOverPrivileges ("gamemode/gameplay/match_start.lua")
	s.result.Request = function () requested = requested + 1 end
	local super = FakeCami.Player ({ s.P.TAMPER, s.P.ROUND, s.P.PLAYERS }, "superadmin")
	s.commands.mp_gameplay_begin (super)
	T.eq (requested, 0, "refused to a superadmin without it")
	T.eq (super.said [1], "Gameplay: you may not do that")
	local holder = FakeCami.Player ({ s.P.MATCH })
	s.commands.mp_gameplay_begin (holder)
	T.eq (requested, 1, "a plain player given it")
	T.eq (#holder.said, 0)
	s.commands.mp_gameplay_begin (nil)
	T.eq (requested, 2, "the server's console")
end)

T.test ("forcing a round's win on Sandcastle is the match privilege's, not an admin's", function ()
	local s = LoadOverPrivileges ("gamemode/includes/round_host.lua")
	local Host = s.result
	T.eq (Host.MayForceWin (FakeCami.Player ({ s.P.TAMPER, s.P.ROUND }, "superadmin")), false)
	T.eq (Host.MayForceWin (FakeCami.Player ({ s.P.MATCH })),                           true)
	T.eq (Host.MayForceWin (nil), true, "the server's console")
end)

T.finish ()
