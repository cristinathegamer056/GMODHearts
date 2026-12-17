-- formroot through the real glue (tests/lib/move_stub.lua): the drive-in's own hit (A120, gen/blade.lua drivein), server only.
local check = require("lib.check")
local fixture = require("fixtures.combat_ref")
local file = dofile
function dofile(p) -- wisdom work's stub also loads its sv_shots.lua, which this branch may not have
	local f = io.open(p, "r")
	if not f then return nil end
	f:close()
	return file(p)
end
local Stub = require("lib.move_stub")
local V = Stub.V

local root = { roll = { z = {} } }
for g = 0, 52 do root.roll.z[g] = 8 * g end
local function gen(drop)
	local blade = { drivein = { win = { { 18, 28, 125, 3, 200, r = 400 } }, seg = {}, mag = 1, parry = { 150, 80 } } }
	for g = 0, 60 do blade.drivein.seg[g] = { 0, 120, 0, 0, 120, 0 } end
	local atkp = { [125] = { power = 200, react = 9, ks1 = 50, ks2 = 0, sound = -1, type = 1, interval = 0, drive = 0 } }
	return { ["kh2sora/gen/combat.lua"] = { atkp = atkp, ptya = fixture.ptya, motion = fixture.motion },
		["kh2sora/gen/blade.lua"] = drop and {} or blade, ["kh2sora/gen/rootmotion.lua"] = root,
		["kh2sora/gen/forms.lua"] = { valor = { seq = { entry = { 6, 0 } } }, master = { seq = { entry = { 6, 0 } } } },
		["kh2sora/gen/valor_combat.lua"] = { atkp = {}, ptya = fixture.valor.ptya, motion = fixture.valor.motion, root = {} },
		["kh2sora/gen/master_combat.lua"] = { atkp = {}, ptya = fixture.master.ptya, motion = fixture.master.motion, root = {} } }
end
local function world(cv, o)
	cv = cv or {}
	cv.kh2sora_debug_combat, cv.kh2sora_debug_move, cv.kh2sora_feature_master = 1, 0, 1
	if cv.kh2sora_feature_formroot == nil then cv.kh2sora_feature_formroot = 1 end
	o = o or {}
	return Stub.new({ server = o.server ~= false, cv = cv, gen = gen(o.drop) })
end
local function drive(W, p, form, n)
	W.tick({ [p] = {} })
	p:SetDriveReq(form); p:SetDriveSeq(p:GetDriveSeq() + 1)
	for _ = 1, n or 80 do W.tick({ [p] = {} }) end
end

check.run("drivein_hits_around_him", function()
	for _, form in ipairs({ 1, 4 }) do
		for _, af in ipairs({ 0, 1 }) do
			local W = world({ kh2sora_feature_airfinish = af })
			local p = W.player({ id = 1 })
			local near, behind, far = W.box({ pos = V(100, 0, 0) }), W.box({ pos = V(-150, 0, 0) }), W.box({ pos = V(400, 0, 0) })
			local friend = W.box({ pos = V(0, 80, 0), friend = true })
			drive(W, p, form)
			check.eq(p:GetKS_form(), form)
			check.eq(#(near.hits or {}), 1, "once"); check.eq(#(behind.hits or {}), 1, "all round")
			check.eq(far.hits, nil); check.eq(friend.hits, nil)
			check.eq(near.hits[1].dmg, 14, "200 x (Sora's Magic 6 + 1) / 100: the Magic stat")
			check.eq(W.count("HIT .*atkp=125 .*wep=drivein"), 2); check.eq(p:GetKS_connected(), false)
		end
	end
end)

-- s9 (the user's log): sv_hurt.lua keeps a tick's blast damage on the player ({ tick, rows }); it had the same field name, and the Drive broke
check.run("drivein_after_an_explosion_hit_him", function()
	local W = world()
	local p = W.player({ id = 1 })
	local near = W.box({ pos = V(100, 0, 0) })
	p.kh2sora_blast = { tick = 5, { hp = 100 } }
	drive(W, p, 1)
	check.eq(#(near.hits or {}), 1); check.eq(p.kh2sora_blast.tick, 5, "the hurt side's own table is left alone")
end)

-- kh2sora_feature_keyblades 1: his held Keyblade's Magic (not its Attack), the same sphere round his body, still once
check.run("drivein_with_a_held_keyblade", function()
	local W = world()
	KH2Sora.KbOn = function() return true end
	KH2Sora.HeldKeyblade = function() return "r0" end
	KH2Sora.HeldSlot = function() return nil end
	KH2Sora.HeldRow = function() return { mag = 6 } end
	local p = W.player({ id = 1 })
	local near = W.box({ pos = V(-150, 0, 0) })
	drive(W, p, 1)
	KH2Sora.KbOn, KH2Sora.HeldKeyblade, KH2Sora.HeldSlot, KH2Sora.HeldRow = nil, nil, nil, nil
	check.eq(#(near.hits or {}), 1); check.eq(near.hits[1].dmg, 24, "200 x (6 + 6) / 100")
	check.eq(W.count("HIT .*wep=drivein .*kb=r0 mag=12"), 1)
end)

check.run("drivein_hit_timing_and_again", function()
	local W = world()
	local p = W.player({ id = 1 })
	local e = W.box({ pos = V(100, 0, 0) })
	W.tick({ [p] = {} })
	p:SetDriveReq(1); p:SetDriveSeq(1)
	local at
	for i = 1, 80 do
		W.tick({ [p] = {} })
		if e.hits and not at then at = p:GetModeGFR() end
	end
	check.eq(at >= 18 and at <= 20, true, "GFR " .. tostring(at))
	p:SetDriveReq(0); p:SetDriveSeq(2)
	for _ = 1, 20 do W.tick({ [p] = {} }) end
	check.eq(p:GetKS_form(), 0)
	p:SetDriveReq(4); p:SetDriveSeq(3)
	for _ = 1, 80 do W.tick({ [p] = {} }) end
	check.eq(#e.hits, 2, "the next Drive hits again")
end)

check.run("drivein_asks_for_consent", function()
	local W = world({ kh2sora_pvp = 0 })
	local p, q, r = W.player({ id = 1 }), W.player({ id = 2, pos = V(90, 0, 0) }), W.player({ id = 3, pos = V(0, 90, 0) })
	for _, s in ipairs({ q, r }) do W.tick({ [s] = {} }) end
	W.duel = q
	drive(W, p, 1)
	check.eq(#(q.hits or {}), 1, "the duel opponent"); check.eq(r.hits, nil, "not a bystander")
end)

check.run("drivein_off_old_build_client", function()
	local W = world({ kh2sora_feature_formroot = 0 })
	local p, e = W.player({ id = 1 }), W.box({ pos = V(100, 0, 0) })
	drive(W, p, 1)
	check.eq(e.hits, nil, "switch 0: nothing, as before")
	W = world(nil, { drop = true })
	p, e = W.player({ id = 1 }), W.box({ pos = V(100, 0, 0) })
	drive(W, p, 1)
	check.eq(e.hits, nil, "a build without it"); check.eq(p:GetKS_form(), 1)
	W = world(nil, { server = false })
	p, e = W.player({ id = 1 }), W.box({ pos = V(100, 0, 0) })
	drive(W, p, 1)
	check.eq(e.hits, nil, "the client only predicts the motion"); check.eq(p:GetKS_form(), 1)
end)

-- ---------------------------------------------------------------- long steps on stairs (Valor's A302 goes up to 34 u a step)
-- a hull swept through boxes { x0, x1, z0, z1 } (endless in y), as util.TraceHull
local function sweep(boxes, t)
	local s, d, best, n, solid = t.start, t.endpos - t.start, 1, V(), false
	for _, b in ipairs(boxes) do
		local lo = { x = b[1] - t.maxs.x, z = b[3] - t.maxs.z }
		local hi = { x = b[2] - t.mins.x, z = b[4] - t.mins.z }
		local t0, t1, ax = -1, 2, nil
		for _, k in ipairs({ "x", "z" }) do
			if math.abs(d[k]) < 1e-12 then
				if s[k] <= lo[k] + 1e-4 or s[k] >= hi[k] - 1e-4 then t0, t1 = 3, 0 end
			else
				local a, c = (lo[k] - s[k]) / d[k], (hi[k] - s[k]) / d[k]
				if a > c then a, c = c, a end
				if a > t0 then t0, ax = a, k end
				t1 = math.min(t1, c)
			end
		end
		if t0 < t1 - 1e-9 and t1 > 1e-6 then
			if t0 < -1e-4 then solid = true elseif t0 <= best then
				best, n = math.max(0, t0), V(ax == "x" and (d.x > 0 and -1 or 1) or 0, 0, ax == "z" and (d.z > 0 and -1 or 1) or 0)
			end
		end
	end
	if solid then best = 0 end
	local back = best < 1 and math.max(0, best - 0.03 / math.max(d:Length(), 1e-6)) or 1 -- Source stops 1/32 u before
	return { Hit = best < 1 or solid, Fraction = back, HitPos = s + d * back, HitNormal = n, StartSolid = solid, AllSolid = solid, Entity = nil }
end

local function run_a302(rise, run, up, on, slope)
	local g, z, y = gen(), {}, {}
	for f = 0, 74 do z[f], y[f] = math.max(0, math.min(600, (f - 10) * 43)), 0 end
	local c, motion = g["kh2sora/gen/valor_combat.lua"], {}
	for k, v in pairs(fixture.valor.motion) do motion[k] = v end
	motion.a302 = { frames = 74 }
	c.motion, c.root = motion, { a302 = { z = z, x = y, y = y, yaw = y } }
	local W = Stub.new({ server = true, cv = { kh2sora_feature_formroot = on, kh2sora_feature_master = 1 }, gen = g })
	local boxes = { { -4000, 40, -400, 0 } } -- the landing he starts on
	for i = 1, 60 do boxes[#boxes + 1] = { 40 + (i - 1) * run, i < 60 and 40 + i * run or 9000, -2000, (up and 1 or -1) * i * rise } end
	if slope then -- a floor and a slope of that many degrees from x = 100 on (the stub's own trace)
		local n = V(-math.sin(math.rad(slope)), 0, math.cos(math.rad(slope)))
		W.slopes = { { n = n, c = n.x * 100 } }
	else
		util.TraceHull = function(t) return sweep(boxes, t) end
	end
	local p = W.player({ id = 1, pos = V(0, 0, 0.03) })
	drive(W, p, 1)
	local Pack = require("kh2sora.core.loco_pack")
	p:SetMode(Pack.mode_id("attack")); p:SetModeGFR(0); p:SetYaw(0); p:SetKS_swing(7)
	p:SetKS_atk(require("kh2sora.core.attack").motion_id("a302"))
	local x0, cut = p.pos.x, false
	for _ = 1, 70 do
		W.tick({ [p] = {} })
		local m = Pack.mode_name(p:GetMode())
		if m == "fall" then cut = true end
		if m ~= "attack" then break end
	end
	return (p.pos.x - x0) * 2.54, cut, p.pos.z
end

check.run("long_steps_stop_at_a_steep_slope", function() -- steepslope work's rule also holds in the split steps (groundStep)
	for _, deg in ipairs({ 47, 54, 70 }) do
		local d, cut, z = run_a302(0, 100, true, 1, deg)
		check.eq(cut, false, deg .. ": he stays on the floor"); check.eq(z < 1, true, deg .. ": not lifted, z " .. z)
		check.eq(d > 100 and d < 100 * 2.54, true, deg .. ": stopped at it, " .. d .. " cm")
	end
end)

check.run("long_steps_take_the_stairs", function()
	for _, c in ipairs({ { 8, 12 }, { 8, 16 }, { 7, 11 } }) do
		for _, up in ipairs({ true, false }) do
			local d, cut, z = run_a302(c[1], c[2], up, 1)
			local at = string.format("%d / %d %s", c[1], c[2], up and "up" or "down")
			check.eq(cut, false, at .. ": the swing is not cut")
			check.near(d, 600, 3, at); check.eq(math.abs(z) > 80, true, at .. " z " .. z)
		end
	end
	local d = run_a302(0, 100, true, 1)
	check.near(d, 600, 0.5, "flat")
end)
