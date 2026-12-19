-- NavGen+ obstacles, the nav blocker probe: whether a Lua block survives the engine, the map's
-- func_nav_blockers, Wetsands' door refresh, a wave, a cleanup and a round restart; whether a
-- blocker's UnblockNav clears ours or our MarkAsUnblocked clears its; a blocker bound to one
-- team; and whether the engine blocks again an area of its own that Lua cleared. One run starts
-- a timeline of about 175 s on timers; its readings gather in NAVGENPLUS_MVM (done once
-- NAVGENPLUS_MVM.done). No MvM map TF2 ships has a func_nav_blocker (README): run on an MvM map
-- (mvm_decoy) for the wave, and on koth_sawmill_event (two) or pl_patagonia (one) for the
-- blockers.
--   0 s      inventory; Lua blocks on A (no blocker over it) and B (a blocker over it, not
--            blocked at load); each cleanup read as it ends (PostCleanupMap)
--   40 s     crates dropped on E (a blocker's area) and F (a func_nav_avoid/prefer's), after
--            the round's start (its cleanup takes what was spawned before)
--   0, 5, 30, 65 s   A and B read
--   70 s     C (another blocker's area): ours, then the blocker's BlockNav and UnblockNav;
--            then the blocker's BlockNav, ours set and cleared; the blocker put back
--   72 s     C's blocker bound to RED alone (teamToBlock 2), blocking; then put back
--   73 s     G (an area the engine blocked at load, no blocker over it): cleared from Lua,
--            read at once and 5 s on
--   75 s     D (an area under a func_door): ours, then Wetsands' RefreshBlockers forced
--   80 s     E and F with their crates asleep, read and the crates' values
--   90 s     the wave started (GAMEMODE:Include ("mvm"):StartWave ()); 95, 110 s read
--   115 s    the wave's end (wave_finished_relay fired, if the map has one); 120, 135 s read
--   145 s    game.CleanUpMap (); read at once and 5 s on
--   155 s    the round restarted (GAMEMODE:Include ("rounds"):RestartRound ()); 160, 170 s read
local RED, BLU, ANY = 2, 3, -2
local report = { map = game.GetMap (), areas = navmesh.GetNavAreaCount (), log = {}, picked = {} }
NAVGENPLUS_MVM = report
if report.areas == 0 then
	report.done = true
	return "no nav mesh on " .. report.map
end

local function Flags (area)
	if not IsValid (area) then return "gone" end
	return
	{
		any = area:IsBlocked (ANY), red = area:IsBlocked (RED), blu = area:IsBlocked (BLU),
		anyIgnoringBlockers = area:IsBlocked (ANY, true)
	}
end

local function Var (ent, name)
	local ok, value = pcall (ent.GetInternalVariable, ent, name)
	if ok then return value end
end

local function AreasIn (ent)
	local mins, maxs = ent:WorldSpaceAABB ()
	local ids = {}
	for _, area in ipairs (navmesh.FindInBox (mins, maxs)) do ids [#ids + 1] = area:GetID () end
	table.sort (ids)
	return ids
end

local function Blocker (ent)
	return
	{
		index = ent:EntIndex (), name = ent:GetName (), team = Var (ent, "m_blockedTeamNumber"),
		teamToBlock = ent:GetKeyValues ().teamToBlock, disabled = Var (ent, "m_bDisabled"),
		areas = AreasIn (ent)
	}
end

-- Inventory
local CLASSES = { "func_nav_blocker", "func_nav_avoid", "func_nav_prefer", "func_nav_prerequisite" }
report.counts, report.blockers, report.hints = {}, {}, {}
local blockerOver, hintOver = {}, {}
for _, class in ipairs (CLASSES) do
	local found = ents.FindByClass (class)
	report.counts [class] = #found
	for _, ent in ipairs (found) do
		if class == "func_nav_blocker" then
			local b = Blocker (ent)
			report.blockers [#report.blockers + 1] = b
			for _, id in ipairs (b.areas) do blockerOver [id] = blockerOver [id] or ent end
		else
			local areas = AreasIn (ent)
			report.hints [#report.hints + 1] = { class = class, name = ent:GetName (), areas = #areas }
			for _, id in ipairs (areas) do hintOver [id] = hintOver [id] or class end
		end
	end
end
report.counts.func_door = #ents.FindByClass ("func_door*")
report.relays = {}
for _, name in ipairs ({ "wave_start_relay", "wave_finished_relay", "wave_init_relay" }) do
	report.relays [name] = #ents.FindByName (name)
end

local blockedAtLoad = { any = {}, red = {}, blu = {}, anyIgnoringBlockers = {} }
for _, area in ipairs (navmesh.GetAllNavAreas ()) do
	for key, yes in pairs (Flags (area)) do
		if yes then blockedAtLoad [key] [#blockedAtLoad [key] + 1] = area:GetID () end
	end
end
for key, ids in pairs (blockedAtLoad) do
	table.sort (ids)
	report ["blockedAtLoad_" .. key] = #ids
end
report.blockedAtLoadIds = blockedAtLoad.any

-- The areas taken: each a different area, at least 64 a side, not blocked at load
local doorOver = {}
for _, door in ipairs (ents.FindByClass ("func_door*")) do
	for _, id in ipairs (AreasIn (door)) do doorOver [id] = door end
end
local used = {}
local function Pick (label, admit)
	for _, area in ipairs (navmesh.GetAllNavAreas ()) do
		local id = area:GetID ()
		if not used [id] and area:GetSizeX () >= 64 and area:GetSizeY () >= 64 and not area:IsBlocked (ANY) and
			admit (id) then
			used [id] = true
			report.picked [label] = id
			return area
		end
	end
	report.picked [label] = false
end
local A = Pick ("A", function (id) return not blockerOver [id] and not doorOver [id] and not hintOver [id] end)
local B = Pick ("B", function (id) return blockerOver [id] ~= nil end)
local bBlocker = B and blockerOver [B:GetID ()]
local C = Pick ("C", function (id) return blockerOver [id] ~= nil and blockerOver [id] ~= bBlocker end) or
	Pick ("C", function (id) return blockerOver [id] ~= nil end)
local cBlocker = C and blockerOver [C:GetID ()]
local D
for id, door in SortedPairs (doorOver) do
	if not D and not used [id] then
		D, used [id] = navmesh.GetNavAreaByID (id), true
		report.picked.D = id
	end
end
report.picked.D = report.picked.D or false
local G
for _, id in ipairs (blockedAtLoad.anyIgnoringBlockers) do
	if not G and not blockerOver [id] and not doorOver [id] and not used [id] then
		G, used [id] = navmesh.GetNavAreaByID (id), true
		report.picked.G = id
	end
end
report.picked.G = report.picked.G or false
local E = Pick ("E", function (id) return blockerOver [id] ~= nil and blockerOver [id] ~= cBlocker end)
local F = Pick ("F", function (id) return hintOver [id] ~= nil end)
report.picked.cSameBlockerAsB = bBlocker ~= nil and bBlocker == cBlocker
report.picked.F_class = F and hintOver [F:GetID ()] or nil

-- The blocker over an area now: a cleanup (the round's start runs one) makes them anew.
local function BlockerOver (area)
	for _, ent in ipairs (ents.FindByClass ("func_nav_blocker")) do
		for _, id in ipairs (AreasIn (ent)) do
			if id == area:GetID () then return ent end
		end
	end
end

local function Read (label)
	local row = { at = label, t = math.Round (CurTime () - report.started, 1) }
	for key, area in pairs ({ A = A, B = B, C = C, D = D, E = E, F = F, G = G }) do row [key] = Flags (area) end
	local blockers = {}
	for _, ent in ipairs (ents.FindByClass ("func_nav_blocker")) do
		blockers [#blockers + 1] = { index = ent:EntIndex (), disabled = Var (ent, "m_bDisabled") }
	end
	row.blockers = blockers
	local rounds = GAMEMODE and GAMEMODE:IsIncluded ("rounds") and GAMEMODE:Include ("rounds")
	row.round = rounds and rounds.round and rounds.round.State and tostring (rounds.round:State ()) or nil
	report.log [#report.log + 1] = row
	return row
end

local function At (seconds, fn)
	timer.Simple (seconds, function ()
		local ok, err = pcall (fn)
		if not ok then report.log [#report.log + 1] = { at = "error", err = tostring (err) } end
	end)
end

report.started = CurTime ()

-- 2: ours on A and B, read over time
if A then A:MarkAsBlocked () end
if B then B:MarkAsBlocked () end
Read ("2: ours set (0 s)")
At (5,  function () Read ("2: 5 s") end)
At (30, function () Read ("2: 30 s") end)
At (65, function () Read ("2: 65 s") end)

-- 6: crates on E and F, dropped once the round's start has run its cleanup
local crates = {}
At (40, function ()
	for _, area in pairs ({ E = E or false, F = F or false }) do
		if area then
			local crate = ents.Create ("prop_physics")
			crate:SetModel ("models/props_junk/wood_crate001a.mdl")
			crate:SetPos (area:GetCenter () + Vector (0, 0, 30))
			crate:Spawn ()
			crates [#crates + 1] = { crate = crate, area = area }
		end
	end
end)

-- each cleanup, as it ends: the round's start runs one
hook.Add ("PostCleanupMap", "navgenplus_mvm_probe", function () Read ("cleanup ran") end)

-- 3: ours against a blocker's inputs on C
At (70, function ()
	if not C then
		report.log [#report.log + 1] = { at = "3: no blocker area" }
		return
	end
	cBlocker = BlockerOver (C)
	if not IsValid (cBlocker) then
		report.log [#report.log + 1] = { at = "3: no blocker over C now" }
		return
	end
	local wasDisabled = Var (cBlocker, "m_bDisabled")
	local steps = { blocker = cBlocker:EntIndex (), team = Var (cBlocker, "m_blockedTeamNumber"),
		disabledBefore = wasDisabled }
	steps.before = Flags (C)
	C:MarkAsBlocked ()
	steps.oursSet = Flags (C)
	cBlocker:Input ("BlockNav")
	steps.thenBlockNav = Flags (C)
	cBlocker:Input ("UnblockNav")
	steps.thenUnblockNav = Flags (C)
	C:MarkAsUnblocked ()
	steps.oursCleared = Flags (C)
	cBlocker:Input ("BlockNav")
	steps.blockerSet = Flags (C)
	C:MarkAsBlocked ()
	steps.thenOursSet = Flags (C)
	C:MarkAsUnblocked ()
	steps.thenOursCleared = Flags (C)
	cBlocker:Input ("UnblockNav")
	steps.blockerCleared = Flags (C)
	if wasDisabled == false then cBlocker:Input ("BlockNav") end
	steps.restored = Flags (C)
	report.log [#report.log + 1] = { at = "3: C, ours against the blocker", steps = steps }
	At (1, function () report.log [#report.log + 1] = { at = "3: C, 1 s on", C = Flags (C) } end)
end)

-- 3: a blocker bound to one team; an engine block cleared from Lua
At (72, function ()
	if not C then return end
	cBlocker = BlockerOver (C)
	if not IsValid (cBlocker) then return end
	local steps = { before = Flags (C) }
	cBlocker:Input ("UnblockNav")
	cBlocker:SetKeyValue ("teamToBlock", "2")
	steps.team = Var (cBlocker, "m_blockedTeamNumber")
	cBlocker:Input ("BlockNav")
	steps.blockingRed = Flags (C)
	C:MarkAsUnblocked ()
	steps.thenOursCleared = Flags (C)
	cBlocker:Input ("UnblockNav")
	cBlocker:SetKeyValue ("teamToBlock", "-1")
	cBlocker:Input ("BlockNav")
	steps.restored = Flags (C)
	report.log [#report.log + 1] = { at = "3: C, a blocker for RED alone", steps = steps }
end)
At (73, function ()
	if not G then
		report.log [#report.log + 1] = { at = "3: no area the engine blocked" }
		return
	end
	local row = { at = "3: G, the engine's block cleared from Lua", before = Flags (G) }
	G:MarkAsUnblocked ()
	row.cleared = Flags (G)
	report.log [#report.log + 1] = row
	At (5, function () report.log [#report.log + 1] = { at = "3: G, 5 s on", G = Flags (G) } end)
end)

-- 4: ours under a door, through Wetsands' RefreshBlockers
At (75, function ()
	if not D then
		report.log [#report.log + 1] = { at = "4: no area under a door" }
		return
	end
	D:MarkAsBlocked ()
	local row = { at = "4: D, ours set", before = Flags (D) }
	local npc = GAMEMODE:Include ("npc_manager")
	row.npcLoaded = npc ~= nil and npc ~= false
	if npc then
		npc.nextBlockerRefresh = 0
		npc:RefreshBlockers (CurTime ())
		row.afterRefresh = Flags (D)
	end
	report.log [#report.log + 1] = row
	D:MarkAsUnblocked ()
end)

-- 6: the crates asleep
At (80, function ()
	local rows = {}
	for _, c in ipairs (crates) do
		local phys = IsValid (c.crate) and c.crate:GetPhysicsObject ()
		rows [#rows + 1] =
		{
			area = c.area:GetID (), attributes = c.area:GetAttributes (), flags = Flags (c.area),
			asleep = IsValid (phys) and phys:IsAsleep (), mass = IsValid (phys) and phys:GetMass (),
			convexes = IsValid (phys) and #(phys:GetMeshConvexes () or {}),
			pos = IsValid (c.crate) and tostring (c.crate:GetPos ()), centre = tostring (c.area:GetCenter ())
		}
	end
	report.log [#report.log + 1] = { at = "6: crates", crates = rows }
end)

-- 2: through a wave
At (90, function ()
	local mvm = GAMEMODE:IsIncluded ("mvm") and GAMEMODE:Include ("mvm")
	if mvm then mvm:StartWave () end
	Read ("2: wave started (" .. tostring (mvm ~= nil and mvm ~= false) .. ")")
end)
At (95,  function () Read ("2: wave +5 s") end)
At (110, function () Read ("2: wave +20 s") end)
At (115, function ()
	local relays = ents.FindByName ("wave_finished_relay")
	for _, relay in ipairs (relays) do relay:Fire ("Trigger") end
	Read ("2: wave_finished_relay fired (" .. #relays .. ")")
end)
At (120, function () Read ("2: wave end +5 s") end)
At (135, function () Read ("2: wave end +20 s") end)

-- 5: a cleanup and a round restart
At (145, function ()
	game.CleanUpMap ()
	Read ("5: CleanUpMap, at once")
end)
At (150, function () Read ("5: CleanUpMap +5 s") end)
At (155, function ()
	local rounds = GAMEMODE:IsIncluded ("rounds") and GAMEMODE:Include ("rounds")
	if rounds then rounds:RestartRound () end
	Read ("5: RestartRound (" .. tostring (rounds ~= nil and rounds ~= false) .. ")")
end)
At (160, function () Read ("5: RestartRound +5 s") end)
At (170, function ()
	Read ("5: RestartRound +15 s")
	for _, area in ipairs ({ A, B }) do
		if IsValid (area) then area:MarkAsUnblocked () end
	end
	hook.Remove ("PostCleanupMap", "navgenplus_mvm_probe")
	report.done = true
end)

return util.TableToJSON (
	{
		map = report.map, areas = report.areas, counts = report.counts, picked = report.picked,
		blockers = #report.blockers
	}
)
