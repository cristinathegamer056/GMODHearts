-- The Glide through the real Move hook (final task 7): sh_move.lua under GMod stubs (tests/lib/move_stub.lua): off = main, the same on the
-- server and a predicting client, four Soras at once.
local check = require("lib.check")
local Stub = require("lib.move_stub")
local Pack = require("kh2sora.core.loco_pack")
local fixture = require("fixtures.combat_ref")
local Units = require("kh2sora.core.units")
local V = Stub.V

local root = { roll = { z = {} } }
for g = 0, 52 do root.roll.z[g] = 8 * g end
local function world(server, cv, opts)
	cv = cv or {}
	if cv.kh2sora_feature_final == nil then cv.kh2sora_feature_final = 1 end
	cv.kh2sora_debug_move = cv.kh2sora_debug_move or 0
	local fc, fb = fixture.final, opts and opts.blade
	return Stub.new({ server = server, cv = cv, gen = { ["kh2sora/gen/final_combat.lua"] = { atkp = opts and opts.atkp or {}, ptya = fc.ptya, motion = fc.motion, root = opts and opts.root },
		["kh2sora/gen/kbreach.lua"] = opts and opts.reach, ["kh2sora/gen/final_blade.lua"] = fb, ["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fixture.ptya, motion = fixture.motion },
		["kh2sora/gen/blade.lua"] = {}, ["kh2sora/gen/rootmotion.lua"] = root, ["kh2sora/gen/forms.lua"] = { final = { seq = { entry = { frames = 6 },
			jump = { frames = 48, loop = 24 }, fall = { frames = 36, loop = 20 }, land = { frames = 32, loop = 32 } } } } } })
end
local function diff(a, b)
	for k, v in pairs(a) do
		local w = b[k]
		if type(v) == "number" and type(w) == "number" and math.abs(v - w) < 1e-9 then w = v end
		if v ~= w then return k .. ": " .. tostring(v) .. " / " .. tostring(w) end
	end
	return nil
end
-- jumps, then Square held in the air with a turning stick
local function script(i, seed)
	local t = (i + 17 * seed) % 150
	local r = (math.floor(i / 25) * 7919 + seed * 104729) % 97
	local c = { x = (r % 3) - 1, y = (math.floor(r / 3) % 3) - 1, yaw = (i * seed) % 180, down = {} }
	if t < 30 then c.down[IN_JUMP] = true end
	if t >= 32 and t < 32 + r then c.down[IN_SPEED] = true end
	if r % 5 == 0 and t % 40 == 39 then c.down[IN_ATTACK] = true end
	return c
end
local function drive(W, p)
	W.tick({ [p] = {} })
	p:SetDriveReq(5); p:SetDriveSeq(p:GetDriveSeq() + 1)
	for _ = 1, 80 do W.tick({ [p] = {} }) end
	check.eq(p:GetKS_form(), 5, "in Final")
end

check.run("final_off_is_main", function()
	local function run(cv)
		local W = world(true, cv)
		local p = W.player({ id = 1 })
		local out = {}
		for i = 1, 600 do W.tick({ [p] = script(i, 3) }); out[i] = W.snapshot(p) end
		return out, W
	end
	local a, W = run({ kh2sora_feature_final = 0, kh2sora_final_level = 7, kh2sora_debug_move = 1 })
	check.eq(W.count("GLIDE"), 0)
	for _, cv in ipairs({ { kh2sora_final_level = 7, kh2sora_feature_drive = 0 }, { kh2sora_final_level = 2 } }) do
		local b = run(cv)
		for i = 1, 600 do check.eq(diff(a[i], b[i]), nil, "tick " .. i) end
	end
end)

check.run("glide_predicted", function()
	for _, form in ipairs({ 5, 0 }) do
		local cv = { kh2sora_final_level = 5, kh2sora_debug_move = 1 }
		local S, C = world(true, cv), world(false, cv)
		C.globals = S.globals
		S.use()
		local p = S.player({ id = 1 })
		C.use()
		local q = C.player({ id = 1 })
		S.use()
		if form == 5 then drive(S, p) end
		local seen = {}
		for i = 1, 1500 do
			C.use()
			for k, v in pairs(p.nv) do q.nv[k] = v end
			q.pos, q.old, C.tickn = p.pos, p.old, S.tickn
			C.tick({ [q] = script(i, 5) })
			S.use(); S.tick({ [p] = script(i, 5) })
			check.eq(diff(S.snapshot(p), C.snapshot(q)), nil, "tick " .. i)
			local m = Pack.mode_name(p:GetMode())
			seen[m] = (seen[m] or 0) + 1
			if p:GetKS_gbank_l() then seen.l = true elseif p:GetKS_gbank_r() then seen.r = true end
		end
		check.eq((seen.glide or 0) > 50, true, "glides, form " .. form); check.eq((seen.hover or 0) > 0, true, "hovers " .. tostring(seen.hover))
		check.eq(seen.l and seen.r, true, "leans both ways")
		check.eq(S.count("GLIDE start") > 3, true); check.eq(S.count("GLIDE start"), C.count("GLIDE pred start"), "the same starts")
		check.eq(S.count("GLIDE end"), C.count("GLIDE pred end"), "and ends")
	end
end)

check.run("four_soras_glide_apart", function()
	local function run(ids)
		local W = world(true, { kh2sora_final_level = 5 })
		local ps, out = {}, {}
		for id = 1, 4 do
			if ids[id] then ps[id] = W.player({ id = id, pos = V(0, 3000 * id, 0) }); out[id] = {} end
		end
		for i = 1, 500 do
			local c = {}
			if i == 3 then for id, p in pairs(ps) do if id % 2 == 1 then p:SetDriveReq(5); p:SetDriveSeq(1) end end end
			for id, p in pairs(ps) do c[p] = i <= 80 and {} or script(i, id + 3) end
			W.tick(c)
			for id, p in pairs(ps) do out[id][i] = W.snapshot(p) end
		end
		return out
	end
	local all = run({ true, true, true, true })
	for id = 1, 4 do
		local one = run({ [id] = true })
		for i = 1, 500 do check.eq(diff(all[id][i], one[id][i]), nil, "sora " .. id .. " tick " .. i) end
	end
end)

-- ---------------------------------------------------------------- his Keyblades hit outside swings (final task 6). Made-up blade segments:
-- a Keyblade straight ahead at chest height; the windows and rows are DATA (research 3b)
local function blade(j)
	local t = {}
	for name, w in pairs({ blow_f = { { 3, 20, 1387 - j, 1, 20 } }, blow_b = { { 3, 20, 1387 - j, 1, 20 } }, blow_f_land = { { 0, 20, 1277 + j, 1, 20 } },
		blow_b_land = { { 0, 20, 1277 + j, 1, 20 } }, hover = { { 1, 99, 162, 1, 0 } }, jump = { { 2, 12, 1273 + j, 1, 20 }, { 12, 47, 1286 + j, 1, 10 } }, fall = { { 2, 20, 1275 + j, 1, 20 } },
		land = { { 0, 20, 1277 + j, 1, 20 } }, glide = { { 0, 59, 1281 + j, 1, 100 } }, glide_l = { { 0, 59, 1281 + j, 1, 100 } },
		glide_r = { { 0, 59, 1281 + j, 1, 100 } }, item = { { 1, 38, 1284 + j, 1, 20 }, { 38, 46, 1449 + j, 1, 200 } } }) do
		local seg = {}
		for g = 0, 60 do seg[g] = { 0, 100, 20, 0, 100, 120 } end
		t[name] = { win = w, seg = seg }
	end
	return t
end
local ROWS = {}
for j = 0, 1 do
	ROWS[1281 + j] = { power = 100, react = 3, ks1 = 30, ks2 = 0, interval = 30, drive = 6 }
	for id, pw in pairs({ [1284] = 20, [1449] = 200 }) do ROWS[id + j] = { power = pw, react = 0, ks1 = 0, ks2 = 0, interval = 0 } end
	ROWS[1286 + j] = { power = 10, react = 0, ks1 = 0, ks2 = 0, interval = 10 }
	for _, id in ipairs({ 1273, 1275, 1277, 1386 }) do ROWS[id + j] = { power = 20, react = 0, ks1 = 0, ks2 = 0, interval = 0 } end
end
local OPTS = { blade = { r = blade(0), l = blade(1) }, atkp = ROWS }

-- his air finisher E332 (KH2's own height keys, P_EX100_ULTF.mset slot 732): up 400 cm by GFR 140, down to -400 at 164; range 3 all the way
check.run("a332_rises_and_slams", function()
	local y, k = { [0] = 0 }, { 0, 0, 80, 0, 92, 50, 120, 300, 140, 400, 160, -220, 164, -400, 180, -300 }
	for i = 3, #k, 2 do for g = k[i - 2] + 1, k[i] do y[g] = k[i - 1] + (k[i + 1] - k[i - 1]) * (g - k[i - 2]) / (k[i] - k[i - 2]) end end
	local swing, seg = {}, blade(0).glide.seg
	for _, n in ipairs({ "a330", "a331" }) do swing[n] = { win = { { 4, 30, 900, 1, 20 } }, seg = seg } end
	for _, case in ipairs({ "open", "ceiling", "ledge", "ceiling and no floor" }) do
		local W = world(true, { kh2sora_debug_combat = 1, kh2sora_feature_airfinish = 1, kh2sora_feature_aircombo = 1 }, { blade = { r = swing, l = {} }, atkp = { [900] = ROWS[1273] }, root = { a332 = { y = y } } })
		local p = W.player({ id = 1 })
		drive(W, p)
		local e = W.box({ pos = V(p.pos.x + 30, p.pos.y, 0) }) -- straight in front of him: hits count the combo on
		local z0, top, last, up, after = nil, -1e9, nil, 0, nil
		for i = 1, 1200 do
			local down = {}
			if i <= 22 then down[IN_JUMP] = true elseif i % 8 < 4 and not z0 then down[IN_ATTACK] = true end
			if z0 then e.valid = false else e.pos = V(p.pos.x + 30, p.pos.y, p.pos.z) end
			if i == 20 then p.pos = p.pos + V(0, 0, 900) end -- room for the two swings before it
			W.tick({ [p] = { down = down } })
			if W.count("SWING a332") > 0 then
				if not z0 then
					if case == "open" or case == "ceiling" then p.pos = V(p.pos.x, p.pos.y, 60) end
					z0 = p.pos.z
					if case:find("ceiling") then W.ceilZ = z0 + 72 + 60 end
					if case == "ledge" or case == "ceiling and no floor" then W.holeX = -1e6 end
				end
				local m = Pack.mode_name(p:GetMode())
				top = math.max(top, p.pos.z)
				if m ~= "airattack" then
					after = after or m
					up = math.max(up, p.pos.z - (last or p.pos.z))
					last = p.pos.z
					if m == "idle" or p.pos.z < z0 - 2000 then break end
				end
			end
		end
		check.eq(W.count("SWING a332"), 1, case)
		check.near((top - z0) / Units.khcm_to_u(1), case:find("ceiling") and 60 / Units.khcm_to_u(1) or 400, 25, case .. ": the top")
		check.eq(after, case == "open" and "land" or after, case); check.eq(up < 0.5, true, case .. ": never thrown up after it, " .. up)
	end
end)

check.run("glide_hits_every_interval", function()
	local W = world(true, { kh2sora_final_level = 7, kh2sora_debug_combat = 1 }, OPTS)
	local p = W.player({ id = 1 })
	drive(W, p)
	-- up, then a hover over the same spot (no stick = no hit: hover has none), then a glide into the target
	local function key(b, t) local c = t or {} c.down = {} for _, k in ipairs(b) do c.down[k] = true end return c end
	for _ = 1, 40 do W.tick({ [p] = key({ IN_JUMP }) }) end
	W.tick({ [p] = key({ IN_JUMP }) })
	for _ = 1, 4 do W.tick({ [p] = key({ IN_SPEED }) }) end
	check.eq(Pack.mode_name(p:GetMode()), "hover")
	local h = p.pos
	local e = W.box({ pos = V(h.x + 30, h.y, h.z - 10) })
	local n0 = #(e.hits or {})
	for _ = 1, 20 do W.tick({ [p] = key({ IN_SPEED }) }) end
	check.eq(#(e.hits or {}), n0, "the hover has no damage window")
	W.tick({ [p] = key({ IN_SPEED }, { y = 1 }) })
	local at = {}
	for i = 1, 140 do
		e.pos = V(p.pos.x + 30, p.pos.y, p.pos.z - 10) -- it stays in front of him
		local b = #(e.hits or {})
		W.tick({ [p] = key({ IN_SPEED }, { y = 1 }) })
		if #(e.hits or {}) > b then at[#at + 1] = i end
	end
	check.eq(Pack.mode_name(p:GetMode()), "glide")
	local r, l = W.count("HIT .* atkp=1281 .* src=motion m=glide"), W.count("HIT .* atkp=1282 .* src=motion m=glide")
	check.eq(r >= 4 and r <= 5, true, "140 ticks = about 127 GFR: one hit per 30 GFR, right " .. r); check.eq(l, r, "and left")
	check.eq(p:GetKS_connected(), false, "no combo hit bit")
end)

-- the stick flipped from side to side in the glide: each lean is another motion but no new attack (EXE keeps an attack whose row and
-- group stay), so the target is hit no more often than by a straight glide
check.run("a_lean_is_no_new_attack", function()
	local W = world(true, { kh2sora_final_level = 7, kh2sora_debug_combat = 1 }, OPTS)
	local p = W.player({ id = 1 })
	drive(W, p)
	local J, S = { [IN_JUMP] = true }, { [IN_SPEED] = true }
	for _ = 1, 41 do W.tick({ [p] = { down = J } }) end
	W.tick({ [p] = { down = S, y = 1 } })
	local e, leans, was = W.box({ pos = V(p.pos.x, p.pos.y, p.pos.z) }), 0, nil
	for i = 1, 140 do
		e.pos = V(p.pos.x, p.pos.y, p.pos.z - 10)
		W.tick({ [p] = { down = S, y = 1, x = math.floor(i / 5) % 2 * 2 - 1 } })
		local b = p:GetKS_gbank_l()
		if b ~= was then leans, was = leans + 1, b end
	end
	check.eq(Pack.mode_name(p:GetMode()), "glide"); check.eq(leans > 8, true, "leans " .. leans)
	for _, id in ipairs({ 1281, 1282 }) do
		local n = W.count("HIT .* atkp=" .. id .. " .* src=motion")
		check.eq(n >= 1 and n <= 5, true, "row " .. id .. ": one hit per 30 GFR, not " .. n)
	end
end)

check.run("jump_and_fall_hit_base_does_not", function()
	for _, form in ipairs({ 5, 0 }) do
		local W = world(true, { kh2sora_final_level = 1, kh2sora_debug_combat = 1 }, OPTS)
		local p = W.player({ id = 1 })
		if form == 5 then drive(W, p) end
		local e = W.box({ pos = V(p.pos.x + 30, p.pos.y, p.pos.z) })
		for i = 1, 200 do
			e.pos = V(p.pos.x + 30, p.pos.y, p.pos.z)
			W.tick({ [p] = { down = { [IN_JUMP] = i < 60 or nil } } })
		end
		if form == 0 then
			check.eq(W.count("HIT "), 0)
		else
			check.eq(W.count("HIT .* atkp=1273 "), 1); check.eq(W.count("HIT .* atkp=1274 "), 1)
			check.eq(W.count("HIT .* atkp=1275 "), 1, "one fall = one attack, though it loops"); check.eq(W.count("HIT .* atkp=1277 "), 1)
			check.eq(W.count("HIT .* atkp=1286 ") > 1, true, "the rise: every 10 GFR")
		end
	end
end)

-- finalair: every such hit goes out with its row, its hand and his form, so each client can draw its spark (sv_sound.lua, core/sndevent.lua)
check.run("jump_hits_say_their_spark", function()
	local W = world(true, { kh2sora_final_level = 1, kh2sora_debug_combat = 1 }, OPTS)
	local p = W.player({ id = 1 })
	drive(W, p)
	local seen, bad = {}, 0
	KH2Sora.SoundSrv = { hit = function(_, row, _, _, atkp, _, _, _, _, _, left, body, form)
		seen[atkp .. (left and " l" or " r")] = true
		if type(row) ~= "table" or body or form ~= 5 then bad = bad + 1 end
	end }
	local e = W.box({ pos = V(p.pos.x + 30, p.pos.y, p.pos.z) })
	for i = 1, 200 do
		e.pos = V(p.pos.x + 30, p.pos.y, p.pos.z)
		W.tick({ [p] = { down = { [IN_JUMP] = i < 60 or nil } } })
	end
	KH2Sora.SoundSrv = nil
	for _, k in ipairs({ "1273 r", "1274 l", "1286 r", "1275 r", "1277 r" }) do check.eq(seen[k], true, k) end
	check.eq(bad, 0)
end)

-- E110, Final's item motion (DATA W_EX010_ULTF slot 36): his Keyblades hit in it too, each item used = a new attack; the last window touches the first, so it lands twice (core/rehit.lua twins)
check.run("item_hits_base_does_not", function()
	for _, form in ipairs({ 5, 0 }) do
		local W = world(true, { kh2sora_final_level = 1, kh2sora_debug_combat = 1, kh2sora_feature_combat = 1 }, OPTS)
		local p = W.player({ id = 1 })
		if form == 5 then drive(W, p) end
		local e = W.box({ pos = V(p.pos.x + 30, p.pos.y, p.pos.z) })
		local use
		KH2Sora.ItemInput = function(_, _, _, n) if n > 0 then local u = use use = nil return u end end
		for n = 1, 2 do
			use = 1
			for _ = 1, 3 do W.tick({ [p] = {} }) end
			check.eq(Pack.mode_name(p:GetMode()), "item")
			for _ = 1, 90 do W.tick({ [p] = {} }) end
			for _, id in ipairs({ 1284, 1285, 1449, 1450 }) do
				check.eq(W.count("HIT .* atkp=" .. id .. " .* src=motion m=item"), form == 5 and n * (id >= 1449 and 2 or 1) or 0, "form " .. form .. " item " .. n .. " row " .. id)
			end
		end
		KH2Sora.ItemInput = nil
	end
end)

check.run("motion_hits_three_players", function()
	local W = world(true, { kh2sora_final_level = 1, kh2sora_debug_combat = 1 }, OPTS)
	local P, E = {}, {}
	for i = 1, 3 do
		P[i] = W.player({ id = i, pos = V(0, 400 * (i - 1), 0) })
		if i < 3 then drive(W, P[i]) end -- the third stays base Sora
	end
	for i = 1, 3 do E[i] = W.box({ pos = V(P[i].pos.x + 30, P[i].pos.y, 0) }) end
	local shared = W.box({ pos = V(0, 0, 0) })
	for i = 1, 200 do
		local cmds = {}
		for k = 1, 3 do
			E[k].pos = V(P[k].pos.x + 30, P[k].pos.y, P[k].pos.z)
			cmds[P[k]] = { down = { [IN_JUMP] = i < 60 or nil } }
		end
		shared.pos = V(P[1].pos.x + 30, 200, P[1].pos.z) -- between two of them: nobody reaches it
		W.tick(cmds)
	end
	check.eq(#(E[1].hits or {}) > 4, true); check.eq(#E[1].hits, #(E[2].hits or {}), "the same jump, the same hits: no shared state")
	check.eq(#(E[3].hits or {}), 0, "base Sora's jump hits nothing"); check.eq(#(shared.hits or {}), 0)
	for i = 1, 2 do for _, h in ipairs(E[i].hits) do check.eq(h.by, P[i]) end end
end)

-- atkp 162 (Power 0, DATA) lies over E300 / E302 / E332 and the hover: it is no attack, kh2sora_feature_abilities_a or not
check.run("power_0_rows_never_hit", function()
	local b = { r = blade(0), l = blade(1) }
	for _, h in pairs(b) do
		for _, n in ipairs({ "a300", "a301" }) do h[n] = { win = { { 8, 17, 1400, 2, 25 }, { 0, 60, 162, 1, 0 } }, seg = h.jump.seg } end
	end
	for _, ga in ipairs({ 0, 1 }) do
		local W = world(true, { kh2sora_final_level = 1, kh2sora_debug_combat = 1, kh2sora_feature_abilities_a = ga }, { blade = b, atkp = ROWS })
		local p = W.player({ id = 1 })
		drive(W, p)
		local e = W.box({ pos = V(p.pos.x + 30, p.pos.y, p.pos.z) })
		for i = 1, 60 do
			e.pos = V(p.pos.x + 30, p.pos.y, p.pos.z)
			W.tick({ [p] = { down = { [IN_ATTACK] = i < 4 or nil } } })
		end
		check.eq(W.count("HIT .* atkp=1400 "), 2, "one for each hand"); check.eq(W.count("HIT .* atkp=162 "), 0)
	end
end)

-- kh2sora_feature_keyblades 1: the jump / fall windows use the Keyblades he held at that motion's start (reach and Attack)
check.run("motion_hits_with_the_held_keyblades", function()
	local W = world(true, { kh2sora_final_level = 1, kh2sora_debug_combat = 1 }, { blade = OPTS.blade, atkp = ROWS,
		reach = { m0 = { [1] = { { -250, 10 } } }, ["00"] = { [1] = { { -20, 10 } } }, ["30"] = { [1] = { { -20, 10 } } } } })
	local FAR = 270 / require("kh2sora.core.units").KHCM_PER_UNIT -- his grip is 20 cm out
	local held = "m0"
	KH2Sora.KbOn = function() return true end
	KH2Sora.HeldKeyblade = function() return held end
	KH2Sora.HeldSlot = function() return "30" end
	local p = W.player({ id = 1 })
	drive(W, p)
	local far = W.box({ pos = V(p.pos.x + FAR, p.pos.y, p.pos.z) })
	for i = 1, 200 do
		far.pos = V(p.pos.x + FAR, p.pos.y, p.pos.z)
		if i == 5 then held = "00" end -- in mid-jump
		W.tick({ [p] = { down = { [IN_JUMP] = i < 60 or nil } } })
	end
	check.eq(W.count("HIT .* atkp=1273 .* src=motion m=jump kb=m0 str=12"), 1, "Fenrir's reach, 2 + 7 + Star Seeker's 3")
	check.eq(W.count("HIT .* atkp=1275 "), 0, "the fall after the change: the Kingdom Key is too short")
	KH2Sora.KbOn, KH2Sora.HeldKeyblade, KH2Sora.HeldSlot = nil, nil, nil
end)

-- he is knocked into the air: his Keyblades hit then too, and on the landing (DATA slots 64 / 68 / 72 / 76)
check.run("blow_and_its_landing_hit", function()
	for _, form in ipairs({ 5, 0 }) do
		local W = world(true, { kh2sora_final_level = 1, kh2sora_debug_combat = 1 }, OPTS)
		local p = W.player({ id = 1 })
		if form == 5 then drive(W, p) end
		local e = W.box({ pos = V(p.pos.x + 30, p.pos.y, p.pos.z) })
		p:SetHitReact(0x0B); p:SetHitKs1(15); p:SetHitKs2(6); p:SetHitDir(V(-1, 0, 0)); p:SetHitSeq(p:GetHitSeq() + 1)
		local seen = {}
		for _ = 1, 200 do
			e.pos = V(p.pos.x + 30, p.pos.y, p.pos.z)
			W.tick({ [p] = {} })
			seen[Pack.mode_name(p:GetMode()) or "-"] = true
		end
		check.eq(seen.blow and seen.blowland, true, "he was blown away and landed")
		local n = form == 5 and 1 or 0
		check.eq(W.count("HIT .* atkp=1387 .* src=motion m=blow_"), n); check.eq(W.count("HIT .* atkp=1386 .* src=motion m=blow_"), n)
		check.eq(W.count("HIT .* atkp=1277 .* m=blow_._land"), n); check.eq(W.count("HIT .* atkp=1278 .* m=blow_._land"), n)
	end
end)

-- out over the void (no floor anywhere below = KH2's height 0): the glide ends, and none starts there
check.run("glide_over_no_floor", function()
	local W = world(true, { kh2sora_final_level = 7, kh2sora_debug_move = 1 }, OPTS)
	local p = W.player({ id = 1 })
	drive(W, p)
	W.holeX = p.pos.x + 500
	local function key(b, y) local c = { y = y, down = {} } for _, k in ipairs(b) do c.down[k] = true end return c end
	for _ = 1, 35 do W.tick({ [p] = key({ IN_JUMP }, 1) }) end
	for _ = 1, 400 do
		W.tick({ [p] = key({ IN_SPEED }, 1) })
		if W.count("GLIDE end") > 0 then break end
	end
	check.eq(W.count("GLIDE start"), 1); check.eq(W.count("GLIDE end .*why=floor"), 1); check.eq(p.pos.x > W.holeX - 40, true)
	W.tick({ [p] = key({}, 1) }); W.tick({ [p] = key({ IN_SPEED }, 1) })
	check.eq(W.count("GLIDE start"), 1)
end)
