-- An entity's team is its Team (): Sandcastle's entity extension keeps it, and an entity that
-- works its team out (a spell's caster's, a hazard model's, a soldier's war) answers Team () with
-- it. util.TFRadiusDamage, a hazard's touch and a spell's aim read Team () alone, so an entity
-- that kept its team only in GetTeamNumber would be no one's to them.
local T = dofile ("tests/harness.lua")

local ENTITIES = "addons/sandcastle/gamemodes/wetsands/entities/"

T.test ("an entity with a GetTeamNumber of its own answers Team () too", function ()
	local listing = assert (io.popen ("find " .. ENTITIES .. " -name '*.lua'"))
	local lacking = {}
	for path in listing:lines () do
		local f = assert (io.open (path))
		local text = f:read ("*a")
		f:close ()
		if text:find ("function ENT:GetTeamNumber%s*%(") and not text:find ("function ENT:Team%s*%(") then
			lacking [#lacking + 1] = path
		end
	end
	listing:close ()
	table.sort (lacking)
	T.eq (table.concat (lacking, ", "), "")
end)

T.finish ()
