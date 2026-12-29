-- The AI war's overlay (lanes, fronts, fire teams) on the nb2_debug layer (B14). It stays
-- Wetsands': the gamemode claims nextbot2.debug.model's GAME1 slot with it (sh_war_overlay.lua on
-- the server, to hear who shows it; cl_war_overlay.lua on clients, to draw it), and NextBot2 names
-- no war.
local T = dofile ("tests/harness.lua")
local Debug = nextbot2.debug.model

local SHARED = T.ROOT .. "sh_war_overlay.lua"
local VIEW = T.ROOT .. "cl_war_overlay.lua"

local function ReadFile (path)
	local file = assert (io.open (path))
	local text = file:read ("*a")
	file:close ()
	return text
end

-- sh_war_overlay.lua as the server runs it: its events defined on a stub, its claim NextBot2's own.
local function LoadShared ()
	local Inert = setmetatable ({},
		{
			__index = function (stub) return stub end,
			__call = function (stub) return stub end
		}
	)
	local sand = { Events = Inert }
	local env = setmetatable ({ WS = sand, SERVER = true, CLIENT = false, player = { GetAll = function () return {} end } }, { __index = _G })
	setfenv (assert (loadfile (SHARED)), env) ()
	return sand
end

T.test ("Wetsands claims GAME1 for the AI war's overlay, and again on a reload", function ()
	local sand = LoadShared ()
	local vacant, holder = Debug.IsVacant (Debug.GAME1)
	T.eq (vacant, false)
	T.eq (holder, sand.WAR_OVERLAY_HOLDER, "held by Wetsands")
	T.eq (sand.WAR_OVERLAY_HOLDER, "wetsands")
	LoadShared ()
	vacant, holder = Debug.IsVacant (Debug.GAME1)
	T.eq (holder, sand.WAR_OVERLAY_HOLDER, "a reload's claim replaces its own")
	local help = Debug.Help ()
	T.eq (help:find ("GAME1: " .. sand.WAR_OVERLAY_LABEL, 1, true) ~= nil, true, "its label in the command's help")
	Debug.Release (Debug.GAME1, sand.WAR_OVERLAY_HOLDER)
end)

-- The server claims it as the gamemode loads (sh_war_overlay.lua); a client as the overlay's view
-- loads (cl_war_overlay.lua).
T.test ("the gamemode's server and the overlay's view each claim it", function ()
	for _, path in ipairs ({ SHARED, VIEW }) do
		local code = ReadFile (path):gsub ("%-%-[^\n]*", "")
		T.eq (code:find ("Debug.Claim%s*%(Debug.GAME1,%s*WS.WAR_OVERLAY_HOLDER") ~= nil, true, path .. " claims GAME1")
	end
end)

T.finish ()
