-- nav_notes: the ephemeral nav annotations info_annotator holds
-- (addons/nextsoldier/docs/nav-annotations-plan.md): what binds a bot, as one told.
local T = dofile ("tests/harness.lua")
local Annotations = nav_notes

-- the areas a drop covers: an area per 100 units of radius, numbered from the drop's x
local finds = 0
local function Find (pos, radius)
	finds = finds + 1
	local areas = {}
	for i = 0, math.floor (radius / 100) - 1 do areas [#areas + 1] = pos.x + i end
	return areas
end

local function Set (defaults) return Annotations.New ({ areasNear = Find, defaults = defaults }) end

local SOLDIER = { class = "npc_soldier", team = 2, player = false, ent = "soldier" }
local BOT = { class = "player", team = 3, player = true, ent = "bot" }

T.test ("an annotation with no filter binds every bot", function ()
	local set = Set ()
	set:Drop ({ kind = "avoid_pass", pos = { x = 10 }, radius = 100 }, 0)
	T.eq (set:BriefBot (SOLDIER).factors [10], Annotations.AVOID_FACTOR, "a soldier")
	T.eq (set:BriefBot (BOT).factors [10],     Annotations.AVOID_FACTOR, "a bot player")
end)

T.test ("a filter binds a bot by its class, itself, its being a player, or its team", function ()
	local set = Set ()
	set:Drop ({ kind = "no_pass", pos = { x = 1 }, radius = 100, filter = { classes = { "npc_soldier" } } }, 0)
	set:Drop ({ kind = "no_pass", pos = { x = 2 }, radius = 100, filter = { entities = { "bot" } } },        0)
	set:Drop ({ kind = "no_pass", pos = { x = 3 }, radius = 100, filter = { players = true } },              0)
	set:Drop ({ kind = "no_pass", pos = { x = 4 }, radius = 100, filter = { teams = { 2 } } },               0)
	local soldier, bot = set:BriefBot (SOLDIER).closed, set:BriefBot (BOT).closed
	T.eq (soldier [1], true, "its class")
	T.eq (bot [1],     nil,  "not another's class")
	T.eq (bot [2],     true, "itself")
	T.eq (soldier [2], nil,  "not another entity")
	T.eq (bot [3],     true, "a player")
	T.eq (soldier [3], nil,  "not a player")
	T.eq (soldier [4], true, "its team")
	T.eq (bot [4],     nil,  "not another team")
end)

T.test ("factors on one area multiply; avoid multiplies, prefer divides", function ()
	local set = Set ()
	set:Drop ({ kind = "avoid_pass", pos = { x = 7 }, radius = 100, factor = 8 },  0)
	set:Drop ({ kind = "prefer_pass", pos = { x = 7 }, radius = 100, factor = 4 }, 0)
	set:Drop ({ kind = "prefer_pass", pos = { x = 8 }, radius = 100, factor = 4 }, 0)
	local told = set:BriefBot (SOLDIER)
	T.eq (told.factors [7], 2,    "8 then a quarter")
	T.eq (told.factors [8], 0.25, "a quarter")
end)

T.test ("no_pass beats every factor on its areas", function ()
	local set = Set ()
	set:Drop ({ kind = "prefer_pass", pos = { x = 5 }, radius = 200, factor = 4 }, 0)
	set:Drop ({ kind = "no_pass", pos = { x = 5 }, radius = 100 },                 0)
	local told = set:BriefBot (SOLDIER)
	T.eq (told.closed [5],  true, "closed")
	T.eq (told.factors [5], nil,  "no factor where closed")
	T.eq (told.factors [6], 0.25, "the rest of the prefer")
end)

T.test ("must_pass is told as a waypoint, not a cost", function ()
	local set = Set ()
	local note = set:Drop ({ kind = "must_pass", pos = { x = 9, y = 1, z = 2 }, radius = 100 }, 0)
	local told = set:BriefBot (SOLDIER)
	T.eq (#told.must,       1,    "one waypoint")
	T.eq (told.must [1],    note, "the annotation itself")
	T.eq (told.closed [9],  nil,  "not closed")
	T.eq (told.factors [9], nil,  "not priced")
end)

T.test ("an annotation's areas are found once, as it is dropped", function ()
	local set = Set ()
	finds = 0
	local note = set:Drop ({ kind = "avoid_pass", pos = { x = 1 }, radius = 300 }, 0)
	set:BriefBot (SOLDIER)
	set:BriefBot (BOT)
	T.eq (finds,       1, "found once")
	T.eq (#note.areas, 3, "the areas its radius covers")
end)

T.test ("a drop given its areas (a brush's) takes them as they are, and finds none", function ()
	local set = Set ()
	finds = 0
	local note = set:Drop ({ kind = "must_pass", pos = { x = 0 }, radius = 64, areas = { 11, 12 } }, 0)
	T.eq (finds,          0,  "found none")
	T.eq (note.areas [2], 12, "its own")
	local ok, err = pcall (set.Drop, set, { kind = "no_pass", pos = { x = 0 }, radius = 64, areas = 3 }, 0)
	T.eq (ok, false, "areas not a list")
	assert (tostring (err):find ("annotation", 1, true), tostring (err))
end)

T.test ("the annotator's defaults are a drop's factor when it gives none", function ()
	local set = Set ({ avoid = 5, prefer = 3 })
	set:Drop ({ kind = "avoid_pass", pos = { x = 1 }, radius = 100 },  0)
	set:Drop ({ kind = "prefer_pass", pos = { x = 2 }, radius = 100 }, 0)
	local told = set:BriefBot (SOLDIER)
	T.eq (told.factors [1], 5,     "avoid")
	T.eq (told.factors [2], 1 / 3, "prefer")
end)

T.test ("an annotation expires at its life's end, and the version moves on", function ()
	local set = Set ()
	local note = set:Drop ({ kind = "no_pass", pos = { x = 1 }, radius = 100, life = 10 }, 100)
	local version = set:Version ()
	T.eq (#set:Expire (109), 0, "alive at 109")
	local expired = set:Expire (110)
	T.eq (expired [1],                       note, "expired at 110")
	T.eq (set:BriefBot (SOLDIER).closed [1], nil,  "no longer binds")
	T.eq (set:Version () > version,          true, "a new version")
	T.eq (#set:Expire (500),                 0,    "expired once")
end)

T.test ("an annotation without a life lasts until removed", function ()
	local set = Set ()
	local note = set:Drop ({ kind = "no_pass", pos = { x = 1 }, radius = 100 }, 0)
	T.eq (#set:Expire (1e9), 0, "still there")
	note:Remove ()
	T.eq (set:BriefBot (SOLDIER).closed [1], nil, "removed by its handle")
	note:Remove ()
end)

T.test ("annotations are removed by name, or all at once", function ()
	local set = Set ()
	set:Drop ({ kind = "no_pass", pos = { x = 1 }, radius = 100, name = "gate" }, 0)
	set:Drop ({ kind = "no_pass", pos = { x = 2 }, radius = 100, name = "gate" }, 0)
	set:Drop ({ kind = "no_pass", pos = { x = 3 }, radius = 100 },                0)
	T.eq (set:RemoveByName ("gate"),         2,    "both named so")
	T.eq (set:BriefBot (SOLDIER).closed [3], true, "the other kept")
	set:RemoveAll ()
	T.eq (set:Count (), 0, "none left")
end)

T.test ("a disabled set binds no bot, and binds again when enabled", function ()
	local set = Set ()
	set:Drop ({ kind = "no_pass", pos = { x = 1 }, radius = 100 }, 0)
	set:SetEnabled (false)
	T.eq (set:BriefBot (SOLDIER).closed [1], nil, "disabled")
	set:SetEnabled (true)
	T.eq (set:BriefBot (SOLDIER).closed [1], true, "enabled")
end)

T.test ("bots alike share one told until an annotation changes", function ()
	local set = Set ()
	set:Drop ({ kind = "no_pass", pos = { x = 1 }, radius = 100 }, 0)
	local first = set:BriefBot (SOLDIER)
	T.eq (set:BriefBot ({ class = "npc_soldier", team = 2, player = false, ent = "other" }), first, "the same audience")
	set:Drop ({ kind = "no_pass", pos = { x = 2 }, radius = 100 }, 0)
	T.eq (set:BriefBot (SOLDIER) ~= first, true, "a new told after a drop")
end)

T.test ("a bot an entity filter names is told apart from the rest of its audience", function ()
	local set = Set ()
	set:Drop ({ kind = "no_pass", pos = { x = 1 }, radius = 100, filter = { entities = { "soldier" } } }, 0)
	local twin = { class = "npc_soldier", team = 2, player = false, ent = "twin" }
	T.eq (set:BriefBot (SOLDIER).closed [1], true, "the one named")
	T.eq (set:BriefBot (twin).closed [1],    nil,  "not its twin")
end)

-- the names of the notes found, in the order the found notes iterate
local function Names (found)
	local names = {}
	for note in found do names [#names + 1] = note.name end
	return table.concat (names, ", ")
end

T.test ("FindAt finds the notes whose radius reaches within its own of a point, nearest first", function ()
	local set = Set ()
	set:Drop ({ kind = "no_pass", pos = { x = 0, y = 0, z = 0 }, radius = 100, name = "under" },     0)
	set:Drop ({ kind = "avoid_pass", pos = { x = 150, y = 0, z = 0 }, radius = 100, name = "near" }, 0)
	set:Drop ({ kind = "must_pass", pos = { x = 300, y = 0, z = 0 }, radius = 100, name = "far" },   0)
	local at = { x = 40, y = 0, z = 0 }
	T.eq (Names (set:FindAt (at, 10)), "under, near", "within 10 of 40: the first's 100 and the second's 100 reach")
	T.eq (Names (set:FindAt (at, 200)), "under, near, far", "within 200: all three, nearest centre first")
	T.eq (Names (set:FindAt ({ x = 500, y = 0, z = 0 }, 10)), "", "none reaches")
end)

T.test ("FindAt's radius is FIND_RADIUS when none is given", function ()
	local set = Set ()
	T.eq (Annotations.FIND_RADIUS, 32, "32 units")
	set:Drop ({ kind = "no_pass", pos = { x = 0, y = 0, z = 0 }, radius = 100, name = "edge" }, 0)
	T.eq (Names (set:FindAt ({ x = 130, y = 0, z = 0 })), "edge", "130 away: its 100 and 32 reach")
	T.eq (Names (set:FindAt ({ x = 140, y = 0, z = 0 })), "",     "140 away: they do not")
end)

T.test ("FindAt measures in three dimensions", function ()
	local set = Set ()
	set:Drop ({ kind = "no_pass", pos = { x = 0, y = 0, z = 0 }, radius = 100, name = "floor" }, 0)
	T.eq (Names (set:FindAt ({ x = 0, y = 0, z = 500 }, 32)), "", "a storey above is not at it")
end)

T.test ("FindAt finds every note held; Binding keeps those binding an audience", function ()
	local set = Set ()
	local origin = { x = 0, y = 0, z = 0 }
	set:Drop ({ kind = "no_pass", pos = origin, radius = 100, name = "all" },                                    0)
	set:Drop ({ kind = "no_pass", pos = origin, radius = 100, name = "red", filter = { teams = { 2 } } },        0)
	set:Drop ({ kind = "no_pass", pos = origin, radius = 100, name = "bot", filter = { entities = { "bot" } } }, 0)
	local found = set:FindAt (origin)
	T.eq (Names (found),                   "all, red, bot", "every note, in drop order at one distance")
	T.eq (Names (found:Binding (SOLDIER)), "all, red",      "a soldier of team 2")
	T.eq (Names (found:Binding (BOT)),     "all, bot",      "the bot its entity filter names")
	T.eq (Names (found),                   "all, red, bot", "filtering leaves what it filtered whole")
end)

T.test ("Binding finds nothing in a disabled set, which binds no bot", function ()
	local set = Set ()
	local origin = { x = 0, y = 0, z = 0 }
	set:Drop ({ kind = "no_pass", pos = origin, radius = 100, name = "held" }, 0)
	set:SetEnabled (false)
	T.eq (Names (set:FindAt (origin):Binding (SOLDIER)), "",     "binds nobody")
	T.eq (Names (set:FindAt (origin)),                   "held", "still held, for whoever looks")
end)

T.test ("Binding reads an audience through the set's audienceOf port", function ()
	local set = Annotations.New (
		{
			areasNear  = Find,
			audienceOf = function (bot) return { class = bot.kind, team = 0, player = false, ent = bot } end
		}
	)
	local origin = { x = 0, y = 0, z = 0 }
	set:Drop ({ kind = "no_pass", pos = origin, radius = 100, name = "ours", filter = { classes = { "ours" } } }, 0)
	T.eq (Names (set:FindAt (origin):Binding ({ kind = "ours" })),   "ours", "a bot of the class")
	T.eq (Names (set:FindAt (origin):Binding ({ kind = "theirs" })), "",     "a bot of another")
end)

T.test ("Where keeps the notes a predicate keeps, and filters chain", function ()
	local set = Set ()
	local origin = { x = 0, y = 0, z = 0 }
	set:Drop ({ kind = "no_pass", pos = origin, radius = 100, name = "wall" },                              0)
	set:Drop ({ kind = "must_pass", pos = origin, radius = 100, name = "gate" },                            0)
	set:Drop ({ kind = "must_pass", pos = origin, radius = 100, name = "red", filter = { teams = { 2 } } }, 0)
	local function Must (note) return note.kind == "must_pass" end
	T.eq (Names (set:FindAt (origin):Where (Must)),               "gate, red", "the must_pass notes")
	T.eq (Names (set:FindAt (origin):Where (Must):Binding (BOT)), "gate",      "and of them, those binding a bot")
	T.eq (Names (set:FindAt (origin):Binding (BOT):Where (Must)), "gate",      "in either order")
end)

T.test ("the notes found iterate again from the start, and loops over them nest", function ()
	local set = Set ()
	local origin = { x = 0, y = 0, z = 0 }
	set:Drop ({ kind = "no_pass", pos = origin, radius = 100, name = "a" }, 0)
	set:Drop ({ kind = "no_pass", pos = origin, radius = 100, name = "b" }, 0)
	local found = set:FindAt (origin)
	T.eq (Names (found), "a, b", "once")
	T.eq (Names (found), "a, b", "again")
	local seen = {}
	for outer in found do
		for inner in found do seen [#seen + 1] = outer.name .. inner.name end
	end
	T.eq (table.concat (seen, " "), "aa ab ba bb", "a loop inside another over the same notes")
end)

T.test ("Count counts the notes found; List hands them back as a fresh list", function ()
	local set = Set ()
	local origin = { x = 0, y = 0, z = 0 }
	set:Drop ({ kind = "no_pass", pos = origin, radius = 100, name = "kept" }, 0)
	local found = set:FindAt (origin)
	T.eq (found:Count (),                                      1, "one")
	T.eq (set:FindAt ({ x = 500, y = 0, z = 0 }, 10):Count (), 0, "none")
	local list = found:List ()
	T.eq (list [1].name, "kept", "the note")
	list [1] = nil
	T.eq (Names (found), "kept", "changing the list changes nothing found")
end)

T.test ("a drop that is not one is refused as it is made", function ()
	local set = Set ()
	local function Refused (spec, why)
		local ok, err = pcall (set.Drop, set, spec, 0)
		T.eq (ok, false, why)
		assert (tostring (err):find ("annotation", 1, true), tostring (err))
	end
	Refused ({ kind = "sometimes_pass", pos = { x = 0 }, radius = 100 }, "an unknown kind")
	Refused ({ kind = "no_pass", radius = 100 }, "no position")
	Refused ({ kind = "no_pass", pos = { x = 0 }, radius = 0 }, "no radius")
	Refused ({ kind = "no_pass", pos = { x = 0 }, radius = 100, life = 0 }, "no life")
	Refused ({ kind = "avoid_pass", pos = { x = 0 }, radius = 100, factor = 1 }, "a factor changing nothing")
	Refused ({ kind = "no_pass", pos = { x = 0 }, radius = 100, factor = 2 }, "a factor on a kind with none")
	Refused ({ kind = "no_pass", pos = { x = 0 }, radius = 100, filter = { squads = {} } }, "an unknown filter key")
	T.eq (set:Count (), 0, "nothing kept")
end)

T.finish ()
