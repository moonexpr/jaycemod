-- What the stuck census (sandcastle_dev/probes/stuck_census.lua) has seen, for
-- `dt gmod/lua [--instance N] 'return dev.probe("stuck_report")'`: as JSON, the
-- minutes it has run, the rounds begun, and each time someone stayed stuck,
-- longest first.
local census = StuckCensus
if not census then return "no census running" end
local events = {}
for _, e in ipairs (census.events) do
	events [#events + 1] = { kind = e.kind, name = e.name, seconds = math.Round (e.until_ - e.from), pos = e.pos, area = e.area }
end
table.sort (events, function (a, b) return a.seconds > b.seconds end)
local hostage = gameplay_system.Hostage
-- the round's armed hostage is the hostage_entity class's (Wetsands')
local armed = scripted_ents.GetStored ("hostage_entity")
local pistol = armed and armed.t.Armed and armed.t.Armed.pistol
return util.TableToJSON (
	{
		map = census.map,
		minutes = math.Round ((CurTime () - census.started) / 60, 1),
		rounds = census.rounds,
		state = gameplay_system.Rounds:State (),
		pistol = pistol and { holder = pistol:Holder (), lying = pistol:Lying () } or nil,
		pistols = census.pistols,
		killed = hostage.round and hostage.round:Killed () or nil,
		rescued = census.rescued,
		events = events
	}
)
