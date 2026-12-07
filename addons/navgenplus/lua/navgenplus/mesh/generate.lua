-- A generation of the mesh on GMod's generator. It walks out from seeds, and TF2 maps spawn
-- players at info_player_teamspawn, which it does not seed from, so every spawn point and
-- control point is a seed, as is every health and ammo pack: a map puts them where players are
-- meant to get, and some only by ways the generator cannot walk up (arena_watchtower's west
-- pipe, reached by logs too narrow for its 25-unit steps). It walks only what stands in place.
-- Existing hiding spots and the map's ladders' ends are seeds too (navgenplus.mesh.ladders,
-- which builds the ladders after). A map's spawn doors, setup gates and bridges (cp_steel's
-- slide out to its last point as the others fall) stand shut or drawn back: every door is
-- unlocked, and opened, or closed when it is a floor (the host's IsFloor: flat and wide, a
-- bridge, laid out by closing it), spawn barriers are made passable, and it begins once no door
-- moves (or after mp_nav_door_wait). The generator walks through every door (Source's
-- IsEntityWalkable), a laid bridge too, so each floor gets a stand-in it walks on: an
-- always-solid func_brush of the floor's own brush where it lies, gone with the map reset. What
-- a run needs of the game first (no rounds to close a door, nobody spawning) is the host's
-- Begin, put back by its Finish; meanwhile every spawn limit (sbox_max<kind>, one per cleanup
-- kind) is 0 so nothing new stands in its way. When it is done GMod has saved maps/<map>.nav,
-- the limits are put back, the map is reset (its doors and gates put back), and the one who
-- started it is told. The host's Progress follows each stage.
--   RunGeneration(ply, idle, say, done) -> generates for ply (nil: the console; idle: an idle server's own
--     run) when the host's Begin allows, telling say(text) what happens, and when it is done
--     runs done() (the repairs that follow a generation) before the host's Progress hears DONE;
--     whether it started
--   UnderWay() -> whether a run is on, the doors opening or the generator walking
--   OPENING, GENERATING, DONE: the stages the host's Progress is told; POLL, the run's timer
local Convars = navgenplus.convars
local Host = navgenplus.host
local Ladders = navgenplus.mesh.ladders

local Generation = {}
navgenplus.mesh.generate = Generation

Generation.OPENING, Generation.GENERATING, Generation.DONE = "opening", "generating", "done"
Generation.POLL = "navgenplus_generate"

local SEEDS = { "info_player_teamspawn", "info_player_start", "team_control_point", "item_healthkit_small",
	"item_healthkit_medium", "item_healthkit_full", "item_ammopack_small", "item_ammopack_medium", "item_ammopack_full" }
-- From where, and how far down, a seed's floor is looked for: a crouching
-- body's height over it (VEC_DUCK_HULL_MAX.z - 0.1) and DeathDrop.
local SEED_RISE = Vector (0, 0, 35.9)
local SEED_DROP = Vector (0, 0, 400)
local DOORS = { "func_door", "func_door_rotating", "prop_door_rotating" }
local BARRIERS = { "func_respawnroomvisualizer" }
-- func_door's m_toggle_state while opening or closing; prop_door_rotating's
-- m_eDoorState
local TOGGLE_MOVING = { [2] = true, [3] = true }
local PROP_DOOR_MOVING = { [1] = true, [3] = true }

local underWay = false

function Generation.UnderWay ()
	return underWay
end

local function Each (classes, fn)
	for _, class in ipairs (classes) do
		for _, ent in ipairs (ents.FindByClass (class)) do fn (ent) end
	end
end

local function IsFloor (door)
	local mins, maxs = door:OBBMins (), door:OBBMaxs ()
	return Host.CurrentHost ().IsFloor ({ x = maxs.x - mins.x, y = maxs.y - mins.y, z = maxs.z - mins.z })
end

-- The floor under a map seed, as CNavMesh::FindGroundForNode finds it: from a
-- crouching body's height over it down a lethal fall; nil inside solid. The
-- engine keeps a seed's height, and TF2's spawns stand 16 units up: a seed
-- left there is a node in the air, raising a corner of the four areas round it.
local function SeedGround (pos)
	local floor = util.TraceLine ({ start = pos + SEED_RISE, endpos = pos - SEED_DROP, mask = MASK_NPCSOLID_BRUSHONLY })
	if floor.AllSolid then return nil end
	return floor.HitPos
end

local function AddWalkableSeeds (ladders)
	local up, count, hidingSpots = Vector (0, 0, 1), 0, 0
	local function Add (pos)
		navmesh.AddWalkableSeed (pos, up)
		count = count + 1
	end
	Each (
		SEEDS,
		function (ent)
			local ground = SeedGround (ent:GetPos ())
			if ground then Add (ground) end
		end
	)
	for _, area in ipairs (navmesh.GetAllNavAreas ()) do
		for _, pos in ipairs (area:GetHidingSpots (255) or {}) do
			Add (pos)
			hidingSpots = hidingSpots + 1
		end
	end
	for _, ladder in ipairs (ladders) do
		if ladder.top then
			Add (ladder.top)
			Add (ladder.bottom)
		end
	end
	return count, hidingSpots
end

local function AnyDoorMoving ()
	local moving = false
	Each (DOORS, function (door)
		if door:GetClass () == "prop_door_rotating" then
			moving = moving or PROP_DOOR_MOVING [door:GetInternalVariable ("m_eDoorState")] == true
		else
			moving = moving or TOGGLE_MOVING [door:GetInternalVariable ("m_toggle_state")] == true
		end
	end)
	return moving
end

-- Every spawn limit set to 0; what each was, by its convar, to put back.
local function HoldSpawnLimits ()
	local limits = {}
	for _, kind in ipairs (cleanup.GetTable ()) do
		local limit = GetConVar ("sbox_max" .. kind)
		if limit then
			limits [limit] = limit:GetString ()
			limit:SetString ("0")
		end
	end
	return limits
end

local function OpenDoors ()
	Each (DOORS, function (door)
		door:Fire ("Unlock")
		door:Fire (IsFloor (door) and "Close" or "Open")
	end)
	Each (BARRIERS, function (barrier) barrier:SetNotSolid (true) end)
end

local function LayBridges ()
	Each (DOORS, function (door)
		if not IsFloor (door) then return end
		local standIn = ents.Create ("func_brush")
		standIn:SetModel (door:GetModel ())
		standIn:SetPos (door:GetPos ())
		standIn:SetAngles (door:GetAngles ())
		standIn:SetKeyValue ("Solidity", "2")
		standIn:Spawn ()
	end)
end

function Generation.RunGeneration (ply, idle, say, done)
	if underWay or navmesh.IsGenerating () then
		say ("Navigation mesh: already being generated")
		return false
	end
	local host = Host.CurrentHost ()
	local began, resume = host.BeginRun (ply, idle)
	if not began then
		say ("Navigation mesh: " .. resume)
		return false
	end
	local ladders = Ladders.LadderMarks ()
	local seeds, hidingSpots = AddWalkableSeeds (ladders)
	underWay = true
	local limits = HoldSpawnLimits ()
	OpenDoors ()
	local seedDetails = hidingSpots > 0 and (", including " .. hidingSpots .. " hiding spots") or ""
	local ladderDetails = #ladders > 0 and (", including endpoints of " .. #ladders .. " ladders") or ""
	say ("Navigation mesh: opening " .. game.GetMap () .. "'s doors, then generating from " .. seeds
		.. " seeds" .. seedDetails .. ladderDetails .. "; this takes a few minutes")
	host.RunProgress (Generation.OPENING)
	local giveUp, generating = CurTime () + Convars.DOOR_WAIT:GetFloat (), false
	timer.Create (Generation.POLL, 1, 0, function ()
		if not generating then
			if AnyDoorMoving () and CurTime () < giveUp then return end
			generating = true
			LayBridges ()
			navmesh.BeginGeneration ()
			host.RunProgress (Generation.GENERATING)
			return
		end
		if navmesh.IsGenerating () then return end
		timer.Remove (Generation.POLL)
		underWay = false
		local laddersCreated, laddersSkipped = Ladders.CreateLadders (ladders)
		for limit, value in pairs (limits) do limit:SetString (value) end
		game.CleanUpMap ()
		host.FinishRun (resume)
		done ()
		host.RunProgress (Generation.DONE, navmesh.GetNavAreaCount ())
		local ladderSummary = #ladders > 0 and (", " .. laddersCreated .. " ladders created, " .. laddersSkipped .. " skipped") or ""
		say ("Navigation mesh: done, " .. navmesh.GetNavAreaCount () .. " areas" .. ladderSummary
			.. ", saved as maps/" .. game.GetMap () .. ".nav; the map was reset")
	end)
	return true
end
