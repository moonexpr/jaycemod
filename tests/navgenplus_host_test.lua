-- NavGen+'s host (navgenplus.host): what the gamemode it serves hands it, one port, held whole.
local T = dofile ("tests/harness.lua")
local Host = navgenplus.host

local function Whole ()
	local host = {}
	for _, name in ipairs (Host.METHODS) do host [name] = function () end end
	return host
end

T.test ("a host with every method is installed and is the current one", function ()
	local host = Whole ()
	T.eq (Host.Install (host), host)
	T.eq (Host.Current (),     host)
end)

T.test ("a host lacking a method is refused, naming it, and the one before stays", function ()
	local before = Host.Install (Whole ())
	local host = Whole ()
	host.IsFloor = nil
	local ok, err = pcall (Host.Install, host)
	T.eq (ok, false)
	T.eq (tostring (err):find ("IsFloor", 1, true) ~= nil, true, tostring (err))
	T.eq (Host.Current (), before)
end)

T.test ("the obstacles' methods are optional, but a host's own must be functions", function ()
	local host = Whole ()
	T.eq (Host.Install (host), host, "without IsObstacle and AreaObstructed")
	host.IsObstacle, host.AreaObstructed = function () end, function () end
	T.eq (Host.Install (host), host)
	local odd = Whole ()
	odd.AreaObstructed = true
	local ok, err = pcall (Host.Install, odd)
	T.eq (ok, false)
	T.eq (tostring (err):find ("AreaObstructed", 1, true) ~= nil, true, tostring (err))
	T.eq (Host.Current (), host)
end)

T.test ("asking for the host before one is installed names what to call", function ()
	Host.current = nil
	local ok, err = pcall (Host.Current)
	T.eq (ok, false)
	T.eq (tostring (err):find ("navgenplus.host.Install", 1, true) ~= nil, true, tostring (err))
end)

T.finish ()
