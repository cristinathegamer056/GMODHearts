-- Wisdom Form through the real glue (wisdom task 8): sh_move.lua's Move hook, sv_shots.lua and sv_combat.lua under GMod stubs
-- (tests/lib/move_stub.lua): off = main, the same on the server and a predicting client, three Soras at once, the bullets' hits and ends.
local check = require("lib.check")
local Stub = require("lib.move_stub")
local fixture = require("fixtures.combat_ref")
local V = Stub.V

local root = { roll = { z = {} } }
for g = 0, 52 do root.roll.z[g] = 8 * g end
local function gen(drop)
	local w = { atkp = {}, ptya = fixture.wisdom.ptya, motion = fixture.wisdom.motion, shot = fixture.wisdom.shot }
	local g = { ["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fixture.ptya, motion = fixture.motion }, ["kh2sora/gen/blade.lua"] = {},
		["kh2sora/gen/rootmotion.lua"] = root, ["kh2sora/gen/forms.lua"] = { wisdom = { seq = { entry = { 6, 0 } } } },
		["kh2sora/gen/wisdom_combat.lua"] = w, ["kh2sora/gen/wisdom_blade.lua"] = { r = {}, l = {} } }
	for _, k in ipairs(drop or {}) do g["kh2sora/gen/" .. k .. ".lua"] = nil end
	return g
end
local function world(server, cv, opts)
	cv = cv or {}
	if cv.kh2sora_feature_wisdom == nil then cv.kh2sora_feature_wisdom = 1 end
	cv.kh2sora_debug_combat, cv.kh2sora_debug_move = cv.kh2sora_debug_combat or 1, cv.kh2sora_debug_move or 0
	local o = { server = server, cv = cv, gen = gen(opts and opts.drop) }
	return Stub.new(o)
end
local FWD = { y = 1 }
local function hold(b, t) local c = { down = {} } for k, v in pairs(t or {}) do c[k] = v end for _, k in ipairs(b) do c.down[k] = true end return c end
local function into_wisdom(W, p)
	W.tick({ [p] = {} }) -- (a fresh state takes no Drive queued before it)
	p:SetDriveReq(2); p:SetDriveSeq(p:GetDriveSeq() + 1)
	for _ = 1, 80 do W.tick({ [p] = {} }) end
	check.eq(p:GetKS_form(), 2, "in Wisdom")
end
local function diff(a, b)
	for k, v in pairs(a) do
		local w = b[k]
		if type(v) == "number" and type(w) == "number" and math.abs(v - w) < 1e-9 then w = v end
		if v ~= w then return k .. ": " .. tostring(v) .. " / " .. tostring(w) end
	end
	return nil
end
-- a fixed script of inputs
local function script(i, seed)
	local r = (i * 7919 + seed * 104729) % 97
	local c = { x = (r % 3) - 1, y = (math.floor(r / 3) % 3) - 1, yaw = (i * seed) % 180, down = {} }
	if i % 23 < 6 then c.down[IN_ATTACK] = true end
	if (i + seed) % 61 < 30 then c.down[IN_SPEED] = true end
	if (i + 2 * seed) % 83 < 9 then c.down[IN_JUMP] = true end
	return c
end

check.run("feature_off_is_main", function()
	-- wisdom 0 with the files there, and 1 on a server without drive: every variable as without the feature
	local function run(cv)
		local W = world(true, cv)
		local p = W.player({ id = 1 })
		W.box({ pos = V(200, 0, 0) })
		local out = {}
		for i = 1, 400 do W.tick({ [p] = script(i, 3) }); out[i] = W.snapshot(p) end
		return out, W
	end
	local a = run({ kh2sora_feature_wisdom = 0 })
	local b, W = run({ kh2sora_feature_wisdom = 1, kh2sora_feature_drive = 0 })
	for i = 1, 400 do check.eq(diff(a[i], b[i]), nil, "tick " .. i) end
	check.eq(W.count("SHOT"), 0); check.eq(W.count("QRUN"), 0); check.eq(#W.KH.ShotList(), 0)
	-- on, but not learned (Wisdom LV1 = no Quick Run for base) and not in the form: the same too
	local c = run({ kh2sora_feature_wisdom = 1, kh2sora_wisdom_level = 2 })
	for i = 1, 400 do check.eq(diff(a[i], c[i]), nil, "LV2 tick " .. i) end
end)

check.run("client_predicts_the_server", function()
	-- the client runs each command from the server's last state: the same result in every variable, through shots, Quick Runs and jumps
	local S = world(true, { kh2sora_wisdom_level = 5 })
	local p = S.player({ id = 1 })
	local C = world(false, { kh2sora_wisdom_level = 5 })
	C.globals = S.globals
	local q = C.player({ id = 1 })
	S.use(); into_wisdom(S, p)
	local qruns, shots = 0, 0
	for i = 1, 900 do
		C.use()
		for k, v in pairs(p.nv) do q.nv[k] = v end
		q.pos, q.old, C.tickn = p.pos, p.old, S.tickn
		C.tick({ [q] = script(i, 5) })
		S.use(); S.tick({ [p] = script(i, 5) })
		check.eq(diff(S.snapshot(p), C.snapshot(q)), nil, "tick " .. i)
		local m = require("kh2sora.core.loco_pack").mode_name(p:GetMode())
		if m == "qrun" then qruns = qruns + 1 elseif m == "attack" or m == "airattack" then shots = shots + 1 end
	end
	check.eq(qruns > 20, true, "the script does Quick Runs"); check.eq(shots > 20, true, "and shots")
	check.eq(S.count("SHOT spawn") > 5, true)
end)

check.run("three_soras_do_not_mix", function()
	-- Wisdom, base and Wisdom stepped in turn: each as if alone
	local function run(ids)
		local W = world(true, { kh2sora_wisdom_level = 7 })
		local ps, out = {}, {}
		for _, id in ipairs({ 1, 2, 3 }) do
			if ids[id] then
				ps[id] = W.player({ id = id, pos = V(0, 3000 * id, 0) })
				out[id] = {}
			end
		end
		for i = 1, 400 do
			local c = {}
			if i == 3 then for id, p in pairs(ps) do if id ~= 2 then p:SetDriveReq(2); p:SetDriveSeq(1) end end end
			for id, p in pairs(ps) do c[p] = i <= 80 and {} or script(i, id + 3) end
			W.tick(c)
			for id, p in pairs(ps) do out[id][i] = W.snapshot(p) end
		end
		return out
	end
	local all = run({ true, true, true })
	for id = 1, 3 do
		local one = run({ [id] = true })
		for i = 1, 400 do check.eq(diff(all[id][i], one[id][i]), nil, "sora " .. id .. " tick " .. i) end
	end
end)

-- ---------------------------------------------------------------- bullets
local function shooter(cv, opts)
	local W = world(true, cv, opts)
	local p = W.player({ id = 1 })
	into_wisdom(W, p)
	return W, p
end
local function fire(W, p, n, t)
	W.tick({ [p] = hold({ IN_ATTACK }, t) })
	for _ = 1, n or 90 do W.tick({ [p] = t or {} }) end
end

check.run("shots_hit_with_magic", function()
	local W, p = shooter()
	local e = W.box({ pos = V(300, 0, 0) })
	fire(W, p)
	check.eq(W.count("SHOT spawn ply=1 motion=a300"), 3); check.eq(#(e.hits or {}), 3, "one hit each")
	check.eq(W.count("SHOT end .* why=hit"), 3); check.eq(#W.KH.ShotList(), 0)
	-- Magic 7: ceil(20 x 7 / 100) = 2, 2, and the third (sub 3) ceil(25 x 7 / 100) = 2
	for i = 1, 3 do check.eq(e.hits[i].dmg, 2); check.eq(e.hits[i].by, p) end
	check.eq(W.count("HIT .* atkp=859 .* kh2=2 .* wep=shot sub=0"), 2); check.eq(W.count("HIT .* wep=shot sub=3"), 1)
	check.eq(W.react.ent, e)
end)

-- kh2sora_feature_keyblades 1: the Magic of the Keyblade he held at the swing's start (a bullet lands later)
check.run("shots_home_on_a_bosss_lock_on_part", function()
	local W = world(true)
	local p = W.player({ id = 1 })
	local b = require("lib.boss_stub").new(V, { pos = V(300, 0, 40), dead = false })
	W.ents[#W.ents + 1] = b
	W.KH.BossCanHit = function() return true end
	W.KH.BossTakeHit = function(e) W.took = (W.took or 0) + (e == b and 1 or 0) end
	into_wisdom(W, p)
	local Shots, seen = require("kh2sora.core.shots"), {}
	local real = Shots.step
	Shots.step = function(s, t) seen[#seen + 1] = t return real(s, t) end
	local ok, err = pcall(function()
		for i = 1, 200 do W.tick({ [p] = i < 5 and hold({ IN_ATTACK }) or {} }) end
	end)
	Shots.step = real
	if not ok then error(err, 0) end
	check.eq(#seen > 0, true, "homing"); check.near(seen[1].y, 40 * 2.54 + 72, 1e-6); check.eq((W.took or 0) > 0, true, "and it lands")
	-- the balls on his bones (sv_boss.lua BossTarget): none on the way = none hit, though every bullet crosses his box
	local at, asked = V(300, 400, 80), 0
	W.KH.BossTarget = function(t, kh)
		asked = asked + 1
		t.at = { { x = at.x, y = at.y, z = at.z, r = 10 } }; t.balls = { { pos = kh(at), r = 25.4 } }
		return t
	end
	W.KH.BossNear = function(_, l) return l end
	W.KH.BossTakeHit = function(_, _, _, _, _, _, ball) W.took = W.took + 1; check.eq(ball, 1) end
	W.took = 0
	for i = 1, 200 do W.tick({ [p] = i < 5 and hold({ IN_ATTACK }) or {} }) end
	check.eq(asked > 0, true); check.eq(W.took, 0)
	at = V(300, 0, 40 + 72 / 2.54)
	for i = 1, 200 do W.tick({ [p] = i < 5 and hold({ IN_ATTACK }) or {} }) end
	check.eq(W.took > 0, true)
end)

check.run("shots_use_the_held_keyblades_magic", function()
	local W, p = shooter()
	local e = W.box({ pos = V(300, 0, 0) })
	local row = { set = "g0", str = 0, mag = 14 }
	KH2Sora.KbOn = function() return true end
	KH2Sora.HeldRow = function() return row end
	KH2Sora.HeldKeyblade = function() return row.set end
	KH2Sora.HeldSlot = function() return nil end
	W.tick({ [p] = { down = { [IN_ATTACK] = true } } })
	W.tick({ [p] = {} })
	row = { set = "00", str = 3, mag = 1 }
	for _ = 1, 80 do W.tick({ [p] = {} }) end
	check.eq(#(e.hits or {}) >= 1, true)
	check.eq(e.hits[1].dmg, 4, "ceil(20 x (6 + 14) / 100)")
	KH2Sora.KbOn, KH2Sora.HeldRow, KH2Sora.HeldKeyblade, KH2Sora.HeldSlot = nil, nil, nil, nil
end)

check.run("shots_count_as_connected", function()
	local W, p = shooter()
	W.box({ pos = V(200, 0, 0) })
	for i = 1, 3 do
		fire(W, p, 42)
		if i < 3 then check.eq(p:GetKS_connected(), true) end
	end
	for _ = 1, 100 do W.tick({ [p] = {} }) end
	check.eq(W.count("motion=a303") >= 5, true, "two shots, then the finisher: " .. W.count("motion=a303"))
end)

check.run("finisher_thirteen", function()
	local W, p = shooter()
	local e = W.box({ pos = V(250, 0, 0) })
	p.nv.KS_d74, p.nv.KS_d75 = 2, 1
	p:SetMode(12); p:SetKS_atk(151); p:SetModeGFR(38); p:SetKS_connected(true)
	W.tick({ [p] = hold({ IN_ATTACK }) })
	for _ = 1, 160 do W.tick({ [p] = {} }) end
	check.eq(W.count("SHOT spawn ply=1 motion=a303"), 13); check.eq(#e.hits, 13)
	check.eq(W.count("wep=shot sub=5"), 1); check.eq(e.hits[13].dmg, 7, "ceil(100 x 7 / 100)")
	check.eq(e.hits[13].force.z > 0, true, "thrown straight up (DATA KS1 30, KS2 0)"); check.near(e.hits[13].force.x, 0, 1e-6)
	check.eq(W.react.plan.kind, "blow")
end)

check.run("no_target_flies_out", function()
	local W, p = shooter()
	fire(W, p)
	check.eq(W.count("SHOT spawn"), 3); check.eq(W.count("SHOT end .* why=life age=32"), 3)
end)

check.run("a_wall_stops_them", function()
	local W, p = shooter()
	W.wallX = 100
	local e = W.box({ pos = V(140, 0, 0) })
	fire(W, p)
	check.eq(W.count("SHOT end .* why=wall"), 3); check.eq(e.hits, nil, "nothing through it")
end)

-- review I1 / I2: what is solid stops them, as in the client's picture: a prop that does not move (prop_dynamic, kh2sora_dbg_box), a
-- door; a wide prop he can hit is hit where the bullet touches it, not only near its middle
check.run("a_solid_prop_or_door_stops_them", function()
	for _, y in ipairs({ 0, 50 }) do
		local W, p = shooter()
		local door = W.box({ kind = "prop", solid = 6, mt = 0, pos = V(120, y, 0), hx = 2, hy = 64 })
		local e = W.box({ pos = V(200, 0, 0) })
		fire(W, p)
		check.eq(W.count("SHOT spawn"), 3); check.eq(W.count("SHOT end .* why=wall"), 3, "y=" .. y)
		check.eq(e.hits, nil, "nothing through it"); check.eq(door.hits, nil)
	end
end)

check.run("a_wide_prop_is_hit_off_its_middle", function()
	for _, y in ipairs({ 0, 110 }) do
		local W, p = shooter()
		local fence = W.box({ kind = "prop", solid = 6, mt = 6, friend = true, pos = V(150, y, 0), hx = 4, hy = 130 }) -- (friend: no auto target)
		local e = W.box({ pos = V(240, 0, 0) })
		fire(W, p)
		check.eq(W.count("SHOT end .* why=hit"), 3, "y=" .. y); check.eq(#(fence.hits or {}), 3); check.eq(e.hits, nil)
	end
end)

check.run("a_target_before_the_prop_is_hit_first", function()
	local W, p = shooter()
	W.box({ kind = "prop", solid = 6, mt = 0, pos = V(230, 0, 0), hx = 2, hy = 64 })
	local e = W.box({ pos = V(190, 0, 0) })
	fire(W, p)
	check.eq(#(e.hits or {}), 3)
end)

check.run("one_query_per_sora_and_tick", function()
	local W, p = shooter()
	local q = W.player({ id = 2, pos = V(0, 300, 0) })
	for k, v in pairs(p.nv) do q.nv[k] = v end
	for _, s in ipairs({ p, q }) do
		s.nv.KS_d74, s.nv.KS_d75 = 2, 1
		s:SetMode(12); s:SetKS_atk(151); s:SetModeGFR(38); s:SetKS_connected(true)
	end
	W.tick({ [p] = hold({ IN_ATTACK }), [q] = hold({ IN_ATTACK }) })
	local most = 0
	for _ = 1, 160 do
		W.finds = 0
		W.tick({ [p] = {}, [q] = {} })
		most = math.max(most, W.finds)
	end
	check.eq(W.count("SHOT spawn"), 26); check.eq(most, 2, "two Soras, many bullets: two queries a tick")
end)

check.run("one_in_front_of_the_wall_is_hit", function()
	local W, p = shooter()
	W.wallX = 260
	local e = W.box({ pos = V(240, 0, 0) })
	fire(W, p)
	check.eq(#e.hits, 3)
end)

check.run("target_dies_or_turns_friend", function()
	for _, how in ipairs({ "dead", "friend", "valid" }) do
		local W, p = shooter()
		local e = W.box({ pos = V(900, 0, 0) })
		W.tick({ [p] = hold({ IN_ATTACK }) })
		for _ = 1, 20 do W.tick({ [p] = {} }) end
		check.eq(W.count("SHOT spawn") > 0, true)
		if how == "valid" then e.valid = false else e[how] = true end
		for _ = 1, 100 do W.tick({ [p] = {} }) end
		check.eq(e.hits, nil, how); check.eq(W.count("why=life"), 3, how)
	end
end)

check.run("never_himself_nor_a_friend_nor_a_player_without_pvp", function()
	local W, p = shooter()
	local f, q = W.box({ pos = V(150, 0, 0), friend = true }), W.player({ id = 2, pos = V(220, 0, 0) })
	local e = W.box({ pos = V(320, 0, 0) })
	fire(W, p)
	check.eq(f.hits, nil); check.eq(q.hits, nil); check.eq(p.hits, nil); check.eq(#e.hits, 3)
	W.duel = q
	fire(W, p)
	check.eq(#q.hits, 3, "my duel opponent")
end)

check.run("a_guard_blocks_and_repels_nobody", function()
	local W, p = shooter({ kh2sora_pvp = 1 })
	local q = W.player({ id = 2, pos = V(220, 0, 0) })
	q.block = true
	fire(W, p)
	check.eq(W.count("SHOT end .* why=blocked"), 3); check.eq(q.combo.spell, true, "not a blade"); check.eq(p:GetKS_connected(), false)
end)

check.run("shots_owner_gone", function()
	-- Review Focus 2: each end drops what is in the air at once, with its reason, and hits nothing later
	local ends = { off = function(W) W.cv.kh2sora_feature_wisdom = 0 end, death = function(_, p) p.dead = true end, become = function(_, p) p.sora = false end,
		engine = function(_, p) p:SetMode(0) end, revert = function(_, p) p:SetKS_form(0) end, gone = function(_, p) p.valid = false end }
	for why, fn in pairs(ends) do
		local W, p = shooter()
		local e = W.box({ pos = V(600, 0, 0) })
		W.tick({ [p] = hold({ IN_ATTACK }) })
		for _ = 1, 18 do W.tick({ [p] = {} }) end
		check.eq(#W.KH.ShotList() > 0, true, why)
		fn(W, p)
		W.tick({})
		check.eq(#W.KH.ShotList(), 0, why); check.eq(W.count("SHOT end .* why=" .. why) > 0, true, why)
		for _ = 1, 60 do W.tick({}) end
		check.eq(e.hits, nil, why)
	end
end)

check.run("owner_dies_from_his_own_hit", function()
	-- the hit's damage hooks may kill him: the other bullets go on the same tick, no error
	local W, p = shooter()
	local e = W.box({ pos = V(300, 0, 0) })
	e.on_hit = function() p.dead = true end
	fire(W, p, 40)
	check.eq(#e.hits, 1); check.eq(#W.KH.ShotList(), 0)
end)

check.run("a_cut_swing_shoots_no_more", function()
	local W, p = shooter()
	W.tick({ [p] = hold({ IN_ATTACK }) })
	for _ = 1, 14 do W.tick({ [p] = {} }) end
	check.eq(W.count("SHOT spawn"), 1)
	p:SetHitReact(3); p:SetHitKs1(32767); p:SetHitKs2(32767); p:SetHitDir(V(-1, 0, 0)); p:SetHitSeq(p:GetHitSeq() + 1)
	for _ = 1, 60 do W.tick({ [p] = {} }) end
	check.eq(W.count("SHOT spawn"), 1)
end)

check.run("missing_data_costs_only_the_shots", function()
	-- no shot rows / no tip / no blade file: he still moves and swings, one line each, no error, base Sora's blade never sweeps
	local W = world(true, {}, { drop = { "wisdom_blade" } })
	W.KH.FormGen[2] = { motion = W.KH.FormGen[2].motion, atkp = {} }
	local p = W.player({ id = 1 })
	into_wisdom(W, p)
	local e = W.box({ pos = V(60, 0, 0) })
	fire(W, p); fire(W, p)
	check.eq(W.count("SHOT none"), 1); check.eq(W.count("SWING a300") > 0, true); check.eq(e.hits, nil)
	check.eq(W.count("no wisdom blade data"), 0, "his Keyblade never hits: nothing to warn about")
end)

check.run("base_quick_run_in_the_glue", function()
	local W = world(true, { kh2sora_wisdom_level = 5, kh2sora_debug_move = 1 })
	local p = W.player({ id = 1 })
	for _ = 1, 5 do W.tick({ [p] = FWD }) end
	for _ = 1, 40 do W.tick({ [p] = hold({ IN_SPEED }, FWD) }) end
	check.eq(W.count("QRUN start ply=1 lv=2 form=base") >= 1 or W.count("QRUN start ply=1 lv=2") >= 1, true, "a held roll")
	for _ = 1, 80 do W.tick({ [p] = {} }) end
	check.eq(W.count("QRUN end ply=1 why=release") + W.count("QRUN end ply=1 why=time"), 1)
	-- the roll and the Guard off: Square still runs (level 0 roll)
	W = world(true, { kh2sora_wisdom_level = 5, kh2sora_debug_move = 1, kh2sora_feature_roll = 0, kh2sora_feature_guard = 0 })
	p = W.player({ id = 1 })
	for _ = 1, 5 do W.tick({ [p] = FWD }) end
	W.tick({ [p] = hold({ IN_SPEED }, FWD) }); W.tick({ [p] = hold({ IN_SPEED }, FWD) }); W.tick({ [p] = hold({ IN_SPEED }, FWD) })
	check.eq(W.count("QRUN start"), 1)
end)

check.run("quick_run_off_on_the_ability_screen", function() -- base Sora only, each player for himself; Square still rolls
	local W = world(true, { kh2sora_wisdom_level = 7, kh2sora_debug_move = 1 })
	local p, q = W.player({ id = 1 }), W.player({ id = 2, pos = Stub.V(0, 3000, 0) })
	KH2Sora.GrowthOn = function(ply, name) return not (name == "quickrun" and ply == p) end
	for _ = 1, 5 do W.tick({ [p] = FWD, [q] = FWD }) end
	for _ = 1, 40 do W.tick({ [p] = hold({ IN_SPEED }, FWD), [q] = hold({ IN_SPEED }, FWD) }) end
	check.eq(W.count("QRUN start ply=1"), 0, "his is off"); check.eq(W.count("QRUN start ply=2 lv=3 form=base"), 1, "the other's is not")
	check.eq(p:GetDrawPos().x ~= 0 or p:GetDrawPos().y ~= 0, true, "he rolled")
	for _ = 1, 200 do W.tick({ [p] = {}, [q] = {} }) end
	into_wisdom(W, p)
	for _ = 1, 10 do W.tick({ [p] = hold({ IN_SPEED }, FWD) }) end
	check.eq(W.count("QRUN start ply=1 lv=4 form=wisdom"), 1, "Wisdom keeps his own")
	KH2Sora.GrowthOn = function() return true end
end)

check.run("quick_run_over_an_edge_and_into_a_wall", function()
	local W = world(true, { kh2sora_wisdom_level = 5 })
	local p = W.player({ id = 1 })
	into_wisdom(W, p)
	W.holeX = 60
	for _ = 1, 30 do W.tick({ [p] = hold({ IN_SPEED }, FWD) }) end
	check.eq(p.pos.x > 120, true, "past the edge at " .. p.pos.x); check.near(p.pos.z, 0, 0.1, "at the same height")
	for _ = 1, 60 do W.tick({ [p] = {} }) end
	check.eq(p.pos.z < -20, true, "then down")
	W = world(true, { kh2sora_wisdom_level = 5 })
	p = W.player({ id = 1 })
	into_wisdom(W, p)
	W.wallX = 100
	for _ = 1, 60 do W.tick({ [p] = hold({ IN_SPEED }, FWD) }) end
	check.near(p.pos.x, 84, 1, "the hull stops at it")
end)

check.run("late_joiner", function()
	-- he first sees a Sora in the middle of it: the state is all in the NetworkVars
	local S = world(true, { kh2sora_wisdom_level = 5 })
	local p = S.player({ id = 1 })
	into_wisdom(S, p)
	for i = 1, 77 do S.tick({ [p] = script(i, 5) }) end
	local C = world(false, { kh2sora_wisdom_level = 5 })
	C.globals = S.globals
	local q = C.player({ id = 1 })
	for k, v in pairs(p.nv) do q.nv[k] = v end
	q.pos, q.old, C.tickn = p.pos, p.old, S.tickn
	for i = 78, 200 do
		S.use(); S.tick({ [p] = script(i, 5) })
		C.use(); C.tick({ [q] = script(i, 5) })
		q:SetKS_connected(p:GetKS_connected())
		check.eq(diff(S.snapshot(p), C.snapshot(q)), nil, "tick " .. i)
	end
end)
