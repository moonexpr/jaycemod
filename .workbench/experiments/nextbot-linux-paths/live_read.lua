-- Reads live_compare.lua's results (NS_SLICE6) as JSON: each pair, then the counts.
local out = NS_SLICE6
if not out then return "not run" end
local counts = { pairs = 0, areas = 0, whole = 0, found = 0, nativeAreas = 0, ties = 0, errors = 0 }
for _, result in ipairs (out.results) do
	counts.pairs = counts.pairs + 1
	if result.error then
		counts.errors = counts.errors + 1
	else
		if result.areas then counts.areas = counts.areas + 1 end
		if result.whole then counts.whole = counts.whole + 1 end
		if result.found == result.luaFound then counts.found = counts.found + 1 end
		if result.nativeAreas then counts.nativeAreas = counts.nativeAreas + 1 end
		if not result.areas and result.cost and result.luaCost and math.abs (result.cost - result.luaCost) < 1e-2 then
			counts.ties = counts.ties + 1
		end
	end
end
return util.TableToJSON ({ status = out.status, roomy = out.roomy, counts = counts, steps = out.steps, results = out.results })
