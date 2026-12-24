-- privileges (Sandcastle's includes/modules/privileges.lua): who may do what is the admin mod's
-- answer, asked through CAMI by a privilege's name, sandcastle_<domain><PermissionInPascalCase>. The
-- library adds one rule a rank cannot express: mp_tampering_enabled 0 refuses the tampering
-- privilege to every player. Run against a fake admin mod, and against Sandcastle's bundled CAMI
-- with no admin mod behind it.
local T = dofile ("tests/harness.lua")
local FakeCami = dofile ("tests/fake_cami.lua")

local NAME = "^sandcastle_[a-z]+[A-Z][A-Za-z0-9]*$"

local function Load (state)
	local cami = FakeCami.New ()
	return FakeCami.LoadPrivileges (cami, state), cami
end

T.test ("Sandcastle registers its own privileges with CAMI, each named sandcastle_<domain><Permission>", function ()
	local P, cami = Load ()
	local all = P.GetAll ()
	T.eq (#all > 0, true, "it has privileges of its own")
	for _, privilege in ipairs (all) do
		T.eq (privilege.name:match (NAME) ~= nil, true, privilege.name)
		local told = cami.registered [privilege.name]
		T.eq (told ~= nil,      true,                  "CAMI was told of " .. privilege.name)
		T.eq (told.MinAccess,   privilege.rank,        privilege.name)
		T.eq (told.Description, privilege.description, privilege.name)
	end
	for _, name in ipairs ({ P.TAMPER, P.ROUND, P.MATCH, P.PLAYERS }) do
		T.eq (cami.registered [name] ~= nil, true, "registered: " .. tostring (name))
	end
end)

T.test ("a name off the scheme, or a rank CAMI does not know, is refused as it is registered", function ()
	local P, cami = Load ()
	local function Registers (name, rank)
		return (pcall (P.Register, { name = name, rank = rank or P.RANK_ADMIN, description = "A test privilege." }))
	end
	T.eq (Registers ("sandcastle_testDoThings"), true)
	T.eq (Registers ("sandcastle.tamper"),             false, "the old scheme")
	T.eq (Registers ("sandcastle_tamper"),             false, "no permission after the domain")
	T.eq (Registers ("sandcastle_TestDoThings"),       false, "a domain in capitals")
	T.eq (Registers ("sandcastle_test_doThings"),      false, "an underscore between the two")
	T.eq (Registers ("sandcastle_testDo_things"),      false, "a permission in snake case")
	T.eq (Registers ("sc_test_doThings"),              false, "the scheme before this one")
	T.eq (Registers ("ws_testDoThings"),               false, "another prefix")
	T.eq (Registers ("sandcastle_testOther", "owner"), false, "an unknown rank")
	T.eq (cami.registered ["sandcastle.tamper"],       nil,   "a refused one never reaches CAMI")
	T.eq (cami.registered.sandcastle_testOther, nil)
end)

T.test ("a privilege registered again replaces the one of its name", function ()
	local P, cami = Load ()
	local before = #P.GetAll ()
	P.Register ({ name = "sandcastle_testDoThings", rank = P.RANK_ADMIN, description = "First." })
	P.Register ({ name = "sandcastle_testDoThings", rank = P.RANK_SUPERADMIN, description = "Second." })
	T.eq (#P.GetAll (),                                      before + 1)
	T.eq (cami.registered.sandcastle_testDoThings.MinAccess, P.RANK_SUPERADMIN)
end)

T.test ("who holds a privilege is CAMI's answer, asked at once and by its name", function ()
	local P, cami = Load ()
	T.eq (P.HasAccess (FakeCami.Player ({ P.MATCH }), P.MATCH), true)
	local ok, why = P.HasAccess (FakeCami.Player ({ P.ROUND }), P.MATCH)
	T.eq (ok,                  false)
	T.eq (why,                 P.REASON_RANK)
	T.eq (#cami.asked,         2)
	T.eq (cami.asked [1].name, P.MATCH)
	T.eq (cami.asked [1].callback, nil, "no callback: CAMI answers at once")
end)

T.test ("being an admin or a superadmin is not holding a privilege", function ()
	local P = Load ()
	for _, privilege in ipairs (P.GetAll ()) do
		T.eq ((P.HasAccess (FakeCami.Player ({}, "admin"), privilege.name)), false, "an admin: " .. privilege.name)
		T.eq ((P.HasAccess (FakeCami.Player ({}, "superadmin"), privilege.name)), false, "a superadmin: " .. privilege.name)
		T.eq ((P.HasAccess (FakeCami.Player ({ privilege.name }), privilege.name)), true, "a plain player it was given to")
	end
end)

T.test ("the server's console may do anything, and no admin mod is asked", function ()
	local P, cami = Load ({ mp_tampering_enabled = false })
	for _, privilege in ipairs (P.GetAll ()) do T.eq (P.HasAccess (nil, privilege.name), true, privilege.name) end
	T.eq (#cami.asked, 0)
end)

T.test ("asking about a privilege never registered is our bug, not a refusal", function ()
	local P, cami = Load ()
	T.eq (pcall (P.HasAccess, FakeCami.Player ({ "sandcastle_testUnknown" }, "superadmin"), "sandcastle_testUnknown"), false)
	T.eq (pcall (P.HasAccess, nil, "sandcastle_testUnknown"), false, "the console too")
	T.eq (pcall (P.HasAccess, FakeCami.Player ({}), nil), false, "no name")
	T.eq (#cami.asked, 0, "CAMI's fallback for an unknown privilege, IsAdmin, is never reached")
end)

T.test ("mp_tampering_enabled 0 refuses tampering, the players' and the round's controls to every player", function ()
	local state = {}
	local convars = {}
	local cami = FakeCami.New ()
	local P = FakeCami.LoadPrivileges (cami, state, convars)
	local holder = FakeCami.Player ({ P.TAMPER, P.ROUND, P.MATCH, P.PLAYERS }, "superadmin")
	T.eq (convars [FakeCami.SWITCH] ~= nil,  true, "the switch is a convar")
	T.eq (convars [FakeCami.SWITCH].default, "1",  "on unless a server turns it off")
	T.eq ((P.HasAccess (holder, P.TAMPER)),  true, "on")
	state.mp_tampering_enabled = false
	local ok, why = P.HasAccess (holder, P.TAMPER)
	T.eq (ok,  false)
	T.eq (why, P.REASON_TAMPERING_OFF)
	T.eq (P.HasAccess (nil, P.TAMPER), true, "the server's console still may")
	for _, name in ipairs ({ P.PLAYERS, P.ROUND }) do
		local held, reason = P.HasAccess (holder, name)
		T.eq (held,                    false,                  name .. " is switched off with it")
		T.eq (reason,                  P.REASON_TAMPERING_OFF, name)
		T.eq (P.HasAccess (nil, name), true,                   "the server's console still may: " .. name)
	end
	T.eq ((P.HasAccess (holder, P.MATCH)), true, "the match's controls are not the switch's")
	local _, notHeld = P.HasAccess (FakeCami.Player ({ P.ROUND }), P.TAMPER)
	T.eq (notHeld, P.REASON_RANK, "one who does not hold it is refused for that first")
	state.mp_tampering_enabled = true
	T.eq ((P.HasAccess (holder, P.TAMPER)), true, "switched back on")
	T.eq ((P.HasAccess (holder, P.PLAYERS)), true)
	T.eq ((P.HasAccess (holder, P.ROUND)),   true)
end)

T.test ("with no admin mod, Sandcastle's own CAMI answers by each privilege's default rank", function ()
	local cami = FakeCami.Bundled ()
	local P = FakeCami.LoadPrivileges (cami)
	local player, admin, super = FakeCami.Player ({}), FakeCami.Player ({}, "admin"), FakeCami.Player ({}, "superadmin")
	local RANKS = { [P.RANK_PLAYER] = 1, [P.RANK_ADMIN] = 2, [P.RANK_SUPERADMIN] = 3 }
	for _, privilege in ipairs (P.GetAll ()) do
		local needs = RANKS [privilege.rank]
		T.eq ((P.HasAccess (player, privilege.name)), needs <= 1, "a player: " .. privilege.name)
		T.eq ((P.HasAccess (admin, privilege.name)),  needs <= 2, "an admin: " .. privilege.name)
		T.eq ((P.HasAccess (super, privilege.name)),  true,       "a superadmin: " .. privilege.name)
	end
	T.eq ((P.HasAccess (player, P.TAMPER)), false, "a plain player does not tamper")
	T.eq ((P.HasAccess (admin, P.TAMPER)),  true,  "an admin does, by the privilege's default rank")
end)

T.finish ()
