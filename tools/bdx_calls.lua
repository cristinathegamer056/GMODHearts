-- Engine-call coverage of a KH2 AI script: how many calls it uses and which have no implementation yet.
--   luajit tools/bdx_calls.lua <file.bdx>     (cwd = repo root)
-- Prints "CALLS total= done= guess= missing=" then one "set,id name" line per missing call.
-- The .bdx comes from the player's own build, never from the repo.
package.path = "addon/kh2sora/lua/?.lua;addon/kh2sora/lua/?/init.lua;" .. package.path
local BdxVM = require("kh2sora.core.bdxvm")
local BdxCall = require("kh2sora.core.bdxcall")
-- group files register on require (plan 2 Tasks 3-6 add theirs here)
require("kh2sora.core.bdxcall.math")
require("kh2sora.core.bdxcall.obj")
require("kh2sora.core.bdxcall.battle")
require("kh2sora.core.bdxcall.world")
require("kh2sora.core.bdxcall.seph")
require("kh2sora.core.bdxcall.org")
require("kh2sora.core.bdxcall.xigbar")
require("kh2sora.core.bdxcall.mob")
local path = arg[1]
if not path then io.stderr:write("usage: luajit tools/bdx_calls.lua <file.bdx>\n"); os.exit(2) end
local f = assert(io.open(path, "rb"), "cannot open " .. path)
local bytes = f:read("*a"); f:close()
local prog = BdxVM.load(bytes)
local missing = BdxCall.missing(prog)
local total, done, guess = BdxCall.stats(prog)
print(("CALLS total=%d done=%d guess=%d missing=%d"):format(total, done, guess, #missing))
for _, m in ipairs(missing) do print(m) end
