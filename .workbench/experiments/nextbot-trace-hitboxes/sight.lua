-- Sight on the binding's trace (acceptance 3): a base_nextbot2 (nb2_case_walker) hostile to the
-- bot player TP placed knows it in view within a second, then loses sight of it once a wall (a
-- frozen plate) stands between. `TS.Start ()`, then, seconds later, `TS.Wall ()`, then `TS.Report ()`.
-- Run after probe.lua's TP.Spawn and TP.PlaceBot.

TS = TS or {}

function TS.Start ()
	for _, e in ipairs (TS.Spawned or {}) do if IsValid (e) then e:Remove () end end
	TS.Spawned = {}
	local bot = TP.Targets.bot
	local at = bot:GetPos () - Vector (0, 300, 0)
	local walker = ents.Create ("nb2_case_walker")
	walker:SetPos (at)
	walker:SetAngles (Angle (0, 90, 0))
	walker:Spawn ()
	walker:AddEntityRelationship (bot, D_HT, 1)
	TS.Spawned [#TS.Spawned + 1] = walker
	TS.Walker, TS.Bot = walker, bot
	TS.Started = CurTime ()
	TS.Seen, TS.Lost, TS.Walled = nil, nil, nil
	hook.Add ("Think", "nextbot-trace-hitboxes", function ()
		if not (IsValid (TS.Walker) and IsValid (TS.Bot)) then return end
		local sees = TS.Walker:Sees (TS.Bot)
		if sees and not TS.Seen then TS.Seen = CurTime () end
		if TS.Walled and not sees and not TS.Lost then TS.Lost = CurTime () end
	end)
	return "walker " .. tostring (walker) .. " at " .. tostring (at)
end

-- A plate standing across the line between them, halfway.
function TS.Wall ()
	local mid = (TS.Walker:GetPos () + TS.Bot:GetPos ()) / 2
	local wall = ents.Create ("prop_physics")
	wall:SetModel ("models/hunter/plates/plate3x3.mdl")
	wall:SetPos (mid + Vector (0, 0, 70))
	wall:SetAngles (Angle (90, 90, 0))
	wall:Spawn ()
	local physics = wall:GetPhysicsObject ()
	if IsValid (physics) then physics:EnableMotion (false) end
	TS.Spawned [#TS.Spawned + 1] = wall
	TS.Walled = CurTime ()
	local eye = TS.Walker:EyePos ()
	local blocked = util.TraceLine ({ start = eye, endpos = TS.Bot:EyePos (), filter = TS.Walker, mask = MASK_SHOT })
	return "wall " .. tostring (wall) .. " stops util's line at " .. tostring (blocked.Entity)
end

function TS.Report ()
	hook.Remove ("Think", "nextbot-trace-hitboxes")
	return util.TableToJSON (
		{
			seenAfter = TS.Seen and math.Round (TS.Seen - TS.Started, 3),
			lostAfter = TS.Lost and TS.Walled and math.Round (TS.Lost - TS.Walled, 3),
			seesNow = TS.Walker:Sees (TS.Bot)
		}
	)
end
