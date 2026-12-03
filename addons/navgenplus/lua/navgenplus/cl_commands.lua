-- NavGen+'s console commands on a client: the console's autocomplete lists only commands the
-- client knows, so each of sh_commands.lua's CATALOG is registered here too, with its help, and
-- what the player types is sent to the server over FORWARD, which runs it as them (commands.lua).
local Commands = navgenplus.commands

for _, entry in ipairs (Commands.CATALOG) do
	concommand.Add (entry.name, function (_, _, _, argString)
		net.Start (Commands.FORWARD)
		net.WriteString (entry.name)
		net.WriteString (argString or "")
		net.SendToServer ()
	end, nil, entry.help)
end
