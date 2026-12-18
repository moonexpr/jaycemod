-- The experiment's path probe (README.md): one walker set down at each route's start, its path
-- computed by GMod's default cost and by NextBot2's native search with its hull's clearance, the
-- points and segment types of each kept in PathProbe.result (JSON through PathProbe.Report ()).
local Player = nextbot2.player
local TEAM_NAME, TEAM_INDEX = "blue", 3
local ROUTES =
{
	door = { start = Vector (-1888, -1280, 257), goal = Vector (-175, -1600, 256) },
	mid = { start = Vector (-600, -1500, 257), goal = Vector (0, -212, 6) },
	stairs = { start = Vector (-1400, -1440, 257), goal = Vector (200, -2537, 31) }
}
PathProbe = { result = nil }

local function Segments (path)
	local out = {}
	for i, segment in ipairs (path:GetAllSegments () or {}) do
		local p = segment.pos
		out [i] = { math.Round (p.x), math.Round (p.y), math.Round (p.z), segment.type, segment.area:GetID () }
	end
	return out
end

local function Probe (bot)
	local controller = Player.InputController (bot)
	local result = { hull = { bot:GetHull () }, defaults = controller.LocomotionDefaults }
	local queue = { "door", "mid", "stairs" }
	local function Next ()
		local name = table.remove (queue, 1)
		if not name then
			PathProbe.result = result
			bot:Kick ("probe over")
			return
		end
		local route = ROUTES [name]
		bot:SetPos (route.start)
		timer.Simple (1, function ()
			for _, area in ipairs (navmesh.GetAllNavAreas ()) do
				if area:IsBlocked (TEAM_INDEX) then area:MarkAsUnblocked () end
			end
			local plain = Path ("Follow")
			local plainFound = plain:Compute (bot, route.goal)
			local priced = Path ("Follow")
			local defaults = controller.LocomotionDefaults
			local spec =
			{
				clearance = nextbot2.host.current:PathClearance (bot),
				jumpHeight = defaults.MaxJumpHeight,
				deathDropHeight = defaults.DeathDropHeight
			}
			nextbot2.engine.SetBodyMeasures (bot, controller:GetBodyMeasures (bot))
			local before = Path ("Follow")
			nextbot2.engine.ComputePath (before, bot, route.goal, spec)
			spec.fit = controller:GetBodyMeasures (bot)
			local ok, pricedFound, fitted = pcall (nextbot2.engine.ComputePath, priced, bot, route.goal, spec)
			result [name] =
			{
				plain = { found = plainFound, segments = Segments (plain) },
				unfitted = { segments = Segments (before) },
				priced = { ok = ok, found = tostring (pricedFound), fitted = tostring (fitted), segments = ok and Segments (priced) or nil }
			}
			Next ()
		end)
	end
	Next ()
end

function PathProbe.Start ()
	PathProbe.result = nil
	local bot = Player.Create ("nextbot_walker", "Path Probe")
	local tries = 0
	timer.Create ("moonexpr/bot-player-pathfollower/probe", 0.5, 40, function ()
		tries = tries + 1
		if not IsValid (bot) then return end
		if bot:Team () ~= TEAM_INDEX then WS.JoinTeam (bot, TEAM_NAME) end
		if bot:Team () == TEAM_INDEX and bot:Alive () and WS.State () == WS.STATE.RND_RUNNING then
			timer.Remove ("moonexpr/bot-player-pathfollower/probe")
			timer.Simple (1, function () Probe (bot) end)
		end
	end)
	return true
end

function PathProbe.Report () return PathProbe.result and util.TableToJSON (PathProbe.result) or "pending" end
