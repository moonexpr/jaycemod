-- games.gameplay.movement: TF2's player movement, the gamemode's standard,
-- and GMod's own for Sandbox; a crouch jump's reach from either.
local T = dofile ("tests/harness.lua")
local Movement = gameplay.movement

-- TF2's own values, pinned: tf_gamerules.cpp's g_TFViewVectors,
-- tf_gamemovement.cpp's jump, movevars_shared.cpp's convars for a non-HL2 game.
T.test ("TF2's body is TF2's", function ()
	local tf2 = Movement.TF2
	T.eq (tf2.jumpSpeed,                289,   "jump speed")
	T.eq (tf2.hullMin.x,                -24,   "hull min")
	T.eq (tf2.hullMax.x,                24,    "hull max x")
	T.eq (tf2.hullMax.z,                82,    "standing height")
	T.eq (tf2.duckHullMax.z,            62,    "crouching height")
	T.eq (tf2.view,                     72,    "eye")
	T.eq (tf2.duckView,                 45,    "eye crouching")
	T.eq (tf2.stepHeight,               18,    "step")
	T.eq (tf2.convars.sv_gravity,       "800", "gravity")
	T.eq (tf2.convars.sv_friction,      "4",   "friction")
	T.eq (tf2.convars.sv_stopspeed,     "100", "stop speed")
	T.eq (tf2.convars.sv_accelerate,    "10",  "accelerate")
	T.eq (tf2.convars.sv_airaccelerate, "10",  "air accelerate")
end)

-- GMod's player_default and its engine's movement convars, pinned; its jump with the
-- crouch jump's bonus of 50 over player_default's 200.
T.test ("GMod's body is a Sandbox player's", function ()
	local gmod = Movement.GMOD
	T.eq (gmod.jumpSpeed,           250,   "jump power, its crouch jump's bonus with it")
	T.eq (gmod.hullMax.z,           72,    "standing height")
	T.eq (gmod.duckHullMax.z,       36,    "crouching height")
	T.eq (gmod.convars.sv_gravity,  "600", "gravity")
	T.eq (gmod.convars.sv_friction, "8",   "friction")
end)

T.test ("both bodies say the same things, so either can be applied", function ()
	for key in pairs (Movement.TF2) do T.eq (Movement.GMOD [key] ~= nil, true, "GMod's " .. key) end
	for key in pairs (Movement.GMOD) do T.eq (Movement.TF2 [key] ~= nil, true, "TF2's " .. key) end
	for name in pairs (Movement.TF2.convars) do T.eq (Movement.GMOD.convars [name] ~= nil, true, "GMod's " .. name) end
end)

-- The jump's apex (speed squared over twice the gravity) and the feet lifted
-- by the standing hull over the crouching one (FinishDuck in the air).
T.test ("a TF2 crouch jump reaches 72, its bots' GetMaxJumpHeight", function ()
	T.near (Movement.CrouchJump (Movement.TF2),    72,                                 0.5,  "TF2")
	T.near (Movement.JumpReach (289, 800, 82, 62), Movement.CrouchJump (Movement.TF2), 1e-9, "from its parts")
end)

T.test ("a crouch jump reaches higher on a lighter gravity, lower on a smaller jump", function ()
	local sandbox = Movement.JumpReach (250, 600, 72, 36)
	T.near (sandbox,                             250 * 250 / 1200 + 36, 1e-9, "GMod's player")
	T.near (Movement.CrouchJump (Movement.GMOD), sandbox,               1e-9, "GMod's body")
	T.eq (Movement.JumpReach (250, 800, 72, 36) < sandbox, true, "heavier")
	T.eq (Movement.JumpReach (200, 600, 72, 36) < sandbox, true, "a smaller jump")
end)

T.test ("the TF2 layer moves as TF2, Sandbox as GMod", function ()
	T.eq (Movement.For (true),  Movement.TF2,  "active")
	T.eq (Movement.For (false), Movement.GMOD, "Sandbox")
end)

-- Surfing is the engine's own: a ramp steeper than ground (normal z under 0.7) slides a player
-- along it airborne, and strafing in the air steers. What makes it playable is air
-- acceleration: surf servers run 150, TF2 10, at which a player on a ramp barely turns. A map
-- named surf_ moves as a surf body: the layer's own, its air acceleration raised.
T.test ("a surf_ map moves as the layer's body with surf's air acceleration", function ()
	local surf = Movement.For (true, "surf_beginner")
	T.eq (surf, Movement.TF2_SURF, "the TF2 layer's")
	T.eq (surf.convars.sv_airaccelerate, "150")
	T.eq (surf.hullMax,   Movement.TF2.hullMax,   "its hull")
	T.eq (surf.jumpSpeed, Movement.TF2.jumpSpeed, "its jump")
	for name, value in pairs (Movement.TF2.convars) do
		if name ~= "sv_airaccelerate" then T.eq (surf.convars [name], value, "its " .. name) end
	end
	T.eq (Movement.For (false, "surf_beginner"), Movement.GMOD_SURF, "Sandbox's")
	T.eq (Movement.GMOD_SURF.convars.sv_gravity, Movement.GMOD.convars.sv_gravity)
end)

T.test ("a surf map is named surf_, in any case; any other map moves as its layer's", function ()
	T.eq (Movement.For (true, "SURF_Utopia_v3"), Movement.TF2_SURF)
	T.eq (Movement.For (true, "cp_surfside"), Movement.TF2, "surf further in is no surf map")
	T.eq (Movement.For (true, "surf"),        Movement.TF2, "the prefix with its underscore")
	T.eq (Movement.For (true, "cp_dustbowl"), Movement.TF2)
	T.eq (Movement.For (true), Movement.TF2, "no map")
end)

T.test ("a surf body is one value, kept, so a body changed is a map or layer changed", function ()
	T.eq (Movement.For (true, "surf_a"), Movement.For (true, "surf_b"))
	for name in pairs (Movement.TF2.convars) do T.eq (Movement.TF2_SURF.convars [name] ~= nil, true, name) end
	for name in pairs (Movement.TF2_SURF.convars) do T.eq (Movement.TF2.convars [name] ~= nil, true, name) end
end)

-- A walk is swept with the body that walks it: a TF2 player is 48 wide, and a
-- line a narrower sweep finds clear catches its shoulders on a door frame.
T.test ("a walk's sweep is the body's own width, to the height asked", function ()
	local mins, maxs = Movement.Sweep (Movement.TF2.hullMin, Movement.TF2.hullMax, 52)
	T.eq (mins.x, -24, "TF2's half width")
	T.eq (maxs.y, 24,  "both ways")
	T.eq (mins.z, 0,   "from the feet")
	T.eq (maxs.z, 52,  "to the height asked")
	local gmin = Movement.Sweep (Movement.GMOD.hullMin, Movement.GMOD.hullMax, 52)
	T.eq (gmin.x, -16, "GMod's")
end)

-- A creature's body (a player class's own, the headcrab's): a hull square about its feet that
-- crouching does not change, its eyes at one height, on TF2's jump, step and convars, so the
-- server's convars do not change with who is alive.
T.test ("a creature's body is its own hull on TF2's movement", function ()
	local body = Movement.CreateCreatureBody (12, 24, 14)
	T.eq (body.hullMin.x,     -12,                     "half width, one way")
	T.eq (body.hullMin.y,     -12,                     "and across")
	T.eq (body.hullMax.x,     12,                      "the other")
	T.eq (body.hullMax.y,     12,                      "and across")
	T.eq (body.hullMin.z,     0,                       "from its feet")
	T.eq (body.hullMax.z,     24,                      "its height")
	T.eq (body.duckHullMax.z, 24,                      "crouched, the same height")
	T.eq (body.duckHullMax.x, 12,                      "and width")
	T.eq (body.view,          14,                      "eyes")
	T.eq (body.duckView,      14,                      "eyes crouched")
	T.eq (body.jumpSpeed,     Movement.TF2.jumpSpeed,  "TF2's jump")
	T.eq (body.stepHeight,    Movement.TF2.stepHeight, "TF2's step")
	T.eq (body.convars,       Movement.TF2.convars,    "TF2's convars, the same table")
	for key in pairs (Movement.TF2) do T.eq (body [key] ~= nil, true, "says " .. key) end
	T.eq (body ~= Movement.CreateCreatureBody (12, 24, 14), true, "each made is its own value: the caller keeps one")
end)

T.test ("a creature's body is refused where its eyes are not inside its hull or it has no size", function ()
	T.eq (pcall (Movement.CreateCreatureBody, 12, 24, 24), false, "eyes at the hull's top")
	T.eq (pcall (Movement.CreateCreatureBody, 12, 24, 0),  false, "eyes at the floor")
	T.eq (pcall (Movement.CreateCreatureBody, 0, 24, 14),  false, "no width")
	T.eq (pcall (Movement.CreateCreatureBody, 12, 0, 14),  false, "no height")
end)

T.finish ()
