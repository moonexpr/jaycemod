-- nb2_plain: a plain NextBot2 server (docs/nextbot2-split-plan.md's phase 5), on base: foundation
-- loaded as Wetsands' shared_loader.lua loads it (its require, then each namespace's index, in
-- its order), a plain host, and NextBot2 alone; nothing of NextSoldier, Sandcastle or Wetsands.
GM.Name = "NextBot2, plain"
GM.Author = "John Chandara"

-- Lua 5.1's require for foundation's module(...) files, by their dotted names (a LUA path's root).
local CHUNK_ENV = setmetatable ({}, { __index = _G })
local function Require (name)
	if package.loaded [name] == nil then
		setfenv (CompileFile (name:gsub ("%.", "/") .. ".lua"), CHUNK_ENV) (name)
	end
	return package.loaded [name]
end
CHUNK_ENV.require = Require

local NATIVE = SERVER and util.IsBinaryModuleInstalled ("foundation")
if NATIVE then require ("foundation") end
local Namespaces = NATIVE and core.namespace or Require ("foundation.core.namespace")
local INDEX_ENV = Namespaces.Environment (_G, Require)
for _, namespace in ipairs ({ "world", "tree", "list", "math", "file", "core", "graph", "cache", "timer",
	"generator", "encoding", "analysis", "wetsands" }) do
		setfenv (CompileFile ("foundation/" .. namespace .. "/sh_index.lua"), INDEX_ENV) ()
	end
setfenv (CompileFile ("foundation/sh_index.lua"), INDEX_ENV) ()

include ("nextbot2/sh_init.lua")

-- A plain mode's host: what NextBot2 asks of it, and nothing of a soldier's.
nextbot2.host.Install (
	{
		Movement = function () return 18, 56 end,
		PathClearance = function () return nil end,
		PathDebug = function () return nil end,
		-- what NextBot2 reads of it, at Wetsands' NORMAL (features/aiwar/marksmanship.lua): the
		-- port holds the method, not its shape
		Marksmanship = function ()
			return
			{
				reaction = 0.6,
				track = { alpha = 0.5, beta = 0.2, gamma = 0.02 },
				pan = { frequency = 1.8, damping = 0.6, pursuit = 0.7 }
			}
		end,
		SolidMask = function () return MASK_NPCSOLID end,
		TeamOf = function (_, ent) return IsValid (ent) and ent.Team and ent:Team () or 0 end
	}
)
