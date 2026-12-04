-- A folder entity for the harness's T.LoadEntity (tests/harness_test.lua): its server file,
-- including its shared file and a part beside it, as GMod runs a folder entity's init.lua.
AddCSLuaFile ("shared.lua")
include ("shared.lua")

local Part = include ("parts/part.lua")

ENT.Part = Part.name
ENT.Nested = Part.nested
ENT.Server = SERVER
