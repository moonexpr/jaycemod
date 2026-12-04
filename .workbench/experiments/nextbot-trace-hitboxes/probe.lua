-- The live probe: nextbot2.engine.TraceLine held to util.TraceLine on settled entities.
-- Sent whole by `lua_run` (probe.sh), then `TP.Spawn (origin)` and, seconds later, `TP.Compare (masks)`.

TP = TP or {}

local Engine = nextbot2.engine

local MASKS = { SOLID = MASK_SOLID, SHOT = MASK_SHOT }

scripted_ents.Register (
	{
		Base       = "base_nextbot",
		Type       = "nextbot",
		Initialize = function (self)
			self:SetModel ("models/kleiner.mdl")
		end,
		RunBehaviour = function (self)
			while true do
				coroutine.wait (1)
			end
		end
	},
	"tp_kleiner_nextbot"
)

function TP.Clear ()
	for _, e in ipairs (TP.Spawned or {}) do
		if IsValid (e) then
			if e:IsPlayer () then e:Kick ("probe done") else e:Remove () end
		end
	end
	TP.Spawned = {}
end

local function place (class, at, model)
	local e = ents.Create (class)
	if model then e:SetModel (model) end
	e:SetPos (at)
	e:SetAngles (Angle (0, 0, 0))
	e:Spawn ()
	TP.Spawned [#TP.Spawned + 1] = e
	return e
end

-- Each target 160 units from the last along x, on the floor under `origin`.
function TP.Spawn (origin, widen)
	TP.Clear ()
	local floor = util.TraceLine ({ start = origin, endpos = origin - Vector (0, 0, 1000), mask = MASK_SOLID_BRUSHONLY })
	local at = floor.HitPos
	TP.Targets = {}
	TP.Targets.pathfollower = place ("npc_pathfollower", at)
	TP.Targets.kleiner = place ("tp_kleiner_nextbot", at + Vector (160, 0, 0))
	TP.Targets.kleiner_wide = place ("tp_kleiner_nextbot", at + Vector (320, 0, 0))
	if widen ~= false then
		TP.Targets.kleiner_wide:SetCollisionBounds (Vector (-40, -40, 0), Vector (40, 40, 72))
	end
	local prop = place ("prop_physics", at + Vector (480, 0, 30), "models/props_junk/wood_crate001a.mdl")
	local physics = prop:GetPhysicsObject ()
	if IsValid (physics) then physics:EnableMotion (false) end
	TP.Targets.prop = prop
	local bot = player.GetBots () [1] or player.CreateNextBot ("tp_bot")
	if bot:Team () ~= 2 then WS.JoinTeam (bot, "red") end
	TP.BotAt = at + Vector (640, 0, 0)
	TP.Targets.bot = bot
	TP.Floor = at
	return util.TableToJSON ({ floor = tostring (at), bot = tostring (bot) })
end

-- Once the bot has spawned (seconds after `Spawn`): it stands where it is traced.
function TP.PlaceBot ()
	local bot = TP.Targets.bot
	-- on its team but still watching (the spawn manager's wait): in play now
	if bot:GetObserverMode () ~= OBS_MODE_NONE then bot:Spawn () end
	bot:SetPos (TP.BotAt)
	bot:SetEyeAngles (Angle (0, 0, 0))
	return util.TableToJSON ({ alive = bot:Alive (), team = bot:Team (), solidFlags = bot:GetSolidFlags () })
end

local function compare (name, target, from, to, mask, ignore)
	local u = util.TraceLine ({ start = from, endpos = to, mask = mask, filter = ignore })
	local fraction, hit, _, endPos = Engine.TraceLine (from, to, ignore, mask)
	local same = math.abs (fraction - u.Fraction) <= 0.0005
		and (hit or NULL) == (u.Entity or NULL)
		and endPos:Distance (u.HitPos) <= 0.01
	return
	{
		name = name,
		ok = same,
		uf = math.Round (u.Fraction, 5),
		bf = math.Round (fraction, 5),
		ue = tostring (u.Entity),
		be = tostring (hit),
		aimed = u.Entity == target,
		hitbox = u.HitBox,
		dpos = math.Round (endPos:Distance (u.HitPos), 4)
	}
end

local DIRECTIONS =
{
	{ "+x", Vector (1, 0, 0) },
	{ "-x", Vector (-1, 0, 0) },
	{ "+y", Vector (0, 1, 0) },
	{ "-y", Vector (0, -1, 0) },
	{ "z", Vector (0, 0, 1) }
}

-- Every target, every direction, each mask named (SOLID, SHOT); then the ignore case and the world.
function TP.Compare (names)
	local rows = {}
	local wrong = 0
	for _, maskName in ipairs (names or { "SOLID", "SHOT" }) do
		local mask = MASKS [maskName]
		for name, target in SortedPairs (TP.Targets) do
			if IsValid (target) then
				local center = target:WorldSpaceCenter ()
				for _, d in ipairs (DIRECTIONS) do
					local row = compare (name .. " " .. d [1] .. " " .. maskName, target, center + d [2] * 70, center, mask)
					rows [#rows + 1] = row
					if not row.ok then wrong = wrong + 1 end
				end
				local row = compare (name .. " ignored " .. maskName, target, center + Vector (70, 0, 0), center, mask, target)
				rows [#rows + 1] = row
				if not row.ok then wrong = wrong + 1 end
			end
		end
		local floor = TP.Floor + Vector (0, -200, 0)
		local row = compare ("world " .. maskName, game.GetWorld (), floor + Vector (0, 0, 50), floor - Vector (0, 0, 50), mask)
		rows [#rows + 1] = row
		if not row.ok then wrong = wrong + 1 end
	end
	return rows, wrong
end

function TP.Report (names)
	local rows, wrong = TP.Compare (names)
	local lines = { "wrong " .. wrong .. " of " .. #rows }
	for _, r in ipairs (rows) do
		lines [#lines + 1] = string.format (
			"%s %-28s util %.5f %-28s hb %s | bind %.5f %-28s | dpos %s aimed %s",
			r.ok and "  " or "XX", r.name, r.uf, r.ue, tostring (r.hitbox), r.bf, r.be, tostring (r.dpos), tostring (r.aimed)
		)
	end
	return table.concat (lines, "\n")
end
