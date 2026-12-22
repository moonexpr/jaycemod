-- Curated hotfixes for the stock CS:S maps (sv_nav_hotfixes.lua): the nav
-- links that run through walls, named by where their two areas are so they
-- hold when a mesh is generated again, cut as the map loads.
local T = dofile ("tests/harness.lua")

local FILE = "wetsands/gamemode/sv_nav_hotfixes.lua"
local MAPS = { "cs_office", "cs_assault", "cs_compound", "cs_havana", "cs_italy", "cs_militia" }

local function Apart (a, b)
	local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
	return math.sqrt (dx * dx + dy * dy + dz * dz)
end

-- The glue run on a map whose mesh has an area `off` units east of every place asked for: what it
-- cut ({ a, b }, the two areas' centres, a link cut one way) and removed (centres).
local function Run (map, off)
	local cut, removed, hooks = {}, {}, {}
	local function Area (center)
		local area = {}
		function area:GetCenter () return center end
		function area:Disconnect (other) cut [#cut + 1] = { center, other:GetCenter () } end
		function area:Remove () removed [#removed + 1] = center end
		return area
	end
	local env = setmetatable (
		{
			WS = {},
			print = function () end,
			Vector = function (x, y, z) return { x = x, y = y, z = z } end,
			game = { GetMap = function () return map end },
			hook = { Add = function (event, _, fn) hooks [event] = fn end },
			navmesh =
			{
				IsLoaded = function () return true end,
				GetNearestNavArea = function (pos) return Area ({ x = pos.x + (off or 0), y = pos.y, z = pos.z }) end
			}
		},
		{ __index = _G }
	)
	setfenv (assert (loadfile (T.File (FILE))), env) ()
	hooks.InitPostEntity ()
	return cut, removed
end

T.test ("cs_office has its fix: the strip at the Terrorist spawn's exit is cut from the room through the wall", function ()
	local cut = Run ("cs_office")
	T.eq (#cut >= 2,                                                             true, "a link to cut, both ways")
	T.eq (#cut % 2,                                                              0, "each both ways")
	T.eq (cut [1] [1],                                                           cut [2] [2], "back")
	T.eq (cut [1] [2],                                                           cut [2] [1], "and forth")
	T.eq (type (cut [1] [1].x) == "number" and type (cut [1] [2].y) == "number", true, "named by positions")
end)

T.test ("a map with no fixes, and one that is not CS:S's, has none", function ()
	local cut, removed = Run ("cs_italy")
	T.eq (#cut + #removed, 0, "none on cs_italy")
	cut, removed = Run ("gm_construct")
	T.eq (#cut + #removed, 0, "none")
end)

T.test ("a fix finds its area by position, within a tolerance", function ()
	local cut, removed = Run ("cs_office", 10)
	T.eq (#cut > 0 and #removed > 0, true, "close")
	cut, removed = Run ("cs_office", 100)
	T.eq (#cut + #removed, 0, "too far")
end)

T.test ("every fix on every map names two different places", function ()
	for _, map in ipairs (MAPS) do
		for _, link in ipairs ((Run (map))) do
			T.eq (Apart (link [1], link [2]) > 48, true, map .. ": the two areas are apart")
		end
	end
end)

-- The nav areas on the lids of cs_office's dumpsters, which soldiers climbed
-- and hostages followed them onto: named one by one (a radius round each
-- dumpster also took ledges and the floor above), removed as the map loads.
T.test ("cs_office's dumpster lids are listed one by one", function ()
	local _, removed = Run ("cs_office")
	T.eq (#removed, 11, "eleven lid areas")
	for _, at in ipairs (removed) do
		T.eq (type (at.x) == "number" and type (at.z) == "number", true, "a position")
	end
	local _, elsewhere = Run ("gm_construct")
	T.eq (#elsewhere, 0, "none elsewhere")
end)

T.test ("no two areas listed on a map are the same place", function ()
	for _, map in ipairs (MAPS) do
		local _, removed = Run (map)
		for i = 1, #removed do
			for j = i + 1, #removed do T.eq (Apart (removed [i], removed [j]) > 24, true, map .. " " .. i .. "," .. j) end
		end
	end
end)

T.finish ()
