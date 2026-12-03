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

-- The vault as impulses (VaultImpulses), as a player vaults: a jump straight up, then, once its
-- sole has risen past the top, a push across; between and after, the body flies under gravity,
-- its hull clearing the block all the way over and coming down beyond it. Nothing moves it by
-- hand. (One launch at an angle cannot: standing against the block, it would hit the near edge
-- before it rose above it.)
local GRAVITY = 600

-- The body's flight from `from`: launched up at plan.up, pushed across at plan.across once it has
-- risen plan.rise; sampled until it is back on the floor (z 0) past the block: whether the hull
-- (HALF a side, from its sole) stayed clear of the block, and where it landed.
local function Fly (from, plan)
	local dt = 1 / 200
	local x, z, vx, vz = from.x, from.z, 0, plan.up
	for _ = 1, 2000 do
		if vx == 0 and z - from.z >= plan.rise then vx = plan.across.x end
		x, z, vz = x + vx * dt, z + vz * dt, vz - GRAVITY * dt
		if x + HALF > NEAR and x - HALF < FAR and z < HEIGHT then return false, x end
		if z <= 0 and vz < 0 then return true, x end
	end
	return false
end

T.test ("a vault's impulses carry the body up past the top, then across it, onto the floor beyond", function ()
	local from, land = P (630, 0), P (698, 0)
	local plan = Leap.VaultImpulses (from, P (FAR, HEIGHT), land, GRAVITY, HALF)
	T.near (plan.up * plan.up / (2 * GRAVITY), HEIGHT + Leap.CLEARANCE, 1e-6, "rising CLEARANCE above the top")
	T.eq (plan.rise > HEIGHT, true, "pushed across only once its sole is past the top")
	T.eq (plan.across.y,      0,    "straight at the landing")
	local clear, landed = Fly (from, plan)
	T.eq (clear,               true, "the hull clear of the block all the way")
	T.eq (landed > FAR + HALF, true, "down beyond it")
end)

-- GMod's NextBot jump falls short of the JumpHeight it is given, by its launch speed over about
-- JUMP_LAG seconds (measured on dev_nb2_lake, gravity 800: asked 40, 72, 100, 140, reached 26.8,
-- 54.4, 79.8, 116.2). A vault asks for the height that reaches what it needs.
T.test ("the engine's jump, short by its launch speed over JUMP_LAG, fits what was measured", function ()
	T.defined (Leap.JUMP_LAG, "how long of its launch speed the engine's jump loses")
	for _, measured in ipairs ({ { 40, 26.8 }, { 72, 54.4 }, { 100, 79.8 }, { 140, 116.2 } }) do
		local asked, reached = measured [1], measured [2]
		T.near (Leap.Reached (asked, 800), reached, 1.5, "asked " .. asked)
	end
end)

T.test ("a jump asked for its apex reaches it", function ()
	for _, apex in ipairs ({ 30, 74, 120 }) do
		local asked = Leap.JumpHeightFor (apex, 800)
		T.eq (asked > apex, true, "more than the apex")
		T.near (Leap.Reached (asked, 800), apex, 1e-6, "reaching " .. apex)
	end
end)

T.finish ()
