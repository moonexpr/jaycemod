-- Every scripted entity takes its keyvalues and answers its inputs one way
-- (.claude/skills/glua-style/references/entity-io.md): KEYVALUES, a table of parsers by lower-case
-- name; OUTPUTS, lower-case names to the names they fire by; ENT:InputX methods and an INPUTS
-- table AcceptInput looks up by lower-case name. A map's I/O is case-free, and GMod keeps an
-- output under the name it is stored by, so a hand-written chain of names gets either wrong.
local T = dofile ("tests/harness.lua")

local ROOTS =
{
	"addons/sandcastle/gamemodes/sandcastle/entities/entities/",
	"addons/sandcastle/gamemodes/wetsands/entities/entities/",
	"addons/nextsoldier/lua/entities/",
	"addons/sandcastle_dev/lua/entities/"
}

-- keeps every keyvalue and every On* output so a map's connections resolve: it can list none
local EXCEPTIONS = { ["addons/sandcastle/gamemodes/sandcastle/entities/entities/ws_stub_point.lua"] = true }

local function Files ()
	local files = {}
	for _, root in ipairs (ROOTS) do
		local list = io.popen ('find "' .. root .. '" -name "*.lua"')
		for path in list:lines () do files [#files + 1] = path end
		list:close ()
	end
	table.sort (files)
	return files
end

local function Read (path)
	local f = assert (io.open (path, "r"))
	local text = f:read ("*a")
	f:close ()
	return text
end

-- What is wrong with a file's I/O, as a list of reasons.
local function Faults (text)
	local faults = {}
	local function Fault (why) faults [#faults + 1] = why end
	if text:find ("function ENT:KeyValue", 1, true) then
		if not text:find ("\nlocal KEYVALUES", 1, true) and not text:find ("\nlocal OUTPUTS", 1, true) then
			Fault ("its keyvalues are not a KEYVALUES table")
		end
		if not text:find ("key = string.lower (key)", 1, true) then Fault ("KeyValue does not lower-case the key") end
	end
	if text:find ("StoreOutput%s*%(%s*key") then Fault ("an output is stored by the map's spelling, not OUTPUTS'") end
	if text:find ("function ENT:AcceptInput", 1, true) then
		if not text:find ("\nlocal INPUTS", 1, true) then Fault ("its inputs are not an INPUTS table") end
		if not text:find ("INPUTS [string.lower (name)]", 1, true) then Fault ("AcceptInput does not look INPUTS up case-free") end
	end
	if text:find ("\nlocal INPUTS", 1, true) and text:find ("=%s*function%s*%(", text:find ("\nlocal INPUTS", 1, true)) then
		local inputs = text:match ("\nlocal INPUTS%s*=%s*(%b{})")
		if inputs and inputs:find ("function", 1, true) then Fault ("INPUTS holds functions, not ENT:InputX methods") end
	end
	if text:find ("ENT%.Inputs%s*=") or text:find ("wsKv", 1, true) or text:find ("function ENT:Key (", 1, true) then
		Fault ("it keeps the old ENT.Inputs, wsKv or ENT:Key")
	end
	return faults
end

T.test ("an entity's keyvalues and inputs go through KEYVALUES, OUTPUTS and INPUTS", function ()
	local wrong = {}
	for _, path in ipairs (Files ()) do
		if not EXCEPTIONS [path] then
			local faults = Faults (Read (path))
			if #faults > 0 then wrong [#wrong + 1] = path .. ": " .. table.concat (faults, "; ") end
		end
	end
	T.eq (table.concat (wrong, "\n"), "", "entities off the pattern")
end)

T.test ("the guard knows the pattern from a chain of names", function ()
	local good = Read ("addons/nextsoldier/lua/entities/info_annotator.lua")
	T.eq (#Faults (good), 0, "info_annotator")
	local chain = 'function ENT:KeyValue (key, value)\n\tif key == "x" then self.x = value end\nend\n' ..
		'function ENT:AcceptInput (name)\n\tif name == "Enable" then return true end\nend\n'
	T.eq (#Faults (chain), 4, "a chain of names")
end)

T.finish ()
