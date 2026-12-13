-- game_mvm's waves' model: a popfile's waves run over a clock the caller passes in, as
-- TF2's CWave and CWaveSpawnPopulator run them (tf_populators.cpp), with the invader slots
-- (players, human or bot) its spawns are issued to.
local T = dofile ("tests/harness.lua")
local S = "addons/sandcastle/gamemodes/sandcastle/gamemode/"
dofile (S .. "includes/modules/popfile.lua")
local Popfile = popfile
local KeyValues = keyvalues

-- The model is game_mvm's own (GAME.Population), taken from the game as the server loads it.
local function GameOf (path)
	local game
	local env = setmetatable (
		{
			SERVER = true,
			FCVAR_REPLICATED = 0,
			FCVAR_NOTIFY = 0,
			CreateConVar = function () return {} end,
			hook = { Add = function () end },
			game_manager = { RegisterClass = function (_, tab) game = tab end }
		}, { __index = _G })
	setfenv (assert (loadfile (path)), env) ()
	return game
end
local Population = GameOf (S .. "gamerules/game_mvm.lua").Population

local function NoBase (name) error ("no base file expected: " .. name) end

-- The first of a range: a random source that always draws low, unless a test gives its own.
local function Low (low) return low end

-- A model of the schedule's body, with count slots joined: "s1", "s2"...
local function Model (body, count, random)
	local population = Popfile.Parse ("WaveSchedule { " .. body .. " }", NoBase, KeyValues.Tree)
	local model = Population.New (population, random or Low)
	for i = 1, count or 0 do model:Join ("s" .. i) end
	return model
end

-- A report's spawns on a line: "id:slot:name", a spawn with no slot "id:-:name".
local function Spawns (report)
	local out = {}
	for i, order in ipairs (report.spawns) do
		out [i] = order.id .. ":" .. (order.slot or "-") .. ":" .. order.spawner.name
	end
	return table.concat (out, " ")
end

local function Targets (report)
	local out = {}
	for i, output in ipairs (report.outputs) do out [i] = output.target end
	return table.concat (out, " ")
end

local function Culled (list)
	local out = {}
	for i, gone in ipairs (list) do out [i] = gone.id .. ":" .. (gone.slot or "-") end
	return table.concat (out, " ")
end

-- Advance at each time in turn, the spawns of all of them on one line.
local function Run (model, ...)
	local out = {}
	for _, now in ipairs ({ ... }) do
		local line = Spawns (model:Advance (now))
		if line ~= "" then out [#out + 1] = now .. "=" .. line end
	end
	return table.concat (out, " | ")
end

local ONE = "Wave { WaveSpawn { TotalCount 2 TFBot { Class Scout } } }"

-- The schedule

T.test ("a schedule waits between waves until a wave is begun", function ()
	local model = Model (ONE, 4)
	T.eq (model:State (),             Population.BETWEEN, "before the first wave")
	T.eq (model:Wave (),              1,                  "the wave to come")
	T.eq (Spawns (model:Advance (0)), "",                 "nothing spawns between waves")
	model:Begin (0)
	T.eq (model:State (),                Population.RUNNING, "begun")
	T.eq (pcall (model.Begin, model, 0), false,              "a wave running is not begun again")
end)

T.test ("a schedule with no waves is over as it is made", function ()
	local model = Model ("", 1)
	T.eq (model:State (),                Population.OVER, "nothing to run")
	T.eq (pcall (model.Begin, model, 0), false,           "and nothing to begin")
end)

T.test ("a wave's outputs: init between waves, once; start as it begins; done as it ends", function ()
	local model = Model ( [[
		Wave
		{
			InitWaveOutput { Target init Action Trigger }
			StartWaveOutput { Target start Action Trigger }
			DoneOutput { Target done Action Trigger }
			Sound wave.wav
			WaveSpawn { TotalCount 1 TFBot { Class Scout } }
		}
		Wave { InitWaveOutput { Target init2 Action Trigger } WaveSpawn { TotalCount 1 TFBot { Class Scout } } }
	]], 1)
	T.eq (Targets (model:Advance (0)), "init", "init, between waves")
	T.eq (Targets (model:Advance (1)), "",     "once")
	model:Begin (1)
	local report = model:Advance (1)
	T.eq (Targets (report),                  "start",      "start")
	T.eq (table.concat (report.sounds, " "), "wave.wav",   "and its sound")
	T.eq (Spawns (report),                   "1:s1:Scout", "the spawn of the same moment")
	T.eq (model:Died (1),                    true,         "its death")
	report = model:Advance (2)
	T.eq (Targets (report),            "done",             "done")
	T.eq (report.waveDone,             1,                  "the wave that ended")
	T.eq (report.over,                 false,              "more to come")
	T.eq (model:State (),              Population.BETWEEN, "between waves again")
	T.eq (model:Wave (),               2,                  "the next wave")
	T.eq (Targets (model:Advance (3)), "init2",            "the next wave's init")
end)

T.test ("the schedule is over when its last wave ends", function ()
	local model = Model (ONE, 2)
	model:Begin (0)
	T.eq (Run (model, 0, 0), "0=1:s1:Scout | 0=2:s2:Scout", "both spawn")
	model:Died (1)
	T.eq (model:Advance (1).waveDone, nil, "one still alive")
	model:Died (2)
	local report = model:Advance (2)
	T.eq (report.waveDone,            1,               "the wave ended")
	T.eq (report.over,                true,            "and the schedule with it")
	T.eq (model:State (),             Population.OVER, "over")
	T.eq (Spawns (model:Advance (3)), "",              "nothing more")
end)

-- A wave spawn's pace

T.test ("a wave spawn waits WaitBeforeStarting, then spawns a group every WaitBetweenSpawns", function ()
	local model = Model ( [[
		Wave { WaveSpawn { TotalCount 4 SpawnCount 2 WaitBeforeStarting 5 WaitBetweenSpawns 3 TFBot { Class Scout } } }
	]], 8)
	model:Begin (10)
	T.eq (Run (model, 10, 14.9, 15, 16, 17.9, 18, 19), "15=1:s1:Scout 2:s2:Scout | 18=3:s3:Scout 4:s4:Scout", "its pace")
end)

T.test ("a wave spawn spawns one group an advance", function ()
	local model = Model ("Wave { WaveSpawn { TotalCount 3 TFBot { Class Scout } } }", 8)
	model:Begin (0)
	T.eq (Run (model, 0, 0, 0, 0), "0=1:s1:Scout | 0=2:s2:Scout | 0=3:s3:Scout", "one a call, to its total")
end)

T.test ("no more than MaxActive are alive at once, and a group needs room for all of it", function ()
	local model = Model ("Wave { WaveSpawn { TotalCount 6 MaxActive 3 SpawnCount 2 TFBot { Class Scout } } }", 8)
	model:Begin (0)
	T.eq (Run (model, 0, 1), "0=1:s1:Scout 2:s2:Scout", "a second group of 2 has no room under 3")
	model:Died (1)
	T.eq (Run (model, 2), "2=3:s3:Scout 4:s4:Scout", "room again")
end)

T.test ("WaitBetweenSpawnsAfterDeath counts from the death of the whole group", function ()
	local model = Model ( [[
		Wave { WaveSpawn { TotalCount 4 SpawnCount 2 WaitBetweenSpawnsAfterDeath 5 TFBot { Class Scout } } }
	]], 8)
	model:Begin (0)
	T.eq (Run (model, 0, 10), "0=1:s1:Scout 2:s2:Scout", "nothing while the group lives")
	model:Died (1)
	T.eq (Run (model, 20), "", "one of it still alive")
	model:Died (2)
	T.eq (Run (model, 30, 34, 35), "35=3:s3:Scout 4:s4:Scout", "5 seconds from when its death was seen")
end)

T.test ("a wave spawn's outputs and sounds: start, first spawn, last spawn, done", function ()
	local model = Model ( [[
		Wave
		{
			WaveSpawn
			{
				TotalCount 1 WaitBeforeStarting 2
				StartWaveOutput { Target start Action Trigger } StartWaveWarningSound start.wav
				FirstSpawnOutput { Target first Action Trigger } FirstSpawnWarningSound first.wav
				LastSpawnOutput { Target last Action Trigger } LastSpawnWarningSound last.wav
				DoneOutput { Target done Action Trigger } DoneWarningSound done.wav
				TFBot { Class Scout }
			}
		}
	]], 1)
	model:Begin (0)
	local report = model:Advance (0)
	T.eq (Targets (report),                  "start",     "as the wave begins")
	T.eq (table.concat (report.sounds, " "), "start.wav", "its sound")
	report = model:Advance (2)
	T.eq (Targets (report),                  "first last",         "the first spawn, which is the last")
	T.eq (table.concat (report.sounds, " "), "first.wav last.wav", "their sounds")
	model:Died (1)
	report = model:Advance (3)
	T.eq (Targets (report),                  "done",     "all dead")
	T.eq (table.concat (report.sounds, " "), "done.wav", "its sound")
end)

-- Wave spawns waiting on others

T.test ("WaitForAllSpawned holds a wave spawn until the named one has spawned its all", function ()
	local model = Model ( [[
		Wave
		{
			WaveSpawn { Name first TotalCount 2 WaitBetweenSpawns 5 TFBot { Class Scout } }
			WaveSpawn { WaitForAllSpawned FIRST WaitBeforeStarting 1 TotalCount 1 TFBot { Class Sniper } }
		}
	]], 8)
	model:Begin (0)
	T.eq (Run (model, 0, 4, 5, 5.5, 6), "0=1:s1:Scout | 5=2:s2:Scout | 6=3:s3:Sniper", "its own wait counts from then")
end)

T.test ("WaitForAllDead holds a wave spawn until the named one's are all dead", function ()
	local model = Model ( [[
		Wave
		{
			WaveSpawn { Name first TotalCount 1 TFBot { Class Scout } }
			WaveSpawn { WaitForAllDead first TotalCount 1 TFBot { Class Sniper } }
		}
	]], 8)
	model:Begin (0)
	T.eq (Run (model, 0, 1), "0=1:s1:Scout", "the first alone")
	model:Died (1)
	T.eq (Run (model, 2, 3), "2=2:s2:Sniper", "as the first is seen done")
end)

-- Spawners

T.test ("a squad spawns whole, its members marked with their squad and leader", function ()
	local model = Model ( [[
		Wave
		{
			WaveSpawn { TotalCount 6 SpawnCount 3 Squad { TFBot { Class Heavy } TFBot { Class Medic } TFBot { Class Medic } } }
		}
	]], 8)
	model:Begin (0)
	local first = model:Advance (0)
	T.eq (Spawns (first),          "1:s1:Heavy 2:s2:Medic 3:s3:Medic", "the squad")
	T.eq (first.spawns [1].leader, 1,                                  "the leader leads itself")
	T.eq (first.spawns [3].leader, 1,                                  "and the others")
	local second = model:Advance (0)
	T.eq (second.spawns [2].leader,                          4,    "a second squad's own leader")
	T.eq (first.spawns [1].squad ~= second.spawns [1].squad, true, "and its own number")
end)

T.test ("a mob is count of its spawner, a random choice one drawn by the source handed in", function ()
	local model = Model ("Wave { WaveSpawn { TotalCount 3 SpawnCount 3 Mob { Count 3 TFBot { Class Scout } } } }", 8)
	model:Begin (0)
	T.eq (Spawns (model:Advance (0)), "1:s1:Scout 2:s2:Scout 3:s3:Scout", "a mob")
	local draws = { 2, 1 }
	local function Next (low, high)
		T.eq (low .. ".." .. high, "1..2", "drawn over the choices")
		return table.remove (draws, 1)
	end
	local choice = "RandomChoice { TFBot { Class Scout } TFBot { Class Pyro } }"
	model = Model ("Wave { WaveSpawn { TotalCount 2 " .. choice .. " } }", 8, Next)
	model:Begin (0)
	T.eq (Run (model, 0, 0), "0=1:s1:Pyro | 0=2:s2:Scout", "as drawn")
end)

T.test ("a tank takes no slot, and is alive until its death is told", function ()
	local model = Model ("Wave { WaveSpawn { TotalCount 1 Tank { Health 1000 } } }", 0)
	model:Begin (0)
	local report = model:Advance (0)
	T.eq (Spawns (report),                  "1:-:Tank", "with no slot joined")
	T.eq (report.spawns [1].spawner.health, 1000,       "the popfile's own")
	T.eq (model:Advance (1).waveDone,       nil,        "alive")
	model:Died (1)
	T.eq (model:Advance (2).waveDone, 1, "dead")
end)

T.test ("an order carries its wave spawn, for where it spawns", function ()
	local model = Model ("Wave { WaveSpawn { Where spawnbot TotalCount 1 TFBot { Class Scout } } }", 1)
	model:Begin (0)
	T.eq (model:Advance (0).spawns [1].spawn.where [1], "spawnbot", "its Where")
end)

-- Invader slots

T.test ("spawns go to the slots waiting, in the order they joined or were freed", function ()
	local model = Model ("Wave { WaveSpawn { TotalCount 5 MaxActive 2 TFBot { Class Scout } } }", 3)
	model:Begin (0)
	T.eq (Run (model, 0, 0), "0=1:s1:Scout | 0=2:s2:Scout", "the first to join")
	model:Died (1)
	T.eq (Run (model, 1), "1=3:s3:Scout", "the one who has waited longest, not the one just freed")
	model:Died (2)
	model:Died (3)
	T.eq (Run (model, 2, 2), "2=4:s1:Scout | 2=5:s2:Scout", "then in the order they died")
end)

T.test ("a wave spawn waits for slots, and a group waiting holds them from the spawns after it", function ()
	local model = Model ( [[
		Wave
		{
			WaveSpawn { TotalCount 2 SpawnCount 2 TFBot { Class Heavy } }
			WaveSpawn { TotalCount 4 TFBot { Class Scout } }
		}
	]], 1)
	model:Begin (0)
	T.eq (Run (model, 0, 1), "", "the one slot is held for the group of 2")
	T.eq (model:Waiting (),  1,  "waiting")
	model:Join ("late")
	T.eq (Run (model, 2, 3), "2=1:s1:Heavy 2:late:Heavy", "the group, whole")
	model:Died (1)
	T.eq (Run (model, 4), "4=3:s1:Scout", "then the spawn after it")
end)

T.test ("a slot that leaves holding a spawn has died; one waiting is out of the queue", function ()
	local model = Model ("Wave { WaveSpawn { TotalCount 2 MaxActive 1 TFBot { Class Scout } } }", 2)
	model:Begin (0)
	T.eq (Run (model, 0), "0=1:s1:Scout", "s1 spawns")
	model:Leave ("s1")
	model:Leave ("s2")
	T.eq (model:Waiting (), 0, "neither waits")
	model:Join ("s3")
	T.eq (Run (model, 1),                   "1=2:s3:Scout", "its place is free for another")
	T.eq (pcall (model.Join, model, "s3"),  false,          "a slot joins once")
	T.eq (pcall (model.Leave, model, "s9"), false,          "and only one that joined leaves")
end)

T.test ("a death told of no living invader is answered false", function ()
	local model = Model (ONE, 2)
	model:Begin (0)
	model:Advance (0)
	T.eq (model:Died (1), true,  "alive")
	T.eq (model:Died (1), false, "already dead")
	T.eq (model:Died (7), false, "never issued")
end)

-- Support, and a wave's end

T.test ("a wave ends when its spawns that are not support are done, the rest culled", function ()
	local model = Model ( [[
		Wave
		{
			DoneOutput { Target wavedone Action Trigger }
			WaveSpawn { TotalCount 1 TFBot { Class Scout } }
			WaveSpawn
			{
				Support 1 TotalCount 1 WaitBetweenSpawns 1
				LastSpawnOutput { Target supportlast Action Trigger } DoneOutput { Target supportdone Action Trigger }
				TFBot { Class Sniper }
			}
			WaveSpawn { Support 1 WaitBeforeStarting 99 DoneOutput { Target latedone Action Trigger } TFBot { Class Spy } }
		}
	]], 4)
	model:Begin (0)
	T.eq (Run (model, 0, 1, 2), "0=1:s1:Scout 2:s2:Sniper | 1=3:s3:Sniper | 2=4:s4:Sniper", "support past its total")
	T.eq (model:Remaining (),   1,                                                          "support is not counted")
	model:Died (2)
	T.eq (model:Remaining (), 1, "nor its deaths")
	model:Died (1)
	T.eq (model:Remaining (), 0, "the scout was")
	local report = model:Advance (2.5)
	T.eq (Culled (report.culled), "3:s3 4:s4",                                 "the support left alive")
	T.eq (Targets (report),       "supportlast supportdone latedone wavedone", "each spawn's end, then the wave's")
	T.eq (report.waveDone,        1,                                           "the wave ended")
	T.eq (model:Waiting (),       4,                                           "every slot waits again")
	T.eq (model:Died (3),         false,                                       "the culled are dead already")
end)

T.test ("limited support spawns its total and no more, and is not counted", function ()
	local model = Model ( [[
		Wave
		{
			WaveSpawn { TotalCount 1 TFBot { Class Scout } }
			WaveSpawn { Support Limited TotalCount 1 TFBot { Class Sniper } }
		}
	]], 4)
	model:Begin (0)
	T.eq (Run (model, 0, 1, 2), "0=1:s1:Scout 2:s2:Sniper", "its one")
	T.eq (model:Remaining (),   1,                          "the scout alone counts")
end)

T.test ("a wave restarted culls its invaders and waits to be begun again", function ()
	local init = "InitWaveOutput { Target init Action Trigger }"
	local model = Model ("Wave { " .. init .. " WaveSpawn { TotalCount 2 TFBot { Class Scout } } }", 2)
	model:Advance (0)
	model:Begin (0)
	model:Advance (0)
	T.eq (Culled (model:Restart ()),   "1:s1",             "the one alive")
	T.eq (model:State (),              Population.BETWEEN, "between waves")
	T.eq (model:Wave (),               1,                  "the same wave")
	T.eq (Targets (model:Advance (1)), "init",             "its init again")
	model:Begin (2)
	T.eq (Run (model, 2, 2),                               "2=2:s2:Scout | 2=3:s1:Scout", "from its beginning")
	T.eq (pcall (model.Restart, model) and model:State (), Population.BETWEEN, "restarted again")
	T.eq (pcall (model.Restart, model),                    false, "a wave not running is not restarted")
end)

-- A place source handing out the places listed, one a call, then none.
local function Places (...)
	local places = { ... }
	return function () return table.remove (places, 1) end
end

T.test ("a wave spawn with nowhere to spawn waits, asked each advance", function ()
	local model = Model ("Wave { WaveSpawn { Where spawnbot TotalCount 1 TFBot { Class Scout } } }", 1)
	model:Begin (0)
	local asked = {}
	local function Nowhere (spawn)
		asked [#asked + 1] = spawn.where [1]
		return nil
	end
	T.eq (Spawns (model:Advance (0, Nowhere)), "",         "nothing spawns")
	T.eq (table.concat (asked, " "),           "spawnbot", "asked of its wave spawn")
	T.eq (model:Waiting (),                    1,          "its slot still waits")
	local report = model:Advance (1, Places ("the gate"))
	T.eq (Spawns (report),         "1:s1:Scout", "a place found")
	T.eq (report.spawns [1].place, "the gate",   "its order the place it was given")
end)

T.test ("a group spawns as far as there are places, the rest when there is room", function ()
	local model = Model ( [[
		Wave
		{
			WaveSpawn { TotalCount 6 SpawnCount 3 Squad { TFBot { Class Heavy } TFBot { Class Medic } TFBot { Class Medic } } }
			WaveSpawn { TotalCount 1 TFBot { Class Scout } }
		}
	]], 4)
	model:Begin (0)
	local first = model:Advance (0, Places ("p1", "p2"))
	T.eq (Spawns (first),         "1:s1:Heavy 2:s2:Medic", "two places, two of the squad")
	T.eq (first.spawns [2].place, "p2",                    "each in its own")
	local second = model:Advance (1, Places ("p3", "p4"))
	T.eq (Spawns (second),          "3:s3:Medic 4:s4:Scout", "the squad's last, before the next wave spawn's")
	T.eq (second.spawns [1].leader, 1,                       "led by its leader, spawned an advance before")
	T.eq (second.spawns [1].squad,  first.spawns [1].squad,  "in its squad")
end)

T.test ("a group partly spawned keeps the slots it lacks from the wave spawns after it", function ()
	local model = Model ( [[
		Wave
		{
			WaveSpawn { Where heavy TotalCount 2 SpawnCount 2 TFBot { Class Heavy } }
			WaveSpawn { Where scout TotalCount 1 TFBot { Class Scout } }
		}
	]], 2)
	model:Begin (0)
	local heavyRoom = 1
	local function Place (spawn)
		if spawn.where [1] == "scout" then return "scout's" end
		if heavyRoom == 0 then return nil end
		heavyRoom = heavyRoom - 1
		return "heavy's"
	end
	T.eq (Spawns (model:Advance (0, Place)), "1:s1:Heavy", "one place for two")
	T.eq (Spawns (model:Advance (1, Place)), "",           "the Scout, with a place, leaves the Heavy's slot")
	heavyRoom = 1
	T.eq (Spawns (model:Advance (2, Place)), "2:s2:Heavy", "the group's rest")
end)

T.test ("what is no player spawns without a place", function ()
	local model = Model ("Wave { WaveSpawn { TotalCount 1 Tank { } } }", 0)
	model:Begin (0)
	T.eq (Spawns (model:Advance (0, Places ())), "1:-:Tank", "a tank needs no spawn point")
end)

T.test ("a wave spawn with no spawner fires its outputs and is done when it comes to spawn", function ()
	local model = Model ( [[
		Wave
		{
			WaveSpawn
			{
				WaitBeforeStarting 5
				StartWaveOutput { Target start Action Trigger }
				DoneOutput { Target done Action Trigger }
			}
			WaveSpawn { TotalCount 1 TFBot { Class Scout } }
		}
	]], 2)
	model:Begin (0)
	local report = model:Advance (0)
	T.eq (Targets (report), "start",      "as it starts")
	T.eq (Spawns (report),  "1:s1:Scout", "the other spawns as ever")
	model:Died (1)
	report = model:Advance (1)
	T.eq (report.waveDone, nil, "the wave waits on its timer")
	report = model:Advance (5)
	T.eq (Targets (report), "done", "done at once, having nothing to spawn")
	T.eq (report.waveDone,  1,      "and the wave with it")
end)

T.finish ()
