-- base_nextbot2's locomotion model: an obstacle's top passed beside. Where the mesh joins two
-- floors only over a pillar's top (the generator's grid missed the floor beside it), a link up
-- past the jump onto a small top is priced as the way round (spec.passBeside), and the walker
-- goes round it on the side its hull clears, to the floor beyond, rather than climb.
local T = dofile ("tests/harness.lua")
local Locomotion = dofile ("addons/nextsoldier/lua/entities/base_nextbot2/locomotion/sv_model.lua")

local function P (x, y, z) return { x = x, y = y, z = z or 0 } end

T.test ("the tops gone round are the areas no wider than BESIDE_TOP either way", function ()
	local tops = Locomotion.BesideTops (
		{
			{ id = 1, sizeX = 32, sizeY = 32 },
			{ id = 2, sizeX = 200, sizeY = 32 },
			{ id = 3, sizeX = Locomotion.BESIDE_TOP, sizeY = Locomotion.BESIDE_TOP }
		}, 16
	)
	T.eq (tops [1] ~= nil, true, "a pillar's top")
	T.eq (tops [2],        nil,  "a long wall's top is no way round")
	T.eq (tops [3] ~= nil, true, "at the size")
end)

T.test ("a top's way round costs half its round and the walker's width past the link", function ()
	local tops = Locomotion.BesideTops ({ { id = 1, sizeX = 32, sizeY = 32 } }, 16)
	T.eq (tops [1], 32 + 2 * 16)
end)

-- A pillar 32 square at (100, 0), the floor beyond it at (200, 0).
local TOP = { center = P (100, 0, 128), extent = 16 }

T.test ("the way round goes by the side nearer the floor beyond, when its hull clears it", function ()
	local route = Locomotion.PassBeside (P (0, 10), P (200, 10), TOP, 16, function () return true end)
	T.eq (route ~= nil, true)
	T.eq (#route,                            3,    "from, beside, the floor beyond")
	T.eq (route [2].y > 0,                   true, "the side the floor beyond lies toward")
	T.eq (route [2].z,                       0,    "beside it on the floor, not its top")
	T.eq (math.abs (route [2].y) >= 16 + 16, true, "clear of it by the walker's width")
end)

T.test ("a side its hull does not clear is passed by for the other", function ()
	local route = Locomotion.PassBeside (P (0, 10), P (200, 10), TOP, 16, function (a, b)
		-- the side the floor beyond lies toward, 40 out, is blocked
		return not (a.y > 20 or b.y > 20)
	end)
	T.eq (route ~= nil,    true)
	T.eq (route [2].y < 0, true)
end)

T.test ("neither side clear: no way round", function ()
	T.eq (Locomotion.PassBeside (P (0, 10), P (200, 10), TOP, 16, function () return false end), nil)
end)

T.finish ()
