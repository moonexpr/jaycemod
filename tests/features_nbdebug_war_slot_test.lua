-- includes.nbdebug.war_slot: the AI war's overlay (lanes, fronts, fire teams) on the nb2_debug
-- layer (B14). It stays Wetsands': the gamemode claims nextbot2.debug.model's GAME1 slot with it,
-- on the server to hear who shows it and on clients to draw it, and NextBot2 names no war.
local T = dofile ("tests/harness.lua")
local WarSlot = T.require ("includes.nbdebug.war_slot")
local Debug = nextbot2.debug.model

local NBDEBUG = T.ROOT .. "includes/nbdebug/"

local function ReadFile (path)
	local file = assert (io.open (path))
	local text = file:read ("*a")
	file:close ()
	return text
end

T.test ("Wetsands claims GAME1 for the AI war's overlay, and again on a reload", function ()
	local function Draw () end
	local function Again () end
	T.eq (WarSlot.Claim (Draw), Debug.GAME1, "the slot it holds")
	local vacant, holder = Debug.IsVacant (Debug.GAME1)
	T.eq (vacant, false)
	T.eq (holder, WarSlot.HOLDER, "held by Wetsands")
	T.eq (WarSlot.HOLDER, "wetsands")
	T.eq (WarSlot.Claim (Again), Debug.GAME1, "a reload's claim replaces its own")
	local help = Debug.Help ()
	T.eq (help:find ("GAME1: " .. WarSlot.LABEL, 1, true) ~= nil, true, "its label in the command's help")
	Debug.Release (Debug.GAME1, WarSlot.HOLDER)
end)

-- The server claims it as the gamemode loads (sv_nbdebug.lua, the layer's commands), the nbdebug
-- feature loading only on a first command; a client as the feature's view loads (cl.lua), which
-- the server's claim loads for whoever shows GAME1.
T.test ("the gamemode's server and the overlay's view each claim it", function ()
	for _, path in ipairs ({ T.ROOT .. "sv_nbdebug.lua", NBDEBUG .. "cl.lua" }) do
		local code = ReadFile (path):gsub ("%-%-[^\n]*", "")
		T.eq (code:find ("WarSlot.Claim%s*%(") ~= nil, true, path .. " claims GAME1")
	end
end)

T.finish ()
