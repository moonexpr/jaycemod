-- One route asked of a war bot's own search, as its engine path and as its Lua route: what each
-- search answers (README.md). With a war of bot players running:
--
--   dt gmod/lua -f one_route.lua                      defines OneRoute
--   dt gmod/lua 'return OneRoute.Place (x, y, z)'     BLU's first bot set down there
--   dt gmod/lua 'return OneRoute.Ask (x, y, z)'       its search to the goal, with the fit and without
OneRoute = OneRoute or {}

local function Walker ()
	local war = battle_brawlers.FindDirector ()
	local best
	for ent in pairs (war.soldiers) do
		if IsValid (ent) and ent:IsPlayer () and ent:Alive () and ent:Team () == 3 then
			if not best or ent:EntIndex () < best:EntIndex () then best = ent end
		end
	end
	return best, best and war:Enlistment (best).soldier
end

function OneRoute.Place (x, y, z)
	local ent, soldier = Walker ()
	ent:GodEnable ()
	ent:SetPos (Vector (x, y, z + 4))
	soldier:Pin ({ x = x, y = y, z = z })
	return ent:Nick ()
end

local function Describe (ent, soldier, goal, fitted)
	local spec = soldier:RouteSpec (goal)
	if not spec then return "no spec yet" end
	spec.fit = fitted and soldier:GetBodyMeasures () or nil
	local path = Path ("Follow")
	local found, moved = nextbot2.player.InputController (ent):ComputePath (ent, path, Vector (goal.x, goal.y, goal.z), spec)
	local segments = path:GetAllSegments () or {}
	local last = segments [#segments]
	return string.format (
		"fit=%s found=%s moved=%s valid=%s segments=%d length=%.0f last=%s",
		tostring (fitted),
		tostring (found),
		tostring (moved),
		tostring (path:IsValid ()),
		#segments,
		path:IsValid () and path:GetLength () or -1,
		last and tostring (last.pos) or "-"
	)
end

function OneRoute.Ask (x, y, z)
	local ent, soldier = Walker ()
	local goal = { x = x, y = y, z = z }
	local area = navmesh.GetNearestNavArea (ent:GetPos ())
	return table.concat (
		{
			"at " .. tostring (ent:GetPos ()) .. " area " .. (area and area:GetID () or "-"),
			Describe (ent, soldier, goal, false),
			Describe (ent, soldier, goal, true)
		}, "\n")
end

return "OneRoute defined"
