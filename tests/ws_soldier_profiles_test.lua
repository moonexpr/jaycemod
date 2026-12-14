-- Wetsands' NextBot classes (npc_nextsoldier, npc_ctfbot, npc_civilian; the soldier's
-- folder whole) set a value of NextSoldier's profile in its profile table (ENT.LocomotionDefaults =
-- { ClimbLedges = true }), never as a field of ENT: base_nextbot2 reads each bot's own copy of
-- those tables (SetupProfile), and a field of the same name on ENT is read by nothing.
local T = dofile ("tests/harness.lua")

local ENTITIES = "addons/nextsoldier/lua/entities/"
local FILES =
{
	"addons/sandcastle/gamemodes/wetsands/entities/entities/npc_nextsoldier/shared.lua",
	"addons/sandcastle/gamemodes/wetsands/entities/entities/npc_nextsoldier/init.lua",
	"addons/sandcastle/gamemodes/wetsands/entities/entities/npc_nextsoldier/behavior/sv_intention.lua",
	"addons/sandcastle/gamemodes/wetsands/entities/entities/npc_nextsoldier/body/sv_body.lua",
	"addons/sandcastle/gamemodes/wetsands/entities/entities/npc_nextsoldier/vision/sv_vision.lua",
	"addons/sandcastle/gamemodes/wetsands/entities/entities/npc_nextsoldier/locomotion/sv_locomotion.lua",
	"addons/sandcastle/gamemodes/wetsands/entities/entities/npc_ctfbot.lua",
	"addons/sandcastle/gamemodes/wetsands/entities/entities/npc_civilian.lua"
}

-- The profile's keys, by table, as base_nextbot2 and base_nextsoldier define them: each key set
-- in an ENT.<Name>Defaults = { ... } table of their shared.lua (read as text: the files reach
-- GMod as they load).
local function ProfileKeys ()
	local keys = {}
	for _, base in ipairs ({ "base_nextbot2", "base_nextsoldier" }) do
		local name
		for line in io.lines (ENTITIES .. base .. "/shared.lua") do
			local code = line:gsub ("%-%-.*$", "")
			local opened = code:match ("^ENT%.([%w_]+Defaults)%s*=%s*{%s*$")
			if opened then
				name = opened
			elseif name and code:match ("^}") then
				name = nil
			elseif name then
				local key = code:match ("^%s+([%w_]+)%s*=")
				if key then keys [key] = name end
			end
		end
	end
	return keys
end

T.test ("no class sets a profile value as a field of ENT", function ()
	local keys, found = ProfileKeys (), {}
	T.eq (keys.ClimbLedges, "LocomotionDefaults", "the profile's keys are read")
	for _, path in ipairs (FILES) do
		local number = 0
		for line in io.lines (path) do
			number = number + 1
			local key = line:gsub ("%-%-.*$", ""):match ("^%s*ENT%.([%w_]+)%s*=")
			if key and keys [key] then
				found [#found + 1] = path:match ("[^/]+$") .. ":" .. number .. " ENT." .. key .. " (" .. keys [key] .. ")"
			end
		end
	end
	T.eq (table.concat (found, ", "), "", "set where nothing reads it")
end)

T.finish ()
