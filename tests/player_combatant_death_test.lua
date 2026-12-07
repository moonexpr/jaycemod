-- Wetsands' combat classes die as Sandcastle's expressive players do in one way: a death by a blast
-- or a hard impact bursts the body (the death gesture's Burst, the death_gibs effect) and leaves no
-- ragdoll. Their class answers the gamemode's DoDeath (Sandcastle's DoPlayerDeath runs it) true for
-- a burst, which drops the ragdoll; any other death keeps it. Found by a soldier blown up whole.
local T = dofile ("tests/harness.lua")

local TEAM_RED, TEAM_BLUE = 2, 3

-- The combat class as the gamemode loads it, its death gesture's Burst answering manner and
-- recording who and what it was asked of.
local function Combatant (manner)
	local registered, asked = {}, {}
	local death =
	{
		Burst = function (body, dmg)
			asked [#asked + 1] = { body = body, dmg = dmg }
			return manner
		end
	}
	local env = setmetatable (
		{
			WS =
			{
				TEAM_UNASSIGNED = 0,
				TEAM_SPECTATOR  = 1,
				TEAM_RED        = TEAM_RED,
				TEAM_BLUE       = TEAM_BLUE,
				PlayerModels    = { For = function () return {} end }
			},
			DEFINE_BASECLASS = function () end,
			GM = { SimpleWeaponLoadout = {} },
			baseclass = { Get = function (name) return name == "player_death" and death or nil end },
			player_manager =
			{
				RegisterClass = function (name, definition) registered [name] = definition end,
				TranslateToPlayerModelName = function () return "registered" end
			}
		}, { __index = _G }
	)
	setfenv (assert (loadfile (T.ROOT .. "sh_blackmesa_models.lua")), env) ()
	setfenv (assert (loadfile (T.ROOT .. "player_class/player_combatant.lua")), env) ()
	local class = setmetatable ({ Player = "the player" }, { __index = registered.player_combatant })
	return class, asked
end

T.test ("a death that bursts the body leaves no ragdoll", function ()
	local class, asked = Combatant (1)
	T.eq (class:DoDeath ("attacker", "a blast"), true,         "the gamemode drops the ragdoll")
	T.eq (asked [1].body,                        "the player", "its own body bursts")
	T.eq (asked [1].dmg,                         "a blast",    "by the blow that killed it")
end)

T.test ("any other death keeps the ragdoll", function ()
	local class = Combatant (nil)
	T.eq (class:DoDeath ("attacker", "a bullet"), false)
end)

T.finish ()
