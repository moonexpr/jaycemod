-- What a GMod server offers for nav ladders, as data (data/nb2_ladder_probe.txt): the navmesh
-- library's functions, a nav ladder's and a nav area's ladder methods, and the map's ladder
-- entities. Installed as a server autorun by hand for one run; answers dev-nb2-lake's ladder gap.
local lines = {}
local function Say (...) lines [#lines + 1] = table.concat ({ ... }, " ") end
hook.Add ("InitPostEntity", "nb2_ladder_probe", function ()
	timer.Simple (2, function ()
		local keys = {}
		for key, value in pairs (navmesh) do keys [#keys + 1] = key .. (type (value) == "function" and "()" or "") end
		table.sort (keys)
		Say ("navmesh:", table.concat (keys, " "))
		for _, meta in ipairs ({ "CNavLadder", "CNavArea" }) do
			local methods = {}
			for key in pairs (FindMetaTable (meta) or {}) do
				if meta == "CNavLadder" or key:lower ():find ("ladder") then methods [#methods + 1] = key end
			end
			table.sort (methods)
			Say (meta .. ":", table.concat (methods, " "))
		end
		for _, class in ipairs ({ "func_simpleladder", "func_useableladder", "func_ladder", "func_ladderendpoint" }) do
			Say (class, #ents.FindByClass (class))
		end
		file.Write ("nb2_ladder_probe.txt", table.concat (lines, "\n") .. "\n")
	end)
end)
