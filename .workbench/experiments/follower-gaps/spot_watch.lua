-- What the war's bots standing by a spot are doing (README.md): each bot within `reach` of the
-- point, with its path's first points, its VInputs' report and the doors beside it.
--
--   dt gmod/lua -f spot_watch.lua                             defines SpotWatch
--   dt gmod/lua 'return SpotWatch.Look (x, y, z, reach)'
SpotWatch = SpotWatch or {}

local POINTS_SHOWN = 8
local DOOR_REACH = 100

local function Plain (v) return string.format ("(%.0f %.0f %.0f)", v.x, v.y, v.z) end

local function DescribeBot (ent, soldier)
	local out = {}
	out [1] = string.format (
		"%s team %d at %s speed %.0f frozen=%s moveTarget=%s legsGoal=%s pin=%s following=%s plan=%s walk=%s still=%s enemy=%s",
		ent:Nick (),
		ent:Team (),
		Plain (ent:GetPos ()),
		ent:GetVelocity ():Length2D (),
		tostring (ent:IsFrozen ()),
		soldier.moveTarget and Plain (soldier.moveTarget) or "-",
		soldier.legsGoal and Plain (soldier.legsGoal) or "-",
		tostring (soldier.pin ~= nil),
		tostring (soldier.following),
		tostring (soldier.plan ~= nil),
		tostring (soldier.walk ~= nil),
		tostring (soldier:Still (CurTime ())),
		tostring (soldier:HasEnemy ())
	)
	local path = soldier.followPath
	if path and path:IsValid () then
		local points = {}
		for i, segment in ipairs (path:GetAllSegments ()) do
			if i <= POINTS_SHOWN then points [#points + 1] = Plain (segment.pos) .. ":" .. segment.type end
		end
		local goal = path:GetCurrentGoal ()
		out [2] = "  path " .. table.concat (points, " ") .. " goal " .. (goal and Plain (goal.pos) or "-")
	else
		out [2] = "  path " .. (path and "invalid" or "none")
	end
	local report = nextbot2.engine.VInputsReport (ent)
	out [3] = "  drive " .. (report and util.TableToJSON (report) or "none")
	return table.concat (out, "\n")
end

function SpotWatch.Look (x, y, z, reach)
	local war, at = battle_brawlers.FindDirector (), Vector (x, y, z)
	local out = {}
	for ent in pairs (war.soldiers) do
		if IsValid (ent) and ent:IsPlayer () and ent:Alive () and ent:GetPos ():Distance (at) <= reach then
			out [#out + 1] = DescribeBot (ent, war:Enlistment (ent).soldier)
		end
	end
	for _, door in ipairs (ents.FindInSphere (at, reach + DOOR_REACH)) do
		if door:GetClass () == "func_door" then
			out [#out + 1] = string.format (
				"door %s solid=%d state=%s",
				Plain (door:GetPos ()),
				door:GetSolid (),
				tostring (door:GetInternalVariable ("m_toggle_state"))
			)
		end
	end
	return table.concat (out, "\n")
end

return "SpotWatch defined"
