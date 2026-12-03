-- base_nextbot2's locomotion model: an obstacle's top passed beside. Where the mesh joins two
-- floors only over a pillar's top (the generator's grid missed the floor beside it), a link up
-- past the jump onto a small top is priced as the way round (spec.passBeside), and the walker
-- goes round it on the side its hull clears, to the floor beyond, rather than climb.
local T = dofile ("tests/harness.lua")
local Locomotion = dofile ("addons/nextsoldier/lua/entities/base_nextbot2/locomotion/sv_model.lua")

local function P (x, y, z) return { x = x, y = y, z = z or 0 } end

local JUMP = 64

-- An area at height z, its linked areas' heights `around`.
local function Area (id, sizeX, sizeY, z, around)
	return { id = id, sizeX = sizeX, sizeY = sizeY, z = z, around = around }
end

T.test ("the tops gone round are the small areas no wider than BESIDE_TOP either way", function ()
	local tops = Locomotion.BesideTops (
		{
			Area (1, 32,                     32,                     128, { 0, 0 }),
			Area (2, 200,                    32,                     128, { 0, 0 }),
			Area (3, Locomotion.BESIDE_TOP, Locomotion.BESIDE_TOP, 128, { 0 })
		}, 16, JUMP
	)
	T.eq (tops [1] ~= nil, true, "a pillar's top")
	T.eq (tops [2],        nil,  "a long wall's top is no way round")
	T.eq (tops [3] ~= nil, true, "at the size")
end)

T.test ("a top is a plateau: every area it joins lies more than a jump below it", function ()
	local tops = Locomotion.BesideTops (
		{
			-- a scrap of a walkway 128 up, joined to the walkway beside it and the ground
			Area (1, 32, 32, 128, { 128, 0 }),
			-- a step a jump up, no top to go round
			Area (2, 32, 32, 64,  { 0 }),
			-- joined to nothing: no floor beyond to go round to
			Area (3, 32, 32, 128, {})
		}, 16, JUMP
	)
	T.eq (tops [1], nil, "a walkway's scrap is climbed onto, not gone round")
	T.eq (tops [2], nil, "a rise the walker jumps")
	T.eq (tops [3], nil, "an island")
end)

T.test ("a top's way round costs half its round and the walker's width past the link", function ()
	local tops = Locomotion.BesideTops ({ Area (1, 32, 32, 128, { 0 }) }, 16, JUMP)
	T.eq (tops [1], 32 + 2 * 16)
end)

-- A pillar 32 square at (100, 0), the floor beyond it at (200, 0).
local TOP = { center = P (100, 0, 128), extent = 16 }

-- Whether a walker of radius 16 swept from a to b keeps clear of the pillar (32 square about
-- (100, 0)) and of walls at y -40 - 16 and 40 + 16 (a corridor 40 clear either side of it).
local function Corridor (a, b)
	for i = 0, 32 do
		local t = i / 32
		local x, y = a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t
		if x + 16 > 84 and x - 16 < 116 and y + 16 > -16 and y - 16 < 16 then return false end
		if y - 16 < -56 or y + 16 > 56 then return false end
	end
	return true
end

T.test ("the way round goes by the side nearer the floor beyond, past the whole top", function ()
	local route = Locomotion.PassBeside (P (0, 10), P (200, 10), TOP, 16, function () return true end)
	T.eq (route ~= nil,        true)
	T.eq (#route,              4, "from, beside its near face, beside its far face, the floor beyond")
	T.eq (route [2].y > 0,     true, "the side the floor beyond lies toward")
	T.eq (route [3].y,         route [2].y, "along it")
	T.eq (route [2].x <= 100 - 16 - 16, true, "before its near face by the walker's width")
	T.eq (route [3].x >= 100 + 16 + 16, true, "past its far face by the walker's width")
	T.eq (route [2].z,         0, "beside it on the floor, not its top")
	T.eq (math.abs (route [2].y) >= 16 + 16, true, "clear of it by the walker's width")
end)

T.test ("a walker close to the top, in a corridor 40 clear beside it, is led round its corners", function ()
	-- dev_nb2_lake's case_pillar: it turns beside the top 28 short of its face
	local route = Locomotion.PassBeside (P (56, 0), P (132, 0), TOP, 16, Corridor)
	T.eq (route ~= nil, true)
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
