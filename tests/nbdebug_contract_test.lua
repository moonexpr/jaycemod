-- The nbdebug feature's two ends and its command file agree: the view
-- listens to the game events the controllers fire, the feature's shared
-- part defines them (their fields and widths, for both realms), and every
-- command the realm file registers has a handler.
local T = dofile ("tests/harness.lua")

local ROOT = T.ROOT
local COMMANDS = ROOT .. "sv_nbdebug.lua"
-- The soldier's base: base_nextsoldier on base_nextbot2, folder entities, read whole.
local NEXTSOLDIER = { T.ADDON_TREES.nextsoldier .. "entities/base_nextbot2", T.ADDON_TREES.nextsoldier .. "entities/base_nextsoldier" }
-- the war's soldier, a folder entity, read whole
local WAR_SOLDIER = { ROOT .. "../entities/entities/npc_nextsoldier" }
local NAV_CLEARANCE = T.ADDON_TREES.navgenplus .. "navgenplus/clearance.lua"
local NAV = ROOT .. "sv_nav.lua"
-- the path cost's Lua twin (base_nextbot2's locomotion model, PricedInLua), beside the native one
local LOCOMOTION = T.ADDON_TREES.nextsoldier .. "entities/base_nextbot2/locomotion/sv_model.lua"
local BOT_SOLDIER = ROOT .. "../entities/nextbots/ws_bot_soldier/sv_port.lua"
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

local controller, view = T.RealmSource ("nbdebug", "sv"), T.RealmSource ("nbdebug", "cl")
local shared = T.RealmSource ("nbdebug", "sh")
local aiwar = T.RealmSource ("aiwar", "sv")
local nextsoldier, warSoldier = ReadFile (NEXTSOLDIER), ReadFile (WAR_SOLDIER)
local locomotion = ReadFile (LOCOMOTION)
local navClearance, nav, botSoldier = ReadFile (NAV_CLEARANCE), ReadFile (NAV), ReadFile (BOT_SOLDIER)
local botPlayer = ReadFile (BOT_PLAYER)

-- What the nbdebug controller fires, and the AI war's overlay.
local function Fired ()
	local fired = Names (controller, "Events%.Fire")
	fired.game_aiwar_debug = Names (aiwar, "Events%.Fire").game_aiwar_debug
	return fired
end

T.test ("the view listens to every game event the controllers fire", function ()
	local heard, count = Names (view, "Listen"), 0
	for name in pairs (Fired ()) do
		count = count + 1
		T.eq (heard [name], true, "a listener for " .. name)
	end
	T.eq (count >= 7, true, "the events were found")
end)

T.test ("every game event they fire is defined in the feature's shared part, for both realms", function ()
	local defined = Names (shared, "Define")
	for name in pairs (Fired ()) do T.eq (defined [name], true, name .. " defined in sh.lua") end
end)

T.test ("the controller's game events are named game_nb_debug_<subject>", function ()
	for name in pairs (Names (controller, "Events%.Fire")) do
		T.eq (name:match ("^game_nb_debug_[a-z_]+$") ~= nil, true, name)
	end
end)

T.test ("every command the realm file registers has a handler in the controller", function ()
	local commands = ReadFile (COMMANDS)
	local count = 0
	for name in commands:gmatch ('name = "(ws_nb_[%a_]+)"') do
		count = count + 1
		T.eq (controller:find ("COMMANDS." .. name .. " = function", 1, true) ~= nil, true, name)
	end
	T.eq (count, 5, "five commands")
end)

T.test ("the debug controller includes every live base_nextsoldier not already registered", function ()
	T.eq (controller:find ("nextbot2.bots", 1, true) ~= nil,        true, "base registry")
	T.eq (controller:find ("found [ent] == nil", 1, true) ~= nil,   true, "preserves richer providers")
	T.eq (controller:find ("ent:DebugStack ()", 1, true) ~= nil,    true, "generic behavior stack")
	T.eq (controller:find ("ent:DebugWatch (log)", 1, true) ~= nil, true, "generic behavior watch")
end)

T.test ("base_nextsoldier reports watched path searches and records the passed cost generator", function ()
	T.eq (nextsoldier:find ("bot.DebugPathWatch", 1, true) ~= nil,           true, "path watch")
	T.eq (nextsoldier:find ("recorder:Record(area:GetID()", 1, true) ~= nil, true, "cost calls")
	T.eq (nextsoldier:find ("path:GetAllSegments() or {}", 1, true) ~= nil,  true, "unreachable paths have no segments")
	T.eq (nextsoldier:find ('hook.Run("OnPathComputed"', 1, true) ~= nil,    true, "path report, naming nothing of the mode")
	T.eq (controller:find ('hook.Add ("OnPathComputed",', 1, true) ~= nil,   true, "which the PATH layer hears")
end)

T.test ("the PATH layer draws each watched NextSoldier's live engine path and goal sphere", function ()
	T.eq (controller:find ("sub:Wants (bot, Debug.PATH)", 1, true) ~= nil,     true, "only PATH viewers enable it")
	T.eq (controller:find ("ent.DebugDrawPath = true", 1, true) ~= nil,        true, "sets the base draw flag")
	T.eq (nextsoldier:find ("if self.DebugDrawPath then", 1, true) ~= nil,     true, "base draws only while watched")
	T.eq (nextsoldier:find ("path:Draw()", 1, true) ~= nil,                    true, "engine path overlay")
	T.eq (view:find ("render.DrawWireframeSphere (path.goal", 1, true) ~= nil, true, "client goal sphere")
end)

T.test ("bot player path searches report to the PATH layer", function ()
	T.eq (controller:find ("ent:IsPlayer () and ent:IsBot ()", 1, true) ~= nil, true, "recognizes AI-war player bots")
	local sync = assert (controller:find ("ent.DebugPathWatch = watch", 1, true))
	local sameWatchReturn = assert (controller:find ("if same then return end", 1, true))
	T.eq (sync < sameWatchReturn, true, "synchronizes the bot player's watch even when the watch is unchanged")
	T.eq (botPlayer:find ("me.DebugPathWatch", 1, true) ~= nil, true, "its base reads the watch set on the player")
	T.eq (botPlayer:find ("nextbot2.host.current:PathDebug ()", 1, true) ~= nil, true, "uses the PATH report contract, its host's")
	T.eq (botPlayer:find ('hook.Run ("OnPathComputed", me', 1, true) ~= nil, true, "reports the search as the player bot")
	T.eq (botPlayer:find ("Debug.MoveOfSegment (segment.type)", 1, true) ~= nil, true, "preserves route move types")
	T.eq (aiwar:find ("found [ent] = entry.intention", 1, true) ~= nil, true, "bot players are registered for selection")
end)

T.test ("the shared path generator rejects areas and openings the agent's collision hull cannot fit", function ()
	T.eq (navClearance:find ("entity:GetCollisionBounds ()", 1, true) ~= nil, true, "reads any entity's current hull")
	T.eq (navClearance:find ("function Clearance:Area (area)", 1, true) ~= nil, true, "tests destination clearance")
	T.eq (navClearance:find ("function Clearance:Link (from, to)", 1, true) ~= nil, true, "tests crossing clearance")
	T.eq (navClearance:find ("NavGaps.FitLines (", 1, true) ~= nil, true, "checks possible crossings along an opening")
	T.eq (navClearance:find ("endpos = to", 1, true) ~= nil, true, "sweeps along the crossing direction")
	T.eq (nav:find ("function WS.NavHullClearance (entity, mask, climb)", 1, true) ~= nil, true, "navigation-layer API")
	T.eq (nextsoldier:find ("Host.current:PathClearance(self)", 1, true) ~= nil, true, "NextBot uses the shared primitive")
	T.eq (nextsoldier:find ("if self.NativePathCost and native and native.Direct then return native.New(spec) end", 1, true) ~= nil, true, "the native cost first")
	T.eq (nextsoldier:find ("return Model.PricedInLua(spec)", 1, true) ~= nil, true, "else its Lua twin")
	T.eq (locomotion:find ("return cost (area, fromArea, ladder, elevator, length, fits)", 1, true) ~= nil, true, "passes clearance to the cost pipeline")
	T.eq (locomotion:find ("if fits == false then return -1 end", 1, true) ~= nil, true, "default generator rejects an unfit area")
	T.eq (locomotion:find ("local rise = fromArea:ComputeAdjacentConnectionHeightChange (area)", 1, true) ~= nil
		and locomotion:find ("if not Walkable (rise, limits) then", 1, true) ~= nil, true, "default generator rejects a rise beyond the body's jump")
	T.eq (warSoldier:find ("Base ().PathCostSpec (self, nil, bound, links)", 1, true) ~= nil, true,
		"combat costs are laid over the shared spec, its hull's clearance among it")
	T.eq (botSoldier:find ("WS.NavHullClearance (self.ent, WS.ClipMasks ().brushes)", 1, true) ~= nil, true, "bot players use their player hull")
	T.eq (botSoldier:find ("clearance = self:Body ()", 1, true) ~= nil, true,
		"bot player routes hand their hull's clearance to the search, which rejects an unfit area or opening")
	T.eq (botSoldier:find ("InputController (ply):ComputePath (ply, path, ToVector (goal), spec)", 1, true) ~= nil, true,
		"priced by the engine's search, the verdict asked natively")
end)

T.test ("a war's bot player's path is the engine's to lay and follow: nothing of it is followed in Lua", function ()
	T.eq (botSoldier:find ("fit = self:BodyMeasures ()", 1, true) ~= nil,              true, "laid by the binary where its body fits")
	T.eq (botSoldier:find ("self.followPath = route and path or nil", 1, true) ~= nil, true, "the path itself its route")
	for _, gone in ipairs ({ "PathDelegate", "StandOnRoute", "RoundCorners", "Locomotion:Steer", "BotSteering.Lean" }) do
		T.eq (botSoldier:find (gone, 1, true), nil, gone .. " is gone")
	end
end)

T.test ("what a head logged reaches the overlay beside the behaviour's lines", function ()
	local file = assert (io.open (ROOT .. "features/nbdebug/sv.lua"))
	local controller = file:read ("*a")
	file:close ()
	T.eq (controller:find ("npc:LookLines (now)", 1, true) ~= nil, true, "read as the layer sends")
	T.eq (controller:find ("npc:WatchLook (", 1, true) ~= nil,     true, "logged only while wanted")
end)

T.finish ()
