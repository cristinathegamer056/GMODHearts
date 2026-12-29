-- A grab across a wall, a fence or out of a closed room, on the real server files (core/bossrun.lua carry, sv_boss.lua heldStep and release, sv_mob.lua, sv_mobrc.lua): the way the
-- enemy carries a player begins where he stands, so he comes out of it on his own side and never in a solid (D-MOB-252). GMod is a stub with boxes for walls; a hand-made script
-- and numbers, no KH2 data
setfenv(1, require("lib.svmob_fix"))
assert(loadfile("addon/kh2sora/lua/kh2sora/sv_mobrc.lua"))()
local A, BossTest, BossRun, BdxVM, BossFight = require("lib.bdxasm"), require("kh2sora.core.bosstest"), require("kh2sora.core.bossrun"), require("kh2sora.core.bdxvm"), require("kh2sora.core.bossfight")

-- the boxes { x0, y0, z0, x1, y1, z1 } and the floor at 0, for lines and hulls; a hit stops 1/32 u off the face, as the engine's
local boxes = {}
local FLOOR = { -1e5, -1e5, -1e4, 1e5, 1e5, 0 }
local function sweep(t, lo, hi)
	local free = { Hit = false, StartSolid = false, Fraction = 1, HitPos = t.endpos, HitNormal = Vector(0, 0, 0) }
	if t.ignoreworld then return free end
	local s, e, best, axis, side = t.start, t.endpos, nil, nil, nil
	for i = 0, #boxes do
		local b = boxes[i] or FLOOR
		local mn, mx = { x = b[1] - hi.x, y = b[2] - hi.y, z = b[3] - hi.z }, { x = b[4] - lo.x, y = b[5] - lo.y, z = b[6] - lo.z }
		local t0, t1, k0, k1 = -math.huge, math.huge, nil, nil
		for _, k in ipairs({ "x", "y", "z" }) do
			local d = e[k] - s[k]
			if math.abs(d) < 1e-9 then
				if s[k] <= mn[k] + 1e-6 or s[k] >= mx[k] - 1e-6 then t1 = -math.huge end
			else
				local a, c = (mn[k] - s[k]) / d, (mx[k] - s[k]) / d
				if a > c then a, c = c, a end
				if a > t0 then t0, k0, k1 = a, k, d > 0 and -1 or 1 end
				t1 = math.min(t1, c)
			end
		end
		if t0 < t1 - 1e-9 and t1 > 1e-6 and t0 < 1 then
			if t0 < -1e-6 then return { Hit = true, StartSolid = true, Fraction = 0, HitPos = s, HitNormal = Vector(0, 0, 0) } end
			if not best or t0 < best then best, axis, side = math.max(0, t0), k0, k1 end
		end
	end
	if not best then return free end
	local n = Vector(0, 0, 0); n[axis] = side
	return { Hit = true, StartSolid = false, Fraction = best, HitPos = s + (e - s) * best + n * (1 / 32), HitNormal = n }
end
_G.util.TraceLine = function(t) return sweep(t, Vector(0, 0, 0), Vector(0, 0, 0)) end
_G.util.TraceHull = function(t) return sweep(t, t.mins, t.maxs) end
local function solid(p) return sweep({ start = p, endpos = p + Vector(0, 0, 0) }, p1:OBBMins(), p1:OBBMaxs()).StartSolid end

-- It stands in 201. Its trigger 11: the player hangs on it in 252 (360 cm to the side of its frame in 50), while it plays 203
local function grabber()
	local def, row = BossTest.mob()
	def.bdx = A.asm({ "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "push.d.wp", 4 }, { "push", 201 }, { "push.s", 0 }, { "syscall", 1, 11 }, { "ret" },
		"main", { "halt" }, { "b", "main" },
		"grab", { "pop.sp", 0 }, { "pop.sp", 4 }, { "pop.sp", 8 },
		{ "push.d.sp", 8 }, { "push.wp", 0 }, { "push", 16386 }, { "push", 1 }, { "push", 0 }, { "push", 0 }, { "syscall", 1, 18 },
		{ "push.d.wp", 4 }, { "push", 203 }, { "push.s", 0 }, { "syscall", 1, 11 },
		{ "push.wp", 0 }, { "push.d.sp", 8 }, { "push", 252 }, { "push.s", 0 }, { "syscall", 1, 29 }, { "drop" }, { "ret" } }, { triggers = { [0] = "init", [1] = "main", [11] = "grab" }, work = 0x80 })
	local root = { x = {}, y = {}, z = {}, yaw = {} }
	for i = 0, 50 do root.x[i], root.y[i], root.z[i], root.yaw[i] = 360 * i / 50, 0, 0, 0 end
	def.motions = { [0] = { len = 100, loop_top = 0 }, [201] = { len = 3000, loop_top = 3000 }, [203] = { len = 60, loop_top = 60, rg = { { 13, 0, 40, {} } } } }
	def.captures = { [252] = { len = 50, loop_top = 50, rg = { { 27, 0, 20, {} }, { 13, 0, -1, {} } }, root = root } }
	KH2Sora.MobRegister("grabber", def, row)
end
grabber()

-- walls: while he is held; how = { at = him, it = the enemy's place, hit = the frame of a blow that ends it, shut = boxes that come in frame 25 }
-- -> where he is put down, was he ever in a solid
local function grab(walls, how)
	how = how or {}
	clear(); only(1); boxes = walls
	p1.pos, p1.yaw, p1.sora = how.at or Vector(45, 0, 0), 0, true
	check.eq(solid(p1.pos), false, "he starts free")
	local at = how.it or Vector(0, 0, 0)
	local e = put(at.x, at.y, "grabber")
	tick(2)
	local f = KH2Sora.MobFight(e)
	BdxVM.trigger(f.run.vm, BossRun.KEY_REACTION, { BossFight.handle(f.run.fight, p1:UserID()), 0, BossRun.AIM }, BossRun.STEPS)
	local held, stuck = 0, false
	for n = 1, 120 do
		tick(1)
		if (p1.nw2.kh2sora_cap or 0) ~= 0 then held = held + 1 elseif held > 0 then break end
		if how.hit == n then KH2Sora.BossHitHeld(p1, false) end
		if how.shut and n == 25 then boxes = how.shut end
		stuck = stuck or not how.shut and solid(p1.pos)
	end
	check.eq(held > 10, true, "held: " .. held); check.eq(p1.nw2.kh2sora_cap or 0, 0, "and let go")
	check.eq(count("ERROR"), 0, logs[#logs])
	return p1.pos, stuck
end
local function wall(h) return { { 24, -500, 0, 28, 500, h } } end

check.run("in the open his way is the grab's", function()
	local p, stuck = grab({})
	check.eq(stuck, false); check.eq(solid(p), false)
	check.near(p.x, 0, 0.1); check.near(p.y, 360 / 2.54, 0.1)
end)
check.run("taken out of a jump he comes down to the floor and goes the same way", function()
	local p, stuck = grab({}, { at = Vector(45, 0, 60) })
	check.eq(stuck or solid(p), false); check.near(p.x, 0, 0.1); check.near(p.y, 360 / 2.54, 0.1); check.near(p.z, 0, 0.1)
end)
for _, dir in ipairs({ 1, -1 }) do
	check.run("through a thin wall, he behind it on side " .. dir .. ": he is let go on his own side, also when a blow ends it", function()
		for _, hit in ipairs({ false, 15, 40 }) do
			local w = { { math.min(24 * dir, 28 * dir), -500, 0, math.max(24 * dir, 28 * dir), 500, 200 } }
			local p, stuck = grab(w, { at = Vector(45 * dir, 0, 0), hit = hit })
			check.eq(p.x * dir >= 44, true, tostring(hit) .. ": he comes out at " .. p.x); check.eq(stuck or solid(p), false, "in no solid")
		end
	end)
end
check.run("a fence, a railing, a crate's edge between them: he does not end in it", function()
	for _, h in ipairs({ 20, 30, 34 }) do
		for _, x in ipairs({ -20, 0 }) do
			local p, stuck = grab(wall(h), { at = Vector(47, 0, 0), it = Vector(x, 0, 0) })
			check.eq(stuck or solid(p), false, h .. " high: in a solid at " .. p.x .. " " .. p.y); check.eq(p.x >= 44, true, p.x)
		end
	end
end)
check.run("a closed room stays closed: whoever is in it is let go in it", function()
	local p, stuck = grab({ { 24, -60, 0, 28, 60, 200 }, { 24, -64, 0, 120, -60, 200 }, { 24, 60, 0, 120, 64, 200 }, { 116, -60, 0, 120, 60, 200 } })
	check.eq(p.x > 28 and p.x < 116 and math.abs(p.y) < 60, true, p.x .. " " .. p.y); check.eq(stuck or solid(p), false)
end)
check.run("something closes round the place he was carried to: he is put down as far as he gets from where he stands, not in it", function()
	local p = grab({}, { shut = { { -60, 40, 0, 60, 300, 60 } } })
	check.eq(solid(p), false, "in a solid at " .. p.x .. " " .. p.y)
end)
