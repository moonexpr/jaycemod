-- The nb2_debug layer's NOTES (nextbot2.debug.model): what it draws of the live nav annotations
-- around the selected bot, the notes nav_notes holds near it and what they brief it, decided in
-- the model so the view only draws (addons/nextsoldier/docs/nav-annotations-plan.md §3 phase 4).
local T = dofile ("tests/harness.lua")
local Debug = nextbot2.debug.model
local Annotations = nav_notes

-- the areas a drop covers: an area per 100 units of radius, numbered from the drop's x
local function Find (pos, radius)
	local areas = {}
	for i = 0, math.floor (radius / 100) - 1 do areas [#areas + 1] = pos.x + i end
	return areas
end

-- an area's centre: area id n stands at x = n * 10
local function CenterOf (id) return { x = id * 10, y = 0, z = 0 } end

local function Set () return Annotations.New ({ areasNear = Find }) end

local SOLDIER = { class = "npc_soldier", team = 2, player = false, ent = "soldier" }
local ORIGIN = { x = 0, y = 0, z = 0 }

local function Ids (areas, brief)
	local ids = {}
	for _, area in ipairs (areas) do
		if area.brief == brief then ids [#ids + 1] = area.id end
	end
	table.sort (ids)
	return table.concat (ids, " ")
end

T.test ("with no annotator nothing is yielded", function ()
	T.eq (Debug.Annotations (nil, SOLDIER, ORIGIN, 500, CenterOf, 0), nil)
end)

T.test ("the notes within the radius are yielded nearest first, each with whether it binds the bot", function ()
	local set = Set ()
	set:Drop ({ kind = "avoid_pass", pos = { x = 300, y = 0, z = 0 }, radius = 100, name = "far" }, 0)
	set:Drop ({ kind = "no_pass", pos = { x = 100, y = 0, z = 0 }, radius = 100, name = "near" },   0)
	set:Drop (
		{
			kind   = "prefer_pass",
			pos    = { x = 200, y = 0, z = 0 },
			radius = 100,
			name   = "theirs",
			filter = { classes = { "npc_combine" } }
		},
		0
	)
	set:Drop ({ kind = "no_pass", pos = { x = 5000, y = 0, z = 0 }, radius = 100, name = "beyond" }, 0)
	local drawn = Debug.Annotations (set, SOLDIER, ORIGIN, 500, CenterOf, 0)
	local names = {}
	for i, note in ipairs (drawn.notes) do names [i] = note.name end
	T.eq (table.concat (names, " "), "near theirs far", "nearest first, the one beyond the radius left out")
	T.eq (drawn.notes [1].binds,     true,              "an unfiltered note binds it")
	T.eq (drawn.notes [2].binds,     false,             "a note for another class does not")
	T.eq (drawn.notes [1].kind,   "no_pass")
	T.eq (drawn.notes [1].radius, 100)
	T.eq (drawn.notes [3].factor, Annotations.AVOID_FACTOR)
	T.eq (drawn.notes [1].bound,  "every bot")
	T.eq (drawn.notes [2].bound,  "classes npc_combine")
end)

T.test ("a note's whom names every part of its filter, and its life what is left of it", function ()
	local set = Set ()
	set:Drop (
		{
			kind   = "no_pass",
			pos    = { x = 0, y = 0, z = 0 },
			radius = 100,
			life   = 10,
			filter = { classes = { "b", "a" }, players = true, teams = { 3, 2 }, entities = { "x", "y" } }
		},
		5
	)
	local note = Debug.Annotations (set, SOLDIER, ORIGIN, 500, CenterOf, 8).notes [1]
	T.eq (note.bound, "classes a, b; players; teams 2, 3; 2 entities")
	T.eq (note.life,  7,    "dropped at 5 for 10 s, seen at 8")
	T.eq (note.binds, true, "its team binds the soldier")
end)

T.test ("the areas the bot is briefed are yielded within the radius: closed, factored and judged into parts", function ()
	local set = Set ()
	set:Drop ({ kind = "no_pass", pos = { x = 1 }, radius = 200 },                                            0)
	set:Drop ({ kind = "avoid_pass", pos = { x = 20 }, radius = 100, factor = 4 },                            0)
	set:Drop ({ kind = "prefer_pass", pos = { x = 30 }, radius = 100, factor = 2 },                           0)
	set:Drop ({ kind = "no_pass", pos = { x = 90 }, radius = 100 },                                           0)
	set:Drop ({ kind = "no_pass", pos = { x = 40 }, radius = 100, filter = { classes = { "npc_combine" } } }, 0)
	set:SetParts ({ [7] = { links = {} }, [95] = { links = {} } }, function () return 1 end)
	-- area n stands at x = 10 n: within 500 are the areas up to 50
	local drawn = Debug.Annotations (set, SOLDIER, ORIGIN, 500, CenterOf, 0)
	T.eq (Ids (drawn.areas, Debug.BRIEF_CLOSED), "1 2",   "its closed areas near it; area 90 beyond the radius")
	T.eq (Ids (drawn.areas, Debug.BRIEF_FACTOR), "20 30", "its factored areas")
	T.eq (Ids (drawn.areas, Debug.BRIEF_PARTS),  "7",     "its judged areas near it")
	for _, area in ipairs (drawn.areas) do
		if area.id == 20 then T.eq (area.factor, 4, "avoided: dearer") end
		if area.id == 30 then T.eq (area.factor, 0.5, "preferred: cheaper") end
	end
	T.eq (drawn.areas [1].id,       1,  "nearest first")
	T.eq (drawn.areas [1].center.x, 10, "each with its centre to draw at")
end)

T.test ("an area the mesh no longer has is left out", function ()
	local set = Set ()
	set:Drop ({ kind = "no_pass", pos = { x = 1 }, radius = 200 }, 0)
	local function Gone (id) if id == 2 then return nil end return CenterOf (id) end
	T.eq (Ids (Debug.Annotations (set, SOLDIER, ORIGIN, 500, Gone, 0).areas, Debug.BRIEF_CLOSED), "1")
end)

T.test ("a disabled annotator's notes are drawn binding no bot, and brief it nothing", function ()
	local set = Set ()
	set:Drop ({ kind = "no_pass", pos = { x = 1, y = 0, z = 0 }, radius = 200 }, 0)
	set:SetEnabled (false)
	local drawn = Debug.Annotations (set, SOLDIER, ORIGIN, 500, CenterOf, 0)
	T.eq (#drawn.notes,          1)
	T.eq (drawn.notes [1].binds, false)
	T.eq (#drawn.areas,          0)
end)

T.test ("at most MAX_BRIEFED_AREAS areas are yielded, the nearest", function ()
	local set, many = Set (), {}
	for id = 1, Debug.MAX_BRIEFED_AREAS + 10 do many [id] = id end
	set:Drop ({ kind = "no_pass", pos = { x = 0 }, radius = 100, areas = many }, 0)
	local drawn = Debug.Annotations (set, SOLDIER, ORIGIN, 100000, CenterOf, 0)
	T.eq (#drawn.areas,                             Debug.MAX_BRIEFED_AREAS)
	T.eq (drawn.areas [Debug.MAX_BRIEFED_AREAS].id, Debug.MAX_BRIEFED_AREAS)
end)

T.test ("an area under two briefs is yielded once, its briefs in order and its colour the first's", function ()
	local set = Set ()
	set:Drop ({ kind = "no_pass", pos = { x = 5 }, radius = 100 },                0)
	set:Drop ({ kind = "avoid_pass", pos = { x = 6 }, radius = 100, factor = 4 }, 0)
	set:SetParts ({ [5] = { links = {} }, [6] = { links = {} } }, function () return 1 end)
	local drawn = Debug.Annotations (set, SOLDIER, ORIGIN, 500, CenterOf, 0)
	local seen = {}
	for _, area in ipairs (drawn.areas) do seen [area.id] = (seen [area.id] or 0) + 1 end
	T.eq (seen [5], 1, "closed and judged: once")
	T.eq (seen [6], 1, "factored and judged: once")
	for _, area in ipairs (drawn.areas) do
		if area.id == 5 then
			T.eq (area.brief,                      Debug.BRIEF_CLOSED)
			T.eq (table.concat (area.briefs, " "), "closed parts")
			T.eq (Debug.BriefLabel (area),         "#5 closed, parts")
		end
		if area.id == 6 then
			T.eq (area.brief,              Debug.BRIEF_FACTOR)
			T.eq (area.factor,             4)
			T.eq (Debug.BriefLabel (area), "#6 x4, parts")
		end
	end
end)

T.test ("at most MAX_NOTES notes are yielded, the nearest", function ()
	local set = Set ()
	for i = 1, Debug.MAX_NOTES + 5 do
		set:Drop ({ kind = "no_pass", pos = { x = i, y = 0, z = 0 }, radius = 1, name = i }, 0)
	end
	local drawn = Debug.Annotations (set, SOLDIER, ORIGIN, 100000, CenterOf, 0)
	T.eq (#drawn.notes,                       Debug.MAX_NOTES)
	T.eq (drawn.notes [1].name,               1)
	T.eq (drawn.notes [Debug.MAX_NOTES].name, Debug.MAX_NOTES)
end)

T.test ("a note's label says its kind, factor, radius, name, whom it binds and its life", function ()
	T.eq (
		Debug.NoteLabel ({ kind = "avoid_pass", factor = 8, radius = 200, name = "lane", bound = "every bot", binds = true, life = 4 }),
		"avoid_pass x8 r200 lane: every bot, binds it, 4.0 s"
	)
	T.eq (
		Debug.NoteLabel ({ kind = "no_pass", radius = 64, bound = "players", binds = false }),
		"no_pass r64: players, not it"
	)
end)

T.test ("a briefed area's label says why it is drawn", function ()
	local function Area (id, brief, factor) return { id = id, brief = brief, briefs = { brief }, factor = factor } end
	T.eq (Debug.BriefLabel (Area (3, Debug.BRIEF_CLOSED)),      "#3 closed")
	T.eq (Debug.BriefLabel (Area (4, Debug.BRIEF_FACTOR, 8)),   "#4 x8")
	T.eq (Debug.BriefLabel (Area (5, Debug.BRIEF_FACTOR, 0.5)), "#5 x0.5")
	T.eq (Debug.BriefLabel (Area (6, Debug.BRIEF_PARTS)),       "#6 parts")
end)

T.test ("NOTES is a layer drawn for the selected bot alone, and N alone still names NAV", function ()
	local sub = Debug.NewSubscription ()
	sub:SetLayers ({ "NOTES" })
	T.eq (sub:Shows (Debug.NOTES), true)
	local bot = { key = "a", index = 1, class = "base_nextbot2", variant = "base_nextbot2" }
	T.eq (sub:Wants (bot, Debug.NOTES), false, "not selected")
	sub:Select ("a")
	T.eq (sub:Wants (bot, Debug.NOTES), true, "selected")
	T.eq (Debug.LayerNames (Debug.ParseLayers ({}, { "n" })) [1],  Debug.NAV)
	T.eq (Debug.LayerNames (Debug.ParseLayers ({}, { "no" })) [1], Debug.NOTES)
end)

T.finish ()
