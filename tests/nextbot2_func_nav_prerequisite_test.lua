-- func_nav_prerequisite, NextBot2's: the TF2 brush GMod lacks, as one must_pass annotation over
-- the nav areas in its volume (addons/nextsoldier/docs/nav-annotations-plan.md): a bot's route
-- goes through it first. Its team, and Enable/Disable; TF2's Task, Entity and Value are not kept.
local T = dofile ("tests/harness.lua")

local TREE = T.ADDON_TREES.nextbot2 .. "entities/"

local function World ()
	local world = { now = 0, hooks = {} }
	world.NULL = { removed = true }
	local function Valid (ent) return ent ~= nil and ent ~= world.NULL and not ent.removed end
	local classes = {}
	world.env = setmetatable (
		{
			SERVER = true,
			NULL = world.NULL,
			IsValid = Valid,
			CurTime = function () return world.now end,
			tonumber = tonumber,
			Vector = function (x, y, z) return { x = x, y = y, z = z } end,
			navmesh =
			{
				Find = function () return {} end,
				FindInBox = function (mins, maxs)
					local areas = {}
					for x = mins.x, maxs.x - 1, 100 do
						local id = x
						areas [#areas + 1] = { GetID = function () return id end }
					end
					return areas
				end
			},
			ents =
			{
				Create = function (class)
					local ent = world.New (class)
					return ent
				end,
				FindByName = function () return {} end
			},
			hook = { Add = function (event, id, fn) world.hooks [event] = fn end },
			nextbot2 = nextbot2
		},
		{ __index = _G }
	)
	for _, class in ipairs ({ "info_annotator", "func_nav_prerequisite" }) do
		world.env.ENT = {}
		setfenv (assert (loadfile (TREE .. class .. ".lua")), world.env) ()
		classes [class] = world.env.ENT
	end
	function world.New (class, mins, maxs)
		local ent = setmetatable ({}, { __index = classes [class] })
		function ent:Spawn () self:Initialize () end
		function ent:Remove () self.removed = true end
		function ent:NextThink () end
		function ent:SetNotSolid () end
		function ent:SetSolid () end
		function ent:SetMoveType () end
		function ent:TriggerOutput () end
		function ent:StoreOutput () end
		function ent:WorldSpaceAABB () return mins, maxs end
		return ent
	end
	return world
end

local function Bot (team)
	return { GetClass = function () return "npc_x" end, Team = function () return team end, IsPlayer = function () return false end }
end

local function Brush (world, keyvalues)
	local brush = world.New ("func_nav_prerequisite", { x = 0, y = -50, z = 0 }, { x = 300, y = 50, z = 100 })
	for key, value in pairs (keyvalues or {}) do brush:KeyValue (key, value) end
	brush:Spawn ()
	return brush
end

T.test ("it routes every bot through its volume: one must_pass over the areas in it", function ()
	local world = World ()
	Brush (world)
	local must = world.env.nextbot2.world.Annotator ():BriefBot (Bot (2)).must
	T.eq (#must,           1,   "one waypoint")
	T.eq (#must [1].areas, 3,   "the areas in its box")
	T.eq (must [1].pos.x,  150, "at its centre")
	T.eq (must [1].radius, 150, "visited within its larger half-width")
end)

T.test ("a team's binds that team's bots alone", function ()
	local world = World ()
	Brush (world, { TeamNum = "3" })
	local annotator = world.env.nextbot2.world.Annotator ()
	T.eq (#annotator:BriefBot (Bot (3)).must, 1, "BLU")
	T.eq (#annotator:BriefBot (Bot (2)).must, 0, "not RED")
end)

T.test ("disabled, it routes no bot until enabled", function ()
	local world = World ()
	local brush = Brush (world, { StartDisabled = "1" })
	local annotator = world.env.nextbot2.world.Annotator ()
	T.eq (#annotator:BriefBot (Bot (2)).must, 0, "disabled")
	brush:AcceptInput ("Enable", nil, nil, "")
	T.eq (#annotator:BriefBot (Bot (2)).must, 1, "enabled")
	brush:AcceptInput ("Enable", nil, nil, "")
	T.eq (#annotator:BriefBot (Bot (2)).must, 1, "enabled once")
	brush:AcceptInput ("Disable", nil, nil, "")
	T.eq (#annotator:BriefBot (Bot (2)).must, 0, "disabled again")
end)

T.test ("removed, it routes no bot", function ()
	local world = World ()
	local brush = Brush (world)
	brush:OnRemove ()
	T.eq (#world.env.nextbot2.world.Annotator ():BriefBot (Bot (2)).must, 0, "gone with it")
end)

T.finish ()
