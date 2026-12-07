-- Whether every move into an area, by a side or a ladder either way, crosses a key NavGen+'s judging
-- names in that area (Plan.LinkSides of mesh.obstacles' Area): a key unnamed reads as covered, and no
-- route enters a judged area by it. Also the ladder index's time. (dt gmod/lua -f naming.lua)
local O, Plan = navgenplus.mesh.obstacles, navgenplus.obstacles
local Link = wetsands.navsearch.Link
local REVERSE = { [0] = 2, 3, 0, 1, 5, 4 }
-- The links' hook clears the index and judges again what is judged, which makes it again when
-- anything is (a map's own props): so the cold time is the hook's, the index and those judgements.
local judged = #O.JudgedAreas ()
local began = SysTime ()
hook.Run (navgenplus.mesh.links.LINKED)
local ladders = O.LadderIndex ()
local indexMs = (SysTime () - began) * 1000
began = SysTime ()
local again = O.LadderIndex ()
local warmMs = (SysTime () - began) * 1000
assert (again == ladders, "the index was made again")
local cache = {}
local function Sides (x)
	local id = x:GetID ()
	if cache [id] == nil then
		local ok, sides = pcall (Plan.LinkSides, O.AreaShape (x, ladders))
		cache [id] = ok and sides or false
	end
	return cache [id]
end
local moves, unnamed, failed, sample = 0, 0, 0, {}
local function Check (from, x, how)
	moves = moves + 1
	local sides = Sides (x)
	if not sides then failed = failed + 1 return end
	if sides [Link (from:GetID (), REVERSE [how])] == nil then
		unnamed = unnamed + 1
		if #sample < 5 then sample [#sample + 1] = from:GetID () .. ">" .. x:GetID () .. " how " .. how end
	end
end
for _, n in ipairs (navmesh.GetAllNavAreas ()) do
	for nd = 0, 3 do
		for _, x in ipairs (n:GetAdjacentAreasAtSide (nd)) do Check (n, x, nd) end
	end
	for _, l in ipairs (n:GetLaddersAtSide (0)) do
		for _, f in ipairs ({ "GetTopForwardArea", "GetTopLeftArea", "GetTopRightArea", "GetTopBehindArea" }) do
			local head = l [f] (l)
			if IsValid (head) then Check (n, head, 4) end
		end
	end
	for _, l in ipairs (n:GetLaddersAtSide (1)) do
		local foot = l:GetBottomArea ()
		if IsValid (foot) then Check (n, foot, 5) end
	end
end
local nl = 0
for _ in pairs (ladders) do nl = nl + 1 end
return game.GetMap () .. " moves " .. moves .. " unnamed " .. unnamed .. " refused " .. failed
	.. " areas-with-ladders " .. nl .. " index " .. string.format ("%.2f cold (hook, %d judged) %.3f warm", indexMs, judged, warmMs)
	.. " ms "
	.. table.concat (sample, " | ")
