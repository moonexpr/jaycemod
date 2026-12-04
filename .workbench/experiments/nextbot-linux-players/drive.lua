-- engine.Drive on a Linux bot player: its eyes turned by CBasePlayer's setter (reach's
-- set_eye_angles), its move by SetButtonScale, its locomotion and body answering from Rust.
local nb = nextbot2.engine
local ply = NB5.ply
local from = ply:GetPos ()
NB5D = { from = from, eye0 = ply:EyeAngles () }
local function orders ()
	return
	{
		now = CurTime (), interval = engine.TickInterval (), speed = 200,
		target = from + Vector (400, 0, 0),
		look = from + Vector (0, 400, 64),
		pan = { frequency = 3, damping = 1, pursuit = 0 }
	}
end
nb.Drive (ply, orders ())
NB5D.actors = nb.Actors (ply)
timer.Create ("NB5Drive", 0.1, 15, function () if IsValid (ply) then nb.Drive (ply, orders ()) end end)
timer.Simple (1.6, function ()
	NB5D.eye1 = ply:EyeAngles ()
	NB5D.moved = ply:GetPos () - from
	NB5D.undriven = nb.Undrive (ply)
	NB5D.after = nb.Actors (ply)
	NB5D.done = true
end)
return tostring (NB5D.eye0)
