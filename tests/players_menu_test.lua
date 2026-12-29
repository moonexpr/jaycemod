-- The scoreboard player menu's requests on the server: Sandcastle's sv_players_menu.lua (reports
-- go to its reports library and, at the count, start a kick vote through the vote controller's
-- StartKick; kicks and bans need the players privilege) and Wetsands' sv_players_menu.lua (money
-- moves through WS.TransferMoney, an admin's grant is its own admin action). Answers are messages
-- (Sandcastle's phrases), read here as Phrases.Describe writes them. Run against fake events,
-- players and economy.
local T = dofile ("tests/harness.lua")
local Reports = T.GAMEMODE:Include ("reports")
local Said = T.GAMEMODE:Include ("phrases").Describe
local Economy = gameplay.economy
local Transaction = transaction

local PLAYERS = "sandcastle_playersManage"
local ADMIN_KICK, ADMIN_BAN, ADMIN_GRANT = 0, 1, 2

local function Player (name, held)
	local p =
	{
		name = name,
		held = held or {},
		said = {}
	}
	function p:Nick () return self.name end
	function p:IsPlayer () return true end
	return p
end

local SANDCASTLE = "addons/sandcastle/gamemodes/sandcastle/gamemode/"
local WETSANDS = "addons/sandcastle/gamemodes/wetsands/gamemode/"

local function Load (players, configured)
	local s =
	{
		listeners = {},
		accepted = {},
		hooks = {},
		reached = {},
		kicked = {},
		banned = {},
		moved = {},
		granted = {}
	}
	local controller =
	{
		StartKick = function (_, target, reason)
			s.reached [#s.reached + 1] = { target, reason }
			return true
		end
	}
	local GM = { VoteController = function () return controller end }
	for _, p in ipairs (players) do
		function p:Kick (reason) s.kicked [#s.kicked + 1] = { ply = self, reason = reason } end
		function p:Ban (minutes, kick) s.banned [#s.banned + 1] = { ply = self, minutes = minutes, kick = kick } end
	end
	local env = setmetatable (
		{
			GM = GM,
			include = T.Include,
			WS =
			{
				TransferMoney = function (from, to, amount)
					if amount > 100 then Transaction.Refuse (Economy.INSUFFICIENT_FUNDS, "too much") end
					s.moved [#s.moved + 1] = { from = from, to = to, amount = amount }
				end,
				GrantMoney = function (ent, amount) s.granted [#s.granted + 1] = { ent = ent, amount = amount } end
			},
			game_events =
			{
				Accept = function (name, rate) s.accepted [name] = rate end,
				Listen = function (name, _, fn) s.listeners [name] = fn end,
				Fire = function (name, fields, options)
					assert (name == "sand_players_menu_said", name)
					local ply = options.to
					ply.said [#ply.said + 1] = fields
				end
			},
			privileges =
			{
				PLAYERS = PLAYERS,
				HasAccess = function (ply, name) return ply.held [name] == true end
			},
			IsValid = function (v) return v ~= nil end,
			isnumber = function (v) return type (v) == "number" end,
			hook = { Add = function (name, _, fn) s.hooks [name] = fn end },
			player = { GetCount = function () return #players end },
			GetConVar = function (name)
				assert (name == "mp_reports_kick_count", name)
				return { GetInt = function () return configured end }
			end,
			print = function () end
		}, { __index = _G })
	setfenv (assert (loadfile (SANDCASTLE .. "sv_players_menu.lua")), env) ()
	setfenv (assert (loadfile (WETSANDS .. "sh_players_menu.lua")), env) ()
	-- Wetsands on Sandcastle, as GM:Derive makes it
	env.GM = setmetatable ({ BaseClass = GM }, { __index = GM })
	setfenv (assert (loadfile (WETSANDS .. "sv_players_menu.lua")), env) ()
	env.GAMEMODE = env.GM
	s.GAMEMODE = env.GM
	return s
end

local function IndexOf (reason)
	for i, r in ipairs (Reports.REASONS) do
		if r == reason then return i - 1 end
	end
end

local function Report (s, by, target, reason)
	s.listeners.sand_player_report ({ target = target, reason = IndexOf (reason) }, by)
end

local function Last (ply) return ply.said [#ply.said] end

T.test ("reports below the count tell the reporter how many start a vote", function ()
	local alice, bob, carol, dave, erin, frank = Player ("Alice"), Player ("Bob"), Player ("Carol"), Player ("Dave"), Player ("Erin"), Player ("Frank")
	local s = Load ({ alice, bob, carol, dave, erin, frank }, 3)
	Report (s, alice, bob, Reports.CHEATING)
	T.eq (#s.reached,               0)
	T.eq (Last (alice).refused,     false)
	T.eq (Said (Last (alice).text), "sandcastle.players.report.sent(Bob, 3)")
end)

T.test ("the report that reaches the count starts the kick vote", function ()
	local alice, bob, carol, dave, erin, frank = Player ("Alice"), Player ("Bob"), Player ("Carol"), Player ("Dave"), Player ("Erin"), Player ("Frank")
	local s = Load ({ alice, bob, carol, dave, erin, frank }, 3)
	Report (s, alice, bob, Reports.CHEATING)
	Report (s, carol, bob, Reports.CHEATING)
	Report (s, dave,  bob, Reports.IDLE)
	T.eq (#s.reached,        1)
	T.eq (s.reached [1] [1], bob)
	T.eq (s.reached [1] [2], Reports.CHEATING)
end)

T.test ("on a server of three, the second report starts it", function ()
	local alice, bob, carol = Player ("Alice"), Player ("Bob"), Player ("Carol")
	local s = Load ({ alice, bob, carol }, 3)
	Report (s, alice, bob, Reports.IDLE)
	Report (s, carol, bob, Reports.IDLE)
	T.eq (#s.reached, 1)
end)

T.test ("a refused report is told to the reporter as refused", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s = Load ({ alice, bob }, 3)
	Report (s, alice, bob, Reports.IDLE)
	Report (s, alice, bob, Reports.IDLE)
	T.eq (Last (alice).refused, true)
	Report (s, alice, alice, Reports.IDLE)
	T.eq (Last (alice).refused, true)
end)

T.test ("a report of someone who left is refused, not an error", function ()
	local alice = Player ("Alice")
	local s = Load ({ alice }, 3)
	s.listeners.sand_player_report ({ target = nil, reason = 0 }, alice)
	T.eq (Last (alice).refused, true)
end)

T.test ("a player who leaves takes their reports with them", function ()
	local alice, bob, carol, dave, erin = Player ("Alice"), Player ("Bob"), Player ("Carol"), Player ("Dave"), Player ("Erin")
	local s = Load ({ alice, bob, carol, dave, erin }, 2)
	Report (s, alice, bob, Reports.IDLE)
	s.hooks.PlayerDisconnected (alice)
	Report (s, carol, bob, Reports.IDLE)
	T.eq (#s.reached, 0, "alice's report left with her")
end)

T.test ("giving money moves it and tells both players", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s = Load ({ alice, bob }, 3)
	s.listeners.sand_money_transfer ({ target = bob, amount = 50 }, alice)
	T.eq (#s.moved,               1)
	T.eq (s.moved [1].amount,     50)
	T.eq (Last (alice).refused,   false)
	T.eq (Said (Last (bob).text), "sand.players.money.given(Alice, $50)")
end)

T.test ("giving more than you hold is refused and told", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s = Load ({ alice, bob }, 3)
	s.listeners.sand_money_transfer ({ target = bob, amount = 500 }, alice)
	T.eq (#s.moved,             0)
	T.eq (Last (alice).refused, true)
	T.eq (#bob.said,            0)
end)

T.test ("kicks, bans and grants need the players privilege", function ()
	local alice, bob = Player ("Alice"), Player ("Bob")
	local s = Load ({ alice, bob }, 3)
	s.listeners.sand_admin_player ({ target = bob, action = 0, value = 0 },   alice)
	s.listeners.sand_admin_player ({ target = bob, action = 1, value = 0 },   alice)
	s.listeners.sand_admin_player ({ target = bob, action = 2, value = 100 }, alice)
	T.eq (#s.kicked + #s.banned + #s.granted, 0)
	T.eq (Last (alice).refused,               true)
end)

T.test ("an admin kicks, bans for the length chosen, and grants money", function ()
	local admin, bob = Player ("Admin", { [PLAYERS] = true }), Player ("Bob")
	local s = Load ({ admin, bob }, 3)
	s.listeners.sand_admin_player ({ target = bob, action = 0, value = 0 }, admin)
	T.eq (s.kicked [1].ply, bob)
	s.listeners.sand_admin_player ({ target = bob, action = 1, value = 0 }, admin)
	T.eq (s.banned [1].minutes, 60)
	T.eq (s.banned [1].kick,    true)
	s.listeners.sand_admin_player ({ target = bob, action = 2, value = 100 }, admin)
	T.eq (s.granted [1].amount, 100)
end)

T.test ("a ban length the menu does not offer is refused", function ()
	local admin, bob = Player ("Admin", { [PLAYERS] = true }), Player ("Bob")
	local s = Load ({ admin, bob }, 3)
	s.listeners.sand_admin_player ({ target = bob, action = 1, value = 9 }, admin)
	T.eq (#s.banned,            0)
	T.eq (Last (admin).refused, true)
end)

T.test ("an admin cannot kick or ban themself", function ()
	local admin = Player ("Admin", { [PLAYERS] = true })
	local s = Load ({ admin }, 3)
	s.listeners.sand_admin_player ({ target = admin, action = 0, value = 0 }, admin)
	T.eq (#s.kicked,            0)
	T.eq (Last (admin).refused, true)
end)

T.finish ()
