-- Acceptance 5 (probe build): what a soldier's code reads of a bot player (on_ground, the velocity,
-- teammates) against GMod's own view, every tick for 3 s while A is thrown about (airborne, moving).
local nb = nextbot2.engine
dev.harness.enable (true)
dev.harness.suppress_wins (true)
NB5P = { ticks = 0, airborne = 0, ground_mismatch = 0, vel_diff = 0, top_speed = 0, mates_mismatch = 0, mates_seen = 0 }
local a = player.CreateNextBot2 ("nb5_a")
local b = player.CreateNextBot2 ("nb5_b")
local c = player.CreateNextBot2 ("nb5_c")
NB5P.bots = { a, b, c }
-- bots wait as observers for a team: A and B on RED, C on BLU, through the mode's own join
WS.SetPlayerTeam (a, WS.TEAM_RED)
WS.SetPlayerTeam (b, WS.TEAM_RED)
WS.SetPlayerTeam (c, WS.TEAM_BLUE)
local function ready ()
	for _, ply in ipairs ({ a, b, c }) do
		if not (ply:Alive () and (ply:Team () == 2 or ply:Team () == 3)) then return false end
	end
	return true
end
-- the mode puts each on a team and spawns it in its own time: begin once it has
timer.Create ("NB5Ready", 0.25, 80, function ()
	if not ready () then return end
	timer.Remove ("NB5Ready")
	local mate = b:Team () == a:Team () and b or (c:Team () == a:Team () and c or nil)
	NB5P.has_mate = mate ~= nil
	if mate then mate:SetPos (a:GetPos () + Vector (40, 0, 0)) end
	timer.Create ("NB5Throw", 0.6, 5, function () if IsValid (a) then a:SetVelocity (Vector (150, 80, 320)) end end)
	local stop = CurTime () + 3
	hook.Add ("Tick", "NB5Reads", function ()
		if CurTime () > stop then
			hook.Remove ("Tick", "NB5Reads")
			NB5P.done = true
			return
		end
		NB5P.ticks = NB5P.ticks + 1
		for _, ply in ipairs ({ a, b, c }) do
			local read = nb._ReadEntity (ply)
			if read.onGround ~= ply:IsOnGround () then NB5P.ground_mismatch = NB5P.ground_mismatch + 1 end
			if ply == a and not ply:IsOnGround () then NB5P.airborne = NB5P.airborne + 1 end
			NB5P.vel_diff = math.max (NB5P.vel_diff, (read.velocity - ply:GetVelocity ()):Length ())
			NB5P.top_speed = math.max (NB5P.top_speed, ply:GetVelocity ():Length ())
		end
		local eyes = nb._Teammates (a).eyes
		local wanted = {}
		for _, other in ipairs (player.GetAll ()) do
			if other ~= a and other:Alive () and other:Team () == a:Team () then wanted [#wanted + 1] = other:EyePos () end
		end
		local same = #eyes == #wanted
		for i = 1, #wanted do
			local found = false
			for _, eye in ipairs (eyes) do if eye:Distance (wanted [i]) < 0.01 then found = true end end
			same = same and found
		end
		NB5P.mates_seen = math.max (NB5P.mates_seen, #eyes)
		if not same then NB5P.mates_mismatch = NB5P.mates_mismatch + 1 end
	end)
end)
return true
