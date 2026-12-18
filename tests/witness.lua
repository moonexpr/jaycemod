-- The type witness: every call into an export of a contracted section of NextSoldier's reference
-- held to its tags while the tests run (addons/nextsoldier's docs/api-authoring-plan.md, T-08).
-- Its calls are the table reference_tool.py --witness writes (check_lua.sh hands the harness that
-- file as WS_WITNESS): `functions`, each named by its global path, and `classes`, each class's
-- methods; a call's `parameters` (by their place `at`, after the receiver) and `returns` list the
-- values of type () their tags admit, none listed for `any`, and a return naming a class with
-- methods says so (`class`), so the methods of an object a function makes are wrapped as it is
-- returned. A call off its contract is reported, never raised, so the code under test runs as it
-- would: the harness's T.test fails the test it was made in. A call the function refuses, raising
-- an error, is not reported: the refusal is the contract's other half.
local Witness = {}
Witness.__index = Witness

-- The fewest levels of __index a method is looked for through, an object's own table first.
local MAX_DEPTH = 8

local function Pack (...) return { n = select ("#", ...), ... } end

-- Whether a value's type is one a tag admits (any where it lists none).
local function Admits (types, value)
	if types == nil then return true end
	local found = type (value)
	for _, admitted in ipairs (types) do
		if admitted == found then return true end
	end
	return false
end

local function Describe (types) return table.concat (types, " or ") end

-- A witness over its calls (reference_tool.py --witness's table), wrapping nothing yet.
function Witness.New (calls)
	local self = setmetatable ({}, Witness)
	self.functions = calls.functions
	self.classes = calls.classes
	self.wrappers = setmetatable ({}, { __mode = "k" })
	self.seen = {}
	self.reports = {}
	return self
end

function Witness:Report (call, name, what)
	self.reports [#self.reports + 1] = string.format ("%s (%s) is called off its contract: %s", name, call.place, what)
end

-- The methods of an object a call returned that its class has, wrapped where the object finds
-- them: its own table, or the first table of its __index chain holding them.
function Witness:Follow (class, value)
	local methods = self.classes [class]
	if methods == nil or type (value) ~= "table" then return end
	for _, call in ipairs (methods) do
		local holder, depth = value, 0
		while holder ~= nil and rawget (holder, call.name) == nil and depth < MAX_DEPTH do
			local meta = getmetatable (holder)
			holder = type (meta) == "table" and type (rawget (meta, "__index")) == "table" and meta.__index or nil
			depth = depth + 1
		end
		local fn = holder and rawget (holder, call.name)
		if type (fn) == "function" and not self.wrappers [fn] then
			rawset (holder, call.name, self:Wrap (fn, call, class .. (call.receiver and ":" or ".") .. call.name))
		end
	end
end

-- Whether fn reads the frames above its own (action_registry.Register takes its caller's file for
-- the owner): debug.getinfo, or the debug library, among its upvalues.
local function ReadsFrames (fn)
	local index = 1
	while true do
		local name, value = debug.getupvalue (fn, index)
		if name == nil then return false end
		if value == debug.getinfo or value == debug then return true end
		index = index + 1
	end
end

-- A function that calls fn and holds the call to its contract. A parameter off its tag is reported
-- only once fn has returned: a call fn refuses by raising an error is its contract kept. A call on
-- its contract into a function that reads its caller's frame is a tail call, so the function finds
-- its caller where it would without the witness; its returns go unchecked.
function Witness:Wrap (fn, call, name)
	local witness = self
	local offset = call.receiver and 1 or 0
	local readsFrames = ReadsFrames (fn)
	local function Wrapper (...)
		local arguments = Pack (...)
		witness.seen [name] = true
		local off = {}
		for _, parameter in ipairs (call.parameters) do
			local value = arguments [parameter.at + offset]
			if not Admits (parameter.types, value) then
				off [#off + 1] = string.format ("parameter %s is a %s, its tag admits %s", parameter.name, type (value),
					Describe (parameter.types))
			end
		end
		if readsFrames and #off == 0 then return fn (...) end
		local results = Pack (fn (...))
		for _, what in ipairs (off) do witness:Report (call, name, what) end
		for place, returned in ipairs (call.returns) do
			local value = results [place]
			if not Admits (returned.types, value) then
				witness:Report (call, name, string.format ("return %d is a %s, its tag admits %s", place, type (value),
					Describe (returned.types)))
			end
			if returned.class then witness:Follow (returned.class, value) end
		end
		return unpack (results, 1, results.n)
	end
	self.wrappers [Wrapper] = true
	return Wrapper
end

-- Every function of its calls found at its path under globals wrapped, each once however often
-- it is watched: a path that is absent or no function is passed over. The witness.
function Witness:Watch (globals)
	for _, call in ipairs (self.functions) do
		local holder, key = globals, nil
		for part in call.name:gmatch ("[^.]+") do
			if key ~= nil then holder = type (holder) == "table" and rawget (holder, key) or nil end
			key = part
		end
		local fn = type (holder) == "table" and rawget (holder, key) or nil
		if type (fn) == "function" and not self.wrappers [fn] then
			rawset (holder, key, self:Wrap (fn, call, call.name))
		end
	end
	return self
end

-- The reports made since the last taken, taken.
function Witness:Take ()
	local reports = self.reports
	self.reports = {}
	return reports
end

-- The names of the functions called through the witness, sorted.
function Witness:Witnessed ()
	local names = {}
	for name in pairs (self.seen) do names [#names + 1] = name end
	table.sort (names)
	return names
end

return Witness
