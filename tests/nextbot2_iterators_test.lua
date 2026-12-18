-- The iterators on NextBot2's collections, after GMod's player.Iterator and ents.Iterator:
-- nextbot2.npc.Iterator, nextbot2.player.Iterator and nextbot2.Iterator, each for i, value in X () do,
-- ipairs over an array kept until its set changes, so a loop builds no table. The NPCs are
-- nextbot2.npc (base_nextbot2's, a weak set kept by its Add and Remove), the bot players those
-- NextBot2 drives (those player.GetNextBots lists); nextbot2.Iterator walks both, the NPCs first.
-- The hooks OnEntityCreated and EntityRemoved drop what is kept. Over fakes.
local T = dofile ("tests/harness.lua")
local Player = nextbot2.player
local Bots = nextbot2.npc

local HOOK_ID = "nextbot2/npc/stale-list"

local CLASS = "test_iterators"
Player.Register (CLASS,
	{
		Initialize = function () end,
		OnRemove = function () end,
		UpdateMove = function () end,
		Think = function () end,
		BodyUpdate = function () end
	}
)

local services = { hooks = {} }
services.Engine = { Insert = function () end, DispatchVInputs = function () end, ComputePath = function () end }
function services.CreateBot () return nil end
function services.Now () return 0 end
function services.Angle () return {} end
function services.RunConCommand () return false end
function services.AddHook (name, _, fn) services.hooks [name] = fn end
Player.Install (services)

local function Hook (event) return T.Hooks [event] [HOOK_ID] end

-- Every NPC and bot player of an earlier test gone.
local function Empty ()
	for _, bot in ipairs (Player.Driven ()) do services.hooks.EntityRemoved (bot) end
	for npc in pairs (Bots) do Bots:Remove (npc) end
end

local function NPC (name)
	local npc = { name = name }
	Bots:Add (npc)
	return npc
end

local function Bot (name)
	local ply = { name = name }
	Player.Attach (ply, CLASS)
	return ply
end

-- What a loop over the iterator walks, as names in order, and the indices it was handed.
local function Walk (iterator)
	local names, indices = {}, {}
	for i, value in iterator () do
		names [#names + 1] = value.name
		indices [#indices + 1] = i
	end
	return table.concat (names, " "), table.concat (indices, " ")
end

local function Sorted (iterator)
	local names = {}
	for _, value in iterator () do names [#names + 1] = value.name end
	table.sort (names)
	return table.concat (names, " ")
end

-- The array an iterator walks: GMod's are ipairs over it.
local function Array (iterator) return select (2, iterator ()) end

T.test ("the NPCs are the collection nextbot2.npc, whose Add, Remove and Iterator it publishes", function ()
	T.eq (type (Bots),                      "table",    "nextbot2.npc")
	T.eq (type (Bots.Add),                  "function", "Add")
	T.eq (type (Bots.Remove),               "function", "Remove")
	T.eq (type (Bots.Iterator),             "function", "Iterator")
	T.eq (type (Player.Iterator),           "function", "nextbot2.player.Iterator")
	T.eq (type (nextbot2.Iterator),         "function", "nextbot2.Iterator, both")
	T.eq (rawget (nextbot2, "bots"),        nil,        "no nextbot2.bots")
	T.eq (rawget (nextbot2, "NPCIterator"), nil,        "no nextbot2.NPCIterator")
	T.eq (rawget (nextbot2, "BotIterator"), nil,        "no nextbot2.BotIterator")
end)

T.test ("the hooks that drop what is kept are added", function ()
	T.eq (type (Hook ("OnEntityCreated")), "function", "OnEntityCreated")
	T.eq (type (Hook ("EntityRemoved")),   "function", "EntityRemoved")
end)

T.test ("with none, each walks nothing", function ()
	Empty ()
	T.eq (Walk (nextbot2.npc.Iterator),    "", "no NPC")
	T.eq (Walk (nextbot2.player.Iterator), "", "no bot player")
	T.eq (Walk (nextbot2.Iterator),        "", "neither")
end)

T.test ("each walks its set, its index and its value, and Iterator the NPCs before the bots", function ()
	Empty ()
	local a, b = NPC ("npcA"), NPC ("npcB")
	local x = Bot ("botX")
	T.eq (Sorted (nextbot2.npc.Iterator),  "npcA npcB", "the NPCs")
	T.eq (Walk (nextbot2.player.Iterator), "botX",      "the bot players")
	local names, indices = Walk (nextbot2.Iterator)
	T.eq (names:match ("botX$") ~= nil, true,    "the bots after the NPCs: " .. names)
	T.eq (indices,                      "1 2 3", "indexed from 1")
	Empty ()
end)

T.test ("a loop builds no table: the same array while nothing changed", function ()
	Empty ()
	NPC ("npcA")
	Bot ("botX")
	for _, iterator in ipairs ({ nextbot2.npc.Iterator, nextbot2.player.Iterator, nextbot2.Iterator }) do
		T.eq (Array (iterator) == Array (iterator), true, "kept")
	end
	T.eq (Array (nextbot2.npc.Iterator) == Array (nextbot2.npc.Iterator), true, "an empty one kept too")
	Empty ()
end)

T.test ("a set changed between two loops is seen by the second", function ()
	Empty ()
	NPC ("npcA")
	local npcs, bots, both = Array (nextbot2.npc.Iterator), Array (nextbot2.player.Iterator), Array (nextbot2.Iterator)
	NPC ("npcB")
	T.eq (Sorted (nextbot2.npc.Iterator),           "npcA npcB", "an NPC added")
	T.eq (Array (nextbot2.npc.Iterator) ~= npcs,    true,        "a new array")
	T.eq (Array (nextbot2.player.Iterator) == bots, true,        "the bots' kept")
	Bot ("botX")
	T.eq (Walk (nextbot2.player.Iterator),   "botX",           "a bot player attached")
	T.eq (Sorted (nextbot2.Iterator),        "botX npcA npcB", "both")
	T.eq (Array (nextbot2.Iterator) ~= both, true,             "both's new")
	Empty ()
end)

T.test ("a removed entity is not handed out", function ()
	Empty ()
	local a, b = NPC ("npcA"), NPC ("npcB")
	local x, y = Bot ("botX"), Bot ("botY")
	Walk (nextbot2.Iterator)
	Bots:Remove (a)
	T.eq (Sorted (nextbot2.npc.Iterator), "npcB", "removed by its own Remove")
	Hook ("EntityRemoved") (b)
	T.eq (Sorted (nextbot2.npc.Iterator), "",  "removed with no Remove: the hook takes it from the set")
	T.eq (rawget (Bots, b),               nil, "out of the set")
	services.hooks.EntityRemoved (x)
	T.eq (Walk (nextbot2.player.Iterator), "botY", "a bot player removed")
	T.eq (Sorted (nextbot2.Iterator),      "botY", "from both")
	Empty ()
end)

T.test ("an entity made drops what is kept", function ()
	Empty ()
	NPC ("npcA")
	local npcs, both = Array (nextbot2.npc.Iterator), Array (nextbot2.Iterator)
	Hook ("OnEntityCreated") ({ name = "prop" })
	T.eq (Array (nextbot2.npc.Iterator) ~= npcs, true,   "built again")
	T.eq (Array (nextbot2.Iterator) ~= both,     true,   "both too")
	T.eq (Sorted (nextbot2.npc.Iterator),        "npcA", "the same NPCs")
	Empty ()
end)

T.test ("Driven is the array nextbot2.player.Iterator walks, the bot players NextBot2 drives", function ()
	Empty ()
	local x = Bot ("botX")
	T.eq (Player.Driven () == Player.Driven (),                 true, "kept")
	T.eq (Array (nextbot2.player.Iterator) == Player.Driven (), true, "the same array")
	T.eq (Player.Driven () [1],                                 x,    "the bot")
	Empty ()
end)

T.test ("the set keeps ACTIVE_TARGET, its methods and its iterator out of its keys", function ()
	Empty ()
	NPC ("npcA")
	local keys = 0
	for _ in pairs (Bots) do keys = keys + 1 end
	T.eq (keys,               1,  "one NPC, one key")
	T.eq (Bots.ACTIVE_TARGET, 32, "read through its metatable")
	Empty ()
end)

T.finish ()
