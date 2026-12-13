-- The workbench's own mounts on vfs (addons/vfs), beside the gamemode's (Wetsands' sh_mounts.lua):
-- W its addon's folder, W/lua the LUA root it serves, which the reload walks the gamemode's and the
-- addons' trees under. Mounting again as the workbench reloads itself changes nothing.
vfs.AddMount ("W",     { MOD = "addons/sandcastle_dev/" })
vfs.AddMount ("W/lua", { LUA = "" })
