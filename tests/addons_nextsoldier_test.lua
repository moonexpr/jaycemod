-- NextSoldier's addon (addons/nextsoldier): the soldier's modules under
-- lua/nextsoldier/, its base entities under lua/entities/, and the response
-- rules it speaks by (their GMod modules, their autorun and their scripts).
-- The gamemode loads the modules from the LUA path's root, not its own
-- folder, and keeps none of them.
local T = dofile ("tests/harness.lua")

local ADDON = "addons/nextsoldier/"
local GAMEMODE_BASES = { "base_nextsoldier_npc", "base_nextsoldier_combat" }
local RESPONSE_RULES =
{
	"lua/includes/modules/responserules.lua",
	"lua/includes/modules/responserules_script.lua",
	"lua/autorun/server/responserules.lua",
	"scripts/responserules/response_rules.txt",
	"scripts/responserules/combine.txt",
	"scripts/responserules/rebel.txt",
	"scripts/responserules/gestures.txt"
}

local function Exists (path)
	local file = io.open (path, "r")
	if file then file:close () end
	return file ~= nil
end

local function Lines (command)
	local pipe = assert (io.popen (command))
	local lines = {}
	for line in pipe:lines () do lines [#lines + 1] = line end
	pipe:close ()
	return lines
end

T.test ("the addon has a manifest", function ()
	T.eq (Exists (ADDON .. "addon.json"), true, ADDON .. "addon.json")
end)

T.test ("every nextsoldier module the index publishes is the addon's", function ()
	local count = 0
	for module in pairs (T.Published.global) do
		if module:match ("^nextsoldier%.") then
			count = count + 1
			T.eq (T.Path (module),          ADDON .. "lua/" .. module:gsub ("%.", "/") .. ".lua", module)
			T.eq (Exists (T.Path (module)), true,                                                 T.Path (module))
		end
	end
	T.eq (count > 0, true, "nextsoldier modules published")
end)

T.test ("the index runs from the addon", function ()
	T.eq (T.File ("nextsoldier/sh_init.lua"), ADDON .. "lua/nextsoldier/sh_init.lua")
	T.eq (Exists (T.File ("nextsoldier/sh_init.lua")), true, "the addon's index")
end)

T.test ("the gamemode keeps no NextSoldier module", function ()
	T.eq (#Lines ("ls " .. T.ROOT .. "nextsoldier/ 2>/dev/null"), 0, T.ROOT .. "nextsoldier/")
end)

local GAMEMODE_ENTITIES = "addons/sandcastle/gamemodes/wetsands/entities/entities/"

T.test ("the soldier's base is the addon's; the gamemode's actors and combatants are the gamemode's", function ()
	for _, base in ipairs ({ "base_nextbot2", "base_nextsoldier" }) do
		T.eq (Exists (ADDON .. "lua/entities/" .. base .. "/init.lua"), true, base .. " in the addon, a folder entity")
		T.eq (Exists (ADDON .. "lua/entities/" .. base .. "/shared.lua"), true, base .. "'s shared part")
		T.eq (Exists (GAMEMODE_ENTITIES .. base .. ".lua"), false, base .. " out of the gamemode")
	end
	for _, class in ipairs (GAMEMODE_BASES) do
		T.eq (Exists (GAMEMODE_ENTITIES .. class .. ".lua"),        true,  class .. " in the gamemode")
		T.eq (Exists (ADDON .. "lua/entities/" .. class .. ".lua"), false, class .. " out of the addon")
	end
end)

local function Read (path)
	local file = assert (io.open (path))
	local text = file:read ("*a")
	file:close ()
	return text
end

local function Code (path)
	return (Read (path):gsub ("%-%-%[%[.-%]%]", ""):gsub ("%-%-[^\n]*", ""))
end

-- The war's soldier, npc_nextsoldier, a folder entity: every file of it.
local function SoldierCode ()
	local parts = {}
	local folder = "addons/sandcastle/gamemodes/wetsands/entities/entities/npc_nextsoldier"
	for _, path in ipairs (Lines ("find " .. folder .. " -name '*.lua' | sort")) do
		parts [#parts + 1] = Code (path)
	end
	return table.concat (parts, "\n")
end

-- A folder entity's code, every file of it, and its base's under it: the soldier's base is
-- base_nextsoldier on base_nextbot2.
local function BaseCode ()
	local parts = {}
	for _, base in ipairs ({ "base_nextbot2", "base_nextsoldier" }) do
		for _, path in ipairs (Lines ("find " .. ADDON .. "lua/entities/" .. base .. " -name '*.lua' | sort")) do
			parts [#parts + 1] = Code (path)
		end
	end
	return table.concat (parts, "\n")
end

-- Its modules, its entities and its bot player classes (lua/nextbots/: player_nextsoldier among them).
T.test ("NextSoldier reads nothing of the gamemode or wartactics, whose host hands it what it needs", function ()
	local paths = Lines ("find " .. ADDON .. "lua/nextsoldier " .. ADDON .. "lua/entities " .. ADDON ..
		"lua/nextbots -name '*.lua'")
	T.eq (#paths > 0, true, "the files were found")
	for _, path in ipairs (paths) do
		local code = Code (path)
		T.eq (code:find ("%f[%w_]WS%f[^%w_]"),         nil, path .. " reads WS")
		T.eq (code:find ("%f[%w_]GAMEMODE%f[^%w_]"),   nil, path .. " reads GAMEMODE")
		T.eq (code:find ("%f[%w_]wartactics%f[^%w_]"), nil, path .. " reads wartactics")
		for _, used in ipairs (T.Uses (code)) do
			T.eq (used:match ("^games%.") or used:match ("^features%.") or used:match ("^includes%.")
				or used:match ("^wartactics%."), nil, path .. " reads " .. used)
		end
	end
end)

-- The debugger's realm controllers (nb2_*, the debug layer's wire and menus, NextSoldier's layer):
-- files, not modules.
local DEBUGGER =
{
	["nextbot2/debug/cl.lua"] = true,
	["nextbot2/debug/cl_menu.lua"] = true,
	["nextbot2/debug/sv.lua"] = true,
	["nextbot2/debug/sv_trace.lua"] = true,
	["nextbot2/debug/sh_wire.lua"] = true,
	["nextbot2/debug/sv_wire.lua"] = true,
	["nextbot2/debug/cl_wire.lua"] = true,
	["nextbot2/debug/sh_commands.lua"] = true,
	["nextbot2/debug/sv_commands.lua"] = true,
	["nextbot2/debug/cl_commands.lua"] = true,
	-- NextSoldier's layer of it: its server's half and its view
	["nextsoldier/squad/sv_overlay.lua"] = true,
	["nextsoldier/squad/cl_overlay.lua"] = true
}

T.test ("NextSoldier loads by plain includes, a line a file, each its own module's name", function ()
	local init = Code (T.File ("nextsoldier/sh_init.lua"))
	T.eq (init:find ("Defer", 1, true),                                               nil, "no Defer")
	T.eq (init:find ("Namespace", 1, true),                                           nil, "no Namespace")
	T.eq (Code (T.ROOT .. "shared_loader.lua"):find ('Index("nextsoldier/', 1, true), nil, "not an Index of the gamemode's")

	local lines, order = {}, {}
	for path in init:gmatch ('Load%w*%s*%("([%w_/.]+)"%)') do
		T.eq (lines [path], nil, path .. " loaded once")
		lines [path] = true
		order [#order + 1] = path
	end
	for _, full in ipairs (Lines ("find " .. ADDON .. "lua/nextsoldier -name '*.lua'")) do
		local path = full:sub (#ADDON + #"lua/" + 1)
		if path ~= "nextsoldier/sh_init.lua" then
			T.eq (lines [path], true, path .. " has its line")
			-- an extension inserts into GMod's own objects (CNavArea, navmesh, Path) and publishes
			-- no module at its path (the nav gaps it keeps are the world collection's part), and
			-- the debugger's controllers run as files
			if not (path:match ("^nextbot2/extensions/") or DEBUGGER [path]) then
				local name = path:gsub ("%.lua$", ""):gsub ("/", ".")
				T.eq (Code (full):match ('module%s*%("([%w_.]+)"%)'), name, path .. " names its module")
			end
		end
	end
	T.eq (#order > 0, true, "the lines were read")
end)

-- nextbot2's exports are its collections and nextbot2.Iterator, which walks both kinds of its live
-- bots (B17); the NPCs' iterator and the bot players' are on their collections, nextbot2.npc and
-- nextbot2.player, as GMod's own player.Iterator is on its library
T.test ("the collections and nextbot2.Iterator are the addon's only exports, each file a part at its path", function ()
	local function Keys (library)
		local keys = {}
		for key in pairs (library) do keys [#keys + 1] = key end
		table.sort (keys)
		return table.concat (keys, ",")
	end
	T.eq (
		Keys (nextbot2),
		"Iterator,"
			.. "behavior,body,components,contract,debug,extensions,host,locomotion,npc,player,vision,world"
	)
	T.eq (Keys (nextsoldier), "behavior,body,host,locomotion,squad")
	T.eq (nextbot2.world.doors,             package.loaded ["nextbot2.world.doors"], "a part is its module")
	T.eq (type (nextbot2.world.BrushSweep), "function", "a single export is a function of its collection")
end)

T.test ("a host is held to the port before a soldier reads it", function ()
	local Host, NextBotHost = nextsoldier.host, nextbot2.host
	T.eq (pcall (Host.Install, {}), false, "a host lacking the port's methods is refused")
	local kept, keptSoldier = NextBotHost.current, Host.soldier
	local host = {}
	for _, method in ipairs (Host.PORT:Methods ()) do host [method] = function () end end
	T.eq (Host.Install (host), host)
	T.eq (NextBotHost.current, host, "NextBot2's host too")
	T.eq (Host.Soldier (),     host, "a soldier's mode answers both ports")
	local nextbot = {}
	for _, method in ipairs (NextBotHost.NEXTBOT:Methods ()) do nextbot [method] = function () end end
	T.eq (NextBotHost.Install (nextbot),   nextbot, "a plain NextBot's host needs NEXTBOT alone")
	T.eq (#NextBotHost.NEXTBOT:Methods (), 6, "Movement, PathClearance, PathDebug, Marksmanship, SolidMask, TeamOf")
	T.eq (Host.Install (nextbot),          nextbot, "a soldier's library takes a plain NextBot's host")
	T.eq (pcall (Host.Soldier),            false, "a soldier asks for the rest, and is refused naming it")
	NextBotHost.current, Host.soldier = kept, keptSoldier
end)

T.test ("a soldier's host says where the nearest health and the nearest ammo are", function ()
	local Host, NextBotHost = nextsoldier.host, nextbot2.host
	local kept, keptSoldier = NextBotHost.current, Host.soldier
	local soldiers = table.concat (Host.SOLDIER:Methods (), ",")
	T.eq (soldiers, "PlayerFactions,FactionEnemy,GazeUpdate,NearestHealth,NearestAmmo", "what a soldier needs over a NextBot")
	for _, method in ipairs (Host.SOLDIER:Methods ()) do
		T.eq (pcall (Host.PORT.Check, Host.PORT, { [method] = function () end }), false, method .. " alone is not the port")
	end
	-- a host from before the two: every other method of the port
	for _, lacking in ipairs ({ "NearestHealth", "NearestAmmo" }) do
		local host = {}
		for _, method in ipairs (Host.PORT:Methods ()) do
			if method ~= lacking then host [method] = function () end end
		end
		T.eq (pcall (Host.PORT.Check, Host.PORT, host), false, "the port refuses a host without " .. lacking)
		local whole = {}
		for _, method in ipairs (Host.PORT:Methods ()) do whole [method] = function () end end
		Host.Install (whole)
		local ok, why = pcall (Host.Install, host)
		T.eq (ok, false, "Install refuses a soldier's host without " .. lacking)
		T.eq (tostring (why):find (lacking, 1, true) ~= nil, true, "the refusal names " .. lacking)
		T.eq (NextBotHost.current, whole, "and leaves the host before it installed, NextBot2's too")
		T.eq (Host.Soldier (), whole, "and a soldier's")
	end
	NextBotHost.current, Host.soldier = kept, keptSoldier
end)

T.test ("jumping is the base's, whatever class asks it to", function ()
	local base = BaseCode ()
	local war = SoldierCode ()
	for _, method in ipairs (
		{
			"ShouldClimb", "PerformVault", "Hop", "PerformHop",
			"PerformSprintJump", "GetJumpAct", "GetJumpSequence", "ShouldPlayJump"
		}
	) do
		T.eq (base:find ("function ENT:" .. method .. "%s*%(") ~= nil, true, method .. " in the base")
	end
	for _, method in ipairs ({ "PerformVault", "PerformSprintJump", "Hop", "PerformHop" }) do
		T.eq (war:find ("function ENT:" .. method .. "%s*%("), nil, method .. " out of the war's soldier")
	end
end)

-- A bot's one word on vaulting is PerformVault (a direction or a plan), and on a sprint jump
-- PerformSprintJump (a point or a nav area): planning one, a vault's push across each tick, the
-- vault of what holds up a path, a path's own sprint jumps and its verdicts on the laid ones are
-- its locomotion's, under the hood.
T.test ("a vault is PerformVault and a sprint jump PerformSprintJump; the rest is the locomotion's own", function ()
	local base = BaseCode ()
	local war = SoldierCode ()
	for _, method in ipairs (
		{ "Vault", "VaultPlan", "VaultRun", "VaultPush", "SprintLimits", "SprintTold", "SprintJumpOf", "SprintPathGoal" }
	) do
		T.eq (base:find ("function ENT:" .. method .. "%s*%("), nil, method .. " is no method of the bot")
		T.eq (base:find (":" .. method .. "%s*%("),             nil, method .. " is called on no bot")
		T.eq (war:find (":" .. method .. "%s*%("),              nil, method .. " is not the war's soldier's to call")
	end
	T.eq (war:find ("\"vaulted\""), nil, "the war's soldier reports no vault of its own")
end)

-- What a bot's vision answers of another is named for what is asked: whether it can see it, whether
-- it can recall it, where it predicts it will be; its distance to a point or an entity is DistanceTo.
T.test ("a bot's questions of its vision are CanSeeEntity, CanRecallEntity and PredictEntityMotion", function ()
	local base = BaseCode ()
	local war = SoldierCode ()
	for _, method in ipairs ({ "CanSeeEntity", "CanRecallEntity", "PredictEntityMotion", "DistanceTo", "GetEyePoint" }) do
		T.eq (base:find ("function ENT:" .. method .. "%s*%(") ~= nil, true, method .. " in the base")
	end
	for _, method in ipairs ({ "Sees", "Recognizes", "EstimateOf", "GetRangeTo", "SightEyes" }) do
		T.eq (base:find ("function ENT:" .. method .. "%s*%("), nil, method .. " is no method of the bot")
		T.eq (base:find (":" .. method .. "%s*%("),             nil, method .. " is called on no bot")
		T.eq (war:find (":" .. method .. "%s*%("),              nil, method .. " is not the war's soldier's to call")
	end
end)

T.test ("the response rules are merged into the addon", function ()
	for _, path in ipairs (RESPONSE_RULES) do T.eq (Exists (ADDON .. path), true, path) end
	T.eq (#Lines ("ls addons/responserules/ 2>/dev/null"), 0, "addons/responserules/ is gone")
	T.eq (T.Path ("responserules"), ADDON .. "lua/includes/modules/responserules.lua", "GMod's require finds it")
end)

T.test ("the base takes the one model its profile gives and falls as a player falls", function ()
	local base = BaseCode ()
	T.eq (base:find ("bot:SetModel(profile.Model)", 1, true) ~= nil,              true, "its model")
	T.eq (base:find ("Models", 1, true),                                          nil,  "no list to draw one from")
	T.eq (base:find ("loco:SetGravity (SV_GRAVITY:GetFloat ())", 1, true) ~= nil, true, "a player's gravity")
	T.eq (base:find ('GetConVar ("sv_gravity")', 1, true) ~= nil,                 true, "sv_gravity's")
end)

T.test ("a path's climb lands past the ledge's foot, and plans its path again from there", function ()
	local base = BaseCode ()
	T.eq (base:find ("Leap.Landing(after, pos, goal.type == CLIMB_UP)", 1, true) ~= nil, true, "where it lands")
	T.eq (base:find ("done = function() bot:Repath() end", 1, true) ~= nil,              true, "its path planned again")
end)

T.test ("a rappel shows a rope and sounds, for as long as it lasts", function ()
	local war = SoldierCode ()
	T.eq (war:find ('ents.Create ("keyframe_rope")', 1, true) ~= nil, true, "the rope")
	T.eq (war:find ("self:DeleteOnRemove (self.nsRope)", 1, true) ~= nil, true, "gone with the soldier")
	T.eq (war:find ("if self.Rappelling then self:RappelEnd (true) end", 1, true) ~= nil, true, "gone on landing")
	T.eq (war:find ("if self.Rappelling then self:RappelEnd (false) end", 1, true) ~= nil, true, "gone on death")
end)

T.test ("a hard landing slows the body while it recovers", function ()
	local base = BaseCode ()
	local war = SoldierCode ()
	T.eq (base:find ("self:Recovering (gait, now)", 1, true) ~= nil, true, "its speed each tick")
	-- its locomotion notices the fall itself and tells the class by a hook; no class tells the bot
	T.eq (base:find ("Model.Fall (", 1, true) ~= nil,          true, "its fall kept each tick")
	T.eq (base:find ("function ENT:OnFallImpact%s*%(") ~= nil, true, "its class told of a hard landing")
	T.eq (base:find ("function ENT:HardLanding%s*%("),         nil,  "no HardLanding for a class to call")
	T.eq (war:find (":HardLanding%s*%("),                      nil,  "nor does the war's soldier call one")
end)

T.finish ()
