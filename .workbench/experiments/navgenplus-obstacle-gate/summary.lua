-- The gate bench's last run (NAVGENPLUS_GATE) as lines: its counts, each stratum's, and the
-- wrong pairs counted in either, each with how the engine's route went (dt gmod/lua -f summary.lua).
local g = NAVGENPLUS_GATE
if not g then return "no run" end
local function Line (t)
	local words = {}
	for key, value in pairs (t) do
		if type (value) ~= "table" then words [#words + 1] = key .. "=" .. tostring (value) end
	end
	table.sort (words)
	return table.concat (words, " ")
end
local lines = { Line (g) }
if g.cells then
	lines [#lines + 1] = "cells: " .. Line (g.cells) .. " inexact areas=" .. #g.inexact
		.. " untracked=" .. tostring (g.untracked)
end
if g.stale then lines [#lines + 1] = "stale: " .. Line (g.stale) .. " areas=" .. #g.staleAreas end
for name, stratum in pairs (g.strata or {}) do lines [#lines + 1] = name .. ": " .. Line (stratum) end
local function Wrong (nav, engine)
	return nav.found and (not engine.found or engine.length > 1.25 * nav.length)
end
for _, row in ipairs (g.rows or {}) do
	local counted = not row.unplaced and not row.excluded and row.engine
	if counted and Wrong (row.navParts, row.engineParts) and not Wrong (row.nav, row.engine) then
		local e = row.engineParts
		lines [#lines + 1] = string.format (
			"wrong %s %d>%d navP=%s engP=%s rechecks=%d broken=%s engine areas=%d",
			row.stratum, row.start, row.goal, tostring (row.navParts.length and math.floor (row.navParts.length)),
			tostring (e.length and math.floor (e.length)), e.rechecks, tostring (e.broken), #(e.route or {})
		)
	end
end
if g.error then lines [#lines + 1] = "error " .. g.error end
return table.concat (lines, "\n")
