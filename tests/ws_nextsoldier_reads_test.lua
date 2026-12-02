-- What Wetsands reads of NextSoldier's collections is there: each `nextsoldier.<collection>.<name>`
-- its code names (comments aside) is a member NextSoldier publishes as it loads, so a module
-- NextSoldier moves or retires fails here, not as a soldier first lands in game. The binary's
-- engine (nextsoldier.engine, set by its module on a server) is left out: the harness has none.
local T = dofile ("tests/harness.lua")

local ROOT = "addons/sandcastle/gamemodes/wetsands/gamemode"
local BINARY = { engine = true }

-- name -> the first file reading it, of every collection's member named in Wetsands' code
local function Reads ()
	local reads = {}
	local files = io.popen ("find " .. ROOT .. " -name '*.lua' | sort")
	for path in files:lines () do
		for line in io.lines (path) do
			local code = line:gsub ("%-%-.*$", "")
			for collection, name in code:gmatch ("nextsoldier%.([%w_]+)%.([%w_]+)") do
				local key = collection .. "." .. name
				if not BINARY [collection] and not reads [key] then reads [key] = path end
			end
		end
	end
	files:close ()
	return reads
end

T.test ("every member of NextSoldier's collections Wetsands reads is published", function ()
	local missing = {}
	for key, path in pairs (Reads ()) do
		local collection, name = key:match ("([%w_]+)%.([%w_]+)")
		local published = nextsoldier [collection]
		if type (published) ~= "table" or published [name] == nil then
			missing [#missing + 1] = "nextsoldier." .. key .. " (" .. path .. ")"
		end
	end
	table.sort (missing)
	T.eq (table.concat (missing, ", "), "", "read but not published")
end)

T.test ("it finds what it is to check", function ()
	T.eq (Reads () ["locomotion.path_delegate"] ~= nil, true, "the path delegate the bot players walk by")
end)

T.finish ()
