-- trait_teamplay: TF2's team behaviour, mixed into any entity class of either gamemode with
-- include ("sandcastle/gamemode/includes/trait_teamplay.lua").Apply (ENT[, default]), on the entity's own team (Entity:Team, Sandcastle's entity
-- extension, which also takes the TeamNum keyvalue and the SetTeam input). An entity of team 0
-- is anyone's. The team of something that has none of its own is its owner's.
local T = dofile ("tests/harness.lua")

local UNASSIGNED, RED, BLU = 0, 2, 3
TF_TEAM_UNASSIGNED = UNASSIGNED

-- The trait as an entity includes it: a table returned, on no global.
local function Fresh ()
	return dofile ("addons/sandcastle/gamemodes/sandcastle/gamemode/includes/trait_teamplay.lua")
end

-- An entity of a class given the trait: a team of its own, as the entity extension keeps it.
local function Instance (ENT, fields)
	local ent = fields or {}
	ent.kv = ent.kv or {}
	function ent:Team () return self.team or UNASSIGNED end
	function ent:SetTeam (team) self.team = team end
	return setmetatable (ent, { __index = ENT })
end

-- GMod's NULL entity: what GetOwner gives for no owner.
local NULL_ENTITY = { IsValid = function () return false end }

local function Thing (team, owner)
	return
	{
		Team = function () return team or UNASSIGNED end,
		GetOwner = function () return owner or NULL_ENTITY end,
		IsValid = function () return true end
	}
end

T.test ("an entity takes its map's team as it starts, else its class's default", function ()
	local Teamplay = Fresh ()
	local ZONE, CART = {}, {}
	Teamplay.Apply (ZONE)
	Teamplay.Apply (CART, RED)
	local placed = Instance (ZONE, { kv = { teamnum = BLU } })
	placed:InitTeam ()
	T.eq (placed:Team (), BLU, "the map's")
	local plain = Instance (CART)
	plain:InitTeam ()
	T.eq (plain:Team (), RED, "the class's default")
	local free = Instance (ZONE)
	free:InitTeam ()
	T.eq (free:Team (), UNASSIGNED, "anyone's")
end)

T.test ("an entity of team 0 admits any team, one of a team its own alone", function ()
	local Teamplay = Fresh ()
	local ZONE = {}
	Teamplay.Apply (ZONE)
	local anyones, reds = Instance (ZONE), Instance (ZONE, { team = RED })
	T.eq (anyones:AllowsTeam (BLU),  true,  "anyone's")
	T.eq (reds:AllowsTeam (RED),     true,  "its own")
	T.eq (reds:AllowsTeam (BLU),     false, "the other")
	T.eq (reds:Admits (Thing (RED)), true,  "a thing of its team")
	T.eq (reds:Admits (Thing (BLU)), false, "a thing of the other")
end)

T.test ("a thing's team is its own, else its owner's", function ()
	local Teamplay = Fresh ()
	T.eq (Teamplay.TeamOf (Thing (BLU, Thing (RED))),        BLU,        "its own")
	T.eq (Teamplay.TeamOf (Thing (UNASSIGNED, Thing (RED))), RED,        "its owner's")
	T.eq (Teamplay.TeamOf (Thing ()),                        UNASSIGNED, "no one's")
end)

T.test ("the trait is on no global table", function ()
	Fresh ()
	T.eq (rawget (_G, "teamplay"), nil, "no global")
end)

T.test ("an entity given the trait is marked a teamplay entity, not a fighter", function ()
	local Teamplay = Fresh ()
	local ZONE = {}
	Teamplay.Apply (ZONE)
	T.eq (ZONE.IsTeamplayEntity, true, "marked")
end)

-- Sandcastle's Entity:SetTeam, on the server: the networked TeamNum.
local function ServerEntity ()
	local META, ran = {}, {}
	local path = "addons/sandcastle/gamemodes/sandcastle/gamemode/includes/extensions/entity/team.lua"
	local env = setmetatable (
		{
			CLIENT = false,
			FindMetaTable = function () return META end,
			hook = { Add = function () end, Run = function (name, ...) ran [#ran + 1] = { name, ... } end }
		},
		{ __index = _G }
	)
	setfenv (assert (loadfile (path)), env) ()
	local ent = setmetatable ({ nw = {} }, { __index = META })
	function ent:GetNW2Int (key, default) return self.nw [key] or default end
	function ent:SetNW2Int (key, value) self.nw [key] = value end
	return ent, ran
end

T.test ("an entity hears its own team change, before the hook, and only a change", function ()
	local ent, ran = ServerEntity ()
	local heard = {}
	function ent:OnTeamChanged (old, new) heard [#heard + 1] = { old, new, #ran } end
	ent:SetTeam (RED)
	ent:SetTeam (RED)
	T.eq (#heard,        1,          "once")
	T.eq (heard [1] [1], UNASSIGNED, "from")
	T.eq (heard [1] [2], RED,        "to")
	T.eq (heard [1] [3], 0,          "before OnEntityChangedTeam")
	T.eq (#ran,          1,          "the hook once")
end)

T.test ("Sandcastle's gamemode gives an entity the trait, so no entity names its file", function ()
	local text = io.open ("addons/sandcastle/gamemodes/sandcastle/gamemode/init.lua"):read ("*a")
	T.eq (text:find ("function GM:CreateTeamplayEntity (ENT, default)", 1, true) ~= nil, true, "GM:CreateTeamplayEntity")
	local named = {}
	for _, root in ipairs ({ "addons/sandcastle/gamemodes/sandcastle/entities", "addons/sandcastle/gamemodes/wetsands/entities" }) do
		local list = io.popen ("grep -rl 'trait_teamplay' " .. root .. " 2>/dev/null")
		for path in list:lines () do named [#named + 1] = path end
		list:close ()
	end
	T.eq (table.concat (named, ", "), "", "entities that include the trait's file themselves")
end)

T.finish ()
