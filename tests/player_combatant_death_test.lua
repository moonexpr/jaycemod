-- Wetsands' combat classes die as Sandcastle's expressive players do: the death gesture's Died,
-- which bursts the body on a blast or a hard impact (the death_gibs effect) and cans a crit's death
-- (one of the model's death sequences). Their class answers the gamemode's DoDeath (Sandcastle's
-- DoPlayerDeath runs it) with Died's answer: true for a burst or a canned body, which drops the
-- engine's ragdoll; any other death keeps it. Wetsands voices its deaths itself (sv_voices.lua), so
-- the gesture is given no voice. Found by a soldier blown up whole, then by crits no longer canned.
local T = dofile ("tests/harness.lua")

local TEAM_RED, TEAM_BLUE = 2, 3

-- The combat class as the gamemode loads it, its death gesture's Died answering leaves (whether
-- the death leaves its own body or none) and recording what it was asked.
local function Combatant (leaves)
	local registered, asked = {}, {}
	local death =
	{
		Died = function (body, voice, dmg, now)
			asked [#asked + 1] = { body = body, voice = voice, dmg = dmg, now = now }
			return leaves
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
			CurTime = function () return 42 end,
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

T.test ("a death that bursts or cans the body leaves no ragdoll of the engine's", function ()
	local class, asked = Combatant (true)
	T.eq (class:DoDeath ("attacker", "a crit"), true,         "the gamemode drops the ragdoll")
	T.eq (asked [1].body,                       "the player", "its own body")
	T.eq (asked [1].dmg,                        "a crit",     "by the blow that killed it")
	T.eq (asked [1].now,                        42,           "now")
	T.eq (asked [1].voice,                      nil,          "voiced by Wetsands, not the gesture")
end)

T.test ("any other death keeps the ragdoll", function ()
	local class = Combatant (false)
	T.eq (class:DoDeath ("attacker", "a bullet"), false)
end)

T.finish ()
