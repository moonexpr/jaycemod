-- What of NextBot2 and NextSoldier a client is sent and runs. Clients simulate no NextBot's input controller:
-- they draw bots, hear their steps and show the nb2_* debug view, so they are sent only the
-- modules their own files read, and the rest (actions, vision, squads, orders, the registry of
-- actions) stays on the server, where it cannot be read or tampered with. Each loader is run in
-- each realm over fakes that record what it sends, includes and requires, as GMod would.
local T = dofile ("tests/harness.lua")

-- A list as text, to compare with T.eq.
local function L (list) return table.concat (list, ", ") end

local function ReadFile (path)
	local file = assert (io.open (path))
	local text = file:read ("*a")
	file:close ()
	return text
end

-- A file's path in the tree, an entity's in NextSoldier's addon.
local function File (path)
	if path:match ("^entities/") then return T.ADDON_TREES.nextsoldier .. path end
	return T.File (path)
end

local function Sorted (list)
	local copy = {}
	for i, value in ipairs (list) do copy [i] = value end
	table.sort (copy)
	return copy
end

-- The modules a client keeps, each with a file a client runs that reads it there (its global).
local CLIENT_MODULES =
{
	{ "nextbot2/host.lua", "nextbot2.host", "nextsoldier/host.lua" },
	{ "nextbot2/body/gaze.lua", "nextbot2.body.gaze", "wetsands/gamemode/cl_gaze.lua" },
	{ "nextbot2/body/noise.lua", "nextbot2.body.noise", "wetsands/gamemode/sh_footsteps.lua" },
	{ "nextbot2/behavior.lua", "nextbot2.behavior", "entities/npc_pathfollower/shared.lua" },
	{ "nextbot2/debug/model.lua", "nextbot2.debug.model", "nextbot2/debug/cl.lua" },
	{ "nextbot2/debug/sh_wire.lua", "nextbot2.debug.wire", "nextbot2/debug/cl.lua" },
	{ "nextbot2/debug/sh_commands.lua", "nextbot2.debug.commands", "nextbot2/debug/cl_commands.lua" },
	{ "nextsoldier/host.lua", "nextsoldier.host", "entities/base_nextsoldier/cl_init.lua" },
	{ "nextsoldier/squad/overlay.lua", "nextsoldier.squad.overlay", "nextsoldier/squad/cl_overlay.lua" }
}

-- What only clients run: the debug view and its menu, and NextSoldier's layer's view.
local CLIENT_ONLY =
{
	"nextbot2/debug/cl_wire.lua",
	"nextbot2/debug/cl_commands.lua",
	"nextbot2/debug/cl.lua",
	"nextbot2/debug/cl_menu.lua",
	"nextsoldier/squad/cl_overlay.lua"
}

local function Expected (init, withInit)
	local prefix = init:match ("^([%w_]+)/")
	local list = {}
	if withInit then list [#list + 1] = init end
	for _, entry in ipairs (CLIENT_MODULES) do
		if entry [1]:match ("^([%w_]+)/") == prefix then list [#list + 1] = entry [1] end
	end
	for _, path in ipairs (CLIENT_ONLY) do
		if path:match ("^([%w_]+)/") == prefix then list [#list + 1] = path end
	end
	return Sorted (list)
end

-- Runs a loader in a realm (SERVER, CLIENT, or neither: a harness outside GMod) over fakes, and
-- gives back what it sent, included and required, and whether it checked the registry.
local function Run (init, server, client)
	local record = { sent = {}, included = {}, required = {}, checked = false }
	local env =
	{
		SERVER = server,
		CLIENT = client,
		AddCSLuaFile = function (path) record.sent [#record.sent + 1] = path end,
		include = function (path) record.included [#record.included + 1] = path end,
		require = function (name) record.required [#record.required + 1] = name end,
		util = { IsBinaryModuleInstalled = function () return false end },
		hook = { Add = function () end },
		concommand = {},
		player = {},
		nextbot2 = { player = { Install = function () end } },
		nextsoldier = {},
		action_registry = { Check = function () record.checked = true end }
	}
	local chunk = assert (loadfile (T.File (init)))
	setfenv (chunk, setmetatable (env, { __index = _G })) ()
	record.sent, record.included = Sorted (record.sent), Sorted (record.included)
	return record
end

for _, init in ipairs ({ T.NEXTBOT2_INIT, T.NEXTSOLDIER_INIT }) do
	T.test (init .. " sends clients only what their files read", function ()
		T.eq (L (Run (init, true, false).sent), L (Expected (init, true)), "sent")
	end)

	T.test (init .. " runs on a client only what its files read", function ()
		local client = Run (init, false, true)
		T.eq (L (client.included), L (Expected (init, false)), "included")
		T.eq (L (client.required), "",                         "no action registry, nor binary, required")
		T.eq (client.checked,      false,                      "no registry of actions to check")
	end)

	T.test (init .. " runs everything else on the server, as a harness does", function ()
		local server, harness = Run (init, true, false), Run (init, false, false)
		T.eq (L (harness.included), L (server.included), "a harness runs what the server runs")
		local ran = {}
		for _, path in ipairs (server.included) do ran [path] = true end
		for _, path in ipairs (Expected (init, false)) do
			local clientOnly = false
			for _, only in ipairs (CLIENT_ONLY) do clientOnly = clientOnly or only == path end
			T.eq (ran [path] == true, not clientOnly, path .. " run on the server unless only clients run it")
		end
	end)
end

T.test ("NextBot2's global libraries are the server's: neither sent nor required on a client", function ()
	local server, client = Run (T.NEXTBOT2_INIT, true, false), Run (T.NEXTBOT2_INIT, false, true)
	T.eq (L (server.required), "action_registry, nav_notes", "the server requires them")
	T.eq (L (client.required), "",                           "a client does not")
	for _, path in ipairs (server.sent) do
		T.eq (path:find ("action_registry", 1, true), nil, "not sent: " .. path)
		T.eq (path:find ("nav_notes", 1, true),       nil, "not sent: " .. path)
	end
end)

-- The layers test reads uses by T.Published: a module the server alone loads is published as one
-- every realm loads is, so moving it off clients hides none of its readers.
T.test ("every module a loader loads, in any realm, is published to the layers test", function ()
	for _, init in ipairs ({ T.NEXTBOT2_INIT, T.NEXTSOLDIER_INIT }) do
		local server, client = Run (init, true, false), Run (init, false, true)
		for _, list in ipairs ({ server.included, client.included }) do
			for _, path in ipairs (list) do
				local module = path:gsub ("%.lua$", ""):gsub ("/", ".")
				T.eq (T.Published.module [module], module, path .. " published")
			end
		end
	end
end)

-- A module is kept on clients for what a client's own file reads of it: one no client file reads
-- any longer leaves the list.
for _, entry in ipairs (CLIENT_MODULES) do
	local path, global, reader = entry [1], entry [2], entry [3]
	T.test (path .. " is read on clients, by " .. reader, function ()
		local text = ReadFile (File (reader)):gsub ("%-%-[^\n]*", "")
		local at = text:find ("%f[%w_.]" .. global:gsub ("%.", "%%.") .. "%f[^%w_]")
		T.eq (at ~= nil, true, reader .. " reads " .. global)
		local guard = text:find ("if CLIENT then return end", 1, true)
		T.eq (guard == nil or guard > at, true, reader .. " reads it before any client returns")
	end)
end

-- info_annotator, a point entity's single file, which GMod runs on clients too: the annotator is
-- the server's, and a client defines and hooks nothing of it.
T.test ("info_annotator does nothing on a client", function ()
	local hooks = {}
	local env =
	{
		CLIENT = true,
		SERVER = false,
		ENT = {},
		nextbot2 = {},
		hook = { Add = function (name) hooks [#hooks + 1] = name end }
	}
	local chunk = assert (loadfile (File ("entities/info_annotator.lua")))
	setfenv (chunk, setmetatable (env, { __index = _G })) ()
	T.eq (env.ENT.Type,                   "point", "the entity is still registered, as GMod needs")
	T.eq (L (hooks),                      "",      "no hook: a client makes no annotator")
	T.eq (rawget (env.nextbot2, "world"), nil,     "and reads no nextbot2.world")
end)

T.finish ()
