-- dev_nb2_lake's bench on a plain NextBot2 server (nb2_plain): the nav mesh made where the map has
-- none, then each case run in turn, its result and every Lua error written to
-- data/nb2_plain_bench.txt as they come. Installed as a server autorun by run_plain.sh.
local CASES = { "case_crouchjump", "case_swim", "case_corners", "case_sprint", "case_ladder_crouch",
	"case_ladder_jump", "case_ladder_swim", "case_pillar" }
-- run_plain.sh's BENCH_CASES: those cases alone
local chosen = file.Read ("nb2_plain_cases.txt", "DATA")
if chosen and string.Trim (chosen) ~= "" then CASES = string.Explode ("%s+", string.Trim (chosen), true) end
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
local pillarTop
local function PillarMesh (ready)
	local before = navmesh.GetNavAreaCount ()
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
		pillarTop = top:GetID ()
		Say ("case_pillar mesh: west", west:GetID (), "top", top:GetID (), "east", east:GetID (), "areas", before, "->",
			navmesh.GetNavAreaCount ())
		ready ()
	end)
end

-- The cases traced each second as they run: where the bot is, its path's goal, its climb.
local TRACE = { case_pillar = true, case_sprint = true }
local TYPES = { [0] = "ground", "drop", "climb_up", "gap", "ladder_up", "ladder_down" }

-- case_pillar's way round, swept as the walker sweeps it from where it stands: each leg's hit
local function Legs (bot)
	local mins, maxs = bot:GetCollisionBounds ()
	mins = Vector (mins.x + 2, mins.y + 2, bot.loco:GetStepHeight ())
	maxs = maxs - Vector (2, 2, 2)
	local pos, out = bot:GetPos (), {}
	for _, y in ipairs ({ 2416, 2496 }) do
		local points = { pos, Vector (736, y, 0), Vector (800, y, 0), Vector (800, 2456, 0) }
		for i = 1, 3 do
			local a, b = points [i] + Vector (0, 0, 1), points [i + 1]
			local tr = util.TraceHull ({ start = a, endpos = b, mins = mins, maxs = maxs, mask = bot:GetSolidMask (), filter = bot })
			out [#out + 1] = string.format ("y%d leg%d %s%s", y, i, tostring (tr.Hit),
				tr.Hit and string.format (" at %.0f %.0f %.0f %s", tr.HitPos.x, tr.HitPos.y, tr.HitPos.z, tostring (tr.Entity)) or "")
		end
	end
	return string.format ("bounds %s %s | ", tostring (mins), tostring (maxs)) .. table.concat (out, ", ")
end

local function Trace (name, case)
	local bot = case.bot
	if not IsValid (bot) then return end
	-- its steps traced through the console's debug session (nextbot2's sv_trace sets DebugTraced)
	if not bot.benchTraced then
		bot.benchTraced = true
		game.ConsoleCommand ("nb2_select nb2_case_walker\n")
		game.ConsoleCommand ("nb2_track start locomotion\n")
	end
	local loco = bot.state and bot.state.loco
	local path = loco and loco.path
	local goal = path and path:IsValid () and path:GetCurrentGoal ()
	local p = bot:GetPos ()
	if name == "case_pillar" and not bot.legsTold and p.x > 690 then
		bot.legsTold = true
		Say (name, "legs", Legs (bot))
	end
	local born = path and path:IsValid () and math.floor ((CurTime () - path:GetAge ()) * 10)
	if born and loco.traced ~= born then
		loco.traced = born
		local parts = {}
		for _, segment in ipairs (path:GetAllSegments () or {}) do
			parts [#parts + 1] = string.format ("%s:%s@%.0f,%.0f,%.0f", TYPES [segment.type] or segment.type,
				IsValid (segment.area) and segment.area:GetID () or "-", segment.pos.x, segment.pos.y, segment.pos.z)
		end
		Say (name, "path", table.concat (parts, " "))
	end
	Say (name, "trace", string.format ("%.0f %.0f %.0f", p.x, p.y, p.z),
		goal and TYPES [goal.type] or "-", goal and IsValid (goal.area) and goal.area:GetID () or "-",
		goal and string.format ("%.0f", (p - goal.pos):Length2D ()) or "-",
		"beside", tostring (loco and loco.traits and loco.traits.beside), "climbing", tostring (bot:IsClimbing ()),
		"top", tostring (pillarTop and bot.BesideTops and (bot:BesideTops () or {}) [pillarTop]))
end

hook.Add ("NextBot2DebugStep", "nb2_plain_bench", function (bot, component, kind, detail)
	if kind == "beside" then Say ("step", component, kind, detail) end
end)

local RunCase

-- Runs the case and writes its result, then the next.
local function StartCase (i, name, case)
	case:Fire ("Start")
	timer.Create ("nb2_plain_bench", 0.5, 0, function ()
		local result = case:Result ()
		if TRACE [name] and math.floor (CurTime () * 2) % 2 == 0 then Trace (name, case) end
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
			return navgenplus.mesh.GenerateMesh (nil)
		end
		Say ("map", game.GetMap (), "gamemode", engine.ActiveGamemode (), "engine",
			nextbot2.engine and (nextbot2.engine.refused or "bound") or "none", "nextsoldier", tostring (nextsoldier))
		RunCase (1)
	end)
end)
