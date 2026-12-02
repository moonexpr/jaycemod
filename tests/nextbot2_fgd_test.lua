-- addons/nextsoldier/nextbot2.fgd: NextBot2's own FGD (it stands without Sandcastle's), what it
-- tells Hammer of its map entities held to what their Lua reads and fires.
local T = dofile ("tests/harness.lua")

local function Read (path)
	local f = io.open (path, "r")
	if not f then return nil end
	local text = f:read ("*a")
	f:close ()
	return text
end

local fgd = Read ("addons/nextsoldier/nextbot2.fgd")

-- Each class it declares: { name, keys, inputs, outputs }.
local function Classes (text)
	local classes = {}
	for header, body in text:gmatch ("@PointClass([^%[@]-)(%b[])") do
		local entry = { name = header:match ("=%s*([%w_]+)"), keys = {}, inputs = {}, outputs = {} }
		for line in body:gmatch ("[^\n]+") do
			local input = line:match ("^%s*input%s+([%w_]+)")
			local output = line:match ("^%s*output%s+([%w_]+)")
			local key = not input and not output and line:match ("^%s*([%w_]+)%(")
			if input then entry.inputs [#entry.inputs + 1] = input end
			if output then entry.outputs [#entry.outputs + 1] = output end
			if key then entry.keys [#entry.keys + 1] = key end
		end
		classes [#classes + 1] = entry
	end
	return classes
end

T.test ("it declares info_annotator, after garrysmod.fgd", function ()
	T.eq (fgd ~= nil,                                            true, "it exists")
	T.eq (fgd:find ('@include "garrysmod.fgd"', 1, true) ~= nil, true, "after garrysmod.fgd")
	local names = {}
	for _, class in ipairs (Classes (fgd)) do names [class.name] = class end
	local annotator = names.info_annotator
	T.eq (annotator ~= nil, true, "info_annotator")
	table.sort (annotator.keys)
	table.sort (annotator.inputs)
	table.sort (annotator.outputs)
	T.eq (table.concat (annotator.keys, " "),    "avoidfactor preferfactor startdisabled", "its keyvalues")
	T.eq (table.concat (annotator.inputs, " "),  "Disable Drop Enable Remove RemoveAll",   "its inputs")
	T.eq (table.concat (annotator.outputs, " "), "OnDropped OnExpired",                    "its outputs")
end)

T.test ("each class it declares is NextBot2's, reading and firing what it says", function ()
	for _, class in ipairs (Classes (fgd or "")) do
		local code = Read ("addons/nextsoldier/lua/entities/" .. class.name .. ".lua")
		T.eq (code ~= nil, true, class.name .. " is an entity of NextBot2's")
		for _, list in ipairs ({ class.keys, class.inputs, class.outputs }) do
			for _, name in ipairs (list) do
				T.eq (code:find ('"' .. name .. '"', 1, true) ~= nil, true, class.name .. " handles " .. name)
			end
		end
	end
end)

T.finish ()
