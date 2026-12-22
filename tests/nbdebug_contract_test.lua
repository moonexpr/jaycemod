-- The AI war's overlay's two ends agree: its view (cl_war_overlay.lua) listens to the game events
-- the war fires for it, which sh_war_overlay.lua defines (their fields and widths, for both
-- realms); and what the path layer of nb2_debug (nextbot2.debug, which took the place of Wetsands'
-- own debug controller) reads of the soldier's bases and the war's bodies is there.
local T = dofile ("tests/harness.lua")

local ROOT = T.ROOT
-- nb2_debug's server and its view (NextBot2's)
local DEBUG = T.ADDON_TREES.nextbot2 .. "nextbot2/debug/sv.lua"
local DEBUG_VIEW = T.ADDON_TREES.nextbot2 .. "nextbot2/debug/cl.lua"
local DEBUG_SUBJECTS = T.ADDON_TREES.nextbot2 .. "nextbot2/debug/subjects.lua"
-- The soldier's base: base_nextsoldier on base_nextbot2, folder entities, read whole.
local NEXTSOLDIER = { T.ADDON_TREES.nextsoldier .. "entities/base_nextbot2", T.ADDON_TREES.nextsoldier .. "entities/base_nextsoldier" }
-- the war's soldier, a folder entity, read whole
local WAR_SOLDIER = { ROOT .. "../entities/entities/npc_nextsoldier" }
local NAV = ROOT .. "sv_nav.lua"
-- the path cost's Lua twin (base_nextbot2's locomotion model, PricedInLua), beside the native one
local LOCOMOTION = T.ADDON_TREES.nextsoldier .. "entities/base_nextbot2/locomotion/sv_model.lua"
local BOT_SOLDIER = ROOT .. "../entities/nextbots/player_beachbot/sv_port.lua"
-- a bot player's base, whose path search reports (NextBot2's)
local BOT_PLAYER = T.ADDON_TREES.nextbot2 .. "nextbots/base_nextbot_player.lua"

local function ReadFile (path)
	if type (path) == "table" then
		local parts = {}
		for _, folder in ipairs (path) do
			local list = assert (io.popen ("find " .. folder .. " -name '*.lua' | sort"))
			for file in list:lines () do parts [#parts + 1] = ReadFile (file) end
			list:close ()
		end
		return table.concat (parts, "\n")
	end
	local f = assert (io.open (path, "r"))
	local text = f:read ("*a")
	f:close ()
	return text
end

-- The game event names a text fires, listens to or defines, as a set.
local function Names (text, call)
	local found = {}
	for name in text:gmatch (call .. "%s*%(\"([%w_]+)\"") do found [name] = true end
	return found
end

local view, shared = ReadFile (ROOT .. "cl_war_overlay.lua"), ReadFile (ROOT .. "sh_war_overlay.lua")
local debug, debugView, debugSubjects = ReadFile (DEBUG), ReadFile (DEBUG_VIEW), ReadFile (DEBUG_SUBJECTS)
local aiwar = T.RealmSource ("battle_brawlers", "sv")
local nextsoldier, warSoldier = ReadFile (NEXTSOLDIER), ReadFile (WAR_SOLDIER)
local locomotion = ReadFile (LOCOMOTION)
local nav, botSoldier = ReadFile (NAV), ReadFile (BOT_SOLDIER)
local botPlayer = ReadFile (BOT_PLAYER)

-- What the war fires for its overlay.
local OVERLAY_EVENTS = { "game_aiwar_debug", "game_aiwar_rooms", "game_aiwar_overlay" }

local function Fired ()
	local fired, found = {}, Names (aiwar, "Events%.Fire")
	for _, name in ipairs (OVERLAY_EVENTS) do fired [name] = found [name] end
	return fired
end

T.test ("the view listens to every game event the war fires for its overlay", function ()
	local heard, count = Names (view, "Listen"), 0
	for name in pairs (Fired ()) do
		count = count + 1
		T.eq (heard [name], true, "a listener for " .. name)
	end
	T.eq (count, #OVERLAY_EVENTS, "the events were found")
end)

T.test ("every game event the war fires for it is defined in the overlay's shared part, for both realms", function ()
	local defined = Names (shared, "Define")
	for name in pairs (Fired ()) do T.eq (defined [name], true, name .. " defined in sh_war_overlay.lua") end
end)

T.test ("base_nextsoldier reports watched path searches and records the passed cost generator", function ()
	T.eq (nextsoldier:find ("bot.DebugPathWatch", 1, true) ~= nil, true, "path watch")
	T.eq (nextsoldier:find ("recorder:Record (area:GetID ()", 1, true) ~= nil, true, "cost calls")
	T.eq (nextsoldier:find ("path:GetAllSegments() or {}", 1, true) ~= nil, true, "unreachable paths have no segments")
	T.eq (nextsoldier:find ('hook.Run ("OnPathComputed"', 1, true) ~= nil, true, "path report, naming nothing of the mode")
	T.eq (debug:find ('hook.Add ("OnPathComputed",', 1, true) ~= nil, true, "which the PATH layer hears")
end)

T.test ("the PATH layer draws each watched NextSoldier's live engine path and goal sphere", function ()
	T.eq (debug:find ("sub:Wants (bot, Debug.PATH)", 1, true) ~= nil,         true, "only PATH viewers are sent it")
	T.eq (nextsoldier:find ("if self.DebugDrawPath then", 1, true) ~= nil,    true, "base draws only while watched")
	T.eq (nextsoldier:find ("path:Draw ()", 1, true) ~= nil,                  true, "engine path overlay")
	T.eq (debugView:find ("render.DrawWireframeSphere%s*%(path.goal") ~= nil, true, "client goal sphere")
end)

T.test ("bot player path searches report to the PATH layer", function ()
	T.eq (debugSubjects:find ("self.inputController.DebugPathWatch = watch", 1, true) ~= nil, true,
		"a bot player's watch is set on its input controller")
	T.eq (botPlayer:find ("me.DebugPathWatch", 1, true) ~= nil, true, "its base reads the watch set on the player")
	T.eq (botPlayer:find ("nextbot2.host.current:PathDebug ()", 1, true) ~= nil, true, "uses the PATH report contract, its host's")
	T.eq (botPlayer:find ('hook.Run ("OnPathComputed", me', 1, true) ~= nil, true, "reports the search as the player bot")
	T.eq (botPlayer:find ("Debug.MoveOfSegment (segment.type)", 1, true) ~= nil, true, "preserves route move types")
	T.eq (aiwar:find ('hook.Add ("NextBot2DebugBots",', 1, true) ~= nil, true, "the war's bot players are offered for selection")
end)

T.test ("the shared path generator rejects areas and openings the agent's collision hull cannot fit", function ()
	T.eq (nav:find ("function WS.NavHullClearance (entity, mask, climb)", 1, true) ~= nil, true, "navigation-layer API")
	T.eq (nextsoldier:find ("Host.current:PathClearance (self)", 1, true) ~= nil, true, "NextBot uses the shared primitive")
	T.eq (nextsoldier:find ("if self.NativePathCost and native and native.Direct then return native.New (spec) end", 1, true) ~= nil, true, "the native cost first")
	T.eq (nextsoldier:find ("return Model.PricedInLua (spec)", 1, true) ~= nil, true, "else its Lua twin")
	T.eq (locomotion:find ("return cost (area, fromArea, ladder, elevator, length, fits)", 1, true) ~= nil, true, "passes clearance to the cost pipeline")
	T.eq (locomotion:find ("if fits == false then return -1 end", 1, true) ~= nil, true, "default generator rejects an unfit area")
	T.eq (locomotion:find ("local rise = fromArea:ComputeAdjacentConnectionHeightChange (area)", 1, true) ~= nil
		and locomotion:find ("if not Walkable (rise, limits) then", 1, true) ~= nil, true, "default generator rejects a rise beyond the body's jump")
	T.eq (warSoldier:find ("Base ().GetPathCostSpec (self, nil, bound, links)", 1, true) ~= nil, true,
		"combat costs are laid over the shared spec, its hull's clearance among it")
	T.eq (botSoldier:find ("WS.NavHullClearance (self.ent, WS.ClipMasks ().brushes)", 1, true) ~= nil, true, "bot players use their player hull")
	T.eq (botSoldier:find ("clearance = self:Body ()", 1, true) ~= nil, true,
		"bot player routes hand their hull's clearance to the search, which rejects an unfit area or opening")
	T.eq (botSoldier:find ("InputController (ply):ComputePath (ply, path, ToVector (goal), spec)", 1, true) ~= nil, true,
		"priced by the engine's search, the verdict asked natively")
end)

T.test ("a war's bot player's path is the engine's to lay and follow: nothing of it is followed in Lua", function ()
	local base = ReadFile (BOT_PLAYER)
	local fit = base:find ("spec.fit = GiveBodyMeasures (self, me)", 1, true)
	local route = botSoldier:find ("self.followPath = route and path or nil", 1, true)
	T.eq (fit ~= nil,   true, "laid by the binary where its body fits")
	T.eq (route ~= nil, true, "the path itself its route")
	for _, gone in ipairs ({ "PathDelegate", "StandOnRoute", "RoundCorners", "Locomotion:Steer", "BotSteering.Lean" }) do
		T.eq (botSoldier:find (gone, 1, true), nil, gone .. " is gone")
	end
end)

T.finish ()
