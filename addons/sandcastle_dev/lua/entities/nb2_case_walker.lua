-- nb2_case_walker: the bot an info_test_case drives on a plain NextBot2 (no NextSoldier): a
-- base_nextbot2 class that walks the points it is given, in order, by its locomotion alone
-- (FollowPath); never moved by hand, so what stops it is what the case is to find. The dev
-- workbench's test kit.
AddCSLuaFile ()
DEFINE_BASECLASS ("base_nextbot2")

ENT.Base = "base_nextbot2"
ENT.Type = "nextbot"
ENT.PrintName = "Case walker"
ENT.Spawnable = false
ENT.NextBotDefaults = { RagdollOnDeath = false }
ENT.BodyDefaults = { Model = "models/kleiner.mdl" }
-- round a small top its path would climb past its jump (dev_nb2_lake's case_pillar); and it
-- climbs, so stuck against what its mesh does not know it looks ahead for a way over
-- (case_crouchjump's obstacle)
ENT.LocomotionDefaults = { PassBeside = true, ClimbLedges = true }

if CLIENT then return end

ENT.Queries = nextbot2.behavior.YES_NO_QUERIES

-- how near a point counts as reached
local REACH = 32

local Walk = nextbot2.behavior.action.Extend ("CaseWalk")

function Walk:Update (me)
	me:UpdateWalk ()
	return self:Continue ()
end

function ENT:Initialize ()
	BaseClass.Initialize (self)
	self.walk = { points = {}, next = 1 }
end

function ENT:InitialAction () return Walk:New () end

-- The case's Drive: the points it walks to, in order.
function ENT:WalkPoints (points)
	self.walk = { points = points, next = 1 }
end

function ENT:UpdateWalk ()
	local walk = self.walk
	local point = walk and walk.points [walk.next]
	if not point or not self:IsAlive () then return end
	if self:FollowPath (point, REACH) == "reached" then walk.next = walk.next + 1 end
end
