-- The class menu's row of classes fits across the screen: nine classes and random overran a wide
-- screen's edges at the menu's scale, so the row narrows where it must.
local T = dofile ("tests/harness.lua")

local UNIT = 480

-- Anything the file reaches for at load that the row does not need: a callable, indexable no-op.
local NOOP = setmetatable ({}, { __index = function (t) return t end, __call = function (t) return t end })

local function Menu ()
	local registered = {}
	local env = setmetatable (
		{
			WS = { Spectator = NOOP },
			vgui = { Register = function (name, panel) registered [name] = panel end },
			math = setmetatable ({ Round = function (x) return math.floor (x + 0.5) end }, { __index = math }),
			ipairs = ipairs,
			tostring = tostring
		}, { __index = function () return NOOP end }
	)
	setfenv (assert (loadfile (T.ROOT .. "cl_classes.lua")), env) ()
	return registered.WSClassMenu
end

local MENU = Menu ()
local COUNT = 10 -- the nine roles and random

-- Screens by width and height: 4:3, 16:10, 16:9 and the wide one that showed the overrun.
local SCREENS = { { 1024, 768 }, { 1680, 1050 }, { 1920, 1080 }, { 4112, 1728 } }

T.test ("the class row stays on screen, its buttons apart, at every screen's shape", function ()
	for _, screen in ipairs (SCREENS) do
		local w, h = screen [1], screen [2]
		local r = MENU.RowScale (COUNT, w, h / UNIT)
		local places = MENU.RowPlaces (COUNT, w, r)
		local first, last = places [1], places [COUNT]
		local label = w .. "x" .. h
		T.eq (first [1] >= 0,           true, label .. ": the first button starts on screen")
		T.eq (last [1] + last [3] <= w, true, label .. ": the last ends on screen")
		for i = 2, COUNT do
			T.eq (places [i] [1] >= places [i - 1] [1] + places [i - 1] [3], true, label .. ": button " .. i .. " clears the one before")
		end
	end
end)

T.test ("a row that fits keeps the menu's scale", function ()
	local s = 1080 / UNIT
	T.eq (MENU.RowScale (1, 1920, s), s, "one class on a 16:9 screen")
end)

-- weapons.Get for SWEPs: one with a hold type, one without
local SWEPS =
{
	weapon_m249 = { WorldModel = "models/weapons/w_mach_m249para.mdl", HoldType = "smg" },
	weapon_medkit = { WorldModel = "models/weapons/w_medkit.mdl" }
}
local function Lookup (class) return SWEPS [class] end

T.test ("the preview holds a class's primary weapon in the idle for its hold type", function ()
	local model, idle = MENU.PreviewWeapon ({ Kit = { "weapon_rpg", "weapon_shotgun" } }, Lookup)
	T.eq (model, "models/weapons/w_rocket_launcher.mdl", "an HL2 engine weapon's world model")
	T.eq (idle,  "idle_rpg",                             "and its hold type's idle")
	model, idle = MENU.PreviewWeapon ({ Kit = { "weapon_m249" } }, Lookup)
	T.eq (model, SWEPS.weapon_m249.WorldModel, "a SWEP's world model")
	T.eq (idle, "idle_smg1", "the smg's idle is smg1's")
	T.eq (select (2, MENU.PreviewWeapon ({ Kit = { "weapon_medkit" } }, Lookup)), "idle_normal", "no hold type: normal")
	T.eq (MENU.PreviewWeapon ({ Kit = { "weapon_missing" } }, Lookup), nil, "a weapon not loaded: nothing held")
	T.eq (MENU.PreviewWeapon ({}, Lookup), nil, "a class with no kit holds nothing")
end)

-- A class may name the sequence its preview plays (PreviewSequence: a body that is no player
-- model's has none of the hold types' idles), in place of its weapon's idle and the standing one.
T.test ("the preview of a class naming a sequence plays it, and any other class its weapon's idle", function ()
	local crouching = { PreviewSequence = "crouch_idle" }
	T.eq (MENU.PreviewSequence (crouching, "pistol_idle"), "crouch_idle", "its own, over a weapon's")
	T.eq (MENU.PreviewSequence ({ PreviewSequence = "crouch_idle" }, nil), "crouch_idle", "and with no weapon")
	T.eq (MENU.PreviewSequence ({}, "pistol_idle"), "pistol_idle", "a class naming none: its weapon's")
	T.eq (MENU.PreviewSequence ({}, nil), "idle_all_01", "with neither, a player's standing idle")
end)

-- The menu's Show, the real one, over a preview panel that records what its model is told.
local function Shown (class, sequences)
	local played
	local entity =
	{
		LookupSequence = function (_, name) return sequences [name] or -1 end,
		ResetSequence = function (_, sequence) played = sequence end
	}
	local preview =
	{
		Entity = entity,
		weapon = { Remove = function () end },
		SetVisible = function () end,
		SetModel = function () end
	}
	local env = getfenv (MENU.Show)
	rawset (env, "baseclass", { Get = function () return class end })
	local ok, err = pcall (MENU.Show, { preview = preview }, "player_probe")
	rawset (env, "baseclass", nil)
	assert (ok, err)
	return played
end

T.test ("the menu shows a class in the sequence it names, where its model has it", function ()
	local sequences = { idle_all_01 = 1, crouch_idle = 7 }
	local probe = { TeamModels = {}, ModelOn = function () return "models/probe.mdl" end, PreviewSequence = "crouch_idle" }
	T.eq (Shown (probe, sequences), 7, "the class's own sequence")
	probe.PreviewSequence = "one_the_model_lacks"
	T.eq (Shown (probe, sequences), 1, "one its model lacks: the standing idle, as before")
	probe.PreviewSequence = nil
	T.eq (Shown (probe, sequences), 1, "a class naming none: the standing idle")
end)

T.finish ()
