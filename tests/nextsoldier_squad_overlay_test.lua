-- nextsoldier.squad.overlay: what NextSoldier's layer of nb2_debug draws (B14), decided apart from
-- the drawing: each squad its soldiers make up, by the order they share (their legs' LegsOrder),
-- with its leader, its order's kind and point, its legs' mode and its members. NextSoldier claims
-- the first vacant addon slot of nextbot2.debug.model with it as it loads.
local T = dofile ("tests/harness.lua")
local Overlay = nextsoldier.squad.overlay
local GroupIdentity = nextsoldier.behavior.group_identity
local Debug = nextbot2.debug.model
local MODE = GroupIdentity.MODE

-- A soldier as the layer's collector hands it: its legs' port, where it stands and its index.
local function Soldier (index, order)
	local me = {}
	function me:LegsOrder () return order end
	return { me = me, at = { x = index * 10, y = 0, z = 0 }, index = index }
end

T.test ("a squad with a leader, an order and members in a mode", function ()
	local order = GroupIdentity.Muster ({ x = 5, y = 6, z = 0 })
	order:SetMode (MODE.CAUTIOUS)
	local a, b, c = Soldier (11, order), Soldier (12, order), Soldier (13, order)
	order:Lead (b.me)
	local squads = Overlay.Squads ({ a, b, c, Soldier (14, nil) })
	T.eq (#squads, 1, "one squad, the soldier with no order in none")
	local squad = squads [1]
	T.eq (squad.kind,     "Muster",   "its order's kind")
	T.eq (squad.mode,     "CAUTIOUS", "its legs' mode, by name")
	T.eq (squad.point.x,  5,          "its order's point")
	T.eq (squad.leader,   12,         "its leader, by index")
	T.eq (squad.leaderAt, b.at,       "where its leader stands")
	T.eq (#squad.members, 3)
	local indexes = {}
	for i, member in ipairs (squad.members) do indexes [i] = member.index end
	T.eq (table.concat (indexes, " "), "11 12 13",          "its members in the order given")
	T.eq (squad.members [1].at,        a.at,                "each where it stands")
	T.eq (squad.members [2].leads,     true,                "the leader marked")
	T.eq (squad.members [1].leads,     false,               "the rest not")
	T.eq (squad.lines [1],             "Muster: CAUTIOUS",  "its heading: its order and mode")
	T.eq (squad.lines [2],             "3 members, 0 lost", "then its strength")
end)

T.test ("two orders are two squads; one with its leader gone has none", function ()
	local first, second = GroupIdentity.Muster ({ x = 0, y = 0, z = 0 }), GroupIdentity.Assault (
		{
			center = { x = 1, y = 1, z = 0 },
			seen = function () return false end,
			score = function () return 0 end
		}
	)
	second:SetMode (MODE.PANIC)
	local led = Soldier (2, first)
	first:Lead (led.me)
	second:Lead ({})
	second:Casualty (second.leader)
	local squads = Overlay.Squads ({ Soldier (1, second), led, Soldier (3, second) })
	T.eq (#squads,         2,         "a squad an order")
	T.eq (squads [1].kind, "Assault", "in the order their first member came")
	T.eq (squads [1].mode, "PANIC")
	T.eq (squads [1].leader,    nil,                 "no leader")
	T.eq (squads [1].lines [2], "2 members, 1 lost", "its losses")
	T.eq (squads [2].leader, 2)
end)

T.test ("a leader not among the soldiers given is not drawn", function ()
	local order = GroupIdentity.Muster ({ x = 0, y = 0, z = 0 })
	order:Lead ({})
	local squads = Overlay.Squads ({ Soldier (1, order) })
	T.eq (squads [1].leader,   nil)
	T.eq (squads [1].leaderAt, nil)
end)

T.test ("no soldier, no squad", function ()
	T.eq (#Overlay.Squads ({}), 0)
end)

T.test ("NextSoldier holds the first vacant addon slot, labelled with its name", function ()
	local vacant, holder = Debug.IsVacant (Debug.ADDON1)
	T.eq (vacant, false)
	T.eq (holder, Overlay.HOLDER, "NextSoldier's")
	T.eq (Overlay.HOLDER, "nextsoldier")
	T.eq (Overlay.LABEL:find ("NextSoldier", 1, true) ~= nil,               true, "its label names it")
	T.eq (Debug.Help ():find ("ADDON1: " .. Overlay.LABEL, 1, true) ~= nil, true, "in the command's help")
end)

T.finish ()
