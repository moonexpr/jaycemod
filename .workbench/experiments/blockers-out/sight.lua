-- Whether what a bot's sight says of a line (its vision's IsLineOfSightClear, the binary's) is what
-- util.TraceLine says of it with no body in the way, from each bot's eyes to every other's middle and
-- to a point behind every door, brush and prop about it: run it in a war. A bot that moves looks from where
-- it stood as it last looked, so only bots standing still are asked, of what stands still.
local RANGE, REACH = 1500, 24
local alike, apart, shut, first = 0, 0, 0, {}
local bodies = {}
for _, ply in player.Iterator () do bodies [#bodies + 1] = ply end
for _, npc in ipairs (ents.FindByClass ("npc_*")) do bodies [#bodies + 1] = npc end
local function Compare (vision, eye, at, what)
	local clear = vision:IsLineOfSightClear (at)
	local trace = util.TraceLine ({ start = eye, endpos = at, mask = MASK_SHOT, filter = bodies })
	if clear == nil then return end
	if clear == not trace.Hit then alike = alike + 1 else
		apart = apart + 1
		if #first < 8 then first [#first + 1] = what .. ": binary " .. tostring (clear) .. ", Lua hit " .. tostring (trace.Entity) end
	end
	if trace.Hit and IsValid (trace.Entity) then shut = shut + 1 end
end
for _, ply in ipairs (bodies) do
	local actor = ply:IsPlayer () and ply:Alive () and ply:GetVelocity ():Length () < 1 and nextbot2.player.Of (ply)
	local vision = actor and (ply.vision or actor.vision)
	if vision and vision.IsLineOfSightClear then
		local eye = ply:EyePos ()
		for _, other in ipairs (bodies) do
			if other ~= ply and other:GetVelocity ():Length () < 1 then Compare (vision, eye, other:WorldSpaceCenter (), tostring (other)) end
		end
		for _, ent in ipairs (ents.FindInSphere (eye, RANGE)) do
			if ent:IsSolid () and ent:GetClass () ~= "player" then
				Compare (vision, eye, ent:WorldSpaceCenter () + (ent:WorldSpaceCenter () - eye):GetNormalized () * REACH, tostring (ent))
			end
		end
	end
end
return util.TableToJSON ({ alike = alike, apart = apart, stoppedByAnEntity = shut, first = first }, true)
