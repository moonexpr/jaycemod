-- Acceptance 3: a bot player's buttons pressed and released through engine.Press<X>Button show in
-- its KeyDown, tick by tick. Its weapons are stripped first: Wetsands' ws_weapon_balance takes
-- IN_ATTACK off the commands between the shots a held weapon's fire rate allows.
local nb = nextbot2.engine
local ply = NB5.ply
for _, kind in ipairs ({ "locomotion", "body", "vision" }) do nb.Unactor (ply, kind) end
ply:StripWeapons ()
NB5B = { rows = {}, returned = {}, cmd = {} }
local start = engine.TickCount ()
local plan =
{
	[5] = function () NB5B.returned.fire = nb.PressFireButton (ply, 1.0) end,
	[10] = function () NB5B.returned.jump = nb.PressJumpButton (ply, 0.5) end,
	[15] = function () NB5B.returned.unjump = nb.ReleaseJumpButton (ply) end,
	[20] = function () NB5B.returned.unfire = nb.ReleaseFireButton (ply) end,
	[25] = function () NB5B.returned.use = nb.PressUseButton (ply) end
}
hook.Add ("StartCommand", "NB5Buttons", function (who, cmd)
	if who ~= ply then return end
	NB5B.cmd [engine.TickCount () - start] = cmd:GetButtons ()
end)
hook.Add ("Tick", "NB5Buttons", function ()
	local t = engine.TickCount () - start
	if plan [t] then plan [t] () end
	NB5B.rows [#NB5B.rows + 1] =
	{
		t = t,
		attack = ply:KeyDown (IN_ATTACK),
		jump = ply:KeyDown (IN_JUMP),
		use = ply:KeyDown (IN_USE)
	}
	if t >= 40 then
		hook.Remove ("Tick",         "NB5Buttons")
		hook.Remove ("StartCommand", "NB5Buttons")
		NB5B.done = true
	end
end)
return start
