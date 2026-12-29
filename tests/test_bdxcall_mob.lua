-- The engine calls only Heartless and Nobodies name (core/bdxcall/mob.lua). A made-up script (core/bosstest.lua) and numbers, no KH2 data;
-- their real scripts: only with KH2SORA_MOB_GEN = a folder with boss_shadow.lua .. (SKIP without it; KH2SORA_MOB_FRAMES = how long, 14400).
local check = require("lib.check")
local BdxVM, BdxCall = require("kh2sora.core.bdxvm"), require("kh2sora.core.bdxcall")
for _, g in ipairs({ "math", "obj", "battle", "world", "seph", "mob" }) do require("kh2sora.core.bdxcall." .. g).install(BdxCall) end
local MobRun, MobGen, MobWorld = require("kh2sora.core.mobrun"), require("kh2sora.core.mobgen"), require("kh2sora.core.mobworld")
local BossTest, BossFight, BossObj, BossRun = require("kh2sora.core.bosstest"), require("kh2sora.core.bossfight"), require("kh2sora.core.bossobj"), require("kh2sora.core.bossrun")
local f2b, b2f = BdxVM.f2b, BdxVM.b2f
local def, row = BossTest.mob()
MobGen.adopt("test", def, row)
local REC, V, NAME = 0x300, 0x340, 0x380 -- script memory

local function make(n, world)
	local at, ids = {}, {}
	for i = 1, n do at[i] = { 100 * i, 0, 0 }; ids[i] = i end
	local m = MobRun.new({ def = def, level = 1, ids = ids, rng = 7, registry = BdxCall, world = world or (MobWorld.new({ x = 0, y = 0, z = 0 })),
		pos = function(id) local p = at[id]; if p then return p[1], p[2], p[3] end end })
	local t = { m = m, vm = m.run.vm, o = m.run.boss, fight = m.run.fight, at = at }
	BdxVM.poke(t.vm, REC + 4, t.o.handle)
	function t.call(set, id, args) return (BdxCall.get(set, id).fn(t.vm, args, m.run.ctx, {}) or {})[1] end
	function t.vec(x, y, z, w) for i, v in ipairs({ x, y, z, w or 1 }) do BdxVM.poke(t.vm, V + 4 * i - 4, f2b(v)) end return V end
	function t.ev(kind) local out = {}; for _, e in ipairs(t.o.events) do if e[1] == kind then out[#out + 1] = e end end return out end
	return t
end
local function str(t, s)
	s = s .. ("\0"):rep(8 - #s % 4)
	for i = 0, #s - 4, 4 do local a, b, c, d = s:byte(i + 1, i + 4); BdxVM.poke(t.vm, NAME + i, a + 256 * b + 65536 * c + 16777216 * d) end
	return NAME
end

check.run("each of the calls is there, with where it comes from", function()
	for _, c in ipairs({ { 0, 79 }, { 1, 2 }, { 1, 68 }, { 1, 90 }, { 1, 92 }, { 1, 104 }, { 1, 105 }, { 1, 119 }, { 1, 127 }, { 1, 309 }, { 2, 88 } }) do
		local r = BdxCall.get(c[1], c[2])
		check.eq(r ~= nil, true, c[1] .. "," .. c[2]); check.eq(r.tag:find(check.EXE) ~= nil, true, c[1] .. "," .. c[2] .. " " .. r.tag)
	end
	check.eq(BdxCall.get(0, 15) ~= nil and BdxCall.get(0, 15).tag, "EXE")
	check.eq(BdxCall.get(1, 309).group, "seph", "who has it already keeps it")
end)

check.run("without Sephiroth's group 1,309 is there too: every fighter, nobody else", function()
	local reg = {}
	local C = { get = function(s, i) return reg[s * 1000 + i] end, register = function(_, s, i, fn, tag) reg[s * 1000 + i] = { fn = fn, tag = tag } end }
	require("kh2sora.core.bdxcall.mob").install(C)
	check.eq(reg[1309] ~= nil, true)
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = make(n)
		local function is(h) return reg[1309].fn(t.vm, { h }, t.m.run.ctx, {})[1] end
		for i = 1, n do check.eq(is(BossFight.handle(t.fight, i)), 1) end
		check.eq(is(t.o.handle), 0); check.eq(is(0), 0)
	end
end)

check.run("the story has not begun; what it drops and what it shouts are events", function()
	local t = make(1)
	check.eq(t.call(0, 15, { 1234 }), 0)
	do -- the story of who called it (sv_mobtown.lua)
		local w = MobWorld.new({ x = 0, y = 0, z = 0 }); w.story = { [1234] = true }
		local s = make(1, w); check.eq(s.call(0, 15, { 1234 }), 1); check.eq(s.call(0, 15, { 1235 }), 0)
	end
	t.o.events = {}
	t.call(1, 92, { REC, 44 }); t.call(1, 90, { REC, str(t, "surprise"), f2b(2.5) })
	check.eq(t.ev("prize")[1][2], 44); check.eq(t.ev("shout")[1][2], "surprise"); check.eq(t.ev("shout")[1][3], 2.5)
	t.call(1, 92, { 0, 44 }); t.call(1, 90, { 0, NAME, 0 }); check.eq(#t.o.events, 2, "nobody's")
	check.eq(MobRun.frame(t.m)[1][1], "prize", "the glue gets them with the frame")
end)

check.run("moveto: the way to a place without its height, as the wish of this frame; answers how far it is", function()
	local t = make(1)
	t.o.pos.x, t.o.pos.y, t.o.pos.z = 10, -20, 30
	check.near(b2f(t.call(1, 2, { t.o.handle, t.vec(10 + 30, 500, 30 + 40), f2b(20) })), 50, 1e-4)
	check.near(t.o.movement.x, 0.6, 1e-6); check.eq(t.o.movement.y, 0); check.near(t.o.movement.z, 0.8, 1e-6); check.eq(t.o.movement.speed, 20)
	check.eq(b2f(t.call(1, 2, { t.o.handle, t.vec(10, 0, 30), f2b(20) })), 0, "there already")
	t.o.pos.y = 0
	BossObj.move(t.o, 1, t.m.run.world); check.near(t.o.pos.x, 10, 1e-6)
	check.eq(b2f(t.call(1, 2, { 0, V, f2b(20) })), 0)
end)

check.run("loop_top: of a slot, or of the motion that plays", function()
	local t = make(1)
	t.o.motions = { [3] = { len = 50, loop_top = 12 }, [4] = { len = 40, loop_top = 7 } }
	BossObj.motion_start(t.o, 4, 0, 0)
	check.eq(b2f(t.call(1, 68, { REC, 3 })), 12); check.eq(b2f(t.call(1, 68, { REC, -1 })), 7); check.eq(b2f(t.call(1, 68, { REC, 4294967295 })), 7); check.eq(b2f(t.call(1, 68, { 0, 3 })), 0)
end)

check.run("sunk in the floor and out again; act_clear", function()
	local t = make(1)
	t.call(1, 104, { REC }); check.eq(t.o.sunk, true); t.call(1, 105, { REC }); check.eq(t.o.sunk, false)
	t.call(1, 104, { 0 }); t.call(1, 105, { 0 }); t.call(1, 127, { 0 })
	BossObj.act_start(t.o, "dead"); t.o.act_lock = false
	t.call(1, 127, { REC }); check.eq(t.o.act, nil)
end)

check.run("who hit it: the last one, while he is there; else the nearest; nobody: 0", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = make(n)
		check.eq(t.call(2, 88, { REC }), BossFight.handle(t.fight, 1), "the nearest")
		MobRun.hit(t.m, n, 1, { power = 1, react = 0 })
		check.eq(t.call(2, 88, { REC }), BossFight.handle(t.fight, n))
		MobRun.players(t.m, {})
		check.eq(t.call(2, 88, { REC }), 0)
	end
end)

check.run("check_step asks the world; a boss's world has no steps: 0", function()
	local got
	local w = MobWorld.new({ x = 0, y = 0, z = 0 })
	w.step = function(o, v, dist, up, down) got = { o.handle, v[1], v[2], v[3], dist, up, down }; return 2, false end
	local t = make(1, w)
	check.eq(t.call(1, 119, { REC, t.vec(3, 4, 5, 100), f2b(60), f2b(300) }), 2)
	check.eq(table.concat(got, " "), table.concat({ t.o.handle, 3, 4, 5, 100, 60, 300 }, " "))
	check.eq(t.call(1, 119, { 0, V, 0, 0 }), 0)
	t = make(1, require("kh2sora.core.ring").world({ x = 0, y = 0, z = 0, r = 500 }))
	check.eq(t.call(1, 119, { REC, V, f2b(60), f2b(300) }), 0)
end)

check.run("four death effects at once over all of them: the fifth lets the oldest fade in 4 frames (EXE)", function()
	local all = {}
	for i = 1, 6 do
		local t = make(1)
		all[i] = t
		t.o.fx = { [t.o.handle + 16] = { id = 3, age = 0, row = { total = 100 } } }
		t.o.events = {}
		t.call(0, 79, { t.o.handle + 16 })
	end
	for i, t in ipairs(all) do
		local e = t.ev("fx_fade")[1]
		check.eq(e ~= nil, i <= 2, i)
		if e then check.eq(e[2], t.o.handle + 16); check.eq(e[3], 4); check.eq(e.id, 3) end
	end
	all[6].call(0, 79, { 0 }); check.eq(#all[3].ev("fx_fade"), 0, "none is none")
end)

-- ------------------------------------------------------------------ their real scripts and motions
local dir = os.getenv("KH2SORA_MOB_GEN")
for _, name in ipairs(MobGen.LIST) do
	local path = (dir or "") .. "/boss_" .. name .. ".lua"
	local f = dir and io.open(path, "rb")
	if not f then print("SKIP " .. name .. ": KH2SORA_MOB_GEN has no table of it")
	else
		f:close()
		check.run(name .. ": three seeds, four minutes each: it goes on, each act that starts ends, and it dies by its own script", function()
			local d, why = MobGen.def(name, dofile(path))
			check.eq(d ~= nil, true, why)
			check.eq(table.concat(BdxCall.missing(BdxVM.load(d.bdx)), ", "), "", "missing calls")
			local frames = tonumber(os.getenv("KH2SORA_MOB_FRAMES") or "") or 14400
			for seed = 1, 3 do
				local at = { { 400, 0, 0 } }
				local m = MobRun.new({ def = d, level = 1, ids = { 1 }, rng = seed * 999, registry = BdxCall, world = (MobWorld.new({ x = 0, y = 0, z = 0 })),
					pos = function(id) local p = at[id]; if p then return p[1], p[2], p[3] end end,
					log = function(l) if l:find("step limit") or l:find("loop guard") then error(l) end end })
				local o = m.run.boss
				local since, last, longest, which, starts, ends, low, top, floor, slots = 0, nil, 0, "", 0, 0, 0, 0, 0, {}
				for k = 1, frames do
					if k % 900 == 0 then at[1] = { 700 * math.cos(k * seed), 0, 700 * math.sin(k * seed) } end
					BossRun.begin_tick(m.run)
					MobRun.frame(m)
					for _, h in ipairs(MobRun.hits(m)) do BossRun.report_hit(m.run, h.r, h.id, h) end
					BossRun.end_frame(m.run)
					if o.act_th ~= last then
						if last then ends = ends + 1 end
						if o.act_th then starts = starts + 1 end
						last, since = o.act_th, k
					end
					slots[o.motion.slot] = true
					if k - since > longest then longest, which = k - since, tostring(o.act) end
					low, top = math.max(low, o.pos.y), math.min(top, o.pos.y)
					if o.pos.y > -0.01 then floor = k end
					if k - floor >= 600 and not MobGen.ROWS[name].fly then error(("in the air for 10 s: act %s motion %d frame %d y %.1f"):format(tostring(o.act), o.motion.slot, k, o.pos.y)) end
				end
				check.eq(MobRun.state(m), "on"); check.eq(low <= 1e-6, true, "under the floor " .. low)
				check.eq(longest < 1800, true, ("act %s for %d frames"):format(which, longest))
				check.eq(starts > frames / 400, true, starts .. " acts")
				check.eq(starts - ends <= 1, true)
				MobRun.hit(m, 1, 99999, { power = 100, react = 3, kills = true, flags = 32 })
				local gone
				for k = 1, 900 do
					MobRun.frame(m); BossRun.end_frame(m.run)
					if MobRun.state(m) == "gone" then gone = k break end
				end
				check.eq(gone ~= nil and o.left == true, true, "its act dead")
				local s = {}
				for k in pairs(slots) do s[#s + 1] = k end
				table.sort(s)
				print(("RUN %s seed=%d starts=%d ends=%d longest=%d (%s) top=%.0f gone after %s motions %s"):format(name, seed, starts, ends, longest, which, -top, tostring(gone), table.concat(s, " ")))
			end
		end)
	end
end
