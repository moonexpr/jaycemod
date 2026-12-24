-- nextbot2.body.acts: the names of the activities a body plays, by the scheme its model is
-- animated in: HL2MP's ACT_HL2MP_<MOVE>_<HOLD> on ValveBiped and TF2's ACT_MP_<MOVE>_<SLOT> on a
-- TF2 skeleton (docs/universes-plan.md §3.4). Names only, never an ACT_ global.
--
-- The HL2MP scheme is held to the rule base_nextbot2 built its names by before the module was
-- written (body/sv_body.lua's NamedHoldAct, body/sv_jump.lua's Candidates), written out here as
-- the oracle, over every move the three files asked for and every hold type GMod names; and the
-- two files, moved onto the module, are held to the same oracle.
local T = dofile ("tests/harness.lua")
local Acts = nextbot2.body.acts

-- A list as text, to compare with T.eq.
local function L (list) return table.concat (list, ", ") end

-- GMod's hold types, what a NextSoldier weapon names (nextsoldier.body.weapons' STATS), and two
-- no model has an act for: a custom weapon's own, and one in upper case.
local HOLDS =
{
	"pistol", "smg", "grenade", "ar2", "shotgun", "rpg", "physgun", "crossbow", "melee", "slam", "normal",
	"fist", "melee2", "passive", "knife", "duel", "camera", "magic", "revolver", "zapgun", "AR2"
}

-- The moves sv_body.lua's GetDefaultAnimation and sv_weapons.lua's fire asked GetHoldAct for,
-- each by the prefix it was asked with.
local PREFIXES =
{
	IDLE                 = "ACT_HL2MP_IDLE_",
	WALK                 = "ACT_HL2MP_WALK_",
	RUN                  = "ACT_HL2MP_RUN_",
	IDLE_CROUCH          = "ACT_HL2MP_IDLE_CROUCH_",
	WALK_CROUCH          = "ACT_HL2MP_WALK_CROUCH_",
	GESTURE_RANGE_ATTACK = "ACT_HL2MP_GESTURE_RANGE_ATTACK_",
	GESTURE_RELOAD       = "ACT_HL2MP_GESTURE_RELOAD_"
}

local PHASES = { "START", "FLOAT", "LAND" }

-- sv_body.lua's rule as it stood: the names NamedHoldAct looked up in the globals, in order.
local OLD_HOLD_ACT_NAMES = { smg = "SMG1", normal = false }
local function OldHoldNames (prefix, hold)
	local plain = prefix:sub (1, -2)
	local suffix = OLD_HOLD_ACT_NAMES [hold]
	if suffix == false then return { plain } end
	return { prefix .. (suffix or hold:upper ()), plain }
end

-- sv_jump.lua's rule as it stood.
local OLD_SLOTS =
{
	pistol = "SECONDARY", revolver = "SECONDARY", duel = "SECONDARY",
	melee = "MELEE", melee2 = "MELEE", knife = "MELEE", fist = "MELEE", grenade = "MELEE", slam = "MELEE"
}
local OLD_GMOD_HOLDS = { smg = "SMG1" }
local OLD_NPC_ACTS = { START = "ACT_JUMP", FLOAT = "ACT_GLIDE", LAND = "ACT_LAND" }
local function OldJumpCandidates (hold, phase)
	local slot = OLD_SLOTS [hold] or "PRIMARY"
	local names = { "ACT_MP_JUMP_" .. phase .. "_" .. slot }
	if slot ~= "PRIMARY" then names [#names + 1] = "ACT_MP_JUMP_" .. phase .. "_PRIMARY" end
	if phase ~= "LAND" then
		names [#names + 1] = "ACT_HL2MP_JUMP_" .. (OLD_GMOD_HOLDS [hold] or hold:upper ())
		names [#names + 1] = "ACT_HL2MP_JUMP_SLAM"
	end
	names [#names + 1] = OLD_NPC_ACTS [phase]
	return names
end

-- Whether a call is refused with the module's refusal, naming what it would not take.
local function Refused (named, fn, ...)
	local ok, why = pcall (fn, ...)
	if ok then return "not refused" end
	why = tostring (why)
	if not why:find (Acts.UNKNOWN, 1, true) then return "refused otherwise: " .. why end
	if not why:find (named, 1, true) then return "refused without naming " .. named .. ": " .. why end
	return true
end

T.test ("the schemes, the plain hold and the refusal are named", function ()
	T.eq (Acts.HL2MP, "hl2mp")
	T.eq (Acts.TF2,   "tf2")
	T.eq (Acts.PLAIN_HOLD, "normal", "the hold with no weapon")
	T.eq (type (Acts.UNKNOWN), "string")
	T.eq (
		L (Acts.Moves (Acts.HL2MP)),
		"GESTURE_RANGE_ATTACK, GESTURE_RELOAD, IDLE, IDLE_CROUCH, JUMP, RUN, WALK, WALK_CROUCH"
	)
	T.eq (L (Acts.Moves (Acts.TF2)), "JUMP_FLOAT, JUMP_LAND, JUMP_START, RUN, STAND")
	T.eq (L (Acts.Slots ()),         "MELEE, PRIMARY, SECONDARY")
end)

T.test ("HL2MP: a move's names for a hold are what sv_body.lua built, byte for byte", function ()
	local count = 0
	for move, prefix in pairs (PREFIXES) do
		for _, hold in ipairs (HOLDS) do
			local names = Acts.Names (Acts.HL2MP, move, hold)
			T.eq (L (names), L (OldHoldNames (prefix, hold)), move .. " holding " .. hold)
			count = count + 1
		end
	end
	T.eq (count, 7 * #HOLDS, "every move by every hold")
end)

T.test ("HL2MP: a held name and a plain name are the two parts of that rule", function ()
	T.eq (Acts.Name (Acts.HL2MP, "RUN", "ar2"), "ACT_HL2MP_RUN_AR2")
	T.eq (Acts.Name (Acts.HL2MP, "RUN", "smg"), "ACT_HL2MP_RUN_SMG1", "the one hold named otherwise")
	T.eq (Acts.Name (Acts.HL2MP, "GESTURE_RANGE_ATTACK", "pistol"), "ACT_HL2MP_GESTURE_RANGE_ATTACK_PISTOL")
	T.eq (Acts.Name (Acts.HL2MP, "GESTURE_RELOAD", "shotgun"),      "ACT_HL2MP_GESTURE_RELOAD_SHOTGUN")
	T.eq (Acts.Name (Acts.HL2MP, "IDLE_CROUCH", "zapgun"), "ACT_HL2MP_IDLE_CROUCH_ZAPGUN", "no model knows the hold")
	T.eq (Acts.PlainName (Acts.HL2MP, "RUN"),            "ACT_HL2MP_RUN")
	T.eq (Acts.PlainName (Acts.HL2MP, "WALK_CROUCH"),    "ACT_HL2MP_WALK_CROUCH")
	T.eq (Acts.PlainName (Acts.HL2MP, "GESTURE_RELOAD"), "ACT_HL2MP_GESTURE_RELOAD")
	T.eq (L (Acts.Names (Acts.HL2MP, "IDLE", "normal")), "ACT_HL2MP_IDLE", "the plain hold has only the plain name")
	T.eq (L (Acts.Names (Acts.HL2MP, "IDLE", "zapgun")), "ACT_HL2MP_IDLE_ZAPGUN, ACT_HL2MP_IDLE", "then plain")
end)

T.test ("HL2MP: a jump is named by its hold, and empty hands jump as a SLAM's holder", function ()
	for _, hold in ipairs (HOLDS) do
		local old = OldJumpCandidates (hold, "START")
		-- of sv_jump.lua's candidates, the two HL2MP names follow the TF2 ones
		local held, plain = old [#old - 2], old [#old - 1]
		T.eq (Acts.Name (Acts.HL2MP, "JUMP", hold), held, "a jump holding " .. hold)
		T.eq (plain, "ACT_HL2MP_JUMP_SLAM")
	end
	T.eq (Acts.PlainName (Acts.HL2MP, "JUMP"), "ACT_HL2MP_JUMP_SLAM", "no plain jump: a SLAM's")
	T.eq (Acts.Name (Acts.HL2MP, "JUMP", "smg"),      "ACT_HL2MP_JUMP_SMG1")
	T.eq (L (Acts.Names (Acts.HL2MP, "JUMP", "ar2")), "ACT_HL2MP_JUMP_AR2, ACT_HL2MP_JUMP_SLAM")
end)

T.test ("a prefix GetHoldAct is asked with is read as its scheme and move", function ()
	for move, prefix in pairs (PREFIXES) do
		local scheme, parsed = Acts.ParsePrefix (prefix)
		T.eq (scheme, Acts.HL2MP, prefix)
		T.eq (parsed, move,       prefix)
	end
	local scheme, move = Acts.ParsePrefix ("ACT_HL2MP_JUMP_")
	T.eq (scheme, Acts.HL2MP)
	T.eq (move,   "JUMP")
	scheme, move = Acts.ParsePrefix ("ACT_MP_RUN_")
	T.eq (scheme, Acts.TF2)
	T.eq (move,   "RUN")
end)

T.test ("TF2: a move is named by its weapon slot", function ()
	T.eq (Acts.Name (Acts.TF2, "RUN", "PRIMARY"),         "ACT_MP_RUN_PRIMARY")
	T.eq (Acts.Name (Acts.TF2, "RUN", "SECONDARY"),       "ACT_MP_RUN_SECONDARY")
	T.eq (Acts.Name (Acts.TF2, "RUN", "MELEE"),           "ACT_MP_RUN_MELEE")
	T.eq (Acts.Name (Acts.TF2, "STAND", "PRIMARY"),       "ACT_MP_STAND_PRIMARY")
	T.eq (Acts.Name (Acts.TF2, "STAND", "SECONDARY"),     "ACT_MP_STAND_SECONDARY")
	T.eq (Acts.Name (Acts.TF2, "STAND", "MELEE"),         "ACT_MP_STAND_MELEE")
	T.eq (Acts.Name (Acts.TF2, "JUMP_START", "MELEE"),    "ACT_MP_JUMP_START_MELEE")
	T.eq (Acts.Name (Acts.TF2, "JUMP_FLOAT", "PRIMARY"),  "ACT_MP_JUMP_FLOAT_PRIMARY")
	T.eq (Acts.Name (Acts.TF2, "JUMP_LAND", "SECONDARY"), "ACT_MP_JUMP_LAND_SECONDARY")
	T.eq (L (Acts.Names (Acts.TF2, "RUN", "MELEE")), "ACT_MP_RUN_MELEE, ACT_MP_RUN_PRIMARY", "then as with a primary")
	T.eq (L (Acts.Names (Acts.TF2, "RUN", "PRIMARY")), "ACT_MP_RUN_PRIMARY")
end)

T.test ("TF2: a hold type's slot is sv_jump.lua's, and one it does not know a primary's", function ()
	for _, hold in ipairs (HOLDS) do
		T.eq (Acts.SlotOf (hold), OLD_SLOTS [hold] or "PRIMARY", hold)
	end
end)

T.test ("TF2: a jump's names by hold and phase are what sv_jump.lua built, byte for byte", function ()
	for _, hold in ipairs (HOLDS) do
		for _, phase in ipairs (PHASES) do
			local old = OldJumpCandidates (hold, phase)
			local slot = OLD_SLOTS [hold] or "PRIMARY"
			local tf = { old [1] }
			if slot ~= "PRIMARY" then tf [2] = old [2] end
			T.eq (L (Acts.Names (Acts.TF2, "JUMP_" .. phase, Acts.SlotOf (hold))), L (tf), hold .. " " .. phase)
		end
	end
end)

T.test ("an unknown scheme, move, slot or prefix is refused by name", function ()
	T.eq (Refused ("css", Acts.Name, "css", "RUN", "ar2"),                  true, "a scheme")
	T.eq (Refused ("css", Acts.PlainName, "css", "RUN"),                    true, "a scheme, of a plain name")
	T.eq (Refused ("css", Acts.Names, "css", "RUN", "ar2"),                 true, "a scheme, of the names")
	T.eq (Refused ("css", Acts.Moves, "css"),                               true, "a scheme, of its moves")
	T.eq (Refused ("SWIM", Acts.Name, Acts.HL2MP, "SWIM", "ar2"),           true, "an HL2MP move")
	T.eq (Refused ("run", Acts.Name, Acts.HL2MP, "run", "ar2"),             true, "a move in lower case")
	T.eq (Refused ("SWIM", Acts.PlainName, Acts.HL2MP, "SWIM"),             true, "an HL2MP move, plain")
	T.eq (Refused ("IDLE", Acts.Name, Acts.TF2, "IDLE", "PRIMARY"),         true, "HL2MP's move asked of TF2")
	T.eq (Refused ("STAND", Acts.Name, Acts.HL2MP, "STAND", "ar2"),         true, "TF2's move asked of HL2MP")
	T.eq (Refused ("ITEM1", Acts.Name, Acts.TF2, "RUN", "ITEM1"),           true, "a slot")
	T.eq (Refused ("pistol", Acts.Name, Acts.TF2, "RUN", "pistol"),         true, "a hold type where a slot is asked")
	T.eq (Refused ("ITEM1", Acts.Names, Acts.TF2, "RUN", "ITEM1"),          true, "a slot, of the names")
	T.eq (Refused ("ACT_HL2MP_SWIM_", Acts.ParsePrefix, "ACT_HL2MP_SWIM_"), true, "a prefix of no move")
	T.eq (Refused ("ACT_HL2MP_RUN", Acts.ParsePrefix, "ACT_HL2MP_RUN"),     true, "a prefix without its last _")
	T.eq (Refused ("RUN", Acts.PlainName, Acts.TF2, "RUN"),                 true, "TF2 has no plain name here")
end)

T.test ("a hold that is no string is refused, an HL2MP hold no model knows is not", function ()
	T.eq (Refused ("nil", Acts.Name, Acts.HL2MP, "RUN", nil),  true)
	T.eq (Refused ("7", Acts.Name, Acts.HL2MP, "RUN", 7),      true)
	T.eq (Refused ("nil", Acts.Names, Acts.HL2MP, "RUN", nil), true)
	T.eq (Refused ("nil", Acts.SlotOf, nil),                   true)
	T.eq (Acts.Name (Acts.HL2MP, "RUN", "zapgun"),             "ACT_HL2MP_RUN_ZAPGUN")
end)

T.test ("the module holds names, never an activity", function ()
	local file = assert (io.open (T.File ("nextbot2/body/acts.lua")))
	local text = file:read ("*a"):gsub ("%-%-[^\n]*", "")
	file:close ()
	T.eq (text:find ("_G", 1, true),       nil, "no read of the globals")
	T.eq (text:find ("[^\"%w_]ACT_[%w_]"), nil, "no ACT_ name outside a string")
end)

-- base_nextbot2's body/sv_jump.lua, a file returning its table, run as GMod's include runs it.
local function JumpActs ()
	return dofile (T.File ("entities/base_nextbot2/body/sv_jump.lua"))
end

T.test ("sv_jump.lua's candidates are what they were, for every hold and phase", function ()
	local Jump = JumpActs ()
	T.eq (Jump.START, "START")
	T.eq (Jump.FLOAT, "FLOAT")
	T.eq (Jump.LAND,  "LAND")
	for _, hold in ipairs (HOLDS) do
		for _, phase in ipairs (PHASES) do
			T.eq (L (Jump.Candidates (hold, phase)), L (OldJumpCandidates (hold, phase)), hold .. " " .. phase)
		end
	end
	local function HasPistolJump (name) return name == "ACT_HL2MP_JUMP_PISTOL" end
	T.eq (Jump.Pick ("pistol", "START", HasPistolJump),                "ACT_HL2MP_JUMP_PISTOL")
	T.eq (Jump.Pick ("pistol", "START", function () return false end), nil)
end)

-- base_nextbot2's body/sv_body.lua run over fakes, its ENT filled: the globals it looks an act's
-- name up in are `acts`, name → activity.
local function BodyClass (acts)
	local FOLDER = "entities/base_nextbot2/body/"
	local function Itself (self) return self end
	local stub = setmetatable ({}, { __index = Itself, __call = Itself })
	local ENT, env = {}, nil
	env = setmetatable (
		{
			ENT = ENT,
			_G = acts,
			include = function (file)
				local chunk = assert (loadfile (T.File (FOLDER .. file)))
				setfenv (chunk, env)
				return chunk ()
			end
		},
		{
			__index = function (_, key)
				local value = _G [key]
				if value == nil then return stub end
				return value
			end
		}
	)
	env.include ("sv_body.lua")
	return ENT
end

T.test ("GetHoldAct answers a prefix as it did: the hold's act, else the plain hold's, else none", function ()
	-- a model's world: every plain act, and the held ones of three holds
	local acts, nextAct = {}, 100
	local function Define (name)
		nextAct = nextAct + 1
		acts [name] = nextAct
	end
	for _, prefix in pairs (PREFIXES) do
		if prefix ~= PREFIXES.GESTURE_RELOAD then Define (prefix:sub (1, -2)) end
		for _, held in ipairs ({ "AR2", "SMG1", "PISTOL" }) do Define (prefix .. held) end
	end
	local ENT = BodyClass (acts)
	local count = 0
	for _, prefix in pairs (PREFIXES) do
		for _, hold in ipairs (HOLDS) do
			local expected = nil
			for _, name in ipairs (OldHoldNames (prefix, hold)) do
				expected = expected or acts [name]
			end
			local bot = setmetatable ({ GetHoldType = function () return hold end }, { __index = ENT })
			T.eq (bot:GetHoldAct (prefix), expected, prefix .. " holding " .. hold)
			T.eq (bot:GetHoldAct (prefix), expected, prefix .. " holding " .. hold .. ", asked again")
			count = count + 1
		end
	end
	T.eq (count, 7 * #HOLDS)
	local bot = setmetatable ({ GetHoldType = function () return "smg" end }, { __index = ENT })
	T.eq (bot:GetHoldAct ("ACT_HL2MP_RUN_"), acts.ACT_HL2MP_RUN_SMG1, "an smg's is SMG1's")
	T.eq (bot:GetHoldAct ("ACT_HL2MP_GESTURE_RELOAD_"), acts.ACT_HL2MP_GESTURE_RELOAD_SMG1)
	bot = setmetatable ({ GetHoldType = function () return "rpg" end }, { __index = ENT })
	T.eq (bot:GetHoldAct ("ACT_HL2MP_GESTURE_RELOAD_"), nil, "neither the hold's nor a plain one: none")
end)

T.finish ()
