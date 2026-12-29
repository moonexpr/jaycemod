-- addons/sandcastle/cfg/sandcastle_defaults.cfg holds every convar Wetsands
-- creates, each at the default its code gives it (commented out where it
-- needs sv_cheats), and only those. Wetsands' code is its gamemode's, and of
-- Sandcastle's the games it plays (gamerules/), the libraries it stands on
-- (net2, includes/hit_audit.lua), the votes' and the players menu's settings (sh_votes.lua,
-- sh_players_menu.lua), the gameplay unit (gameplay/: the rounds'
-- convars, MvM's setup time; cl_rounds.lua: the round HUD's) and the payload's train watcher;
-- the rest of Sandcastle is Sandbox's and its TF2 rules' proxies, whose
-- convars (its tools', its spawn menu's, mp_waitingforplayers_*) no cfg resets.
local T = dofile ("tests/harness.lua")

local CFG = "addons/sandcastle/cfg/sandcastle_defaults.cfg"
local CODE =
{
	"addons/sandcastle/gamemodes/wetsands",
	"addons/sandcastle/gamemodes/sandcastle/gamemode/gamerules",
	"addons/sandcastle/gamemodes/sandcastle/gamemode/includes",
	"addons/sandcastle/gamemodes/sandcastle/gamemode/gameplay",
	"addons/sandcastle/gamemodes/sandcastle/gamemode/cl_rounds.lua",
	"addons/sandcastle/gamemodes/sandcastle/gamemode/sv_teamplay_round_rules.lua",
	"addons/sandcastle/gamemodes/sandcastle/gamemode/sh_votes.lua",
	"addons/sandcastle/gamemodes/sandcastle/gamemode/sh_players_menu.lua",
	"addons/sandcastle/gamemodes/sandcastle/entities/entities/team_train_watcher",
	"addons/sandcastle/gamemodes/sandcastle/entities/entities/tf_logic_arena"
}

local function ReadFile (path)
	local f = assert (io.open (path, "r"))
	local text = f:read ("*a")
	f:close ()
	return text
end

-- name -> value, from lines `name "value"` and `// name "value"`.
local function CfgValues ()
	local values = {}
	for line in ReadFile (CFG):gmatch ("[^\n]+") do
		local name, value = line:match ('^%s*/?/?%s*([%w_]+)%s+"([^"]*)"%s*$')
		if name then
			T.eq (values [name], nil, name .. " listed once")
			values [name] = value
		end
	end
	return values
end

-- The convars whose default the code gives as a literal string: name -> value.
-- And how many convars are created from anything else.
local function CodeDefaults ()
	local defaults, indirect = {}, 0
	local list = assert (io.popen ("find " .. table.concat (CODE, " ") .. " -name '*.lua'"))
	for path in list:lines () do
		local text = ReadFile (path)
		for call in text:gmatch ("[%w_]*ConVar%w*%s*%b()") do
			if call:match ("^CreateConVar") or call:match ("^CreateClientConVar") or call:match ("^ConVarOrCreate") then
				local name, value = call:match ('^[%w_]+%s*%(%s*"([%w_]+)"%s*,%s*"([^"]*)"')
				if name then defaults [name] = value else indirect = indirect + 1 end
			end
		end
	end
	list:close ()
	return defaults, indirect
end

-- The convars created from constants, loops and tables, resolved from the
-- modules that hold their defaults.
local SANDCASTLE = "addons/sandcastle/gamemodes/sandcastle/gamemode/"
local function IndirectDefaults (defaults)
	defaults.mp_aiwar_team_size = tostring (T.require ("battle_brawlers.model").TEAM_SIZE_DEFAULT)
	defaults.tf_max_active_zombie = tostring (T.require ("entities.entities.tf_zombie.model").MAX_ACTIVE_DEFAULT)
	defaults.tf_flag_caplimit = assert (
		ReadFile (SANDCASTLE .. "gamerules/game_ctf.lua"):match ("local CAPLIMIT_DEFAULT = (%d+)"))
	defaults.ws_mvm_setup_time = assert (
		ReadFile (SANDCASTLE .. "includes/mvm/model.lua"):match ("\nSETUP_SECONDS = (%d+)"))
	defaults.tf_bot_difficulty = tostring (T.require ("battle_brawlers.marksmanship").DEFAULT)
	for _, boss in ipairs ({ "eyeball_boss", "headless_hatman", "merasmus" }) do
		for name, value in pairs (T.require ("entities.entities." .. boss .. ".model").CONVARS) do defaults [name] = tostring (value) end
	end
	local Overlay = T.require ("battle_brawlers.overlay_parts")
	for _, part in ipairs (Overlay.PARTS) do defaults [Overlay.ConVar (part)] = "1" end
end

-- The creating calls IndirectDefaults resolves: the bosses' table, the
-- zombie cap, the flag cap limit, MvM's setup time, the soldiers' difficulty, the war's team size,
-- the overlay's parts;
-- the rounds' helper ConVarOrCreate, its definition and its CreateConVar, and the round rules' own;
-- and sh_core's replicating CreateConVar and the client's copy of a server
-- convar (system_server_convars), and shared.lua's wrapper of CreateConVar
-- (which keeps Sandcastle's own gameplay mode off), which create none of
-- their own.
local INDIRECT_CALLS = 14

T.test ("every convar the code creates is in the cfg at its default", function ()
	local defaults, indirect = CodeDefaults ()
	T.eq (indirect, INDIRECT_CALLS, "no convar created another way the test does not resolve")
	IndirectDefaults (defaults)
	local values, count = CfgValues (), 0
	for name, default in pairs (defaults) do
		count = count + 1
		T.eq (values [name], default, name)
	end
	T.eq (count >= 40, true, "the convars were found: " .. count)
end)

T.test ("the cfg sets nothing the code does not create", function ()
	local defaults = CodeDefaults ()
	IndirectDefaults (defaults)
	for name in pairs (CfgValues ()) do T.eq (defaults [name] ~= nil, true, name .. " is created by the code") end
end)

T.finish ()
