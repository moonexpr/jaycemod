-- The Debug NextSoldier panel (cl_ns_debug.lua), the actor context menu (nb2_debug's, NextBot2's
-- nextbot2/debug/cl_menu.lua, to which the panel's file adds the war's entries) and the AI War
-- panel's slot list (sh_aiwar.lua, cl_aiwar_slots.lua) run only commands and convars the gamemode
-- and its addons register; the menu has a toggle for every debug layer and every part of the
-- overlay, and the panel a checkbox per part.
local T = dofile ("tests/harness.lua")

local ROOT = T.ROOT
local PANEL = ROOT .. "cl_ns_debug.lua"
local MENU = T.ADDON_TREES.nextbot2 .. "nextbot2/debug/cl_menu.lua"
local VIEW = ROOT .. "cl_war_overlay.lua"
local AIWAR_PANEL = ROOT .. "sh_aiwar.lua"
local SLOT_LIST = ROOT .. "cl_aiwar_slots.lua"

local function ReadFile (path)
	local f = assert (io.open (path, "r"))
	local text = f:read ("*a")
	f:close ()
	return text
end

-- Every command and convar registered anywhere in the gamemode.
local function Registered ()
	local names = {}
	local list = assert (io.popen ("find " .. ROOT .. " " .. T.ADDON_TREES.nextsoldier .. " " .. T.ADDON_TREES.wartactics .. " -name '*.lua'"))
	for path in list:lines () do
		local text = ReadFile (path)
		for name in text:gmatch ('concommand%.Add%s*%(%s*"([%w_]+)"') do names [name] = true end
		for name in text:gmatch ('CreateConVar%s*%(%s*"([%w_]+)"') do names [name] = true end
		for name in text:gmatch ('CreateClientConVar%s*%(%s*"([%w_]+)"') do names [name] = true end
		-- nb2_debug's commands, registered from a table of names
		for name in text:gmatch ("COMMANDS%.(nb2_[%w_]+)%s*=%s*function") do names [name] = true end
		-- NextSoldier's commands, registered through AdminCommand and WarCommand
		for name in text:gmatch ('AdminCommand%s*%(%s*"([%w_]+)"') do names [name] = true end
		for name in text:gmatch ('WarCommand%s*%(%s*"([%w_]+)"') do names [name] = true end
		-- the AI war's, through Command and SlotCommand, and its pins' from a table
		for name in text:gmatch ('Command%s*%(%s*"([%w_]+)"') do names [name] = true end
		for name in text:gmatch ("(mp_aiwar_slots_[%w_]+)%s*=%s*{") do names [name] = true end
	end
	list:close ()
	return names
end

T.test ("every command the panels and the menu run is registered", function ()
	local panel = ReadFile (PANEL) .. ReadFile (AIWAR_PANEL) .. ReadFile (SLOT_LIST)
	local registered = Registered ()
	local count = 0
	-- the menu is NextBot2's: its hook.Run is no command's
	for name in (panel .. ReadFile (MENU)):gmatch ('RunConsoleCommand%s*%(%s*"([%w_]+)"') do
		count = count + 1
		T.eq (registered [name], true, name)
	end
	for name in panel:gmatch ('panel:Button%s*%(%s*"[^"]*",%s*"([%w_]+)"') do
		count = count + 1
		T.eq (registered [name], true, name)
	end
	for name in panel:gmatch ('[^%w_]Run%s*%(%s*"([%w_]+)"') do
		count = count + 1
		T.eq (registered [name], true, name)
	end
	for name in panel:gmatch ('command = "([%w_]+)"') do
		count = count + 1
		T.eq (registered [name], true, name)
	end
	T.eq (count >= 20, true, "the panels' commands were found: " .. count)
end)

T.test ("the menu toggles and the panel checks every part of the overlay, and the overlay reads each part", function ()
	local menu, panel = ReadFile (MENU), ReadFile (PANEL)
	local view = ReadFile (VIEW)
	local Overlay = T.require ("battle_brawlers.overlay_parts")
	T.eq (menu:find ('hook.Run%s*%("NextBot2DebugMenu", menu, index%)') ~= nil, true, "the menu takes a host's entries")
	T.eq (panel:find ("parts:AddOption (Overlay.LABELS [part]", 1, true) ~= nil, true, "a toggle per part")
	T.eq (panel:find ("for _, group in ipairs (Overlay.GROUPS) do", 1, true) ~= nil, true, "a section per group")
	T.eq (panel:find ("for _, part in ipairs (group.parts) do panel:CheckBox (Overlay.LABELS [part], Overlay.ConVar (part))", 1, true) ~= nil,
		true, "a checkbox per part, in its group's section")
	for _, part in ipairs (Overlay.PARTS) do
		T.eq (type (Overlay.LABELS [part]),                                        "string", "a label for " .. part)
		T.eq (view:find ("Shows (Parts." .. part:upper () .. ")", 1, true) ~= nil, true, "the overlay reads " .. part)
	end
end)

T.test ("selecting an NPC for debug is its own entry beside Debug NPC, checked for the one selected", function ()
	local menu = ReadFile (MENU)
	local select = menu:match ('properties%.Add%s*%(%s*"nb2_debug_select",%s*(%b{})%s*%)')
	T.eq (select ~= nil, true, "its own property")
	T.eq (select:find ('MenuLabel = "Select NPC for Debug"', 1, true) ~= nil, true, "named")
	T.eq (select:find ('Type = "toggle"', 1, true) ~= nil, true, "a toggle")
	T.eq (menu:match ('properties%.Add%s*%(%s*"nb2_debug_menu",%s*(%b{})%s*%)'):find ("nb2_debug_select", 1, true), nil, "not inside Debug NPC")
end)

T.test ("the menu toggles every debug layer, and the panel keeps only showing and clearing them all", function ()
	local menu, panel = ReadFile (MENU), ReadFile (PANEL)
	local Debug = nextbot2.debug.model
	local labelled = 0
	for _, layer in ipairs (Debug.LAYERS) do
		-- a custom slot is labelled by the library that claims it (Debug.Claims)
		if not Debug.SLOT_KINDS [layer] then
			labelled = labelled + 1
			T.eq (menu:find ("[Debug." .. layer .. "]", 1, true) ~= nil, true, "a label for " .. layer)
		end
	end
	T.eq (labelled >= 8,                                                            true, "the layers were found")
	T.eq (menu:find ("for _, claim in ipairs%s*%(Debug.Claims%s*%(%)%) do") ~= nil, true, "and a toggle for each slot claimed")
	T.eq (panel:find ('"Show All"', 1, true) ~= nil,                                true, "show all")
	T.eq (panel:find ('"Clear All"', 1, true) ~= nil,                               true, "clear all")
	T.eq (panel:find ("Toggle(", 1, true),                                          nil, "no toggles left in the panel")
end)

T.test ("the slot list debugs a soldier with the same menu its NPC's own context menu shows", function ()
	local menu, slots = ReadFile (MENU), ReadFile (SLOT_LIST)
	local debug = menu:match ('properties%.Add%s*%(%s*"nb2_debug_menu",%s*(%b{})%s*%)')
	T.eq (debug:find ("DebugMenu%s*%(") ~= nil,                              true, "the NPC's menu is the shared one")
	T.eq (slots:find ("nextbot2.debug.menu.DebugMenu (", 1, true) ~= nil,    true, "so is the slot list's")
	T.eq (slots:find ("nextbot2.debug.menu.SelectOption (", 1, true) ~= nil, true, "and its selection toggle")
end)

T.test ("the panel turns the overlay and the every-NPC layers on and off, its boxes kept to what the server says", function ()
	local panel = ReadFile (PANEL)
	T.eq (panel:find ('RunConsoleCommand ("nb2_debug", layer)', 1, true) ~= nil, true, "toggles a layer")
	for _, layer in ipairs ({ "PATH", "BEHAVIOR", "VISION" }) do
		T.eq (panel:find ("[Debug." .. layer .. "]", 1, true) ~= nil, true, "a box for " .. layer)
	end
	T.eq (panel:find ('RunConsoleCommand ("ws_aiwar_debug")', 1, true) ~= nil,             true, "toggles the overlay")
	T.eq (panel:find ('hook.Add ("NextBot2DebugState", "sand_ns_debug"', 1, true) ~= nil,  true, "hears the layers shown")
	T.eq (panel:find ('hook.Add ("SandWarOverlayState", "sand_ns_debug"', 1, true) ~= nil, true, "and whether the overlay is")
end)

T.test ("ticking a part of the overlay turns the overlay on, so the part shows", function ()
	local panel = ReadFile (PANEL)
	T.eq (panel:find ("panel:CheckBox (Overlay.LABELS [part], Overlay.ConVar (part)).OnChange = ShowOverlayOnTick", 1, true) ~= nil,
		true, "each part's box")
	T.eq (panel:find ("if checked then SetOverlay (true) end", 1, true) ~= nil, true, "on a tick")
	T.eq (panel:find ('if on ~= overlayShown then RunConsoleCommand ("ws_aiwar_debug") end', 1, true) ~= nil, true, "only when it is off")
end)

T.finish ()
