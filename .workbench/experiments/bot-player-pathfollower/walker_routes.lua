-- A nextbot_walker walked over ctf_2fort's three routes by its own WalkTo, on any server: the
-- check of a build's path following (win64, linux64). Load it with
-- `dt gmod/lua -f walker_routes.lua`, then read WalkerRoutes.Report () until it is done.
local WALKER_CLASS = "nextbot_walker"
local TEAM_NAME, TEAM_INDEX = "blue", 3
local START = Vector (-1888, -1280, 257)
local ROUTES =
{
	{ name = "mid", goal = Vector (0, -212, 6) },
	{ name = "stairs", goal = Vector (200, -2537, 31) },
	{ name = "door", goal = Vector (-175, -1600, 256) }
}
local HOOK_NAME = "moonexpr/walker-routes/advance"
local TIMEOUT, SETTLE, JOIN_TIME = 60, 1, 3
local ARRIVE_RANGE, ARRIVE_HEIGHT = 64, 80

WalkerRoutes = { results = {}, done = false }

local bot, why = nextbot2.player.Create (WALKER_CLASS, "Routes")
if not bot then
	WalkerRoutes.done, WalkerRoutes.refused = true, why
	return
end

local index, phase, since = 1, "joining", CurTime ()

local function Finish ()
	hook.Remove ("Think", HOOK_NAME)
	WalkerRoutes.done = true
	if IsValid (bot) then bot:Kick ("walked") end
end

local function Arrived (goal)
	local at = bot:GetPos ()
	return at:Distance2D (goal) < ARRIVE_RANGE and math.abs (at.z - goal.z) < ARRIVE_HEIGHT
end

local function Place ()
	for _, area in ipairs (navmesh.GetAllNavAreas ()) do
		if area:IsBlocked (TEAM_INDEX) then area:MarkAsUnblocked () end
	end
	bot:SetPos (START)
	bot:SetVelocity (-bot:GetVelocity ())
	phase, since = "settling", CurTime ()
end

local function Advance ()
	if not IsValid (bot) then return Finish () end
	local now, route = CurTime (), ROUTES [index]
	if phase == "joining" then
		if bot:Team () ~= TEAM_INDEX then WS.JoinTeam (bot, TEAM_NAME) end
		if now - since > JOIN_TIME and bot:Alive () then
			bot:GodEnable ()
			Place ()
		end
	elseif phase == "settling" then
		if now - since < SETTLE then return end
		local goal = route.goal
		local points = nextbot2.player.InputController (bot):WalkTo (bot, { x = goal.x, y = goal.y, z = goal.z })
		route.points = points and #points or 0
		phase, since = "walking", now
	else
		local arrived = Arrived (route.goal)
		if not arrived and now - since < TIMEOUT then return end
		WalkerRoutes.results [index] =
		{
			name = route.name,
			arrived = arrived,
			seconds = math.Round (now - since, 1),
			points = route.points,
			status = tostring (nextbot2.player.InputController (bot):WalkStatus (bot)),
			at = tostring (bot:GetPos ())
		}
		index = index + 1
		if not ROUTES [index] then return Finish () end
		Place ()
	end
end

-- An error every tick would flood the console RCON reads: the first one ends the walk.
hook.Add ("Think", HOOK_NAME,
	function ()
		local ok, failure = pcall (Advance)
		if ok then return end
		WalkerRoutes.error = failure
		Finish ()
	end
)

function WalkerRoutes.Report () return util.TableToJSON (WalkerRoutes) end
