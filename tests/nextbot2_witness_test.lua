-- The type witness (tests/witness.lua, addons/nextsoldier's docs/api-authoring-plan.md T-08): while
-- the tests run, every call into an export of a contracted section of NextSoldier's reference is
-- held to its tags as reference_tool.py --witness reads them, and the test that made a call off its
-- contract fails. A fixture (tests/fixtures/witness/) annotates one export wrongly on purpose.
local T = dofile ("tests/harness.lua")
local Witness = dofile ("tests/witness.lua")

local FIXTURE = "tests/fixtures/witness/"
local TOOL = "addons/nextsoldier/.workbench/bin/reference_tool.py"

-- A shell command's output, its standard error with it, and its exit status.
local function Run (command)
	local pipe = assert (io.popen (command .. " 2>&1; echo \"exit $?\""))
	local out = pipe:read ("*a")
	pipe:close ()
	return out, tonumber (out:match ("exit (%d+)%s*$"))
end

local function Has (text, wanted, what)
	if not text:find (wanted, 1, true) then error (string.format ("%s: no %q in\n%s", what, wanted, text), 2) end
end

local contracts = os.tmpname ()

T.test ("reference_tool.py --witness writes the fixture's calls", function ()
	local out, status = Run ("python3 " .. TOOL .. " --root " .. FIXTURE .. " --witness " .. contracts)
	T.eq (status, 0, out)
	Has (out, contracts .. ": 4 functions", "its count")
	local calls = dofile (contracts)
	T.eq (#calls.functions,                         3, "the module's functions")
	T.eq (#calls.classes ["fixture.calls.Counter"], 1, "the counter's methods")
end)

T.test ("the witness fails the test that calls an export off its contract", function ()
	local out, status = Run ("WS_WITNESS=" .. contracts .. " luajit " .. FIXTURE .. "wrong.lua")
	T.eq (status, 1, "its exit status:\n" .. out)
	-- "FAIL [native] " in the native pass, which the run inherits
	local failure = "FAIL [^\n]-a call off its contract: fixture%.calls%.Name %(lua/fixture/calls%.lua:%d+%)"
	T.eq (out:match (failure) ~= nil, true, "the failure in\n" .. out)
	Has (out, "parameter n is a number, its tag admits string", "what is off")
	Has (out, "0 passed, 1 failed",                             "the summary")
end)

T.test ("with no witness the same test passes", function ()
	local out, status = Run ("WS_WITNESS= luajit " .. FIXTURE .. "wrong.lua")
	T.eq (status, 0, "its exit status:\n" .. out)
end)

T.test ("the witness passes calls on their contracts and names each function it saw", function ()
	local out, status = Run ("WS_WITNESS=" .. contracts .. " luajit " .. FIXTURE .. "right.lua")
	T.eq (status, 0, "its exit status:\n" .. out)
	Has (out, "WITNESS fixture.calls.Double\n",      "a function")
	Has (out, "WITNESS fixture.calls.NewCounter\n",  "a maker")
	Has (out, "WITNESS fixture.calls.Counter:Add\n", "a method of what it made")
	T.eq (out:find ("WITNESS fixture.calls.Name", 1, true), nil, "a function not called")
end)

T.test ("the harness loaded twice keeps one witness", function ()
	local out, status = Run ("WS_WITNESS=" .. contracts .. " luajit " .. FIXTURE .. "twice.lua")
	T.eq (status, 0, "its exit status:\n" .. out)
end)

os.remove (contracts)

-- A witness over calls written here, and globals of a test's own.
local function Calls ()
	return
	{
		functions =
		{
			{
				name = "box.Size", place = "box.lua:1", receiver = false,
				parameters =
				{
					{ name = "side", at = 1, types = { "number" } },
					{ name = "unit", at = 2, types = { "nil", "string" } }
				},
				returns = { { types = { "number" } } }
			},
			{
				name = "box.Anything", place = "box.lua:2", receiver = false,
				parameters = { { name = "value", at = 1 } },
				returns = { {} }
			},
			{
				name = "box.New", place = "box.lua:3", receiver = false,
				parameters = {},
				returns = { { types = { "table", "userdata" }, class = "box.Box" } }
			},
			{
				name = "box.Missing", place = "box.lua:4", receiver = false,
				parameters = {},
				returns = {}
			},
			{
				name = "box.Checked", place = "box.lua:6", receiver = false,
				parameters = { { name = "side", at = 1, types = { "number" } } },
				returns = { { types = { "number" } } }
			},
			{
				name = "box.Caller", place = "box.lua:7", receiver = false,
				parameters = { { name = "side", at = 1, types = { "number" } } },
				returns = { { types = { "number" } } }
			}
		},
		classes =
		{
			["box.Box"] =
			{
				{
					name = "Open", place = "box.lua:5", receiver = true,
					parameters = { { name = "wide", at = 1, types = { "boolean" } } },
					returns = { { types = { "boolean" } } }
				}
			}
		}
	}
end

local getinfo = debug.getinfo

local function Box ()
	local class = {}
	class.__index = class
	function class:Open (wide) return wide and "wide" or false end
	return
	{
		box =
		{
			Size = function (side, unit) return unit and tostring (side) or tonumber (side) or 0 end,
			Anything = function (value) return value end,
			New = function () return setmetatable ({}, class) end,
			Fails = function () error ("its own error") end,
			Checked = function (side)
				if type (side) ~= "number" then error ("box.Checked: a side is a number", 2) end
				return side
			end,
			-- the file that called it, as action_registry.Register reads its caller's
			Caller = function (side)
				if type (side) ~= "number" then error ("box.Caller: a side is a number", 2) end
				return getinfo (2, "S").short_src
			end
		}
	}, class
end

T.test ("a parameter or a return off its tag is reported, an optional one left out is not", function ()
	local witness = Witness.New (Calls ())
	local globals = Box ()
	witness:Watch (globals)
	T.eq (globals.box.Size (2), 2, "the call's own answer")
	T.eq (#witness:Take (),     0, "on its contract")
	globals.box.Size ("2")
	local reports = witness:Take ()
	T.eq (#reports, 1, "one report")
	Has (reports [1], "box.Size (box.lua:1) is called off its contract: parameter side is a string, its tag admits number",
		"the parameter")
	globals.box.Size (2, "cm")
	Has (witness:Take () [1] or "", "return 1 is a string, its tag admits number", "the return")
	globals.box.Size ()
	Has (witness:Take () [1] or "", "parameter side is a nil", "a parameter left out")
end)

T.test ("a tag of any admits every value", function ()
	local witness = Witness.New (Calls ())
	local globals = Box ()
	witness:Watch (globals)
	globals.box.Anything (print)
	globals.box.Anything ()
	T.eq (#witness:Take (), 0, "no report")
end)

T.test ("a method of an object a function makes is witnessed past its receiver", function ()
	local witness = Witness.New (Calls ())
	local globals, class = Box ()
	witness:Watch (globals)
	local box = globals.box.New ()
	T.eq (box:Open (true), "wide", "the method's own answer")
	local reports = witness:Take ()
	T.eq (#reports, 1, "one report")
	Has (reports [1], "box.Box:Open (box.lua:5) is called off its contract: return 1 is a string, its tag admits boolean",
		"the method")
	local wrapped = class.Open
	globals.box.New ()
	T.eq (class.Open, wrapped, "a method wrapped once")
end)

T.test ("a function is wrapped once, what is absent is passed over, and an error goes through", function ()
	local witness = Witness.New (Calls ())
	local globals = Box ()
	witness:Watch (globals)
	local wrapped = globals.box.Size
	witness:Watch (globals)
	T.eq (globals.box.Size, wrapped, "wrapped once")
	local ok, err = pcall (globals.box.Fails)
	T.eq (ok, false, "the error")
	Has (tostring (err), "its own error", "its message")
	T.eq (witness:Watch ({}), witness, "no globals to wrap")
end)

T.test ("a call its function refuses, raising an error, is no report: the refusal is its contract's", function ()
	local witness = Witness.New (Calls ())
	local globals = Box ()
	witness:Watch (globals)
	local ok, err = pcall (globals.box.Checked, "2")
	T.eq (ok, false, "the refusal")
	Has (tostring (err), "box.Checked: a side is a number", "its message")
	T.eq (#witness:Take (),         0,             "no report")
	T.eq (witness:Witnessed () [1], "box.Checked", "witnessed all the same")
end)

T.test ("a function that reads its caller's frame finds its caller through the witness", function ()
	local witness = Witness.New (Calls ())
	local globals = Box ()
	witness:Watch (globals)
	T.eq (globals.box.Caller (1), "tests/nextbot2_witness_test.lua", "its caller's file")
	local ok = pcall (globals.box.Caller, "1")
	T.eq (ok,                       false,        "the refusal")
	T.eq (#witness:Take (),         0,            "a refusal, no report")
	T.eq (witness:Witnessed () [1], "box.Caller", "witnessed")
end)

T.test ("the functions witnessed are those called, each once, by name", function ()
	local witness = Witness.New (Calls ())
	local globals = Box ()
	witness:Watch (globals)
	globals.box.Size (1)
	globals.box.Size (2)
	globals.box.New ():Open (false)
	T.eq (table.concat (witness:Witnessed (), " "), "box.Box:Open box.New box.Size", "witnessed")
end)

T.finish ()
