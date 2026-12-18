local T = dofile ("tests/harness.lua")
local P = gameplay.players
local Conditions = conditions
local Teams = gameplay.teams
local Effects = conditions

local C = Conditions.COND

-- A holder's conditions as the client sees them: the time each ends.
local function Ends (map) return function (cond) return map [cond] or 0 end end

local function Names (shown)
	local names = {}
	for _, effect in ipairs (shown) do names [#names + 1] = effect.name end
	table.sort (names)
	return table.concat (names, ",")
end

T.test ("nothing shows without a condition, nor once it ends", function ()
	T.eq (Names (Effects.Shown (Ends ({}), 5)),                "",      "none")
	T.eq (Names (Effects.Shown (Ends ({ [C.URINE] = 5 }), 5)), "",      "ended")
	T.eq (Names (Effects.Shown (Ends ({ [C.URINE] = 6 }), 5)), "urine", "still wet")
end)

-- CTFPlayerShared::UpdateCritBoostEffect: every crit boost is one effect.
T.test ("every crit boost shows the one crit effect", function ()
	for _, cond in ipairs (Conditions.CRIT_BOOSTS) do
		T.eq (Names (Effects.Shown (Ends ({ [cond] = 10 }), 0)), "crit", "crit boost " .. cond)
	end
	T.eq (Names (Effects.Shown (Ends ({ [C.CRITBOOSTED] = 10, [C.CRITBOOSTED_BONUS_TIME] = 10 }), 0)), "crit", "shown once")
end)

T.test ("conditions held together each show", function ()
	local shown = Effects.Shown (Ends ({ [C.BURNING] = 10, [C.SPEED_BOOST] = 10, [C.INVULNERABLE] = 10 }), 0)
	T.eq (Names (shown), "burning,invulnerable,speed", "all three")
end)

-- TF2 picks a team's effect by GetTeamNumber: BLU's, else RED's.
T.test ("a team effect is its team's colour, RED's for anyone else", function ()
	local crit = Effects.Shown (Ends ({ [C.CRITBOOSTED] = 10 }), 0) [1]
	T.eq (Effects.Particle (crit, Teams.RED),        "critgun_weaponmodel_red", "RED")
	T.eq (Effects.Particle (crit, Teams.BLUE),       "critgun_weaponmodel_blu", "BLU")
	T.eq (Effects.Particle (crit, Teams.UNASSIGNED), "critgun_weaponmodel_red", "no team")
	local wet = Effects.Shown (Ends ({ [C.URINE] = 10 }), 0) [1]
	T.eq (Effects.Particle (wet, Teams.BLUE), "peejar_drips", "one for all")
	local uber = Effects.Shown (Ends ({ [C.INVULNERABLE] = 10 }), 0) [1]
	T.eq (Effects.Particle (uber, Teams.RED),  nil,                            "a material, no particle")
	T.eq (Effects.Material (uber, Teams.BLUE), "models/effects/invulnfx_blue", "BLU's uber")
end)

-- The server networks each shown condition's end; the client asks for no other.
T.test ("every condition an effect shows is networked, each once", function ()
	local seen = {}
	for _, cond in ipairs (Effects.NETWORKED) do
		T.eq (seen [cond], nil, "once: " .. cond)
		seen [cond] = true
	end
	for _, effect in ipairs (Effects.Shown (Ends ({ [C.CRITBOOSTED_PUMPKIN] = 1, [C.MAD_MILK] = 1 }), 0)) do
		for _, cond in ipairs (effect.conds) do T.eq (seen [cond], true, effect.name .. " networks " .. cond) end
	end
end)

T.test ("every particle an effect plays is in a particle file it loads", function ()
	local files = {}
	for _, path in ipairs (Effects.FILES) do files [path] = true end
	for _, effect in ipairs (Effects.EFFECTS) do
		if effect.particle then T.eq (files [effect.file], true, effect.name .. "'s file " .. tostring (effect.file)) end
	end
end)

-- OnAddBurning: the burning player's own screen cooks (effects/imcookin),
-- their flames show to others only (not over their own first-person
-- view), and one who dies burning burns on as a corpse.
T.test ("burning is TF2's: the holder's overlay, flames for others, a burning corpse", function ()
	local burning = Effects.Shown (Ends ({ [C.BURNING] = 10 }), 0) [1]
	T.eq (burning.overlay,         "effects/imcookin",     "the holder's screen")
	T.eq (burning.thirdPersonOnly, true,                   "not over their own view")
	T.eq (burning.corpse,          "burningplayer_corpse", "the corpse burns")
	T.eq (burning.ignite,          "Fire.Engulf",          "the sound of catching fire")
	local crit = Effects.Shown (Ends ({ [C.CRITBOOSTED] = 10 }), 0) [1]
	T.eq (crit.thirdPersonOnly, nil, "a crit glows in first person too (the view model)")
end)

-- OnAddBleeding: the bleeding player's own screen bleeds
-- (TF_SCREEN_OVERLAY_MATERIAL_BLEED); nothing shows on the body.
T.test ("bleeding is TF2's: the bleeder's own screen bleeds", function ()
	local bleeding = Effects.Shown (Ends ({ [C.BLEEDING] = 10 }), 0)
	T.eq (Names (bleeding),      "bleeding",              "shown")
	T.eq (bleeding [1].overlay,  "effects/bleed_overlay", "the holder's screen")
	T.eq (bleeding [1].particle, nil,                     "no particle")
end)

-- C_TFPlayer::UpdateMarkedForDeathEffect: item_fx.pcf's mark_for_death,
-- over the head (GetOverheadEffectPosition: the eyes and 20 more), shown to
-- everyone but its holder, who has no overlay of it.
T.test ("a mark for death is TF2's: its particle over the head, for others only", function ()
	local marked = Effects.Shown (Ends ({ [C.MARKED_FOR_DEATH] = 10 }), 0)
	T.eq (Names (marked), "marked", "shown")
	local mark = marked [1]
	T.eq (Effects.Particle (mark, Teams.RED), "mark_for_death",        "TF2's particle")
	T.eq (mark.file,                          "particles/item_fx.pcf", "from its file")
	T.eq (mark.on,                            Effects.OVERHEAD,        "over the head")
	T.eq (mark.above,                         20,                      "the eyes and 20 more")
	T.eq (mark.othersOnly,                    true,                    "not to its holder")
	T.eq (mark.overlay,                       nil,                     "no overlay")
end)

-- OnAddMadMilk: the drips; TF2 left its milk screen overlay commented out,
-- so the holder's view stays clear.
T.test ("Mad Milk drips but leaves its holder's screen clear", function ()
	local milk = Effects.Shown (Ends ({ [C.MAD_MILK] = 10 }), 0) [1]
	T.eq (Effects.Particle (milk, Teams.RED), "peejar_drips_milk", "the drips")
	T.eq (milk.overlay,                       nil,                 "no overlay")
end)

T.test ("catching a condition plays its effect's ignite sound, if it has one", function ()
	T.eq (Effects.IgniteSound (C.BURNING), "Fire.Engulf", "catching fire")
	T.eq (Effects.IgniteSound (C.URINE),   nil,           "Jarate has none")
end)

-- The C menu's Conditions: each toggles one, and the client must see which
-- are held, so each is networked.
T.test ("each condition the menu toggles is networked and found by its number", function ()
	local networked = {}
	for _, cond in ipairs (Effects.NETWORKED) do networked [cond] = true end
	T.eq (#Effects.TOGGLES > 0, true, "some")
	for _, toggle in ipairs (Effects.TOGGLES) do
		T.eq (networked [toggle.cond],      true,   toggle.label .. " networked")
		T.eq (Effects.Toggle (toggle.cond), toggle, toggle.label .. " found")
	end
	T.eq (Effects.Toggle (C.HALLOWEEN_THRILLER), nil, "the dance is no toggle")
end)

T.test ("a stun is networked, for both realms to predict", function ()
	local networked = {}
	for _, cond in ipairs (Effects.NETWORKED) do networked [cond] = true end
	T.eq (networked [C.STUNNED], true, "stunned")
end)

T.finish ()
