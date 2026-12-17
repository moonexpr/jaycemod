-- The type witness's fixture run (tests/nextbot2_witness_test.lua): a call into the fixture's
-- export annotated wrongly on purpose, which the witness fails.
local T = dofile ("tests/harness.lua")

dofile ("tests/fixtures/witness/lua/fixture/calls.lua")
if T.witness then T.witness:Watch (_G) end

T.test ("a call off its contract", function ()
	T.eq (fixture.calls.Name (3), "n3", "its name")
end)

T.finish ()
