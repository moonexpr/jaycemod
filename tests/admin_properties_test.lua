-- sh_admin_properties.lua: admins' C-click options on players. Each
-- shows only on what its filter accepts, to holders of the players privilege
-- as the admin mod answers (CAMI), and the server checks both again before
-- running it. Run against a fake admin mod, fake properties, events and players.
local T = dofile ("tests/harness.lua")
local FakeCami = dofile ("tests/fake_cami.lua")
local Permissions = system.permissions

local function Player (name, held, rank)
	local p =
	{
		name = name,
		held = held or {},
		alive = true,
		said = {}
	}
	function p:IsAdmin () return rank == "admin" or rank == "superadmin" end
	function p:IsSuperAdmin () return rank == "superadmin" end
	function p:Nick () return self.name end
	function p:IsPlayer () return true end
	function p:Alive () return self.alive end
	function p:ChatPrint (text) self.said [#self.said + 1] = text end
	function p:Kill () self.alive = false end
	return p
end

local function Load ()
	local s =
	{
		added = {},
		listeners = {},
		actions = {},
		logged = {}
	}
	local gm = {}
	-- Sandcastle's admin action (sv_players_menu.lua), which the options run
	function gm:AdminPlayerAction (ply, target, action, value)
		s.actions [#s.actions + 1] = { ply = ply, target = target, action = action, value = value }
	end
	FakeCami.LoadPrivileges (FakeCami.New ())
	local env = setmetatable (
		{
			SERVER = true,
			GM = gm,
			GAMEMODE = gm,
			WS =
			{
				require = T.require,
				ADMIN_GRANT = 2
			},
			include = T.Include,
			CreateConVar = function () return { GetInt = function () return 2 end } end,
			game_events =
			{
				Fire = function () end,
				Accept = function () end,
				Listen = function (name, _, fn) s.listeners [name] = fn end
			},
			gameplay_system =
			{
				Tampering = { Log = function (ply, name) s.logged [#s.logged + 1] = name end }
			},
			properties = { Add = function (name, def) s.added [name] = def end },
			IsValid = function (v) return v ~= nil end,
			isfunction = function (v) return type (v) == "function" end,
			isstring = function (v) return type (v) == "string" end,
			isnumber = function (v) return type (v) == "number" end,
			print = function () end
		}, { __index = _G })
	-- properties.AddAdminAction is Sandcastle's (tampering.lua), which Wetsands' options are added through
	setfenv (assert (loadfile ("addons/sandcastle/gamemodes/sandcastle/gamemode/tampering.lua")), env) ()
	setfenv (assert (loadfile ("addons/sandcastle/gamemodes/wetsands/gamemode/sh_admin_properties.lua")), env) ()
	function s.Use (name, ply, target, value)
		s.listeners.sand_admin_action ({ name = name, target = target, value = value or 0 }, ply)
	end
	return s
end

T.test ("an admin's options show on another player, never on themself", function ()
	local s = Load ()
	local admin, bob = Player ("Admin", { [Permissions.PLAYERS] = true }), Player ("Bob")
	for _, name in ipairs ({ "sand_admin_kick", "sand_admin_ban" }) do
		T.eq (s.added [name]:Filter (bob, admin),   true,  name)
		T.eq (s.added [name]:Filter (admin, admin), false, name .. " on themself")
	end
end)

T.test ("a player without the players privilege sees none of them", function ()
	local s = Load ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	for name, def in pairs (s.added) do T.eq (def:Filter (bob, alice), false, name) end
end)

T.test ("an admin the admin mod gave no players privilege sees none, and the server refuses each", function ()
	local s = Load ()
	local bob = Player ("Bob")
	for _, rank in ipairs ({ "admin", "superadmin" }) do
		local admin = Player ("Admin", { [Permissions.TAMPER] = true, [Permissions.MATCH] = true }, rank)
		for name, def in pairs (s.added) do
			T.eq (def:Filter (bob, admin), false, name .. " hidden from a " .. rank)
			s.Use (name, admin, bob)
		end
	end
	T.eq (#s.actions, 0, "nothing ran")
	T.eq (#s.logged, 0)
end)

T.test ("the server runs an option only for a holder, on what its filter accepts", function ()
	local s = Load ()
	local alice, admin, bob = Player ("Alice"), Player ("Admin", { [Permissions.PLAYERS] = true }), Player ("Bob")
	s.Use ("sand_admin_kick", alice, bob)
	T.eq (#s.actions, 0, "refused to a player")
	s.Use ("sand_admin_kick", admin, bob)
	T.eq (#s.actions, 1, "an admin kicks")
	s.Use ("sand_admin_kick", admin, admin)
	T.eq (#s.actions, 1, "never themself")
end)

T.test ("kick, ban and give go through the scoreboard menu's checked action", function ()
	local s = Load ()
	local admin, bob = Player ("Admin", { [Permissions.PLAYERS] = true }), Player ("Bob")
	s.Use ("sand_admin_kick", admin, bob)
	s.Use ("sand_admin_ban",  admin, bob, 2)
	s.Use ("sand_admin_give", admin, bob, 100)
	T.eq (#s.actions,           3)
	T.eq (s.actions [1].action, 0)
	T.eq (s.actions [2].action, 1)
	T.eq (s.actions [2].value,  2)
	T.eq (s.actions [3].action, 2)
	T.eq (s.actions [3].value,  100)
end)

T.test ("an unknown option is ignored", function ()
	local s = Load ()
	local admin = Player ("Admin", { [Permissions.PLAYERS] = true })
	s.Use ("sand_admin_nonsense", admin, Player ("Bob"))
	T.eq (#admin.said, 0)
end)

T.finish ()
