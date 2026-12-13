-- tank_boss loaded in a fake GMod: TF2's Tank (tf_tank_boss.cpp) driving a map's path_tracks, the
-- alerts it sounds, the damage it shows, its bomb deployed at the end and its death.
local T = dofile ("tests/harness.lua")

local SOURCE = "addons/sandcastle/gamemodes/sandcastle/entities/entities/tank_boss.lua"

local function P (x, y, z) return { x = x, y = y, z = z or 0 } end

-- A path_track: its name, where it is, the name it targets; what it is fired, recorded.
local function Track (name, pos, target)
	local track = { name = name, pos = pos, target = target, fired = {} }
	function track:GetName () return self.name end
	function track:WorldSpaceCenter () return self.pos end
	function track:GetKeyValues () return { target = self.target } end
	function track:Fire (input, param, delay, activator) self.fired [#self.fired + 1] = { input, activator } end
	return track
end

-- A straight route east, as the map's: a at 0, b at 100, c at 400 (up a slope), d at 1000.
local function Tracks ()
	return
	{
		Track ("c", P (400, 0, 300), "d"),
		Track ("a", P (0, 0), "b"),
		Track ("d", P (1000, 0)),
		Track ("b", P (100, 0), "c")
	}
end

-- A prop the tank attaches or leaves behind.
local function Prop ()
	local prop = { sequences = {} }
	setmetatable (prop, { __index = function () return function () end end })
	function prop:ResetSequence (name) self.sequences [#self.sequences + 1] = name end
	return prop
end

-- tank_boss as the server loads it, over w.tracks, at w.now.
local function Load (w)
	w.tracks = w.tracks or Tracks ()
	w.now = w.now or 0
	w.world = w.world or { IsWorld = function () return true end }
	w.outputs, w.sounds, w.killed = {}, {}, {}
	w.world.EmitSound = function (_, name) w.sounds [#w.sounds + 1] = name end
	local env = setmetatable (
		{
			ENT = {},
			SERVER = true,
			AddCSLuaFile = function () end,
			CurTime = function () return w.now end,
			ents =
			{
				FindByClass = function (class)
					if class == "path_track" then return w.tracks end
					return w.tanks or {}
				end,
				-- a path_track by its name, or a *_relay, whose firing is recorded in w.outputs
				FindByName = function (name)
					for _, track in ipairs (w.tracks) do if track.name == name then return { track } end end
					if not name:find ("_relay$") then return {} end
					return { { Fire = function (_, action) w.outputs [#w.outputs + 1] = name .. " " .. action end } }
				end,
				Create = function () return Prop () end
			},
			-- the world's ground at w.ground's height, everywhere; what else a trace may hit is w.props
			util =
			{
				ScreenShake = function () end,
				Effect = function () end,
				TraceLine = function (trace)
					w.groundTraces = (w.groundTraces or 0) + 1
					local hitsWorld = trace.filter (w.world)
					return { Hit = hitsWorld, HitPos = P (trace.start.x, trace.start.y, w.ground or 0) }
				end
			},
			Vector = function (x, y, z) return P (x, y, z) end,
			game = { GetWorld = function () return w.world end },
			hook =
			{
				Run = function (event, npc, attacker)
					if event == "OnNPCKilled" then w.killed [#w.killed + 1] = { npc = npc, attacker = attacker } end
				end
			},
			Angle = function (p, y, r) return { p = p, y = y, r = r } end,
			EffectData = function () return Prop () end,
			SafeRemoveEntityDelayed = function () end
		}, { __index = _G })
	setfenv (assert (loadfile (SOURCE)), env) ()
	return env.ENT
end

-- A tank of class ENT for the popfile's Tank, at w.at, health of max, on its route and driving.
local function Tank (ENT, w, spawner)
	local tank = setmetatable ({ removed = false, sequence = "movement", finished = false }, { __index = ENT })
	tank.hp, tank.max = 1000, 1000
	function tank:GetPos () return w.at end
	function tank:Health () return self.hp end
	function tank:GetMaxHealth () return self.max end
	function tank:ResetSequence (name) self.sequence = name end
	function tank:GetSequence () return self.sequence end
	function tank:IsSequenceFinished () return self.finished end
	function tank:Remove () self.removed = true end
	function tank:SetPos (pos) w.at = pos end
	function tank:GetAngles () return self.angles end
	function tank:SetAngles (angles) self.angles = angles end
	tank.angles = { p = 0, y = 0, r = 0 }
	setmetatable (tank,
		{
			__index = function (_, key)
				if ENT [key] ~= nil then return ENT [key] end
				return function () end
			end
		}
	)
	tank.loco = setmetatable ({ GetVelocity = function () return { Length2D = function () return 0 end } end },
		{ __index = function () return function () end end })
	spawner = spawner or { startingPathTrackNode = "a" }
	spawner.speed = spawner.speed or 75
	local ok = tank:SetPopulation ({ id = 7, spawner = spawner }, 3)
	tank.lastDrive = w.now
	tank.leftTrack, tank.rightTrack, tank.bomb, tank.nextRumble, tank.stage = Prop (), Prop (), Prop (), 0, 0
	return tank, ok
end

local function Names (route)
	local names = {}
	for i, node in ipairs (route) do names [i] = node.name end
	return table.concat (names, " ")
end

T.test ("its route is the path_tracks from its starting node, each to the one it targets", function ()
	local w = { at = P (0, 0) }
	local tank, ok = Tank (Load (w), w)
	T.eq (ok,                 true)
	T.eq (Names (tank.route), "a b c d")
end)

T.test ("a route that comes back on itself ends before the node met again", function ()
	local w = { at = P (0, 0), tracks = { Track ("a", P (0, 0), "b"), Track ("b", P (100, 0), "a") } }
	T.eq (Names (Tank (Load (w), w).route), "a b")
end)

T.test ("with no starting node named, it starts at the first of the chain the map's first path_track lies on", function ()
	local w = { at = P (0, 0) }
	T.eq (Names (Tank (Load (w), w, {}).route), "a b c d")
end)

T.test ("a starting node the map lacks is as none named, as TF2 finds no entity by its name", function ()
	local w = { at = P (0, 0) }
	T.eq (Names (Tank (Load (w), w, { startingPathTrackNode = "boss_path_a1" }).route), "a b c d")
end)

T.test ("a map with no route has no tank", function ()
	local w = { at = P (0, 0), tracks = {} }
	local _, ok = Tank (Load (w), w)
	T.eq (ok, false)
end)

T.test ("it heads for each node in turn, passing it within reach across the ground", function ()
	local w = { at = P (0, 0) }
	local ENT = Load (w)
	local tank = Tank (ENT, w)
	T.eq (tank:GetGoal ().name,                                          "a", "first its start, where it stands")
	T.eq (tank:AdvanceRoute (P (0, 0)).name,                             "a", "passed at once")
	T.eq (tank:AdvanceRoute (P (50, 0)),                                 nil, "not yet the next")
	T.eq (tank:AdvanceRoute (P (100 - ENT.NODE_REACH + 1, 0, 500)).name, "b", "within reach, whatever the height")
	T.eq (tank:GetGoal ().name, "c")
end)

T.test ("how far it has come is measured across the ground, from node to node", function ()
	local w = { at = P (0, 0) }
	local tank = Tank (Load (w), w)
	tank:AdvanceRoute (P (0, 0))
	T.eq (tank:GetTravelled (P (50, 0)), 0.05, "half of the first hundred of a thousand")
	tank:AdvanceRoute (P (100, 0))
	tank:AdvanceRoute (P (400, 0))
	T.eq (tank:GetTravelled (P (700, 0)), 0.7, "the slope's height not counted")
end)

T.test ("its alerts: halfway, then near the hatch, each due until it sounded", function ()
	local w = { at = P (0, 0) }
	local tank = Tank (Load (w), w)
	T.eq (tank:GetDueAlert (P (0, 0)), nil, "nothing before its first node is passed")
	for _, at in ipairs ({ P (0, 0), P (100, 0), P (400, 0) }) do tank:AdvanceRoute (at) end
	T.eq (tank:GetDueAlert (P (450, 0)), nil)
	T.eq (tank:GetDueAlert (P (600, 0)), "halfway")
	T.eq (tank:GetDueAlert (P (600, 0)), "halfway", "again while it has not sounded")
	tank:MarkAlerted ("halfway")
	T.eq (tank:GetDueAlert (P (700, 0)), nil, "once")
	T.eq (tank:GetDueAlert (P (800, 0)), "near")
end)

T.test ("an alert sounds as it is due, but not within a few seconds of any tank's last", function ()
	local w = { at = P (600, 0), now = 100 }
	local tank = Tank (Load (w), w)
	tank.goal = 4
	tank:TankThink ()
	T.eq (w.sounds [1], "Announcer.MVM_Tank_Alert_Halfway")
	w.at = P (800, 0)
	tank:TankThink ()
	T.eq (#w.sounds, 1, "the near alert waits")
	w.now = 106
	tank:TankThink ()
	T.eq (w.sounds [2], "Announcer.MVM_Tank_Alert_Near_Hatch")
end)

T.test ("its damage shows in four stages, a quarter of its health each", function ()
	local w = { at = P (0, 0) }
	local ENT = Load (w)
	local tank = Tank (ENT, w)
	for _, case in ipairs ({ { 1000, 0 }, { 751, 0 }, { 750, 1 }, { 500, 2 }, { 250, 3 }, { 1, 3 } }) do
		tank.hp = case [1]
		T.eq (tank:GetDamageStage (), case [2], case [1] .. " of 1000")
	end
	T.eq (#ENT.MODELS, 4, "a model each")
end)

T.test ("each node passed is fired its OnPass, and past the last the bomb deploys, then drops", function ()
	local w = { at = P (1000, 0) }
	local tank = Tank (Load (w), w, { startingPathTrackNode = "a", onBombDroppedOutput = { target = "boss_deploy_relay", action = "Trigger" } })
	tank.goal = 4
	tank:TankThink ()
	local d = w.tracks [3]
	T.eq (d.fired [1] [1], "InPass", "the last node passed")
	T.eq (d.fired [1] [2], tank,     "by the tank")
	T.eq (tank:HasArrived (), true)
	T.eq (tank.sequence, "deploy", "deploying its bomb")
	T.eq (#w.outputs,    0,        "not dropped while it deploys")
	tank.finished = true
	tank:TankThink ()
	T.eq (w.outputs [1], "boss_deploy_relay Trigger", "its OnBombDroppedOutput")
	T.eq (w.sounds [#w.sounds], "Announcer.MVM_Tank_Planted")
	tank:TankThink ()
	T.eq (#w.outputs, 1, "once")
end)

T.test ("it drives toward its goal at its speed, on the world's ground, turning no faster than TF2's boss", function ()
	local w = { at = P (0, 0, 10), ground = 40, world = { IsWorld = function () return true end } }
	local ENT = Load (w)
	local tank = Tank (ENT, w, { startingPathTrackNode = "a", speed = 75 })
	tank.goal = 2
	tank:DriveTo (tank:GetGoal (), 1)
	T.eq (w.at.x, 75, "its speed a second, straight at b")
	T.eq (w.at.y, 0)
	T.eq (w.at.z, 40, "set down on the ground")
	tank.angles = { p = 0, y = 90, r = 0 }
	tank:DriveTo (tank:GetGoal (), 0.5)
	T.eq (tank.angles.y,                 90 - ENT.TURN_RATE * 0.5, "turned toward it at its rate")
	T.eq (w.at.x > 75 and w.at.x <= 100, true,                     "and no farther than its goal: " .. w.at.x)
end)

T.test ("killed, its death is GMod's OnNPCKilled, it fires its OnKilledOutput and goes", function ()
	local w = { at = P (0, 0) }
	local tank = Tank (Load (w), w, { startingPathTrackNode = "a", onKilledOutput = { target = "boss_dead_relay", action = "Trigger" } })
	local killer = {}
	tank:OnKilled ({ GetAttacker = function () return killer end, GetInflictor = function () return killer end })
	T.eq (w.killed [1].npc,      tank,   "told as an NPC killed")
	T.eq (w.killed [1].attacker, killer, "by its killer")
	T.eq (w.outputs [1], "boss_dead_relay Trigger")
	T.eq (tank.removed,  true)
end)

T.test ("DestroyIfAtCapturePoint destroys it only once its route is driven", function ()
	local w = { at = P (0, 0) }
	local tank = Tank (Load (w), w)
	T.eq (tank:AcceptInput ("DestroyIfAtCapturePoint"), true,  "an input it answers")
	T.eq (tank.removed,                                 false, "on its way")
	tank.goal = 5
	tank:AcceptInput ("destroyifatcapturepoint")
	T.eq (tank.removed, true, "at the end")
end)

T.finish ()
