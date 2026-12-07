-- WetSands' host for NavGen+'s obstacles (includes/sv_nav_obstacles.lua): the judgements of the areas
-- props stand over, kept or dropped, handed to every NextBot2 bot as parts through the annotator,
-- a narrowing laid as an avoid_pass on its area; and the searches' own told left without parts.
-- docs/navgenplus-obstacles-plan.md §3, the host.
local T = dofile ("tests/harness.lua")
local NavObstacles = T.require ("includes.sv_nav_obstacles")
local Cells = navgenplus.cells
local Obstruction = navgenplus.obstruction

local Link = Obstruction.Link
local WEST, EAST = Link (1, 3), Link (2, 1)
local WIDE = 32
-- the judging's cell, mp_nav_obstacle_step's default
local STEP = 8

-- A corridor 400 by 80 (area 7), its links at each end, judged against the boxes given.
local function Corridor (boxes)
	local polygons = {}
	for _, b in ipairs (boxes or {}) do
		polygons [#polygons + 1] =
		{
			{ x = b [1], y = b [2] }, { x = b [3], y = b [2] }, { x = b [3], y = b [4] }, { x = b [1], y = b [4] }
		}
	end
	local grid = Cells.New ({ x = 0, y = 0 }, 50, 10, 8, function () return 0 end)
	local sides =
	{
		[WEST] = { from = { x = 0, y = 0 }, to = { x = 0, y = 80 } },
		[EAST] = { from = { x = 400, y = 0 }, to = { x = 400, y = 80 } }
	}
	return Obstruction.JudgeFloor (7, Obstruction.CoverCells (grid, polygons), sides)
end

-- The annotator as the host meets it: what it was told, last first.
local function Annotator ()
	local a = { dropped = {}, removed = {}, parts = nil, component = nil, sets = 0 }
	function a:Drop (spec) self.dropped [#self.dropped + 1] = spec end
	function a:RemoveByName (name) self.removed [#self.removed + 1] = name end
	function a:SetParts (parts, component)
		self.parts, self.component, self.sets = parts, component, self.sets + 1
	end
	return a
end

-- The host, its annotator, and flush (): runs what it deferred to the tick's end, -> how many.
local function New ()
	local annotator, deferred = Annotator (), {}
	local obstacles = NavObstacles.New (
		{
			mapAnnotator = function () return annotator end,
			areaCentre = function (id) return { x = id, y = 0, z = 0 } end,
			runLater = function (fn) deferred [#deferred + 1] = fn end,
			walkerWidth = WIDE,
			cellStep = function () return STEP end
		}
	)
	local function flush ()
		local run = deferred
		deferred = {}
		for _, fn in ipairs (run) do fn () end
		return #run
	end
	return obstacles, annotator, flush
end

T.test ("a severed area is kept, and every bot told its parts", function ()
	local obstacles, annotator, flush = New ()
	obstacles:RecordJudgement (7, Corridor ({ { 160, -10, 240, 90 } }))
	flush ()
	T.eq (obstacles:JudgedCount (),                             1)
	T.eq (table.concat (annotator.parts [7].links [WEST], ","), "1")
	T.eq (table.concat (annotator.parts [7].links [EAST], ","), "2")
	T.eq (annotator.component (7, { x = 20, y = 40 }),          1)
	T.eq (annotator.component (7, { x = 380, y = 40 }),         2)
	T.eq (annotator.component (7, { x = 200, y = 40 }) ~= nil, true, "under the prop: the nearest component")
	T.eq (annotator.component (8, { x = 0, y = 0 }),           nil,  "an area not judged")
	T.eq (#annotator.dropped,                                  0,    "severed, no passage between its links to narrow")
end)

T.test ("a judgement over other cells but routing alike is kept, and no bot told anew", function ()
	local obstacles, annotator, flush = New ()
	obstacles:RecordJudgement (7, Corridor ({ { 160, -10, 240, 90 } }))
	flush ()
	local moved = Corridor ({ { 168, -10, 248, 90 } })
	obstacles:RecordJudgement (7, moved)
	T.eq (flush (), 0, "no parts to hand out: every bot's route stands")
	T.eq (annotator.sets, 1)
	T.eq (obstacles:JudgementOf (7),                      moved, "placed by the cells it covers now")
	T.eq (obstacles:ComponentAt (7, { x = 164, y = 40 }), 1,     "free again, its own component")
end)

T.test ("a judgement that routes as the bare floor is dropped, and the parts told none", function ()
	local obstacles, annotator, flush = New ()
	obstacles:RecordJudgement (7, Corridor ({ { 0, 0, 40, 20 } }))
	flush ()
	T.eq (obstacles:JudgedCount (), 0)
	T.eq (annotator.parts,          nil)
	T.eq (annotator.sets,           1)
end)

T.test ("a passage narrower than the walker is an avoid_pass on its area, named for it", function ()
	local obstacles, annotator, flush = New ()
	obstacles:RecordJudgement (7, Corridor ({ { 160, -10, 240, 64 } }))
	flush ()
	T.eq (obstacles:JudgedCount (), 1)
	local drop = annotator.dropped [1]
	T.eq (drop.kind,                              "avoid_pass")
	T.eq (drop.name,                              "navgenplus:7")
	T.eq (table.concat (drop.areas, ","),         "7")
	T.eq (drop.factor > 1,                        true)
	T.eq (drop.factor <= NavObstacles.MAX_FACTOR, true)
	obstacles:RecordJudgement (7, nil)
	flush ()
	T.eq (annotator.removed [#annotator.removed], "navgenplus:7", "taken up as its prop goes")
	T.eq (#annotator.dropped,       1)
	T.eq (annotator.parts,          nil)
	T.eq (obstacles:JudgedCount (), 0)
end)

-- A cleanup or a round's reset settles many props in one poll: each told, the annotator handed
-- its parts once, at the tick's end (each SetParts is a version every bot repaths on).
T.test ("fifty areas judged in one tick hand the annotator its parts once", function ()
	local obstacles, annotator, flush = New ()
	for id = 1, 50 do
		local judgement = Corridor ({ { 160, -10, 240, 64 } })
		judgement.area = id
		obstacles:RecordJudgement (id, judgement)
	end
	T.eq (annotator.sets, 0, "nothing handed on before the tick's end")
	T.eq (flush (),       1, "one flush deferred")
	T.eq (annotator.sets, 1)
	T.eq (#annotator.dropped, 50, "each area's avoid_pass laid")
	local held = 0
	for _ in pairs (annotator.parts) do held = held + 1 end
	T.eq (held, 50)
	T.eq (flush (), 0, "and nothing left to run")
end)

T.test ("an area judged and cleared in one tick leaves no avoid_pass", function ()
	local obstacles, annotator, flush = New ()
	obstacles:RecordJudgement (7, Corridor ({ { 160, -10, 240, 64 } }))
	obstacles:RecordJudgement (7, nil)
	flush ()
	T.eq (#annotator.dropped, 0)
	T.eq (annotator.parts,    nil)
	T.eq (annotator.sets,     1)
end)

T.test ("the factor rises as the passage narrows, from just over 1 to the most", function ()
	T.eq (NavObstacles.PassFactor (WIDE, WIDE, STEP),                                         NavObstacles.MIN_FACTOR)
	T.eq (NavObstacles.PassFactor (0, WIDE, STEP),                                            NavObstacles.MAX_FACTOR)
	T.eq (NavObstacles.PassFactor (8, WIDE, STEP) > NavObstacles.PassFactor (24, WIDE, STEP), true)
	T.eq (NavObstacles.PassFactor (100, WIDE, STEP),                                          NavObstacles.MIN_FACTOR)
end)

-- An unmeasured price is kept small where a walker fits through: the factor passes TAME_FACTOR
-- only where the passage is narrower than one of the judging's cells.
T.test ("a passage a cell wide or wider is priced at TAME_FACTOR at most", function ()
	for width = STEP, WIDE do
		T.eq (NavObstacles.PassFactor (width, WIDE, STEP) <= NavObstacles.TAME_FACTOR, true, width)
	end
	T.eq (NavObstacles.PassFactor (STEP, WIDE, STEP),                                NavObstacles.TAME_FACTOR)
	T.eq (NavObstacles.PassFactor (STEP / 2, WIDE, STEP) > NavObstacles.TAME_FACTOR, true)
end)

T.test ("a cell as wide as the walker or wider: below it the factor rises, never past the most", function ()
	for _, cellStep in ipairs ({ WIDE, 64 }) do
		for passWidth = 0, WIDE do
			local factor = NavObstacles.PassFactor (passWidth, WIDE, cellStep)
			T.eq (factor == factor and factor >= NavObstacles.MIN_FACTOR and factor <= NavObstacles.MAX_FACTOR, true,
				cellStep .. " " .. passWidth)
		end
		T.eq (NavObstacles.PassFactor (WIDE, WIDE, cellStep), NavObstacles.MIN_FACTOR, cellStep .. ": no narrowing")
	end
end)

-- gm_construct's crate, live: a 48-unit gap, 16 in centre-space for a 32-unit walker, was 4.5
T.test ("a crate's 48-unit gap on a 32-unit walker is priced at TAME_FACTOR at most", function ()
	T.eq (NavObstacles.PassFactor (16, WIDE, STEP) <= NavObstacles.TAME_FACTOR, true)
end)

T.test ("two areas judged: the parts hold both, and either cleared leaves the other", function ()
	local obstacles, annotator, flush = New ()
	local other = Corridor ({ { 160, -10, 240, 90 } })
	other.area = 9
	obstacles:RecordJudgement (7, Corridor ({ { 160, -10, 240, 90 } }))
	flush ()
	obstacles:RecordJudgement (9, other)
	flush ()
	T.eq (annotator.parts [7] ~= nil and annotator.parts [9] ~= nil, true)
	obstacles:RecordJudgement (7, nil)
	flush ()
	T.eq (annotator.parts [7],        nil)
	T.eq (annotator.parts [9] ~= nil, true)
	T.eq (obstacles:JudgedCount (),   1)
end)

T.test ("what the host calls on the annotator, the map's info_annotator answers", function ()
	local file = io.open ("addons/nextsoldier/lua/entities/info_annotator.lua")
	local text = file:read ("*a")
	file:close ()
	for name in pairs (Annotator ()) do
		if type (Annotator () [name]) == "function" then
			T.eq (text:find ("function ENT:" .. name .. " (", 1, true) ~= nil, true, "ENT:" .. name)
		end
	end
end)

T.test ("the searches' own told carries no parts: the props reach NextBot2's cost alone", function ()
	local file = io.open ("addons/sandcastle/gamemodes/wetsands/gamemode/features/npc/sv_routes.lua")
	local text = file:read ("*a")
	file:close ()
	local calls = 0
	for args in text:gmatch ("NavSearch%.Told%s*(%b())") do
		calls = calls + 1
		T.eq (args:find ("parts", 1, true), nil, args)
	end
	T.eq (calls > 0, true, "sv_routes builds its told by NavSearch.Told")
end)

T.finish ()
