-- Sandcastle's TF2 classes: what a class is when no gamemode gives it a player class of its own
-- (TF2's scripts/playerclasses/*.txt), keyed by the popfile reader's class names.
local T = dofile ("tests/harness.lua")
local Classes = dofile ("addons/sandcastle/gamemodes/sandcastle/gamemode/includes/tf_classes.lua")

local NAMES = { "scout", "sniper", "soldier", "demoman", "medic", "heavyweapons", "pyro", "spy", "engineer" }

T.test ("each of TF2's nine classes has a health and a speed", function ()
	for _, name in ipairs (NAMES) do
		T.eq (Classes [name] ~= nil,     true, name)
		T.eq (Classes [name].health > 0, true, name .. "'s health")
		T.eq (Classes [name].speed > 0,  true, name .. "'s speed")
	end
end)

T.test ("the values are TF2's own", function ()
	T.eq (Classes.scout.health,        125)
	T.eq (Classes.scout.speed,         400)
	T.eq (Classes.heavyweapons.health, 300)
	T.eq (Classes.heavyweapons.speed,  230)
end)

T.test ("a class TF2 has not is no class", function ()
	T.eq (Classes.civilian, nil)
end)

T.finish ()
