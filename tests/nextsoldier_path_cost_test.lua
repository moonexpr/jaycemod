-- nextbot2.locomotion.path_cost: a NextBot's path cost as one native function, held to its
-- Lua twin (base_nextbot2's locomotion model, PricedInLua) move by move: the bound, the hull's clearance,
-- the mode's strategy, the base rule (walkable rise, sprint jumps, the class's extra, a link's
-- length). And what only the native does: no Lua asked where the clearance and the sprint
-- jumps are already known.
local T = dofile ("tests/harness.lua")
T.native ("nextbot2")
local Native = nextbot2.locomotion.path_cost
-- base_nextbot2's locomotion model (locomotion/sv_model.lua), whose rules these are
local Locomotion = dofile ("addons/nextsoldier/lua/entities/base_nextbot2/locomotion/sv_model.lua")

assert (type (Native) == "table", "nextbot2.locomotion.path_cost, published by the binary")

-- A vector as GMod's answers Distance.
local function Vec (x, y, z)
	return
	{
		x = x, y = y, z = z,
		Distance = function (self, other)
			local dx, dy, dz = self.x - other.x, self.y - other.y, self.z - other.z
			return math.sqrt (dx * dx + dy * dy + dz * dz)
		end
	}
end

-- Areas as the engine passes them: an id, a centre, the search's cost so far, and the rise to
-- each neighbour.
local function Area (id, x, soFar, rises)
	return
	{
		id = id,
		IsValid = function () return true end,
		GetID = function (self) return self.id end,
		GetCenter = function () return Vec (x, 0, 0) end,
		GetCostSoFar = function () return soFar end,
		ComputeAdjacentConnectionHeightChange = function (self, other) return (rises or {}) [other.id] or 0 end
	}
end

local function Ladder (length)
	return { IsValid = function () return true end, GetLength = function () return length end }
end

-- A hull's clearance: its memo tables and Area/Link, which fill them and count their calls.
local function Clearance (areaFits, linkFits)
	local clearance = { areas = {}, links = {}, asked = 0 }
	function clearance:Area (area)
		self.asked = self.asked + 1
		local fits = areaFits [area.id] ~= false
		self.areas [area.id] = fits
		return fits
	end
	function clearance:Link (from, to)
		self.asked = self.asked + 1
		local fits = not (linkFits [from.id] and linkFits [from.id] [to.id] == false)
		self.links [from.id] = self.links [from.id] or {}
		self.links [from.id] [to.id] = fits
		return fits
	end
	return clearance
end

-- The laid sprint jumps as navmesh.GetSprintLinks keeps them: links [from] [to] = true, from
-- "from>to" keys.
local function Sprints (laid)
	local links = {}
	for key in pairs (laid) do
		local a, b = key:match ("^(%d+)>(%d+)$")
		a, b = tonumber (a), tonumber (b)
		links [a] = links [a] or {}
		links [a] [b] = true
	end
	return links
end

local LIMITS = { jumpHeight = 64, deathDropHeight = 200 }

local function Spec (fields)
	local spec = { jumpHeight = LIMITS.jumpHeight, deathDropHeight = LIMITS.deathDropHeight }
	for key, value in pairs (fields or {}) do spec [key] = value end
	return spec
end

-- Both prices of one move, the native's first.
local function Both (spec, area, from, ladder, length)
	local native = Native.New (spec) (area, from, ladder, nil, length)
	local lua = Locomotion.PricedInLua (spec) (area, from, ladder, nil, length)
	return native, lua
end

local function Same (what, spec, area, from, ladder, length, expected)
	local native, lua = Both (spec, area, from, ladder, length)
	T.eq (native, lua, what .. ": the native as its Lua twin")
	if expected ~= nil then T.eq (native, expected, what) end
end

local A, B = Area (1, 0, 0), Area (2, 100, 50, { [3] = 80, [4] = -250 })
local C, D = Area (3, 150, 0), Area (4, 160, 0)

T.test ("the first area costs nothing", function ()
	Same ("no fromArea", Spec (), A, nil, nil, nil, 0)
end)

T.test ("the base rule: so far, plus the link's length, a step's or the centres'", function ()
	Same ("centres",                              Spec (), A, B, nil,          nil, 150)
	Same ("a step's length",                      Spec (), A, B, nil,          30,  80)
	Same ("a step of 0: the centres",             Spec (), A, B, nil,          0,   150)
	Same ("a ladder's length, its rise left out", Spec (), C, B, Ladder (120), nil, 170)
end)

T.test ("a rise past the jump or a drop past death is refused", function ()
	Same ("too high", Spec (), C, B, nil, nil, -1)
	Same ("too deep", Spec (), D, B, nil, nil, -1)
end)

T.test ("a rise past the jump onto a top the spec passes beside costs the way round it", function ()
	-- spec.passBeside [id]: an obstacle's top the walker goes round, not over, and the way
	-- round's length past the link's
	Same ("passed beside",                  Spec ({ passBeside = { [3] = 30 } }), C, B, nil, nil, 130)
	Same ("another top named",              Spec ({ passBeside = { [9] = 30 } }), C, B, nil, nil, -1)
	Same ("a deadly drop is no top",        Spec ({ passBeside = { [4] = 30 } }), D, B, nil, nil, -1)
	Same ("a walkable rise costs no more",  Spec ({ passBeside = { [1] = 30 } }), A, B, nil, nil, 150)
	Same ("the class's extra added too",    Spec ({ passBeside = { [3] = 30 }, extra = function () return 5 end }), C, B, nil, nil, 135)
	Same ("the hull's refusal still holds", Spec ({ passBeside = { [3] = 30 }, clearance = Clearance ({ [3] = false }, {}) }), C, B, nil, nil, -1)
end)

T.test ("a route past the bound is refused", function ()
	Same ("past",  Spec ({ bound = 40 }), A, B, nil, nil, -1)
	Same ("at it", Spec ({ bound = 50 }), A, B, nil, nil, 150)
end)

T.test ("the hull's clearance refuses an area or a link it does not fit, a ladder no link", function ()
	Same ("area",     Spec ({ clearance = Clearance ({ [1] = false }, {}) }),           A, B, nil,         nil, -1)
	Same ("link",     Spec ({ clearance = Clearance ({}, { [2] = { [1] = false } }) }), A, B, nil,         nil, -1)
	Same ("fits",     Spec ({ clearance = Clearance ({}, {}) }),                        A, B, nil,         nil, 150)
	Same ("a ladder", Spec ({ clearance = Clearance ({}, { [2] = { [1] = false } }) }), A, B, Ladder (10), nil, 60)
end)

T.test ("the mode's strategy prices the move in place of the base rule, told the fit", function ()
	-- each Same asks it twice, the native's then the twin's; a nil told is still counted
	local told, asked = {}, 0
	local function Cost (area, from, ladder, elevator, length, fits)
		asked = asked + 1
		told [asked] = fits
		return from:GetCostSoFar () + 7
	end
	Same ("its price", Spec ({ cost = Cost }), C, B, nil, nil, 57)
	T.eq (told [1], nil, "no clearance: no verdict")
	Same ("told it fits", Spec ({ cost = Cost, clearance = Clearance ({}, {}) }), A, B, nil, nil, 57)
	T.eq (told [3], true)
	Same ("told it does not", Spec ({ cost = Cost, clearance = Clearance ({ [1] = false }, {}) }), A, B, nil, nil, 57)
	T.eq (told [5], false)
end)

T.test ("a laid sprint jump is taken only by a bot that makes it", function ()
	local sprints = Sprints ({ ["2>1"] = { from = {}, to = {} } })
	Same ("none makes it", Spec ({ sprints = sprints }),                                            A, B, nil, nil, -1)
	Same ("it does",       Spec ({ sprints = sprints, sprintJump = function () return true end }),  A, B, nil, nil, 150)
	Same ("it does not",   Spec ({ sprints = sprints, sprintJump = function () return false end }), A, B, nil, nil, -1)
	Same ("no jump laid",  Spec ({ sprints = Sprints ({}) }),                                       A, B, nil, nil, 150)
end)

T.test ("the class adds to a move, or refuses it below 0", function ()
	Same ("adds",    Spec ({ extra = function () return 25 end }),  A, B, nil, nil, 175)
	Same ("refuses", Spec ({ extra = function () return -1 end }),  A, B, nil, nil, -1)
	Same ("nothing", Spec ({ extra = function () return nil end }), A, B, nil, nil, 150)
end)

T.test ("the annotations close an area, or scale a step into it, the class's extra too", function ()
	local function Annotated (closed, factors, fields)
		local spec = Spec (fields)
		spec.annotations = { closed = closed, factors = factors }
		return spec
	end
	Same ("closed",                             Annotated ({ [1] = true }, {}), A, B, nil, nil, -1)
	Same ("avoided: twice",                     Annotated ({}, { [1] = 2 }), A, B, nil, nil, 250)
	Same ("preferred: half",                    Annotated ({}, { [1] = 0.5 }), A, B, nil, nil, 100)
	Same ("the extra scaled too",               Annotated ({}, { [1] = 2 }, { extra = function () return 25 end }), A, B, nil, nil, 300)
	Same ("another area's factor",              Annotated ({ [9] = true }, { [9] = 4 }), A, B, nil, nil, 150)
	Same ("the first area still costs nothing", Annotated ({ [1] = true }, {}), A, nil, nil, nil, 0)
end)

-- A registered pricer in the spec (spec.pricer, and its Lua twin in spec.pricerTwin): a
-- strategy's model as NextSoldier's path walker, the handle its binary registers and the twin its
-- Lua gives, held to the war's calculator over a snapshot of the same mesh (wetsands.navsearch's
-- Calculator of the strategy): the same closed areas, spawn rooms and uncrossable links, move by
-- move.
local NavSearch = wetsands.navsearch
local HL2 = T.require ("foundation.wetsands.path.hl2")
local TFBot = T.require ("foundation.wetsands.path.tfbot")
local PathWalker = nextsoldier.locomotion.path_walker
nextsoldier.engine = T.NextSoldierEngine ()

-- A spec priced by the model's walker: its handle and its twin, then the fields given.
local function Walked (model, fields)
	local spec = {}
	spec.pricer, spec.pricerTwin = PathWalker.New (model)
	for key, value in pairs (fields or {}) do spec [key] = value end
	return spec
end

-- An area as the engine passes it, its centre anywhere and its NAV_MESH_* attributes read.
local function Placed (id, x, y, z, soFar, attributes, rises)
	return
	{
		id = id,
		IsValid = function () return true end,
		GetID = function (self) return self.id end,
		GetCenter = function () return Vec (x, y, z) end,
		GetCostSoFar = function () return soFar end,
		GetAttributes = function () return attributes end,
		ComputeAdjacentConnectionHeightChange = function (self, other) return rises [other.id] or 0 end
	}
end

local CROUCH, JUMP = HL2.NAV_MESH_CROUCH, HL2.NAV_MESH_JUMP

-- id, centre, cost so far, attributes, and its floor links: to -> rise
local PLACES =
{
	{ 1, 0, 0, 0, 0, 0, { [2] = 0, [3] = 18, [5] = 5.25 } },
	{ 2, 100, 0, 0, 50, CROUCH, { [1] = 0, [3] = 71.5, [5] = -1000 } },
	{ 3, 100, 100, 18, 75.5, JUMP, { [2] = -71.5, [4] = 72, [6] = -1000.5 } },
	{ 4, 0, 100, 90, 120, 0, { [3] = -72, [5] = 17.75 } },
	{ 5, 200, 0, 5, 33.25, CROUCH + JUMP, { [1] = -5.25, [6] = 18 } },
	{ 6, 200, 100, 23, 210, 0, { [5] = -18, [4] = 0 } }
}
-- a ladder from 1 up to 4, and its length
local LADDER_FROM, LADDER_TO, LADDER_LENGTH = 1, 4, 120
local CLOSED = { [6] = true }
local ROOMS = { [4] = 3, [5] = 2 }
local UNCROSSABLE = { [1] = { [2] = true, [4] = true }, [6] = { [4] = true } }
-- the hull refuses area 3, and the opening 5 -> 1
local AREA_FITS, LINK_FITS = { [3] = false }, { [5] = { [1] = false } }

local function Places ()
	local areas, mesh = {}, NavSearch.Mesh ()
	for _, p in ipairs (PLACES) do
		areas [p [1]] = Placed (p [1], p [2], p [3], p [4], p [5], p [6], p [7])
		mesh:Area (p [1], p [2], p [3], p [4], p [6])
	end
	for _, p in ipairs (PLACES) do
		local from = areas [p [1]]
		local tos = {}
		for to in pairs (p [7]) do tos [#tos + 1] = to end
		table.sort (tos)
		for _, to in ipairs (tos) do
			local distance = areas [to]:GetCenter ():Distance (from:GetCenter ())
			mesh:Link (p [1], to, distance, p [7] [to], 0)
		end
	end
	mesh:Ladder (LADDER_FROM, LADDER_TO, LADDER_LENGTH, 4)
	mesh:Seal ()
	return areas, mesh
end

local SOLDIER = { entIndex = 3, now = 25, team = 2, route = TFBot.DEFAULT_ROUTE, miniBoss = false }

local WALKED =
{
	{ "hl2", HL2, { HL2.SOLDIER_LIMITS, HL2.LIMITS } },
	{ "tfbot", TFBot, { HL2.SOLDIER_LIMITS, { stepHeight = 18, jumpHeight = 72, deathDropHeight = 200 } } }
}

for _, walked in ipairs (WALKED) do
	local name, strategy = walked [1], walked [2]
	T.test (name .. "'s walker prices each move as the war's calculator does, its handle natively and its twin in Lua",
		function ()
			local areas, mesh = Places ()
			local known = NavSearch.Told (mesh, { closed = CLOSED, rooms = ROOMS, uncrossable = UNCROSSABLE })
			local moves = {}
			for _, p in ipairs (PLACES) do
				for to in pairs (p [7]) do moves [#moves + 1] = { p [1], to } end
			end
			moves [#moves + 1] = { LADDER_FROM, LADDER_TO, Ladder (LADDER_LENGTH) }
			local priced, refused = 0, 0
			for _, limits in ipairs (walked [3]) do
				local calculator = NavSearch.Calculator (known, strategy, limits, SOLDIER)
				for _, length in ipairs ({ false, 30 }) do
					for _, move in ipairs (moves) do
						local from, to, ladder = areas [move [1]], areas [move [2]], move [3]
						length = length or nil
						local fits = AREA_FITS [to.id] ~= false
							and (ladder ~= nil or not (LINK_FITS [from.id] and LINK_FITS [from.id] [to.id] == false))
						local expected = calculator (to, from, ladder, nil, length, fits)
						local spec = Walked (strategy.Model (limits, SOLDIER),
							{
								rooms = ROOMS,
								uncrossable = UNCROSSABLE,
								annotations = { closed = CLOSED, factors = {} },
								clearance = Clearance (AREA_FITS, LINK_FITS)
							}
						)
						local what = string.format ("%d -> %d, length %s, jump %s", from.id, to.id, tostring (length),
							limits.jumpHeight)
						local native, lua = Both (spec, to, from, ladder, length)
						T.eq (native, expected, what .. ": the handle")
						T.eq (lua,    expected, what .. ": its twin")
						if expected == -1 then refused = refused + 1 else priced = priced + 1 end
					end
				end
			end
			T.eq (priced > 0 and refused > 0, true, "the moves reach both answers")
		end
	)
end

T.test ("under a pricer, a closed annotation refuses the area and a factor scales the step alone", function ()
	local areas = Places ()
	local from, to = areas [1], areas [5]
	local function Annotated (annotations)
		return Walked (HL2.Model (HL2.SOLDIER_LIMITS, SOLDIER), { annotations = annotations })
	end
	local plain = Both (Annotated (nil), to, from)
	T.eq (plain > from:GetCostSoFar (), true, "priced")
	Same ("closed", Annotated ({ closed = { [5] = true }, factors = {} }), to, from, nil, nil, -1)
	Same ("avoided: eight", Annotated ({ closed = {}, factors = { [5] = 8 } }), to, from, nil, nil,
		from:GetCostSoFar () + (plain - from:GetCostSoFar ()) * 8)
	Same ("another area's", Annotated ({ closed = { [9] = true }, factors = { [9] = 8 } }), to, from, nil, nil, plain)
end)

T.test ("a pricer that reads no attributes is asked of none, by the handle and by the twin", function ()
	local Ground = T.require ("foundation.wetsands.path.ground")
	-- areas with no GetAttributes: asking would be an error
	Same ("the ground's walker", Walked (Ground.Model (HL2.SOLDIER_LIMITS, SOLDIER)), A, B, nil, nil, 150)
end)

T.test ("a spec with both a cost and a pricer is refused, naming both", function ()
	local spec = Walked (HL2.Model (HL2.SOLDIER_LIMITS, SOLDIER), { cost = function () return 1 end })
	for what, make in pairs ({ native = Native.New, twin = Locomotion.PricedInLua }) do
		local ok, why = pcall (make, spec)
		T.eq (ok,                                                  false, what)
		T.eq (tostring (why):find ("spec.cost", 1, true) ~= nil,   true,  what .. ": " .. tostring (why))
		T.eq (tostring (why):find ("spec.pricer", 1, true) ~= nil, true,  what .. ": " .. tostring (why))
	end
end)

T.test ("a pricer's spec is read as it is given: all but a handle, its twin or a table refused by name", function ()
	local model = HL2.Model (HL2.SOLDIER_LIMITS, SOLDIER)
	for what, make in pairs ({ native = Native.New, twin = Locomotion.PricedInLua }) do
		local ok, why = pcall (make, Walked (model, { rooms = 3 }))
		T.eq (ok,                                                 false, what .. ": rooms")
		T.eq (tostring (why):find ("spec.rooms", 1, true) ~= nil, true,  what .. ": " .. tostring (why))
		ok, why = pcall (make, Walked (model, { uncrossable = 3 }))
		T.eq (ok,                                                       false, what .. ": uncrossable")
		T.eq (tostring (why):find ("spec.uncrossable", 1, true) ~= nil, true,  what .. ": " .. tostring (why))
	end
	-- the native prices by the handle alone: a model, or any other userdata, is no handle
	for what, value in pairs ({ ["a model"] = model, ["a number"] = 3, ["another userdata"] = newproxy (true) }) do
		local ok, why = pcall (Native.New, { pricer = value })
		T.eq (ok,                                                  false, what)
		T.eq (tostring (why):find ("spec.pricer", 1, true) ~= nil, true,  what .. ": " .. tostring (why))
	end
	local _, twin = PathWalker.New (model)
	local ok, why = pcall (Native.New, { pricerTwin = twin })
	T.eq (ok,                                                      false, "the native, given the twin alone")
	T.eq (tostring (why):find ("spec.pricerTwin", 1, true) ~= nil, true,  tostring (why))
	-- the twin prices by the twin alone: a handle without it cannot be priced in Lua
	ok, why = pcall (Locomotion.PricedInLua, { pricer = (PathWalker.New (model)) })
	T.eq (ok,                                                      false, "the twin, given the handle alone")
	T.eq (tostring (why):find ("spec.pricerTwin", 1, true) ~= nil, true,  tostring (why))
	ok, why = pcall (Locomotion.PricedInLua, { pricerTwin = function () return 1 end })
	T.eq (ok,                                                      false, "a twin that is no table")
	T.eq (tostring (why):find ("spec.pricerTwin", 1, true) ~= nil, true,  tostring (why))
end)

T.test ("annotations are the base rule's: a spec whose strategy prices its own is refused", function ()
	local spec = Spec ({ cost = function () return 1 end, annotations = { closed = {}, factors = {} } })
	local ok, why = pcall (Native.New, spec)
	T.eq (ok,                                                       false, "the native")
	T.eq (tostring (why):find ("spec.annotations", 1, true) ~= nil, true,  tostring (why))
	ok, why = pcall (Locomotion.PricedInLua, spec)
	T.eq (ok,                                                       false, "its twin")
	T.eq (tostring (why):find ("spec.annotations", 1, true) ~= nil, true,  tostring (why))
end)

T.test ("the native asks no Lua for a clearance already known", function ()
	local clearance = Clearance ({}, {})
	local cost = Native.New (Spec ({ clearance = clearance }))
	T.eq (cost (A, B), 150)
	T.eq (clearance.asked, 2, "the area and the link, asked once")
	T.eq (cost (A, B), 150)
	T.eq (clearance.asked, 2, "then read from its memo")
end)

T.test ("the native asks a bot once a link whether it makes a sprint jump", function ()
	local asked = 0
	local spec = Spec (
		{
			sprints = Sprints ({ ["2>1"] = {} }),
			sprintJump = function () asked = asked + 1 return true end
		}
	)
	local cost = Native.New (spec)
	cost (A, B)
	cost (A, B)
	T.eq (asked, 1)
end)

T.test ("the twin asks a bot once a link across its searches, its verdicts kept (sprintTold)", function ()
	local asked, told = 0, {}
	local function Spec_ ()
		return Spec (
			{
				sprints = Sprints ({ ["2>1"] = {} }),
				sprintJump = function () asked = asked + 1 return true end,
				sprintTold = told
			}
		)
	end
	T.eq (Locomotion.PricedInLua (Spec_ ()) (A, B), 150)
	T.eq (Locomotion.PricedInLua (Spec_ ()) (A, B), 150, "a second search")
	T.eq (asked, 1)
	T.eq (told [2] [1], true, "kept")
end)

T.test ("a search prices at most spec.links links: past them each is refused", function ()
	for _, make in ipairs ({ Native.New, Locomotion.PricedInLua }) do
		local cost = make (Spec ({ links = 2 }))
		T.eq (cost (A, nil), 0, "the first area is no link")
		T.eq (cost (A, B), 150)
		T.eq (cost (A, B), 150)
		T.eq (cost (A, B), -1, "the third link")
	end
	Same ("no limit", Spec (), A, B, nil, nil, 150)
end)

T.test ("a spec it cannot price is refused, naming the field", function ()
	local ok, why = pcall (Native.New, {})
	T.eq (ok, false)
	T.eq (tostring (why):find ("jumpHeight", 1, true) ~= nil, true, tostring (why))
	ok, why = pcall (Native.New, Spec ({ cost = 3 }))
	T.eq (tostring (why):find ("spec.cost is a function", 1, true) ~= nil, true, tostring (why))
	ok, why = pcall (Native.New, Spec ({ bound = "far" }))
	T.eq (tostring (why):find ("spec.bound is a number", 1, true) ~= nil, true, tostring (why))
	ok, why = pcall (Native.New, Spec ({ passBeside = 30 }))
	T.eq (tostring (why):find ("spec.passBeside is a table", 1, true) ~= nil, true, tostring (why))
end)

T.test ("a handle collected releases its walker, and the function made of it keeps it until then", function ()
	local cost = Native.New (Walked (HL2.Model (HL2.SOLDIER_LIMITS, SOLDIER)))
	collectgarbage ()
	collectgarbage ()
	local areas = Places ()
	T.eq (cost (areas [5], areas [1]) > 0, true, "still priced: the function holds its handle")
end)

T.test ("once its binary closes, a walker prices nothing: each move refused, and a new function too", function ()
	local areas = Places ()
	local spec = Walked (HL2.Model (HL2.SOLDIER_LIMITS, SOLDIER))
	local cost = Native.New (spec)
	T.eq (cost (areas [5], areas [1]) > 0, true, "priced while its binary is loaded")
	-- GMod's exit point of gmsv_nextsoldier: its walkers released through NextBot2
	local close
	for _, extension in ipairs ({ ".dylib", ".so" }) do
		local binary = "addons/nextsoldier/native/target/release/libnextsoldier" .. extension
		close = close or package.loadlib (binary, "gmod13_close")
	end
	assert (close, "libnextsoldier's gmod13_close") ()
	T.eq (cost (areas [5], areas [1]), -1, "refused once released")
	T.eq (cost (areas [1], nil),       0,  "the first area still costs nothing")
	local ok, why = pcall (Native.New, spec)
	T.eq (ok,                                                                false, "a function of a released handle")
	T.eq (tostring (why):find ("released", 1, true) ~= nil,                  true, tostring (why))
	T.eq (type ((PathWalker.New (HL2.Model (HL2.SOLDIER_LIMITS, SOLDIER)))), "userdata", "another is made after")
end)

T.finish ()
