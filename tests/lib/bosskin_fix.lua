-- A made-up boss with more bodies than one, each with the script it is made with (tests of core/bosskin.lua). Scripts and numbers of our own, no KH2 data.
--   K.fight(o) -> t   o = { at = { {x, z} .. } where the fighters stand, max, sheet, edit(def), form = its bodies answer a call to all with an act, for the caller's target (def.kin with), stick(id) (BossRun.new's) }
--   t.run, t.K (run.kin), t.add(arg) -> handle     one more body of kind K.ID, its unit argument 1 = arg (as a script gives it: right after it has made it)
--   t.step(n)      n KH2 frames
--   t.word(h, a)   body h's own work word a:  4 = its handle, 8 = the block all share (55), 12 = its unit argument 1 when its script began, 16 = frames its main thread ran,
--       24 = the caller's record in its "hop" (a call to all), 28 = its own, 32 = the caller's handle, 36 = calls heard, 44 = the command pressed, 48 = by whom, 56 = hits it felt, 64 = its attack that hit
--   t.call(h, set, id, ..) -> answer     an engine call as body h's script makes it
local A = require("lib.bdxasm")
local BdxVM, BdxCall = require("kh2sora.core.bdxvm"), require("kh2sora.core.bdxcall")
for _, m in ipairs({ "math", "obj", "battle", "world", "mob" }) do require("kh2sora.core.bdxcall." .. m) end
local BossRun, Ring = require("kh2sora.core.bossrun"), require("kh2sora.core.ring")
local K = { ID = 9001, GEAR = 9002, PART = 700, GEARPART = 701, W = BdxVM.WORK }

local function count(a) return { "push.d.wp", a }, { "push", 1 }, { "add" }, { "pop.wp", a } end
local function script(sheet, form)
	local src = {}
	local function add(...) for _, v in ipairs({ ... }) do src[#src + 1] = v end end
	add("init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 })
	if sheet == "own" then add({ "push", 0 }, { "syscall", 2, 9 }) else add({ "syscall", 2, 95 }) end
	add({ "push.wp", 0 }, { "push.s", 50 }, { "syscall", 2, 76 }, { "push", 55 }, { "push", 16 }, { "syscall", 2, 21 }, { "pop.wp", 8 },
		{ "push.wp", 400 }, { "syscall", 1, 5 }, { "push", 0x700000 + 0x6F68 }, { "pop.wp", 200 }, -- "hop"
		{ "push.wp", 400 }, { "push.wp", 200 }, { "push", 100 }, { "push", "act" }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", "heard" }, { "push", 0 }, { "push", 0 },
		{ "syscall", 1, 6 }, { "push", 0x64616564 }, { "pop.wp", 208 }, -- "dead"
		{ "push.wp", 400 }, { "push.wp", 208 }, { "push", 300 }, { "push", "act" }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 },
		{ "syscall", 1, 6 }, { "push.wp", 0 }, { "push.wp", 400 }, { "syscall", 1, 7 }, { "push.wp", 0 }, { "push", 1 }, { "syscall", 1, 39 }, { "pop.wp", 12 }, { "ret" })
	if form then
		src[#src] = nil
		add({ "push", 0x6D726F66 }, { "pop.wp", 212 }, { "push.wp", 400 }, { "push.wp", 212 }, { "push", 100 }, { "push", "form" }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 },
			{ "push", 0 }, { "push", 0 }, { "push", 0 }, { "push", 0 }, { "syscall", 1, 6 }, { "ret" })
		add("form"); for _ = 1, 10 do add({ "halt" }) end; add({ "ret" })
	end
	add("main"); add(count(16)); add({ "halt" }, { "b", "main" })
	add("act", { "halt" }, { "b", "act" })
	add("heard", { "pop.wp", 24 }, { "pop.wp", 28 }, { "push.d.wp", 24 }, { "push.d.pop", 4 }, { "pop.wp", 32 }); add(count(36))
	if form then add({ "push.wp", 0 }, { "push.wp", 212 }, { "syscall", 1, 8 }) end -- (it answers with the act "form", which ends by itself)
	add({ "ret" })
	add("rc", { "pop.wp", 40 }, { "pop.wp", 44 }, { "pop.wp", 48 }, { "ret" })
	add("felt", { "pop.wp", 52 }); add(count(56)); add({ "ret" })
	add("hit", { "pop.wp", 64 }, { "pop.wp", 60 }, { "ret" })
	add("late", { "halt" }, { "halt" }, { "halt" }); add(count(68)); add({ "ret" }) -- a thread that ends by itself
	add("ever", { "halt" }, { "b", "ever" })
	return A.asm(src, { triggers = { [0] = "init", [1] = "main", [6] = "felt", [11] = "rc", [15] = "hit" }, work = 5000 })
end
K.SCRIPT, K.L = script("shared")
K.OWN, K.LOWN = script("own")
K.FORM = script("shared", true) -- as SCRIPT, but a call to all is answered with an act of 10 frames

function K.def(o)
	local hp, lv, el = {}, {}, { 100, 100, 100, 100, 100, 100, 100 }
	for i = 1, 32 do hp[i] = 1000 end
	for l = 1, 99 do lv[l] = { 100, 30, 10, 0, 0, 0 } end
	local def = { name = "larxene", entry = K.ID, part = K.PART, bdx = K.SCRIPT, motions_exact = true, motion_sets = {},
		motions = { [0] = { len = 200, loop_top = 0 }, [3] = { len = 40, loop_top = -1, hits = { { start = 0, stop = -1, atkp = 100, group = 1, n = -1, shapes = { { kind = 3, r = 60, at = { 0, 50, 0 } } } } } } },
		captures = { [252] = { len = 30, loop_top = -1 } }, reactions = { { group = 0, cmd = 682, shape = 3, bone = 16384, x = 0, y = 0, z = 0, ph = 0, r = 300, h = 0 } }, fx = { el = { [2] = { loop = true, total = 1000, tail = 10 } } },
		tables = { enmp = { [1] = { id = 1, level = 0, hp = hp, w44 = 0, w46 = 0, elem = el } }, lv = lv, cmd = {}, atkp = { [100] = { power = 10, react = 3, interval = 0 } } },
		kin = { [K.ID] = { name = "larxene", sheet = "shared", max = o.max or 5 },
			[K.GEAR] = { name = "gear", ai = K.OWN, motions = { [0] = { len = 10, loop_top = 0 } }, captures = { [253] = { len = 20, loop_top = -1 } }, sheet = "own", part = K.GEARPART, max = 2 } } }
	if o.form then def.bdx = K.FORM; def.kin[K.ID].with = true end
	if o.edit then o.edit(def) end
	return def
end

function K.fight(o)
	o = o or {}
	local t = { at = o.at or { { 300, 0 } }, log = {} }
	local ids = {}
	for i = 1, #t.at do ids[i] = i end
	t.run = BossRun.new({ bytes = o.form and K.FORM or K.SCRIPT, def = K.def(o), mode = "data", fighters = ids, rng = 7, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 3000 }),
		pos = function(id) local p = t.at[id]; if p then return p[1], 0, p[2] end end, stick = o.stick, log = function(l) t.log[#t.log + 1] = l end })
	t.K = t.run.kin
	local BossKin = require("kh2sora.core.bosskin")
	function t.add(arg, id)
		local h = BossKin.appear(t.K, id or K.ID)
		if h then BossKin.obj(t.K, h).unit_args[1] = arg end
		return h
	end
	function t.step(n) for _ = 1, n or 1 do BossRun.begin_tick(t.run); t.evs = BossRun.frame(t.run); BossRun.end_frame(t.run) end end
	function t.view(h) return BossKin.view(t.K, h) end
	function t.word(h, a) return BdxVM.peek(t.view(h).vm, K.W + a) end
	function t.call(h, set, id, ...) local v = t.view(h); return (BdxCall.get(set, id).fn(v.vm, { ... }, v.ctx, {}) or {})[1] end
	function t.hp() return BdxVM.peek(t.run.vm, t.run.fight.sheet_addr) end
	return t
end
return K
