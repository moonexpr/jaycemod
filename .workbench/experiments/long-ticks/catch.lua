-- Catches the server's long ticks with what ran in them, for a window, then takes itself off:
--
--   dt gmod/lua -f .workbench/experiments/long-ticks/catch.lua     defines LongTicks
--   dt gmod/lua 'return LongTicks.Start (150, 0.1)'                 wrap, watch 150 s, unwrap
--   dt gmod/lua 'return LongTicks.Data ()'                          the window as JSON (run.py)
--
-- It wraps every hook, in place, every function of nextbot2.engine (the binary's entries Lua
-- calls), WS.BridgeNavGaps, and, by what each was asked for, Player:Give, Entity:SetModel and
-- ents.Create (the first use of a weapon or a model loads it). A tick is the time from one Tick
-- hook to the next. Within a tick it keeps the outermost wrapped calls in order (name, start,
-- end), so a long tick is told apart three ways: the time in Lua's hooks by name, the longest
-- stretch between two of them (the engine's own time, or Lua no hook of ours ran), and the
-- entries, each with its count and time (and over the whole window, the most demanding of
-- them). It notes the Lua heap at each tick (a fall is a collection finishing), and whatever a
-- source registered with LongTicks.Counter answers for the tick (the binary's own timers, read
-- once a tick).
--
-- The wrappers add two SysTime calls a call. A hook added while a window is open is not
-- wrapped, and shows as time between hooks.
LongTicks = LongTicks or {}
local P = LongTicks

local SysTime, unpack, maxn, collectgarbage = SysTime, unpack, table.maxn, collectgarbage
local TICK_HOOK, WINDOW_TIMER = "long_ticks_tick", "long_ticks_window"
-- How many of a long tick's calls, gaps and entries are kept.
local KEPT = 8
-- The outermost calls of one tick kept in order: past it the tick's later calls only add up.
local SEQUENCE_MOST = 8192

P.counters = P.counters or {}

-- A source of figures for each tick: read () → a table of numbers for the tick just ended
-- (and resets itself). Kept with a long tick's record under name.
function P.Counter (name, read)
	P.counters [name] = read
end

-- What a hook's own arguments add to its name in a tick's sequence: what the engine printed,
-- so the stretch after it is told by its last words.
local SPEW_KEPT = 60
local DETAILS =
{
	EngineSpew = function (_, text) return " \"" .. string.sub (string.gsub (tostring (text), "%s+", " "), 1, SPEW_KEPT) .. "\"" end
}

local function Wrapped (run, name, fn, outer, detail)
	local plain = name
	return function (...)
		local tick = run.tick
		if detail then name = plain .. detail (...) end
		local started = SysTime ()
		local top = outer and tick.depth == 0
		if outer then tick.depth = tick.depth + 1 end
		local results = { fn (...) }
		local ended = SysTime ()
		if outer then tick.depth = tick.depth - 1 end
		local took = ended - started
		if top then
			local n = tick.calls + 1
			tick.calls = n
			if n <= SEQUENCE_MOST then
				tick.names [n], tick.starts [n], tick.ends [n] = name, started, ended
			end
		elseif not outer then
			local entry = tick.entries [name]
			if not entry then
				entry = { n = 0, t = 0, worst = 0 }
				tick.entries [name] = entry
			end
			entry.n, entry.t = entry.n + 1, entry.t + took
			if took > entry.worst then entry.worst = took end
		end
		return unpack (results, 1, maxn (results))
	end
end

local function HookName (event, id)
	return event .. "/" .. (type (id) == "string" and id or tostring (id))
end

-- Every hook wrapped where the hook library keeps it: ULib's own table (by priority) where
-- ULib is, else GMod's.
local function WrapHooks (run)
	if hook.GetULibTable then
		for event, priorities in pairs (hook.GetULibTable ()) do
			for _, hooks in pairs (priorities) do
				for id, entry in pairs (hooks) do
					if not (event == "Tick" and id == TICK_HOOK) then
						local fn = entry.fn
						local wrapper = Wrapped (run, HookName (event, id), fn, true, DETAILS [event])
						entry.fn = wrapper
						run.restore [#run.restore + 1] = function ()
							if entry.fn == wrapper then entry.fn = fn end
						end
					end
				end
			end
		end
		return
	end
	for event, hooks in pairs (hook.GetTable ()) do
		for id, fn in pairs (hooks) do
			local wrapper = Wrapped (run, HookName (event, id), fn, true, DETAILS [event])
			hook.Add (event, id, wrapper)
			run.restore [#run.restore + 1] = function ()
				if hook.GetTable () [event] [id] == wrapper then hook.Add (event, id, fn) end
			end
		end
	end
end

local function WrapEntry (run, name, library, key)
	local fn = library [key]
	if type (fn) ~= "function" then error (name .. " is no function of its library's own") end
	local wrapper = Wrapped (run, name, fn, false)
	library [key] = wrapper
	run.restore [#run.restore + 1] = function ()
		if library [key] == wrapper then library [key] = fn end
	end
end

-- An entry counted under its name and what it was asked for (its argument at `place`): which
-- weapon a player was given, which model an entity was set, which class was created.
local function WrapNamed (run, prefix, library, key, place)
	local fn = library [key]
	local wrapper = function (...)
		local started = SysTime ()
		local results = { fn (...) }
		local took = SysTime () - started
		local entries = run.tick.entries
		local name = prefix .. " " .. tostring ((select (place, ...)))
		local entry = entries [name]
		if not entry then
			entry = { n = 0, t = 0, worst = 0 }
			entries [name] = entry
		end
		entry.n, entry.t = entry.n + 1, entry.t + took
		if took > entry.worst then entry.worst = took end
		return unpack (results, 1, maxn (results))
	end
	library [key] = wrapper
	run.restore [#run.restore + 1] = function ()
		if library [key] == wrapper then library [key] = fn end
	end
end

local function WrapEntries (run, prefix, library)
	for key, fn in pairs (library) do
		if type (fn) == "function" then WrapEntry (run, prefix .. key, library, key) end
	end
end

local function NewTick ()
	return { depth = 0, calls = 0, names = {}, starts = {}, ends = {}, entries = {} }
end

local function Top (rows, by)
	table.sort (rows, function (a, b) return a [by] > b [by] end)
	local kept = {}
	for i = 1, math.min (#rows, KEPT) do kept [i] = rows [i] end
	return kept
end

-- How many of a tick's engine prints are kept, in order.
local SAID_KEPT = 30

-- What a tick held, from its sequence: Lua's time by hook, the longest stretches between
-- hooks, the binary's entries.
local function Breakdown (tick, began, ended)
	local byName, lua = {}, 0
	local said = {}
	local gaps = {}
	local last, lastName = began, "(the tick's start)"
	local n = math.min (tick.calls, SEQUENCE_MOST)
	for i = 1, n do
		local name, took = tick.names [i], tick.ends [i] - tick.starts [i]
		local row = byName [name]
		if not row then
			row = { name = name, n = 0, ms = 0, worst = 0 }
			byName [name] = row
		end
		row.n, row.ms = row.n + 1, row.ms + took * 1000
		if took * 1000 > row.worst then row.worst = took * 1000 end
		lua = lua + took
		if #said < SAID_KEPT and string.find (name, "^EngineSpew/") then said [#said + 1] = name end
		gaps [#gaps + 1] = { after = lastName, before = name, ms = (tick.starts [i] - last) * 1000 }
		last, lastName = tick.ends [i], name
	end
	gaps [#gaps + 1] = { after = lastName, before = "(the tick's end)", ms = (ended - last) * 1000 }
	local hooks = {}
	for _, row in pairs (byName) do hooks [#hooks + 1] = row end
	local entries = {}
	for name, entry in pairs (tick.entries) do
		entries [#entries + 1] = { name = name, n = entry.n, ms = entry.t * 1000, worst = entry.worst * 1000 }
	end
	return
	{
		luaMs = lua * 1000,
		said = said,
		calls = tick.calls,
		hooks = Top (hooks, "ms"),
		gaps = Top (gaps, "ms"),
		entries = Top (entries, "ms")
	}
end

local function ReadCounters ()
	local read = {}
	for name, counter in pairs (P.counters) do read [name] = counter () end
	return read
end

function P.Unwrap ()
	local run = P.run
	if not run or run.done then return end
	hook.Remove ("Tick", TICK_HOOK)
	timer.Remove (WINDOW_TIMER)
	for _, restore in ipairs (run.restore) do restore () end
	run.restore = {}
	run.elapsed = SysTime () - run.started
	run.done = true
end

-- Watch for `seconds`, keeping each tick longer than `threshold` seconds.
function P.Start (seconds, threshold)
	if P.run and not P.run.done then return "a window is open" end
	local run =
	{
		threshold = threshold or 0.1,
		started = SysTime (),
		restore = {},
		tick = NewTick (),
		ticks = 0,
		lengths = {},
		totals = {},
		long = {},
		map = game.GetMap ()
	}
	P.run = run
	WrapHooks (run)
	WrapEntries (run, "engine.", nextbot2.engine)
	-- the mesh's seams bridged again, which forgets every hull's clearance
	if WS and WS.BridgeNavGaps then WrapEntry (run, "WS.BridgeNavGaps", WS, "BridgeNavGaps") end
	-- what a war's start asks of the engine: its bots made, the map cleaned up
	WrapEntry (run, "nextbot2.player.Create", nextbot2.player, "Create")
	WrapEntry (run, "player.CreateNextBot2",  player,          "CreateNextBot2")
	WrapEntry (run, "game.CleanUpMap",        game,            "CleanUpMap")
	WrapNamed (run, "Give",     FindMetaTable ("Player"), "Give",     2)
	WrapNamed (run, "SetModel", FindMetaTable ("Entity"), "SetModel", 2)
	WrapNamed (run, "Create",   ents,                     "Create",   1)
	ReadCounters ()
	local last, heap = SysTime (), collectgarbage ("count")
	hook.Add ("Tick", TICK_HOOK, function ()
		local now = SysTime ()
		local length, heapNow = now - last, collectgarbage ("count")
		local tick = run.tick
		run.ticks = run.ticks + 1
		run.lengths [run.ticks] = length
		local counters = ReadCounters ()
		if length > run.threshold then
			local record = Breakdown (tick, last, now)
			record.ms = length * 1000
			record.at = now - run.started
			record.tick = engine.TickCount ()
			record.heapBefore, record.heapAfter = heap, heapNow
			record.bots = #player.GetBots ()
			record.counters = counters
			run.long [#run.long + 1] = record
		end
		tick.calls, tick.depth = 0, 0
		if next (tick.entries) then
			for name, entry in pairs (tick.entries) do
				local total = run.totals [name]
				if not total then
					total = { name = name, n = 0, ms = 0, worst = 0 }
					run.totals [name] = total
				end
				total.n, total.ms = total.n + entry.n, total.ms + entry.t * 1000
				if entry.worst * 1000 > total.worst then total.worst = entry.worst * 1000 end
			end
			tick.entries = {}
		end
		last, heap = SysTime (), heapNow
	end)
	timer.Create (WINDOW_TIMER, seconds, 1, P.Unwrap)
	return string.format ("watching %d s for ticks over %.0f ms on %s", seconds, run.threshold * 1000, run.map)
end

-- How many of the window's entries are kept, the most demanding first.
local TOTALS_KEPT = 40

local function Totals (run)
	local rows = {}
	for _, total in pairs (run.totals) do rows [#rows + 1] = total end
	table.sort (rows, function (a, b) return a.ms > b.ms end)
	local kept = {}
	for i = 1, math.min (#rows, TOTALS_KEPT) do kept [i] = rows [i] end
	return kept
end

function P.Data ()
	local run = P.run
	if not run then return util.TableToJSON ({ error = "no window was watched" }) end
	if not run.done then
		local left = timer.TimeLeft (WINDOW_TIMER) or 0
		return util.TableToJSON ({ error = string.format ("watching: %.0f s left", left) })
	end
	local sorted = {}
	for i, v in ipairs (run.lengths) do sorted [i] = v end
	table.sort (sorted)
	local over = 0
	for _, v in ipairs (sorted) do
		if v > run.threshold then over = over + 1 end
	end
	return util.TableToJSON (
		{
			map = run.map,
			elapsed = run.elapsed,
			ticks = run.ticks,
			thresholdMs = run.threshold * 1000,
			worstMs = (sorted [#sorted] or 0) * 1000,
			p99Ms = (sorted [math.max (1, math.ceil (#sorted * 0.99))] or 0) * 1000,
			over = over,
			long = run.long,
			totals = Totals (run)
		}
	)
end

return "LongTicks defined"
