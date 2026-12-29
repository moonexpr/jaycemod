-- Entities that own themselves (docs/entity-ownership-plan.md): as each of Wetsands' map entities
-- converts from a thin binding to a feature controller into a folder holding its own state, I/O
-- and engine effects, it is listed here, and this ratchet keeps it from sliding back: its folder
-- and not its old file, no keyvalue kept as raw text for a feature to parse, no input or binding
-- forwarded to its family's feature, and nothing loaded as the file loads (GMod registers every
-- entity file on every map, so a load at top level costs every map the feature's memory). The
-- controllers a family's conversion retires stay gone.
local T = dofile ("tests/harness.lua")

local WETSANDS = "addons/sandcastle/gamemodes/wetsands/entities/entities/"
local SANDCASTLE = "addons/sandcastle/gamemodes/sandcastle/entities/entities/"

-- One line per converted entity of Wetsands': its class, and its family's feature, which it no
-- longer forwards to.
local CONVERTED = {}

-- Controller files a family's conversion retired.
local RETIRED = {}

-- Bindings that load their feature lazily (package W8's), converted or not: by their entities
-- folder and class, whichever shape the entity has.
local LAZY =
{
	{ SANDCASTLE, "func_croc" },
	{ WETSANDS, "halloween_fortune_teller" },
	{ WETSANDS, "tf_point_weapon_mimic" },
	{ WETSANDS, "ent_projectile_pipe" },
	{ WETSANDS, "filter_tf_damaged_by_weapon_in_slot" },
	{ SANDCASTLE, "trigger_add_or_remove_tf_player_attributes" },
	{ WETSANDS, "merasmus" },
	{ SANDCASTLE, "tf_halloween_minigame" },
	{ SANDCASTLE, "tf_logic_minigames" },
	{ SANDCASTLE, "point_stub" }
}

local function Exists (path)
	local file = io.open (path)
	if file then file:close () end
	return file ~= nil
end

local function ReadFile (path)
	local file = assert (io.open (path))
	local text = file:read ("*a")
	file:close ()
	return text
end

-- An entity's files: its own file, or every Lua file in its folder.
local function Files (dir, class)
	local files = {}
	if Exists (dir .. class .. ".lua") then files [1] = dir .. class .. ".lua" end
	local found = io.popen ("find '" .. dir .. class .. "' -name '*.lua' -type f 2>/dev/null | sort")
	for path in found:lines () do files [#files + 1] = path end
	found:close ()
	return files
end

-- Its lines of code, comments left out.
local function Lines (text)
	local lines = {}
	for line in text:gsub ("%-%-%[%[.-%]%]", ""):gmatch ("[^\n]+") do
		local code = line:gsub ("%-%-.*$", "")
		if code:find ("%S") then lines [#lines + 1] = code end
	end
	return lines
end

-- What a binding forwards to a feature by name: an input's (`self.capture:AreaInput (self, "enable",
-- value)`), or a bind to its family's feature (`WS.Feature ("hazards"):BindCroc (self, ...)`, its
-- controller kept in `self.hazards`). The first line doing it, or nil.
local function Forwards (text, feature)
	for _, line in ipairs (Lines (text)) do
		if line:find (":%u%a*Input%s*%(%s*self%s*,%s*\"") then return line end
		local receiver = line:match ("^(.-):Bind%a*%s*%(%s*self")
		if receiver then
			local named = receiver:find ("\"" .. feature .. "\"", 1, true) or receiver:find ("%f[%w_]" .. feature .. "$")
			if named then return line end
		end
	end
	return nil
end

-- What a file loads as it loads: an unindented line (not a one-line function) reading WS.require,
-- WS.Feature or a module published to load on its first read. The first such line, or nil.
local function LoadsAtTopLevel (text)
	for _, line in ipairs (Lines (text)) do
		if not (line:match ("^%s") or line:match ("^function ") or line:match ("^local function ")) then
			if line:find ("WS.require", 1, true) or line:find ("WS.Feature", 1, true) then return line end
			for global in pairs (T.Published.deferred) do
				if line:find ("%f[%w_.]" .. global:gsub ("%.", "%%.") .. "%f[^%w_]") then return line end
			end
		end
	end
	return nil
end

-- Whether GMod loads path as it registers the entity, on every map: its single file, a folder's
-- init.lua, cl_init.lua or shared.lua, or a file one of the folder's includes by name. A model
-- beside its entity (model.lua, read by WS.require on first use) is not.
local REGISTERED = { ["init.lua"] = true, ["cl_init.lua"] = true, ["shared.lua"] = true }
local function LoadsWithEntity (path, files)
	local name = path:match ("/([%w_]+%.lua)$")
	if REGISTERED [name] or not Exists (path:match ("^(.*)/") .. "/init.lua") then return true end
	for _, other in ipairs (files) do
		local includes = "include%s*%(%s*\"" .. name:gsub ("%.", "%%.") .. "\""
		if other ~= path and ReadFile (other):find (includes) then return true end
	end
	return false
end

-- { what, text, feature (nil: the top-level check), found }
local CHECKED =
{
	{ "an input forwarded by name", "\tself.capture:AreaInput (self, \"enable\", value)\n", "capture", true },
	{ "a bind to its family's feature", "\tWS.Feature (\"hazards\"):BindCroc (self, self.kv)\n", "hazards", true },
	{ "a bind to its feature, kept", "\tself.hazards:Bind (self)\n", "hazards", true },
	{ "a bind to another family's", "\tWS.Feature (\"rounds\"):BindTimer (self)\n", "hazards", false },
	{ "a forward in a comment", "\t-- self.capture:AreaInput (self, \"enable\")\n", "capture", false },
	{ "a deferred module read at top level", "local Rounds = gameplay.rounds\n", nil, true },
	{ "a WS.require at top level", "local Model = WS.require (\"features.x.model\")\n", nil, true },
	{ "a read inside a function", "function ENT:Initialize ()\n\tlocal r = gameplay.rounds\nend\n", nil, false },
	{ "a one-line function", "local function Rounds () return gameplay.rounds end\n", nil, false },
	{ "a read in a comment", "-- gameplay.rounds holds the rules\n", nil, false },
	{ "foundation, loaded already", "local Geometry = math.geometry\n", nil, false }
}

T.test ("the checks find a forward and a top-level load, and pass what is not one", function ()
	for _, case in ipairs (CHECKED) do
		local what, text, feature, found = case [1], case [2], case [3], case [4]
		local line
		if feature then line = Forwards (text, feature) else line = LoadsAtTopLevel (text) end
		T.eq (line ~= nil, found, what)
	end
end)

T.test ("each converted entity is its folder, its old single file gone", function ()
	for _, entity in ipairs (CONVERTED) do
		T.eq (Exists (WETSANDS .. entity.class .. "/init.lua"), true,  entity.class .. "/init.lua")
		T.eq (Exists (WETSANDS .. entity.class .. ".lua"),      false, entity.class .. ".lua")
	end
end)

T.test ("no converted entity keeps raw text, forwards to its family's feature, or loads at top level", function ()
	for _, entity in ipairs (CONVERTED) do
		for _, path in ipairs (Files (WETSANDS, entity.class)) do
			local text = ReadFile (path)
			T.eq (text:find ("KeepText", 1, true), nil, path .. ": KeepText")
			T.eq (Forwards (text, entity.feature), nil, path .. ": forwards to " .. entity.feature)
			T.eq (LoadsAtTopLevel (text),          nil, path .. ": loads at top level")
		end
	end
end)

T.test ("the controllers a conversion retired stay gone", function ()
	for _, path in ipairs (RETIRED) do T.eq (Exists (path), false, path) end
end)

T.test ("the lazy bindings load nothing at top level", function ()
	for _, entity in ipairs (LAZY) do
		local files = Files (entity [1], entity [2])
		T.eq (#files > 0, true, entity [2] .. ": its file or folder")
		for _, path in ipairs (files) do
			if LoadsWithEntity (path, files) then T.eq (LoadsAtTopLevel (ReadFile (path)), nil, path) end
		end
	end
end)

T.finish ()
