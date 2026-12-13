-- Sandcastle's keyvalues: foundation's KeyValues reader embedded, and the tree of a
-- text beside it.
local T = dofile ("tests/harness.lua")
local PATH = "addons/sandcastle/gamemodes/sandcastle/gamemode/includes/modules/keyvalues.lua"

-- The file run as the gamemode includes it, with foundation loaded or (hidden) not: the global
-- keyvalues it leaves, the harness's put back after.
local function Load (withFoundation)
	local global, loaded = keyvalues, package.loaded.keyvalues
	keyvalues, package.loaded.keyvalues = nil, nil
	local env = setmetatable ({},
		{
			__index = function (_, key)
				if key ~= "encoding" or withFoundation then return _G [key] end
			end,
			__newindex = _G
		}
	)
	setfenv (assert (loadfile (PATH)), env) ()
	local left = keyvalues
	keyvalues, package.loaded.keyvalues = global, loaded
	return left
end

-- Sandcastle's own copy, as a server with no foundation has it.
local KeyValues = Load (false)
local Foundation = encoding.keyvalues

-- Every pair a reader visits, a line each: "a/b: key = value".
local function Pairs (read, text)
	local seen = {}
	read (text, function (path, key, value)
		seen [#seen + 1] = table.concat (path, "/") .. ": " .. key .. " = " .. value
	end)
	return table.concat (seen, "\n")
end

local TEXTS =
{
	plain = "Root { a 1 b 2 }",
	quoted = "\"Root Key\" { \"a key\" \"a value\" }",
	nested = "Root { Outer { Inner { deep 1 } after 2 } last 3 }",
	repeated = "Root { Wave { a 1 } Wave { a 2 } }",
	comments = "// first\nRoot // the root\n{\n\ta 1 // one\n\t// b 2\n}\n",
	escapes = "Root { a \"line\\nbreak\" b \"tab\\there\" c \"a \\\"quote\\\"\" d \"back\\\\slash\" e \"\\q\" }",
	linebreak = "Root { a \"two\nlines\" }",
	keyless = "{ a 1 }",
	toplevel = "#base robot_standard.pop\nRoot { a 1 }",
	tight = "Root{a\"1\"b{c 2}}",
	unclosedquote = "Root { a \"runs to the end }",
	empty = ""
}

T.test ("Read answers as foundation's reader does, pair for pair", function ()
	for name, text in pairs (TEXTS) do
		T.eq (Pairs (KeyValues.Read, text), Pairs (Foundation.Read, text), name)
	end
end)

T.test ("Read visits each pair with the keys of the blocks it is in", function ()
	T.eq (Pairs (KeyValues.Read, TEXTS.nested), "Root/Outer/Inner: deep = 1\nRoot/Outer: after = 2\nRoot: last = 3", "nested")
end)

local function Tree (text)
	local tree, why = KeyValues.Tree (text)
	assert (tree, why)
	return tree
end

T.test ("a tree keeps the text's entries in order, a value a string or a block", function ()
	local tree = Tree ("Root { a 1 Inner { b 2 } c 3 }")
	T.eq (#tree,        1,      "one entry at the top")
	T.eq (tree [1].key, "Root", "its key")
	local root = tree [1].value
	T.eq (#root,                    3,       "the root's entries")
	T.eq (root [1].key,             "a",     "the first's key")
	T.eq (root [1].value,           "1",     "and value")
	T.eq (root [2].key,             "Inner", "a block's key")
	T.eq (root [2].value [1].key,   "b",     "its entry")
	T.eq (root [2].value [1].value, "2",     "and value")
	T.eq (root [3].value,           "3",     "what follows the block")
end)

T.test ("a tree keeps what Read cannot tell: empty blocks, and blocks of one key apart", function ()
	local root = Tree ("Root { Wave { } Wave { a 1 } Wave { a 2 } }") [1].value
	T.eq (#root,                    3,   "three blocks")
	T.eq (#root [1].value,          0,   "the empty one")
	T.eq (root [2].value [1].value, "1", "the second's own")
	T.eq (root [3].value [1].value, "2", "the third's own")
end)

T.test ("a pair at the top is an entry beside the root, and an empty text an empty tree", function ()
	local tree = Tree (TEXTS.toplevel)
	T.eq (tree [1].key,                  "#base",              "the pair's key")
	T.eq (tree [1].value,                "robot_standard.pop", "and value")
	T.eq (tree [2].key,                  "Root",               "the root after it")
	T.eq (#Tree (""),                    0,                    "nothing")
	T.eq (#Tree ("// only a comment\n"), 0,                    "a comment alone")
end)

T.test ("a tree's strings are read as Read reads them: quotes, escapes, comments", function ()
	local root = Tree (TEXTS.escapes) [1].value
	T.eq (root [1].value,                   "line\nbreak", "\\n")
	T.eq (root [3].value,                   "a \"quote\"", "\\\"")
	T.eq (root [5].value,                   "q",           "any other escaped character is itself")
	T.eq (#Tree (TEXTS.comments) [1].value, 1,             "a commented pair is no entry")
end)

T.test ("each entry knows the line its key is on", function ()
	local tree = Tree ("// header\nRoot\n{\n\ta 1\n\n\tInner\n\t{\n\t\tb \"two\nlines\"\n\t\tc 3\n\t}\n}\n")
	local root = tree [1].value
	T.eq (tree [1].line,           2,  "the root")
	T.eq (root [1].line,           4,  "a pair")
	T.eq (root [2].line,           6,  "a block, by its key")
	T.eq (root [2].value [1].line, 8,  "a pair in it")
	T.eq (root [2].value [2].line, 10, "after a value over two lines")
end)

local function Malformed (text)
	local tree, why = KeyValues.Tree (text)
	T.eq (tree, nil, "no tree of: " .. text)
	return why
end

local function Has (text, part)
	T.eq (text:find (part, 1, true) ~= nil, true, part .. ": " .. text)
end

T.test ("text that is no tree gives nil and why, with its line", function ()
	Has (Malformed ("Root {\n a 1\n"),           "line 1: the block opened here is never closed")
	Has (Malformed ("Root {\n Inner {\n a 1 }"), "line 1")
	Has (Malformed ("Root { }\n}"),              "line 2: a } closes no block")
	Has (Malformed ("\n{ a 1 }"),                "line 2: a { with no key before it")
	Has (Malformed ("Root { a }"),               "key 'a' has no value")
	Has (Malformed ("Root {\n a 1\n b\n}"),      "line 3: key 'b' has no value")
	Has (Malformed ("Root"),                     "line 1: key 'Root' has no value")
	Has (Malformed (TEXTS.unclosedquote),        "never closed")
end)

-- A tree as plain text, to compare two readers' answers.
local function Shape (block)
	local out = {}
	for i = 1, #block do
		local entry = block [i]
		local value = entry.value
		if type (value) == "table" then value = "{" .. Shape (value) .. "}" end
		out [i] = entry.key .. "@" .. entry.line .. "=" .. value
	end
	return table.concat (out, " ")
end

T.test ("Tree answers as foundation's does, trees and refusals alike", function ()
	local texts = { "Root {\n a 1\n", "Root { }\n}", "\n{ a 1 }", "Root {\n a 1\n b\n}", "Root" }
	for _, text in pairs (TEXTS) do texts [#texts + 1] = text end
	for _, text in ipairs (texts) do
		local ours, why = KeyValues.Tree (text)
		local theirs, theirWhy = Foundation.Tree (text)
		T.eq (ours and Shape (ours), theirs and Shape (theirs), "the tree of: " .. text)
		T.eq (why,                   theirWhy,                  "why not: " .. text)
	end
end)

T.test ("the global keyvalues is foundation's where foundation has loaded, Sandcastle's copy where not", function ()
	T.eq (Load (true),             Foundation, "one KeyValues for both")
	T.eq (KeyValues ~= Foundation, true,       "the embedded copy without it")
	T.eq (type (KeyValues.Read), "function")
	T.eq (type (KeyValues.Tree), "function")
	T.eq (keyvalues, Foundation, "and so in the harness, as on a server with foundation")
end)

T.finish ()
