-- The test suites by major system, which check_lua.sh runs a group at a
-- time (.workbench/bin/check/suites.lua resolves them; tests/suites_test.lua holds
-- every test to exactly one group and every source file to a claim).
--   tests:   a test's name (tests/<name>_test.lua), or a prefix ending in *;
--            the closest pattern wins, an exact name before any prefix
--   sources: the paths a group covers (a folder ending in /, or a path
--            prefix), which `check_lua.sh --changed` maps a changed file
--            through; the closest claim wins
-- Wetsands' gamemode and entities, and Sandcastle's, the base it derives from
local G  = "addons/sandcastle/gamemodes/wetsands/gamemode/"
local E  = "addons/sandcastle/gamemodes/wetsands/entities/"
local S  = "addons/sandcastle/gamemodes/sandcastle/gamemode/"
local SE = "addons/sandcastle/gamemodes/sandcastle/entities/"

return
{
	{
		name = "foundation",
		about = "foundation's structures and formalisms, Lua and native twins",
		tests =
		{
			"core_*", "list_*", "tree_*", "world_*", "cache_*", "graph_*", "math_*", "file_*", "encoding_*",
			"generator_*", "timer_*", "analysis_*", "transaction*", "configstore", "nodegraph", "foundation_*"
		},
		sources = { "addons/foundation/", "addons/sandcastle/gamemodes/wetsands/gamemode/shared_loader.lua", "native/" }
	},
	{
		name = "games",
		about = "includes/: the gamemode core, gameplay models and Lua API extensions",
		tests =
		{
			"games_*", "bullet_steps", "combat_text", "crit_effects", "fixed_spread", "hit_sound", "jar",
			"weapon_*", "player_attributes", "players_conditions", "players_pickups", "players_ctf_capture_crits",
			"targeting"
		},
		sources =
		{
			G .. "includes/gameplay/", G .. "includes/npc/", G .. "includes/system/",
			G .. "includes/extensions/", S .. "includes/extensions/", E .. "entities/tf_projectile_", E .. "entities/ent_projectile_"
		}
	},
	{
		name = "nextsoldier",
		about = "NextBot2, the NextBot base, and NextSoldier, the soldier on it (their addon): movement, senses, body, behaviours, the response rules it speaks by",
		tests = { "nextbot2_*", "nextsoldier_*", "addons_nextsoldier", "responserules*", "combine_voice_pack" },
		sources =
		{
			"addons/nextsoldier/", G .. "sh_nextsoldier_host.lua", "tests/fake_soldier.lua", "tests/fake_room.lua", "tests/fake_legs.lua",
			E .. "entities/base_nextsoldier", E .. "entities/npc_ctfbot"
		}
	},
	{
		name = "navgenplus",
		about = "NavGen+, the nav mesh's generation improved (its addon): seams, sprint jumps, stairs",
		tests = { "navgenplus_*" },
		sources = { "addons/navgenplus/" }
	},
	{
		name = "vfs",
		about = "vfs, named mounts over GMod's file system (its addon): virtual paths, the lookup caches",
		tests = { "vfs" },
		sources = { "addons/vfs/" }
	},
	{
		name = "war",
		about = "the AI war: the tactics engine (its addon), battle_brawlers and the soldier's folder",
		tests = { "wartactics_*", "addons_wartactics", "aiwar_*", "features_aiwar_*" },
		sources =
		{
			"addons/wartactics/", G .. "battle_brawlers/", E .. "nextbots/player_beachbot/",
			E .. "entities/npc_nextsoldier/", E .. "soldier/",
			G .. "sh_aiwar.lua", G .. "cl_aiwar_slots.lua", G .. "includes/trait_soldier.lua",
			G .. "includes/modules/battle_brawlers.lua"
		}
	},
	{
		name = "rounds",
		about = "the round and its objectives, and the base gamemode's modules (net2): rounds, capture, koth, flag, payload, arena, mvm, the gamemode feature",
		tests =
		{
			"rounds_*", "gamemode_ready", "gamemode_round_players_ready", "gamemode_tournament", "gameplay",
			"games_gameplay_rounds_*", "games_gameplay_capture_*", "capture_*", "objective_snapshots", "koth", "flag", "game_timer", "net2", "game_events", "hit_audit", "gesture", "gestures_*",
			"mvm", "popfile", "population", "populator", "tf_populator", "game_mvm", "sandcastle_keyvalues", "sandcastle_libraries", "payload_mode", "spawn_*", "teams_controller", "players_teams*", "team_manager",
			"player_classes", "player_combatant_loadout", "player_combatant_roles", "sand_universe_rosters", "sand_headcrab_classes", "player_combatant_death", "sandcastle_death_gibs", "player_spectator", "player_expressive_base",
			"features_rounds_*", "features_world_*", "features_capture_*", "features_arena_*", "features_payload_*"
		},
		sources =
		{
			G .. "includes/gameplay/rounds", G .. "includes/gameplay/capture", G .. "includes/gameplay/spawn",
			G .. "includes/gameplay/teams",
			G .. "init.lua", S .. "init.lua", G .. "shared.lua", S .. "shared.lua", G .. "player_class/", S .. "player_class/",
			G .. "sv_spawn_manager.lua", S .. "includes/spawn_manager.lua", S .. "sh_spawn_manager.lua", S .. "cl_spawn_manager.lua",
			G .. "sv_teams.lua",
			S .. "gameplay/", S .. "includes/round_rules", S .. "includes/round_host.lua", S .. "rounds.lua", S .. "sv_teamplay_round_rules.lua", G .. "includes/round_host.lua",
			S .. "cl_rounds", G .. "gameplay/door", S .. "includes/capture", S .. "cl_capture.lua", S .. "cl_koth.lua", S .. "includes/flag",
			S .. "cl_flag.lua", G .. "includes/trait_flag_carrier.lua", S .. "includes/payload", S .. "cl_payload.lua", S .. "cl_arena.lua",
			S .. "includes/mvm", S .. "includes/match_start", S .. "cl_match_start.lua",
			"tests/fake_objective.lua", "tests/fake_points.lua",
			E .. "entities/tf_logic_", E .. "entities/game_",
			E .. "entities/edit_", SE .. "entities/info_player_",
			SE .. "entities/team_", SE .. "entities/tf_logic_", SE .. "entities/game_", SE .. "entities/func_respawnroom",
			SE .. "entities/func_capturezone", SE .. "entities/trigger_capture_area", SE .. "entities/item_teamflag",
			SE .. "entities/info_observer_point", SE .. "entities/sc_gamerules", SE .. "entities/logic_sc_", SE .. "entities/edit_",
			S .. "hud/", S .. "includes/modules/round_manager.lua", S .. "includes/modules/team_manager.lua", S .. "includes/game_timer.lua", S .. "includes/popfile.lua", S .. "includes/population.lua", S .. "includes/modules/keyvalues.lua",
			S .. "includes/populator.lua", S .. "includes/libraries.lua", SE .. "entities/tf_populator",
			S .. "includes/modules/net2.lua", S .. "includes/modules/game_events.lua", S .. "includes/hit_audit.lua",
			S .. "includes/cart_hud.lua",
			S .. "includes/modules/gesture.lua", S .. "gestures/"
		}
	},
	{
		name = "features",
		about = "the other libraries: haunting bosses, holiday, spells, hazards, hostage, defuse, npc, nbdebug, tag, wheel",
		tests =
		{
			"features_*", "boss_*", "croc", "eyeball_boss", "ghost", "halloween_boss", "headless_hatman", "merasmus",
			"zombie", "headcrab", "headcrab_weapon", "fortune", "holiday_on_holiday", "spells_cast", "tag", "wheel", "trigger_ignite", "npc_*",
			"ns_debug_panel", "nbdebug_contract", "fgd_sandcastle"
		},
		sources =
		{
			G .. "gameplay/", S .. "includes/builder", S .. "gameplay/builder.lua", S .. "includes/defuse", S .. "gameplay/defuse.lua",
			S .. "cl_defuse.lua", S .. "includes/graveyard", S .. "gameplay/graveyard.lua", S .. "cl_graveyard.lua", S .. "includes/holiday",
			S .. "gameplay/holiday.lua", S .. "sh_holiday.lua", S .. "includes/hostage", S .. "gameplay/hostage.lua", S .. "cl_hostage.lua",
			S .. "includes/tag", S .. "gameplay/tag.lua", S .. "includes/wheel", S .. "sh_wheel.lua", S .. "cl_wheel.lua",
			G .. "includes/boss_events.lua", G .. "includes/bot_steering.lua", G .. "includes/path_profile.lua",
			G .. "includes/zombie_spawner.lua", G .. "includes/headcrab.lua",
			G .. "vendor/", E, SE, "tests/fake_actor.lua", "tests/fake_builder.lua", "tests/fake_combatant.lua", "tests/fake_caster.lua"
		}
	},
	{
		name = "ws",
		about = "the gamemodes' root modules: always-loaded glue, the HUD, menus, editors and admin tools; Sandcastle's Sandbox",
		tests =
		{
			"ws_*", "sand_universes", "sand_scoreboard", "sand_headcrab_glue", "cl_classes", "proxy", "proxy_registry", "radio_gesture", "match_control", "match_tab", "players_menu", "ui",
			"sand_kill_credit", "sand_kill_icons", "sand_kill_feed", "sand_drawlist", "admin_properties", "permissions_adapter", "privileges", "editor_*", "gameplay_settings", "tf_hud", "tf_materials",
			"vote_hud", "votes_controller", "vote_controller", "reports", "sound_paths", "voices_controller", "nav_generate",
			"nav_progress_replay", "demo_autorecord"
		},
		sources =
		{
			G .. "cl_", G .. "sh_", G .. "sv_", G .. "logging.lua", G .. "gamerules/", S,
			G .. "includes/demo_autorecord.lua", G .. "includes/factions.lua", G .. "includes/friendly_id.lua",
			G .. "includes/localization.lua",
			G .. "includes/nav_progress.lua",
			G .. "includes/ragdoll.lua", G .. "includes/replicated.lua",
			G .. "includes/settings.lua",
			G .. "includes/soundscapes.lua",
			G .. "includes/voices.lua",
			E .. "entities/info_ladder", SE .. "entities/base_gameplay_editor", SE .. "entities/gameplay_settings",
			E .. "entities/ws_proxy", S .. "gameplay/editors.lua", S .. "gameplay/tampering.lua", "tests/fake_cami.lua",
			SE .. "entities/vote_controller", "tests/fake_votes.lua"
		}
	},
	{
		name = "addons",
		about = "the addons beside the gamemode: Team Tint, the CS:S weapons and the model viewer",
		tests = { "teamtint_*", "addons_cstrike_weapons*", "model_viewer_*" },
		sources = { "addons/teamtint/", "addons/cstrike_weapons/", "addons/model_viewer/" }
	},
	{
		name = "tooling",
		about = "the test harness, the loaders' rules, the dev workbench and the server tools",
		tests =
		{
			"dev_*", "server_*", "harness", "suites", "loader_locals", "local_before_use", "hook_names",
			"client_load_order", "client_shipping", "content_downloads", "cfg_defaults", "library_parts",
			"gamemode_manifest", "entity_baseclass", "entity_io", "entity_ownership"
		},
		sources =
		{
			"tests/harness.lua", "tests/witness.lua", "tests/suites.lua", "tests/fixtures/", "addons/sandcastle_dev/", "addons/ulx_luadev/", ".workbench/bin/", ".workbench/gmod.toml",
			"addons/sandcastle/cfg/", G .. "cl_init.lua", S .. "cl_init.lua"
		}
	}
}
