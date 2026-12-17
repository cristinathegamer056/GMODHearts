-- core/procmemo.lua: a value that counts until this server process ends. Measured on the dedicated server (2026-12-15):
-- GMod sets every unsaved Lua ConVar back to its default at a map change; a saved one keeps its value, also over a restart.
local check = require("lib.check")
local Memo = require("kh2sora.core.procmemo")

check.run("the value counts in the same process: the stamp moves by up to a second between two reads", function()
	local t = Memo.put("a b/c.lua", 1797318692.03)
	check.eq(Memo.get(t, 1797318692.74), "a b/c.lua")
	check.eq(Memo.get(t, 1797318691.78), "a b/c.lua")
end)
check.run("another process (27 s later in the measurement), an empty or a broken text: nothing", function()
	check.eq(Memo.get(Memo.put("x", 1797318692), 1797318719.5), nil)
	for _, t in ipairs({ "", "0", "x y" }) do check.eq(Memo.get(t, 1797318692), nil, t) end
end)
