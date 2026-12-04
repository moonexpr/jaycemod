-- The host NextBot2 and NextSoldier run on where the mode installs none of its own
-- (nextsoldier.host.DEFAULT, which the addon's autorun installs): GMod's own answers, whole, so
-- a NextBot or a soldier works on plain Sandcastle or Sandbox.
local T = dofile ("tests/harness.lua")
local Host = nextsoldier.host

-- GMod's: its gravity, and the unassigned team
local gravity = 600
GetConVar = function (name)
	if name == "sv_gravity" then return { GetFloat = function () return gravity end } end
end
TEAM_UNASSIGNED = 1001

T.test ("the default answers a soldier's whole port, NextBot2's with it", function ()
	T.eq (Host.PORT:Check (Host.DEFAULT),             Host.DEFAULT, "every method")
	T.eq (nextbot2.host.NEXTBOT:Check (Host.DEFAULT), Host.DEFAULT, "NextBot2's")
end)

T.test ("installed, it is NextBot2's host and a soldier's", function ()
	local before = nextbot2.host.current
	Host.Install (Host.DEFAULT)
	T.eq (nextbot2.host.current, Host.DEFAULT, "NextBot2's")
	T.eq (Host.Soldier (),       Host.DEFAULT, "a soldier's")
	if before then Host.Install (before) end
end)

T.test ("it steps a stair and crouch jumps as GMod's player_default on the map's gravity", function ()
	local step, jump = Host.DEFAULT:Movement ()
	T.eq (step, 18, "a stair step")
	-- sv_gravity 600 (GMod's): 200 squared over 1200, and 36 tucked
	T.near (jump, 200 * 200 / 1200 + 36, 1e-9, "a crouch jump")
	gravity = 800
	local _, heavier = Host.DEFAULT:Movement ()
	T.near (heavier, 200 * 200 / 1600 + 36, 1e-9, "lower on a heavier gravity")
	gravity = 600
end)

T.test ("no factions, no enemy, and every area fits", function ()
	T.eq (#Host.DEFAULT:PlayerFactions ({}),    0,   "no faction")
	T.eq (Host.DEFAULT:FactionEnemy ("anyone"), nil, "no enemy")
	local clearance = Host.DEFAULT:PathClearance ({})
	T.eq (clearance.Area ({}) and clearance.Link ({}, {}), true, "fits")
end)

T.test ("a player is on its team, anything else on none", function ()
	local ply = { IsPlayer = function () return true end, Team = function () return 2 end }
	local npc = { IsPlayer = function () return false end }
	T.eq (Host.DEFAULT:TeamOf (ply), 2,    "a player's")
	T.eq (Host.DEFAULT:TeamOf (npc), 1001, "none")
end)

T.finish ()
