-- The seams the headcrab's classes stand on, in Wetsands' root glue, and its own glue file
-- (docs/headcrab-class-plan.md): a player class may name its body (sh_movement.lua) and silence
-- its steps (sh_footsteps.lua), and sv_headcrab.lua keeps a crab's hands empty of weapons, takes a
-- body for a crab and clears it at the body's death. The real files, the engine faked: what is
-- held here is what each file does with the engine's answers, never that the engine gives them.
local T = dofile ("tests/harness.lua")
local Headcrab = T.require ("includes.headcrab")
local Movement = gameplay.movement

local function Source (path)
	local file = assert (io.open (path))
	local text = file:read ("*a")
	file:close ()
	return text
end

local function V (x, y, z) return { x = x, y = y, z = z } end

-- A class's table by name, as baseclass.Get answers: an unknown one is empty.
local CLASSES =
{
	player_probe_soldier = {},
	player_probe_creature = { Body = Headcrab.BODY, Footsteps = false },
	player_probe_loud = { Footsteps = true }
}

local function Engine (extra)
	local hooks = {}
	local env =
	{
		hook = { Add = function (event, id, fn) hooks [event] = { id = id, fn = fn } end },
		player_manager = { GetPlayerClass = function (ply) return ply.class end },
		baseclass = { Get = function (name) return CLASSES [name] or {} end },
		Vector = V
	}
	for key, value in pairs (extra or {}) do env [key] = value end
	return setmetatable (env, { __index = _G }), hooks
end

-- A player whose hull, eyes, jump and step are what was last set.
local function Mover (class)
	local ply = { class = class, hull = { V (0, 0, 0), V (0, 0, 0) }, duck = { V (0, 0, 0), V (0, 0, 0) } }
	function ply:SetHull (mins, maxs) self.hull = { mins, maxs } end
	function ply:SetHullDuck (mins, maxs) self.duck = { mins, maxs } end
	function ply:GetHull () return self.hull [1], self.hull [2] end
	function ply:GetHullDuck () return self.duck [1], self.duck [2] end
	function ply:SetViewOffset (v) self.view = v end
	function ply:SetViewOffsetDucked (v) self.duckView = v end
	function ply:SetJumpPower (v) self.jump = v end
	function ply:SetStepSize (v) self.step = v end
	return ply
end

local function LoadMovement (client)
	local env, hooks = Engine (
		{
			CLIENT = client,
			WS = { Active = function () return true end },
			game = { GetMap = function () return "cp_probe" end },
			timer = { Create = function () end }
		}
	)
	setfenv (assert (loadfile (T.ROOT .. "sh_movement.lua")), env) ()
	return env.WS, hooks.SetupMove.fn
end

T.test ("a player whose class names a body is given that body's hull, eyes, jump and step", function ()
	local WS = LoadMovement (false)
	local crab = Mover ("player_probe_creature")
	WS.ApplyMovement (crab)
	local body = Headcrab.BODY
	T.eq (crab.hull [2].z, body.hullMax.z,     "the hull's height")
	T.eq (crab.hull [2].x, body.hullMax.x,     "its width")
	T.eq (crab.hull [1].x, body.hullMin.x,     "both ways")
	T.eq (crab.duck [2].z, body.duckHullMax.z, "crouched")
	T.eq (crab.view.z,     body.view,          "eyes")
	T.eq (crab.duckView.z, body.duckView,      "eyes crouched")
	T.eq (crab.jump,       body.jumpSpeed,     "jump")
	T.eq (crab.step,       body.stepHeight,    "step")
end)

T.test ("a player whose class names no body, or who has no class, moves in the game's as before", function ()
	local WS = LoadMovement (false)
	for _, class in ipairs ({ "player_probe_soldier", "player_unregistered", false }) do
		local ply = Mover (class or nil)
		WS.ApplyMovement (ply)
		T.eq (ply.hull [2].z, Movement.TF2.hullMax.z, tostring (class) .. ": TF2's height")
		T.eq (ply.view.z,     Movement.TF2.view,      tostring (class) .. ": TF2's eyes")
	end
end)

T.test ("every move puts the class's hull back on either realm, so one set elsewhere is undone", function ()
	for _, client in ipairs ({ false, true }) do
		local _, SetupMove = LoadMovement (client)
		local realm = client and "client" or "server"
		local crab = Mover ("player_probe_creature")
		SetupMove (crab)
		T.eq (crab.hull [2].z, Headcrab.BODY.hullMax.z, realm .. ": the crab's hull at its first move")
		crab:SetHull (V (-16, -16, 0), V (16, 16, 72))
		SetupMove (crab)
		T.eq (crab.hull [2].z, Headcrab.BODY.hullMax.z, realm .. ": put back after something reset it")
	end
end)

T.test ("a player changing class mid-life changes hull at its next move, both ways", function ()
	local _, SetupMove = LoadMovement (false)
	local ply = Mover ("player_probe_creature")
	SetupMove (ply)
	ply.class = "player_probe_soldier"
	SetupMove (ply)
	T.eq (ply.hull [2].z, Movement.TF2.hullMax.z, "a soldier's hull once it is one")
	T.eq (ply.hull [2].x, Movement.TF2.hullMax.x, "and its width")
	ply.class = "player_probe_creature"
	SetupMove (ply)
	T.eq (ply.hull [2].z, Headcrab.BODY.hullMax.z, "and a creature's again")
end)

local function LoadFootsteps (client)
	local env, hooks = Engine (
		{
			CLIENT = client,
			IsFirstTimePredicted = function () return true end,
			nextbot2 = { body = { noise = { Played = function (volume) return volume * 2 end } } },
			sound = { GetProperties = function () return { level = 70 } end },
			CHAN_BODY = 4
		}
	)
	setfenv (assert (loadfile (T.ROOT .. "sh_footsteps.lua")), env) ()
	return hooks.PlayerFootstep.fn
end

local function Stepper (class)
	local ply = { class = class, sounds = {} }
	function ply:EmitSound (name, _, _, volume) self.sounds [#self.sounds + 1] = { name = name, volume = volume } end
	return ply
end

T.test ("a player whose class has no footsteps makes none, the engine's own silenced too", function ()
	for _, client in ipairs ({ false, true }) do
		local Footstep = LoadFootsteps (client)
		local crab = Stepper ("player_probe_creature")
		T.eq (Footstep (crab, V (0, 0, 0), 0, "Concrete.StepLeft", 0.4, nil), true, "the engine's step is replaced")
		T.eq (#crab.sounds,                                                   0,    "by nothing")
	end
end)

T.test ("any other player's footsteps play loud, as before", function ()
	local Footstep = LoadFootsteps (false)
	for _, class in ipairs ({ "player_probe_soldier", "player_probe_loud", "player_unregistered", false }) do
		local ply = Stepper (class or nil)
		T.eq (Footstep (ply, V (0, 0, 0), 0, "Concrete.StepLeft", 0.4, nil), true, tostring (class) .. ": replaced")
		T.eq (#ply.sounds,                                                   1, tostring (class) .. ": by one step")
		T.eq (ply.sounds [1].name,                                           "Concrete.StepLeft", "the surface's own")
		T.eq (ply.sounds [1].volume,                                         0.8, "louder")
	end
end)

-- sv_headcrab.lua
-- ---------------

local function LoadGlue (extra)
	local hooks = {}
	local env = setmetatable (
		{
			WS = { require = T.require },
			hook = { Add = function (event, id, fn) hooks [event] = { id = id, fn = fn } end },
			player_manager = { GetPlayerClass = function (ply) return ply.class end },
			IsValid = function (ent) return ent ~= nil and not ent.removed end
		}, { __index = _G })
	for key, value in pairs (extra or {}) do env [key] = value end
	setfenv (assert (loadfile (T.ROOT .. "sv_headcrab.lua")), env) ()
	return env.WS, hooks, env
end

local function Weapon (class)
	return { GetClass = function () return class end }
end

T.test ("a crab picks up nothing but its own weapon; anyone else is not answered for", function ()
	local _, hooks = LoadGlue ()
	local MayPickUp = hooks.PlayerCanPickupWeapon.fn
	local crab, soldier = { class = Headcrab.CLASS }, { class = "player_hl2_combine_soldier" }
	T.eq (MayPickUp (crab, Weapon ("weapon_smg1")),                            false, "a gun on the floor: refused")
	T.eq (MayPickUp (crab, Weapon (Headcrab.WEAPON)),                          nil,   "its own: left to the game")
	T.eq (MayPickUp (soldier, Weapon ("weapon_smg1")),                         nil,   "a soldier: left to the game")
	T.eq (MayPickUp ({ class = Headcrab.HOST_CLASS }, Weapon ("weapon_smg1")), nil,   "a host is armed as anyone")
	T.eq (MayPickUp ({}, Weapon ("weapon_smg1")),                              nil,   "a player of no class")
end)

T.test ("the glue's hooks are named for sand, and init.lua includes it by a line of its own", function ()
	local _, hooks = LoadGlue ()
	for event, hooked in pairs (hooks) do
		T.eq (hooked.id:match ("^sand_headcrab") ~= nil, true, event .. " is hooked as " .. tostring (hooked.id))
	end
	local init = Source (T.ROOT .. "init.lua")
	T.eq (init:find ('Include%s*%("sv_headcrab.lua"%)') ~= nil, true, "included")
	T.eq (init:find ('AddCSLuaFile%s*%("sv_headcrab.lua"%)'),   nil,  "and not sent to clients: it is the server's")
end)

T.test ("Sandcastle's seams name no headcrab: a class is asked, whatever it is", function ()
	local S = "addons/sandcastle/gamemodes/sandcastle/"
	for _, path in ipairs (
		{
			"gamemode/shared.lua",
			"gamemode/includes/extensions/util_gameplay.lua",
			"gamemode/gameplay/capture_areas.lua",
			"entities/entities/item_teamflag/init.lua"
		}
	) do
		T.eq (Source (S .. path):lower ():find ("headcrab", 1, true), nil, path .. " names no headcrab")
	end
end)

T.finish ()
