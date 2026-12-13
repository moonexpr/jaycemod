-- foundation.encoding.keyvalues: Valve's KeyValues text, read pair by pair.
local T = dofile ("tests/harness.lua")
local KeyValues = encoding.keyvalues

local function Pairs (text)
	local out = {}
	KeyValues.Read (text, function (path, key, value)
		out [#out + 1] = table.concat (path, "/") .. ":" .. key .. "=" .. value
	end)
	return table.concat (out, " | ")
end

T.test ("each pair comes with the keys of the blocks it is in, as written", function ()
	local text = '"lang" { "Language" "English" "Tokens" { "Cap_1" "Checkpoint 1" } }'
	T.eq (Pairs (text), "lang:Language=English | lang/Tokens:Cap_1=Checkpoint 1", "nested")
end)

T.test ("a block with no key before it has an empty key", function ()
	T.eq (Pairs ('{ "a" "b" }'), ":a=b", "unnamed")
end)

T.test ("bare words, comments and blank space", function ()
	local text = "// a comment\nroot\n{\n\tkey value // trailing\n\t\"q\" \"v\"\n}\n"
	T.eq (Pairs (text), "root:key=value | root:q=v", "read alike")
end)

T.test ("quoted strings take the escapes and may span lines", function ()
	T.eq (Pairs ('{ "k" "a\\nb\\t\\"c\\"\\\\" }'), ':k=a\nb\t"c"\\', "escapes")
	T.eq (Pairs ('{ "k" "two\nlines" }'),          ":k=two\nlines",  "spanning lines")
	T.eq (Pairs ('{ "k" "\\q" }'),                 ":k=q",           "an unknown escape is its character")
end)

T.test ("an unterminated string runs to the end", function ()
	T.eq (Pairs ('"k" "open'), ":k=open", "to the end")
end)

local function Tree (text)
	local tree, why = KeyValues.Tree (text)
	assert (tree, why)
	return tree
end

-- A tree on one line: key=value pairs, a block in braces, each with its line.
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

T.test ("a tree keeps the text's entries in order, a value a string or a block", function ()
	T.eq (Shape (Tree ("Root { a 1 Inner { b 2 } c 3 }")), "Root@1={a@1=1 Inner@1={b@1=2} c@1=3}", "nested")
end)

T.test ("a tree keeps what Read cannot tell: empty blocks, and blocks of one key apart", function ()
	T.eq (Shape (Tree ("W { } W { a 1 } W { a 2 }")), "W@1={} W@1={a@1=1} W@1={a@1=2}", "three blocks")
end)

T.test ("a pair at the top is an entry, and an empty text an empty tree", function ()
	T.eq (Shape (Tree ("#base robot.pop\nRoot { a 1 }")), "#base@1=robot.pop Root@2={a@2=1}", "a pair beside the root")
	T.eq (#Tree (""),                                     0,                                  "nothing")
	T.eq (#Tree ("// only a comment\n"),                  0,                                  "a comment alone")
end)

T.test ("a tree's strings are read as Read reads them", function ()
	local text = 'R { a "x\\ny" b "\\q" // c 3\n "d e" "f \\"g\\"" }'
	T.eq (Shape (Tree (text)),            'R@1={a@1=x\ny b@1=q d e@2=f "g"}', "escapes")
	T.eq (Shape (Tree ('R{a"1"b{c 2}}')), "R@1={a@1=1 b@1={c@1=2}}",          "tight")
end)

T.test ("each entry knows the line its key is on", function ()
	local text = "// header\nRoot\n{\n\ta 1\n\n\tInner\n\t{\n\t\tb \"two\nlines\"\n\t\tc 3\n\t}\n}\n"
	T.eq (Shape (Tree (text)), "Root@2={a@4=1 Inner@6={b@8=two\nlines c@10=3}}", "lines")
end)

T.test ("text that is no tree gives nil and why, with its line", function ()
	local function Why (text)
		local tree, why = KeyValues.Tree (text)
		T.eq (tree, nil, "no tree of: " .. text)
		return why
	end
	T.eq (Why ("Root {\n a 1\n"),           "line 1: the block opened here is never closed", "unclosed")
	T.eq (Why ("Root {\n Inner {\n a 1 }"), "line 1: the block opened here is never closed", "the outer one unclosed")
	T.eq (Why ("Root { }\n}"),              "line 2: a } closes no block",                   "a stray }")
	T.eq (Why ("\n{ a 1 }"),                "line 2: a { with no key before it",             "a keyless block")
	T.eq (Why ("Root {\n a 1\n b\n}"),      "line 3: key 'b' has no value",                  "a key before }")
	T.eq (Why ("Root"),                     "line 1: key 'Root' has no value",               "a key at the end")
	T.eq (Why ('Root { a "runs on }'),      "line 1: the block opened here is never closed", "an unclosed quote")
end)

T.test ("a tree of what is no string is refused", function ()
	T.eq (pcall (KeyValues.Tree, {}), false, "a table")
end)

T.finish ()
