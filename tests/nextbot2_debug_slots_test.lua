-- The nb2_debug layer's custom slots (nextbot2.debug.model, B14): GAME1, the gamemode's, and
-- ADDON1 to ADDON3, the addons', each an ordinary layer that draws nothing until a library claims
-- it with a drawer and a label for the command's help. NextBot2 names no layer of a library above
-- it: the AI war's overlay is Wetsands', and NextSoldier's squads are NextSoldier's.
local T = dofile ("tests/harness.lua")
local Debug = nextbot2.debug.model

local function Draw () end

-- An error's text, from pcall.
local function Refusal (fn, ...)
	local ok, err = pcall (fn, ...)
	T.eq (ok, false, "refused")
	return tostring (err)
end

local function Has (text, part, what)
	T.eq (text:find (part, 1, true) ~= nil, true, (what or "names it") .. ": " .. text)
end

T.test ("the custom slots are layers like the others, and AIWAR is none of them", function ()
	local listed = {}
	for _, layer in ipairs (Debug.LAYERS) do listed [layer] = true end
	for _, slot in ipairs ({ Debug.GAME1, Debug.ADDON1, Debug.ADDON2, Debug.ADDON3 }) do
		T.eq (listed [slot], true, slot .. " in LAYERS")
	end
	T.eq (table.concat (Debug.SLOTS, " "), "GAME1 ADDON1 ADDON2 ADDON3", "the slots in order")
	T.eq (Debug.SLOT_KINDS [Debug.GAME1],  "game",                       "GAME1 is the gamemode's")
	T.eq (Debug.SLOT_KINDS [Debug.ADDON3], "addon",                      "ADDON3 an addon's")
	T.eq (rawget (Debug, "AIWAR"),         nil,                          "no AIWAR")
	T.eq (listed.AIWAR,                    nil,                          "nor in LAYERS")
	local layers = Debug.ParseLayers ({}, { "game", "addon2" })
	T.eq (table.concat (Debug.LayerNames (layers), " "), "GAME1 ADDON2", "toggled by name or prefix")
end)

T.test ("a claim holds a vacant slot", function ()
	local slots = Debug.NewSlots ()
	T.eq (slots:IsVacant (Debug.GAME1), true, "vacant at first")
	slots:Claim (Debug.GAME1, "wetsands", "the AI war's overlay", Draw)
	local vacant, holder = slots:IsVacant (Debug.GAME1)
	T.eq (vacant, false,      "held")
	T.eq (holder, "wetsands", "by its holder")
	local claims = slots:Claims ()
	T.eq (#claims,           1)
	T.eq (claims [1].slot,   Debug.GAME1)
	T.eq (claims [1].holder, "wetsands")
	T.eq (claims [1].label,  "the AI war's overlay")
	T.eq (claims [1].draw,   Draw)
end)

T.test ("a slot held by one holder is refused to another, naming the first", function ()
	local slots = Debug.NewSlots ()
	slots:Claim (Debug.ADDON1, "nextsoldier", "squads", Draw)
	local err = Refusal (slots.Claim, slots, Debug.ADDON1, "other", "theirs", Draw)
	Has (err, "nextsoldier", "names the holder there")
	Has (err, "ADDON1",      "names the slot")
	T.eq (select (2, slots:IsVacant (Debug.ADDON1)), "nextsoldier", "still the first's")
end)

T.test ("the same holder claiming again replaces its own claim, as a live reload does", function ()
	local slots = Debug.NewSlots ()
	local function Again () end
	slots:Claim (Debug.ADDON1, "nextsoldier", "squads",            Draw)
	slots:Claim (Debug.ADDON1, "nextsoldier", "squads and orders", Again)
	local claims = slots:Claims ()
	T.eq (#claims, 1)
	T.eq (claims [1].label, "squads and orders", "its new label")
	T.eq (claims [1].draw,  Again,               "its new drawer")
end)

T.test ("the first vacant slot of a kind, or nil, a holder getting its own back", function ()
	local slots = Debug.NewSlots ()
	T.eq (slots:FirstVacant ("addon"), Debug.ADDON1, "the first addon slot")
	T.eq (slots:FirstVacant ("game"),  Debug.GAME1,  "the gamemode's")
	slots:Claim (Debug.ADDON1, "a", "A", Draw)
	slots:Claim (Debug.ADDON2, "b", "B", Draw)
	T.eq (slots:FirstVacant ("addon"),      Debug.ADDON3, "past those held")
	T.eq (slots:FirstVacant ("addon", "b"), Debug.ADDON2, "a holder's own back")
	T.eq (slots:FirstVacant ("game", "b"),  Debug.GAME1,  "of the kind asked only")
	slots:Claim (Debug.ADDON3, "c", "C", Draw)
	T.eq (slots:FirstVacant ("addon"),      nil,          "none left")
	T.eq (slots:FirstVacant ("addon", "c"), Debug.ADDON3, "but its own")
	Has (Refusal (slots.FirstVacant, slots, "mode"), "mode", "an unknown kind refused")
end)

T.test ("a release frees the slot; another holder's release is refused", function ()
	local slots = Debug.NewSlots ()
	slots:Claim (Debug.ADDON2, "nextsoldier", "squads", Draw)
	Has (Refusal (slots.Release, slots, Debug.ADDON2, "other"), "nextsoldier", "names the holder")
	T.eq (slots:IsVacant (Debug.ADDON2), false, "still held")
	slots:Release (Debug.ADDON2, "nextsoldier")
	T.eq (slots:IsVacant (Debug.ADDON2), true, "freed")
	T.eq (#slots:Claims (), 0)
end)

T.test ("an unknown slot is refused, naming it", function ()
	local slots = Debug.NewSlots ()
	Has (Refusal (slots.Claim, slots, "AIWAR", "wetsands", "war", Draw), "AIWAR")
	Has (Refusal (slots.Claim, slots, Debug.PATH, "wetsands", "war", Draw), "PATH", "a built-in layer is no slot")
	Has (Refusal (slots.IsVacant, slots, "ADDON4"),           "ADDON4")
	Has (Refusal (slots.Release, slots, "GAME2", "wetsands"), "GAME2")
end)

T.test ("a claim without a holder, a label or a drawer is refused", function ()
	local slots = Debug.NewSlots ()
	Refusal (slots.Claim, slots, Debug.GAME1, nil,        "war", Draw)
	Refusal (slots.Claim, slots, Debug.GAME1, "wetsands", nil,   Draw)
	Refusal (slots.Claim, slots, Debug.GAME1, "wetsands", "war", "draw")
	T.eq (slots:IsVacant (Debug.GAME1), true, "nothing held")
end)

T.test ("the command's help lists every layer, and each claimed slot with its label", function ()
	local slots = Debug.NewSlots ()
	slots:Claim (Debug.ADDON1, "nextsoldier", "NextSoldier's squads", Draw)
	slots:Claim (Debug.GAME1,  "wetsands",    "the AI war's overlay", Draw)
	local help = slots:Help ()
	Has (help, "PATH")
	Has (help, "MARKS")
	Has (help, "GAME1: the AI war's overlay")
	Has (help, "ADDON1: NextSoldier's squads")
	T.eq (help:find ("ADDON2:", 1, true),                                 nil,  "a vacant slot has no label")
	T.eq (help:find ("GAME1:", 1, true) < help:find ("ADDON1:", 1, true), true, "in LAYERS' order")
end)

T.test ("the layer's own functions are one set of slots, NextSoldier's claim among them", function ()
	local vacant, holder = Debug.IsVacant (Debug.ADDON1)
	T.eq (vacant,                                     false, "NextSoldier took the first addon slot as it loaded")
	T.eq (holder,                                     "nextsoldier", "its holder")
	T.eq (Debug.FirstVacant ("addon", "nextsoldier"), Debug.ADDON1, "its own back")
	Debug.Claim (Debug.ADDON3, "test", "a test's", Draw)
	T.eq (select (2, Debug.IsVacant (Debug.ADDON3)), "test")
	Has (Debug.Help (), "ADDON3: a test's")
	Has (Refusal (Debug.Claim, Debug.ADDON3, "other", "x", Draw), "test", "the shared set refuses as one does")
	Debug.Release (Debug.ADDON3, "test")
	T.eq (Debug.IsVacant (Debug.ADDON3), true, "released")
end)

-- dev.reload runs the file again: module () hands it the table it had, and its claims stay.
T.test ("a live reload of the layer keeps every claim on it", function ()
	local function Drawn () end
	Debug.Claim (Debug.ADDON2, "test", "a test's", Drawn)
	dofile (T.File ("nextbot2/debug/model.lua"))
	T.eq (nextbot2.debug.model,                      Debug,         "the same module")
	T.eq (select (2, Debug.IsVacant (Debug.ADDON2)), "test",        "the test's claim kept")
	T.eq (select (2, Debug.IsVacant (Debug.ADDON1)), "nextsoldier", "NextSoldier's kept")
	Has (Debug.Help (),                                           "ADDON2: a test's", "still in the help")
	Has (Refusal (Debug.Claim, Debug.ADDON2, "other", "x", Draw), "test",             "still refused to another")
	Debug.Release (Debug.ADDON2, "test")
	T.eq (Debug.IsVacant (Debug.ADDON2), true, "released after the reload")
end)

T.finish ()
