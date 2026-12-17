-- Anti Form through the real Move hook and the server's hits (anti task 6; GMod stubs of tests/lib/move_stub.lua): the Square dash with its
-- NO_HIT frames, his own root tracks, hits from the shapes on his body, no Keyblade blade, 3+ players, base Sora unchanged.
local check = require("lib.check")
local Stub = require("lib.move_stub")
local Pack = require("kh2sora.core.loco_pack")
local Units = require("kh2sora.core.units")
local combat = require("fixtures.combat_ref")
local ref = require("fixtures.anti_ref")
local V = Stub.V

local function world(server, cv, over)
	cv = cv or {}
	if cv.kh2sora_feature_anti == nil then cv.kh2sora_feature_anti = 1 end
	cv.kh2sora_debug_combat = 1
	cv.kh2sora_debug_move = 0
	local gen = { ["kh2sora/gen/anti_combat.lua"] = { atkp = ref.atkp, ptya = ref.ptya, motion = ref.motion, root = ref.root },
		["kh2sora/gen/anti_blade.lua"] = { r = {}, l = {} }, ["kh2sora/gen/anti_bodyvol.lua"] = ref.bodyvol,
		["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = combat.ptya, motion = combat.motion }, ["kh2sora/gen/blade.lua"] = {},
		["kh2sora/gen/rootmotion.lua"] = { a300 = { z = { [0] = 0, [60] = 0 } } },
		["kh2sora/gen/forms.lua"] = { anti = { seq = { entry = { frames = 6 }, jump = { frames = 28, loop = 28 }, a322 = { frames = 108, loop = 108 } } } } }
	for k, v in pairs(over or {}) do gen[k] = v or nil end
	return Stub.new({ server = server, cv = cv, gen = gen })
end
local function drive(W, p)
	W.tick({ [p] = {} })
	p:SetDriveReq(6); p:SetDriveSeq(p:GetDriveSeq() + 1)
	for _ = 1, 80 do W.tick({ [p] = {} }) end
	check.eq(p:GetKS_form(), 6, "in Anti")
end
local function press(b) return { down = { [b] = true } } end
local function cm(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) / Units.khcm_to_u(1) end

check.run("square_dash", function()
	for _, stick in ipairs({ false, true }) do
		local W = world(true)
		local p = W.player({ id = 1 })
		drive(W, p)
		local at, hitfree = p.pos, {}
		local c = press(IN_SPEED)
		if stick then c.y = 1 end
		for _ = 1, 3 do W.tick({ [p] = c }) end
		check.eq(Pack.mode_name(p:GetMode()), "attack", "stick " .. tostring(stick))
		local back, top = 0, 0
		for _ = 1, 160 do
			back, top = math.min(back, p.pos.x - at.x), math.max(top, p.pos.z)
			hitfree[p:GetModeGFR()] = hitfree[p:GetModeGFR()] or p:GetKS_iframes() > 0
			W.tick({ [p] = {} })
			if Pack.mode_name(p:GetMode()) ~= "attack" then break end
		end
		check.near(cm(p.pos, at), 1242, 3, "12.4 m along his facing when he is free (GFR 92)")
		check.eq(Pack.mode_name(p:GetMode()), "idle", "he stands: the floor is under 24 cm below")
		W.tick({ [p] = {} }); W.tick({ [p] = {} })
		check.eq(p.pos.z, 0, "on the floor"); check.eq(W.count("LAND"), 0)
		check.near(back / Units.khcm_to_u(1), stick and back / Units.khcm_to_u(1) or -270, 8, "first 2.7 m back")
		check.near(top / Units.khcm_to_u(1), 93.7, 3, "the hop")
		for g, free in pairs(hitfree) do
			if g > 0 and g < 7 then check.eq(free, true, "NO_HIT at " .. g) elseif g > 10 then check.eq(free, false, "he can be hit at " .. g) end
		end
	end
end)

-- review of 4ddf9cc9: past a ledge he falls on the step the dash ends; no idle step in mid-air, so no jump and no new dash from there
check.run("dash_past_a_ledge_falls_at_once", function()
	for _, key in ipairs({ IN_JUMP, IN_SPEED, IN_ATTACK, 0 }) do
		local W = world(true)
		local p = W.player({ id = 1 })
		drive(W, p)
		W.holeX = p.pos.x + 300
		for _ = 1, 3 do W.tick({ [p] = press(IN_SPEED) }) end
		local seen
		for i = 1, 160 do
			W.tick({ [p] = (p:GetModeGFR() >= 88 and key ~= 0 and i % 2 == 0) and press(key) or {} })
			local m = Pack.mode_name(p:GetMode())
			if m ~= "attack" then seen = m break end
		end
		check.eq(p.pos.x > W.holeX, true, "over the void")
		check.eq(seen, key == IN_ATTACK and "airattack" or "fall", "key " .. key); check.eq(W.count("SWING a322"), 1)
	end
end)

check.run("dash_hits_nothing_and_stops_at_a_wall", function()
	local W = world(true)
	local p = W.player({ id = 1 })
	drive(W, p)
	local e = W.box({ pos = V(60, 0, 0) })
	W.wallX = 120
	for _ = 1, 3 do W.tick({ [p] = press(IN_SPEED) }) end
	for _ = 1, 130 do W.tick({ [p] = {} }) end
	check.eq(#(e.hits or {}), 0); check.eq(p.pos.x <= 120 - 16 + 1e-6, true, "in front of the wall")
end)

-- a box that stays in front of him (or dx, dy units from him); Attack once; every landed row
local function combo(W, p, n, dx, dy)
	dx, dy = dx or 30, dy or 0
	local e = W.box({ pos = V(p.pos.x + dx, p.pos.y + dy, p.pos.z) })
	for i = 1, n or 150 do
		e.pos = V(p.pos.x + dx, p.pos.y + dy, p.pos.z)
		W.tick({ [p] = i <= 3 and press(IN_ATTACK) or {} })
	end
	return e
end

check.run("body_hits_with_repeats", function()
	for _, af in ipairs({ 0, 1 }) do
		local W = world(true, { kh2sora_feature_airfinish = af })
		local p = W.player({ id = 1 })
		drive(W, p)
		local F = world(true, { kh2sora_feature_airfinish = af })
		local q = F.player({ id = 1 })
		drive(F, q)
		combo(F, q)
		check.eq(F.count("SWING a300"), 1, "straight in front, under 2.4 m: ptya Id 5")
		check.eq(F.count("HIT .* atkp=476 .* bvol=3"), 4, "Interval 8: 48, 56, 64, 72")
		W.use()
		combo(W, p, nil, 20, 20)
		check.eq(W.count("SWING a301"), 1, "45 degrees off his front: ptya Id 4")
		check.eq(W.count("HIT .* atkp=457 .* bvol=7"), 1); check.eq(W.count("HIT .* atkp=459 .* bvol=4"), 1)
		check.eq(W.count("HIT .* atkp=532 .* bvol=8"), 1); check.eq(W.count("HIT .* atkp=533 .* bvol=8"), 1)
		check.eq(W.count("HIT .* atkp=531 .* bvol=8"), 3, "Interval 10: 12, 22, 32 (the attack is off at 42)")
		check.eq(W.count("HIT .* atkp=531 .* bvol=7"), 2, "its second attack (range 33) has its own timer: 17, 27")
		check.eq(W.count("base blade hits"), 0); check.eq(W.count("ERROR"), 0)
	end
end)

-- the air finisher F333 rises with its own root (DATA 85.7 cm) while gravity is off (GFR 16..73), then he falls from up there
check.run("a333_rises", function()
	local W = world(true)
	local p = W.player({ id = 1 })
	drive(W, p)
	local e = W.box({ pos = V(p.pos.x + 20, p.pos.y + 20, 0) }) -- F333 = ptya Id 7: an enemy more than 22.5 degrees off his front
	local z0, z1, after = nil, nil, nil
	for i = 1, 900 do
		e.pos = V(p.pos.x + 20, p.pos.y + 20, p.pos.z)
		local down = {}
		if i <= 22 then down[IN_JUMP] = true elseif i % 8 < 4 then down[IN_ATTACK] = true end
		W.tick({ [p] = { down = down } })
		if W.count("SWING a333") > 0 then
			if Pack.mode_name(p:GetMode()) == "airattack" then
				if p:GetModeGFR() >= 16 then z0 = z0 or p.pos.z; z1 = p.pos.z end
			else
				after = after or p.pos.z
				break
			end
		end
	end
	check.eq(W.count("SWING a333"), 1, "two air swings, then the finisher on an enemy (air limit 3)")
	local rise = (z1 - z0) / Units.khcm_to_u(1)
	check.near(rise, 90.7 - 62, 8, "its own root, GFR 16 on"); check.eq(after < z1 + 1e-6, true, "then down, no jump in height")
end)

check.run("no_data_no_hits", function() -- never the base Keyblade, never base Sora's shapes
	local W = world(true, nil, { ["kh2sora/gen/anti_bodyvol.lua"] = false, ["kh2sora/gen/bodyvol.lua"] = ref.bodyvol })
	local p = W.player({ id = 1 })
	drive(W, p)
	check.eq(#(combo(W, p).hits or {}), 0); check.eq(W.count("base blade hits"), 0)
end)

check.run("base_sora_has_no_body_hits", function()
	local W = world(true)
	local p = W.player({ id = 1 })
	check.eq(#(combo(W, p).hits or {}), 0, "the stub's base blade is empty"); check.eq(W.count("bvol="), 0)
end)

check.run("four_soras", function()
	local W = world(true)
	local P, E = {}, {}
	for i = 1, 4 do
		P[i] = W.player({ id = i, pos = V(0, 2000 * i, 0) })
		if i ~= 3 then drive(W, P[i]) end -- the third stays base Sora
	end
	for i = 1, 4 do E[i] = W.box({ pos = V(30, 2000 * i, 0) }) end
	for t = 1, 150 do
		local c = {}
		for i, p in ipairs(P) do
			if p.valid then
				E[i].pos = V(p.pos.x + 30, p.pos.y, p.pos.z)
				c[p] = t <= 3 and press(IN_ATTACK) or {}
			end
		end
		if t == 60 then P[4].valid = false; c[P[4]] = nil end -- he leaves in the middle of his combo
		W.tick(c)
	end
	check.eq(#(E[1].hits or {}), 7, "1 + 1 + 4 + 1"); check.eq(#(E[2].hits or {}), 7, "no shared timers"); check.eq(#(E[3].hits or {}), 0)
	check.eq(#(E[4].hits or {}) < 7, true); check.eq(W.count("ERROR"), 0)
	for i = 1, 2 do for _, h in ipairs(E[i].hits) do check.eq(h.by, P[i]) end end
end)

check.run("dash_predicted", function()
	local S, C = world(true), world(false)
	C.globals = S.globals
	S.use()
	local p = S.player({ id = 1 })
	C.use()
	local q = C.player({ id = 1 })
	S.use(); drive(S, p)
	for i = 1, 130 do
		local c = i >= 2 and i <= 4 and press(IN_SPEED) or {}
		C.use()
		for k, v in pairs(p.nv) do q.nv[k] = v end
		q.pos, q.old, C.tickn = p.pos, p.old, S.tickn
		C.tick({ [q] = c }); local a = C.snapshot(q)
		S.use(); S.tick({ [p] = c })
		for k, v in pairs(S.snapshot(p)) do
			if type(v) == "number" and type(a[k]) == "number" then check.near(v, a[k], 1e-9, k .. " tick " .. i) else check.eq(v, a[k], k .. " tick " .. i) end
		end
	end
end)
