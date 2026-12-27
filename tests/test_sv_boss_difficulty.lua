-- The bosses' own difficulty (kh2sora_boss_difficulty; plan 2026-12-26 heartless-nobodies, T22): the host's rows on the settings screen and its words, and on the real sv_boss.lua under
-- the stubs of tests/lib/svboss_stub.lua what it does to every hit in the fights of Roxas, Axel and Sephiroth, when it is read, and what it leaves alone. Made-up scripts, no KH2 data.
-- The percentages are read from Difficulty.LIST, never written down here. The spawn menu's list: tests/test_cl_menu_page.lua; by pad: tests/test_cl_setmenu.lua.
local check = require("lib.check")
local D, HostSet, SetMenu = require("kh2sora.core.difficulty"), require("kh2sora.core.hostset"), require("kh2sora.core.setmenu")
local function slurp(p) local f = assert(io.open(p, "rb")); local s = f:read("*a"); f:close(); return s end
local CVAR = "kh2sora_boss_difficulty"

do
	local cv = { kh2sora_feature_bosses = "1", [CVAR] = "1" }
	local env = { str = function(n) return cv[n] or "0" end, def = function(n) return n == CVAR and "1" or cv[n] or "0" end, may_set = true, may_switch = true, sora = true, bosses = "roxas=Roxas;axel=Axel" }
	local rows, PAGE = SetMenu.rows(), nil
	for i, c in ipairs(SetMenu.CATS) do if c.key == "bosses" then PAGE = i end end
	local function page() local st = SetMenu.new(); st.cat = PAGE; return SetMenu.list(st, rows, env), st end
	local function both() -- the row on Gameplay, the one on "Boss battles"
		local a, b
		for _, r in ipairs(rows) do if r.cvar == CVAR then a = r end end
		for _, r in ipairs((page())) do if r.cvar == CVAR then b = r end end
		check.eq(a ~= nil and b ~= nil, true, "both rows")
		return a, b
	end

	check.run("one row on Gameplay under Bosses, the same one on the page Boss battles under the bosses: KH2's four, on Standard, with the table's numbers", function()
		local a, b = both()
		check.eq(a.cat, "play"); check.eq(a.head, "Bosses"); check.eq(b.cat, "bosses")
		local l = (page()); check.eq(#l, 3); check.eq(l[3], b, "the first row calls a boss as ever")
		for _, r in ipairs({ a, b }) do
			check.eq(r.label, "Boss difficulty"); check.eq(r.host, true); check.eq(r.kind, "list")
			local o = r.options(env)
			check.eq(#o, #D.LIST)
			for i, d in ipairs(D.LIST) do
				check.eq(o[i][1], tostring(i - 1)); check.eq(o[i][2], d.label)
				check.eq(o[i].hint:find(d.taken .. " %", 1, true) ~= nil and o[i].hint:find(d.dealt .. " %", 1, true) ~= nil, true, o[i].hint)
				check.eq(table.concat(r.args(env, o[i][1]), " "), "kh2sora_menu_boss_difficulty " .. (i - 1))
			end
			check.eq(r.get(env), tostring(D.STANDARD)); cv[CVAR] = "9"; check.eq(r.get(env), tostring(D.STANDARD), "as the fight takes it"); cv[CVAR] = "1"
		end
	end)
	check.run("its words: every boss, from the next fight on, not the enemies'; on which of the four his own hits change is true for the table", function()
		for _, r in ipairs({ both() }) do
			check.eq(SetMenu.say(r.help, env), "How hard every boss hits, and on Beginner and Critical how hard you hit him. A change counts from the next fight on. Not for Heartless and Nobodies.")
			check.eq(SetMenu.say(r.help, env):find("[;=_*@]"), nil, "KH2's letters have all of it")
		end
		for _, d in ipairs(D.LIST) do check.eq(d.dealt ~= 100, d.label == "Beginner" or d.label == "Critical", d.label) end
	end)
	check.run("a guest sees both grey with the reason; bosses switched off: grey; no boss in the build: only the one on Gameplay", function()
		local a, b = both()
		env.may_set = false; for _, r in ipairs({ a, b }) do check.eq(SetMenu.why(r, env), SetMenu.WHY_SET); check.eq(SetMenu.entry(r, r.get(env), env), "Standard") end; env.may_set = true
		for _, r in ipairs({ a, b }) do check.eq(SetMenu.why(r, env), nil) end
		cv.kh2sora_feature_bosses = "0"; for _, r in ipairs({ a, b }) do check.eq(type(SetMenu.why(r, env)), "string") end; cv.kh2sora_feature_bosses = "1"
		env.bosses = ""; check.eq(#(page()), 0); env.bosses = "roxas=Roxas;axel=Axel"
	end)
	check.run("on the page Boss battles also while a fight is on; with a press of its own it opens the list and sends the choice, the page stays open", function()
		for _, on in ipairs({ false, true }) do
			env.boss_fight = on
			local l, st = page(); st.cur = #l; check.eq(l[#l].cvar, CVAR)
			local function ev(e) return SetMenu.route(st, rows, env, e) end
			ev({}); check.eq(ev({ confirm = true }).run, nil); check.eq(st.drop ~= nil, true, "open")
			ev({ down = true }); ev({ down = true }); local o = ev({ confirm = true })
			check.eq(table.concat(o.run[1], " "), "kh2sora_menu_boss_difficulty 3"); check.eq(o.close, nil)
		end
		env.boss_fight = nil
	end)
	check.run("the search finds it once; a reset of Gameplay brings Standard back", function()
		for _, q in ipairs({ "boss difficulty", "critical", "hard boss" }) do
			local n = 0; for _, r in ipairs(SetMenu.find(rows, q, env)) do if r.cvar == CVAR then n = n + 1 end end; check.eq(n, 1, q)
		end
		cv[CVAR] = "3"; local hit = 0
		for _, c in ipairs(SetMenu.reset(rows, "play", env)) do if table.concat(c, " ") == "kh2sora_menu_boss_difficulty 1" then hit = hit + 1 end end
		check.eq(hit, 1); cv[CVAR] = "1"
	end)
	check.run("it is saved and comes back; outside 0 to 3 it is refused, also from a damaged file; the enemies' stays another one", function()
		local s = HostSet.setting(CVAR)
		check.eq(s ~= nil and s.lo == 0 and s.hi == #D.LIST - 1, true)
		for i = 0, #D.LIST - 1 do check.eq(HostSet.decode(HostSet.encode({ [CVAR] = tostring(i) }))[CVAR], tostring(i)) end
		for _, v in ipairs({ -1, #D.LIST, 1.5, "x" }) do check.eq(HostSet.value(CVAR, v), nil, tostring(v)) end
		local t = HostSet.decode(CVAR .. " 3\nkh2sora_enemy_difficulty 0\n"); check.eq(t[CVAR], "3"); check.eq(t.kh2sora_enemy_difficulty, "0")
		check.eq(HostSet.decode(CVAR .. " 7\n")[CVAR], nil)
	end)
	check.run("made at the start on Standard, replicated, 0 to 3; the host's command sets it; docs/SETTINGS.md and the guide name it with the table's numbers", function()
		check.eq(slurp("addon/kh2sora/lua/autorun/kh2sora_init.lua"):find('CreateConVar%("' .. CVAR .. '", "' .. D.STANDARD .. '", FCVAR_REPLICATED, "[^\n]*", 0, 3%)') ~= nil, true)
		check.eq(slurp("addon/kh2sora/lua/kh2sora/sh_player_class.lua"):find('setInt("kh2sora_set_boss_difficulty", "' .. CVAR .. '", 0, 3,', 1, true) ~= nil, true)
		local line = slurp("docs/SETTINGS.md"):match("| `" .. CVAR .. "` | (%d[^\n]*)")
		check.eq(line ~= nil and line:sub(1, 1), tostring(D.STANDARD), "SETTINGS.md")
		local guide = slurp("docs/PLAYER_GUIDE.md"):match("| %*%*Boss difficulty%*%*[^\n]*")
		check.eq(guide ~= nil, true, "the guide")
		for _, d in ipairs(D.LIST) do for _, t in ipairs({ line, guide }) do check.eq(t:find(d.label, 1, true) ~= nil and t:find(d.taken .. " %", 1, true) ~= nil and t:find(d.dealt .. " %", 1, true) ~= nil, true, d.label .. ": " .. t) end end
		for _, t in ipairs({ line, guide }) do check.eq(t:find("next fight", 1, true) ~= nil, true, t) end
	end)
end

-- ------------------------------------------------------------------ the fight, on the real server files
setfenv(1, require("lib.svboss_stub"))
local A, BossTest, BossFight = require("lib.bdxasm"), require("kh2sora.core.bosstest"), require("kh2sora.core.bossfight")
cv.kh2sora_feature_bosses, cv.kh2sora_feature_axel, cv.kh2sora_feature_sephiroth = "1", "1", "1"
cv.kh2sora_enemy_difficulty = "1"
local function load() assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))() end
load()
local BOSSES = { { "roxas", "data" }, { "axel", "data" }, { "sephiroth", "story" } }
local function up(n, pc) return pc == 100 and n or math.floor((n * pc + 99) / 100) end

-- who: a boss's own name; d: the setting, nil = left as it is; edit(def); n fighters -> his entity, the fighters
local function call(who, d, edit, n)
	if d then cv.kh2sora_boss_difficulty = tostring(d) end
	local def = BossTest.def()
	def.name, def.label = who[1], who[1]
	def.tables.enmp[1].hp[1] = 30000
	def.tables.atkp[BossTest.ATKP].power = 130 -- (a number that all four percentages round)
	if edit then edit(def) end
	KH2Sora.BossRegister(def.name, def)
	players = {}
	for i = 1, n or 1 do players[i] = i == 1 and p1 or i == 2 and p2 or mkply(40 + i, 0, 0) end
	for i, p in ipairs(players) do
		local a = 2 * math.pi * i / #players
		p.pos, p.alive, p.hurt, p.nw2, p.hp, p.max = Vector(100 * math.cos(a), 100 * math.sin(a), 0), true, {}, {}, 100, 100
		function p:Health() return self.hp end
		function p:GetMaxHealth() return self.max end
		function p:SetHealth(h) self.hp = h end
		function p:SetMaxHealth(m) self.max = m end
		function p:HasGodMode() return false end
	end
	logs, chat, now = {}, {}, now + 300
	local was = #made
	cmds.kh2sora_boss_spawn(p1, nil, { who[1], who[2] })
	local b = made[#made]
	check.eq(#made == was + 1 and not b.removed, true, table.concat(logs, " | ") .. table.concat(chat, " | "))
	return b, players
end
local function over(b) hooks["EntityRemoved/kh2sora_boss"](b); b.removed = true; check.eq(count("ERROR"), 0, has("ERROR")) end
local function his(b, l) -- the damage of his next hit on anybody
	for _, p in ipairs(l) do p.hurt = {} end
	for _ = 1, 900 do run(b, 1); for _, p in ipairs(l) do if p.hurt[1] then return p.hurt[1].dmg end end end
	error("he never hit: " .. table.concat(logs, " | "))
end
local function dealt(fn) logs = {}; fn(); local n = 0; for _, l in ipairs(logs) do n = n + (tonumber(l:match("^BOSS hit by=%d+ dmg=(%d+)")) or 0) end; return n end
local OURS = { -- every way sv_combat.lua hands a Sora's hit on: Keyblade, spell, Limit; and one with his Boosts after it
	Keyblade = function(b, p) KH2Sora.BossTakeHit(b, p, { power = 6000, stat = 0 }, 0, 1, nil, 0, 5) end,
	Spell = function(b, p) KH2Sora.BossTakeHit(b, p, { power = 6000, stat = 1, res_el = 1 }, 0, 1, function(k) return k end, 0, 7) end,
	Limit = function(b, p) KH2Sora.BossTakeHit(b, p, { power = 2500, stat = 0 }, 0, 1, nil, 0, 9) end,
}

for _, who in ipairs(BOSSES) do
	check.run(who[1] .. ": his hit on a player and a player's Keyblade, spell and Limit on him, scaled by the table on all four", function()
		local plain
		for _, i in ipairs({ D.STANDARD, 0, 2, 3 }) do
			local d = D.LIST[i + 1]
			local b, l = call(who, i)
			local got = { his = his(b, l) }
			for k, fn in pairs(OURS) do got[k] = dealt(function() fn(b, p1) end) end
			plain = plain or got
			check.eq(plain.his > 1, true, "he hits: " .. plain.his)
			check.eq(got.his, up(plain.his, d.taken), d.label)
			for k in pairs(OURS) do check.eq(plain[k] > 1, true, k); check.eq(got[k], up(plain[k], d.dealt), k .. " " .. d.label) end
			over(b)
		end
	end)
	check.run(who[1] .. ": a change in the middle of his fight does nothing, the next fight has it", function()
		local b, l = call(who, 1)
		local a, k = his(b, l), dealt(function() OURS.Keyblade(b, p1) end)
		cv.kh2sora_boss_difficulty = "3"
		check.eq(his(b, l), a); check.eq(dealt(function() OURS.Keyblade(b, p1) end), k); over(b)
		b, l = call(who); check.eq(his(b, l), up(a, D.LIST[4].taken)); check.eq(dealt(function() OURS.Keyblade(b, p1) end), up(k, D.LIST[4].dealt))
		cv.kh2sora_boss_difficulty = "1"; check.eq(his(b, l), up(a, D.LIST[4].taken), "back to Standard: also only the next"); over(b)
	end)
end

check.run("the enemies' setting changes nothing for a boss; his HP is the same on all four; the log names one that is not Standard", function()
	local who, plain, hp = BOSSES[1], nil, nil
	for e = 0, 3 do
		cv.kh2sora_enemy_difficulty = tostring(e)
		local b, l = call(who, 1); check.eq(count("^BOSS difficulty"), 0)
		local got = his(b, l) .. " " .. dealt(function() OURS.Keyblade(b, p1) end)
		plain = plain or got; check.eq(got, plain); over(b)
	end
	cv.kh2sora_enemy_difficulty = "1"
	for i = 0, 3 do
		local b = call(who, i); local h = has("^BOSS fight fighters="); hp = hp or h; check.eq(h, hp)
		check.eq(count("^BOSS difficulty " .. D.LIST[i + 1].label .. "$"), i == D.STANDARD and 0 or 1); over(b)
	end
end)

check.run("four fighters: everybody's hits and hurts have it", function()
	local base
	for _, i in ipairs({ 1, 3 }) do
		local b, l = call(BOSSES[2], i, nil, 4)
		check.eq(select(2, has("^BOSS fight fighters="):match("fighters=([%d,]+)"):gsub("%d+", "")), 4)
		local got, seen = {}, 0
		for k, p in ipairs(l) do got[k] = dealt(function() OURS.Keyblade(b, p) end); p.hurt = {} end
		run(b, 1500)
		for _, p in ipairs(l) do for _, h in ipairs(p.hurt) do seen = seen + 1; got.his = got.his or h.dmg; check.eq(h.dmg, got.his) end end
		check.eq(seen > 0, true); base = base or got
		check.eq(got.his, up(base.his, D.LIST[i + 1].taken)); for k = 1, 4 do check.eq(got[k], up(base[k], D.LIST[i + 1].dealt)) end
		over(b)
	end
end)

check.run("his Boosts come after it: Combo Boost of the scaled hit, not the other way round", function()
	local b = call(BOSSES[1], 1); local plain = dealt(function() OURS.Keyblade(b, p1) end); over(b)
	b = call(BOSSES[1], 3)
	local seen; KH2Sora.BossTakeHit(b, p1, { power = 6000, stat = 0 }, 0, 1, function(k) seen = k; return k * 2 end, 0, 5)
	local n = dealt(function() KH2Sora.BossTakeHit(b, p1, { power = 6000, stat = 0 }, 0, 1, function(k) return k * 2 end, 0, 5) end)
	check.eq(seen, up(plain, D.LIST[4].dealt)); check.eq(n, seen * 2); over(b)
end)

-- a strike that his script gives the held one (The End: row 1839), and the blade a held one throws in his capture
local function held(strike)
	return function(def)
		local code = {
			"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
			"main", { "push.d.wp", 8 }, { "bnez", "wait" }, { "syscall", 1, 3 }, { "pop.wp", 8 },
			{ "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 252 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "pop.wp", 12 } }
		if strike then
			for _, c in ipairs({ { "push.d.wp", 8 }, { "push", 1839 }, { "push", -1 }, { "push", 0 }, { "syscall", 2, 10 }, { "pop.wp", 28 },
				{ "push.d.wp", 28 }, { "push.wp", 0 }, { "push", 0 }, { "push", 0 }, { "syscall", 2, 17 } }) do code[#code + 1] = c end
		end
		for _, c in ipairs({ "wait", { "halt" }, { "b", "main" } }) do code[#code + 1] = c end
		def.bdx = A.asm(code, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
		def.motions = { [0] = { len = 900, loop_top = 0 } }
		def.captures = { [252] = { len = 40, loop_top = 40, rg = {}, blade = not strike and { { start = 5, stop = 8, atkp = 2034, group = 4, shapes = { { kind = 3, r = 400, h = 400, at = { 0, 90, 0 } } } } } or nil } }
		def.tables.atkp[2034] = { power = 6000, react = 17, ks1 = 30, ks2 = 30, interval = 0, flags = 32 }
		def.tables.atkp[1839] = { power = 6000, react = 0 }
	end
end
check.run("a reaction command's strike and a held one's thrown blade: that player's hits, scaled as his others", function()
	for _, strike in ipairs({ true, false }) do
		local plain
		for _, i in ipairs({ 1, 0, 2, 3 }) do
			local b
			b = call(BOSSES[1], i, held(strike))
			local n = dealt(function() run(b, 20) end)
			plain = plain or n
			check.eq(plain > 1, true, "it hits: " .. table.concat(logs, " | ")); check.eq(n, up(plain, D.LIST[i + 1].dealt), (strike and "strike " or "blade ") .. D.LIST[i + 1].label)
			over(b)
		end
	end
end)

check.run("HP his script takes itself is no hit: Axel's floor and Heartless Angel take the same on all four", function()
	local floor
	for i = 0, 3 do
		cv.kh2sora_boss_difficulty = tostring(i)
		local b, l = call(BOSSES[2], i, function(def)
			local f = require("lib.bossfloor_fix").def({ at = 1 })
			for k, v in pairs(f) do def[k] = v end
			def.name = "axel"
		end)
		run(b, 600); local lost = 100 - l[1].hp
		floor = floor or lost; check.eq(lost > 20, true, "it burns: " .. lost); check.eq(lost, floor, D.LIST[i + 1].label); check.eq(#l[1].hurt, 0); over(b)
	end
	for i = 0, 3 do
		local b, l = call(BOSSES[3], i, function(def)
			def.fighter_hp = true
			def.bdx = A.asm({ "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" }, "main",
				{ "push", 10 }, { "pop.sp", 12 }, "a", { "halt" }, { "push.d.sp", 12 }, { "push", 1 }, { "sub" }, { "dup" }, { "pop.sp", 12 }, { "bnez", "a" },
				{ "syscall", 1, 3 }, { "pop.wp", 36 }, { "push.wp", 32 }, { "syscall", 1, 84 }, { "push", 0 }, { "syscall", 1, 228 }, { "push", 1 }, { "sub" }, { "pop.wp", 20 },
				{ "push.wp", 32 }, { "push", 0 }, { "push.d.wp", 20 }, { "sub" }, { "push", 0 }, { "push", 0 }, { "syscall", 1, 155 }, { "drop" },
				"idle", { "halt" }, { "b", "idle" } }, { triggers = { [0] = "init", [1] = "main" }, work = 512, stack = 512 })
			def.motions = { [0] = { len = 200, loop_top = 0 } }
		end)
		run(b, 9); check.eq(l[1].hp, 100); run(b, 3); check.eq(l[1].hp, 1, D.LIST[i + 1].label); check.eq(count("^BOSS angel"), 1); over(b)
	end
	cv.kh2sora_boss_difficulty = "1"
end)

check.run("a value that is none of the four, or no such setting: Standard", function()
	local b, l = call(BOSSES[1], 1); local a = his(b, l); over(b)
	for _, v in ipairs({ "9", "-1" }) do b, l = call(BOSSES[1], v); check.eq(his(b, l), a, v); over(b) end
	cv.kh2sora_boss_difficulty = nil; load()
	b, l = call(BOSSES[1]); check.eq(his(b, l), a, "none"); over(b)
	cv.kh2sora_boss_difficulty = "1"; load()
end)
