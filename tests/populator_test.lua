-- Sandcastle's populator: what stands between the population model and the game. It keeps the
-- model's slots to the invaders the world has, and carries a report out through its world port.
local T = dofile ("tests/harness.lua")
local S = "addons/sandcastle/gamemodes/sandcastle/gamemode/includes/"
local Popfile = dofile (S .. "popfile.lua")
local KeyValues = keyvalues
local Population = dofile (S .. "population.lua")
local Populator = dofile (S .. "populator.lua")

local function NoBase (name) error ("no base file expected: " .. name) end
local function Low (low) return low end

-- A world that records what it is asked to do. invaders: the slots it has; objects: whether it
-- makes what is no player (a tank).
local function World (invaders, objects)
	local world = { invaders = invaders, did = {}, place = "the gate" }
	local function Did (text) world.did [#world.did + 1] = text end
	function world:Invaders () return self.invaders end
	function world:ClaimSpawnPlace () return self.place end
	function world:Spawn (order) Did ("spawn " .. order.slot .. " " .. order.spawner.name .. " at " .. order.place) end
	function world:SpawnObject (order)
		Did ("object " .. order.id .. " " .. order.spawner.name)
		return objects == true
	end
	function world:Fire (output) Did ("fire " .. output.target) end
	function world:Sound (name) Did ("sound " .. name) end
	function world:Kill (slot) Did ("kill " .. slot) end
	function world:Take ()
		local did = table.concat (self.did, ", ")
		self.did = {}
		return did
	end
	return world
end

local function Make (body, world)
	local population = Popfile.Parse ("WaveSchedule { " .. body .. " }", NoBase, KeyValues.Tree)
	return Populator.New (Population.New (population, Low), world)
end

T.test ("a world lacking a method of the port is refused", function ()
	local world = World ({})
	world.Kill = nil
	local ok, err = pcall (Make, "", world)
	T.eq (ok,                                           false, "refused")
	T.eq (tostring (err):find ("Kill", 1, true) ~= nil, true,  "naming it: " .. tostring (err))
end)

T.test ("a report is carried out: spawns, outputs and sounds, in that order", function ()
	local world = World ({ "a", "b" })
	local populator = Make ( [[
		Wave
		{
			StartWaveOutput { Target relay Action Trigger } Sound wave.wav
			WaveSpawn { TotalCount 2 SpawnCount 2 TFBot { Class Scout } }
		}
	]], world)
	populator:Begin (0)
	populator:Think (0)
	T.eq (world:Take (),                      "spawn a Scout at the gate, spawn b Scout at the gate, fire relay, sound wave.wav", "carried out")
	T.eq (populator:Holds ("a").spawner.name, "Scout", "a holds its order")
end)

T.test ("the model's slots follow the world's invaders", function ()
	local world = World ({ "a" })
	local populator = Make ("Wave { WaveSpawn { TotalCount 3 MaxActive 1 TFBot { Class Scout } } }", world)
	populator:Begin (0)
	populator:Think (0)
	T.eq (world:Take (), "spawn a Scout at the gate", "the one invader")
	world.invaders = { "b" }
	populator:Think (1)
	T.eq (world:Take (),         "spawn b Scout at the gate", "a left holding its spawn, so b takes the next")
	T.eq (populator:Holds ("a"), nil,                         "a holds nothing")
end)

T.test ("a death frees the slot for the next spawn; one of no holder is answered false", function ()
	local world = World ({ "a" })
	local populator = Make ("Wave { WaveSpawn { TotalCount 2 MaxActive 1 TFBot { Class Scout } } }", world)
	populator:Begin (0)
	populator:Think (0)
	world:Take ()
	T.eq (populator:Died ("a"), true,  "a held a spawn")
	T.eq (populator:Died ("a"), false, "and holds none now")
	T.eq (populator:Died ("z"), false, "nor does a stranger")
	populator:Think (1)
	T.eq (world:Take (), "spawn a Scout at the gate", "again")
end)

T.test ("the culled are killed and hold nothing, and the report is answered", function ()
	local world = World ({ "a", "b" })
	local populator = Make ( [[
		Wave
		{
			WaveSpawn { TotalCount 1 TFBot { Class Scout } }
			WaveSpawn { Support 1 WaitBetweenSpawns 5 TFBot { Class Sniper } }
		}
	]], world)
	populator:Begin (0)
	populator:Think (0)
	world:Take ()
	populator:Died ("a")
	local report = populator:Think (1)
	T.eq (world:Take (),         "kill b", "the support left alive")
	T.eq (populator:Holds ("b"), nil,      "holds nothing")
	T.eq (report.waveDone,       1,        "the wave ended")
	T.eq (report.over,           true,     "and the schedule")
end)

T.test ("what is no player is the world's to make; one it cannot make is dead at once", function ()
	local world = World ({}, false)
	local populator = Make ("Wave { WaveSpawn { TotalCount 1 Tank { } } }", world)
	populator:Begin (0)
	populator:Think (0)
	T.eq (world:Take (),                "object 1 Tank", "asked of the world")
	T.eq (populator:Think (1).waveDone, 1,               "which made none, so the wave goes on without it")
	world = World ({}, true)
	populator = Make ("Wave { WaveSpawn { TotalCount 1 Tank { } } }", world)
	populator:Begin (0)
	populator:Think (0)
	T.eq (populator:Think (1).waveDone, nil,  "one the world made lives")
	T.eq (populator:ObjectDied (1),     true, "until the world tells its death")
	T.eq (populator:Think (2).waveDone, 1,    "the wave ended")
end)

T.test ("a wave spawn the world has no place for waits", function ()
	local world = World ({ "a" })
	world.place = nil
	local populator = Make ("Wave { WaveSpawn { TotalCount 1 TFBot { Class Scout } } }", world)
	populator:Begin (0)
	populator:Think (0)
	T.eq (world:Take (), "", "nothing spawns")
	world.place = "the yard"
	populator:Think (1)
	T.eq (world:Take (), "spawn a Scout at the yard", "spawned where the world found room")
end)

T.test ("the places claimed in a think are the world's to keep apart, afresh each think", function ()
	local world = World ({ "a", "b", "c" })
	function world:ClaimSpawnPlace (_, taken)
		for _, place in ipairs ({ "p1", "p2" }) do
			if not taken [place] then
				taken [place] = true
				return place
			end
		end
	end
	local populator = Make ("Wave { WaveSpawn { TotalCount 3 SpawnCount 3 MaxActive 3 TFBot { Class Scout } } }", world)
	populator:Begin (0)
	populator:Think (0)
	T.eq (world:Take (), "spawn a Scout at p1, spawn b Scout at p2", "two places, two invaders")
	populator:Think (1)
	T.eq (world:Take (), "spawn c Scout at p1", "the next think claims anew")
end)

T.test ("a wave lost kills its invaders and waits to be begun again", function ()
	local world = World ({ "a" })
	local populator = Make ("Wave { WaveSpawn { TotalCount 2 TFBot { Class Scout } } }", world)
	populator:Begin (0)
	populator:Think (0)
	world:Take ()
	populator:Restart ()
	T.eq (world:Take (),         "kill a",           "killed")
	T.eq (populator:Holds ("a"), nil,                "holds nothing")
	T.eq (populator:State (),    Population.BETWEEN, "between waves")
	T.eq (populator:Wave (),     1,                  "the same wave")
end)

T.finish ()
