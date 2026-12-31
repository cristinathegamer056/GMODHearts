-- The chain that beats Data Axel (Data Axel plan). Task 5: the thrown blade of a held fighter's capture motion hits the boss, and the
-- script's damage trigger reads which attack it was. Task 6: which reaction commands are on, and where. Made-up script, motions and rows; the shape of `blade` is Task 4's (gen/boss_axel.lua).
local check = require("lib.check")
local A = require("lib.bdxasm")
local BdxVM = require("kh2sora.core.bdxvm")
local BdxCall = require("kh2sora.core.bdxcall")
for _, m in ipairs({ "math", "obj", "battle", "world" }) do require("kh2sora.core.bdxcall." .. m) end
local BossRun, BossObj = require("kh2sora.core.bossrun"), require("kh2sora.core.bossobj")
local BossFight, BossTest = require("kh2sora.core.bossfight"), require("kh2sora.core.bosstest")
local BossCmd = require("kh2sora.core.bosscmd")
local Ring = require("kh2sora.core.ring")
local W = BdxVM.WORK
local PI = math.pi

-- OBJ_INIT: the sheet; the damage trigger: W8 = the attack row it reads, W12 = how many times
local BYTES = A.asm({
	"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
	"main", { "ret" },
	"dmg", { "syscall", 2, 45 }, { "pop.wp", 8 }, { "push.d.wp", 12 }, { "push", 1 }, { "add" }, { "pop.wp", 12 }, { "ret" },
}, { triggers = { [0] = "init", [1] = "main", [6] = "dmg" }, work = 64 })

-- one ball r 100, 250 cm ahead of Sora, 90 up; o.at = { [gfr] = true }: only there in those GFR, else 50 m up
local function ball(first, last, at)
	local tr = {}
	for f = first, last do tr[f] = (not at or at[f]) and { 0, 90, 250 } or { 0, 5000, 250 } end
	return { { kind = 3, r = 100, h = 100, track = tr } }
end
local ONE = { { start = 5, stop = 8, atkp = 2034, group = 4, shapes = ball(5, 7) } }

-- n fighters 300 cm from him (the first ahead of him, he looks to +z), each looks at him
local spots, face
local function setup(n, blade, more) -- more(def): changes to the def (Task 6)
	spots, face = {}, {}
	local ids = {}
	for i = 1, n do
		local a = 2 * PI * (i - 1) / n
		ids[i], spots[i], face[i] = i, { 300 * math.sin(a), 0, 300 * math.cos(a) }, a + PI
	end
	local def = BossTest.def()
	def.bdx, def.motions_exact = BYTES, true
	def.motions = { [0] = { len = 60, loop_top = 0 }, [16] = { len = 28, loop_top = 8 }, [18] = { len = 28, loop_top = 8 } }
	def.captures = { [252] = { len = 40, loop_top = 40, rg = {}, blade = blade or ONE }, [253] = { len = 40, loop_top = 40, rg = {} } }
	def.tables.atkp = { [2033] = { power = 25, react = 17, interval = 4 }, [2034] = { power = 100, react = 17, ks1 = 30, ks2 = 30, interval = 0 } }
	if more then more(def) end
	return BossRun.new({ bytes = def.bdx, def = def, mode = "data", fighters = ids, rng = 7, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 2000 }),
		pos = function(id) local p = spots[id]; if p then return p[1], p[2], p[3] end end, face = function(id) return face[id] end })
end
local function proxy(run, id) return run.world.obj(BossFight.handle(run.fight, id)) end
local function hold(run, id, slot) BossObj.capture(proxy(run, id), slot or 252, 0, slot or 252) end
-- frames of the fight -> every hit, with .f = the GFR of his capture motion; each(i) before, after(i) at the end of a frame
local function play(run, frames, balls, each, after)
	local out = {}
	for i = 1, frames do
		if each then each(i) end
		BossRun.frame(run)
		for _, h in ipairs(BossRun.capture_hits(run, balls)) do
			h.f = math.floor(run.proxies[BossFight.handle(run.fight, h.id)].motion.t)
			out[#out + 1] = h
		end
		BossRun.end_frame(run)
		if after then after(i) end
	end
	return out
end
local function said(hits)
	local t = {}
	for _, h in ipairs(hits) do t[#t + 1] = h.id .. ":" .. h.row .. "@" .. h.f end
	return table.concat(t, " ")
end

check.run("the held one's blade hits him once, by him; the others' never: 1, 4 and 8 fighters", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, who in ipairs({ 1, n }) do
			local run = setup(n)
			hold(run, who)
			local l = play(run, 45)
			check.eq(said(l), who .. ":2034@5", n .. " fighters")
			check.eq(l[1].sub, 0); check.near(l[1].pos[2], -90, 1e-6, "y down")
			check.near(math.sqrt(l[1].pos[1] ^ 2 + l[1].pos[3] ^ 2), 50, 1e-6, "ahead of the one who throws, at his place")
		end
		check.eq(#play(setup(n), 45), 0, "nobody held")
		local run = setup(n); hold(run, 1, 253)
		check.eq(#play(run, 45), 0, "a capture without a blade (Roxas' all)")
	end
	local none = setup(4, { { start = 5, stop = 8, atkp = 999, group = 4, shapes = ball(5, 7) } })
	hold(none, 1); check.eq(#play(none, 45), 0, "a window whose attack row the build has not")
	local run = setup(8); hold(run, 2); hold(run, 7)
	check.eq(said(play(run, 45)), "2:2034@5 7:2034@5", "two held: each his own")
end)

check.run("a window is on from its start to before its stop", function()
	for f, want in pairs({ [4] = 0, [5] = 1, [6] = 1, [7] = 1, [8] = 0 }) do
		local run = setup(1, { { start = 5, stop = 8, atkp = 2034, group = 4, shapes = ball(0, 20, { [f] = true }) } })
		hold(run, 1)
		check.eq(#play(run, 45), want, "in reach at GFR " .. f)
	end
	local run = setup(1, { { start = 30, stop = -1, atkp = 2034, group = 4, shapes = ball(30, 40, { [39] = true }) } })
	hold(run, 1); check.eq(said(play(run, 45)), "1:2034@39", "stop -1: to the motion's end")
end)

check.run("again after the row's Interval; the next window and the next capture are new", function()
	local run = setup(4, { { start = 5, stop = 18, atkp = 2033, group = 4, shapes = ball(5, 17) }, { start = 18, stop = 31, atkp = 2034, group = 4, shapes = ball(18, 30) } })
	hold(run, 3)
	local want = "3:2033@5 3:2033@9 3:2033@13 3:2033@17 3:2034@18 3:2034@19" -- the last blow twice, a frame apart (Rehit.twins; KH2: 21 + 21)
	check.eq(said(play(run, 45)), want)
	hold(run, 3); check.eq(said(play(run, 45)), want, "held again")
	hold(run, 3); play(run, 20); hold(run, 3); check.eq(said(play(run, 45)), want, "taken anew before the last one is over")
end)

check.run("out of reach, turned away, let go, out, gone or he is beaten: none (1, 4 and 8)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local function try(what, change, at)
			local run = setup(n)
			hold(run, n)
			check.eq(#play(run, 45, nil, function(i) if i == (at or 1) then change(run) end end), 0, what .. " " .. n)
		end
		try("out of reach", function() spots[n] = { 0, 0, 700 } end)
		try("turned away", function() face[n] = face[n] + PI end)
		try("let go", function(run) BossRun.let_go(run, n) end, 4)
		try("out", function(run) BossFight.out(run.fight, n, "dead") end, 4)
		try("the last one fell, he stands over the place", function(run) BossFight.out(run.fight, n, "dead"); BossRun.leave(run, n, spots[n][1], 0, spots[n][3]) end, 4)
		try("gone", function() spots[n] = nil end, 4)
		try("beaten", function(run) run.dead = true end, 4)
	end
end)

check.run("from where he is now; a place his script gave him counts instead", function()
	local run = setup(4)
	spots[2] = { 0, 0, 2000 }
	hold(run, 2)
	check.eq(said(play(run, 45, nil, function(i) if i == 4 then spots[2], face[2] = { 300, 0, 0 }, -PI / 2 end end)), "2:2034@5", "he moved")
	hold(run, 2)
	local p = proxy(run, 2)
	p.pinned = true; p.pos.x, p.pos.y, p.pos.z = 0, 0, 900
	check.eq(#play(run, 45), 0, "the script's place is far off")
end)

check.run("the balls on his bones: the first one touched, spheres and upright ellipsoids; without balls his hull, where his body is drawn", function()
	local far, near1, near2 = { x = 0, y = -90, z = -500, r = 25 }, { x = 0, y = -90, z = -70, r = 25 }, { x = 0, y = -90, z = 0, r = 25 }
	local function first(balls, shapes)
		local run = setup(1, shapes and { { start = 5, stop = 6, atkp = 2034, group = 4, shapes = shapes } })
		hold(run, 1)
		local l = play(run, 45, balls)
		return #l == 1 and l[1].ball or #l
	end
	check.eq(first({ far, near1, near2 }), 2); check.eq(first({ far, near2, near1 }), 2); check.eq(first({ far }), 0); check.eq(first({}), 0)
	local two = { ball(5, 5, {})[1], ball(5, 5)[1] }
	check.eq(first({ far, near1 }, two), 2, "the blade's second ball"); check.eq(first(nil, two), 1, "one hit, no ball: his hull")
	local up = { x = 0, y = -290, z = 50, r = 25 }
	check.eq(first({ up }, { { kind = 0, r = 100, h = 100, track = { [5] = { 0, 90, 250 } } } }), 0)
	check.eq(first({ up }, { { kind = 0, r = 100, h = 200, track = { [5] = { 0, 90, 250 } } } }), 1, "half height 200")
	local run = setup(1); hold(run, 1)
	run.boss.motion.body = { x = { [0] = 0 }, y = { [0] = 1000 }, z = { [0] = 0 } }
	check.eq(#play(run, 45), 0, "drawn 10 m up")
	run = setup(1); hold(run, 1); check.eq(play(run, 45)[1].ball, nil)
end)

check.run("the damage trigger reads the attack: the blade's 2034, a plain hit's own number, 0 without one; kind 17 throws him", function()
	local function w(run, a) return BdxVM.peek(run.vm, W + a) end
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, c in ipairs({ { 0, 16 }, { PI, 18 } }) do -- (from the front, from behind)
			local run = setup(n)
			spots[n], face[n] = { 0, 0, 300 * math.cos(c[1]) }, c[1] + PI
			hold(run, n)
			local h = play(run, 12)[1]
			check.eq(BossRun.hit_boss(run, h.id, 50, 0, 17, { atkp = h.row, ks1 = 30, ks2 = 30 }), true)
			check.eq(w(run, 8), 2034); check.eq(w(run, 12), 1); check.eq(run.boss.motion.slot, c[2]); check.eq(BossObj.is_air(run.boss), true, "in the air")
			BossRun.hit_boss(run, 1, 5, 0, 3, { atkp = 131 }); check.eq(w(run, 8), 131)
			BossRun.hit_boss(run, n, 5, 0, 3, { ks1 = 0 }); check.eq(w(run, 8), 0)
			BossRun.hit_boss(run, n, 5, 0, 3, { atkp = 2034, immune = true }); check.eq(w(run, 8), 2034, "an immune hit has its row too")
			BossRun.hit_boss(run, n, 5, 0, 3); check.eq(w(run, 8), 0); check.eq(w(run, 12), 5)
		end
	end
end)

-- ------------------------------------------------------------------ Task 6: which reaction commands are on, and where
-- OBJ_INIT also shuts group 20; the damage trigger opens it for row 2034 and shuts it for every other hit (the way his script does it)
local SHUTS = A.asm({
	"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "push.d.wp", 4 }, { "push", 20 }, { "syscall", 1, 53 }, { "ret" },
	"main", { "ret" },
	"dmg", { "syscall", 2, 45 }, { "push", 2034 }, { "sub" }, { "bnez", "other" }, { "push.d.wp", 4 }, { "push", 20 }, { "syscall", 1, 54 }, { "ret" },
	"other", { "push.d.wp", 4 }, { "push", 20 }, { "syscall", 1, 53 }, { "ret" },
}, { triggers = { [0] = "init", [1] = "main", [6] = "dmg" }, work = 64 })
-- a row as the gen has it: KH2's own numbers (x left, y down, z back)
local function rrow(group, cmd, x, y, z, ph, r) return { group = group, cmd = cmd, shape = 3, bone = 16384, x = x, y = y, z = z, ph = ph, r = r, h = r } end
local function offers(run, cmd)
	local t = {}
	for _, id in ipairs(run.fight.ids) do if BossCmd.view(run.fight, id) == cmd then t[#t + 1] = id end end
	return table.concat(t, " ")
end

-- the last blow of the chain: its group is on by default, his captured motion's range 26 is the gate
local function light(n, who, more)
	local run = setup(n, nil, function(def)
		def.groups0 = 2097155 -- groups 0, 1, 21
		def.reactions = { rrow(21, 443, 0, 0, 0, 120, 500) }
		def.tables.cmd = { [443] = { flags = 64, require = 490 } }
		def.captures[254] = { len = 200, loop_top = 200, rg = { { 26, 107, 172, { 490 } } } }
		if more then more(def) end
	end)
	run.fight.pick = who
	return run
end
-- -> "first..last n" of the GFR of his capture in which he, and nobody else, has it
local function lit(run, who, each)
	local first, last, n = nil, nil, 0
	play(run, 230, nil, each, function()
		local l = offers(run, 443)
		if l == "" then return end
		check.eq(l, tostring(who), "only the held one")
		last = math.floor(proxy(run, who).motion.t)
		first, n = first or last, n + 1
	end)
	return n == 0 and "never" or first .. ".." .. last .. " " .. n
end

check.run("Clear Light: a group that is on by default (gen groups0), in exactly the 65 frames of range 26: 1, 4 and 8 fighters", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, who in ipairs({ 1, n }) do
			local run = light(n, who)
			hold(run, who, 254)
			check.eq(lit(run, who), "107..171 65", n .. " fighters")
		end
		local run = light(n, n); check.eq(lit(run, n), "never", "not held")
		run = light(n, n, function(def) def.groups0 = nil end); hold(run, n, 254)
		check.eq(lit(run, n), "never", "a gen without groups0: only group 0 is on")
		run = light(n, n, function(def) def.captures[254].rg[1][4][1] = 491 end); hold(run, n, 254)
		check.eq(lit(run, n), "never", "the gate is another command's")
	end
end)

check.run("a held fighter is where his capture motion's root has taken him (gen captures[slot].root), from his place or the script's", function()
	-- KH2's shape: the ball 666 left, 550 up, 150 ahead of the place both stand on; r 500
	local function climb(n, root)
		local run = light(n, n, function(def)
			def.reactions = { rrow(21, 443, 666, -430, -150, 120, 500) }
			if root then
				local r = { x = {}, y = {}, z = {}, yaw = {} }
				for g = 0, 200 do r.x[g], r.y[g], r.z[g], r.yaw[g] = g < 120 and 0 or 400, g < 120 and 0 or 300, 0, 0 end
				def.captures[254].root = r
			end
		end)
		spots[n] = { 0, 0, 0 }; face[n] = run.boss.dir
		hold(run, n, 254)
		return run
	end
	for _, n in ipairs({ 1, 4, 8 }) do
		check.eq(lit(climb(n, false), n), "never", "he stands on the floor, 8 m from it")
		check.eq(lit(climb(n, true), n), "120..171 52", "up at the wall from GFR 120 on")
		local run = climb(n, true)
		local p = proxy(run, n)
		spots[n] = { 0, 0, 1900 }; p.pinned = true; p.pos.x, p.pos.y, p.pos.z = 0, 0, 0
		check.eq(lit(run, n), "120..171 52", "the script has put him there; the player himself comes later")
		run = climb(n, true); spots[n] = { 0, 0, 1900 }
		check.eq(lit(run, n), "never", "far off")
		run = climb(n, true); face[n] = face[n] + PI
		check.eq(lit(run, n), "never", "turned round: the root goes the other way")
	end
end)

check.run("the clients' root (BossCmd.hold_root) is the server's (BossObj.root_at) at every time", function()
	local BossCmd = require("kh2sora.core.bosscmd")
	local r = { x = {}, y = {}, z = {}, yaw = {} }
	for g = 0, 30 do r.x[g], r.y[g], r.z[g], r.yaw[g] = 13 * g, g * g, -7 * g + g % 3, -g / 9 end
	for t = -1, 33, 0.37 do
		local a, b = { BossCmd.hold_root(r, t) }, { BossObj.root_at(r, t) }
		for i = 1, 4 do check.near(a[i], b[i], 1e-9, "t " .. t) end
	end
end)

check.run("the end of a hold: he is where the capture motion's root has taken him, turned with it; not when it was cut short", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local function go(frames, root)
			local run = light(n, n, function(def)
				table.insert(def.captures[254].rg, { 13, 0, -1, {} })
				if root then
					local r = { x = {}, y = {}, z = {}, yaw = {} }
					for g = 0, 200 do r.x[g], r.y[g], r.z[g], r.yaw[g] = 350 * g / 200, g, 100 * g / 200, -PI / 2 * g / 200 end
					def.captures[254].root = r
				end
			end)
			spots[n] = { 10, 0, 20 }; face[n] = 0
			hold(run, n, 254)
			local p = proxy(run, n)
			run.boss.attach, run.boss.attach_local = { BossFight.handle(run.fight, n), 16386, 1, 0, 0 }, { 0, 0, 0, 0 } -- (as Axel's script does in 254: no push between the two)
			p.pinned, p.dir = true, 0; p.pos.x, p.pos.y, p.pos.z = 10, 0, 20
			for _ = 1, frames do BossRun.begin_tick(run); BossRun.frame(run); BossRun.end_frame(run) end
			return BossRun.left(run, n), p, run
		end
		check.eq(go(100, true), nil, "held")
		local l, p = go(203, true)
		check.eq(p.capture, false)
		check.near(l.x, 10 - 350, 1e-6); check.near(l.y, -200, 1e-6, "2 m up"); check.near(l.z, 120, 1e-6); check.near(l.yaw, PI / 2, 1e-6)
		check.eq((go(203, false)), nil, "no root: where he stands")
		-- at its end the motion the script has pushed starts in the same frame (Axel's do: 4)
		local q
		l, q, run = go(100, true)
		q.motion.push = { { slot = 0, blend = 0, start = 0 } }
		for _ = 1, 150 do
			BossRun.begin_tick(run); BossRun.frame(run); BossRun.end_frame(run)
			l = BossRun.left(run, n)
			if not q.capture then break end
		end
		check.eq(q.motion.slot, 0); check.near(l and l.x or 0, 10 - 350, 1e-6, "and he is at the end place")
		-- cut short: a hit lets him go, another motion takes its place
		local run
		l, p, run = go(100, true)
		check.eq(BossRun.let_go(run, n), true)
		for _ = 1, 3 do
			BossRun.begin_tick(run); BossRun.frame(run); BossRun.end_frame(run)
			check.eq(BossRun.left(run, n), nil, "let go by a hit")
		end
		l, p, run = go(100, true)
		BossObj.motion_start(p, 0, 0, 0)
		BossRun.begin_tick(run); BossRun.frame(run); BossRun.end_frame(run)
		check.eq(p.capture, false); check.eq(BossRun.left(run, n), nil, "another motion")
	end
end)

check.run("Overtaker: shut by the script, opened by row 2034, shut by the next hit: 1, 4 and 8 fighters", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local run = setup(n, nil, function(def)
			def.bdx = SHUTS
			def.reactions = { rrow(20, 490, 0, 0, 0, 120, 2800) }
			for _, s in ipairs({ 16, 18 }) do def.motions[s].rg = { { 4, 0, -1, { 20 } } } end
		end)
		run.fight.pick = n
		local function hit(row)
			BossRun.hit_boss(run, 1, 5, 0, 17, { atkp = row, ks1 = 30, ks2 = 30 })
			play(run, 3)
			local s = run.boss.motion.slot
			check.eq(s == 16 or s == 18, true, "in a blow: " .. s)
			return offers(run, 490)
		end
		play(run, 3); check.eq(offers(run, 490), "", "no blow")
		check.eq(hit(131), "", n .. ": a blow by any other hit: shut")
		check.eq(hit(2034), tostring(n), n .. ": row 2034 met him: open, for the one he attacks")
		check.eq(hit(131), "", n .. ": the next hit shuts it")
		check.eq(hit(2034), tostring(n), n .. ": and open again")
		BossObj.motion_start(run.boss, 0, 0, 0); play(run, 3); check.eq(offers(run, 490), "", "opened, but no blow motion")
	end
end)

check.run("a row on the object itself: x left, y down, z back of him, whatever way he looks: 1, 4 and 8 fighters", function()
	-- fighter n stands `ahead` and `left` of him, he looks to yaw, `up` cm over the floor
	local function gets(n, yaw, row, ahead, left, up)
		local run = setup(n, nil, function(def) def.reactions, def.motions[0].rg = { row }, { { 4, 0, -1, { row.group } } } end)
		local sn, cs = math.sin(yaw), math.cos(yaw)
		for id = 1, n - 1 do spots[id] = { 0, 0, 0 } end -- (the others all stand under him)
		spots[n] = { ahead * sn - left * cs, 0, ahead * cs + left * sn }
		run.fight.pick = n
		BossObj.set_yaw(run.boss, yaw)
		run.boss.pos.y = -(up or 0)
		BossObj.motion_start(run.boss, 0, 0, 0)
		BossRun.rc_offers(run)
		return offers(run, row.cmd) == tostring(n)
	end
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, yaw in ipairs({ 0, PI / 2, -2.5 }) do
			local far = rrow(23, 444, 0, 0, -750, 120, 200)
			check.eq(gets(n, yaw, far, 750, 0), true, "750 cm in front"); check.eq(gets(n, yaw, far, -750, 0), false, "750 cm behind")
			check.eq(gets(n, yaw, far, 750, 300), false, "beside the ball"); check.eq(gets(n, yaw, far, 0, 0), false, "under him")
			local side = rrow(23, 444, 666, 0, 0, 120, 200)
			check.eq(gets(n, yaw, side, 0, 666), true, "at his left"); check.eq(gets(n, yaw, side, 0, -666), false, "at his right")
			local dive = rrow(24, 444, 0, 550, -267, 120, 400)
			check.eq(gets(n, yaw, dive, 267, 0, 350), true, "on the floor under his dive"); check.eq(gets(n, yaw, dive, -500, 0, 350), false, "behind it")
		end
	end
end)

-- ------------------------------------------------------------------ Task 7b: the held fighter obeys the script
local TURN = 0.2617994 -- rad a GFR: his own TurnSpeed (DATA 03system prty)
local calls
-- the script's two calls on fighter id, as its thread makes them: obj_wish_dir(him, (sin yaw, 0, cos yaw)), obj_move_request(him, (x, 0, z), speed)
local function ask(run, id, yaw, x, z, speed)
	calls = BdxCall.table(run.ctx)
	local h, v = BossFight.handle(run.fight, id), W + 32
	local function vec(a, b, c) for i, n in ipairs({ a, b, c, 1 }) do BdxVM.poke(run.vm, v + 4 * i - 4, BdxVM.f2b(n)) end end
	if yaw then vec(math.sin(yaw), 0, math.cos(yaw)); calls[1][4](run.vm, { h, v }) end
	if speed then vec(x, 0, z); calls[1][89](run.vm, { h, v, BdxVM.f2b(speed) }) end
end
local function wrap(a) return (a + PI) % (2 * PI) - PI end
local function place(run, id) return (BossRun.holds(run)[id] or {}).place end

check.run("a held fighter goes 12 cm a GFR for 34 GFR and turns to the boss at his own speed; nobody else moves or turns: 1, 4 and 8, two at once", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, who in ipairs({ { n }, n > 1 and { 1, n } or nil }) do
			local run = setup(n)
			local from = {}
			for _, id in ipairs(who) do
				face[id] = wrap(face[id] + 1.1); from[id] = face[id] -- 1.1 rad off him
				hold(run, id)
			end
			for g = 1, 38 do
				for id = 1, n do ask(run, id, wrap(2 * PI * (id - 1) / n + PI), 3, 4, g <= 34 and 12 or nil) end -- (asked of everybody)
				BossRun.frame(run); BossRun.end_frame(run)
				for _, id in ipairs(who) do
					local p, k = place(run, id), math.min(g, 34) * 12
					check.eq(p ~= nil, true, "GFR " .. g .. ": the script has him")
					check.near(p.x, spots[id][1] + 0.6 * k, 1e-3, n .. ": x, GFR " .. g); check.near(p.z, spots[id][3] + 0.8 * k, 1e-3, "z"); check.near(p.y, 0, 1e-6)
					check.near(wrap(p.yaw - from[id]), -math.min(1.1, TURN * g), 1e-5, n .. ": facing, GFR " .. g)
				end
				for id = 1, n do
					if id ~= who[1] and id ~= who[2] then
						local q = proxy(run, id)
						check.near(q.pos.x, spots[id][1], 1e-9); check.near(q.pos.z, spots[id][3], 1e-9); check.near(wrap(q.dir - face[id]), 0, 1e-6); check.eq(place(run, id), nil, "free")
					end
				end
			end
		end
	end
end)

check.run("what was asked of a free fighter is gone with the frame; so is what is left when he is let go, falls or his motion ends", function()
	local run = setup(4)
	ask(run, 2, 2, 1, 0, 50)
	BossRun.frame(run); BossRun.end_frame(run)
	hold(run, 2)
	BossRun.frame(run); BossRun.end_frame(run)
	local q = proxy(run, 2)
	check.near(q.pos.x, spots[2][1], 1e-9, "no old request in a new hold"); check.near(wrap(q.dir - face[2]), 0, 1e-6, "no old wish")
	for what, change in pairs({ let_go = function() BossRun.let_go(run, 2) end, out = function() BossFight.out(run.fight, 2, "dead") end }) do
		run = setup(4); hold(run, 2)
		for _ = 1, 5 do ask(run, 2, 0, 1, 0, 12); BossRun.frame(run); BossRun.end_frame(run) end
		check.near(place(run, 2).x, spots[2][1] + 60, 1e-3)
		ask(run, 2, 0, 1, 0, 12); change()
		BossRun.frame(run); BossRun.end_frame(run)
		check.eq(BossRun.holds(run)[2], nil, what)
		local p = run.proxies[BossFight.handle(run.fight, 2)]
		check.eq(p.move_req, nil, what); check.near(p.wish_dir, p.dir, 1e-9, what)
		if what == "let_go" then check.near(proxy(run, 2).pos.x, spots[2][1], 1e-9, "his own place again") end
	end
	run = setup(1); hold(run, 1)
	for _ = 1, 60 do ask(run, 1, 0, 1, 0, 12); BossRun.frame(run); BossRun.end_frame(run) end -- (252 here: 40 GFR)
	check.near(proxy(run, 1).pos.x, spots[1][1], 1e-9, "after the motion's end he is his own")
end)

check.run("his step goes through the world's test (o.held_step), and his turning speed is his form's (o.turn)", function()
	local run = setup(4)
	hold(run, 3)
	local seen = {}
	run.held_step = function(id, x, y, z, tx, ty, tz) seen[#seen + 1] = { id, tx - x, ty - y, tz - z }; return x + math.min(tx - x, math.max(0, spots[3][1] + 100 - x)), y, z end -- a wall 1 m to the left
	run.turn = function(id) return id == 3 and 0.1 or 9 end
	for g = 1, 20 do
		ask(run, 3, wrap(face[3] + 1), 1, 0, 12); BossRun.frame(run); BossRun.end_frame(run)
		check.near(place(run, 3).x, spots[3][1] + math.min(12 * g, 100), 1e-3); check.near(wrap(place(run, 3).yaw - face[3]), math.min(1, 0.1 * g), 1e-5)
	end
	check.eq(#seen, 20); check.eq(seen[1][1], 3); check.near(seen[1][2], 12, 1e-3)
end)

-- org4 lane W: Saix's claymore (obj_hover k 0.7, then each frame obj_set_movement(player, stick, 30)): EXE, its step is the fly's, every 2 GFR
check.run("a held one who hovers walks by his script's wish, softly: v = 0.3 of the wish + 0.7 of the last, every 2 GFR; it glides out; through the world's test; ends with the hold; 1, 4, 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, who in ipairs({ 1, n }) do
			local run = setup(n); hold(run, who)
			local p, seen = proxy(run, who), 0
			run.held_step = function(id, x, y, z, tx, ty, tz) check.eq(id, who); seen = seen + 1; return tx, ty, tz end
			p.vel, p.hover = { 0, 0 }, { k = 0.7, vy = 0 }
			local x, z, v = spots[who][1], spots[who][3], 0
			for g = 1, 20 do
				local on = g <= 10
				p.movement = on and { x = 0.6, y = 0, z = 0.8, speed = 30 } or nil
				BossRun.frame(run); BossRun.end_frame(run)
				if g % 2 == 1 then v = (on and 9 or 0) + 0.7 * v end
				x, z = x + 0.6 * v, z + 0.8 * v
				check.near(place(run, who).x, x, 1e-3, n .. " x " .. g); check.near(place(run, who).z, z, 1e-3)
			end
			check.eq(seen, 20)
			for id = 1, n do if id ~= who then check.eq(place(run, id), nil) end end
			BossRun.let_go(run, who); BossRun.frame(run)
			check.eq(p.hover, nil); check.eq(p.movement, nil)
		end
	end
end)

-- Task 12b: the boss's body and the held one's push each other as any two do (EXE). In Roxas' Reversal both stand on one spot when it begins
check.run("a held one and the boss on one spot are pushed apart: 90 cm along KH2's x, 5 parts of 6 the held one; nobody else moves; 1, 4 and 8, facing anywhere", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, who in ipairs({ 1, n }) do
			local run = setup(n)
			local o = run.boss
			spots[who] = { 40, 0, -70 }; o.pos.x, o.pos.y, o.pos.z = 40, 0, -70
			for id = 1, n do if id ~= who then spots[id] = { 40, 0, -70 } end end -- (free ones on the same spot: their own mover's business)
			hold(run, who); BossRun.frame(run)
			local p = place(run, who)
			check.near(p.x, 40 + 75, 1e-3, n .. ": the held one"); check.near(p.z, -70, 1e-3); check.near(p.y, 0, 1e-6)
			check.near(o.pos.x, 40 - 15, 1e-3, "the boss"); check.near(o.pos.z, -70, 1e-3)
			for _ = 1, 10 do BossRun.end_frame(run); BossRun.frame(run) end
			check.near(place(run, who).x, 115, 1e-3, "once: they are apart now"); check.near(o.pos.x, 25, 1e-3)
			for id = 1, n do if id ~= who then check.eq(place(run, id), nil) end end
		end
	end
end)
check.run("no push while one hangs on the other, for one whose motion has range 31, from a boss without a body; an immovable boss: all of it is the held one's; far apart none", function()
	local function first(change, rg)
		local run = setup(4, nil, function(def) def.captures[252].rg = rg or {} end)
		spots[2] = { 0, 0, 0 }
		hold(run, 2); if change then change(run, run.boss) end
		BossRun.frame(run)
		return place(run, 2) and place(run, 2).x or 0, run.boss.pos.x
	end
	local function eq(x, bx, wx, wb, what) check.near(x, wx, 1e-3, what); check.near(bx, wb, 1e-3, what .. ": the boss") end
	local x, bx = first(); eq(x, bx, 75, -15, "as above")
	x, bx = first(function(run, o) o.attach, o.attach_local = { BossFight.handle(run.fight, 2), 16386, 1, 0, 0 }, { 0, 0, 0, 0 } end, { { 13, 0, -1, {} } }); eq(x, bx, 0, 0, "he hangs on him")
	x, bx = first(nil, { { 31, 0, -1, {} } }); eq(x, bx, 0, -90, "range 31: the held one stays, he takes all of it")
	x, bx = first(function(_, o) BossObj.set_flag(o, 1) end); eq(x, bx, 0, 0, "flag 1: no body")
	x, bx = first(function(_, o) BossObj.set_flag(o, 2) end); eq(x, bx, 90, 0, "flag 2: he does not move")
	x, bx = first(function() spots[2] = { 91, 0, 0 } end); eq(x, bx, 0, 0, "91 cm: no touch")
end)
check.run("a held one who is out of the fight pushes nobody, in the frame he goes out nor later, whatever way he went; the fight goes on: 4 and 8", function()
	for _, n in ipairs({ 4, 8 }) do
		for _, why in ipairs({ "dead", "left", "model" }) do
			for _, at in ipairs({ 0, 1, 5 }) do -- frames held before
				local run = setup(n)
				local o = run.boss
				spots[2] = { 300, 0, 300 }; hold(run, 2)
				for _ = 1, at do BossRun.frame(run); BossRun.end_frame(run) end
				spots[2] = { o.pos.x, 0, o.pos.z }
				local p = proxy(run, 2)
				p.pinned = true; p.pos.x, p.pos.z = o.pos.x, o.pos.z; p.push = p.push or { 0, 0 } -- (on one spot now, where his script has put him)
				if why == "left" then spots[2] = nil end
				BossRun.out(run, 2, why)
				local x, z = o.pos.x, o.pos.z
				for g = 1, 5 do BossRun.frame(run); BossRun.end_frame(run); check.eq(math.abs(o.pos.x - x) + math.abs(o.pos.z - z) < 1e-9, true, n .. " " .. why .. ", held " .. at .. ", frame " .. g .. ": he goes to " .. o.pos.x) end
				check.eq(BossRun.state(run), "on")
			end
		end
	end
end)
check.run("the frame in which his script puts the boss somewhere: no body for his own mover, one again after it, though the glue has not asked yet (a tick of several frames)", function()
	local run = setup(4)
	spots[2] = { 50, 0, 0 }; hold(run, 2)
	local v = W + 32
	for i, n in ipairs({ 50, 0, 0, 1 }) do BdxVM.poke(run.vm, v + 4 * i - 4, BdxVM.f2b(n)) end
	BdxCall.table(run.ctx)[1][148](run.vm, { run.boss.handle, v }) -- obj_set_pos
	BossRun.frame(run); BossRun.end_frame(run)
	-- (his own mover sees no body of his; the held one's runs after it, when KH2's bit is gone)
	check.eq(run.boss.warped, true); check.near(run.boss.pos.x, 50, 1e-6); check.near(place(run, 2).x, 50 - 75, 1e-3)
	BossRun.frame(run); check.near(run.boss.pos.x, 66, 2, "his share, a frame later (and what still overlapped)")
end)
check.run("the push is where the capture motion's root has taken the held one, as his reaction body: not at the place he began", function()
	local function first(rx, spot)
		local run = setup(1, nil, function(def)
			local r = { x = {}, y = {}, z = {}, yaw = {} }
			for g = 0, 40 do r.x[g], r.y[g], r.z[g], r.yaw[g] = rx, 0, 0, 0 end
			def.captures[253].root = r
		end)
		spots[1], face[1] = spot, 0; hold(run, 1, 253)
		BossRun.frame(run)
		return run.boss.pos.x, place(run, 1)
	end
	local x, p = first(400, { 0, 0, 0 }); check.near(x, 0, 1e-6, "4 m to the left of him by now"); check.eq(p, nil)
	x, p = first(400, { 400, 0, 0 }); check.near(x, -15, 1e-3, "on him now, from 4 m"); check.near(p.x, 475, 1e-3)
end)
check.run("the boss comes nearer in his own step: the held one's mover pushes him off in the same frame, the boss's share is in his next step", function()
	local run = setup(1)
	spots[1] = { 0, 0, 100 }; hold(run, 1)
	run.boss.move_req = { x = 0, y = 0, z = 1, speed = 40 } -- (60 cm between them then, 90 are his place)
	BossRun.frame(run)
	local p, b = place(run, 1), run.boss.pos.z
	check.near(b, 40, 1e-3); check.eq(p ~= nil and p.z > 110, true, "pushed on")
	local d = p.z - 100
	BossRun.end_frame(run); BossRun.frame(run)
	check.near(run.boss.pos.z, 40 - d / 5, 1, "a fifth of his way (and what still overlapped)")
end)
check.run("the push goes through the world's test with what the script asks for, in one step", function()
	local run, got = setup(1), {}
	spots[1] = { 0, 0, 0 }; hold(run, 1)
	run.held_step = function(_, x, _, z, tx, ty, tz) got[#got + 1] = { tx - x, tz - z }; return math.min(tx, 60), ty, tz end
	ask(run, 1, nil, 0, 1, 12); BossRun.frame(run)
	check.eq(#got, 1); check.near(got[1][1], 75, 1e-3); check.near(got[1][2], 12, 1e-3); check.near(place(run, 1).x, 60, 1e-3, "a wall")
end)

check.run("a second press while he floats in the capture (range 3): refused by a command with Flags bit 1, so the blade comes out, once", function()
	-- the reaction trigger captures whoever pressed; the row is on all the time
	local PRESS = A.asm({
		"init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" }, "main", { "ret" },
		"rc", { "pop.wp", 16 }, { "pop.wp", 12 }, { "pop.wp", 8 }, { "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 252 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "pop.wp", 20 }, { "ret" },
	}, { triggers = { [0] = "init", [1] = "main", [11] = "rc" }, work = 64 })
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, c in ipairs({ { 2, 3, "1:2034@5", 1 }, { 2, 30, "1:2034@5", 1 }, { 0, 3, "", 45 }, { 2, nil, "", 45 } }) do -- Flags, the range that is on -> the blade's hits, presses taken
			local run = setup(n, nil, function(def)
				def.bdx = PRESS
				def.reactions, def.motions[0].rg = { rrow(23, 444, 0, 0, 0, 120, 2000) }, { { 4, 0, -1, { 23 } } }
				def.tables.cmd = { [444] = { flags = c[1], require = 0 } }
				def.captures[252].rg = c[2] and { { c[2], 0, -1, {} } } or {}
			end)
			run.fight.pick = 1
			BossObj.motion_start(run.boss, 0, 0, 0)
			play(run, 2)
			local taken, last = 0, nil
			local l = play(run, 45, nil, function(i)
				if i > 1 and i > 39 and c[4] == 1 then return end
				check.eq(offers(run, 444), "1", "it stays on his screen, as in KH2")
				local ok, why = BossRun.press(run, 1, 444, BossCmd.RC)
				if ok then taken = taken + 1 else last = why end
			end)
			check.eq(said(l), c[3], n .. " flags " .. c[1] .. " range " .. tostring(c[2])); check.eq(taken, c[4])
			if c[4] == 1 then check.eq(last, "float") end
		end
	end
end)

check.run("a free fighter in the air: a command with Flags bit 1 (444, 490) is refused and stays on his screen, one without it (443, Roxas') is taken: 1, 4 and 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, flags in ipairs({ 2, 0 }) do
			local run = setup(n, nil, function(def)
				def.reactions, def.motions[0].rg = { rrow(23, 444, 0, 0, 0, 120, 2000) }, { { 4, 0, -1, { 23 } } }
				def.tables.cmd = { [444] = { flags = flags, require = 0 } }
			end)
			local up, asked = { [n] = true }, {}
			run.air = function(id) asked[#asked + 1] = id; return up[id] or false end
			run.fight.pick = n
			BossObj.motion_start(run.boss, 0, 0, 0)
			play(run, 2); check.eq(offers(run, 444), tostring(n), "offered in the air too")
			local ok, why = BossRun.press(run, n, 444, BossCmd.RC)
			check.eq(ok, flags == 0, n .. " fighters, flags " .. flags)
			if flags == 2 then
				check.eq(why, "float"); check.eq(BossRun.barred(run, n), true, "dark on his screen"); check.eq(offers(run, 444), tostring(n), "the offer stays")
				play(run, 1); up[n] = nil; check.eq(BossRun.barred(run, n), false)
				check.eq(BossRun.press(run, n, 444, BossCmd.RC), true, "on the floor again"); check.eq(asked[1], n, "asked about the one who pressed")
				up[n] = true; run.air = nil
				play(run, 1); check.eq(BossRun.press(run, n, 444, BossCmd.RC), true, "a glue that does not say: taken")
			else check.eq(#asked, 0) end
		end
	end
	local run = setup(4); check.eq(run.air, nil)
	run = BossRun.new({ bytes = BYTES, def = BossTest.def(), mode = "data", fighters = { 1 }, rng = 7, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 2000 }),
		pos = function() return 0, 0, 0 end, air = function() return true end })
	check.eq(run.air(1), true, "o.air")
end)

check.run("while he holds one in a chain, his commands are that one's, whoever he aims at next: 4 and 8 fighters; a boss without a chain (Roxas): the one he aims at", function()
	for _, n in ipairs({ 4, 8 }) do
		for _, still in ipairs({ false, true }) do
			local run = setup(n, nil, function(def)
				def.chain = not still and require("kh2sora.core.bossgen").CHAIN.axel or nil
				def.reactions, def.motions[0].rg = { rrow(23, 444, 0, 0, 0, 120, 2000) }, { { 4, 0, -1, { 23 } } }
				def.tables.cmd = { [444] = { flags = 2, require = 0 } }
			end)
			run.fight.pick = 2
			BossObj.motion_start(run.boss, 0, 0, 0)
			play(run, 3); check.eq(offers(run, 444), "2", "nobody held: the one he aims at")
			hold(run, 1); run.fight.captured = BossFight.handle(run.fight, 1) -- (as the engine call does)
			require("kh2sora.core.bosschain").begin(run, 1)
			play(run, 3); run.fight.pick = 2; play(run, 1)
			check.eq(offers(run, 444), still and "2" or "1", "held")
			if not still then
				BossCmd.offer(run.fight, 2, 444, BossCmd.RC)
				local ok, why = BossRun.press(run, 2, 444, BossCmd.RC); check.eq(ok, false); check.eq(why, "chain", "an offer from before the hold")
				BossRun.out(run, 1, "dead"); play(run, 3); check.eq(offers(run, 444), "2", "the held one is out")
			else
				play(run, 45); check.eq(offers(run, 444), "2")
			end
		end
	end
end)

-- ------------------------------------------------------------------ Task 12: the chain with friends (core/bosschain.lua). A made-up boss: tests/lib/bosschain_fix.lua
local Chain = require("lib.bosschain_fix")
local function near(l) -- l = { [id] = cm from the middle }: where they stand (nil: 300)
	return function(id, n) local a = 2 * PI * (id - 1) / n; local r = l and l[id] or 300; return { r * math.sin(a), 0, r * math.cos(a) } end
end
-- a fight of n: t.step(frames, each), t.hit(id, react, dmg, kills), t.press(cmd) -> who (waits for it to be offered, to one only), t.at(id's place)
local function party(n, place)
	local t = { n = n, at = {}, log = {} }
	local ids = {}
	for i = 1, n do ids[i], t.at[i] = i, (place or near())(i, n) end
	local def = Chain.def()
	t.run = BossRun.new({ bytes = def.bdx, def = def, mode = "data", fighters = ids, rng = 7, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 2000 }),
		pos = function(id) local p = t.at[id]; if p then return p[1], p[2], p[3] end end, log = function(s) t.log[#t.log + 1] = s; if s:find("rror") or s:find("^BDX") and not s:find("^BDX guess") or s:find("^CALL") then error(s, 0) end end })
	t.boss, t.fight = t.run.boss, t.run.fight
	function t.step(k, each)
		for i = 1, k do
			if each then each(i) end
			BossRun.frame(t.run)
			for _, h in ipairs(BossRun.capture_hits(t.run)) do BossRun.hit_boss(t.run, h.id, 1, 0, 17, { atkp = h.row, ks1 = 30, ks2 = 5 }) end
			BossRun.end_frame(t.run)
			for _, cmd in ipairs({ 444, 490, 443 }) do
				local l = offers(t.run, cmd)
				check.eq(l:find(" "), nil, cmd .. " for more than one: " .. l)
				if t.owner and l ~= "" then check.eq(l, tostring(t.owner), cmd .. " is the owner's") end
			end
		end
	end
	function t.hp() return BdxVM.peek(t.run.vm, t.fight.sheet_addr) end
	function t.hit(id, react, dmg, kills) return BossRun.hit_boss(t.run, id, dmg or 1, 2, react or 3, { ks1 = react == 4 and 30 or 0, ks2 = 5, kills = kills, atkp = 131 }) end
	function t.wait(cmd, max, each) -- -> who has it
		for _ = 1, max or 200 do
			local l = offers(t.run, cmd)
			if l ~= "" then return tonumber(l) end
			t.step(1, each)
		end
	end
	function t.press(cmd, each)
		local who = t.wait(cmd, nil, each)
		check.eq(who ~= nil, true, t.n .. ": " .. cmd .. " is never offered, act " .. tostring(t.boss.act) .. ", slot " .. t.boss.motion.slot)
		check.eq(BossRun.press(t.run, who, cmd, BossCmd.RC), true)
		return who
	end
	function t.held() local s = ""; for id, h in pairs(BossRun.holds(t.run)) do s = s .. id .. ":" .. h.slot .. " " end return s end
	function t.fire() return BossFight.spares(t.fight, true) end
	return t
end
local function another(n, who) return who % n + 1 end

check.run("the chain: all three commands are its owner's, wherever the others stand and hit him; its target too; to the end he is dazed and the fire's pattern is off: 1, 4 and 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = party(n)
		t.owner = t.press(444)
		local own = t.owner
		for id = 1, n do if id ~= own then t.at[id] = { 10 * id, 0, 10 } end end -- (all nearer to him now)
		local function look()
			check.eq(BossFight.pick_target(t.fight), own, "whom he aims at"); BossFight.repick(t.fight)
			check.eq(t.held() == "" or t.held():match("^(%d+):%d+ $") == tostring(own), true, "held: " .. t.held())
		end
		check.eq(t.press(490, look), own); check.eq(t.boss.act, "rc_run_up"); check.eq(t.held(), own .. ":254 ")
		check.eq(t.press(443, look), own); check.eq(t.boss.act, "rc_clear_light"); check.eq(t.fire(), true, "not before its end")
		t.step(88, look); check.eq(t.boss.act, "rc_clear_light")
		t.step(5); check.eq(t.boss.act, "knock_down"); check.eq(t.boss.motion.slot, 191); check.eq(t.fire(), false); check.eq(t.held(), "")
		if n > 1 then t.at[own] = { 0, 0, -1900 } end
		t.step(2); BossFight.repick(t.fight); check.eq(BossFight.pick_target(t.fight) == own, n == 1, "over: rule 7 again")
	end
end)

check.run("a friend's hit does not break the chain, in no frame of it: it takes HP, nothing else; the last ones count again: 4 and 8 fighters", function()
	for _, n in ipairs({ 4, 8 }) do
		for _, react in ipairs({ 3, 4 }) do
			local t = party(n)
			t.owner = t.press(444)
			local w0, k, dealt = Chain.words(t.run).hits, 0, 0
			local function all(i)
				for id = 1, n do
					if id ~= t.owner then
						local hp = t.hp(); t.hit(id, react); dealt = dealt + hp - t.hp(); k = k + 1
					end
				end
				check.eq(t.fight.karma, 0, "no karma"); check.eq(t.fight.last_hitter == nil or t.fight.last_hitter == t.owner, true, "nor the last hitter"); check.eq(Chain.words(t.run).hits <= w0 + 1, true, "his script hears of the blade only")
			end
			t.press(490, all); check.eq(Chain.words(t.run).hits, w0 + 1, "row 2034")
			t.press(443, all); t.step(88, all)
			check.eq(t.boss.act, "rc_clear_light", n .. ", react " .. react); check.eq(dealt, k, "each took its HP")
			t.step(5); check.eq(t.fire(), false); check.eq(t.boss.act, "knock_down"); t.step(2)
			local f = another(n, t.owner)
			t.hit(f, 3); check.eq(Chain.words(t.run).hits, w0 + 2, "after it his script hears of it"); check.eq(t.fight.karma, 2); check.eq(t.boss.motion.slot >= 10 and t.boss.motion.slot < 14, true, "and he flinches")
			check.eq(t.fight.last_hitter, f)
			BdxVM.poke(t.run.vm, t.fight.sheet_addr, 1); local _, spared = t.hit(f, 3, 5, false); check.eq(spared, true)
			t.hit(f, 3, 5, true); check.eq(BossRun.state(t.run), "won", "any fighter's finisher beats him")
		end
	end
end)

check.run("what the friends' hits had filled before the chain does not break him out of it either; alone it does, as in KH2; after it the meter is what is left of it: 1, 4 and 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = party(n)
		t.wait(444); t.fight.karma = 900
		t.owner = t.press(444)
		check.eq(t.wait(490), t.owner)
		local out = false
		t.step(24, function() out = out or t.boss.act == "revenge" end) -- (his blow asks at frame 20; a player needs his time to press)
		check.eq(out, n == 1, n .. ": he breaks out"); check.eq(offers(t.run, 490), n == 1 and "" or tostring(t.owner), n .. ": Overtaker")
		check.eq(t.fight.karma > 800, true, "the meter goes on as ever")
	end
end)

check.run("the owner's own hit after the blade shuts Overtaker, as in KH2, alone and with friends; alone every hit counts: 1, 4 and 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = party(n)
		t.owner = t.press(444)
		check.eq(t.wait(490), t.owner)
		local w, k = Chain.words(t.run).hits, t.fight.karma
		t.hit(t.owner, 3); check.eq(Chain.words(t.run).hits, w + 1); check.eq(t.fight.karma, k + 2)
		t.step(3); check.eq(offers(t.run, 490), "")
	end
end)

check.run("Overtaker not pressed: gone with his blow, he burns and fights on; the next dive may be somebody else's: 1, 4 and 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = party(n)
		local own = t.press(444)
		check.eq(t.wait(490), own)
		local slot = t.boss.motion.slot
		t.step(200, function() if t.boss.motion.slot ~= slot and t.boss.act ~= "dive" then check.eq(offers(t.run, 490), "") end end)
		check.eq(offers(t.run, 490), ""); check.eq(t.fire(), true); check.eq(BossRun.state(t.run), "on"); check.eq(Chain.words(t.run).dives >= 2, true)
		local other = another(n, own)
		t.at[other] = { 5, 0, 5 }
		t.wait(490, 5); t.step(70)
		check.eq(t.press(444), other)
	end
end)

check.run("the owner goes in the middle of it, the friends hit on: no Overtaker for anybody, nobody held; Overtaker's motion plays to its end, Clear Light still puts it out; then a friend's turn: 1, 4 and 8", function()
	local function upto(n, what)
		local t = party(n)
		t.owner = t.press(444)
		if what == "252" then t.step(10) elseif what == "blow" then t.wait(490); if t.held() ~= "" then t.step(25) end
		elseif what == "blade" then t.step(23) else t.press(490); if what == "255" then t.press(443) end t.step(10) end
		return t
	end
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, what in ipairs({ "252", "blade", "blow", "254", "255" }) do
			for _, why in ipairs({ "left", "dead" }) do
				local t = upto(n, what)
				local own, w = t.owner, n .. " " .. what .. " " .. why
				if why == "left" then t.at[own] = nil end
				BossRun.out(t.run, own, why)
				check.eq(t.held(), "", w)
				local rest = what == "254" or what == "255" -- (what he does goes on without an owner)
				check.eq(require("kh2sora.core.bosschain").owner(t.run), nil, w); check.eq(t.run.fight.chain ~= nil, rest, w)
				if n == 1 then check.eq(BossRun.state(t.run), "lost", w)
				else
					t.owner = nil
					local slot, act = t.boss.motion.slot, t.boss.act
					local function look() check.eq(offers(t.run, 490) .. offers(t.run, 443) .. offers(t.run, 444), "", w); check.eq(t.held(), "", w) end
					if rest then
						local k, words = 0, Chain.words(t.run).hits
						t.fight.karma = 900 -- (nor does he break out)
						while t.boss.act == act and k < 200 do
							check.eq(t.boss.motion.slot, slot, w); check.eq(BossFight.pick_target(t.fight) ~= own, true, w .. ": rule 7 again")
							for id = 1, n do if id ~= own then local hp = t.hp(); t.hit(id, k % 2 == 0 and 3 or 4); check.eq(t.hp(), hp - 1, w .. ": HP") end end
							t.step(1); look(); k = k + 1
						end
						check.near(k, what == "254" and 91 or 81, 2, w .. ": to its end"); check.eq(Chain.words(t.run).hits, words, w .. ": his script hears of none"); check.eq(t.run.fight.chain, nil, w)
						t.fight.karma = 0
					else t.step(70, function() check.eq(offers(t.run, 490), "", w); check.eq(t.held(), "", w) end) end
					check.eq(t.fire(), what ~= "255", w .. ": the fire"); if what == "255" then check.eq(t.boss.act, "knock_down", w) end
					local f = another(n, own); if f == own then f = another(n, f) end
					check.eq(t.hit(f, 3), true); check.eq(t.fight.karma, 2, w .. ": a friend's hit counts again")
					local next_ = t.press(444); check.eq(next_ ~= own, true, w)
					t.owner = next_
					check.eq(t.press(490), next_, w .. ": a new chain")
				end
			end
		end
	end
end)

check.run("let go too early in Overtaker (an addon, a command): the chain lasts as long as his way up, then it is over: 1, 4 and 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local t = party(n)
		t.owner = t.press(444); t.press(490); t.step(10)
		check.eq(BossRun.let_go(t.run, t.owner), true); t.step(5); check.eq(t.held(), "")
		for id = 1, n do if id ~= t.owner then t.hit(id, 4) end end
		t.step(60, function() check.eq(t.boss.motion.slot, 241); check.eq(BossFight.pick_target(t.fight), t.owner) end)
		t.step(40); check.eq(t.run.fight.chain, nil)
	end
end)

check.run("a friend is beaten in the chain: out as ever, the chain goes on; the last friend too: 4 and 8", function()
	for _, n in ipairs({ 4, 8 }) do
		local t = party(n)
		t.owner = t.press(444); t.step(10)
		for id = 1, n do if id ~= t.owner and id ~= another(n, t.owner) then BossRun.out(t.run, id, "dead") end end
		check.eq(t.press(490), t.owner); BossRun.out(t.run, another(n, t.owner), "left")
		check.eq(t.press(443), t.owner); t.step(95); check.eq(t.boss.act, "knock_down"); check.eq(BossRun.state(t.run), "on")
	end
end)

check.run("two press Burst Frontier in one tick: one chain, one hold, the other is refused; also in the blow: 4 and 8", function()
	for _, n in ipairs({ 4, 8 }) do
		local t = party(n)
		local own = t.wait(444)
		local f = another(n, own)
		BossCmd.offer(t.fight, f, 444, BossCmd.RC)
		check.eq(BossRun.press(t.run, own, 444, BossCmd.RC), true)
		local ok, why = BossRun.press(t.run, f, 444, BossCmd.RC); check.eq(ok, false); check.eq(why, "chain"); BossCmd.state(t.fight).by[f] = nil
		check.eq(t.held(), own .. ":252 ")
		t.step(3); t.owner = own; t.wait(490); while t.held() ~= "" do t.step(1) end
		check.eq(t.held(), "", "free, in his blow")
		BossCmd.offer(t.fight, f, 490, BossCmd.RC)
		ok, why = BossRun.press(t.run, f, 490, BossCmd.RC); check.eq(ok, false); check.eq(why, "chain"); BossCmd.state(t.fight).by[f] = nil
		check.eq(t.press(490), own)
	end
end)

check.run("any boss, no chain: while the one who used a command is held he is \"the player\"; let go, out or gone: rule 7 again; a hold without a command is rule 7's; 4 and 8", function()
	for _, n in ipairs({ 4, 8 }) do
		local function used(slot)
			local run = setup(n)
			hold(run, 2, slot or 253); run.fight.captured = BossFight.handle(run.fight, 2)
			spots[2] = { 0, 0, 900 }; for id = 1, n do if id ~= 2 then spots[id] = { 10 * id, 0, 10 } end end -- (all nearer than he)
			return run
		end
		local function pick(run) BossFight.repick(run.fight); return BossFight.pick_target(run.fight) end
		local run = used()
		check.eq(pick(run), 1, "no command used: the nearest")
		BossCmd.offer(run.fight, 2, 675, BossCmd.RC)
		check.eq(BossRun.press(run, 2, 675, BossCmd.RC), true)
		run.fight.last_hitter = 3
		for g = 1, 30 do check.eq(pick(run), 2, "frame " .. g); play(run, 1) end
		BossRun.let_go(run, 2); play(run, 1); run.fight.last_hitter = nil; check.eq(pick(run), 1, "let go")
		for what, change in pairs({ out = function(r) BossRun.out(r, 2, "dead") end, gone = function() spots[2] = nil end }) do
			run = used(); BossCmd.offer(run.fight, 2, 675, BossCmd.RC); BossRun.press(run, 2, 675, BossCmd.RC); check.eq(pick(run), 2)
			change(run); check.eq(pick(run), 1, what)
		end
	end
end)

check.run("a boss without a chain (Roxas, any other): nothing begins, nothing is skipped; Axel's numbers", function()
	local BossGen, BossChain = require("kh2sora.core.bossgen"), require("kh2sora.core.bosschain")
	local c = BossGen.CHAIN.axel
	check.eq(c.first, 444); check.eq(c.group, 20)
	for s = 0, 300 do check.eq(c.blows[s] == true, s == 16 or s == 18 or s == 20 or s == 21, s) end
	check.eq(c.acts.rc_run_up and c.acts.rc_clear_light, true); check.eq(BossGen.CHAIN.roxas, nil)
	local g = { v = 1, ai = "x", motions = {}, fx = { el = {} } }
	check.eq(BossGen.def("axel", g).chain, c); check.eq(BossGen.def("roxas", g).chain, nil)
	local run = setup(4)
	BossChain.begin(run, 2); check.eq(BossChain.owner(run), nil); check.eq(BossRun.hit_skips(run, 1), nil); BossChain.tick(run)
end)

-- REAL, opt-in: his own script, rows and captures (KH2SORA_AXEL_GEN = a build's gen/boss_axel.lua, never git). Every Burst Frontier is pressed once, in the
-- first frame it is offered to one who is not held; row 2034 has to meet him. mash: pressed in every frame, held or not
local REAL = os.getenv("KH2SORA_AXEL_GEN")
local function real(n, seed, mash)
	local BossGen = require("kh2sora.core.bossgen")
	local def = assert(BossGen.def("axel", dofile(REAL)))
	local ids, at, look, run = {}, {}, {}, nil
	for i = 1, n do ids[i], at[i] = i, { 60 * (i - 1), 0, 150 } end
	run = BossRun.new({ bytes = def.bdx, def = def, mode = "data", level = 99, fighters = ids, rng = seed, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = def.ring / 2.54, stop = def.stop / 2.54, leap = def.leap / 2.54 }), -- (his room's walls, as sv_boss.lua: a held one too goes no farther than KH2's)
		pos = function(id) local p = at[id]; return p[1], p[2], p[3] end, hurting = function() return false end, star = function() return false end,
		face = function(id) return look[id] or math.atan2(run.boss.pos.x - at[id][1], run.boss.pos.z - at[id][3]) end, log = function(s) if s:find("rror") then error(s) end end })
	local atkp, open, res = run.def_tables.atkp, {}, { pressed = 0, met = 0, twice = 0, cut = 0, far = 0 }
	for g = 1, 6000 do
		BossRun.frame(run)
		for _, h in ipairs(BossRun.capture_hits(run)) do
			local r = atkp[h.row]
			if h.row == 2034 and open[h.id] then
				open[h.id] = open[h.id] + 1
				if open[h.id] == 1 then res.met = res.met + 1 else res.twice = res.twice + 1 end
			end
			BossRun.hit_boss(run, h.id, 1, 0, r.react, { atkp = h.row, ks1 = r.ks1, ks2 = r.ks2 })
		end
		BossRun.end_frame(run)
		local held = BossRun.holds(run)
		for _, id in ipairs(ids) do -- (the glue: the real player goes where the script has him)
			local p = held[id] and held[id].place
			look[id] = p and p.yaw or nil
			if p then res.far = math.max(res.far, math.sqrt(p.x ^ 2 + p.z ^ 2)); at[id] = { p.x, p.y, p.z } end
			if not held[id] then open[id] = nil end
		end
		for _, id in ipairs(ids) do
			if BossCmd.view(run.fight, id) == 444 and (mash or not held[id]) and g < 5900 then -- (time for the last blade)
				if BossRun.press(run, id, 444, BossCmd.RC) then
					if open[id] then res.cut = res.cut + 1 end
					res.pressed, open[id] = res.pressed + 1, 0
				end
			end
		end
	end
	return res
end
if REAL then
	check.run("KH2SORA_AXEL_GEN: Burst Frontier's blade meets him: seeds 1 to 20 with 1, 4 and 8 fighters, pressed once and hammered", function()
		for _, mash in ipairs({ false, true }) do
			for _, n in ipairs({ 1, 4, 8 }) do
				local all, met, good, far, two = 0, 0, 0, 0, 0
				for seed = 1, 20 do
					local r = real(n, seed, mash)
					check.eq(r.cut, 0, "no press starts a hold anew"); check.eq(r.twice <= r.met, true, "at most two attacks a hold (D-BOSS-216)"); two = two + r.twice
					all, met, far = all + r.pressed, met + r.met, math.max(far, r.far)
					if r.pressed > 0 and r.met == r.pressed then good = good + 1 end
				end
				print(("REAL %s, %d fighters: pressed %d, row 2034 met him %d, seeds without a miss %d of 20, farthest %.0f cm"):format(mash and "hammered" or "once", n, all, met, good, far))
				check.eq(met == all and good == 20 and all >= 20, true, n .. " fighters: " .. met .. " of " .. all); check.eq(two >= 0.9 * met, true, "the second one misses only when the first, at the edge, threw him out of reach: " .. two)
			end
		end
	end)
end

if not REAL then print("SKIP his own chain with friends: KH2SORA_AXEL_GEN is not set") return end
local Sim = require("lib.axel_sim")
local axel = assert(require("kh2sora.core.bossgen").def("axel", dofile(REAL)))
local ALL = { [444] = true, [490] = true, [443] = true }
local function sim(n, seed, o)
	o = o or {}
	o.n, o.seed, o.damage, o.press = n, seed, o.damage or 45, o.press or ALL
	local s = Sim.new(axel, o)
	s.lost = {}
	return s
end
local function sound(s, w) check.eq(#s.log, 0, w .. tostring(s.log[1])); check.eq(s.far <= 700.01, true, w .. "he left the ring") end
local function pressed(s, cmd) for i = #s.presses, 1, -1 do if s.presses[i][3] == cmd then return s.presses[i][2], s.presses[i][1] end end end
-- on until that command has been pressed
local function upto(s, cmd, look)
	local k = #s.presses
	s:play(20000, function() if look then look() end return #s.presses > k and s.presses[#s.presses][3] == cmd end)
	check.eq(#s.presses > k, true, cmd .. " was never pressed")
	return s.presses[#s.presses][2]
end

check.run("REAL: everybody hits him all the time: 1, 4 and 8 fighters beat him in every fight; Burst Frontier on fire always leads to Overtaker and Clear Light, by the same fighter", function()
	local press = Sim.PRESS
	local ok, err = pcall(function()
		for _, wait in ipairs({ 10, 30 }) do -- GFR a player needs to press; the one who has a command on his screen does not swing meanwhile (axel_sim.lua busy), all others do
			Sim.PRESS = wait
			for _, n in ipairs({ 1, 4, 8 }) do
				local won, len, outs, chains, owners = 0, {}, 0, 0, {}
				for seed = 1, 10 do
					local w = ("%d fighters, seed %d: "):format(n, seed)
					local s, open, seen = sim(n, seed), nil, 0
					local st = s:play(60 * 400, function()
						for _, id in ipairs(s.ids) do
							local c = BossCmd.view(s.fight, id)
							if (c == 490 or c == 443 or c == 444 and open and next(BossRun.holds(s.run))) and open then check.eq(id, open[1], w .. c .. " is the owner's") end
						end
						for i = seen + 1, #s.presses do
							local p = s.presses[i]
							if p[3] == 444 then open = { p[2], 444, s:fire() }; chains, owners[p[2]] = chains + (open[3] and 1 or 0), true
							else check.eq(p[2], open[1], w .. "the same fighter"); check.eq(p[3], open[2] == 444 and 490 or 443, w); open[2] = p[3] end
						end
						seen = #s.presses
						if open and not s.fight.chain then
							check.eq(open[2] == 443 or not open[3], true, w .. "a chain on fire ended after " .. open[2]); open = nil
						end
						return false
					end)
					sound(s, w)
					if st == "won" then won = won + 1; len[#len + 1] = (s.f - Sim.START) / 60 end
					outs = outs + s:act("knock_down")
				end
				table.sort(len)
				local k = 0; for _ in pairs(owners) do k = k + 1 end
				print(("REAL all hit, press after %d GFR, %d fighters: won %d of 10 in %.0f / %.0f / %.0f s, %d chains on fire, fire out %d times, owners %d"):format(wait, n, won, len[1] or 0, len[5] or 0, len[#len] or 0, chains, outs, k))
				check.eq(won, 10, n .. " fighters"); check.eq(outs >= 10 and outs == chains, true, outs .. " of " .. chains); check.eq(n == 1 or k > 1, true, "not always the same owner")
			end
		end
	end)
	Sim.PRESS = press
	if not ok then error(err, 0) end
end)

check.run("REAL: the owner loses nothing and is not hit while held, the friends burn on in 252 and 254; then the fire is out, he stands dazed 60 and 80 GFR, and a friend beats him", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for seed = 1, 10 do
			local w = ("%d fighters, seed %d: "):format(n, seed)
			local s, lost, held = sim(n, seed), {}, {}
			local meet = s.meet
			s.meet = function(self, h) check.eq(BossRun.holds(s.run)[h.id], nil, w .. "hit while held"); return meet(self, h) end
			local function look()
				local hs = BossRun.holds(s.run)
				for id, h in pairs(hs) do held[h.slot] = (held[h.slot] or 0) + 1; check.eq(h.t <= 1 or (s.run.floor_due or {})[id] == nil, true, w .. "burns while held in " .. h.slot) end
				local id, h = next(hs)
				if id then for i in pairs(s.run.floor_due or {}) do if i ~= id then lost[h.slot] = (lost[h.slot] or 0) + 1 end end end
			end
			local own = upto(s, 443, look); check.eq(s.run.floor_on, true)
			s.o.attack = function() return false end
			s:play(400, function() look(); return s.boss.act == "knock_down" end)
			check.eq(s.boss.act, "knock_down", w); check.eq(s:fire(), false, w)
			-- (the friends are quiet from Clear Light on: their first hit after it would end his 60 and 80 GFR, which are counted here)
			for _, slot in ipairs({ 252, 254, 255 }) do check.eq(held[slot] > 70, true, w .. slot) end
			-- (6 HP a second each: 74 and 200 GFR; those in a roll's safe frames less)
			check.eq(n == 1 or lost[252] >= n - 1 and lost[254] >= 5 * (n - 1), true, w .. "friends burn: " .. tostring(lost[252]) .. " " .. tostring(lost[254]))
			local from, t191, t192 = s.f, 0, 0
			s:play(200, function()
				if s.boss.motion.slot == 191 then t191 = t191 + 1 elseif s.boss.motion.slot == 192 then t192 = t192 + 1 end
				if s.f > from then check.eq(s.run.floor_on, false, w) end
				return s.boss.act ~= "knock_down"
			end)
			check.near(t191, 60, 1, w .. "191"); check.eq(t192 >= 80 and t192 <= 88, true, w .. "192, its 80 and what its blend of 8 holds: " .. t192); check.eq(s.run.fight.chain, nil)
			local f = n > 1 and own % n + 1 or own
			s:hp(1); s:play(300, function() return s:res() > 0 end)
			s:strike(f, 500, { react = 7, ks1 = 3, ks2 = 45, kills = true }); check.eq(BossRun.state(s.run), "won", w .. "by fighter " .. f)
			sound(s, w)
		end
	end
end)

check.run("REAL: the owner leaves or is beaten in 252, in the blow, in Overtaker, in Clear Light, the friends hit on all the time: he plays it to its end, stands on the floor in the ring, and the next one may do it", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for seed = 1, n == 1 and 2 or 10 do
			for _, at in ipairs({ "252", "blow", "254", "255" }) do
				local w = ("%d fighters, seed %d, %s: "):format(n, seed, at)
				local s = sim(n, seed)
				local own = upto(s, at == "254" and 490 or at == "255" and 443 or 444)
				if at == "blow" then s.o.press = { [444] = true, [443] = true }; s:play(200, function() return #s.blades > 0 and not next(BossRun.holds(s.run)) end); check.eq(s.boss.motion.slot >= 16, true, w .. s.boss.motion.slot); s.o.press = ALL
				else s:play(20) end
				local slot, f, k = s.boss.motion.slot, s.f, #s.presses
				BossRun.out(s.run, own, seed % 2 == 0 and "dead" or "left")
				check.eq(next(BossRun.holds(s.run)), nil, w)
				if n == 1 then check.eq(BossRun.state(s.run), "lost", w)
				else
					local fire, low = at ~= "255", nil
					if at == "254" or at == "255" then
						check.eq(slot, at == "254" and 241 or 242, w)
						local acts, hits = #s.acts, s.dealt
						s:play(300, function() check.eq(next(BossRun.holds(s.run)), nil, w); if s.boss.motion.slot == slot then low = s.boss.pos.y end return s.boss.motion.slot ~= slot end)
						check.eq(low <= 0 and low > -100, true, w .. "just over the floor at its end: " .. low)
						check.near(s.f - f, (at == "254" and 200 or 180) - 20, 3, w .. "to its end"); check.eq(s.dealt > hits, true, w .. "they hit him")
						check.eq(s.acts[acts + 1] and s.acts[acts + 1][2] or "none", at == "255" and "knock_down" or s.acts[acts + 1] and s.acts[acts + 1][2] or "none", w)
						check.eq(s:dist() <= 607.01, true, w .. "in the ring: " .. s:dist())
					else
						s.o.press = {} -- (in the high dive its first offer stays long enough for a friend to press it at once; here nobody does)
						s:play(100, function() for id = 1, n do check.eq(BossCmd.view(s.fight, id) ~= 490, true, w .. "Overtaker for " .. id) end return s.boss.act == "knock_down" end)
						s.o.press = ALL
					end
					check.eq(s:fire(), fire, w .. "the fire")
					if low then s:play(300, function() low = s.boss.pos.y; return low == 0 end); check.eq(low, 0, w .. "he comes down, whatever they hit him with") end
					s:play(1); check.eq(s.run.floor_on, fire, w)
					s:play(20000, function() return #s.presses > k and s.presses[#s.presses][3] == 444 end)
					check.eq(#s.presses > k and s.presses[#s.presses][2] ~= own, true, w .. "a friend's turn")
					check.eq(s:play(60 * 400), "won", w); sound(s, w)
				end
			end
		end
	end
end)
