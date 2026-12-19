-- Which func_brushes the npc feature saw solid, noted each time its list changes (a change
-- bridges the mesh's seams again and forgets every hull's clearance): by entity index, as the
-- feature keeps them, and by the map's own ids, which a map clean-up does not change.
--
--   dt gmod/lua -f .workbench/experiments/long-ticks/brushes.lua     starts the watch
--   dt gmod/lua 'return util.TableToJSON (BrushWatch.changes)'       what changed, and when
BrushWatch = { changes = {} }
local last

local function MapIds ()
	local ids = {}
	for _, brush in ipairs (ents.FindByClass ("func_brush")) do
		if brush:IsSolid () then ids [#ids + 1] = brush:MapCreationID () end
	end
	table.sort (ids)
	return table.concat (ids, ",")
end

hook.Add ("Tick", "long_ticks_brushes", function ()
	local seen = GAMEMODE:Include ("npc_manager").solidBrushes
	if seen == last then return end
	last = seen
	local changes = BrushWatch.changes
	changes [#changes + 1] = { at = CurTime (), tick = engine.TickCount (), byIndex = seen, byMapId = MapIds () }
end)

return "watching the solid brushes"
