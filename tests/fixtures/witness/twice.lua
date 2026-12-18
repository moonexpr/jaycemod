-- The type witness's fixture run (tests/nextbot2_witness_test.lua): the harness loaded twice, as a
-- fake's file loads it again, keeps one witness, so no witness wraps another's wrapper.
local first = dofile ("tests/harness.lua")
local T = dofile ("tests/harness.lua")

T.test ("the harness loaded again keeps its witness", function ()
	T.eq (T.witness ~= nil, true,          "a witness")
	T.eq (T.witness,        first.witness, "the one witness")
end)

T.finish ()
