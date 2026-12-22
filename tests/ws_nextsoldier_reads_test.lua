-- What Wetsands reads of NextBot2's and NextSoldier's collections is there: each
-- `nextbot2.<collection>.<name>` or `nextsoldier.<collection>.<name>` its code names (comments
-- aside) is a member the library publishes as it loads, so a module either moves or retires fails
-- here, not as a soldier first lands in game. The binary's engine (nextbot2.engine, set by its
-- module on a server) is left out: the harness has none.
local T = dofile ("tests/harness.lua")

-- the gamemode's code, and beside its entities the soldier's folder and the bot players' classes
local WETSANDS = "addons/sandcastle/gamemodes/wetsands/"
local ROOTS = WETSANDS .. "gamemode " .. WETSANDS .. "entities/soldier " .. WETSANDS .. "entities/nextbots"
local BINARY = { engine = true }
-- what only a client's file publishes, which the harness (a server) never runs: held to the
-- file's own line
local CLIENT_ONLY = { ["nextbot2.debug.menu"] = "addons/nextsoldier/lua/nextbot2/debug/cl_menu.lua" }

-- name -> the first file reading it, of every collection's member named in Wetsands' code
local function Reads ()
	local reads = {}
	local files = io.popen ("find " .. ROOTS .. " -name '*.lua' | sort")
	for path in files:lines () do
		for line in io.lines (path) do
			local code = line:gsub ("%-%-.*$", "")
			for _, library in ipairs ({ "nextbot2", "nextsoldier" }) do
				for collection, name in code:gmatch ("%f[%w_]" .. library .. "%.([%w_]+)%.([%w_]+)") do
					local key = library .. "." .. collection .. "." .. name
					if not BINARY [collection] and not reads [key] then reads [key] = path end
				end
			end
		end
	end
	files:close ()
	return reads
end

T.test ("every member of the libraries' collections Wetsands reads is published", function ()
	local missing = {}
	for key, path in pairs (Reads ()) do
		local library, collection, name = key:match ("([%w_]+)%.([%w_]+)%.([%w_]+)")
		local published = _G [library] [collection]
		if CLIENT_ONLY [key] then
			local source = assert (io.open (CLIENT_ONLY [key])):read ("*a")
			local publishes = source:find (key .. " =", 1, true)
			if not publishes then missing [#missing + 1] = key .. " (" .. path .. ")" end
		elseif type (published) ~= "table" or published [name] == nil then
			missing [#missing + 1] = key .. " (" .. path .. ")"
		end
	end
	table.sort (missing)
	T.eq (table.concat (missing, ", "), "", "read but not published")
end)

T.test ("it finds what it is to check", function ()
	T.eq (Reads () ["nextbot2.locomotion.straight_walk"] ~= nil,   true, "the straight walk the bot players judge theirs by")
	T.eq (Reads () ["nextsoldier.behavior.group_identity"] ~= nil, true, "the legs the war's soldiers stand by")
	T.eq (Reads () ["nextsoldier.behavior.gib_behaviors"] ~= nil,  true, "the legs' port, read from the bot class's folder")
end)

T.finish ()
