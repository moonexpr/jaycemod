local T = dofile("tests/harness.lua")

local ROOT = T.ROOT
local WEAPON_HELPER = "player_class/simple_weapon_loadout.lua"
local CLASS_FILES = {
	{ path = "player_class/player_combatant.lua", name = "player_combatant", base = "player_sandbox", driver = true },
	{ path = "player_class/player_sandcastle.lua", name = "player_sandcastle", base = "player_default", driver = true },
	{ path = "player_class/player_spectator.lua", name = "player_spectator", base = "player_default" },
}

local file = assert(io.open(ROOT .. "shared.lua"))
local shared = file:read("*a")
file:close()
local gamemode = {}
local helper = assert(loadfile(ROOT .. WEAPON_HELPER))
-- GiveCStrike fills each weapon's reserve (player_combatant_loadout_test holds how): a weapon Give
-- hands back as nil is not valid, and keeps what it came with
setfenv(helper, setmetatable({ GM = gamemode, IsValid = function(value) return value ~= nil end }, { __index = _G }))()
local Weapons = gamemode.SimpleWeaponLoadout

-- Where shared.lua calls fn with path, in any layout: notcake's (lua_format.py) spaces the paren.
local function CallOf(fn, path)
	return shared:find(fn .. '%s*%(%s*"' .. path:gsub("%p", "%%%0") .. '"%s*%)')
end

-- The loadout driver's weapon families: Sandbox's HL2 set (weapon_balance tunes it), Simple
-- Weapons' HL2 Extended, and the cstrike_weapons addon's CS:S.
local HL2 = {
	"weapon_crowbar", "weapon_pistol", "weapon_smg1", "weapon_frag", "weapon_physcannon",
	"weapon_crossbow", "weapon_shotgun", "weapon_357", "weapon_rpg", "weapon_ar2",
}
local HL2_EXTENDED = {
	"simple_hl2e_alyxgun", "simple_hl2e_ar1", "simple_hl2e_ar3", "simple_hl2e_ar3_sniper",
	"simple_hl2e_arp", "simple_hl2e_autogun", "simple_hl2e_crossbow_he", "simple_hl2e_csniper",
	"simple_hl2e_oicw",
}
local CSTRIKE = {
	"weapon_knife", "weapon_glock", "weapon_usp", "weapon_p228", "weapon_deagle", "weapon_elite",
	"weapon_fiveseven", "weapon_m3", "weapon_xm1014", "weapon_mac10", "weapon_tmp", "weapon_mp5navy",
	"weapon_ump45", "weapon_p90", "weapon_galil", "weapon_famas", "weapon_ak47", "weapon_m4a1",
	"weapon_sg552", "weapon_aug", "weapon_scout", "weapon_awp", "weapon_g3sg1", "weapon_sg550",
	"weapon_m249", "weapon_hegrenade", "weapon_flashbang", "weapon_smokegrenade",
}

-- values as a set, and the sets' union
local function SetOf(...)
	local set = {}
	for _, values in ipairs({ ... }) do
		for _, value in ipairs(values) do set[value] = true end
	end
	return set
end

-- T.eq over two sets: each member of one that the other lacks, named
local function SameSet(actual, expected, what)
	for value in pairs(expected) do T.eq(actual[value], true, what .. " has " .. value) end
	for value in pairs(actual) do T.eq(expected[value], true, what .. " has no " .. value) end
end

T.test("shared loader includes and sends every selected player class", function()
	local ws_core = assert(CallOf("Include", "sh_core.lua"))
	local helper_included = assert(CallOf("Include", WEAPON_HELPER))
	T.eq(CallOf("AddCSLuaFile", WEAPON_HELPER) ~= nil, true, "the loadout driver is sent to clients")
	T.eq(ws_core < helper_included, true, "WS exists before player classes load")
	for _, class in ipairs(CLASS_FILES) do
		local included = CallOf("Include", class.path)
		T.eq(included ~= nil, true, class.name .. " is included in both realms")
		T.eq(helper_included < (included or 0), true, class.name .. " loads after the loadout driver")
		T.eq(CallOf("AddCSLuaFile", class.path) ~= nil, true, class.name .. " is sent to clients")
	end
end)

T.test("selected player classes register under distinct names and bases", function()
	for _, class in ipairs(CLASS_FILES) do
		-- each class the file registers, by name: player_spectator.lua registers its team's too
		local registrations = {}
		local env = setmetatable({
			WS = { TEAM_UNASSIGNED = 0, TEAM_SPECTATOR = 1, TEAM_RED = 2, TEAM_BLUE = 3 },
			DEFINE_BASECLASS = function() end,
			GM = gamemode,
			TauntCamera = function() return {} end,
			-- player_spectator holds a fixed view's aim from a StartCommand hook
			hook = { Add = function() end },
			player_manager = {
				RegisterClass = function(name, definition, base)
					registrations[name] = { name = name, definition = definition, base = base }
				end,
			},
		}, { __index = _G })
		setfenv(assert(loadfile(ROOT .. class.path)), env)()
		local registered = registrations[class.name] or {}
		T.eq(registered.name, class.name, class.path .. " registers its class")
		T.eq(registered.base, class.base, class.path .. " base class")
		T.eq(type(registered.definition), "table", class.path .. " class definition")
	end
end)

-- A parent nothing registers is an empty table: the class has no SetupDataTables,
-- and player_manager fails on it each time a player is given the class.
T.test("every player class's parent is a registered class", function()
	local registered = { player_default = "player_default", player_sandbox = "player_default" }
	for _, class in ipairs(CLASS_FILES) do
		local env = setmetatable({
			WS = { TEAM_UNASSIGNED = 0, TEAM_SPECTATOR = 1, TEAM_RED = 2, TEAM_BLUE = 3 },
			DEFINE_BASECLASS = function() end,
			GM = gamemode,
			TauntCamera = function() return {} end,
			hook = { Add = function() end },
			player_manager = {
				RegisterClass = function(name, _, base) registered[name] = base end,
			},
		}, { __index = _G })
		setfenv(assert(loadfile(ROOT .. class.path)), env)()
	end
	for name, base in pairs(registered) do
		if name ~= "player_default" then
			T.eq(registered[base] ~= nil, true, name .. "'s parent " .. tostring(base) .. " is registered")
		end
	end
end)

T.test("the loadout driver gives Sandbox's HL2 set, Simple Weapons' HL2 Extended, and cstrike_weapons' CS:S", function()
	local given = {}
	local ply = {
		Give = function(_, class) given[#given + 1] = class end,
		GiveAmmo = function() end,
	}
	local function Run(give)
		given = {}
		give(ply)
		return given
	end

	T.eq(#Run(Weapons.GiveHL2), #HL2, "HL2's set, each once")
	SameSet(SetOf(given), SetOf(HL2), "the HL2 loadout")
	T.eq(#Run(Weapons.GiveHL2AndExtended), #HL2 + #HL2_EXTENDED, "HL2's and HL2 Extended's, each once")
	SameSet(SetOf(given), SetOf(HL2, HL2_EXTENDED), "the HL2 and Extended loadout")
	T.eq(#Run(Weapons.GiveCStrike), #CSTRIKE, "CS:S's, each once")
	SameSet(SetOf(given), SetOf(CSTRIKE), "the CS:S loadout")
end)

-- Each class's whole loadout, weapons and tools: the combatant (the class a player plays outside
-- team play, and the TF2 roles' parent) fights with HL2's and HL2 Extended's weapons and builds
-- with the tool and camera, but holds no physgun; Sandcastle is Sandbox's HL2 set and tools.
T.test("the combatant and Sandcastle give their loadouts, the physgun Sandcastle's alone", function()
	local function NewPlayer()
		local calls = { weapons = {} }
		local ply = {
			StripWeapons = function() calls.stripped = true end,
			RemoveAllAmmo = function() calls.removedAmmo = true end,
			Give = function(_, class) calls.weapons[#calls.weapons + 1] = class end,
			GiveAmmo = function() end,
			SwitchToDefaultWeapon = function() calls.switched = true end,
		}
		return ply, calls
	end

	local LOADOUTS = {
		["player_class/player_combatant.lua"] = SetOf(HL2, HL2_EXTENDED, { "gmod_tool", "gmod_camera" }),
		["player_class/player_sandcastle.lua"] = SetOf(HL2, { "weapon_physgun", "gmod_tool", "gmod_camera" }),
	}
	for path, loadout in pairs(LOADOUTS) do
		local definition
		local env = setmetatable({
			DEFINE_BASECLASS = function() end,
			GM = gamemode,
			TauntCamera = function() return {} end,
			player_manager = {
				RegisterClass = function(_, registered) definition = registered end,
			},
		}, { __index = _G })
		setfenv(assert(loadfile(ROOT .. path)), env)()
		local player, captured = NewPlayer()
		definition.Loadout({ Player = player })
		T.eq(captured.removedAmmo, true, path .. " clears old ammo")
		T.eq(captured.switched, true, path .. " selects a default weapon")
		SameSet(SetOf(captured.weapons), loadout, path)
	end
end)

T.test("player_sandcastle is player_sandbox's sibling, without its move code", function()
	local base = { spawned = 0, modelled = 0 }
	function base.Spawn() base.spawned = base.spawned + 1 end
	function base.SetModel() base.modelled = base.modelled + 1 end
	local camera = {}
	for _, method in ipairs({ "ShouldDrawLocalPlayer", "CreateMove", "CalcView" }) do
		camera[method] = function() return true end
	end
	local definition
	local env = setmetatable({
		DEFINE_BASECLASS = function() end,
		BaseClass = base,
		GM = gamemode,
		TauntCamera = function() return camera end,
		string = setmetatable({
			Explode = function(_, text)
				local parts = {}
				for part in text:gmatch("%S+") do parts[#parts + 1] = part end
				return parts
			end,
		}, { __index = string }),
		Vector = function(text)
			local length = text == "0 0 0" and 0 or 1
			return { text = text, x = text, Length = function() return length end }
		end,
		player_manager = {
			RegisterClass = function(_, registered) definition = registered end,
		},
	}, { __index = _G })
	-- DEFINE_BASECLASS makes a local in the game; here the same name reads from env
	setfenv(assert(loadfile(ROOT .. "player_class/player_sandcastle.lua")), env)()

	for _, method in ipairs({ "StartMove", "Move", "FinishMove" }) do
		T.eq(definition[method], nil, method .. " is left to player_default")
	end
	for _, speed in ipairs({ "SlowWalkSpeed", "WalkSpeed", "RunSpeed", "DuckSpeed", "UnDuckSpeed" }) do
		T.eq(type(definition[speed]), "number", speed .. " is the class's own")
	end

	local info = { cl_playercolor = "1 0 0", cl_weaponcolor = "0 0 0", cl_playerbodygroups = "2 x" }
	local ply = { groups = {} }
	function ply:GetInfo(name) return info[name] end
	function ply:GetInfoNum() return 3 end
	function ply:SetSkin(skin) self.skin = skin end
	function ply:GetNumBodyGroups() return 3 end
	function ply:SetBodygroup(index, value) self.groups[index] = value end
	function ply:SetPlayerColor(color) self.playerColor = color end
	function ply:SetWeaponColor(color) self.weaponColor = color end
	function ply:IsPlayingTaunt() return false end
	local class = { Player = ply, TauntCam = definition.TauntCam }

	definition.Spawn(class)
	T.eq(base.spawned, 1, "Spawn runs player_default's")
	T.eq(ply.playerColor.text, "1 0 0", "the player's colour is their setting")
	T.eq(ply.weaponColor.x, 0.001, "a black weapon colour is lifted off zero")

	definition.SetModel(class)
	T.eq(base.modelled, 1, "SetModel runs player_default's")
	T.eq(ply.skin, 3, "the skin is the player's setting")
	T.eq(ply.groups[0], 2, "a bodygroup is the player's setting")
	T.eq(ply.groups[1], 0, "an unreadable bodygroup is the first")
	T.eq(ply.groups[2], 0, "a missing bodygroup is the first")

	T.eq(definition.ShouldDrawLocal(class), true, "the taunt camera draws the player")
	T.eq(definition.CreateMove(class, {}), true, "the taunt camera takes the command")
	T.eq(definition.CalcView(class, {}), true, "the taunt camera takes the view")
end)

T.finish()
