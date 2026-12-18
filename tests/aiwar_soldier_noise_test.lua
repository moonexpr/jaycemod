-- A soldier's body noises (npc_nextsoldier's NoticeNoise) are told every bot in
-- earshot: from one source at most once a NOTICE_INTERVAL, unless louder than the last
-- let through, so a crowd's steps are not an O(N^2) fan-out each tick (PERFORMANCE
-- §2.2 #4 in nextsoldier).
local T = dofile ("tests/harness.lua")

local now = 0

local function SoldierClass (bots)
	local env = setmetatable (
		{
			SERVER = true,
			CLIENT = false,
			CurTime = function () return now end,
			IsValid = function (value) return value ~= nil end,
			FindMetaTable = function () return {} end,
			-- its port's convar, ws_aiwar_sitting_enabled
			CreateConVar = function () return {} end,
			scripted_ents = { GetStored = function () end },
			Vector = function (x, y, z) return { x = x, y = y, z = z } end,
			-- the live bots, walked as nextbot2.npc.Iterator walks nextbot2.npc
			nextbot2 = setmetatable (
				{
					npc =
					{
						Iterator = function ()
							local list = {}
							for bot in pairs (bots) do list [#list + 1] = bot end
							return ipairs (list)
						end
					}
				}, { __index = nextbot2 }),
			WS =
			{
				require = function (name) return T.require (name) end,
				PlayerModels = { For = function () return { "models/player/soldier.mdl" } end }
			},
			util = setmetatable ({ PrecacheModel = function () end }, { __index = util })
		}, { __index = _G })
	return (T.LoadEntity ("addons/sandcastle/gamemodes/wetsands/entities/entities/npc_nextsoldier/init.lua", env))
end

local function Listener ()
	local bot = { heard = 0 }
	function bot:IsAIDisabled () return false end
	function bot:IsDeaf () return false end
	function bot:GetHearingCoefficient () return 1 end
	function bot:DistanceTo () return 10 end
	function bot:VisibleVec () return true end
	-- the base's helper (base_nextbot2's sh_helpers), not DrGBase's Timer, which it dropped
	function bot:_Timer () self.heard = self.heard + 1 end
	return bot
end

T.test ("one source's noises reach the others at most once an interval, unless louder", function ()
	local listener = Listener ()
	local ENT = SoldierClass ({ [listener] = true })
	local soldier = setmetatable ({}, { __index = ENT })
	function soldier:GetPos () return { x = 0, y = 0, z = 0 } end
	now = 10
	soldier:NoticeNoise (75, 1)
	T.eq (listener.heard, 1, "its first step heard")
	now = 10.1
	soldier:NoticeNoise (75, 1)
	T.eq (listener.heard, 1, "the next, within the interval, not told")
	soldier:NoticeNoise (90, 1)
	T.eq (listener.heard, 2, "a louder noise is")
	now = 11
	soldier:NoticeNoise (75, 1)
	T.eq (listener.heard, 3, "and a step once the interval is out")
end)

T.test ("a bot on base_nextbot2 alone (a path follower: no soldier's AI to switch off) hears it too", function ()
	local listener = Listener ()
	listener.IsAIDisabled = nil
	local ENT = SoldierClass ({ [listener] = true })
	local soldier = setmetatable ({}, { __index = ENT })
	function soldier:GetPos () return { x = 0, y = 0, z = 0 } end
	now = 20
	soldier:NoticeNoise (75, 1)
	T.eq (listener.heard, 1, "heard")
end)

T.finish ()
