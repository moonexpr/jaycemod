-- Whether the binary's traces (engine.TraceLine, a bot's sight) stop at what util.TraceLine stops
-- at: a line through each brush, door and prop, across its thinnest side, traced by both.
local Engine = nextbot2.engine
local REACH = 24
local AXES = { "x", "y", "z" }
local seen = {}
local function Count (class, key)
	seen [class] = seen [class] or {}
	seen [class] [key] = (seen [class] [key] or 0) + 1
end
local misses = {}
for _, class in ipairs ({ "func_brush", "func_door*", "prop_door_rotating", "prop_dynamic*", "prop_physics*", "npc_*", "player", "tf_ammo_pack", "func_respawnroomvisualizer", "func_breakable*", "func_wall*", "func_tracktrain", "obj_*" }) do
	for _, ent in ipairs (ents.FindByClass (class)) do
		if ent:IsSolid () then
			local mins, maxs = ent:WorldSpaceAABB ()
			local size, thin = maxs - mins, "x"
			for _, axis in ipairs (AXES) do
				if size [axis] < size [thin] then thin = axis end
			end
			local from, to = ent:WorldSpaceCenter (), ent:WorldSpaceCenter ()
			from [thin], to [thin] = mins [thin] - REACH, maxs [thin] + REACH
			for name, mask in pairs ({ shot = MASK_SHOT, solid = MASK_PLAYERSOLID, sight = MASK_BLOCKLOS }) do
				local lua = util.TraceLine ({ start = from, endpos = to, mask = mask })
				local fraction, hit, startSolid = Engine.TraceLine (from, to, nil, mask)
				if lua.Entity ~= ent and hit == ent then Count (ent:GetClass (), name .. " the binary's alone") end
				if lua.Entity == ent then
					local key = name .. (hit == ent and " hit" or " MISSED")
					Count (ent:GetClass (), key)
					if hit ~= ent and #misses < 8 then
						misses [#misses + 1] = string.format ("%s %s %s: lua %.3f, binary %.3f %s %s", tostring (ent), tostring (from), name, lua.Fraction, fraction, tostring (hit), tostring (startSolid))
					end
				end
			end
		end
	end
end
return util.TableToJSON ({ map = game.GetMap (), seen = seen, misses = misses }, true)
