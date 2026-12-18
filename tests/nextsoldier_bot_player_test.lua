-- player_nextsoldier: NextSoldier's soldier as a bot player, a NextBot2 player class in the addon's
-- nextbots/ (a folder: init.lua and the port's parts it includes), lifted from WetSands'
-- player_beachbot, which now derives from it. Its class is on base_nextbot_player and answers
-- nextbot2.contract's CORE; its port answers nextsoldier.behavior.PORT, walks on the kept move,
-- judges threats on the vision its class opts into (BOT.Vision) and is armed by the player's own
-- class; and nothing of it reads WetSands, the war's features, games or wartactics. Over the real
-- nextbot2.player, the class as the harness loads it, and fakes of the engine and the player.
local T = dofile ("tests/harness.lua")
local Player = nextbot2.player
local Contract = nextbot2.contract
local SoldierBehavior = nextsoldier.behavior
local Danger = nextsoldier.behavior.danger

local NAME = "player_nextsoldier"
local FOLDER = "addons/nextsoldier/lua/nextbots/" .. NAME .. "/"
local PARTS = { "sv_port.lua", "sv_walk.lua", "sv_legs.lua", "sv_threats.lua" }

local function ReadFile (path)
	local f = assert (io.open (path, "r"))
	local text = f:read ("*a")
	f:close ()
	return text
end

-- GMod's, as the class's methods read them when called (the harness loads the class with none).
local Vec
local VectorMeta = {}
VectorMeta.__index = VectorMeta
function Vec (x, y, z) return setmetatable ({ x = x or 0, y = y or 0, z = z or 0 }, VectorMeta) end
function VectorMeta.__add (a, b) return Vec (a.x + b.x, a.y + b.y, a.z + b.z) end
function VectorMeta.__sub (a, b) return Vec (a.x - b.x, a.y - b.y, a.z - b.z) end
function VectorMeta:Distance (o) return math.sqrt ((self.x - o.x) ^ 2 + (self.y - o.y) ^ 2 + (self.z - o.z) ^ 2) end
function VectorMeta:Length2D () return math.sqrt (self.x ^ 2 + self.y ^ 2) end
function VectorMeta:Length2DSqr () return self.x ^ 2 + self.y ^ 2 end
function VectorMeta:LengthSqr () return self.x ^ 2 + self.y ^ 2 + self.z ^ 2 end
function VectorMeta:GetNormalized ()
	local length = math.sqrt (self:LengthSqr ())
	return Vec (self.x / length, self.y / length, self.z / length)
end
function VectorMeta:Dot (o) return self.x * o.x + self.y * o.y + self.z * o.z end
Vector = Vec
D_HT, D_LI, D_NU = D_HT or 1, D_LI or 3, D_NU or 4
IsValid = function (ent) return ent ~= nil and ent ~= false and ent.gone ~= true end
isentity = function (value) return type (value) == "table" and value.GetPos ~= nil end
CurTime = function () return 10 end
GetConVar = function (name) return { GetBool = function () return name == "bot_mimic" and mimic or false end } end
GetConVarNumber = function () return 800 end
engine = engine or {}
engine.TickInterval = engine.TickInterval or function () return 1 / 66 end
mimic = false
-- the player's own class, which dresses and arms it: what it was run for, in order
local classRuns = {}
player_manager = { RunClass = function (ply, method) classRuns [#classRuns + 1] = method end }

-- A bot player as the engine makes one: where it stands, its team, its hulls.
local function FakePlayer (name, pos, team)
	local ply = { name = name, pos = pos or Vec (0, 0, 0), team = team or 2, alive = true, health = 100 }
	function ply:GetTable () return self end
	function ply:Nick () return self.name end
	function ply:IsPlayer () return true end
	function ply:GetClass () return "player" end
	function ply:Alive () return self.alive end
	function ply:GetPos () return self.pos end
	function ply:Team () return self.team end
	function ply:Health () return self.health end
	function ply:GetMaxHealth () return 100 end
	function ply:GetVelocity () return Vec (0, 0, 0) end
	function ply:EyeAngles () return { Forward = function () return Vec (1, 0, 0) end } end
	function ply:GetHull () return Vec (-24, -24, 0), Vec (24, 24, 82) end
	function ply:GetHullDuck () return Vec (-24, -24, 0), Vec (24, 24, 62) end
	function ply:GetJumpPower () return 268.3 end
	function ply:GetGravity () return 0 end
	function ply:IsOnFire () return self.burning == true end
	function ply:IsLineOfSightClear () return true end
	return ply
end

-- The binary's engine, as the class and its base ask it.
local events = {}
local fakeEngine =
{
	Insert = function () end,
	InsertGroup = function () end,
	End = function () end,
	EndGroup = function () end,
	Stack = function () return {} end,
	GroupStack = function () return {} end,
	OverrideComponent = function () return {} end,
	StopDispatchingVInputs = function () end,
	DispatchVInputs = function () end,
	ComputePath = function () end,
	Event = function (ply, name, ...) events [#events + 1] = { ply = ply, name = name, ... } end
}
Player.Install (
	{
		CreateBot = function (name) return FakePlayer (name) end,
		Engine = fakeEngine,
		Now = function () return 10 end,
		Angle = function (p, y, r) return { p = p, y = y, r = r } end,
		RunConCommand = function () return true end,
		AddHook = function () end
	}
)

-- The host a mode installs (NextSoldier's own answers, as on a plain gamemode).
nextsoldier.host.Install (nextsoldier.host.DEFAULT)

-- Its vision as the base makes one for a class that declares its sight: a fake recording its
-- settings, what it was told and what it answers.
local Vision = nextbot2.vision
local visions = {}
Vision.Vision = function (bot, settings)
	local vision = { bot = bot, settings = settings, recognized = {}, visible = {}, hurtBy = {}, factions = {} }
	function vision:Reset () end
	function vision:Join (faction) self.factions [#self.factions + 1] = faction end
	function vision:Hurt (attacker) self.hurtBy [#self.hurtBy + 1] = attacker end
	function vision:Pin (threat) self.pinned = threat end
	function vision:Enemy () return self.enemy end
	function vision:Visible (ent) return self.visible [ent] == true end
	function vision:Recognized (ent) return self.recognized [ent] == true end
	function vision:SetUrgency (urgency) self.urgency = urgency end
	function vision:GetEnemyLastKnownPos () return { x = 1, y = 2, z = 3 } end
	visions [#visions + 1] = vision
	return vision
end

local Class = Player.Get (NAME)

-- A bot of the class, its input controller, and its port as its class makes one.
local function Made (pos, team)
	local ply = Player.Create (NAME, "Bot")
	ply.pos, ply.team = pos or ply.pos, team or ply.team
	local inputController = Player.InputController (ply)
	return ply, inputController, inputController:CreateSoldierPort (ply, ply.team)
end

T.test ("the class is registered from NextSoldier's nextbots/, on base_nextbot_player", function ()
	T.eq (Player.IsRegistered (NAME), true,                "registered as the game loads the folders")
	T.eq (Class.Folder,               "nextbots/" .. NAME, "from the addon's nextbots/")
	T.eq (rawget (Class, "Base"),     Player.ROOT_CLASS,   "on base_nextbot_player")
end)

T.test ("its folder is init.lua and the port's parts it includes, by lines of its own, in order", function ()
	local files = {}
	local list = assert (io.popen ("ls -1 '" .. FOLDER .. "'"))
	for file in list:lines () do files [#files + 1] = file end
	list:close ()
	T.eq (table.concat (files, " "), "init.lua sv_legs.lua sv_port.lua sv_threats.lua sv_walk.lua", "its files")
	local init, at = ReadFile (FOLDER .. "init.lua"), 0
	for _, part in ipairs (PARTS) do
		local found = init:find ("\ninclude (\"" .. part .. "\")", 1, true)
		T.eq (found ~= nil and found > at, true, "includes " .. part .. " by a line of its own, in order")
		at = found or at
	end
	for _, file in ipairs (files) do
		T.eq (ReadFile (FOLDER .. file):find ("AddCSLuaFile", 1, true), nil, file .. " sends nothing to clients")
	end
end)

T.test ("it answers nextbot2.contract's CORE, as every bot player does", function ()
	T.eq (pcall (Contract.CORE.Check, Contract.CORE, Class), true, "every CORE method")
end)

T.test ("it opts into a vision (BOT.Vision), a soldier's: given one at spawn", function ()
	T.eq (type (rawget (Class, "Vision")), "table", "its own sight")
	local before = #visions
	local ply, inputController = Made ()
	T.eq (#visions,                                before + 1,               "one vision made")
	T.eq (inputController.vision,                  visions [#visions],       "kept on its input controller")
	T.eq (visions [#visions].bot,                  ply,                      "for the player")
	T.eq (visions [#visions].settings.range,       Class.Vision.range,       "its range")
	T.eq (visions [#visions].settings.fieldOfView, Class.Vision.fieldOfView, "its field of view")
end)

T.test ("its port class answers the soldier port, nextsoldier.behavior.PORT", function ()
	local port = rawget (Class, "soldierPort")
	T.eq (type (port), "table", "BOT.soldierPort")
	T.eq (pcall (SoldierBehavior.PORT.Check, SoldierBehavior.PORT, port), true,
		select (2, pcall (SoldierBehavior.PORT.Check, SoldierBehavior.PORT, port)))
	local _, _, soldier = Made ()
	T.eq (getmetatable (soldier), port, "a port of its class's")
	T.eq (pcall (SoldierBehavior.PORT.Check, SoldierBehavior.PORT, soldier), true, "an instance answers it")
	T.eq (getmetatable (port), nil, "no metatable: the class's own, filled in place")
end)

T.test ("its port is made over the player, its team, the vision it opted into and the host's marksmanship", function ()
	local ply, inputController, soldier = Made (nil, 3)
	T.eq (soldier.ent, ply, "over the player")
	T.eq (soldier.team, 3, "its team")
	T.eq (soldier.vision, inputController.vision, "the vision its class opted into")
	T.eq (soldier.skill.pan, nextbot2.host.current:Marksmanship ().pan, "the host's marksmanship")
	T.eq (soldier.reaction, Class.Vision.reaction, "its reaction, its sight's")
	T.eq (soldier:IsAlive (), true, "alive")
	T.eq (soldier:Now (), 10, "the game's time")
	T.eq (soldier:Health (), 100, "its health")
	T.eq (soldier:RangeTo ({ x = 3, y = 4, z = 0 }), 5, "its range to a point")
	T.eq (soldier:IsDisarmed (), false, "never disarmed by a mode it does not know")
	T.eq (soldier:IsBurning (), false, "not on fire")
	ply.burning = true
	T.eq (soldier:IsBurning (), true, "on fire as the player is")
end)

T.test ("it walks on the kept move: a goal laid once, laid again only when it moves on, let go on release", function ()
	local ply, inputController, soldier = Made ()
	T.eq (inputController:GetMove (ply), nil, "no move yet")
	soldier:MoveTo ({ x = 500, y = 0, z = 0 }, "run")
	soldier:Steer (10)
	local move = inputController:GetMove (ply)
	T.eq (move ~= nil,          true, "a move kept")
	T.eq (move and move.goal.x, 500,  "to its goal")
	soldier:MoveTo ({ x = 510, y = 0, z = 0 }, "run")
	soldier:Steer (10.1)
	T.eq (inputController:GetMove (ply), move, "a goal moved a little keeps the move under way")
	soldier:MoveTo ({ x = 900, y = 0, z = 0 }, "run")
	soldier:Steer (10.2)
	T.eq (inputController:GetMove (ply).goal.x, 900, "one moved on is laid again")
	soldier:Repath ()
	local repathed = inputController:GetMove (ply)
	soldier:Steer (10.3)
	T.eq (inputController:GetMove (ply) ~= repathed, true, "asked to repath, laid afresh")
	soldier:Release ()
	soldier:Steer (10.4)
	T.eq (inputController:GetMove (ply), nil, "released: the move let go")
end)

T.test ("its legs drive it over its orders, a pin over both, and rest by their goal", function ()
	local _, _, soldier = Made ()
	soldier:MoveTo ({ x = 100, y = 0, z = 0 })
	T.eq (soldier:Driving ().x, 100, "its orders' target")
	soldier:LegsHeadFor ({ x = 300, y = 0, z = 0 }, nextsoldier.behavior.gib_behaviors.GAIT.RUN)
	T.eq (soldier:Driving ().x, 300,   "its legs' goal over its orders'")
	T.eq (soldier:Gait (),      "run", "at its legs' gait")
	soldier:Pin ({ x = 50, y = 0, z = 0 })
	T.eq (soldier:Driving ().x, 50, "a pin over both")
	soldier:MoveTo ({ x = 200, y = 0, z = 0 })
	T.eq (soldier:Driving ().x, 50, "pinned, its orders wait")
	soldier:Unpin ()
	soldier:LegsRelease ()
	soldier:MoveTo ({ x = 100, y = 0, z = 0 })
	T.eq (soldier:Driving ().x,  100, "unpinned and let go by its legs, its orders' again")
	T.eq (soldier:LegsThreat (), nil, "no danger a mode has not told it of")
	soldier:SenseTeammates ()
	T.eq (#soldier:LegsTeammates (), 0, "no teammates a mode has not told it of")
end)

T.test ("its threats are judged on the vision it opted into: a contact near, facing it, in a clear line", function ()
	local _, _, soldier = Made (Vec (0, 0, 0))
	local contact = FakePlayer ("enemy", Vec (100, 0, 0), 3)
	soldier.vision.visible [contact] = true
	soldier.vision.enemy = contact
	T.eq (soldier:Enemy (),    contact, "its vision's contact")
	T.eq (soldier:HasEnemy (), true,    "in sight")
	ents = { FindInSphere = function () return { contact } end }
	local tier = soldier:ThreatTier (contact)
	T.eq (tier ~= nil and tier ~= Danger.TIER.NONE, true, "a contact facing it, near, in a clear line, is a danger")
	soldier:KeepThreat (contact)
	T.eq (soldier.vision.pinned, contact, "the threat its orders keep, pinned on its vision")
end)

T.test ("armed by its player's own class, and its port's walk sized by its own hull", function ()
	local ply, inputController, soldier = Made ()
	classRuns = {}
	inputController:EquipKit (ply)
	T.eq (table.concat (classRuns, " "), "SetModel Loadout", "dressed and armed by its player class")
	local measures = soldier:GetBodyMeasures ()
	T.eq (measures.hullWidth,    48, "its hull's width")
	T.eq (measures.standHeight,  82, "standing")
	T.eq (measures.crouchHeight, 62, "crouching")
	T.eq (measures.stepHeight,   18, "a stair step")
end)

T.test ("enlisted, hurt tells its vision and its orders; not enlisted, it presses nothing", function ()
	local ply, inputController, soldier = Made ()
	local cmd = { cleared = {} }
	function cmd:ClearButtons () self.cleared.buttons = true end
	function cmd:ClearMovement () self.cleared.movement = true end
	inputController:StartCommand (ply, cmd)
	T.eq (cmd.cleared.buttons, true, "not enlisted: nothing pressed")
	local told = {}
	local entry = { soldier = soldier, intention = { Event = function (_, ...) told [#told + 1] = { ... } end } }
	inputController:Enlisted (ply, entry)
	T.eq (inputController:Enlistment (ply), entry, "its entry")
	cmd.cleared = {}
	inputController:StartCommand (ply, cmd)
	T.eq (next (cmd.cleared), nil, "enlisted: its command left as its drive made it")
	local attacker = FakePlayer ("enemy")
	inputController:OnHurt (ply, attacker, 40, 60)
	T.eq (soldier.vision.hurtBy [1], attacker,    "its vision notices whoever hurt it")
	T.eq (told [1] [1],              "OnInjured", "its orders told")
	T.eq (soldier:HurtSince (9),     true,        "hurt since")
	inputController:Discharged (ply)
	T.eq (inputController:Enlistment (ply), nil, "discharged: none")
end)

T.test ("it reads nothing of WetSands, features, games or wartactics: foundation, NextBot2, NextSoldier", function ()
	for _, file in ipairs ({ "init.lua", unpack (PARTS) }) do
		local code = ReadFile (FOLDER .. file):gsub ("%-%-[^\n]*", "")
		for _, pattern in ipairs ({ "%f[%w_]WS%f[^%w_]", "%f[%w_]GAMEMODE%f[^%w_]", "battle_brawlers", "%f[%w_]npc%.",
			"%f[%w_]system%.", "%f[%w_]gameplay%.", "%f[%w_]features%.", "%f[%w_]games%.", "wetsands", "trait_",
			"%f[%w_]wartactics%f[^%w_]" }) do
				T.eq (code:find (pattern), nil, file .. " reads " .. pattern)
			end
		for _, used in ipairs (T.Uses (code)) do
			local outside = used:match ("^games%.") or used:match ("^features%.") or used:match ("^includes%.")
			T.eq (outside, nil, file .. " reads " .. used)
		end
	end
end)

T.test ("WetSands' bot soldier derives from it", function ()
	local text = ReadFile ("addons/sandcastle/gamemodes/wetsands/entities/nextbots/player_beachbot/init.lua")
	T.eq (text:find ('BOT.Base = "player_nextsoldier"', 1, true) ~= nil, true, "its base")
end)

T.finish ()
