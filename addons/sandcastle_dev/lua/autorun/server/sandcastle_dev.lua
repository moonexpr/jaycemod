-- The dev server's mark: DEBUG, which every dev-only piece requires, the
-- hot swap (sandcastle_dev/hotswap.lua) and the dev workbench (sandcastle_dev/sv.lua),
-- only where the server was started with sandcastle_dev 1 (the dev launcher's
-- [server.convars] in .workbench/gmod.toml). A convar given on the command line
-- has its value as Lua makes it, so this reads it at once. A release server
-- carries no sandcastle_dev addon, and a server without the convar runs none of it.
--
-- dev.load(path, ...) runs a file of the workbench's lua/ folder;
-- dev.require(name) loads its lua/includes/modules/<name>.lua once, as
-- GMod's require would. Both read the mounted addon, or, when a file was
-- linked after the server started (addons mount only at start), the link
-- in the server's own root.
local ENABLED = CreateConVar ("sandcastle_dev", "0", FCVAR_NONE,
	"1 loads DEBUG, the hot swap and the dev workbench as the server starts (a launch parameter: +sandcastle_dev 1)")
if not ENABLED:GetBool () then return end

DEBUG = true

local LINKED = "garrysmod/addons/sandcastle_dev/lua/"

dev = dev or {}

local function Source (path)
	if file.Exists (path, "LUA") then return file.Read (path, "LUA"), "mounted" end
	if file.Exists (LINKED .. path, "BASE_PATH") then return file.Read (LINKED .. path, "BASE_PATH"), "linked" end
	error ("dev workbench: no " .. path .. " in the mounted addon or at " .. LINKED, 2)
end

function dev.load (path, ...)
	local code, from = Source (path)
	dev.loadedFrom = from
	local chunk = CompileString (code, "addons/sandcastle_dev/lua/" .. path)
	return chunk (...)
end

function dev.require (name)
	if package.loaded [name] == nil then dev.load ("includes/modules/" .. name .. ".lua", name) end
	return package.loaded [name]
end

dev.load ("sandcastle_dev/hotswap.lua")
dev.load ("sandcastle_dev/sv.lua")
print ("dev workbench loaded from the " .. dev.loadedFrom .. " addon")
