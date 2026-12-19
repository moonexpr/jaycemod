-- The AI war controller (battle_brawlers's server realm, with the half of the soldier port it
-- shares with every body, the soldier trait) and its soldier entities
-- (npc_nextsoldier, every file of its folder) agree on the fields the controller sets on a
-- soldier to steer it: each one the controller writes (self.ent.X = ...)
-- the soldier reads (self.X). A field written under one name and read under
-- another leaves the soldier ignoring it (a gait it never hears walks).
local T = dofile ("tests/harness.lua")

local ROOT = T.ROOT

local function ReadFile (path)
	local f = assert (io.open (path, "r"))
	local text = f:read ("*a")
	f:close ()
	return text
end

local controller = T.RealmSource ("battle_brawlers", "sv")
local trait = ReadFile (ROOT .. "includes/trait_soldier.lua")
local function ReadFolder (folder)
	local parts, list = {}, assert (io.popen ("find " .. folder .. " -name '*.lua' | sort"))
	for path in list:lines () do parts [#parts + 1] = ReadFile (path) end
	list:close ()
	return table.concat (parts, "\n")
end

local soldier = ReadFolder (ROOT .. "../entities/entities/npc_nextsoldier")

T.test ("bot fighters include live NPCs and health-bearing GM13 entities", function ()
	T.eq (controller:find ("local function IsGM13Entity", 1, true) ~= nil,                            true)
	T.eq (controller:find ('string.sub (class, 1, 5) == "gm13_"', 1, true) ~= nil,                    true)
	T.eq (controller:find ('string.sub (class, 1, 4) == "sev_"', 1, true) ~= nil,                     true)
	T.eq (controller:find ("ent:Health () > 0", 1, true) ~= nil,                                      true)
	T.eq (controller:find ("ent:IsNPC () or ent:IsNextBot () or IsGM13Entity (ent)", 1, true) ~= nil, true)
end)

T.test ("the soldier reads every steering field the controller sets on it", function ()
	local count = 0
	for field in (controller .. "\n" .. trait):gmatch ("self%.ent%.([%w_]+)%s*=[^=]") do
		count = count + 1
		T.eq (soldier:find ("self%." .. field .. "[^%w_]") ~= nil, true, field .. " is read by the soldier")
	end
	T.eq (count > 0, true, "the controller sets some")
end)

T.finish ()
