# A map entity's keyvalues, inputs and outputs

How every scripted entity (SENT) in this project takes its keyvalues and answers its inputs. Use it
for every new entity, and move an existing entity to it when you change that entity's I/O. The
model is `addons/nextsoldier/lua/entities/info_annotator.lua`.

## The pattern

```lua
-- A keyvalue's text as what it holds; text that is no number is none, so the default holds.
local function ParseNumber (value) return tonumber (value) end
-- as Source reads a flag (atoi): a whole number other than 0
local function ParseFlag (value) return (tonumber (value) or 0) ~= 0 end

-- Its keyvalues by their lower-case names (a map's are case-free), each with its parser.
local KEYVALUES =
{
	avoidfactor   = ParseNumber,
	startdisabled = ParseFlag
}

-- Its outputs by their lower-case names, each to the name it is fired by.
local OUTPUTS = { ondropped = "OnDropped", onexpired = "OnExpired" }

function ENT:KeyValue (key, value)
	key = string.lower (key)
	-- GMod sets a map's keyvalues before Initialize
	self.kv = self.kv or {}
	if KEYVALUES [key] then
		self.kv [key] = KEYVALUES [key] (value)
	elseif OUTPUTS [key] then
		self:StoreOutput (OUTPUTS [key], value)
	end
end

function ENT:Initialize ()
	self.kv = self.kv or {}
	-- read self.kv.x here; a nil one means the entity's own default
end

-- Its inputs, named as Source's entities name theirs: InputX for the input X.
function ENT:InputEnable () ... end
function ENT:InputDrop (value) ... end

-- Its inputs by their lower-case names (a map's I/O is case-free).
local INPUTS =
{
	enable = ENT.InputEnable,
	drop   = ENT.InputDrop
}

function ENT:AcceptInput (name, activator, caller, value)
	local input = INPUTS [string.lower (name)]
	if not input then return false end
	input (self, value, activator, caller)
	return true
end
```

## The rules

- **Keyvalues go through one table.** `KEYVALUES` maps each lower-case name to a parser, and
  `ENT:KeyValue` is only a lookup, never an `if` chain of names. A map, Hammer and `SetKeyValue` may
  spell a name in any case, so lower-case it first.
- **A parser either gives a value or gives nil.** Text that isn't a value gives nil, so the
  entity's default applies (`tonumber (value)`, never `tonumber (value) or 0`: a 0 replaces the
  default and may divide by it). Name the parsers by what they read (`ParseNumber`, `ParseFlag`,
  `ParseVector`…), one per kind of value, never one per key. They stay one-liners local to the
  file, so an entity's tests can load its file without loading a library first.
- **A derived entity extends its base's I/O.** Its `KeyValue` hands a key it doesn't know to
  `BaseClass.KeyValue`, and its `AcceptInput` hands an input it doesn't have to
  `BaseClass.AcceptInput`, so its own tables list only what it adds.
- **A stub that accepts what it doesn't know** (`ws_stub_point`: it keeps every keyvalue and
  every `On*` output so a map's connections resolve) is the one exception. It can't list its keys,
  so it says so in its header.
- **Parsed values live in `self.kv`.** It is created in both `KeyValue` and `Initialize`,
  because GMod sets a map's keyvalues before `Initialize` runs, and an entity made by
  `ents.Create` may get none at all.
- **Outputs go through `OUTPUTS`**, each lower-case name mapped to the name it is fired by
  (`ondropped = "OnDropped"`), and are stored under that name. GMod's `StoreOutput` and
  `TriggerOutput` match names exactly, so an output stored under the lower-case name never fires.
- **Each input is a method, `ENT:InputX`**, as in Source's `CBaseEntity::InputX`, taking
  `(value, activator, caller)`, as many of them as it needs. It can be called and tested
  directly, apart from the I/O system.
- **`INPUTS` comes after the methods it names**, since it reads `ENT.InputX` as the file loads,
  and maps each lower-case input name to its method. `AcceptInput` lower-cases the name, calls
  the method with `self`, returns `true` for an input it has, and returns `false` for one it
  doesn't so the engine's own handling runs.
- **An input fed text a mapper wrote** (`InputDrop`'s `"kind target radius"`) parses that text in
  its own method. When the text is bad, it does nothing and says so with `ErrorNoHalt`.
- **An entity in `addons/sandcastle/sandcastle.fgd`** keeps its FGD entry the same as `KEYVALUES`,
  `INPUTS` and `OUTPUTS`, which `tests/fgd_sandcastle_test.lua` checks.
