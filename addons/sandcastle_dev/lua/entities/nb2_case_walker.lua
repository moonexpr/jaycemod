-- nb2_case_walker: the bot an info_test_case drives on a plain NextBot2 (no NextSoldier): a
-- base_nextbot2 class that walks the points it is given, in order, by its locomotion alone
-- (a step of its locomotion's Follow per update); never moved by hand, so what stops it is what
-- the case is to find. The dev workbench's test kit.
AddCSLuaFile ()
DEFINE_BASECLASS ("base_nextbot2")

ENT.Base = "base_nextbot2"
ENT.Type = "nextbot"
ENT.PrintName = "Case walker"
ENT.Spawnable = false
ENT.NextBotDefaults = { RagdollOnDeath = false }
ENT.BodyDefaults = { Model = "models/kleiner.mdl" }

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

function ENT:GetInitialAction () return Walk:New () end

-- The case's Drive: the points it walks to, in order.
function ENT:WalkPoints (points)
	self.walk = { points = points, next = 1 }
end

function ENT:UpdateWalk ()
	local walk = self.walk
	local point = walk and walk.points [walk.next]
	if not point or not self:IsAlive () then return end
	if self.state.loco:Follow (point, REACH, CurTime ()) == "reached" then walk.next = walk.next + 1 end
end
