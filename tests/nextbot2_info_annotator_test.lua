-- info_annotator: the map's controller of NextBot2's ephemeral nav annotations, as tf_gamerules
-- is TF2's rules (addons/nextsoldier/docs/nav-annotations-plan.md): one a map holds, else one
-- NextBot2 makes; its keyvalues, inputs and outputs; what it tells a bot.
local T = dofile ("tests/harness.lua")

local FILE = T.ADDON_TREES.nextbot2 .. "entities/info_annotator.lua"

-- A world of fakes the entity file runs in: the clock, the nav mesh, the entity factory,
-- the hooks, and the map's named entities.
local function World ()
	local world = { now = 0, hooks = {}, made = {}, named = {}, fired = {} }
	local function Valid (ent) return ent ~= nil and ent ~= world.NULL and not ent.removed end
	world.NULL = { removed = true }
	world.env = setmetatable (
		{
			ENT = {},
			SERVER = true,
			NULL = world.NULL,
			IsValid = Valid,
			-- GMod's: whether a value is an entity (a bot here is a table of its methods)
			isentity = function (value) return type (value) == "table" and value.GetClass ~= nil end,
			CurTime = function () return world.now end,
			tonumber = tonumber,
			navmesh =
			{
				Find = function (pos, radius)
					local areas = {}
					for i = 0, math.floor (radius / 100) - 1 do
						local id = pos.x + i
						areas [#areas + 1] = { GetID = function () return id end }
					end
					return areas
				end
			},
			ents =
			{
				Create = function (class)
					local ent = world.New ()
					world.made [#world.made + 1] = { class = class, ent = ent }
					return ent
				end,
				FindByName = function (name) return { world.named [name] } end
			},
			hook = { Add = function (event, id, fn) world.hooks [event] = fn end },
			nextbot2 = nextbot2
		},
		{ __index = _G }
	)
	local chunk = assert (loadfile (FILE))
	setfenv (chunk, world.env) ()
	world.ENT = world.env.ENT
	-- an entity of the class, as GMod makes one: its table's methods, Spawn running Initialize
	function world.New ()
		local ent = setmetatable ({}, { __index = world.ENT })
		function ent:Spawn () self:Initialize () end
		function ent:Remove () self.removed = true end
		function ent:NextThink () end
		function ent:SetNotSolid () end
		function ent:TriggerOutput (output, activator, data) world.fired [#world.fired + 1] = { output, data } end
		-- GMod's base_entity keeps an output under the name it is stored by, and fires it by name
		function ent:StoreOutput (name)
			self.stored = self.stored or {}
			self.stored [name] = true
		end
		return ent
	end
	return world
end

local function Bot (class, team, player)
	return
	{
		GetClass = function () return class end,
		Team = function () return team end,
		IsPlayer = function () return player end
	}
end

T.test ("a map without one is given one, and every caller gets that one", function ()
	local world = World ()
	local annotator = world.env.nav_notes.Annotator ()
	T.eq (#world.made,                      1,                "made once")
	T.eq (world.made [1].class,             "info_annotator", "of its class")
	T.eq (world.env.nav_notes.Annotator (), annotator,        "the same thereafter")
end)

T.test ("a map's own annotator is the one, with its keyvalues", function ()
	local world = World ()
	local placed = world.New ()
	placed:KeyValue ("avoidfactor",  "5")
	placed:KeyValue ("preferfactor", "3")
	placed:Spawn ()
	T.eq (world.env.nav_notes.Annotator (), placed, "the map's")
	T.eq (#world.made,                      0,      "none made")
	placed:Drop ({ kind = "avoid_pass", pos = { x = 1 }, radius = 100 })
	T.eq (placed:BriefBot (Bot ("npc_x", 2, false)).factors [1], 5, "its avoid factor the default")
end)

T.test ("a map's annotator that starts disabled binds no bot until enabled", function ()
	local world = World ()
	local placed = world.New ()
	placed:KeyValue ("startdisabled", "1")
	placed:Spawn ()
	placed:Drop ({ kind = "no_pass", pos = { x = 1 }, radius = 100 })
	T.eq (placed:BriefBot (Bot ("npc_x", 2, false)).closed [1], nil, "disabled")
	placed:AcceptInput ("Enable", nil, nil, "")
	T.eq (placed:BriefBot (Bot ("npc_x", 2, false)).closed [1], true, "enabled")
	placed:AcceptInput ("Disable", nil, nil, "")
	T.eq (placed:BriefBot (Bot ("npc_x", 2, false)).closed [1], nil, "disabled again")
end)

T.test ("a bot is told by its class, its team and whether it is a player", function ()
	local world = World ()
	local annotator = world.env.nav_notes.Annotator ()
	annotator:Drop ({ kind = "no_pass", pos = { x = 1 }, radius = 100, filter = { teams = { 3 } } })
	annotator:Drop ({ kind = "no_pass", pos = { x = 2 }, radius = 100, filter = { players = true } })
	local bot = Bot ("player", 3, true)
	annotator:Drop ({ kind = "no_pass", pos = { x = 4 }, radius = 100, filter = { entities = { bot } } })
	local told = annotator:BriefBot (bot)
	T.eq (told.closed [1],                                         true, "its team")
	T.eq (told.closed [2],                                         true, "a player")
	T.eq (told.closed [4],                                         true, "itself")
	T.eq (annotator:BriefBot (Bot ("npc_x", 2, false)).closed [1], nil,  "another team")
end)

T.test ("nav_notes.FindAt finds the map's notes at a point; Filter takes a bot or an audience", function ()
	local world = World ()
	local annotator = world.env.nav_notes.Annotator ()
	local origin = { x = 0, y = 0, z = 0 }
	annotator:Drop ({ kind = "no_pass", pos = origin, radius = 100, name = "blu", filter = { teams = { 3 } } })
	annotator:Drop ({ kind = "no_pass", pos = origin, radius = 100, name = "all" })
	local function Names (found)
		local names = {}
		for note in found do names [#names + 1] = note.name end
		return table.concat (names, ", ")
	end
	local found = world.env.nav_notes.FindAt (origin)
	T.eq (Names (found), "blu, all", "anyone: every note")
	T.eq (Names (found:Filter (Bot ("npc_x", 3, false))), "blu, all", "a bot of team 3, read as BriefBot reads it")
	T.eq (Names (found:Filter (Bot ("npc_x", 2, false))), "all", "a bot of another team")
	T.eq (Names (found:Filter ({ class = "npc_x", team = 3 })), "blu, all", "an audience given as a filter reads one")
	T.eq (Names (world.env.nav_notes.FindAt ({ x = 500, y = 0, z = 0 }, 10)), "", "nowhere near")
end)

-- The mode's host says the team a bot fights for, as the port's other methods are called: a method
-- on the host (WetSands' Host:TeamOf, which once was handed the bot as its self).
T.test ("a bot's team is the host's to say, asked as a method of the host", function ()
	local world = World ()
	local host = { teams = { npc_x = 3 } }
	function host:TeamOf (ent) return self.teams [ent:GetClass ()] end
	local saved = nextbot2.host.current
	nextbot2.host.current = host
	local annotator = world.env.nav_notes.Annotator ()
	annotator:Drop ({ kind = "no_pass", pos = { x = 1 }, radius = 100, filter = { teams = { 3 } } })
	local ok, told = pcall (annotator.BriefBot, annotator, Bot ("npc_x", 2, false))
	nextbot2.host.current = saved
	T.eq (ok,                                  true, tostring (told))
	T.eq (ok and told.closed [1] or "unbound", true, "the host's team, not the bot's own")
end)

T.test ("a map's outputs are kept under the names they fire by, however the map spells them", function ()
	local world = World ()
	local placed = world.New ()
	placed:KeyValue ("ondropped", "relay,Trigger,,0,-1")
	placed:KeyValue ("OnExpired", "relay,Trigger,,0,-1")
	T.eq (placed.stored and placed.stored.OnDropped, true, "OnDropped")
	T.eq (placed.stored and placed.stored.OnExpired, true, "OnExpired")
end)

T.test ("a drop fires OnDropped and an expiry OnExpired, each with the annotation's name", function ()
	local world = World ()
	local annotator = world.env.nav_notes.Annotator ()
	annotator:Drop ({ kind = "no_pass", pos = { x = 1 }, radius = 100, life = 5, name = "smoke" })
	T.eq (world.fired [1] [1], "OnDropped", "dropped")
	T.eq (world.fired [1] [2], "smoke",     "its name")
	world.now = 4
	annotator:Think ()
	T.eq (#world.fired, 1, "not yet")
	world.now = 5
	annotator:Think ()
	T.eq (world.fired [2] [1],                                     "OnExpired", "expired")
	T.eq (world.fired [2] [2],                                     "smoke",     "its name")
	T.eq (annotator:BriefBot (Bot ("npc_x", 2, false)).closed [1], nil,         "gone")
end)

T.test ("the map drops one at a named entity, every bot bound, and removes it by name", function ()
	local world = World ()
	local annotator = world.env.nav_notes.Annotator ()
	world.named.lane_north = { GetPos = function () return { x = 20, y = 0, z = 0 } end }
	annotator:AcceptInput ("Drop", nil, nil, "avoid_pass lane_north 200 30")
	local told = annotator:BriefBot (Bot ("npc_x", 2, false))
	T.eq (told.factors [20], 8, "at the entity, avoid's default")
	T.eq (told.factors [21], 8, "its radius")
	annotator:AcceptInput ("Remove", nil, nil, "lane_north")
	T.eq (annotator:BriefBot (Bot ("npc_x", 2, false)).factors [20], nil, "removed by its target's name")
	annotator:AcceptInput ("Drop",      nil, nil, "no_pass lane_north 100")
	annotator:AcceptInput ("RemoveAll", nil, nil, "")
	T.eq (annotator:BriefBot (Bot ("npc_x", 2, false)).closed [20], nil, "all removed")
end)

T.test ("Lua removes its own drops by name through the entity", function ()
	local world = World ()
	local annotator = world.env.nav_notes.Annotator ()
	annotator:Drop ({ kind = "avoid_pass", pos = { x = 1 }, radius = 100, name = "navgenplus:20", areas = { 20 } })
	T.eq (annotator:BriefBot (Bot ("npc_x", 2, false)).factors [20], 8)
	T.eq (annotator:RemoveByName ("navgenplus:20"), 1, "how many")
	T.eq (annotator:BriefBot (Bot ("npc_x", 2, false)).factors [20], nil)
	T.eq (annotator:RemoveByName ("navgenplus:20"),                  0)
end)

T.test ("a host's parts are told every bot through the entity, and cleared", function ()
	local world = World ()
	local annotator = world.env.nav_notes.Annotator ()
	local parts = { [20] = { links = {} } }
	local function Component () return 1 end
	annotator:SetParts (parts, Component)
	T.eq (annotator:BriefBot (Bot ("npc_x", 2, false)).parts,     parts)
	T.eq (annotator:BriefBot (Bot ("npc_x", 2, false)).component, Component)
	annotator:SetParts (nil, nil)
	T.eq (annotator:BriefBot (Bot ("npc_x", 2, false)).parts, nil, "cleared")
end)

T.test ("a map's Drop naming no entity, or not one, drops nothing and says so", function ()
	local world = World ()
	local annotator = world.env.nav_notes.Annotator ()
	local said
	world.env.ErrorNoHalt = function (text) said = text end
	annotator:AcceptInput ("Drop", nil, nil, "no_pass nowhere 100")
	T.eq (annotator.annotations:Count (), 0, "nothing dropped")
	assert (said and said:find ("nowhere", 1, true), tostring (said))
	said = nil
	world.named.here = { GetPos = function () return { x = 1 } end }
	annotator:AcceptInput ("Drop", nil, nil, "maybe_pass here 100")
	T.eq (annotator.annotations:Count (), 0, "nothing dropped")
	assert (said and said:find ("annotation", 1, true), tostring (said))
end)

T.test ("after a cleanup, a made annotator is made again", function ()
	local world = World ()
	local first = world.env.nav_notes.Annotator ()
	first:Remove ()
	world.hooks.PostCleanupMap ()
	local again = world.env.nav_notes.Annotator ()
	T.eq (again ~= first, true, "a new one")
	T.eq (#world.made,    2,    "made again")
end)

T.test ("what prices a bot's path is its closed areas and factors, or nothing where none binds it", function ()
	local world = World ()
	local annotator = world.env.nav_notes.Annotator ()
	local bot = Bot ("player", 3, true)
	T.eq (annotator:BriefPathCost (bot), nil, "no annotation: nothing for a spec to carry")
	annotator:Drop ({ kind = "must_pass", pos = { x = 9 }, radius = 100 })
	T.eq (annotator:BriefPathCost (bot), nil, "a place to pass prices no link")
	annotator:Drop ({ kind = "no_pass", pos = { x = 1 }, radius = 100, filter = { teams = { 3 } } })
	local told = annotator:BriefPathCost (bot)
	T.eq (told.closed [1], true, "the area closed to its team")
	T.eq (told, annotator:BriefBot (bot), "the one told, as a spec's annotations")
	T.eq (annotator:BriefPathCost (Bot ("npc_x", 2, false)), nil, "another team's bot is bound by none")
end)

-- nav_notes.Iterator (): the map's notes in drop order, as GMod's iterators walk theirs (for i,
-- note in nav_notes.Iterator () do): ipairs over the annotator's own list, no table built a loop.
local function Walk (iterator)
	local names = {}
	for i, note in iterator () do names [#names + 1] = i .. "=" .. note.name end
	return table.concat (names, " ")
end

T.test ("nav_notes.Iterator walks nothing with no annotator, and makes none", function ()
	local world = World ()
	T.eq (Walk (world.env.nav_notes.Iterator), "", "an empty walk")
	T.eq (#world.made,                         0,  "no annotator made")
end)

T.test ("nav_notes.Iterator walks the map's notes in drop order, a change seen by the next loop", function ()
	local world = World ()
	local annotator = world.env.nav_notes.Annotator ()
	local Iterator = world.env.nav_notes.Iterator
	T.eq (Walk (Iterator), "", "none dropped")
	annotator:Drop ({ kind = "no_pass", pos = { x = 1 }, radius = 100, name = "a" })
	local b = annotator:Drop ({ kind = "no_pass", pos = { x = 2 }, radius = 100, name = "b" })
	T.eq (Walk (Iterator),                                    "1=a 2=b", "in drop order")
	T.eq (select (2, Iterator ()) == select (2, Iterator ()), true,      "the same list while unchanged")
	annotator:Drop ({ kind = "no_pass", pos = { x = 3 }, radius = 100, name = "c" })
	T.eq (Walk (Iterator), "1=a 2=b 3=c", "a drop seen")
	b:Remove ()
	T.eq (Walk (Iterator), "1=a 2=c", "a removed note not walked")
	annotator:Remove ()
	T.eq (Walk (Iterator), "", "the annotator removed: nothing")
end)

T.finish ()
