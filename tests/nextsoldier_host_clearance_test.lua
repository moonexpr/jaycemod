-- WetSands' host hands a NextBot2 the clearance its paths are priced by (sh_nextsoldier_host.lua's
-- PathClearance): for a class that climbs (ClimbLedges), one that crosses a link over what stands
-- no higher than it climbs (ClimbLedgesMaxHeight), so an obstacle the mesh was made without is
-- priced as a way through, and climbed as it is met (dev_nb2_lake's case_crouchjump).
local T = dofile ("tests/harness.lua")

local function LoadHost ()
	local asked, installed = {}, nil
	local env = setmetatable (
		{
			WS =
			{
				require = T.require,
				ClipMasks = function () return { brushes = 7, solid = 8 } end,
				NavHullClearance = function (entity, mask, climb)
					asked [#asked + 1] = { entity = entity, mask = mask, climb = climb }
					return "clearance"
				end
			},
			nextsoldier = { host = { Install = function (host) installed = host end } }
		},
		{ __index = _G }
	)
	setfenv (assert (loadfile (T.ROOT .. "sh_nextsoldier_host.lua")), env) ()
	return installed, asked
end

T.test ("a class that climbs is priced by a clearance that climbs as high as it does", function ()
	local host, asked = LoadHost ()
	local bot = { LocomotionDefaults = { ClimbLedges = true, ClimbLedgesMaxHeight = 64 } }
	T.eq (host:PathClearance (bot), "clearance")
	T.eq (asked [1].entity, bot, "its own hull")
	T.eq (asked [1].mask,   7,   "under the map's brush clips")
	T.eq (asked [1].climb,  64,  "over what stands no higher than it climbs")
end)

T.test ("a class that does not climb, or a body with no profile, is priced walking", function ()
	local host, asked = LoadHost ()
	host:PathClearance ({ LocomotionDefaults = { ClimbLedges = false, ClimbLedgesMaxHeight = 64 } })
	host:PathClearance ({})
	T.eq (asked [1].climb, nil, "it does not climb")
	T.eq (asked [2].climb, nil, "a bot player's body, with no locomotion profile")
end)

T.finish ()
