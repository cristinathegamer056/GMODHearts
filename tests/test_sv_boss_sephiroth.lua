-- sv_boss.lua under the stubs of tests/lib/svboss_stub.lua, third part: Sephiroth, whom KH2 has only once (Sephiroth plan Task 2). Made-up tables, no KH2 data.
setfenv(1, require("lib.svboss_stub"))

local function server(have, on, level) -- have = { [name] = true }; on = his switch; level = the host's boss level -> the list
	local A = require("lib.bdxasm")
	local bytes = A.asm({ "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" }, "main", { "halt" }, { "b", "main" } },
		{ triggers = { [0] = "init", [1] = "main" }, work = 64 })
	local hp, lv, el = {}, {}, { 100, 100, 100, 100, 100, 100, 100 }
	for i = 1, 32 do hp[i] = 1000 end
	for l = 1, 99 do lv[l] = { 100 + l, 30, 10, 0, 0, 0 } end -- (every level has its own HP)
	local sheet = { id = 1, level = 0, hp = hp, w44 = 0, w46 = 0, elem = el }
	_G.file = { Exists = function(rel) local n = rel:match("^kh2sora/gen/boss_(%w+)%.lua$"); return n ~= nil and have[n] == true end }
	_G.include = function(p)
		local n = p:match("^kh2sora/gen/boss_(%w+)%.lua$")
		if n then return { v = 1, name = n, ai = bytes, motions = { [0] = { len = 200, loop_top = 0 } }, lv = lv, fx = { el = {} }, sheets = { [n == "sephiroth" and "story" or "data"] = sheet } } end
		return assert(loadfile("addon/kh2sora/lua/" .. p))()
	end
	logs, chat = {}, {}
	cv.kh2sora_feature_bosses, cv.kh2sora_feature_axel, cv.kh2sora_feature_sephiroth, cv.kh2sora_debug_tools = "1", "1", on, "0"
	cv.kh2sora_boss_level, cv.kh2sora_boss_ring = level or "49", "500"
	players = { p1 }
	p1.alive, p1.pos, p1.nw2 = true, Vector(100, 0, 0), {}
	assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))()
	local raw = cmds.kh2sora_boss_spawn
	cmds.kh2sora_boss_spawn = function(...) now = now + 2; return raw(...) end
	return g2.kh2sora_boss_list
end
local function call(name, mode) local n = #made; cmds.kh2sora_boss_spawn(p1, nil, { name, mode }); return #made > n and made[#made] or nil end

check.run("everybody may call him, without the debug tools; his level is KH2's 80 whatever the host has set; Sora is as in a Data fight", function()
	for _, level in ipairs({ "49", "1", "99" }) do
		check.eq(server({ roxas = true, sephiroth = true }, "1", level), "roxas=Roxas;sephiroth=Sephiroth")
		local e = call("sephiroth", "story")
		check.eq(e ~= nil, true, tostring(chat[1])); check.eq(e.nw.BossName, "sephiroth")
		check.eq(count("^BOSS spawn sephiroth story level=80 "), 1); check.eq(count("^BOSS fight fighters=1 hp=1800$"), 1, table.concat(logs, " | "))
		check.near(e.nw.RingR, 1525 / 2.54, 1e-6)
		check.eq(count("ERROR"), 0, table.concat(logs, " | "))
	end
end)

check.run("he has no Data fight, and Roxas' Story fight is still not for everybody", function()
	server({ roxas = true, sephiroth = true }, "1")
	check.eq(call("sephiroth", "data"), nil); check.eq(chat[1], "1: There is no such fight against this boss. Spawn him from the spawn menu.")
	check.eq(call("roxas", "story"), nil); check.eq(chat[2], "1: The story fight comes in a later update.")
	check.eq(call("roxas", "data") ~= nil, true); check.eq(count("^BOSS spawn roxas data level=99 "), 1)
end)

check.run("switched off, or not in the build: no button; one line for the missing build; the others go on", function()
	check.eq(server({ roxas = true, axel = true, sephiroth = true }, "0"), "roxas=Roxas;axel=Axel"); check.eq(count("sephiroth"), 0, "not a word of him")
	check.eq(call("sephiroth", "story"), nil); check.eq(chat[1], "1: This boss is switched off on this server.")
	check.eq(server({ roxas = true, axel = true }, "1"), "roxas=Roxas;axel=Axel"); check.eq(count("^BOSS sephiroth none "), 1)
	check.eq(call("sephiroth", "story"), nil); check.eq(chat[1], "1: This boss is not in the server's build.")
	check.eq(call("axel", "data") ~= nil, true); check.eq(count("ERROR"), 0)
end)
