-- A made-up boss for the tests of Sephiroth's calls and rules (test_bdxcall_seph, test_pull, test_bossorb, test_bossflash): scripts of our own, no KH2 data.
--   F.run(parts, o) -> t     parts = the assembler's lines after `main` (core/bdxasm.lua); o = { at = { {x, z[, y]} .. }, edit(def), init = lines, triggers = {[key] = label}, world, .. BossRun.new's }
--   t.step(n[, each]) -> hits { f, id, row, refused, r }    each hit is reported as t.how(h) says: "hit" (nil too) or a report_block kind
--   F.real() -> def | nil    a build's own gen (KH2SORA_SEPH_GEN, never git)
local A = require("lib.bdxasm")
local BdxVM, BdxCall = require("kh2sora.core.bdxvm"), require("kh2sora.core.bdxcall")
for _, g in ipairs({ "math", "obj", "battle", "world", "seph" }) do require("kh2sora.core.bdxcall." .. g) end
local BossRun, BossFight, BossGen, Ring = require("kh2sora.core.bossrun"), require("kh2sora.core.bossfight"), require("kh2sora.core.bossgen"), require("kh2sora.core.ring")
local F = { W = BdxVM.WORK, OBJ = 0 }

function F.def(main, o)
	local code = { "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 } }
	local function add(l) for _, c in ipairs(l or {}) do code[#code + 1] = c end end
	add(o.init); add({ { "ret" }, "main" }); add(main); add({ "idle", { "halt" }, { "b", "idle" } }); add(o.more)
	local trig = { [0] = "init", [1] = "main" }
	for k, v in pairs(o.triggers or {}) do trig[k] = v end
	local hp, lv, el = {}, {}, { 100, 100, 100, 100, 100, 100, 100 }
	for i = 1, 32 do hp[i] = 1000 end
	for l = 1, 99 do lv[l] = { 100, 30, 10, 0, 0, 0 } end
	local def = { name = "sephiroth", target_height = 100, bdx = A.asm(code, { triggers = trig, work = 512, stack = 512 }), motions = { [0] = { len = 200, loop_top = 0 } }, motion_sets = {}, motions_exact = true,
		captures = {}, reactions = {}, fx = { el = { [2] = { loop = true, total = 1000, tail = 10 } } },
		tables = { enmp = { [1] = { id = 1, level = 0, hp = hp, w44 = 0, w46 = 0, elem = el } }, lv = lv, cmd = {}, atkp = {} } }
	if o.edit then o.edit(def) end
	return def
end

function F.start(def, o)
	local t = { at = o.at or { { 300, 0 } }, f = 0, log = {}, evs = {}, hits = {} }
	local ids = {}
	for i = 1, #t.at do ids[i] = i end
	t.def = def
	t.run = BossRun.new({ bytes = def.bdx, def = def, mode = "story", level = 80, fighters = ids, rng = o.rng or 7, star = o.star, air = o.air, hp = o.hp, grace = o.grace, visit = o.visit, registry = BdxCall,
		world = o.world or Ring.world({ x = 0, y = 0, z = 0, r = 600 }), dir = o.dir,
		pos = function(id) local p = t.at[id]; if p then return p[1], p[3] or 0, p[2] end end,
		log = function(l) t.all = t.all or {}; t.all[#t.all + 1] = l; if l:find("^BDX") and not l:find("guess") or l:find("^CALL") then t.log[#t.log + 1] = l end end })
	t.fight, t.boss, t.vm = t.run.fight, t.run.boss, t.run.vm
	function t.h(id) return BossFight.handle(t.fight, id) end
	function t.word(n) return BdxVM.peek(t.vm, F.W + n) end
	function t.fl(n) return BdxVM.b2f(t.word(n)) end
	function t.step(n, each)
		local from = #t.hits
		for _ = 1, n or 1 do
			t.f = t.f + 1
			BossRun.begin_tick(t.run)
			for _, e in ipairs(BossRun.frame(t.run)) do e.f = t.f; t.evs[#t.evs + 1] = e end
			for _, h in ipairs(BossRun.hits(t.run)) do
				t.hits[#t.hits + 1] = { f = t.f, id = h.id, row = h.row, refused = h.refused, r = h.r, pos = h.pos }
				local how = h.refused and "invuln" or t.how and t.how(h) or "hit"
				if how == "hit" then BossRun.report_hit(t.run, h.r, h.id, h) else BossRun.report_block(t.run, h.r, h.id, h, how) end
			end
			if each then each(t.f) end
			BossRun.end_frame(t.run)
		end
		local l = {}
		for i = from + 1, #t.hits do l[#l + 1] = t.hits[i] end
		return l
	end
	function t.ev(kind) local l = {}; for _, e in ipairs(t.evs) do if e[1] == kind then l[#l + 1] = e end end return l end
	return t
end
function F.run(main, o) o = o or {}; return F.start(F.def(main, o), o) end

-- a call by hand, as a thread would make it
function F.call(t, set, n, args, th) return (assert(BdxCall.get(set, n), set .. "," .. n .. " has no answer").fn(t.vm, args, t.run.ctx, th or {}) or {})[1] end
function F.vec(t, a, x, y, z, w) for i, v in ipairs({ x, y, z, w or 1 }) do BdxVM.poke(t.vm, a + 4 * i - 4, BdxVM.f2b(v)) end return a end
function F.rec(t, a, h) BdxVM.poke(t.vm, a + 4, h); return a end
function F.get(t, a) return BdxVM.b2f(BdxVM.peek(t.vm, a)), BdxVM.b2f(BdxVM.peek(t.vm, a + 4)), BdxVM.b2f(BdxVM.peek(t.vm, a + 8)) end

function F.real()
	local p = os.getenv("KH2SORA_SEPH_GEN")
	if not p or p == "" then return nil end
	return assert(BossGen.def("sephiroth", dofile(p)))
end
return F
