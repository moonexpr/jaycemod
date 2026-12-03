-- base_nextbot2's vault over what stands across its way (locomotion/sv_leap.lua): over a thick top
-- (dev_nb2_lake's case_crouchjump, a block 32 deep) it crosses at the top's far edge, its crest,
-- so it comes down past the block, not into it; measured at the near edge it came down onto the
-- block's far half and the vault was refused ("in the way down").
local T = dofile ("tests/harness.lua")
local Leap = dofile (T.File ("entities/base_nextbot2/locomotion/sv_leap.lua"))

local function P (x, z) return { x = x, y = 0, z = z } end

-- A block from x 640 to 672, 64 high; the walker against it at 630, the floor beyond at 0.
local NEAR, FAR, HEIGHT = 640, 672, 64

-- Whether the hull (HALF a side, as VaultPlan sweeps it) comes down clear of the block from the
-- vault's crossing (VAULT_CROSS along its curve) to its landing, in a line as VaultPlan sweeps it.
local HALF = 8
local function Clears (vault, land)
	local over = vault:At (Leap.VAULT_CROSS)
	for i = 0, 100 do
		local t = i / 100
		local x, z = over.x + (land.x - over.x) * t, over.z + (land.z - over.z) * t
		if x + HALF > NEAR and x - HALF < FAR and z < HEIGHT then return false end
	end
	return true
end

T.test ("the crest is the last point on the top before the floor beyond, at the top's height", function ()
	local crest = Leap.Crest (P (680, 0), { x = 1, y = 0 }, 8, HEIGHT)
	T.eq (crest.x, 672,    "a step back from where the floor beyond was found")
	T.eq (crest.z, HEIGHT, "on the top")
end)

T.test ("a vault crossing at the crest clears a thick top; one crossing at its near edge does not", function ()
	local from, land = P (630, 0), P (698, 0)
	T.eq (Clears (Leap.Vault (from, P (FAR, HEIGHT), land), land),  true,  "over the whole block")
	T.eq (Clears (Leap.Vault (from, P (NEAR, HEIGHT), land), land), false, "down into its far half")
end)

T.finish ()
