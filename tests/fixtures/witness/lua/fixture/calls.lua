-- The type witness's fixture (tests/nextbot2_witness_test.lua): a module whose contract
-- reference_tool.py --witness reads through the page beside it, one function annotated wrongly on
-- purpose.
local setmetatable, tostring = setmetatable, tostring

module ("fixture.calls")

--- Doubles a number, annotated rightly.
---@param n number The number.
---@return number doubled Twice it.
function Double (n)
	return n * 2
end

--- Names a number, annotated wrongly on purpose: the code is handed a number, which the tag calls a string.
---@param n string The number.
---@return string name Its name.
function Name (n)
	return "n" .. tostring (n)
end

--- A count that grows.
---@class fixture.calls.Counter
local Counter = {}
Counter.__index = Counter

--- Makes a counter at nought.
---@return fixture.calls.Counter counter The counter.
function NewCounter ()
	return setmetatable ({ count = 0 }, Counter)
end

--- Adds to the count.
---@param by number|nil How much, one where nil.
---@return number count The count now.
function Counter:Add (by)
	self.count = self.count + (by or 1)
	return self.count
end
