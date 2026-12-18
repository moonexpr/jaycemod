-- The binary's path timers as a counter of catch.lua's (run.py --lua counters.lua): each tick's
-- search, clearance measuring, fit and follower time, kept with a long tick's record under "path".
-- The timers count from here on, until run.py turns them off as its leg ends.
if not nextbot2.engine.FreePathClocks then return "this binary has no FreePathClocks" end
nextbot2.engine.FreePathClocks (true)
LongTicks.Counter ("path", function () return nextbot2.engine.FreePathClocks () end)

return "path timers on"
