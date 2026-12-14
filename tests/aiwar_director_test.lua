-- The war director: the AI war's orchestrator, one object a map, reached through the global
-- library war_director (Wetsands' includes/modules/war_director.lua). It issues directives; each
-- soldier runs its directed intention (its entry's intention), and asks and tells the director
-- through the port the library defines.
local T = dofile ("tests/harness.lua")

local WETSANDS = "addons/sandcastle/gamemodes/wetsands/"
local WORKBENCH = "addons/sandcastle_dev/"
local SELF = "tests/aiwar_director_test.lua"

-- The lines a shell command prints.
local function Lines (command)
	local pipe = assert (io.popen (command))
	local lines = {}
	for line in pipe:lines () do lines [#lines + 1] = line end
	pipe:close ()
	return lines
end

local function Read (path)
	local file = assert (io.open (path))
	local text = file:read ("*a")
	file:close ()
	return text
end

-- Every Lua file under the roots, but this one.
local function LuaFiles (roots)
	local files = {}
	for _, root in ipairs (roots) do
		for _, path in ipairs (Lines ("find " .. root .. " -name '*.lua' -type f | sort")) do
			if path ~= SELF then files [#files + 1] = path end
		end
	end
	return files
end

-- Whether a path is one of those left out: a folder (ending in /) or a file.
local function IsLeftOut (path, leftOut)
	for _, prefix in ipairs (leftOut) do
		if path:sub (1, #prefix) == prefix then return true end
	end
	return false
end

-- The files that read a pattern, as "path: what it found".
local function Readers (files, patterns, leftOut)
	local found = {}
	for _, path in ipairs (files) do
		if not IsLeftOut (path, leftOut or {}) then
			local text = Read (path)
			for _, pattern in ipairs (patterns) do
				local hit = text:match (pattern)
				if hit then found [#found + 1] = path .. ": " .. hit end
			end
		end
	end
	return found
end

-- Where .npc is another thing's word: the Npc the npc feature binds to an entity of its own
-- (features/npc's self.npcs:Bind, kept as the entity's self.npc), which the halloween bosses and
-- their tests read. A soldier's entry has no such field.
local NPC_FEATURE_FILES =
{
	WETSANDS .. "gamemode/features/npc/",
	WETSANDS .. "gamemode/features/haunting/",
	WETSANDS .. "entities/entities/base_nextsoldier_npc.lua",
	WETSANDS .. "entities/entities/merasmus.lua",
	"tests/eyeball_boss_test.lua",
	"tests/halloween_boss_test.lua",
	"tests/headless_hatman_test.lua",
	"tests/merasmus_test.lua"
}
-- Where .controller is another thing's field: a fixture's own name for the rounds controller.
local OTHER_CONTROLLER_FILES = { "tests/rounds_controller_load_test.lua" }

T.test ("the retired words are gone: an entry's npc, warOrders, a port's controller", function ()
	local files = LuaFiles ({ WETSANDS, WORKBENCH, "tests" })
	local entryNpc = Readers (files, { "(entry%.npc)%f[%W]", "(enlisted%.npc)%f[%W]", "(%)%.npc)%f[%W]" })
	T.eq (table.concat (entryNpc, "\n"), "", "an entry's intention is entry.intention")
	local told = Readers (files, { "(%.npc:Event)", "(%.npc:Query)", "(%.npc:Stack)" }, NPC_FEATURE_FILES)
	T.eq (table.concat (told, "\n"), "", "a directed intention is told and asked as .intention")
	T.eq (table.concat (Readers (files, { "(warOrders)" }), "\n"), "", "the NPC's bridge is ENT.directedIntention")
	local ports = Readers (files, { "(self%.controller)%f[%W]", "(soldier%.controller)%f[%W]", "(port%.controller)%f[%W]" },
		OTHER_CONTROLLER_FILES)
	T.eq (table.concat (ports, "\n"), "", "a port holds the director as its director field")
end)

T.test ("a soldier's tree is made under the kind WarDirectives", function ()
	T.eq (T.require ("entities.soldier.intention").KIND, "WarDirectives")
end)

T.finish ()
