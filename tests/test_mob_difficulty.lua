-- The difficulty of Heartless and Nobodies as the host sets it (plan 2026-12-26 heartless-nobodies, T21): the row, its words, who may, and what it reaches. The percentages are read
-- from Difficulty.LIST, never written down here.
local check = require("lib.check")
local D, HostSet, SetMenu = require("kh2sora.core.difficulty"), require("kh2sora.core.hostset"), require("kh2sora.core.setmenu")
local function slurp(p) local f = assert(io.open(p, "rb")); local s = f:read("*a"); f:close(); return s end

do
	local cv = { kh2sora_feature_enemies = "1", kh2sora_enemy_difficulty = "1" }
	local env = { str = function(n) return cv[n] or "0" end, def = function() return "1" end, may_set = true, may_switch = true }
	local row
	for _, r in ipairs(SetMenu.rows()) do if r.cvar == "kh2sora_enemy_difficulty" then row = r end end

	check.run("one row, KH2's four in KH2's order, on Standard; the numbers beside them are the table's, written nowhere else", function()
		check.eq(row ~= nil, true, "the row"); check.eq(row.label, "Enemy difficulty"); check.eq(row.host, true)
		local o = row.options(env)
		check.eq(#o, #D.LIST)
		for i, d in ipairs(D.LIST) do
			check.eq(o[i][1], tostring(i - 1)); check.eq(o[i][2], d.label)
			check.eq(o[i].hint:find(d.taken .. " %", 1, true) ~= nil and o[i].hint:find(d.dealt .. " %", 1, true) ~= nil, true, o[i].hint)
		end
		check.eq(row.get(env), tostring(D.STANDARD)); check.eq(SetMenu.entry(row, row.get(env), env), D.LIST[D.STANDARD + 1].label)
		cv.kh2sora_enemy_difficulty = "9"; check.eq(row.get(env), tostring(D.STANDARD), "as the hits take it"); cv.kh2sora_enemy_difficulty = "1"
		for _, f in ipairs({ "core/setmenu.lua", "cl_menu.lua", "sv_mobcall.lua", "core/mobpage.lua" }) do
			local s = slurp("addon/kh2sora/lua/kh2sora/" .. f); check.eq(s:find("%f[%d]400%f[%D]"), nil, f); check.eq(s:find("%f[%d]125%f[%D]"), nil, f)
		end
	end)
	check.run("its words are true for the table: on which of them his own hits change; not for bosses", function()
		check.eq(SetMenu.say(row.help, env), "How hard Heartless and Nobodies hit, and on Beginner and Critical how hard you hit them. Not for bosses.")
		for _, d in ipairs(D.LIST) do check.eq(d.dealt ~= 100, d.label == "Beginner" or d.label == "Critical", d.label) end
	end)
	check.run("it is saved and comes back; outside 0 to 3 it is refused, also from a damaged file", function()
		local s = HostSet.setting("kh2sora_enemy_difficulty")
		check.eq(s ~= nil and s.lo == 0 and s.hi == #D.LIST - 1, true)
		for i = 0, #D.LIST - 1 do check.eq(HostSet.decode(HostSet.encode({ kh2sora_enemy_difficulty = tostring(i) })).kh2sora_enemy_difficulty, tostring(i)) end
		for _, v in ipairs({ -1, #D.LIST, 1.5, "x" }) do check.eq(HostSet.value("kh2sora_enemy_difficulty", v), nil, tostring(v)) end
		check.eq(HostSet.decode("kh2sora_enemy_difficulty 7\n").kh2sora_enemy_difficulty, nil)
	end)
	check.run("a guest cannot set it; docs/SETTINGS.md and the guide name it with the table's numbers", function()
		env.may_set = false; check.eq(SetMenu.why(row, env), SetMenu.WHY_SET); env.may_set = true
		local line = slurp("docs/SETTINGS.md"):match("| `kh2sora_enemy_difficulty` | (%d[^\n]*)")
		check.eq(line ~= nil and line:sub(1, 1), tostring(D.STANDARD), "SETTINGS.md")
		local guide = slurp("docs/PLAYER_GUIDE.md"):match("| %*%*Enemy difficulty%*%*[^\n]*")
		check.eq(guide ~= nil, true, "the guide")
		for _, d in ipairs(D.LIST) do for _, t in ipairs({ line, guide }) do check.eq(t:find(d.label, 1, true) ~= nil and t:find(d.taken .. " %", 1, true) ~= nil and t:find(d.dealt .. " %", 1, true) ~= nil, true, d.label .. ": " .. t) end end
	end)
end

-- ------------------------------------------------------------------ what it reaches, on the real server files
setfenv(1, require("lib.svboss_stub"))
for k, v in pairs({ kh2sora_feature_enemies = "1", kh2sora_enemy_level = "1", kh2sora_enemy_limit = "500", kh2sora_enemy_admins = "-1", kh2sora_enemy_difficulty = "1", kh2sora_debug_boss = "0" }) do cv[k] = v end
_G.FL_NOTARGET, _G.OBS_MODE_NONE, _G.bit = 65536, 0, require("bit")
_G.math.Clamp = function(v, a, b) return math.min(math.max(v, a), b) end
_G.game.IsDedicated = function() return false end
for _, p in ipairs({ p1, p2 }) do p.IsFlagSet, p.GetObserverMode, p.InVehicle = function() return false end, function() return 0 end, function() return false end end
local create = _G.ents.Create
_G.ents.Create = function(c) local e = create(c); for _, k in ipairs({ "SetHealth", "SetMaxHealth", "SetNoDraw" }) do e[k] = e[k] or function() end end return e end
include("kh2sora/sv_ring.lua")
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_mob.lua"))(); assert(loadfile("addon/kh2sora/lua/kh2sora/sv_mobhit.lua"))()
KH2Sora.MobRegister("test", require("kh2sora.core.bosstest").mob())
local Run = require("kh2sora.core.mobrun")
local function up(n, pc) return pc == 100 and n or math.floor((n * pc + 99) / 100) end
local HITS = { -- every way a Sora's hit reaches it: sv_combat.lua's one line (Keyblade, spell, Limit), and a reaction command's blow that he owns
	Keyblade = function(e, p) KH2Sora.BossTakeHit(e, p, { power = 6000, stat = 0 }, 0, 1, nil, 0, 5) end,
	Spell = function(e, p) KH2Sora.BossTakeHit(e, p, { power = 6000, stat = 1, res_el = 1 }, 0, 1, function(k) return k end, 0, 7) end,
	Limit = function(e, p) KH2Sora.BossTakeHit(e, p, { power = 2500, stat = 0 }, 0, 1, nil, 0, 9) end,
	Reaction = function(e, p)
		local f = KH2Sora.MobFight(e); f.ply[p:UserID()] = p
		f.def.tables.atkp[9999] = f.def.tables.atkp[9999] or { power = 8000, stat = 0 }
		KH2Sora.MobOwnStrike(f, { id = p:UserID(), row = 9999, sub = 0 })
	end,
}
local function lost(way, d)
	cv.kh2sora_enemy_difficulty = tostring(d)
	local e = KH2Sora.MobSpawn("test", Vector(3000, 0, 0), 0)
	local was = Run.hp(KH2Sora.MobOf(e)); HITS[way](e, p1)
	local left = Run.hp(KH2Sora.MobOf(e)); KH2Sora.MobRemove(e, "now"); cv.kh2sora_enemy_difficulty = "1"
	return was - left
end
check.run("a Keyblade's, a spell's, a Limit's and a reaction command's hit on it: scaled by the table", function()
	for way in pairs(HITS) do
		local plain = lost(way, D.STANDARD)
		check.eq(plain > 1, true, way .. " hits: " .. plain)
		for i, d in ipairs(D.LIST) do check.eq(lost(way, i - 1), up(plain, d.dealt), way .. " " .. d.label) end
	end
end)
check.run("a rocket's: the same on all four", function()
	local boom = { GetAttacker = function() return p1 end, GetDamage = function() return 40 end }
	HITS.Rocket = function(e) e:OnTakeDamage(boom) end
	for i = 1, #D.LIST do check.eq(lost("Rocket", i - 1), 40, D.LIST[i].label) end
end)
check.run("it counts at once: changed while it stands there, the next hit on it has it", function()
	local e = KH2Sora.MobSpawn("test", Vector(3000, 0, 0), 0)
	local m = KH2Sora.MobOf(e)
	local function hit() local a = Run.hp(m); HITS.Keyblade(e, p1); return a - Run.hp(m) end
	local a = hit(); cv.kh2sora_enemy_difficulty = "3"; check.eq(hit(), up(a, D.LIST[4].dealt)); cv.kh2sora_enemy_difficulty = "1"; check.eq(hit(), a)
	KH2Sora.MobRemove(e, "now")
end)
check.run("a boss's fight: the same numbers both ways on all four", function()
	cv.kh2sora_feature_bosses = "1"
	KH2Sora.BossRegister("test", require("kh2sora.core.bosstest").def())
	local seen = {}
	for i = 0, #D.LIST - 1 do
		cv.kh2sora_enemy_difficulty = tostring(i)
		p1.pos, p2.pos, p1.hurt, p2.hurt = Vector(100, 0, 0), Vector(-100, 0, 0), {}, {}
		cmds.kh2sora_boss_spawn(p1, nil, { "test", "story" })
		local b = made[#made]; check.eq(b.removed, false, table.concat(logs, " | "))
		for _ = 1, 600 do run(b, 1); if p1.hurt[1] or p2.hurt[1] then break end end
		local h = p1.hurt[1] or p2.hurt[1]
		check.eq(h ~= nil, true, "he hits")
		run(b, 200)
		local was = b:GetBossHp()
		KH2Sora.BossTakeHit(b, p1, { power = 50000 }, nil, 0); run(b, 1)
		seen[i] = h.dmg .. " " .. (was - b:GetBossHp()); check.eq(seen[i], seen[0], D.LIST[i + 1].label)
		check.eq(was - b:GetBossHp() > 0, true, "he is hit")
		cmds.kh2sora_dbg_boss_end(p1); b:Remove()
	end
	cv.kh2sora_enemy_difficulty = "1"
end)
