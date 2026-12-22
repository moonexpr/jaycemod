-- properties.AddEditorAction (Sandcastle's tampering.lua): a right-click
-- entry on an editor's class, or on whatever its match(ent) accepts (a
-- payload cart), for players who may tamper with gameplay
-- (sv_gameplay_tampering). Run against a fake properties library.
local T = dofile ("tests/harness.lua")

local function Load ()
	local added = {}
	local gm = {}
	local mode = { value = 2 }
	local properties = { Add = function (name, def) added [name] = def end }
	local env = setmetatable (
		{
			GM = gm,
			GAMEMODE = gm,
			SERVER = false,
			CreateConVar = function () return { GetInt = function () return mode.value end } end,
			game_events = {},
			properties = properties,
			IsValid = function (v) return v ~= nil end
		}, { __index = _G })
	setfenv (assert (loadfile ("addons/sandcastle/gamemodes/sandcastle/gamemode/tampering.lua")), env) ()
	return properties, added, mode
end

local function Ent (class, cart) return { GetClass = function () return class end, cart = cart } end
local function Ply (admin, super)
	return
	{
		IsAdmin = function () return admin == true end,
		IsSuperAdmin = function () return super == true end
	}
end

T.test ("an action is for those sv_gameplay_tampering lets tamper", function ()
	local P, added, mode = Load ()
	P.AddEditorAction ("tamper", { class = "edit_roundtimer", run = function () end })
	local ent = Ent ("edit_roundtimer")
	local shows = {}
	for value = 0, 3 do
		mode.value = value
		shows [#shows + 1] = table.concat (
			{
				tostring (added.tamper:Filter (ent, Ply (false))),
				tostring (added.tamper:Filter (ent, Ply (true))),
				tostring (added.tamper:Filter (ent, Ply (true, true)))
			}, ",")
	end
	T.eq (shows [1], "false,false,false", "0: nobody")
	T.eq (shows [2], "false,false,true",  "1: superadmins")
	T.eq (shows [3], "false,true,true",   "2: admins")
	T.eq (shows [4], "true,true,true",    "3: everyone")
end)

T.test ("an action on a class shows on that class's entities, for admins", function ()
	local P, added = Load ()
	P.AddEditorAction ("a", { class = "edit_gamerules", run = function () end })
	T.eq (added.a:Filter (Ent ("edit_gamerules"), Ply (true)), true)
	T.eq (added.a:Filter (Ent ("prop_physics"), Ply (true)),    false, "another class")
	T.eq (added.a:Filter (Ent ("edit_gamerules"), Ply (false)), false, "not an admin")
end)

T.test ("an action with match shows on whatever it accepts, for admins", function ()
	local P, added = Load ()
	P.AddEditorAction ("b", { match = function (ent) return ent.cart end, run = function () end })
	T.eq (added.b:Filter (Ent ("prop_dynamic", true), Ply (true)),  true,  "a cart")
	T.eq (added.b:Filter (Ent ("prop_dynamic", false), Ply (true)), false, "not a cart")
	T.eq (added.b:Filter (Ent ("prop_dynamic", true), Ply (false)), false, "not an admin")
end)

T.test ("the Game Rules Editor no longer moves carts: right-click the cart", function ()
	local actions = {}
	local env = setmetatable (
		{
			ENT = {},
			AddCSLuaFile = function () end,
			DEFINE_BASECLASS = function () end,
			properties = { AddEditorAction = function (name) actions [name] = true end }
		}, { __index = _G })
	setfenv (assert (loadfile ("addons/sandcastle/gamemodes/sandcastle/entities/entities/edit_gamerules.lua")), env) ()
	T.eq (actions.sand_retract_cart, nil)
	T.eq (actions.sand_advance_cart, nil)
	T.eq (actions.sand_reset_round, true, "its other actions stay")
end)

T.finish ()
