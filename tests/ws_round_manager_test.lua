-- Wetsands' round_manager (sv_round_manager.lua) is Sandcastle's round interface carried out by
-- its rounds controller: it defines every function and constant Sandcastle's round_manager.lua
-- exports, and nothing of the old names.
local T = dofile ("tests/harness.lua")

local SANDCASTLE = "addons/sandcastle/gamemodes/sandcastle/gamemode/includes/modules/round_manager.lua"
local WETSANDS = "addons/sandcastle/gamemodes/wetsands/gamemode/sv_round_manager.lua"

local function Read (path)
	local f = assert (io.open (path))
	local text = f:read ("*a")
	f:close ()
	return text
end

-- Sandcastle's exports: its module's global functions and constants, by name. A name declared
-- local first (local Yield, TeamsReady...), then defined by a function statement, is its own.
local function SandcastleNames ()
	local text = Read (SANDCASTLE)
	local own = {}
	for list in text:gmatch ("\nlocal ([%w_, ]+)\n") do
		for name in list:gmatch ("[%w_]+") do own [name] = true end
	end
	local names = {}
	for name in text:gmatch ("\nfunction ([%w_]+) %(") do
		if not own [name] then names [name] = true end
	end
	for name in text:gmatch ("\n([A-Z][A-Z_]+) = ") do names [name] = true end
	return names
end

local function WetsandsNames ()
	local names = {}
	for name in Read (WETSANDS):gmatch ("\nfunction RoundManager%.([%w_]+) %(") do names [name] = true end
	for name in Read (WETSANDS):gmatch ("\nRoundManager%.([A-Z][A-Z_]+) = ") do names [name] = true end
	return names
end

T.test ("Wetsands' round_manager defines every name of Sandcastle's", function ()
	local wetsands = WetsandsNames ()
	local missing = {}
	for name in pairs (SandcastleNames ()) do
		if not wetsands [name] and not name:find ("^GR_STATE_") then missing [#missing + 1] = name end
	end
	table.sort (missing)
	T.eq (table.concat (missing, ", "), "", "missing")
end)

T.test ("the old names are gone from both", function ()
	for _, name in ipairs ({ "RoundOutcome", "Restart" }) do
		T.eq (SandcastleNames () [name], nil, "Sandcastle's " .. name)
		T.eq (WetsandsNames () [name],   nil, "Wetsands' " .. name)
	end
end)

T.finish ()
