-- dev_nb2_lake's bench on a plain NextBot2 server (nb2_plain): the nav mesh made where the map has
-- none, then each case run in turn, its result and every Lua error written to
-- data/nb2_plain_bench.txt as they come. Installed as a server autorun by run_plain.sh.
local CASES = { "case_crouchjump", "case_swim", "case_corners", "case_sprint", "case_ladder_crouch",
	"case_ladder_jump", "case_ladder_swim", "case_pillar" }
local OUT = "nb2_plain_bench.txt"
local lines = {}
local function Say (...)
	lines [#lines + 1] = table.concat ({ ... }, " ")
	file.Write (OUT, table.concat (lines, "\n") .. "\n")
end

hook.Add ("OnLuaError", "nb2_plain_bench", function (err) Say ("LUA ERROR", tostring (err)) end)

-- case_pillar's mesh, made the same every run whatever the generator and NavGen+ laid: the
-- corridor's areas taken out, then west, east and the pillar's top alone, joined only over the
-- top (a hole beside a pillar no repair found). Not saved.
local CORRIDOR = { lo = Vector (448, 2400, -8), hi = Vector (1088, 2512, 8) }
local function PillarMesh (ready)
	for _, area in ipairs (navmesh.GetAllNavAreas ()) do
		local c = area:GetCenter ()
		if c:WithinAABox (CORRIDOR.lo, CORRIDOR.hi) then area:Remove () end
	end
	-- an area removed leaves the mesh a tick later
	timer.Simple (0.2, function ()
		local west = navmesh.CreateNavArea (Vector (448, 2400, 0), Vector (736, 2512, 0))
		local east = navmesh.CreateNavArea (Vector (800, 2400, 0), Vector (1088, 2512, 0))
		local top = navmesh.CreateNavArea (Vector (752, 2440, 128), Vector (784, 2472, 128))
		for _, pair in ipairs ({ { west, top }, { top, east } }) do
			pair [1]:ConnectTo (pair [2])
			pair [2]:ConnectTo (pair [1])
		end
		Say ("case_pillar mesh: west", west:GetID (), "top", top:GetID (), "east", east:GetID ())
		ready ()
	end)
end

local RunCase

-- Runs the case and writes its result, then the next.
local function StartCase (i, name, case)
	case:Fire ("Start")
	timer.Create ("nb2_plain_bench", 0.5, 0, function ()
		local result = case:Result ()
		if result.status == "running" then return end
		local met = {}
		for _, objective in ipairs (result.objectives) do met [#met + 1] = string.format ("%s@%.1f", objective.name, objective.at) end
		local bot = case.bot
		local at = IsValid (bot) and bot:GetPos () or nil
		Say (name, result.status, result.reason or "", string.format ("%.1fs", result.elapsed or 0),
			"at", at and string.format ("%.0f %.0f %.0f", at.x, at.y, at.z) or "-", "|", table.concat (met, ", "))
		if IsValid (bot) then bot:Remove () end
		timer.Remove ("nb2_plain_bench")
		timer.Simple (1, function () RunCase (i + 1) end)
	end)
end

function RunCase (i)
	local name = CASES [i]
	if not name then return Say ("done") end
	local case = ents.FindByName (name) [1]
	if not IsValid (case) then
		Say (name, "missing")
		return RunCase (i + 1)
	end
	if name == "case_pillar" then return PillarMesh (function () StartCase (i, name, case) end) end
	StartCase (i, name, case)
end

hook.Add ("InitPostEntity", "nb2_plain_bench", function ()
	timer.Simple (3, function ()
		if not navmesh.IsLoaded () or #navmesh.GetAllNavAreas () == 0 then
			print ("[nb2_plain_bench] generating the nav mesh (NavGen+)")
			return navgenplus.mesh.Generate (nil)
		end
		Say ("map", game.GetMap (), "gamemode", engine.ActiveGamemode (), "engine",
			nextbot2.engine and (nextbot2.engine.refused or "bound") or "none", "nextsoldier", tostring (nextsoldier))
		RunCase (1)
	end)
end)
