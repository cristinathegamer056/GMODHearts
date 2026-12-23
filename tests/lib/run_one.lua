-- Usage: luajit tests/lib/run_one.lua tests/test_x.lua   (cwd = repo root; tools\RunLuaTests.ps1 does this)
package.path = "addon/kh2sora/lua/?.lua;addon/kh2sora/lua/?/init.lua;tests/?.lua;" .. package.path
local check = require("lib.check")
local file = arg[1]
local chunk, err = loadfile(file)
if not chunk then
	print("FAIL " .. file .. ": " .. tostring(err))
	os.exit(1)
end
local ok, e = xpcall(chunk, debug.traceback)
if not ok then
	print("FAIL " .. file .. " (load/run error): " .. tostring(e))
	os.exit(1)
end
print(string.format("%s: %d passed, %d failed", file, check.passed, check.failed))
os.exit((check.failed > 0 or check.passed == 0) and 1 or 0)
