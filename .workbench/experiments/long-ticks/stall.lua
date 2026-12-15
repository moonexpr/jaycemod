-- Which call out of Lua into the engine a stall is in: for a window, every C function Lua
-- calls is timed by a debug hook (the JIT off meanwhile: compiled code runs no hooks), and one
-- longer than the threshold is kept with its name and the Lua that called it. The server runs
-- several times slower while it watches; the window ends by the wall clock.
--
--   dt gmod/lua -f .workbench/experiments/long-ticks/stall.lua    defines StallWatch
--   dt gmod/lua 'return StallWatch.Start (25, 0.2)'               watch 25 s for calls over 200 ms
--   dt gmod/lua 'return util.TableToJSON (StallWatch.found)'      what it kept
StallWatch = { found = {} }
local SysTime, getinfo, sethook, traceback = SysTime, debug.getinfo, debug.sethook, debug.traceback

function StallWatch.Stop ()
	sethook ()
	jit.on ()
end

function StallWatch.Start (seconds, threshold)
	local found = {}
	-- the C functions under way, innermost last: one that calls back into Lua has others begin
	-- and end within it
	local functions, times, depth = {}, {}, 0
	local deadline = SysTime () + seconds
	StallWatch.found = found
	jit.off ()
	jit.flush ()
	sethook (function (event)
		local info = getinfo (2, "Sf")
		if not info or info.what ~= "C" then return end
		if event == "call" then
			depth = depth + 1
			functions [depth], times [depth] = info.func, SysTime ()
			return
		end
		local now = SysTime ()
		-- an error unwinds past returns: back to this function's own call
		local at = depth
		while at > 0 and functions [at] ~= info.func do at = at - 1 end
		if at == 0 then return end
		depth = at - 1
		if now - times [at] > threshold then
			found [#found + 1] =
			{
				ms = (now - times [at]) * 1000,
				name = getinfo (2, "n").name or "?",
				from = traceback ("", 3)
			}
		end
		if now > deadline then StallWatch.Stop () end
	end, "cr")
	return string.format ("timing every call into C for %d s", seconds)
end

return "StallWatch defined"
