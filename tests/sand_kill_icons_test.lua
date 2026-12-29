-- Sandcastle's kill_icons library: TF2's kill icons (scripts/mod_textures.txt's
-- entries on its HUD/d_images sheets) and which one a kill shows.
local T = dofile ("tests/harness.lua")
local Icons = T.GAMEMODE:Include ("kill_icons")

local TEXTURES = [["sprites/640_hud"
{
	TextureData
	{
		"smg"
		{
				"dfile"	"HUD/d_images"
				"dnegfile"	"HUD/dneg_images"
				"x"		"0"
				"y"		"128"
				"width"		"96"
				"height"	"32"
		}
		"skull_tf"
		{
				"dfile"	"HUD/d_images"
				"dnegfile"	"HUD/dneg_images"
				"x"		"116"
				"y"		"288"
				"width"		"52"
				"height"	"32"
		}
		"tf_projectile_rocket"
		{
				"dfile"	"HUD/d_images"
				"dnegfile"	"HUD/dneg_images"
				"x"		"0"
				"y"		"224"
				"width"		"96"
				"height"	"32"
		}
		"ammo_45"
		{
				"file"	"sprites/640hud1"
				"x"		"182"
				"y"		"0"
				"width"		"26"
				"height"	"24"
		}
	}
}]]

T.test ("the kill icons are the entries with a death sheet, each with its place on it", function ()
	local icons = Icons.Parse (TEXTURES)
	local smg = icons.smg
	T.eq (smg.file,                                              "HUD/d_images",    "its sheet")
	T.eq (smg.negative,                                          "HUD/dneg_images", "its dark sheet")
	T.eq (smg.x .. " " .. smg.y .. " " .. smg.w .. " " .. smg.h, "0 128 96 32",     "its place")
	T.eq (icons.ammo_45,                                         nil,               "an ammo sprite is no kill icon")
end)

-- Sandcastle's own sheet (scripts/sandcastle_kill_icons.txt): HL2's
-- weapons, by class.
local OWN = [["sandcastle/kill_icons"
{
	TextureData
	{
		"weapon_smg1"
		{
			"dfile"	"sandcastle/kill_icons/hl2.png"
			"dnegfile"	"sandcastle/kill_icons/hl2_neg.png"
			"x"	"0"
			"y"	"0"
			"width"	"166"
			"height"	"64"
		}
		"weapon_rpg"
		{
			"dfile"	"sandcastle/kill_icons/hl2.png"
			"dnegfile"	"sandcastle/kill_icons/hl2_neg.png"
			"x"	"166"
			"y"	"0"
			"width"	"188"
			"height"	"64"
		}
		"prop_physics"
		{
			"dfile"	"sandcastle/kill_icons/hl2.png"
			"dnegfile"	"sandcastle/kill_icons/hl2_neg.png"
			"x"	"354"
			"y"	"0"
			"width"	"150"
			"height"	"64"
		}
		"tf_pumpkin_bomb"
		{
			"dfile"	"sandcastle/kill_icons/hl2.png"
			"dnegfile"	"sandcastle/kill_icons/hl2_neg.png"
			"x"	"0"
			"y"	"64"
			"width"	"100"
			"height"	"64"
		}
		"headless_hatman"
		{
			"dfile"	"sandcastle/kill_icons/hl2.png"
			"dnegfile"	"sandcastle/kill_icons/hl2_neg.png"
			"x"	"0"
			"y"	"128"
			"width"	"100"
			"height"	"64"
		}
		"eyeball_boss"
		{
			"dfile"	"sandcastle/kill_icons/hl2.png"
			"dnegfile"	"sandcastle/kill_icons/hl2_neg.png"
			"x"	"0"
			"y"	"192"
			"width"	"100"
			"height"	"64"
		}
	}
}]]

T.test ("Sandcastle's sheet joins TF2's, its own icons on top", function ()
	local icons = Icons.Over (Icons.Parse (TEXTURES), Icons.Parse (OWN))
	T.eq (icons.smg.file,         "HUD/d_images",                  "TF2's are kept")
	T.eq (icons.weapon_smg1.file, "sandcastle/kill_icons/hl2.png", "and ours added")
	local again = Icons.Over (Icons.Parse (OWN), { weapon_smg1 = { file = "mine" } })
	T.eq (again.weapon_smg1.file, "mine", "the later sheet wins a name both have")
end)

T.test ("an HL2 weapon shows its own icon, what it throws its icon too, any other the skull", function ()
	local icons = Icons.Over (Icons.Parse (TEXTURES), Icons.Parse (OWN))
	T.eq (Icons.For (icons, "weapon_smg1"),          icons.weapon_smg1,          "HL2's SMG: its own")
	T.eq (Icons.For (icons, "grenade_ar2"),          icons.weapon_smg1,          "the SMG's grenade: the SMG")
	T.eq (Icons.For (icons, "rpg_missile"),          icons.weapon_rpg,           "HL2's rocket: the RPG")
	T.eq (Icons.For (icons, "tf_projectile_rocket"), icons.tf_projectile_rocket, "TF2's own")
	T.eq (Icons.For (icons, "func_door"),            icons.skull_tf,             "anything else: the skull")
	T.eq (Icons.For (icons, "weapon_crowbar"),       icons.skull_tf,             "an icon no sheet has: the skull")
end)

T.test ("a prop's kill shows the gravity gun and its box, whatever kind of prop it is", function ()
	local icons = Icons.Over (Icons.Parse (TEXTURES), Icons.Parse (OWN))
	T.eq (Icons.For (icons, "prop_physics"), icons.prop_physics, "its own")
	for _, class in ipairs ({ "prop_physics_multiplayer", "prop_physics_respawnable", "prop_physics_override", "func_physbox", "prop_ragdoll" }) do
		T.eq (Icons.For (icons, class), icons.prop_physics, class)
	end
end)

-- Sandcastle's rocket and pipe have their own class names; TF2's icons keep TF2's.
T.test ("Sandcastle's rocket and pipe show TF2's icons for them", function ()
	local icons = Icons.Over (Icons.Parse (TEXTURES), Icons.Parse (OWN))
	T.eq (Icons.For (icons, "ent_projectile_rocket"), icons.tf_projectile_rocket, "the rocket")
	T.eq (Icons.ALIASES.ent_projectile_pipe,          "tf_projectile_pipe",       "the pipe")
end)

T.test ("a pumpkin bomb's kill shows the pumpkin, the pumpkin spell's too", function ()
	local icons = Icons.Over (Icons.Parse (TEXTURES), Icons.Parse (OWN))
	T.eq (Icons.For (icons, "tf_pumpkin_bomb"),            icons.tf_pumpkin_bomb)
	T.eq (Icons.For (icons, "tf_projectile_spellpumpkin"), icons.tf_pumpkin_bomb)
end)

T.test ("a boss's kill shows the boss, whatever it struck with", function ()
	local icons = Icons.Over (Icons.Parse (TEXTURES), Icons.Parse (OWN))
	T.eq (Icons.For (icons, "tf_projectile_rocket", "eyeball_boss"), icons.eyeball_boss,         "MONOCULUS's rocket")
	T.eq (Icons.For (icons, "headless_hatman", "headless_hatman"),   icons.headless_hatman,      "the Horsemann's axe")
	T.eq (Icons.For (icons, "tf_projectile_rocket", "tf_zombie"),    icons.tf_projectile_rocket, "anyone else's: what struck")
	T.eq (Icons.For (icons, "tf_projectile_rocket"),                 icons.tf_projectile_rocket, "no killer known")
end)

-- The layout Sandcastle ships (includes/kill_icons_sheet.lua, written by
-- .workbench/bin/kill_icons_art.py) and the sheets it names, under Wetsands' content/.
T.test ("the shipped layout has every icon an alias or boss names, on sheets that exist", function ()
	local icons = Icons.Parse (T.GAMEMODE:Include ("kill_icons_sheet").TEXT)
	local names = { prop_physics = true }
	for _, name in pairs (Icons.ALIASES) do names [name] = true end
	for name in pairs (Icons.BOSSES) do names [name] = true end
	for _, own in ipairs ({ "weapon_frag", "weapon_crowbar", "weapon_stunstick", "tf_pumpkin_bomb" }) do names [own] = true end
	local TF2 = { flamethrower = true, obj_sentrygun = true, righteous_bison = true, tf_projectile_rocket = true, tf_projectile_pipe = true }
	for name in pairs (names) do
		if not TF2 [name] then T.eq (icons [name] ~= nil, true, name) end
	end
	for name, icon in pairs (icons) do
		for _, sheet in ipairs ({ icon.file, icon.negative }) do
			local f = io.open (T.ROOT .. "../content/materials/" .. sheet, "rb")
			T.eq (f ~= nil, true, name .. ": " .. sheet)
			if f then f:close () end
		end
	end
end)

-- The cstrike_weapons addon's SWEPs and the Workshop's Black Mesa pack's, which the loadouts give
-- (player_class/simple_weapon_loadout.lua), each with an icon of its own on the shipped sheets.
local CSTRIKE_WEAPONS =
{
	"weapon_knife", "weapon_glock", "weapon_usp", "weapon_p228", "weapon_deagle", "weapon_elite", "weapon_fiveseven",
	"weapon_m3", "weapon_xm1014", "weapon_mac10", "weapon_tmp", "weapon_mp5navy", "weapon_ump45", "weapon_p90",
	"weapon_galil", "weapon_famas", "weapon_ak47", "weapon_m4a1", "weapon_sg552", "weapon_aug", "weapon_scout",
	"weapon_awp", "weapon_g3sg1", "weapon_sg550", "weapon_m249", "weapon_hegrenade", "weapon_flashbang",
	"weapon_smokegrenade"
}
local BMESA_WEAPONS =
{
	"weapon_bmesa_crowbar", "weapon_bmesa_glock", "weapon_bmesa_357", "weapon_bmesa_mp5", "weapon_bmesa_shotgun",
	"weapon_bmesa_crossbow", "weapon_bmesa_rpg", "weapon_bmesa_tau", "weapon_bmesa_gluon", "weapon_bmesa_hivehand",
	"weapon_bmesa_frag", "weapon_bmesa_satchel", "weapon_bmesa_tripmine", "weapon_bmesa_snark"
}

T.test ("every CS:S and Black Mesa weapon has an icon of its own on the shipped sheets", function ()
	local icons = Icons.Parse (T.GAMEMODE:Include ("kill_icons_sheet").TEXT)
	for _, list in ipairs ({ CSTRIKE_WEAPONS, BMESA_WEAPONS }) do
		for _, class in ipairs (list) do
			T.eq (Icons.For (icons, class), icons [class], class)
			T.eq (icons [class] ~= nil,     true,          class .. " has an icon")
		end
	end
end)

T.test ("a CS:S grenade's kill shows the grenade it was thrown as", function ()
	local icons = Icons.Parse (T.GAMEMODE:Include ("kill_icons_sheet").TEXT)
	T.eq (icons.weapon_hegrenade ~= nil,                true,                      "the HE grenade has an icon")
	T.eq (Icons.For (icons, "hegrenade_projectile"),    icons.weapon_hegrenade,    "the HE grenade")
	T.eq (Icons.For (icons, "flashbang_projectile"),    icons.weapon_flashbang,    "the flashbang")
	T.eq (Icons.For (icons, "smokegrenade_projectile"), icons.weapon_smokegrenade, "the smoke grenade")
end)

T.test ("what a Black Mesa weapon fires, throws or lays shows the weapon", function ()
	local icons = Icons.Parse (T.GAMEMODE:Include ("kill_icons_sheet").TEXT)
	T.eq (icons.weapon_bmesa_crossbow ~= nil,         true,                        "the crossbow has an icon")
	T.eq (Icons.For (icons, "crossbow_bmesa_bolt"),   icons.weapon_bmesa_crossbow, "the crossbow's bolt")
	T.eq (Icons.For (icons, "bmesa_rocket"),          icons.weapon_bmesa_rpg,      "the RPG's rocket")
	T.eq (Icons.For (icons, "bmesa_mp5_grenade"),     icons.weapon_bmesa_mp5,      "the MP5's grenade")
	T.eq (Icons.For (icons, "bmesa_hornet"),          icons.weapon_bmesa_hivehand, "a hornet")
	T.eq (Icons.For (icons, "npc_grenade_frag_mesa"), icons.weapon_bmesa_frag,     "the hand grenade")
	T.eq (Icons.For (icons, "bmesa_satchel"),         icons.weapon_bmesa_satchel,  "a satchel charge")
	T.eq (Icons.For (icons, "bmesa_tripmine"),        icons.weapon_bmesa_tripmine, "a tripmine")
	T.eq (Icons.For (icons, "npc_bmesa_snark"),       icons.weapon_bmesa_snark,    "a snark")
end)

T.test ("every alias names an icon", function ()
	for class, name in pairs (Icons.ALIASES) do
		T.eq (type (name), "string", class)
	end
	T.eq (Icons.ALIASES.prop_combine_ball, "weapon_ar2", "the pulse rifle's ball: the pulse rifle")
end)

T.finish ()
