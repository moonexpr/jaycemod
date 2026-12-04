-- The legs' stacks, their probes' counts and each soldier's GroupPush.
local nb = nextbot2.engine
local function names (stack)
	local out = {}
	for i, frame in ipairs (stack) do out [i] = frame.name .. "@" .. frame.depth end
	return table.concat (out, " ")
end
local x1, y1 = nb.GroupPush (NB5.ply)
local x2, y2 = nb.GroupPush (NB5.ply2)
return util.TableToJSON (
	{
		seconds = NB5L.done,
		started = NB5L.started,
		updates = NB5L.updates,
		stack1 = names (nb.GroupStack (NB5.ply)),
		stack2 = names (nb.GroupStack (NB5.ply2)),
		push1 = { x1, y1 },
		push2 = { x2, y2 },
		apart = NB5.ply:GetPos ():Distance (NB5.ply2:GetPos ()),
		teams = { NB5.ply:Team (), NB5.ply2:Team () },
		panics = nb.Panics ()
	}
)
