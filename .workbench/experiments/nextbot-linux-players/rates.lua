-- How often the engine calls each component's Update on a bot player: per tick, and calls per tick.
local engine = nextbot2.engine
NB5R = { ticks = {}, frames = {} }
local function counter (name)
	return function (self, ply, interval)
		local tick = _G.engine.TickCount ()
		local per = NB5R.ticks [name] or {}
		per [tick] = (per [tick] or 0) + 1
		NB5R.ticks [name] = per
		NB5R.trace = NB5R.trace or (name == "body.Update" and debug.traceback ()) or nil
	end
end
engine.Actor (NB5.ply, "locomotion", { Update = counter ("loco.Update") })
engine.Actor (NB5.ply, "body",       { Update = counter ("body.Update") })
engine.Actor (NB5.ply, "vision",     { Update = counter ("vision.Update") })
NB5R.tick0 = _G.engine.TickCount ()
timer.Simple (1, function ()
	NB5R.tick1 = _G.engine.TickCount ()
	local out = {}
	for name, per in pairs (NB5R.ticks) do
		local calls, ticks, most = 0, 0, 0
		for _, n in pairs (per) do calls, ticks, most = calls + n, ticks + 1, math.max (most, n) end
		out [name] = { calls = calls, ticks = ticks, most_in_a_tick = most }
	end
	NB5R.out = out
end)
return _G.engine.TickInterval ()
