-- Sandcastle's popfile reader: TF2's population files (scripts/population/*.pop) as the waves,
-- wave spawns, spawners and missions the populator runs (tf_population_manager.cpp,
-- tf_populators.cpp, tf_populator_spawners.cpp).
local T = dofile ("tests/harness.lua")
dofile ("addons/sandcastle/gamemodes/sandcastle/gamemode/includes/modules/popfile.lua")
local Popfile = popfile
local KeyValues = keyvalues

local function NoBase (name) error ("no base file expected: " .. name) end

local function Parse (text, read) return Popfile.Parse (text, read or NoBase, KeyValues.Tree) end

local function ErrorOf (text, read)
	local ok, err = pcall (Parse, text, read)
	assert (not ok, "expected the popfile to be refused")
	return tostring (err)
end

local function Has (text, part, what)
	T.eq (text:find (part, 1, true) ~= nil, true, (what or part) .. ": " .. text)
end

-- One wave of one wave spawn holding body, the least a spawner can stand in.
local function InWaveSpawn (body)
	return "WaveSchedule { Wave { WaveSpawn { " .. body .. " } } }"
end

local function SpawnerOf (body, read)
	return Parse (InWaveSpawn (body), read).waves [1].spawns [1].spawner
end

-- The file's own settings

T.test ("an empty schedule has TF2's defaults and no waves", function ()
	local pop = Parse ("WaveSchedule { }")
	T.eq (pop.startingCurrency,              0,     "StartingCurrency")
	T.eq (pop.respawnWaveTime,               10,    "RespawnWaveTime")
	T.eq (pop.fixedRespawnWaveTime,          false, "FixedRespawnWaveTime")
	T.eq (pop.canBotsAttackWhileInSpawnRoom, true,  "CanBotsAttackWhileInSpawnRoom")
	T.eq (pop.advanced,                      false, "Advanced")
	T.eq (pop.endless,                       false, "IsEndless")
	T.eq (pop.eventPopfile,                  nil,   "EventPopfile")
	T.eq (pop.sentryBusterDamage,            nil,   "the server's own threshold")
	T.eq (pop.sentryBusterKills,             nil,   "the server's own threshold")
	T.eq (#pop.waves,                        0,     "waves")
	T.eq (#pop.missions,                     0,     "missions")
end)

T.test ("the schedule's settings are read, their names in any case, comments left out", function ()
	local pop = Parse ( [[
		// mvm_example.pop
		population
		{
			StartingCurrency	400 // what defenders begin with
			respawnwavetime		6
			FixedRespawnWaveTime	Yes
			CanBotsAttackWhileInSpawnRoom no
			Advanced 1
			IsEndless 1
			EventPopfile Halloween
			AddSentryBusterWhenDamageDealtExceeds 3000
			AddSentryBusterWhenKillCountExceeds "15"
		}
	]])
	T.eq (pop.startingCurrency,              400,         "StartingCurrency")
	T.eq (pop.respawnWaveTime,               6,           "RespawnWaveTime")
	T.eq (pop.fixedRespawnWaveTime,          true,        "FixedRespawnWaveTime")
	T.eq (pop.canBotsAttackWhileInSpawnRoom, false,       "CanBotsAttackWhileInSpawnRoom")
	T.eq (pop.advanced,                      true,        "Advanced")
	T.eq (pop.endless,                       true,        "IsEndless")
	T.eq (pop.eventPopfile,                  "halloween", "EventPopfile")
	T.eq (pop.sentryBusterDamage,            3000,        "damage")
	T.eq (pop.sentryBusterKills,             15,          "kills")
end)

-- Waves

T.test ("a wave holds its wave spawns in the file's order, with its outputs and what it counts", function ()
	local pop = Parse ( [[
		WaveSchedule
		{
			Wave
			{
				Description "Scouts"
				Sound "Announcer.IncomingMob"
				WaitWhenDone 65
				Checkpoint Yes
				StartWaveOutput { Target wave_start_relay Action Trigger }
				DoneOutput { Target wave_finished_relay Action Trigger Param 2 Delay 1.5 }
				InitWaveOutput { Target wave_init_relay Action Trigger }
				WaveSpawn { Name first TotalCount 10 TotalCurrency 100 TFBot { Class Scout } }
				WaveSpawn { Name second TotalCount 4 TotalCurrency 50 Support 1 TFBot { Class Sniper } }
				WaveSpawn { Name third TotalCount 2 TFBot { Class Soldier } }
			}
			Wave { }
		}
	]])
	T.eq (#pop.waves, 2, "two waves")
	local wave = pop.waves [1]
	T.eq (wave.description,         "Scouts",                "Description")
	T.eq (wave.sound,               "Announcer.IncomingMob", "Sound")
	T.eq (wave.waitWhenDone,        65,                      "WaitWhenDone")
	T.eq (wave.startOutput.target,  "wave_start_relay",      "StartWaveOutput's target")
	T.eq (wave.startOutput.action,  "Trigger",               "its action")
	T.eq (wave.startOutput.delay,   0,                       "at once")
	T.eq (wave.doneOutput.param,    "2",                     "DoneOutput's param")
	T.eq (wave.doneOutput.delay,    1.5,                     "its delay")
	T.eq (wave.initOutput.target,   "wave_init_relay",       "InitWaveOutput")
	T.eq (#wave.spawns,             3,                       "its wave spawns")
	T.eq (wave.spawns [1].name,     "first",                 "in order")
	T.eq (wave.spawns [3].name,     "third",                 "in order")
	T.eq (wave.enemyCount,          12,                      "support is not counted")
	T.eq (wave.totalCurrency,       150,                     "all the wave's money")
	T.eq (pop.waves [2].enemyCount, 0,                       "an empty wave")
end)

T.test ("a wave spawn has TF2's defaults", function ()
	local spawn = Parse (InWaveSpawn ("TFBot { Class Scout }")).waves [1].spawns [1]
	T.eq (spawn.name,               nil,   "Name")
	T.eq (spawn.totalCount,         0,     "TotalCount")
	T.eq (spawn.maxActive,          999,   "MaxActive")
	T.eq (spawn.spawnCount,         1,     "SpawnCount")
	T.eq (spawn.waitBeforeStarting, 0,     "WaitBeforeStarting")
	T.eq (spawn.waitBetweenSpawns,  0,     "WaitBetweenSpawns")
	T.eq (spawn.waitsAfterDeath,    false, "WaitBetweenSpawnsAfterDeath")
	T.eq (spawn.totalCurrency,      0,     "TotalCurrency")
	T.eq (spawn.support,            false, "Support")
	T.eq (spawn.limitedSupport,     false, "limited")
	T.eq (spawn.randomSpawn,        false, "RandomSpawn")
	T.eq (#spawn.where,             0,     "Where")
	T.eq (spawn.relative,           nil,   "no relative place")
	T.eq (spawn.closestPoint,       false, "ClosestPoint")
end)

T.test ("a wave spawn's counts, waits, places, dependencies, sounds and outputs are read", function ()
	local spawn = Parse (InWaveSpawn ( [[
		Name "wave01b"
		Where spawnbot
		Where spawnbot_side
		TotalCount 20
		MaxActive 8
		SpawnCount 4
		WaitBeforeStarting 5
		WaitBetweenSpawns 2.5
		TotalCurrency 200
		WaitForAllSpawned "wave01a"
		WaitForAllDead "wave01a"
		RandomSpawn 1
		StartWaveWarningSound "a"
		FirstSpawnWarningSound "b"
		LastSpawnWarningSound "c"
		DoneWarningSound "d"
		FirstSpawnOutput { Target boss_spawn_relay Action Trigger }
		LastSpawnOutput { Target x Action Trigger }
		DoneOutput { Target y Action Trigger }
		StartWaveOutput { Target z Action Trigger }
		TFBot { Class Scout }
	]])).waves [1].spawns [1]
	T.eq (spawn.name,                      "wave01b",                "Name")
	T.eq (table.concat (spawn.where, ","), "spawnbot,spawnbot_side", "every Where")
	T.eq (spawn.totalCount,                20,                       "TotalCount")
	T.eq (spawn.maxActive,                 8,                        "MaxActive")
	T.eq (spawn.spawnCount,                4,                        "SpawnCount")
	T.eq (spawn.waitBeforeStarting,        5,                        "WaitBeforeStarting")
	T.eq (spawn.waitBetweenSpawns,         2.5,                      "WaitBetweenSpawns")
	T.eq (spawn.waitsAfterDeath,           false,                    "from the spawn, not the death")
	T.eq (spawn.totalCurrency,             200,                      "TotalCurrency")
	T.eq (spawn.waitForAllSpawned,         "wave01a",                "WaitForAllSpawned")
	T.eq (spawn.waitForAllDead,            "wave01a",                "WaitForAllDead")
	T.eq (spawn.randomSpawn,               true,                     "RandomSpawn")
	T.eq (spawn.startWaveWarningSound,     "a",                      "StartWaveWarningSound")
	T.eq (spawn.firstSpawnWarningSound,    "b",                      "FirstSpawnWarningSound")
	T.eq (spawn.lastSpawnWarningSound,     "c",                      "LastSpawnWarningSound")
	T.eq (spawn.doneWarningSound,          "d",                      "DoneWarningSound")
	T.eq (spawn.firstSpawnOutput.target,   "boss_spawn_relay",       "FirstSpawnOutput")
	T.eq (spawn.lastSpawnOutput.target,    "x",                      "LastSpawnOutput")
	T.eq (spawn.doneOutput.target,         "y",                      "DoneOutput")
	T.eq (spawn.startWaveOutput.target,    "z",                      "StartWaveOutput")
end)

T.test ("a wait counted from the last one's death is told apart, and a wave spawn has one or the other", function ()
	local spawn = Parse (InWaveSpawn ("WaitBetweenSpawnsAfterDeath 7 TFBot { Class Scout }")).waves [1].spawns [1]
	T.eq (spawn.waitBetweenSpawns, 7,    "the wait")
	T.eq (spawn.waitsAfterDeath,   true, "after the death")
	-- TF2 keeps the one given first and warns of the other
	local pop = Parse (InWaveSpawn ("WaitBetweenSpawns 2 WaitBetweenSpawnsAfterDeath 7 TFBot { Class Scout }"))
	T.eq (pop.waves [1].spawns [1].waitBetweenSpawns, 2)
	T.eq (pop.waves [1].spawns [1].waitsAfterDeath,   false)
	Has (pop.warnings [1], "WaitBetweenSpawnsAfterDeath", "the one not used")
	pop = Parse (InWaveSpawn ("WaitBetweenSpawnsAfterDeath 7 WaitBetweenSpawns 2 TFBot { Class Scout }"))
	T.eq (pop.waves [1].spawns [1].waitBetweenSpawns, 7)
	T.eq (pop.waves [1].spawns [1].waitsAfterDeath,   true)
	Has (pop.warnings [1], "WaitBetweenSpawns", "the one not used")
end)

T.test ("support spawns are told from limited support, and places by the bomb from named ones", function ()
	local support = Parse (InWaveSpawn ("Support 1 Where Ahead TFBot { Class Sniper }")).waves [1].spawns [1]
	T.eq (support.support,        true,    "Support")
	T.eq (support.limitedSupport, false,   "not limited")
	T.eq (support.relative,       "ahead", "ahead of the bomb")
	T.eq (#support.where,         0,       "no named place")
	local limited = Parse (InWaveSpawn ("Support Limited ClosestPoint spawnbot TFBot { Class Sniper }")).waves [1].spawns [1]
	T.eq (limited.limitedSupport, true,       "Support Limited")
	T.eq (limited.closestPoint,   true,       "ClosestPoint")
	T.eq (limited.where [1],      "spawnbot", "its place")
end)

-- Spawners

T.test ("a TFBot has its class, and TF2's defaults for the rest", function ()
	local bot = SpawnerOf ("TFBot { Class Scout }")
	T.eq (bot.kind,                         "TFBot", "kind")
	T.eq (bot.class,                        "scout", "Class")
	T.eq (bot.name,                         "Scout", "named for its class as written")
	T.eq (bot.classIcon,                    nil,     "ClassIcon")
	T.eq (bot.health,                       nil,     "its class's health")
	T.eq (bot.scale,                        nil,     "its class's scale")
	T.eq (bot.autoJumpMin,                  0,       "AutoJumpMin")
	T.eq (bot.autoJumpMax,                  0,       "AutoJumpMax")
	T.eq (#bot.teleportWhere,               0,       "TeleportWhere")
	T.eq (bot.attributes.skill,             "easy",  "Skill")
	T.eq (bot.attributes.weaponRestriction, nil,     "WeaponRestrictions")
	T.eq (bot.attributes.maxVisionRange,    nil,     "MaxVisionRange")
	T.eq (next (bot.attributes.flags),      nil,     "Attributes")
	T.eq (#bot.attributes.items,            0,       "Item")
	T.eq (#bot.attributes.tags,             0,       "Tag")
	T.eq (#bot.events,                      0,       "EventChangeAttributes")
end)

T.test ("a TFBot's fields are read: every Item, Attributes, Tag and TeleportWhere kept", function ()
	local bot = SpawnerOf ( [[
		TFBot
		{
			Class Heavyweapons
			Name "Giant Heavy"
			ClassIcon heavy_giant
			Health 5000
			Scale 1.75
			Skill Expert
			WeaponRestrictions PrimaryOnly
			MaxVisionRange 1200
			AutoJumpMin 2
			AutoJumpMax 4
			TeleportWhere spawnbot_teleport
			Item "The Brass Beast"
			Item "The Team Captain"
			Attributes MiniBoss
			Attributes alwayscrit
			BehaviorModifiers Push
			Tag bot_giant
			Tag nav_prefer_gate1_flank
			ItemAttributes
			{
				ItemName "The Brass Beast"
				"damage bonus" 1.2
				"fire rate bonus" 0.5
			}
			CharacterAttributes
			{
				"move speed bonus" 0.5
				"damage force reduction" 0.3
				"move speed bonus" 0.4
			}
		}
	]])
	T.eq (bot.class,             "heavyweapons",      "Class")
	T.eq (bot.name,              "Giant Heavy",       "Name")
	T.eq (bot.classIcon,         "heavy_giant",       "ClassIcon")
	T.eq (bot.health,            5000,                "Health")
	T.eq (bot.scale,             1.75,                "Scale")
	T.eq (bot.autoJumpMin,       2,                   "AutoJumpMin")
	T.eq (bot.autoJumpMax,       4,                   "AutoJumpMax")
	T.eq (bot.teleportWhere [1], "spawnbot_teleport", "TeleportWhere")
	local a = bot.attributes
	T.eq (a.skill,                                   "expert", "Skill")
	T.eq (a.weaponRestriction,                       "PrimaryOnly", "WeaponRestrictions")
	T.eq (a.maxVisionRange,                          1200, "MaxVisionRange")
	T.eq (table.concat (a.items, ","),               "The Brass Beast,The Team Captain", "every Item")
	T.eq (a.flags.MiniBoss,                          true, "MiniBoss")
	T.eq (a.flags.AlwaysCrit,                        true, "a flag in any case, by TF2's name")
	T.eq (a.flags.Aggressive,                        true, "BehaviorModifiers Push is Aggressive")
	T.eq (table.concat (a.tags, ","),                "bot_giant,nav_prefer_gate1_flank", "every Tag")
	T.eq (a.itemAttributes [1].item,                 "The Brass Beast", "ItemAttributes' item")
	T.eq (a.itemAttributes [1].attributes [1].name,  "damage bonus", "its first attribute")
	T.eq (a.itemAttributes [1].attributes [1].value, 1.2, "and value")
	T.eq (#a.itemAttributes [1].attributes,          2, "both")
	T.eq (#a.characterAttributes,                    2, "a character attribute given twice is one")
	T.eq (a.characterAttributes [1].name,            "move speed bonus", "in its first place")
	T.eq (a.characterAttributes [1].value,           0.4, "with the later value")
end)

T.test ("TF2's heavy is heavyweapons, by either name", function ()
	T.eq (SpawnerOf ("TFBot { Class Heavy }").class, "heavyweapons", "Heavy")
	T.eq (SpawnerOf ("TFBot { Class Heavy }").name,  "Heavy",        "named as written")
end)

T.test ("a TFBot's attributes change by event, and the one named default is what it spawns with", function ()
	local bot = SpawnerOf ( [[
		TFBot
		{
			Class Soldier
			Skill Hard
			EventChangeAttributes
			{
				Default { Skill Normal Attributes HoldFireUntilFullReload }
				RevertGateBotsBehavior { Skill Expert Tag bot_gatebot }
			}
		}
	]])
	T.eq (#bot.events,                                  2, "both events")
	T.eq (bot.events [1].name,                          "Default", "in order")
	T.eq (bot.events [2].name,                          "RevertGateBotsBehavior", "in order")
	T.eq (bot.events [2].attributes.skill,              "expert", "an event's own")
	T.eq (bot.events [2].attributes.tags [1],           "bot_gatebot", "its tag")
	T.eq (bot.attributes.skill,                         "normal", "Default replaces what it spawns with")
	T.eq (bot.attributes.flags.HoldFireUntilFullReload, true, "whole")
end)

T.test ("a tank, a sentry gun, a squad, a mob and a random choice are spawners too", function ()
	local tank = SpawnerOf ("Tank { }")
	T.eq (tank.kind,   "Tank", "kind")
	T.eq (tank.health, 50000,  "a tank's health")
	T.eq (tank.speed,  75,     "its speed")
	T.eq (tank.name,   "Tank", "its name")
	T.eq (tank.skin,   0,      "its skin")
	tank = SpawnerOf ( [[
		Tank
		{
			Health 20000 Speed 60 Name "tankboss" Skin 1 ClassIcon tank_final
			StartingPathTrackNode "boss_path_a1"
			OnKilledOutput { Target boss_dead_relay Action Trigger }
			OnBombDroppedOutput { Target boss_deploy_relay Action Trigger }
		}
	]])
	T.eq (tank.health,                     20000,               "Health")
	T.eq (tank.speed,                      60,                  "Speed")
	T.eq (tank.name,                       "tankboss",          "Name")
	T.eq (tank.skin,                       1,                   "Skin")
	T.eq (tank.classIcon,                  "tank_final",        "ClassIcon")
	T.eq (tank.startingPathTrackNode,      "boss_path_a1",      "StartingPathTrackNode")
	T.eq (tank.onKilledOutput.target,      "boss_dead_relay",   "OnKilledOutput")
	T.eq (tank.onBombDroppedOutput.target, "boss_deploy_relay", "OnBombDroppedOutput")

	local sentry = SpawnerOf ("SentryGun { Level 3 }")
	T.eq (sentry.kind,  "SentryGun", "kind")
	T.eq (sentry.level, 3,           "Level")

	local squad = SpawnerOf ("Squad { FormationSize 200 ShouldPreserveSquad 1 TFBot { Class Heavy } TFBot { Class Medic } TFBot { Class Medic } }")
	T.eq (squad.kind,                "Squad",        "kind")
	T.eq (squad.formationSize,       200,            "FormationSize")
	T.eq (squad.shouldPreserveSquad, true,           "ShouldPreserveSquad")
	T.eq (#squad.members,            3,              "its members, the leader first")
	T.eq (squad.members [1].class,   "heavyweapons", "the leader")
	T.eq (squad.members [3].class,   "medic",        "the last")

	local mob = SpawnerOf ("Mob { Count 12 TFBot { Class Scout } }")
	T.eq (mob.kind,          "Mob",   "kind")
	T.eq (mob.count,         12,      "Count")
	T.eq (mob.spawner.class, "scout", "what it is of")

	local choice = SpawnerOf ("RandomChoice { TFBot { Class Scout } TFBot { Class Pyro } Squad { TFBot { Class Demoman } } }")
	T.eq (choice.kind,              "RandomChoice", "kind")
	T.eq (#choice.choices,          3,              "its choices")
	T.eq (choice.choices [2].class, "pyro",         "in order")
	T.eq (choice.choices [3].kind,  "Squad",        "any spawner")
end)

-- Templates

T.test ("templates: a bot's own fields go over its template's, a template may have one itself", function ()
	local pop = Parse ( [[
		WaveSchedule
		{
			Templates
			{
				T_Soldier { Class Soldier Skill Hard Item "Soldier Hat" Attributes HoldFireUntilFullReload }
				T_Giant_Soldier { Template T_Soldier Health 3800 Scale 1.75 Attributes MiniBoss Name "Giant Soldier" }
			}
			Wave
			{
				WaveSpawn { TFBot { Template t_giant_soldier Health 4200 Item "Another Hat" } }
			}
		}
	]])
	local bot = pop.waves [1].spawns [1].spawner
	T.eq (bot.class,                                    "soldier",                 "the first template's class")
	T.eq (bot.name,                                     "Giant Soldier",           "the second's name")
	T.eq (bot.scale,                                    1.75,                      "the second's scale")
	T.eq (bot.health,                                   4200,                      "its own health over the template's")
	T.eq (bot.attributes.skill,                         "hard",                    "the first's skill")
	T.eq (bot.attributes.flags.HoldFireUntilFullReload, true,                      "the first's flag")
	T.eq (bot.attributes.flags.MiniBoss,                true,                      "the second's")
	T.eq (table.concat (bot.attributes.items, ","),     "Soldier Hat,Another Hat", "items from each")
end)

T.test ("a wave spawn takes a template too", function ()
	local pop = Parse ( [[
		WaveSchedule
		{
			Templates { T_Stream { TotalCount 30 MaxActive 6 Where spawnbot TFBot { Class Scout } } }
			Wave { WaveSpawn { Template T_Stream MaxActive 10 } }
		}
	]])
	local spawn = pop.waves [1].spawns [1]
	T.eq (spawn.totalCount,    30,         "the template's")
	T.eq (spawn.maxActive,     10,         "its own over it")
	T.eq (spawn.where [1],     "spawnbot", "the template's place")
	T.eq (spawn.spawner.class, "scout",    "the template's spawner")
end)

T.test ("a base file's templates are the file's too, the file's own of a name winning", function ()
	local asked = {}
	local function Read (name)
		asked [#asked + 1] = name
		return [[
			WaveSchedule
			{
				Templates
				{
					T_Scout { Class Scout Health 100 }
					T_Pyro { Class Pyro Health 100 }
				}
			}
		]]
	end
	local pop = Parse ( [[
		#base robot_standard.pop
		WaveSchedule
		{
			Templates { T_Pyro { Class Pyro Health 900 } }
			Wave
			{
				WaveSpawn { TFBot { Template T_Scout } }
				WaveSpawn { TFBot { Template T_Pyro } }
			}
		}
	]], Read)
	T.eq (asked [1],                               "robot_standard.pop", "the base asked for by name")
	T.eq (pop.waves [1].spawns [1].spawner.health, 100,                  "the base's template")
	T.eq (pop.waves [1].spawns [2].spawner.health, 900,                  "the file's own wins")
end)

-- Missions

T.test ("a mission has its objective, its waves, its cooldowns and its spawner", function ()
	local pop = Parse ( [[
		WaveSchedule
		{
			Mission
			{
				Objective DestroySentries
				InitialCooldown 5
				Where spawnbot
				BeginAtWave 2
				RunForThisManyWaves 3
				CooldownTime 35
				DesiredCount 2
				TFBot { Template T_Buster }
			}
			Mission { Objective Sniper TFBot { Class Sniper } }
			Templates { T_Buster { Class Demoman Name "Sentry Buster" } }
		}
	]])
	T.eq (#pop.missions, 2, "both")
	local mission = pop.missions [1]
	T.eq (mission.objective,       "DestroySentries", "Objective")
	T.eq (mission.initialCooldown, 5,                 "InitialCooldown")
	T.eq (mission.cooldownTime,    35,                "CooldownTime")
	T.eq (mission.beginAtWave,     2,                 "BeginAtWave")
	T.eq (mission.endBeforeWave,   5,                 "runs waves 2 to 4")
	T.eq (mission.desiredCount,    2,                 "DesiredCount")
	T.eq (mission.where [1],       "spawnbot",        "Where")
	T.eq (mission.spawner.name,    "Sentry Buster",   "its spawner, a template defined after it")
	local sniper = pop.missions [2]
	T.eq (sniper.objective,       "Sniper", "Objective")
	T.eq (sniper.beginAtWave,     1,        "from the first wave")
	T.eq (sniper.endBeforeWave,   nil,      "to the last")
	T.eq (sniper.initialCooldown, 0,        "InitialCooldown")
	T.eq (sniper.desiredCount,    0,        "DesiredCount")
end)

-- What is refused

T.test ("a popfile that is not a schedule in braces is refused, saying where", function ()
	Has (ErrorOf (""),                                  "no schedule")
	Has (ErrorOf ("WaveSchedule"),                      "line 1")
	Has (ErrorOf ("WaveSchedule {\n Wave {\n"),         "never closed")
	Has (ErrorOf ("WaveSchedule { } }"),                "}")
	Has (ErrorOf ("WaveSchedule { StartingCurrency }"), "StartingCurrency")
	-- a quote never closed runs to the file's end, as foundation's reader has it
	Has (ErrorOf ("WaveSchedule { Name \"unclosed }"), "never closed")
end)

T.test ("a key TF2 warns of and reads past is a warning, naming it and where it is", function ()
	local function Warned (text, ...)
		local pop = Parse (text)
		T.eq (#pop.warnings, 1, text)
		for _, part in ipairs ({ ... }) do Has (pop.warnings [1], part, text) end
		return pop
	end
	Warned ("WaveSchedule { Wavee { } }", "Wavee")
	Warned ("WaveSchedule { Wave { } Wave { Bogus 1 } }", "Wave 2", "Bogus")
	local pop = Warned (InWaveSpawn ("TFBot { Class Scout } Bogus 1"), "WaveSpawn 1", "Bogus")
	T.eq (pop.waves [1].spawns [1].spawner.class, "scout", "the rest of the wave spawn is read")
	Warned ("WaveSchedule { Mission { Objective Spy Bogus 1 TFBot { Class Spy } } }", "Mission 1",    "Bogus")
	Warned (InWaveSpawn ("Squad { Bogus 1 TFBot { Class Scout } }"),                  "Squad",        "Bogus")
	Warned (InWaveSpawn ("RandomChoice { Bogus 1 TFBot { Class Scout } }"),           "RandomChoice", "Bogus")
	T.eq (#Parse (InWaveSpawn ("TFBot { Class Scout }")).warnings, 0, "a clean file has none")
end)

T.test ("a key a bot, a tank or an event does not know is refused, as TF2 fails the file", function ()
	Has (ErrorOf (InWaveSpawn ("TFBot { Class Scout Bogus 1 }")),                     "TFBot")
	Has (ErrorOf (InWaveSpawn ("Tank { Bogus 1 }")),                                  "Tank")
	Has (ErrorOf (InWaveSpawn ("StartWaveOutput { Bogus 1 } TFBot { Class Scout }")), "StartWaveOutput")
end)

T.test ("a number is read as C reads one: its leading digits, 0 where there are none", function ()
	local function Spawn (text) return Parse (InWaveSpawn (text .. " TFBot { Class Scout }")).waves [1].spawns [1] end
	T.eq (Spawn ("WaitBeforeStarting 10s").waitBeforeStarting, 10, "Valve's own mvm_mannhattan_advanced1")
	T.eq (Spawn ("WaitBeforeStarting 10//25").waitBeforeStarting, 10)
	T.eq (Spawn ("WaitBeforeStarting 2.5").waitBeforeStarting,    2.5)
	T.eq (Spawn ("WaitBeforeStarting -.5").waitBeforeStarting,    -0.5)
	T.eq (Spawn ("WaitBeforeStarting soon").waitBeforeStarting,   0)
	T.eq (Spawn ("TotalCount 2.5").totalCount, 2, "a whole number stops at the point")
	T.eq (Spawn ("TotalCount -3x").totalCount,                               -3)
	T.eq (Parse ("WaveSchedule { StartingCurrency lots }").startingCurrency, 0)
end)

T.test ("a value that is not what its key takes is refused", function ()
	Has (ErrorOf ("WaveSchedule { StartingCurrency { } }"),                              "StartingCurrency")
	Has (ErrorOf ("WaveSchedule { Wave 1 }"),                                            "Wave")
	Has (ErrorOf (InWaveSpawn ("RandomSpawn maybe TFBot { Class Scout }")),              "RandomSpawn")
	Has (ErrorOf (InWaveSpawn ("TFBot { Class Robot }")),                                "Robot")
	Has (ErrorOf (InWaveSpawn ("TFBot { Class Scout Skill Godlike }")),                  "Godlike")
	Has (ErrorOf (InWaveSpawn ("TFBot { Class Scout Attributes Flying }")),              "Flying")
	Has (ErrorOf (InWaveSpawn ("TFBot { Class Scout WeaponRestrictions None }")),        "None")
	Has (ErrorOf (InWaveSpawn ("TFBot { Class Scout BehaviorModifiers Sneak }")),        "Sneak")
	Has (ErrorOf ("WaveSchedule { Mission { Objective Dance TFBot { Class Scout } } }"), "Dance")
end)

T.test ("a wave spawn may have no spawner, and of two keeps the last; a mission needs one", function ()
	local pop = Parse (InWaveSpawn ("TotalCount 3 WaitBeforeStarting 5"))
	T.eq (pop.waves [1].spawns [1].spawner, nil, "a timer for its outputs, as maps use one")
	T.eq (#pop.warnings, 0)
	pop = Parse (InWaveSpawn ("TFBot { Class Scout } Tank { }"))
	T.eq (pop.waves [1].spawns [1].spawner.kind, "Tank")
	Has (pop.warnings [1],                                             "spawner")
	Has (ErrorOf (InWaveSpawn ("TFBot { Health 5 }")),                 "Class")
	Has (ErrorOf ("WaveSchedule { Mission { Objective Spy } }"),       "spawner")
	Has (ErrorOf ("WaveSchedule { Mission { TFBot { Class Spy } } }"), "Objective")
	Has (ErrorOf (InWaveSpawn ("Mob { Count 3 }")),                    "spawner")
	Has (ErrorOf (InWaveSpawn ("Squad { }")),                          "Squad")
	Has (ErrorOf (InWaveSpawn ("RandomChoice { }")),                   "RandomChoice")
end)

T.test ("what a base file holds beside its templates is a warning, its templates taken", function ()
	local base = "WaveSchedule { PointTemplates { } Templates { T_Big { Class Heavy Health 5000 } } }"
	local pop = Parse ("#base custom.pop\n" .. InWaveSpawn ("TFBot { Template T_Big }"), function () return base end)
	T.eq (pop.waves [1].spawns [1].spawner.health, 5000)
	Has (pop.warnings [1], "custom.pop")
	Has (pop.warnings [1], "PointTemplates")
end)

T.test ("a template that is not defined, or is its own template, is refused", function ()
	Has (ErrorOf (InWaveSpawn ("TFBot { Template T_Missing }")), "T_Missing")
	Has (ErrorOf ( [[
		WaveSchedule
		{
			Templates { T_A { Template T_B Class Scout } T_B { Template T_A } }
			Wave { WaveSpawn { TFBot { Template T_A } } }
		}
	]]), "its own template")
end)

T.test ("TF2's populators the gamemode has none of are refused as not implemented", function ()
	Has (ErrorOf ("WaveSchedule { RandomPlacement { Count 3 TFBot { Class Scout } } }"), "not implemented")
	Has (ErrorOf ("WaveSchedule { PeriodicSpawn { TFBot { Class Scout } } }"),           "not implemented")
end)

T.test ("every refusal is a popfile's, told apart from a bug of the reader's", function ()
	local err = ErrorOf ("WaveSchedule { Wave 1 }")
	T.eq (Popfile.IsRefusal (err),                  true,  "a refusal")
	T.eq (Popfile.IsRefusal ("attempt to index x"), false, "a bug")
end)

T.test ("a Mob of none is refused: it would spawn nothing for ever", function ()
	Has (ErrorOf (InWaveSpawn ("Mob { TFBot { Class Scout } }")),         "a Mob needs a Count of 1 or more")
	Has (ErrorOf (InWaveSpawn ("Mob { Count 0 TFBot { Class Scout } }")), "a Mob needs a Count of 1 or more")
end)

T.test ("a base file there is none of is the popfile's fault", function ()
	local err = ErrorOf ("#base missing.pop\nWaveSchedule { }", function () return nil end)
	Has (err, "missing.pop", "names the file")
	T.eq (Popfile.IsRefusal (err), true)
end)

T.finish ()
