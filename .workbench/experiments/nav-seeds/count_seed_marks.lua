-- The mark the nav generator left at each spawn, by the spawn's height over its
-- floor: a hole (no area under the grid point the seed snapped to), a spike (a
-- corner there raised over the floor) or flat. Run on the server (lua_run).
local GRID = 25
local counts = {}
for _, spawn in ipairs (ents.FindByClass ("info_player_teamspawn")) do
	local p = spawn:GetPos ()
	local floor = util.TraceLine ({ start = p + Vector (0, 0, 35.9), endpos = p - Vector (0, 0, 400), mask = MASK_NPCSOLID_BRUSHONLY }).HitPos
	local x, y = math.Round (p.x / GRID) * GRID, math.Round (p.y / GRID) * GRID
	local mark = "flat"
	if not navmesh.GetNavArea (Vector (x, y, floor.z + 1), 20) then
		mark = "hole"
	else
		for _, area in ipairs (navmesh.Find (Vector (x, y, floor.z), 40, 64, 64)) do
			for i = 0, 3 do
				local corner = area:GetCorner (i)
				if math.abs (corner.x - x) < 1 and math.abs (corner.y - y) < 1 and corner.z - floor.z > 2 then mark = "spike" end
			end
		end
	end
	local key = math.Round (p.z - floor.z) .. " over: " .. mark
	counts [key] = (counts [key] or 0) + 1
end
local lines = {}
for key, n in SortedPairs (counts) do lines [#lines + 1] = key .. " x" .. n end
return navmesh.GetNavAreaCount () .. " areas; " .. table.concat (lines, ", ")
