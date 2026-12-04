-- Acceptance 4: a bot player's legs. NB5.ply gets a Lua probe as its group's tree; a second bot
-- player, beside it on its team, gets NextSoldier's native NextLegs root over a probe of its own.
-- Both soldiers' GroupPush, from their separation, then reads each other.
local nb = nextbot2.engine
NB5L = { updates = {}, started = {} }
for _, name in ipairs ({ "NB5Legs", "NB5Legs2" }) do
	local Probe = nextbot2.behavior.action.Extend (name)
	function Probe:OnStart (me)
		NB5L.started [name] = (NB5L.started [name] or 0) + 1
		return self:Continue ()
	end
	function Probe:Update (me, interval)
		NB5L.updates [name] = (NB5L.updates [name] or 0) + 1
		return self:Continue ()
	end
end
NB5.ply2 = NB5.ply2 or player.CreateNextBot2 ("nb5_bot2")
NB5.ply2:SetTeam (NB5.ply:Team ())
NB5.ply2:SetPos (NB5.ply:GetPos () + Vector (30, 10, 0))
nb.InsertGroup (NB5.ply, action_registry.New ("NB5Legs"), NB5.ply)
local root = nextsoldier.behavior.group_identity.InitialAction (nextsoldier.engine, action_registry.New ("NB5Legs2"))
nb.InsertGroup (NB5.ply2, root, NB5.ply2)
NB5L.t0 = CurTime ()
timer.Simple (2, function () NB5L.done = CurTime () - NB5L.t0 end)
return tostring (NB5.ply2)
