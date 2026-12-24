-- More room for LuaJIT's compiled code (project decision, 2026-12-22: on for everyone, with a switch). Pure but for the `jit` it is given.
-- Under GMod: include("kh2sora/core/fastcode.lua"); LuaJIT: require("kh2sora.core.fastcode"). Glue: sh_fastcode.lua.
-- Why: LuaJIT turns Lua that runs often into machine code. Its room for that (1000 pieces, 512 KB) is full after about a minute of a boss fight; it
-- throws all of it away again and again and gives some loops up for good (D-FX-22). Live, second Data Roxas fight: 102 fps -> 139, frames over
-- 20 ms 124 -> 4 a minute (4000 / 8192). It counts for all Lua of that side (client or server), other addons' too.
-- LuaJIT 2.1.0-beta3 (its source, PUBLIC lib_jit.c jit_opt_start, lj_trace.c trace_findfree, lj_mcode.c lj_mcode_limiterr): the two numbers are
-- only stored and are looked at when the next piece is compiled. So they count at once and nothing is thrown away by setting them: no jit.flush. Set back
-- lower, with more compiled than that, LuaJIT empties its room itself, once, when it next compiles something (a short stutter).
-- They cannot be read: what another addon has set before is not known, so this is done once at load, before anything runs, and then only when the
-- switch is moved. An addon that sets its own later wins.
-- One start in some is slow all the same (live: 2 of 11, 113 and 119 fps instead of 137). In the second only the effects' own loops were slow: a lost loop
-- (core/fxjit.lua). The other way a start can be slow, no place for the machine code near LuaJIT's library: core/fastroom.lua. It was not that on the user's
-- PC: 92 % of those addresses are free in a running game. Larger pieces (sizemcode) for good would make THAT worse, so they are not set here.
--   Fast.new(jit) -> F
--   Fast.set(F, on) -> text | nil    text = what was done, for one log line; nil = nothing to do (as it is already)
local Fast = {}
Fast.TRACES, Fast.KB = 4000, 8192        -- THE place for the numbers
Fast.OWN_TRACES, Fast.OWN_KB = 1000, 512 -- LuaJIT 2.1.0-beta3's own (lj_jit.h JIT_PARAMDEF)

function Fast.new(j) return { jit = j, on = nil } end

-- nil = it can be done; else why not
local function cannot(j)
	if type(j) ~= "table" then return "no LuaJIT" end
	if j.arch ~= "x64" then return "only in the 64-bit game" end -- (32 bits: all of the game shares 2 to 4 GB)
	if type(j.opt) ~= "table" or type(j.opt.start) ~= "function" then return "this LuaJIT has no jit.opt.start" end
	return nil
end
local function put(j, traces, kb) return pcall(j.opt.start, "maxtrace=" .. traces, "maxmcode=" .. kb) end

function Fast.set(F, on)
	on = on and true or false
	if F.on == on then return nil end
	local before = F.on
	F.on = on
	local why = cannot(F.jit)
	if why then return "as LuaJIT has it: " .. why end
	if not on and not before then return "as LuaJIT has it: switched off" end -- (never raised: nothing to put back)
	if on then
		local ok, err = put(F.jit, Fast.TRACES, Fast.KB)
		if ok then return ("raised to %d pieces, %d KB"):format(Fast.TRACES, Fast.KB) end
		put(F.jit, Fast.OWN_TRACES, Fast.OWN_KB) -- (one of the two may have been taken)
		F.on = false -- (the switch off and on again tries once more)
		return "as LuaJIT has it: " .. tostring(err)
	end
	local ok, err = put(F.jit, Fast.OWN_TRACES, Fast.OWN_KB)
	return ok and ("back to LuaJIT's own %d pieces, %d KB"):format(Fast.OWN_TRACES, Fast.OWN_KB) or "not set back: " .. tostring(err)
end

return Fast
