-- vfs on any gamemode: foundation first (foundation/sh_init.lua, once however often it is
-- included), then the library, and its default mount table on GMod's own file functions and
-- clock, for the gamemode and the addons to mount their folders on as they load.
AddCSLuaFile ()
AddCSLuaFile ("includes/modules/vfs.lua")
include ("foundation/sh_init.lua")
require ("vfs")
vfs.DefaultMounts = vfs.DefaultMounts or vfs.New (vfs.CreateGModPort (), vfs.CreateGModClock ())
