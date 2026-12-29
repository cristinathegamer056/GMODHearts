-- A reaction command in two halves whose Keyblade hits everything on its way (KH2: the Soldier's Cyclone, captures 252 and 253; Neoshadow's Wind Dance): core/bossobj.lua,
-- core/bossrun.lua capture_hits, sv_mobhit.lua MobBlades. A hand-made script with the Soldier's own way of waiting; made-up numbers, no KH2 data
setfenv(1, require("lib.svmob_fix"))
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_mobrc.lua"))()
local A, BossTest = require("lib.bdxasm"), require("kh2sora.core.bosstest")
local ID, IS_END, CAPTURE = { "syscall", 1, 238 }, { "syscall", 1, 14 }, { "syscall", 1, 29 }

-- whoever is there first is in 252 at once, nothing pushed after it; as long as it runs and is still that one it waits; still that one at its end: 253, then 0
local function kind(name, blade, more)
	local def, row = BossTest.mob()
	local own = { { "push.d.wp", 8 }, ID, { "push.d.wp", 12 }, { "sub" } }
	local s = { "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
		"main", { "push.d.wp", 24 }, { "bnez", "idle" }, { "syscall", 1, 3 }, { "pop.wp", 8 }, { "push.d.wp", 8 }, { "beqz", "idle" }, { "push", 1 }, { "pop.wp", 24 },
		{ "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 252 }, { "push.s", 0 }, CAPTURE, { "pop.wp", 12 },
		"loop", { "push.d.wp", 8 }, IS_END, { "bnez", "over" }, own[1], own[2], own[3], own[4], { "bnez", "over" }, { "halt" }, { "b", "loop" },
		"over", own[1], own[2], own[3], own[4], { "bnez", "idle" },
		{ "push.wp", 0 }, { "push.d.wp", 8 }, { "push", 253 }, { "push.s", 0 }, CAPTURE, { "drop" }, { "push.d.wp", 8 }, { "push", 0 }, { "push.s", 0 }, { "syscall", 1, 13 },
		"idle", { "halt" }, { "b", "idle" } }
	def.bdx = A.asm(s, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
	local function wins(n) return { { start = 5, stop = 15, atkp = 77, group = 1, shapes = { { kind = 0, r = 200, h = 60, track = setmetatable({}, { __index = function() return { 0, 60, n } end }) } } } } end
	def.captures = { [252] = { len = 40, loop_top = 40, blade = blade and wins(0) or nil }, [253] = { len = 30, loop_top = 30, blade = blade and wins(300) or nil } }
	def.tables.atkp[77] = { power = 50, react = 0, flags = 32 }
	for slot, t in pairs(more or {}) do for k, v in pairs(t) do def.captures[slot][k] = v end end
	KH2Sora.MobRegister(name, def, row)
end
kind("plain"); kind("blade", true)

local function watch(e, n)
	local slots, cuts, last = {}, 0, nil
	for _ = 1, n do
		tick(1)
		local s = p1.nw2.kh2sora_cap or 0
		if s ~= last then slots[#slots + 1] = s; last = s end
		if last ~= 0 then for _, l in ipairs(logs) do if l:find("release") then cuts = cuts + 1 end end end
		logs = {}
	end
	return table.concat(slots, " "), cuts
end

check.run("the second half follows the first at once: he is never let go in between; then he is free", function()
	clear(); only(1)
	p1.pos = Vector(60, 0, 0)
	local slots, cuts = watch(put(0, 0, "plain"), 120)
	check.eq(slots, "252 253 0"); check.eq(cuts, 0)
	check.eq(KH2Sora.BossHolding(p1), false)
end)

check.run("a boss's capture ends as ever, in the frame its motion does", function()
	local BossObj = require("kh2sora.core.bossobj")
	local function frames(linger)
		local o, n = BossObj.new({ motions = { [252] = { len = 40, loop_top = 40 } } }), 0
		o.linger = linger
		BossObj.capture(o, 252, 0, 7)
		repeat BossObj.capture_tick(o); n = n + 1 until not o.capture or n > 99
		return n
	end
	check.eq(frames(true), frames(nil) + 1)
end)

check.run("the Keyblade of both halves hits every enemy on its way, each once a window, the one that holds him too; not who is far, beaten or flat on the floor", function()
	clear(); only(1)
	p1.pos = Vector(60, 0, 0)
	local R = require("kh2sora.core.mobrun")
	local took, was = {}, KH2Sora.MobTakeHit
	KH2Sora.MobTakeHit = function(e, p, row, ...) took[#took + 1] = { e, p, row.power }; return was(e, p, row, ...) end
	local a = put(0, 0, "blade")
	local near, far, flat = put(60, 40), put(3000, 0), put(60, -40)
	KH2Sora.BossShare.load().BossObj.set_flag(KH2Sora.MobOf(flat).run.boss, 3)
	local hp = function(e) return (R.hp(KH2Sora.MobOf(e))) end
	tick(30)
	local function n(e) local k = 0; for _, t in ipairs(took) do if t[1] == e then k = k + 1; check.eq(t[2], p1); check.eq(t[3], 50) end end; return k end
	check.eq(n(a), 1, table.concat(logs, " | ")); check.eq(n(near), 1); check.eq(n(far), 0); check.eq(n(flat), 0)
	check.eq(hp(near) < 1000 and hp(near) == hp(a), true, hp(near) .. " " .. hp(a))
	tick(60)
	check.eq(n(far), 0)
	KH2Sora.MobTakeHit = was
end)

check.run("one that it beats is that player's", function()
	clear(); only(1)
	p1.pos = Vector(60, 0, 0)
	local by
	local run = _G.hook.Run
	_G.hook.Run = function(ev, _, _, who) if ev == "KH2Sora.MobGone" then by = who end; return run(ev) end
	local e = put(60, 40)
	put(0, 0, "blade")
	KH2Sora.BossTakeHit(e, p1, { power = 1, react = 0 }, 0, 1, nil, 0, 5)
	local f = KH2Sora.MobFight(e)
	local M = KH2Sora.BossShare.load()
	M.BdxVM.poke(f.run.vm, f.run.fight.sheet_addr, 1)
	tick(90)
	check.eq(e.removed, true); check.eq(by, p1)
	_G.hook.Run = run
end)

-- the user saw it dive past the Soldier (2026-12-26). DATA M_EX010.mset: 252 has range 22 [30] all through, 253 trigger 15 [360] at frame 6 and range 22 [10] from 6 to 20
check.run("he turns to the one whose command it is: while he hops, at once before the dive, whichever way he looked; so the dive goes through it", function()
	local root = { x = {}, y = {}, z = {}, yaw = {} }
	for i = 0, 30 do root.x[i], root.y[i], root.z[i], root.yaw[i] = 0, 0, i < 10 and 0 or (i - 10) * 40, 0 end
	kind("aims", nil, { [252] = { rg = { { 22, 0, -1, { 30 } } } }, [253] = { ft = { { 15, 6, { 360 } } }, rg = { { 22, 6, 20, { 10 } } }, root = root } })
	kind("looks", nil, { [253] = { root = root } })
	local function dive(name, x, y, yaw)
		clear(); only(1)
		p1.pos, p1.yaw = Vector(x, y, 0), yaw
		local e = put(0, 0, name)
		local worst
		for i = 1, 90 do
			tick(1)
			if p1.nw2.kh2sora_cap == 253 then for _, p in pairs(KH2Sora.MobOf(e).run.proxies) do if p.capture and p.motion.t > 8 then
				local b = KH2Sora.MobOf(e).run.boss
				local d = (p.dir - math.atan2(b.pos.x - p.pos.x, b.pos.z - p.pos.z) + math.pi) % (2 * math.pi) - math.pi
				worst = math.max(worst or 0, math.abs(math.deg(d)))
			end end end
		end
		return worst
	end
	for _, c in ipairs({ { 80, 0, 0 }, { 80, 0, 90 }, { 80, 0, 180 }, { -70, 60, 10 }, { 0, -90, -45 } }) do
		local w = dive("aims", c[1], c[2], c[3])
		check.eq(w ~= nil and w < 1, true, ("at %d,%d looking to %d: %s degrees off"):format(c[1], c[2], c[3], tostring(w)))
	end
	check.eq((dive("looks", 80, 0, 0) or 0) > 90, true, "without them in its motion he keeps his way")
end)

check.run("a wall in the way of his dive stops him there, on the way too, not only where he comes down; in the open the whole way (KH2 moves him with the motion, through its mover)", function()
	local root = { x = {}, y = {}, z = {}, yaw = {} }
	for i = 0, 30 do root.x[i], root.y[i], root.z[i], root.yaw[i] = 0, 0, i < 8 and 0 or (i - 8) * 38, 0 end
	kind("wall", nil, { [252] = { rg = { { 22, 0, -1, { 30 } } } }, [253] = { ft = { { 15, 6, { 360 } } }, root = root } })
	local S, was = KH2Sora.BossShare, KH2Sora.BossShare.heldStep
	local function dive(wall)
		clear(); only(1)
		p1.pos, p1.yaw = Vector(80, 0, 0), 0 -- (boss space: z = 203 cm, the enemy at 0, he dives toward -z)
		if wall then S.heldStep = function(_, _, _, _, _, tx, ty, tz) return tx, ty, math.max(tz, wall) end end
		local e, far = put(0, 0, "wall"), 0
		for _ = 1, 90 do
			tick(1)
			for _, p in pairs(KH2Sora.MobOf(e).run.proxies) do
				if p.capture_slot == 253 and p.motion.t >= 7 then KH2Sora.MobOf(e).run.boss.pos.x = 2000 end -- (thrown away by the blow: no body in his way)
				if p.capture and p.capture_slot == 253 then far = math.min(far, p.pos.z + (p.root_off and p.root_off.z or 0) + root.z[math.min(30, math.floor(p.motion.t))] * math.cos(p.dir)) end
			end
		end
		S.heldStep = was
		return far
	end
	local open = dive(nil)
	check.eq(open < -550, true, open)
	local w = dive(-254)
	check.eq(w > -256 and w < -240, true, "at the wall: " .. w)
end)

check.run("the dive follows the ground, down a slope and up steps of 18 u; and he turns where he is then, not round the place he started from (review of 5716ab73)", function()
	local root = { x = {}, y = {}, z = {}, yaw = {} }
	for i = 0, 30 do root.x[i], root.y[i], root.z[i], root.yaw[i] = 0, 0, i < 4 and 0 or (i - 4) * 32, 0 end
	kind("ground", nil, { [252] = { rg = { { 22, 0, -1, { 30 } } } }, [253] = { ft = { { 15, 3, { 360 } } }, rg = { { 22, 3, 20, { 10 } } }, root = root } })
	local S, was = KH2Sora.BossShare, KH2Sora.BossShare.heldStep
	-- floor(z) -> its height in boss space (down +); aside: how far the enemy goes to the side each frame of the dive
	local function dive(floor, aside)
		clear(); only(1)
		p1.pos, p1.yaw = Vector(80, 0, 0), 0
		S.heldStep = function(_, _, x, y, z, tx, ty, tz)
			local f = floor(tz)
			if math.abs(f - y) > 47 then return x, y, z end -- (sv_boss.lua: 18 u up or down, no more)
			return tx, f, tz
		end
		local e, far, low, jump, last = put(0, 0, "ground"), 0, 0, 0, nil
		for _ = 1, 90 do
			tick(1)
			local b = KH2Sora.MobOf(e).run.boss
			for _, p in pairs(KH2Sora.MobOf(e).run.proxies) do
				if p.capture and p.capture_slot == 253 then
					if p.motion.t >= 4 then if aside then b.pos.x, b.pos.z = b.pos.x + aside, 0 else b.pos.x, b.pos.z = 0, -3000 end end
					local r = root.z[math.min(30, math.floor(p.motion.t))]
					local f = p.root_off or { x = 0, y = 0, z = 0 }
					local x, z = p.pos.x + f.x + r * math.sin(p.dir), p.pos.z + f.z + r * math.cos(p.dir)
					if last and p.motion.t - last[3] <= 2 then jump = math.max(jump, math.sqrt((x - last[1]) ^ 2 + (z - last[2]) ^ 2) / math.max(1, p.motion.t - last[3])) end
					last = { x, z, p.motion.t }
					far, low = math.min(far, z), p.pos.y + f.y
				end
			end
		end
		S.heldStep = was
		return far, low, jump
	end
	local far, low = dive(function(z) return (203 - z) * 0.3 end) -- (17 degrees down)
	check.eq(far < -550, true, "down a slope: " .. far); check.near(low, (203 - far) * 0.3, 12)
	far, low = dive(function(z) return -45 * math.floor(math.max(0, 100 - z) / 80) end) -- (steps of 45 cm)
	check.eq(far < -550, true, "up steps: " .. far); check.eq(low <= -45 * 7, true, low)
	local _, _, jump = dive(function() return 0 end, 25)
	check.eq(jump < 36, true, "his own way is 32 cm a frame: " .. jump)
end)

-- the review of 0c725f75: the server's own sum was right, but he himself was put down metres behind it uphill, and high in the air
check.run("where he comes down: at the end of the whole dive, on the ground, uphill and up stairs too; the picture on the way has the ground's height", function()
	local root = { x = {}, y = {}, z = {}, yaw = {} }
	for i = 0, 30 do root.x[i], root.y[i], root.z[i], root.yaw[i] = 0, 0, i < 4 and 0 or (i - 4) * 32, 0 end
	kind("down", nil, { [252] = { rg = { { 22, 0, -1, { 30 } } } }, [253] = { ft = { { 15, 3, { 360 } } }, rg = { { 22, 3, 20, { 10 } } }, root = root } })
	local was = _G.util.TraceHull
	local reach = require("kh2sora.core.units").khcm_to_u(26 * 32)
	for name, g in pairs({ flat = function() return 0 end, ["3 degrees up"] = function(d) return d * 0.052 end, ["5 degrees up"] = function(d) return d * 0.087 end, ["10 degrees up"] = function(d) return d * 0.176 end,
		["20 degrees up"] = function(d) return d * 0.364 end, ["20 degrees down"] = function(d) return -d * 0.364 end, ["stairs up"] = function(d) return 16 * math.floor(d / 32) end, ["stairs down"] = function(d) return -16 * math.floor(d / 32) end }) do
		local function floor(x) return math.max(g(math.max(0, 80 - (x - 16))), g(math.max(0, 80 - (x + 16)))) end -- (a body 32 u wide; he goes toward -x from 80)
		_G.util.TraceHull = function(t)
			local a, b = t.start, t.endpos
			local n = math.max(1, math.ceil(math.max(math.abs(b.x - a.x), math.abs(b.z - a.z)) * 4))
			local last = a
			for i = 0, n do
				local k = i / n
				local q = Vector(a.x + (b.x - a.x) * k, a.y + (b.y - a.y) * k, a.z + (b.z - a.z) * k)
				if q.z < floor(q.x) - 1e-3 then return { Hit = true, StartSolid = i == 0, Fraction = math.max(0, i - 1) / n, HitPos = last, HitNormal = Vector(0, 0, 1) } end
				last = q
			end
			return { Hit = false, StartSolid = false, Fraction = 1, HitPos = b, HitNormal = Vector(0, 0, 0) }
		end
		clear(); only(1)
		p1.pos, p1.yaw = Vector(80, 0, floor(80)), 0
		local e, seen, worst, stood = KH2Sora.MobSpawn("down", Vector(0, 0, floor(0) + 1), 0), 0, 0, nil
		for _ = 1, 90 do
			tick(1)
			if p1.nw2.kh2sora_cap == 253 then for _, p in pairs(KH2Sora.MobOf(e).run.proxies) do
				if p.capture and p.motion.t >= 4 then
					KH2Sora.MobOf(e).run.boss.pos.z = -3000
					local at = p1.nw2.kh2sora_capat
					local x = at.x - require("kh2sora.core.units").khcm_to_u(root.z[math.min(30, math.floor(p.motion.t))])
					worst, seen, stood = math.max(worst, math.abs(at.z - floor(x))), seen + 1, p1.pos
				end
			end end
		end
		check.eq(seen > 10, true, name)
		check.near(p1.pos.x, 80 - reach, 6, name .. ": how far"); check.near(p1.pos.z, floor(p1.pos.x), 1.5, name .. ": on the ground")
		check.eq(worst < 20, true, name .. ": his picture " .. worst .. " u off the ground"); check.near(stood.x, 80, 1, name .. ": he himself waits where he stood")
	end
	_G.util.TraceHull = was
end)

check.run("a hold whose motion ends with none pushed after it leaves him at its end too (no script of KH2's does so: seen with one of our own)", function()
	local BossObj = require("kh2sora.core.bossobj")
	local root = { x = { [0] = 0, 0, 0 }, y = { [0] = 0, 0, 0 }, z = { [0] = 0, 40, 80 }, yaw = { [0] = 0, 0, 0 } }
	local o = BossObj.new({ motions = { [253] = { len = 2, loop_top = 2, root = root } } })
	o.linger, o.pos, o.dir = true, { x = 0, y = 0, z = 0 }, 0
	BossObj.capture(o, 253, 0, 7)
	for _ = 1, 9 do BossObj.capture_tick(o); BossObj.root_walk(o, nil) end
	local _, _, z, _, high = BossObj.left_at(o)
	check.eq(o.capture, false); check.eq(z, 80); check.eq(high, 0)
end)

-- Large Body's Guard: his half of the command holds the Keyblade up (a window of row 122), and the enemy's own blow (Type 0) meets it before any body
local MobGuard = require("kh2sora.core.mobguard")
local function guardKind(name, o)
	local shapes = function(z) return { { kind = 1, r = 60, at = { 0, 100, z } } } end
	local w = { start = 2, stop = -1, atkp = MobGuard.HELD, group = 1, shapes = shapes(50) }
	local reg, seen = KH2Sora.MobRegister, nil -- (kind makes it; then it gets its own blow)
	KH2Sora.MobRegister = function(n, d, r) seen = { n, d, r } end
	kind(name, nil, { [252] = { len = 60, loop_top = 60, rg = { { 22, 0, -1, { 30 } } }, blade = { w } } })
	KH2Sora.MobRegister = reg
	local def = seen[2]
	def.motions, def.motions_exact = { [0] = { len = 40, loop_top = 0, hits = { { start = 5, stop = 30, atkp = 14, group = 1, n = 0, shapes = shapes(60) } } }, [141] = { len = 30, loop_top = 30 } }, true
	def.tables.atkp[14] = { power = 200, react = 7, ks1 = 10, ks2 = 70, type = o.type or 0, refself = o.refself or 0, refmotion = 141 }
	def.tables.atkp[MobGuard.HELD] = { power = 0, react = 0, type = 2, refself = 2 }
	reg(name, def, seen[3])
end
guardKind("slide", {}); guardKind("wave", { type = 1 }); guardKind("on", { refself = 2 })
check.run("a held Keyblade that guards: his blow meets it, hurts nobody and he staggers in his reflected motion; the guard strikes nobody; a Type 1 blow passes, one that goes on is not over", function()
	local M = KH2Sora.BossShare.load()
	local R, was = M.BossRun, M.BossRun.report_block
	local function go(name)
		clear(); only(1)
		p1.pos, p1.yaw, p1.hurt = Vector(60, 0, 0), 180, {}
		local e, met, slots, strikes = nil, {}, {}, 0
		local take = KH2Sora.MobTakeHit
		KH2Sora.MobTakeHit = function(...) strikes = strikes + 1; return take(...) end
		R.report_block = function(run, r, id, h, how) if h.by then met[#met + 1] = { r.atkp_row, id, h.by.atkp, h.by.id, how } end; return was(run, r, id, h, how) end
		e = put(0, 0, name); M.BossObj.motion_start(KH2Sora.MobOf(e).run.boss, 0, 0, 0) -- (the script starts none)
		for _ = 1, 35 do tick(1); local o = KH2Sora.MobOf(e); if o then slots[o.run.boss.motion.slot] = true end end
		R.report_block, KH2Sora.MobTakeHit = was, take
		return met, slots, #p1.hurt, strikes
	end
	local met, slots, hurt, strikes = go("slide")
	check.eq(#met, 1, "once, then it is over"); check.eq(met[1][1], 14); check.eq(met[1][3], 122); check.eq(met[1][2], met[1][4]); check.eq(met[1][5], "window")
	check.eq(slots[141], true, "KH2's reflected motion"); check.eq(hurt, 0); check.eq(strikes, 0)
	met, slots = go("wave"); check.eq(#met, 0); check.eq(slots[141], nil)
	met, slots = go("on"); check.eq(#met > 0, true); check.eq(slots[141], nil)
end)
