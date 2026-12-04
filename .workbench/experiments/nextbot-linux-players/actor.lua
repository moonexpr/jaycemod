-- Acceptance 2: a bot player's components answer from Lua; the engine calls the methods, counted.
local engine = nextbot2.engine
NB5A = { count = {} }
local function counter (name, answer)
	return function (self, ply, ...)
		NB5A.count [name] = (NB5A.count [name] or 0) + 1
		NB5A.last = NB5A.last or {}
		NB5A.last [name] = { ... }
		return answer
	end
end
local took =
{
	locomotion = engine.Actor (NB5.ply, "locomotion", { Update = counter ("loco.Update"), GetRunSpeed = counter ("loco.GetRunSpeed", 123) }),
	body = engine.Actor (NB5.ply, "body", { Update = counter ("body.Update"), GetSolidMask = counter ("body.GetSolidMask") }),
	vision = engine.Actor (NB5.ply, "vision", { Update = counter ("vision.Update"), GetMaxVisionRange = counter ("vision.GetMaxVisionRange", 1500) })
}
NB5A.t0 = CurTime ()
timer.Simple (2, function () NB5A.done = CurTime () - NB5A.t0 end)
return util.TableToJSON ({ took = took, actors = engine.Actors (NB5.ply) })
