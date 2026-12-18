-- A base_nextbot2's relations are its vision's, in Rust (engine.SetupVision's SetRelation,
-- SetFactionRelation, Join, Leave, Factions, Disposition): the ENT's relations methods
-- (vision/sv_vision.lua, INextBot's as DrGBase named them) ask the vision, so its looks read
-- them with no call into Lua; and a soldier (base_nextsoldier's sv_intention.lua) joins its
-- class's factions and hates each one's enemy as its intention is made.
local T = dofile ("tests/harness.lua")

local D_HT, D_FR, D_LI, D_NU = 1, 2, 3, 4

-- The engine's vision is a userdata: under plain LuaJIT, a newproxy whose fields are a fake's.
local function Handle (fake)
	local handle = newproxy (true)
	local meta = getmetatable (handle)
	meta.__index, meta.__newindex = fake, fake
	return handle
end

-- A vision keeping every call made of it; Disposition answers what it was set to say.
local function Vision ()
	local vision = { calls = {}, answer = { D_NU, 0 } }
	for _, name in ipairs ({ "SetRelation", "SetFactionRelation", "Join", "Leave" }) do
		vision [name] = function (self, ...) self.calls [#self.calls + 1] = { name, ... } end
	end
	function vision:Factions () return { "combine" } end
	function vision:Disposition (other) return self.answer [1], self.answer [2] end
	return Handle (vision)
end

-- The file loaded over its own ENT, with a host whose soldiers hate their faction's enemy.
local Parts
local function Load ()
	local ENT = {}
	local convar = { GetBool = function () return true end }
	local env = setmetatable (
		{
			ENT = ENT, D_HT = D_HT, D_FR = D_FR, D_LI = D_LI, D_NU = D_NU, FCVAR_ARCHIVE = 128,
			CreateConVar = function () return convar end,
			cvars = { AddChangeCallback = function () end }
		},
		{ __index = _G })
	local Host = nextsoldier.host
	local soldier = Host.Soldier
	Host.Soldier = function ()
		return { FactionEnemy = function (_, faction) return faction == "combine" and "rebels" or nil end }
	end
	local ok, Intention = pcall (function ()
		local entities = "addons/nextsoldier/lua/entities/"
		Parts = setfenv (assert (loadfile (entities .. "base_nextbot2/vision/sv_vision.lua")), env) ()
		return setfenv (assert (loadfile (entities .. "base_nextsoldier/sv_intention.lua")), env) ()
	end)
	local function Restore () Host.Soldier = soldier end
	if not ok then
		Restore ()
		error (Intention, 0)
	end
	return ENT, Intention, Restore
end

local function Bot (ENT, factions)
	local bot = setmetatable (
		{
			vision = Vision (),
			NextBotDefaults = { DefaultRelationship = D_NU, Factions = factions or { "combine" } }
		}, { __index = ENT })
	return bot
end

T.test ("made, it joins its class's factions on its vision and hates each one's enemy", function ()
	local ENT, Intention, Restore = Load ()
	local bot = Bot (ENT)
	bot.state = { intention = Intention.New (bot) }
	Restore ()
	T.eq (bot.state.intention.relations, nil, "no relations of Lua's own")
	local calls = bot.vision.calls
	T.eq (calls [1] [1], "Join",               "joins")
	T.eq (calls [1] [2], "combine",            "its faction")
	T.eq (calls [2] [1], "SetFactionRelation", "then hates")
	T.eq (calls [2] [2], "rebels",             "its faction's enemy")
	T.eq (calls [2] [3], D_HT,                 "hated")
end)

T.test ("its relations methods ask its vision", function ()
	local ENT, Intention, Restore = Load ()
	local bot = Bot (ENT, {})
	bot.state = { intention = Intention.New (bot) }
	Restore ()
	local other = {}
	bot:AddEntityRelationship (other, D_LI, 3)
	bot:SetFactionRelationship ("monsters", D_FR, 5)
	bot:JoinFaction ("tf2")
	bot:LeaveFaction ("tf2")
	local calls = bot.vision.calls
	T.eq (calls [1] [1] .. " " .. tostring (calls [1] [3]) .. " " .. calls [1] [4], "SetRelation 3 3", "an entity's")
	T.eq (calls [1] [2], other, "toward it")
	T.eq (calls [2] [1] .. " " .. calls [2] [2] .. " " .. calls [2] [3] .. " " .. calls [2] [4], "SetFactionRelation monsters 2 5", "a faction's")
	T.eq (calls [3] [1] .. " " .. calls [3] [2], "Join tf2", "joined")
	T.eq (calls [4] [1] .. " " .. calls [4] [2], "Leave tf2", "left")
	bot.vision.answer = { D_HT, 7 }
	local disposition, priority = bot:GetDisposition (other)
	T.eq (disposition,            D_HT,      "its vision's disposition")
	T.eq (priority,               7,         "and priority")
	T.eq (bot:GetFactions () [1], "combine", "its vision's factions")
end)

T.test ("its vision is made hostile by its own relations: neutral by default, liking who shares a faction", function ()
	local ENT, _, Restore = Load ()
	local made
	local engine, host = nextbot2.engine, nextbot2.host.current
	nextbot2.engine = { SetupVision = function (_, given) made = given return Vision () end }
	nextbot2.host.current = { Marksmanship = function () return { track = { alpha = 1 } } end }
	local bot = Bot (ENT)
	bot.Vision = { fieldOfView = 120 }
	local ok, err = pcall (Parts.Setup, bot)
	nextbot2.engine, nextbot2.host.current = engine, host
	Restore ()
	T.eq (ok and "made" or err,    "made",      "made")
	T.eq (made.hostility,          "relations", "its relations decide")
	T.eq (made.defaultDisposition, D_NU,        "its profile's default")
	T.eq (made.allyDisposition,    D_LI,        "who shares a faction, liked")
	T.eq (made.fieldOfView,        120,         "its class's sight")
end)

T.finish ()
