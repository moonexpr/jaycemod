-- The type witness's fixture run (tests/nextbot2_witness_test.lua): calls into the fixture's exports
-- annotated rightly, a method of the object one makes among them, which the witness passes.
local T = dofile ("tests/harness.lua")

dofile ("tests/fixtures/witness/lua/fixture/calls.lua")
if T.witness then T.witness:Watch (_G) end

T.test ("calls on their contracts", function ()
	T.eq (fixture.calls.Double (2), 4, "doubled")
	local counter = fixture.calls.NewCounter ()
	T.eq (counter:Add (),  1, "added one")
	T.eq (counter:Add (2), 3, "added two")
end)

T.finish ()
