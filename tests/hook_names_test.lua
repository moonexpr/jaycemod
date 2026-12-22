-- Every hook the addons listen on is one something fires: GMod's own (and
-- the libraries' and game events' below), or one the addons run, by name,
-- through a local constant, or as a round's Hook effect (games.gameplay.rounds,
-- run by the rounds controller). A listener on a name nothing fires never
-- runs and raises no error: sv_hits on "PreEntityTakeDamage", which GMod
-- has not, took every hit sound, damage number and kill credit with it.
local T = dofile("tests/harness.lua")

-- The hooks GMod (and ULib, and gameevent.Listen's events) fire that the
-- addons listen on; a new one is added here once checked on the GMod wiki.
local FIRED_ELSEWHERE = {}
for _, name in ipairs({
	"AcceptInput", "CalcView", "CalcViewModelView", "CreateClientsideRagdoll", "CreateEntityRagdoll", "EntityFireBullets",
	"EntityKeyValue", "EntityNetworkedVarChanged", "EntityRemoved", "EntityTakeDamage", "GetFallDamage",
	"HUDDrawTargetID", "HUDPaint", "Initialize", "InitPostEntity", "KeyPress", "OnLuaError", "OnContextMenuOpen", "OnEntityCreated", "OnScreenSizeChanged",
	"PlayerBindPress", "PlayerCanPickupWeapon", "PlayerDeath", "PlayerDeathSound", "PlayerDeathThink", "PlayerDisconnected",
	"PlayerEndVoice", "PlayerFootstep", "PlayerHurt", "PlayerInitialSpawn", "PlayerLoadout",
	"PlayerRequestTeam", "PlayerSpawn", "PlayerStartVoice", "PlayerUse", "PopulateMenuBar", "PopulateToolMenu",
	"PostCleanupMap", "PostEntityFireBullets", "PostDrawTranslucentRenderables", "PostEntityTakeDamage", "PostPlayerDeath",
	"PostPlayerDraw", "PostRender", "PreCleanupMap", "PrePlayerDraw", "PreDrawHalos", "PreDrawHUD", "PreDrawViewModel", "PreRender",
	"RenderScreenspaceEffects", "SetupMove", "SetupPlayerVisibility", "ShouldCollide", "ShowSpare2",
	"ShowTeam", "ShutDown", "SpawnmenuIconMenuOpen", "StartCommand", "Think", "Tick", "TranslateActivity",
	-- and Sandbox's (Sandcastle's tree is Sandbox's own)
	"GameContentChanged", "InputMouseApply", "LoadGModSave", "OnGamemodeLoaded", "OnTextEntryLoseFocus",
	"PlayerCanJoinTeam", "PlayerSay", "PlayerSelectSpawn", "PlayerShouldTakeDamage", "PlayerSilentDeath",
	"PlayerSpawnedSENT", "PreRegisterSWEP", "SetupSkyboxFog", "SetupWorldFog", "ShouldDrawLocalPlayer", "WeaponEquip",
	"OnLuaError", -- GM:OnLuaError, the server's own Lua errors (the NextSoldier smoke run watches them)
	"UCLAuthed", -- ULib
	"TTTBeginRound", -- Trouble in Terrorist Town's own, which NextBot2's example bot for it hears
	"ULXLuaDevDescribe", -- luadev_overlay runs it through its HOOK constant
	"player_disconnect", -- a game event (gameevent.Listen)
}) do
	FIRED_ELSEWHERE[name] = true
end

local function Lines(command)
	local pipe = assert(io.popen(command))
	local lines = {}
	for line in pipe:lines() do lines[#lines + 1] = line end
	pipe:close()
	return lines
end

local function Read(path)
	local f = assert(io.open(path, "rb"))
	local text = f:read("*a")
	f:close()
	return text
end

-- name -> the first file listening on it, and the names run by name.
local listened, run = {}, {}
for _, path in ipairs(Lines("find addons -name '*.lua' -not -path '*/vendor/*'")) do
	local text = Read(path)
	for name in text:gmatch('hook%.Add%s*%(%s*"([^"]+)"') do listened[name] = listened[name] or path end
	for name in text:gmatch('hook%.Run%s*%(%s*"([^"]+)"') do run[name] = true end
	for name in text:gmatch('hook%.Call%s*%(%s*"([^"]+)"') do run[name] = true end
	-- a client told to run one (SendLua), and Sandbox's spawn menu running its Populate hooks
	for name in text:gmatch("hook%.Run%s*%(%s*'([^']+)'") do run[name] = true end
	for name in text:gmatch('CallPopulateHook%s*%(%s*"([^"]+)"') do run[name] = true end
	-- a round's Hook effect, which the rounds controller runs
	for name in text:gmatch('%f[%w_]Hook%s*%(%s*"([^"]+)"') do run[name] = true end
	-- one run through a local constant
	local constants = {}
	for constant, name in text:gmatch('local%s+([%a_][%w_]*)%s*=%s*"([^"]+)"') do constants[constant] = name end
	for constant in text:gmatch('hook%.[RC][ua][nl]l?%s*%(%s*([%a_][%w_]*)%s*[,)]') do
		if constants[constant] then run[constants[constant]] = true end
	end
end

local function Fired(name)
	return FIRED_ELSEWHERE[name] or run[name] or false
end

T.test("every hook listened on is one something fires", function()
	local names = {}
	for name in pairs(listened) do names[#names + 1] = name end
	table.sort(names)
	T.eq(#names > 0, true, "the scan found listeners")
	for _, name in ipairs(names) do
		T.eq(Fired(name), true, name .. " (" .. listened[name] .. ")")
	end
end)

T.test("a name GMod has not is caught", function()
	T.eq(Fired("PreEntityTakeDamage"), false, "PreEntityTakeDamage")
end)

T.finish()
