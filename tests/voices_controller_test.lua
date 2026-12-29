-- ws/sv_voices.lua loaded in a fake GMod: its hooks are kept and called as
-- the engine would, with fake players.
local T = dofile ("tests/harness.lua")
local Teams = gameplay.teams
local Voices = T.require ("includes.voices")

local SOURCE = T.ROOT .. "sv_voices.lua"
local UNVOICED_MODEL = "models/editor/playerstart.mdl"

-- war: whether the AI war is on; its faction for each fighting team.
local played = {}
local CREATURE_VOICE =
{
	name = "creature",
	grunt = { "creature.grunt" },
	pain = { "creature.pain" },
	death = { "creature.death" }
}
local CLASSES = { creature = { SandVoice = CREATURE_VOICE }, soldier = {} }

local function Load (war)
	local hooks = {}
	local ws =
	{
		require = T.require,
		TEAM_RED = Teams.RED,
		TEAM_BLUE = Teams.BLUE,
		Match = { IsRunning = function (_, name) return war and name == system.play_mode.AIWAR end },
		Feature = function (name) error ("a cry loaded the feature " .. tostring (name)) end
	}
	-- the war director, as the library finds it
	local director =
	{
		FactionName = function (_, team)
			local name = ({ [Teams.RED] = "Combine", [Teams.BLUE] = "Resistance" }) [team]
			return name or error ("no faction fights for team " .. tostring (team))
		end
	}
	local env = setmetatable (
		{
			WS = ws,
			-- a player's class, where the test gives it one (ply.class): a class may speak in a voice of
			-- its own
			player_manager = { GetPlayerClass = function (ply) return ply.class end },
			baseclass = { Get = function (name) return CLASSES [name] or {} end },
			sound = { Play = function (path) played [#played + 1] = path end },
			battle_brawlers = { FindDirector = function () return director end },
			hook = { Add = function (event, _, fn) hooks [event] = fn end },
			CurTime = function () return 100 end
		}, { __index = _G })
	setfenv (assert (loadfile (SOURCE)), env) ()
	return hooks
end

local function Player (team)
	local ply = { sounds = {} }
	function ply:GetModel () return UNVOICED_MODEL end
	function ply:Team () return team end
	function ply:GetMaxHealth () return 100 end
	function ply:GetPos () return { x = 0, y = 0, z = 0 } end
	function ply:EmitSound (path) self.sounds [#self.sounds + 1] = path end
	return ply
end

T.test ("the fake player's model has no voice of its own", function ()
	T.eq (Voices.For (UNVOICED_MODEL), nil, "unvoiced")
end)

T.test ("in a war, a player on no team keeps the engine's voice", function ()
	local hooks = Load (true)
	for _, team in ipairs ({ Teams.UNASSIGNED, Teams.SPECTATOR }) do
		local ply = Player (team)
		hooks.PlayerHurt (ply, nil, 50, 10)
		T.eq (#ply.sounds,                  0,   "no cry, team " .. team)
		T.eq (hooks.PlayerDeathSound (ply), nil, "the engine's death sound, team " .. team)
	end
end)

T.test ("in a war, a player on a fighting team cries in its faction's voice", function ()
	local hooks = Load (true)
	local ply = Player (Teams.BLUE)
	hooks.PlayerHurt (ply, nil, 50, 10)
	T.eq (#ply.sounds, 1, "one cry")
end)

T.test ("a player whose class has a voice of its own cries in it, whatever its model and side", function ()
	local hooks = Load (true)
	local ply = Player (Teams.BLUE)
	ply.class = "creature"
	hooks.PlayerHurt (ply, nil, 50, 10)
	T.eq (ply.sounds [1], "creature.grunt", "a light hit: its grunt")
	-- another player: one cry is held apart from the next (FEEDBACK_COOLDOWN)
	local other = Player (Teams.RED)
	other.class = "creature"
	hooks = Load (false)
	hooks.PlayerHurt (other, nil, 10, 60)
	T.eq (other.sounds [1], "creature.pain", "a heavy one: its cry, with no war on and on the other side too")
	played = {}
	T.eq (hooks.PlayerDeathSound (ply), true,             "its death is its own, the engine's silenced")
	T.eq (played [1],                   "creature.death", "its death cry")
	T.eq (#played,                      1,                "and no radio after it")
end)

T.test ("a class with no voice of its own leaves its player's as it was", function ()
	local hooks = Load (true)
	local ply, plain = Player (Teams.BLUE), Player (Teams.BLUE)
	ply.class = "soldier"
	hooks.PlayerHurt (ply,   nil, 50, 10)
	hooks.PlayerHurt (plain, nil, 50, 10)
	T.eq (#ply.sounds,                        1,    "one cry")
	T.eq (ply.sounds [1] ~= "creature.grunt", true, "its faction's")
	local spectator = Player (Teams.SPECTATOR)
	spectator.class = "soldier"
	T.eq (hooks.PlayerDeathSound (spectator), nil, "and a spectator keeps the engine's")
end)

T.finish ()
