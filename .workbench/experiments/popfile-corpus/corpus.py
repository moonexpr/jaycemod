#!/usr/bin/env python3
"""Runs a commit's popfile reader over every population file a server can see, and groups its refusals.

    corpus.py SANDCASTLE_COMMIT [INSTANCE]

Reads the reader from the commit's blob (nothing is checked out), sends it to the server in a
Lua chunk through `dt gmod/lua`, and prints the count parsed, warned and refused.
"""
import subprocess
import sys

# the reader's place: a global library (module "popfile") since sandcastle moved it into modules/
READER = "gamemodes/sandcastle/gamemode/includes/modules/popfile.lua"
OLD_# the reader, a global library (module "popfile"): a commit before it moved has it at includes/popfile.lua
READER = "gamemodes/sandcastle/gamemode/includes/modules/popfile.lua"
SANDCASTLE = "addons/sandcastle"

CHECK = r'''
CompileString (SRC, "popfile_corpus") ()
local Popfile = popfile or popfile
local function ReadBase (name) return file.Read ("scripts/population/" .. name, "GAME") end
local files = file.Find ("scripts/population/*.pop", "GAME")
local ok, refused, broke, warned, why = 0, 0, 0, 0, {}
for _, name in ipairs (files) do
	local good, pop = pcall (Popfile.Parse, file.Read ("scripts/population/" .. name, "GAME"), ReadBase, keyvalues.Tree)
	if good then
		ok = ok + 1
		if #pop.warnings > 0 then warned = warned + 1 end
	else
		local err = tostring (pop)
		if Popfile.IsRefusal (err) then refused = refused + 1 else broke = broke + 1 end
		local key = err:gsub ("'[^']*'", "'_'"):gsub ("%d+", "N"):gsub ("^popfile: [%w_]+%.pop: ", "popfile: <base>: ")
		why [key] = why [key] or { n = 0, first = name .. ": " .. err }
		why [key].n = why [key].n + 1
	end
end
local lines = {}
for _, w in pairs (why) do lines [#lines + 1] = string.format ("%4d  %s", w.n, w.first:sub (1, 170)) end
table.sort (lines, function (a, b) return a > b end)
print (string.format ("%d files: %d parsed (%d with warnings), %d refused, %d reader errors", #files, ok, warned, refused, broke))
for i = 1, math.min (#lines, 14) do print (lines [i]) end
'''


def main(argv: list[str]) -> int:
    commit = argv[1]
    instance = argv[2] if len(argv) > 2 else "1"
    shown = subprocess.run(["git", "-C", SANDCASTLE, "show", f"{commit}:{READER}"], capture_output=True, text=True)
    if shown.returncode != 0:
        shown = subprocess.run(
            ["git", "-C", SANDCASTLE, "show", f"{commit}:{OLD_READER}"], check=True, capture_output=True, text=True
        )
    source = shown.stdout
    if "]==]" in source:
        raise SystemExit("the reader's source holds ]==], which the chunk's long string cannot")
    chunk = "local SRC = [==[\n" + source + "]==]\n" + CHECK
    done = subprocess.run(
        ["dt", "gmod/lua", "--instance", instance, "--timeout", "90"], input=chunk, capture_output=True, text=True
    )
    sys.stdout.write(done.stdout)
    sys.stderr.write(done.stderr)
    return done.returncode


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
