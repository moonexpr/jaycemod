-- Acceptance 1: a bot player made by player.CreateNextBot2 runs its stack; a probe counts updates.
local engine = nextbot2.engine
NB5 = NB5 or {}
local Probe = nextbot2.behavior.action.Extend ("NB5Probe")
function Probe:OnStart (me)
	NB5.started = (NB5.started or 0) + 1
	return self:Continue ()
end
function Probe:Update (me, interval)
	NB5.updates, NB5.interval = (NB5.updates or 0) + 1, interval
	NB5.me = me
	return self:Continue ()
end
function Probe:OnEnd (me)
	NB5.ended = (NB5.ended or 0) + 1
end
NB5.ply = player.CreateNextBot2 ("nb5_bot")
local before = engine.Stack (NB5.ply)
engine.Insert (NB5.ply, action_registry.New ("NB5Probe"), NB5.ply)
local after = engine.Stack (NB5.ply)
local names = {}
for i, frame in ipairs (after) do
	names [i] = type (frame) == "table" and (frame.name or frame [1]) or tostring (frame)
end
return util.TableToJSON ({ ply = tostring (NB5.ply), before = #before, after = #after, names = names })
