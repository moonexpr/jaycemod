-- The ticks each key was down, as runs ("from-to"), and what each press and release answered.
local spans = {}
for _, key in ipairs ({ "attack", "jump", "use" }) do
	local on, list = nil, {}
	for _, r in ipairs (NB5B.rows) do
		if r [key] and not on then
			on = r.t
		elseif not r [key] and on then
			list [#list + 1] = on .. "-" .. (r.t - 1)
			on = nil
		end
	end
	if on then list [#list + 1] = on .. "-" end
	spans [key] = table.concat (list, ",")
end
local attackCmd = {}
for t = 0, 40 do
	local b = NB5B.cmd [t]
	if b and bit.band (b, IN_ATTACK) ~= 0 then attackCmd [#attackCmd + 1] = t end
end
return util.TableToJSON ({ spans = spans, returned = NB5B.returned, ticks = #NB5B.rows, attack_in_cmd = table.concat (attackCmd, ",") })
