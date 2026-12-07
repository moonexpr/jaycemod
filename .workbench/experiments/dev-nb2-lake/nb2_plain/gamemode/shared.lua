-- nb2_plain: a plain NextBot2 server (docs/nextbot2-split-plan.md's phase 5), on base: foundation
-- loaded as Wetsands' shared_loader.lua loads it (its require, then each namespace's index, in
-- its order), a plain host, NextBot2 alone, and NavGen+ for its mesh, on a plain host too; nothing
-- of NextSoldier, Sandcastle or Wetsands.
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

-- NavGen+ on the server: the mesh generated (navgenplus.mesh.GenerateMesh) and its func_simpleladders
-- built, on a plain host. It reads no BSP lumps (no map-file ladders, no clipped stairs): the
-- lake's ladders are func_simpleladders, which it reads off the live entities.
if SERVER then
	include ("navgenplus/sh_init.lua")
	navgenplus.host.InstallHost (
		{
			PlayerAllowed = function (ply) return not IsValid (ply) or ply:IsAdmin () end,
			BeginRun = function () return true, false end,
			FinishRun = function () end,
			RunProgress = function (stage, areas) print ("[nb2_plain] nav mesh: " .. stage, areas or "") end,
			MapFile = function () return { ENTITIES = {}, BRUSHES = {} } end,
			TraceMasks = function () return { solid = MASK_NPCSOLID, brushes = MASK_NPCSOLID_BRUSHONLY } end,
			-- the case walker's own hull, a player's (base_nextbot2's default): a seam or hole judged
			-- for a wider body than walks it is refused for the one that does
			WalkerHull = function ()
				return { hullMin = Vector (-16, -16, 0), hullMax = Vector (16, 16, 72), jump = 72 }
			end,
			IsFloor = nextbot2.world.doors.IsFloor
		}
	)
end
