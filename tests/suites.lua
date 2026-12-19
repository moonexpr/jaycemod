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
			"player_classes", "player_combatant_loadout", "player_combatant_roles", "player_combatant_death", "sandcastle_death_gibs", "player_spectator", "player_expressive_base",
			"features_rounds_*", "features_world_*", "features_capture_*", "features_arena_*", "features_payload_*"
		},
		sources =
		{
			G .. "includes/gameplay/rounds", G .. "includes/gameplay/capture", G .. "includes/gameplay/spawn",
			G .. "includes/gameplay/teams",
			G .. "init.lua", S .. "init.lua", G .. "shared.lua", S .. "shared.lua", G .. "player_class/", S .. "player_class/",
			G .. "sv_spawn_manager.lua", G .. "sv_teams.lua",
			S .. "includes/rounds/", S .. "includes/rounds.lua", S .. "includes/round_host.lua", S .. "rounds.lua", G .. "includes/round_host.lua",
			G .. "includes/rounds", G .. "includes/world", G .. "includes/capture", G .. "includes/koth", S .. "includes/koth", G .. "includes/flag",
			G .. "includes/payload", G .. "includes/arena", S .. "includes/arena", G .. "includes/mvm", G .. "includes/gamemode",
			"tests/fake_objective.lua", "tests/fake_points.lua",
			E .. "entities/team_", E .. "entities/tf_logic_", E .. "entities/game_", E .. "entities/trigger_capture_area",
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
			"zombie", "fortune", "holiday_on_holiday", "spells_cast", "tag", "wheel", "trigger_ignite", "npc_*",
			"ns_debug_panel", "nbdebug_contract", "fgd_sandcastle"
		},
		sources =
		{
			G .. "includes/boss_timer", G .. "includes/builder", G .. "includes/defuse", G .. "includes/editors",
			G .. "includes/graveyard", G .. "includes/haunting", G .. "includes/holiday", S .. "includes/holiday", G .. "includes/hostage",
			G .. "includes/nbdebug", G .. "includes/spells", G .. "includes/tag", S .. "includes/wheel",
			G .. "includes/npc_manager",
			G .. "vendor/", E, SE, "tests/fake_actor.lua", "tests/fake_builder.lua", "tests/fake_combatant.lua", "tests/fake_caster.lua"
		}
	},
	{
		name = "ws",
		about = "the gamemodes' root modules: always-loaded glue, the HUD, menus, editors and admin tools; Sandcastle's Sandbox",
		tests =
		{
			"ws_*", "cl_classes", "proxy", "proxy_registry", "radio_gesture", "match_control", "match_tab", "players_menu", "ui",
			"admin_properties", "permissions_adapter", "editor_*", "gameplay_settings", "tf_hud", "tf_materials",
			"vote_hud", "votes_controller", "sound_paths", "voices_controller", "nav_generate",
			"nav_progress_replay", "demo_autorecord"
		},
		sources =
		{
			G .. "cl_", G .. "sh_", G .. "sv_", G .. "logging.lua", G .. "gamerules/", S,
			G .. "includes/admin_notices.lua", G .. "includes/demo_autorecord.lua", G .. "includes/factions.lua", G .. "includes/friendly_id.lua",
			G .. "includes/kill_icons_sheet.lua", G .. "includes/localization.lua",
			G .. "includes/nav_progress.lua",
			G .. "includes/ragdoll.lua", G .. "includes/replicated.lua",
			G .. "includes/scoreboard.lua", G .. "includes/settings.lua",
			G .. "includes/sound_paths.lua", G .. "includes/soundscapes.lua",
			G .. "includes/tf_materials.lua",
			G .. "includes/voices.lua", G .. "includes/vote_hud.lua",
			E .. "entities/info_ladder", E .. "entities/ws_editor", E .. "entities/ws_gameplay_settings", E .. "entities/ws_proxy"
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
			"tests/harness.lua", "tests/witness.lua", "tests/suites.lua", "tests/fixtures/", "addons/sandcastle_dev/", "addons/ulx_luadev/", ".workbench/bin/", ".workbench/server_lua/", ".workbench/gmod.toml",
			"addons/sandcastle/cfg/", G .. "cl_init.lua", S .. "cl_init.lua"
		}
	}
}
