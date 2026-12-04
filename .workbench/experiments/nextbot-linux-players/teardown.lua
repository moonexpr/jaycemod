-- Acceptance 6: a bot player carrying a main stack, NextLegs and a Lua actor, made to be kicked
-- (NB5.kick) or left for a changelevel (NB5.stay).
local nb = nextbot2.engine
local function soldier (name)
	local ply = player.CreateNextBot2 (name)
	nb.Insert (ply, action_registry.New ("NB5Probe"), ply)
	nb.InsertGroup (ply, nextsoldier.behavior.group_identity.InitialAction (nextsoldier.engine, action_registry.New ("NB5Legs2")), ply)
	nb.Actor (ply, "vision", { Update = function () end })
	return ply
end
NB5.kick = soldier ("nb5_kick")
NB5.stay = soldier ("nb5_stay")
timer.Simple (0.5, function ()
	NB5.before_kick = { stack = #nb.Stack (NB5.kick), legs = #nb.GroupStack (NB5.kick), actors = nb.Actors (NB5.kick) }
	NB5.kick:Kick ("nb5 teardown")
	timer.Simple (0.5, function ()
		NB5.after_kick = { valid = IsValid (NB5.kick), bots = #player.GetBots (), panics = nb.Panics () }
	end)
end)
return true
