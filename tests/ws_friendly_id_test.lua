-- includes.friendly_id and ws/cl_friendly_id.lua: while teams play, friends
-- wear an outline in their team's colour and an enemy under the crosshair
-- shows no name.
local T = dofile("tests/harness.lua")
local Teams = gameplay.teams
local Id = T.require("includes.friendly_id")
local RED, BLUE, SPECTATOR = Teams.RED, Teams.BLUE, Teams.SPECTATOR

T.test("a friend is on the player's own playing team, while teams play", function()
	T.eq(Id.IsFriendly(true, RED, RED), true, "the same team")
	T.eq(Id.IsFriendly(true, RED, BLUE), false, "the other team")
	T.eq(Id.IsFriendly(false, RED, RED), false, "Sandbox mode has no sides")
	T.eq(Id.IsFriendly(true, SPECTATOR, SPECTATOR), false, "spectators have no friends to tell apart")
end)

T.test("an enemy is on the other playing team, while teams play", function()
	T.eq(Id.IsEnemy(true, RED, BLUE), true, "the other team")
	T.eq(Id.IsEnemy(true, RED, RED), false, "the same team")
	T.eq(Id.IsEnemy(false, RED, BLUE), false, "Sandbox mode has no sides")
	T.eq(Id.IsEnemy(true, SPECTATOR, BLUE), false, "a spectator may read every name")
end)

T.test("a building's target id is for its team and its builder", function()
	T.eq(Id.SeesBuilding(true, RED, RED, false), true, "a teammate")
	T.eq(Id.SeesBuilding(true, RED, BLUE, false), false, "the enemy")
	T.eq(Id.SeesBuilding(false, 1001, 1001, true), true, "its builder, without sides")
	T.eq(Id.SeesBuilding(false, 1001, 1001, false), false, "anyone else, without sides")
end)

T.test("a building's target id names it and tells its health, or how far up it is", function()
	local up = Id.BuildingLines("Sentry Gun", 143, 150, 1)
	T.eq(up[1], "Sentry Gun", "its name")
	T.eq(up[2], "Health: 143 / 150", "its health")
	T.eq(Id.BuildingLines("Teleporter", 150, 150, 0.4)[2], "Building: 40%", "going up")
	T.eq(Id.BuildingLines("Teleporter", 150, 150, 0.999)[2], "Building: 99%", "not whole until built")
end)

local SOURCE = T.ROOT .. "cl_friendly_id.lua"

local function Player(team)
	return {
		Team = function() return team end,
		Alive = function() return true end,
		IsDormant = function() return false end,
		IsPlayer = function() return true end,
	}
end

local function Client(me, others, teamPlay, outlinesOn)
	local client = { hooks = {}, halos = {}, texts = {} }
	-- the crosshair's target, client.range away
	local hit = { Distance = function() return client.range or 100 end }
	me.GetEyeTrace = function() return { Entity = client.looking, HitPos = hit, StartPos = {} } end
	me.KeyDown = function(_, key) return client.held == key end
	local all = { me }
	for _, ply in ipairs(others) do all[#all + 1] = ply end
	local env = setmetatable({
		WS = { require = T.require, Localize = function(token) return ({ ["#TF_Object_Sentry"] = "Sentry Gun" })[token] end, TeamPlay = function() return teamPlay end, TeamColor = { [RED] = "red", [BLUE] = "blue" } },
		CreateClientConVar = function() return { GetBool = function() return outlinesOn end } end,
		hook = { Add = function(event, _, fn) client.hooks[event] = fn end },
		LocalPlayer = function() return me end,
		IsValid = function(ent) return ent ~= nil end,
		player = { GetAll = function() return all end },
		halo = { Add = function(list, color) client.halos[#client.halos + 1] = { list = list, color = color } end },
		draw = { SimpleText = function(text) client.texts[#client.texts + 1] = text end },
		ScrW = function() return 800 end,
		ScrH = function() return 600 end,
		TEXT_ALIGN_CENTER = 1,
		TEXT_ALIGN_TOP = 3,
		IN_ATTACK = 1,
		IN_ATTACK2 = 2048,
		CurTime = function() return client.now or 0 end,
		FrameTime = function() return client.frame or 0 end,
		Angle = function(p, y, r) return { p = p, y = y, r = r } end,
		-- the game's own view model view: where it was given, untouched
		GAMEMODE = { CalcViewModelView = function(_, _, _, _, _, pos, ang) return pos, ang end },
	}, { __index = _G })
	setfenv(assert(loadfile(SOURCE)), env)()
	return client
end

T.test("an enemy under the crosshair shows no name; anyone else keeps the game's", function()
	local enemy, friend = Player(BLUE), Player(RED)
	local client = Client(Player(RED), { enemy, friend }, true, true)
	client.looking = enemy
	T.eq(client.hooks.HUDDrawTargetID(), true, "hidden")
	client.looking = friend
	T.eq(client.hooks.HUDDrawTargetID(), nil, "a friend's stays")
	client.looking = nil
	T.eq(client.hooks.HUDDrawTargetID(), nil, "nothing there")
end)

-- A building as a client sees it: a base_obj, its health shown as GetObjHealth.
local function Building(team, builder)
	return {
		PrintName = "#TF_Object_Sentry",
		Kind = "sentry",
		GetObjTeam = function() return team end,
		GetObjHealth = function() return 100 end,
		GetObjMaxHealth = function() return gameplay.buildings.HEALTH.sentry end,
		GetBuilder = function() return builder end,
		Constructed = function() return 1 end,
		IsPlayer = function() return false end,
	}
end

T.test("a teammate's building under the crosshair shows its target id in place of the game's", function()
	local me = Player(RED)
	local client = Client(me, {}, true, true)
	client.looking = Building(RED)
	T.eq(client.hooks.HUDDrawTargetID(), true, "drawn in place of the game's")
	T.eq(client.texts[1], "Sentry Gun", "its name")
	T.eq(client.texts[2], "Health: 100 / " .. gameplay.buildings.HEALTH.sentry, "its health")
	client.texts = {}
	client.looking = Building(BLUE)
	client.hooks.HUDDrawTargetID()
	T.eq(#client.texts, 0, "the enemy's shows nothing")
end)

T.test("each side is outlined in its own colour, never the player", function()
	local enemy, friend = Player(BLUE), Player(RED)
	local client = Client(Player(RED), { enemy, friend }, true, true)
	client.hooks.PreDrawHalos()
	T.eq(#client.halos, 2, "one outline a side")
	local byColor = {}
	for _, drawn in ipairs(client.halos) do byColor[drawn.color] = drawn.list end
	T.eq(#byColor.red, 1, "the friend alone in red")
	T.eq(byColor.red[1], friend, "the friend")
	T.eq(byColor.blue[1], enemy, "the enemy in its own team's colour")
end)

T.test("no one else, Sandbox mode, or outlines turned off, draws none", function()
	local alone = Client(Player(RED), {}, true, true)
	alone.hooks.PreDrawHalos()
	T.eq(#alone.halos, 0, "no one else in the game")
	local sandbox = Client(Player(RED), { Player(RED), Player(BLUE) }, false, true)
	sandbox.hooks.PreDrawHalos()
	T.eq(#sandbox.halos, 0, "no sides")
	local off = Client(Player(RED), { Player(RED) }, true, false)
	off.hooks.PreDrawHalos()
	T.eq(#off.halos, 0, "turned off")
end)

-- Lowering the weapon at a friend, as HL2's player does (CHL2_Player::UpdateWeaponPosture).

T.test("the weapon lowers at a friend within reach, while teams play, unless it fired lately", function()
	for _, name in ipairs({ "LOWER_RANGE", "RAISE_HOLD", "LOWER_TIME", "RAISE_TIME" }) do T.defined(Id[name], name) end
	T.eq(Id.LOWER_RANGE, 600, "HL2's CHECK_FRIENDLY_RANGE, 50 feet")
	local near, far = Id.LOWER_RANGE - 1, Id.LOWER_RANGE + 1
	T.eq(Id.LowersWeapon(true, RED, RED, near, nil), true, "a friend within reach")
	T.eq(Id.LowersWeapon(true, RED, RED, far, nil), false, "too far off")
	T.eq(Id.LowersWeapon(true, RED, BLUE, near, nil), false, "an enemy")
	T.eq(Id.LowersWeapon(false, RED, RED, near, nil), false, "Sandbox mode has no friends")
	T.eq(Id.LowersWeapon(true, RED, nil, near, nil), false, "something with no team")
	T.eq(Id.LowersWeapon(true, RED, RED, near, Id.RAISE_HOLD - 0.1), false, "it fired lately: held raised")
	T.eq(Id.LowersWeapon(true, RED, RED, near, Id.RAISE_HOLD), true, "the hold over")
end)

T.test("the posture moves toward lowered over LOWER_TIME, and back up faster over RAISE_TIME", function()
	T.eq(Id.StepPosture(0, true, Id.LOWER_TIME / 2), 0.5, "half way down")
	T.eq(Id.StepPosture(0.9, true, Id.LOWER_TIME), 1, "held at lowered")
	T.eq(Id.StepPosture(1, false, Id.RAISE_TIME / 2), 0.5, "half way up")
	T.eq(Id.StepPosture(0.1, false, Id.RAISE_TIME), 0, "held at raised")
	T.eq(Id.RAISE_TIME < Id.LOWER_TIME, true, "raised faster than it lowers")
end)

-- A view model's place: a position that steps down along the up vector, an angle that tips.
local function View()
	local pos = { z = 0 }
	setmetatable(pos, { __sub = function(a, b) return { z = a.z - b.z } end })
	local ang = { p = 0, y = 90, r = 0 }
	ang.Up = function() return setmetatable({ z = 1 }, { __mul = function(v, k) return { z = v.z * k } end }) end
	return pos, ang
end

local function Weapon(class, lowers)
	return { GetClass = function() return class end, LowersAtFriends = lowers }
end

T.test("at a friend within reach the view model tips down and in, as HL2's, and rises at an attack", function()
	local friend = Player(RED)
	local client = Client(Player(RED), { friend }, true, true)
	local weapon, pos, ang = Weapon("weapon_smg1"), View()
	client.looking, client.now, client.frame = friend, 0, Id.LOWER_TIME
	local lowPos, lowAng = client.hooks.CalcViewModelView(weapon, nil, pos, ang, pos, ang)
	T.eq(lowAng.p - ang.p > 0 and lowAng.p - ang.p <= 15, true, "tipped down no further than HL2's rifles")
	T.eq(lowAng.y > ang.y, true, "turned in toward the middle")
	T.eq(lowPos, pos, "turned about the eye, not moved")
	client.held, client.now, client.frame = 1, 0.1, Id.RAISE_TIME
	T.eq(client.hooks.CalcViewModelView(weapon, nil, pos, ang, pos, ang), nil, "an attack raises it: the game's own view")
end)

T.test("an enemy, a far friend, a physics gun or a weapon that will not lower keeps the game's view", function()
	local friend, enemy = Player(RED), Player(BLUE)
	local function Try(looking, weapon, range)
		local client = Client(Player(RED), { friend, enemy }, true, true)
		client.looking, client.range, client.frame = looking, range, Id.LOWER_TIME
		local pos, ang = View()
		return client.hooks.CalcViewModelView(weapon, nil, pos, ang, pos, ang)
	end
	T.eq(Try(enemy, Weapon("weapon_smg1")), nil, "an enemy")
	T.eq(Try(friend, Weapon("weapon_smg1"), Id.LOWER_RANGE + 1), nil, "a friend too far off")
	T.eq(Try(friend, Weapon("weapon_physgun")), nil, "the physics gun")
	T.eq(Try(friend, Weapon("weapon_medigun", false)), nil, "a weapon that will not lower")
end)

T.finish()
