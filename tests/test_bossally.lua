-- core/bossally.lua (D-BOSS-55): a boss's weapons as objects with scripts of their own that fight for the player who won. Made-up scripts and
-- tracks, no KH2 data. The real ones: Opt-in, KH2SORA_GEN = gen/boss_roxas.lua of a build with `ally` (never git).
local check = require("lib.check")
local BdxVM = require("kh2sora.core.bdxvm")
local BdxCall = require("kh2sora.core.bdxcall")
for _, m in ipairs({ "math", "obj", "battle", "world" }) do require("kh2sora.core.bdxcall." .. m) end
local BossRun, BossObj = require("kh2sora.core.bossrun"), require("kh2sora.core.bossobj")
local BossFight, BossAlly = require("kh2sora.core.bossfight"), require("kh2sora.core.bossally")
local Ring = require("kh2sora.core.ring")
local W = BdxVM.WORK

local F = require("lib.bossally_fix")
local fight, on = F.fight, F.on

check.run("the player of the leading thread and of the blades is the one who won, his other threads keep rule 7's pick", function()
	local run, w = fight()
	run.fight.pick = 1
	on(run, 2)
	for _ = 1, 3 do BossRun.frame(run) end
	local h1, h2 = BossFight.handle(run.fight, 1), BossFight.handle(run.fight, 2)
	check.eq(w(20), h2); check.eq(w(24), 151, "what he does now"); check.eq(w(28), 3, "his form"); check.eq(w(36), h1)
	run.fight.captured = h1
	BossRun.frame(run); check.eq(w(20), h2, "his until they are given back, whoever is held next")
	on(run, 1, false); BossRun.frame(run); on(run, 1); BossRun.frame(run); BossRun.frame(run); check.eq(w(20), h1)
	check.eq(w(52), run.boss.handle, "obj_search_by_part: the boss's own number")
end)

check.run("the blade's own script: it stands where he stands, his target is the boss, the teamwork block is one memory", function()
	local run, w = fight()
	on(run, 2)
	BdxVM.poke(run.vm, w(44) + 16, 1234)
	BossObj.motion_start(run.ally.hands.light.o, 0, 0, 0)
	for _ = 1, 3 do BossRun.frame(run) end
	local e = run.ally.hands.light
	check.eq(e.o.pos.x, 300); check.eq(e.o.pos.z, 0)
	local function b(a) return BdxVM.peek(e.vm, W + a) end
	check.eq(b(24), 1, "the target exists"); check.eq(BdxVM.peek(e.vm, require("kh2sora.core.bdxcall.battle").TGT + 0x8000), run.boss.handle)
	check.eq(b(12), w(44), "one block"); check.eq(b(28), 1234, "written by him, read by it")
	check.eq(b(4), e.o.handle); check.eq(w(4), run.boss.handle, "their own words stay apart")
	local evs = BossObj.drain(e.o); check.eq(evs[1][1], "se"); check.eq(evs[1][2], 393024)
end)

check.run("bone 2 of a blade: the place and the way of its track, turned as the object is", function()
	local run = fight()
	local o = run.ally.hands.light.o
	BossObj.motion_start(o, 0, 0, 0)
	o.pos.x, o.pos.y, o.pos.z = 100, 0, 0
	BossObj.set_xyzrot(o, 0, math.pi, 0) -- as his script turns it for a player who looks to +z
	local x, y, z = BossObj.key_point(o, 2, 0, 1); check.near(x, 90, 1e-9, "10 to his left"); check.near(y, -20, 1e-9, "up"); check.near(z, 30, 1e-9, "ahead")
	x, y, z = BossObj.key_point(o, 2, -1, 0); check.near(x, 0, 1e-9); check.near(z, -1, 1e-9, "a way has no place")
	o.motion.t = 99 -- past the end: the last GFR of the track, all six numbers of it
	x, y, z = BossObj.key_point(o, 2, 0, 1); check.near(x, 89, 1e-9); check.near(y, -21, 1e-9); check.near(z, 31, 1e-9)
	x, y, z = BossObj.key_point(o, 2, 1, 0); check.near(x, 0, 1e-9); check.near(y, -1, 1e-9); check.near(z, 0, 1e-9)
	check.eq(BossObj.key_point(o, 3, 0, 1), nil); check.eq(BossObj.key_point(run.boss, 2, 0, 1), nil)
	-- the three angles that strike_raid_calc_xyzrot answers point the blade (-x) where it flies
	local Battle = require("kh2sora.core.bdxcall.battle")
	local r1, r2, r3 = { 0.6, 0, 0.8 }, { 0, 1, 0 }, { -0.8, 0, 0.6 }
	BossObj.set_xyzrot(o, Battle.mat_angles({ r1, r2, r3 }))
	local X, Y, Z = BossObj.rot_rows(o)
	for i = 1, 3 do check.near(X[i], r1[i], 1e-6); check.near(Y[i], r2[i], 1e-6); check.near(Z[i], r3[i], 1e-6) end
end)

check.run("he as a target is his lock-on part, not his feet (EXE); a fighter is where he stands", function()
	local Battle = require("kh2sora.core.bdxcall.battle")
	local run = fight()
	run.boss.def.target_height = 72
	run.boss.pos.x, run.boss.pos.y, run.boss.pos.z = 5, -300, 7
	local ctx = { boss = run.boss, world = run.world, fight = run.fight }
	local t = W + 200 -- a target record
	local function at(h)
		for i, v in ipairs({ h, 0, 0, -1 }) do BdxVM.poke(run.vm, t + i * 4 - 4, v) end
		return Battle.target_point(run.vm, ctx, t)
	end
	local x, y, z = at(run.boss.handle); check.eq(x, 5); check.eq(y, -372, "72 over his place, y down"); check.eq(z, 7)
	x, y, z = at(BossFight.handle(run.fight, 2)); check.eq(x, 300); check.eq(y, 0)
	local def = require("kh2sora.core.bossgen").def("roxas", { v = 1, ai = "x", motions = {}, fx = { el = {} } })
	check.eq(def.target_height, 72, "the same part the lock-on takes (core/actor.lua)")
end)

check.run("a build with his target part's track: the point on its bone, as his motion has it and he is turned", function()
	local run = fight()
	local o = run.boss
	o.def.target_height = 72
	o.motions[3] = { len = 1, loop_top = 1, aim = { [0] = 10, 70, 5, 20, 90, 6 } }
	o.pos.x, o.pos.y, o.pos.z = 100, 0, 0
	BossObj.motion_start(o, 3, 0, 0); o.dir = 0
	local x, y, z = BossObj.aim(o); check.near(x, 90, 1e-9); check.near(y, -70, 1e-9); check.near(z, 5, 1e-9)
	o.motion.t, o.dir = 9, math.pi / 2
	x, y, z = BossObj.aim(o); check.near(x, 106, 1e-9); check.near(y, -90, 1e-9); check.near(z, 20, 1e-9)
	-- the same way round as a hit ball of the same track (left is subtracted: sv_boss.lua ballsKH), whatever way he looks
	o.motion.t = 1
	for _, yaw in ipairs({ 0, 0.7, math.pi / 2, -2.4, math.pi }) do
		BossObj.set_yaw(o, yaw)
		local i = 3 * math.floor(o.motion.t); local k = o.motion.aim
		local l, u, a, sn, cs = k[i], k[i + 1], k[i + 2], math.sin(yaw), math.cos(yaw)
		x, y, z = BossObj.aim(o)
		check.near(x, o.pos.x + a * sn - l * cs, 1e-9, "yaw " .. yaw); check.near(y, o.pos.y - u, 1e-9); check.near(z, o.pos.z + a * cs + l * sn, 1e-9)
	end
	BossObj.motion_start(o, 0, 0, 0); check.eq(select(2, BossObj.aim(o)), -72, "a motion without one")
end)

local function attack(run, owner, row, x)
	local h = 0x100000 + #run.fight.ids * 0x140 + row
	local r = { handle = h, atkp_row = row, sub = 0, shape = { pos = { x, 0, 0 }, from = { x, 0, 100 }, line = true, r = 50 }, owner = BossFight.handle(run.fight, owner),
		owner_fighter = owner, pax = run.ally.hands.light.o.handle, flags = 0x100, callback = nil, reflecter = 0 }
	run.fight.attacks[h] = r
	return r
end
check.run("their attacks hit the boss, never a fighter; again after the row's Interval, else once", function()
	local run = fight()
	on(run, 2)
	BossRun.frame(run)
	attack(run, 2, 1959, 0); attack(run, 2, 1938, 60)
	F.spots[1] = { 0, 0, 50 }
	check.eq(#BossRun.hits(run), 0, "friends are not hit")
	local balls = { { x = 0, y = 0, z = 500, r = 25 }, { x = 5, y = 0, z = 60, r = 25 } }
	local n = {}
	for _ = 1, 25 do for _, h in ipairs(BossRun.ally_hits(run, balls)) do n[h.row] = (n[h.row] or 0) + 1; check.eq(h.id, 2); check.eq(h.hand, "light") end end
	check.eq(n[1959], 3, "GFR 0, 12, 24"); check.eq(n[1938], 1)
	run.dead = true; check.eq(#BossRun.ally_hits(run, balls), 0)
end)

check.run("the winner falls or leaves: they are given back, and the thread goes on", function()
	local run, w = fight()
	on(run, 2)
	BossRun.frame(run); check.eq(w(60), 0)
	BossFight.out(run.fight, 2, "dead"); F.spots[2] = nil
	BossRun.frame(run); BossRun.frame(run); check.eq(w(60), 1, "his own script's way to take them")
end)

check.run("a build without them: as before (no object, rule 7's player)", function()
	local run, w = fight(false)
	BossRun.frame(run); BossRun.frame(run)
	check.eq(run.ally, nil); check.eq(w(12), 0); check.eq(w(20), w(36)); check.eq(#BossRun.ally_hits(run, {}), 0)
end)

local gen = os.getenv("KH2SORA_GEN")
local t = gen and dofile(gen)
if t and t.ally and next(t.ally) then
	check.run("his real scripts: both blades are made at the start and hidden", function()
		local def = assert(require("kh2sora.core.bossgen").def("roxas", t))
		local run = BossRun.new({ bytes = def.bdx, def = def, mode = "data", fighters = { 1 }, rng = 7, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 500 }),
			pos = function() return 0, 0, 300 end, face = function() return 0 end, form = function() return 0 end, motion = function() return 0, 0, true end, log = function() end })
		for _ = 1, 60 do BossRun.begin_tick(run); BossRun.frame(run); BossRun.end_frame(run) end
		for _, h in ipairs(BossAlly.HANDS) do check.eq(run.ally.hands[h].o.hidden, true, h); check.eq(#require("kh2sora.core.bdxcall").missing(run.ally.hands[h].vm.prog), 0) end
		check.eq(BossAlly.on(run.ally), false)
	end)

	-- his real scripts, tracks and balls: the winner stands still and swings
	local Body = require("kh2sora.core.bossbody")
	local def = assert(require("kh2sora.core.bossgen").def("roxas", t))
	local GIVE = 864 -- DATA B_EX390.bdx L864: The End gives them away
	local function real(d, motion, len, each) -- he stands d cm in front of the winner -> hits
		local now = { 0, 0, true }
		local run = BossRun.new({ bytes = def.bdx, def = def, mode = "data", fighters = { 1 }, rng = 7, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = 1400 / 2.54 }),
			pos = function() return 0, 0, d end, face = function() return math.pi end, form = function() return 0 end,
			motion = function() return now[1], now[2], now[3] end, log = function() end })
		local body = Body.new(def.hurt)
		local function frame()
			BossRun.begin_tick(run)
			BossRun.frame(run)
			local o = run.boss
			local pose, s, c, balls = Body.frame(body, o), math.sin(o.dir), math.cos(o.dir), {}
			for i, r in ipairs(pose and def.hurt or {}) do
				local l, u, a = pose[i * 3 - 2], pose[i * 3 - 1], pose[i * 3]
				balls[i] = { x = o.pos.x + l * c + a * s, y = o.pos.y - u, z = o.pos.z + a * c - l * s, r = r.r }
			end
			local h = BossRun.ally_hits(run, balls)
			if each then each(run) end
			BossRun.end_frame(run); BossObj.drain(o)
			return #h
		end
		for _ = 1, 30 do frame() end
		run.fight.captured = BossFight.handle(run.fight, 1)
		BdxVM.spawn(run.vm, GIVE, {}, "give")
		for _ = 1, 40 do run.boss.pos.x, run.boss.pos.y, run.boss.pos.z = 0, 0, 0; frame() end
		check.eq(BossAlly.on(run.ally), true)
		local n = 0
		for i = 0, 110 do
			if i < len then now[1], now[2], now[3] = motion, i, false else now[1], now[2], now[3] = 0, i, true end
			run.boss.pos.x, run.boss.pos.y, run.boss.pos.z = 0, 0, 0
			n = n + frame()
		end
		return n
	end
	check.run("his real blades: a swing beside him hits at 180 cm, never at 10 m", function()
		for _, m in ipairs({ 151, 152, 173, 181 }) do
			check.eq(real(180, m, 45) > 0, true, "180 cm, motion " .. m)
			check.eq(real(1000, m, 45), 0, "10 m, motion " .. m)
		end
	end)
	check.run("his real blades: no attack line is longer than a blade; every flight goes through where his lock-on part was when it began (never low before it)", function()
		local far, low, passes, last, frame, aimed, began = 0, 0, 0, {}, 0, {}, {} -- (the script aims once a flight; the part moves on with his bones meanwhile: 3 cm)
		local up = def.target_height
		real(250, 155, 48, function(run)
			for _, r in ipairs(BossFight.attacks_live(run.fight)) do
				local a, b = r.shape.pos, r.shape.from
				if r.owner_fighter and r.shape.line and a and b then far = math.max(far, math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)) end
			end
			frame = frame + 1
			aimed[frame] = { BossObj.aim(run.boss) }
			for h, e in pairs(run.ally.hands) do
				local p, l = e.o.pos, last[h]
				local on = e.o.motion.slot == 165 and not e.o.hidden
				if on and l then
					local dx, dy, dz = p.x - l[1], p.y - l[2], p.z - l[3]
					local n = dx * dx + dy * dy + dz * dz
					local k = n > 0 and n < 200 ^ 2 and -(l[1] * dx + (l[2] + up) * dy + l[3] * dz) / n or -1 -- (n: 80 cm a frame; more = the next flight's start)
					if n >= 200 ^ 2 then began[h] = frame end
					if k > 0 and k <= 1 then
						passes = passes + 1
						local best = math.huge
						for i = began[h] - 1, frame do -- how far the flight's line is from that point
							local x, y, z = aimed[i][1] - l[1], aimed[i][2] - l[2], aimed[i][3] - l[3]
							best = math.min(best, math.sqrt(math.max(0, x * x + y * y + z * z - (x * dx + y * dy + z * dz) ^ 2 / n)))
						end
						check.near(best, 0, 0.1, "through his chest")
					elseif k > 1 and p.y > 0 then low = low + 1 end
				end
				if on and not l then began[h] = frame end
				last[h] = on and { p.x, p.y, p.z } or nil
			end
		end)
		check.eq(passes, 4, "two flights of each"); check.eq(low, 0); check.eq(far > 0 and far < 300, true, "line " .. far)
	end)
elseif gen then print("SKIP his real blades: the gen has no ally") end
