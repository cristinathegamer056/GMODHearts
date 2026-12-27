-- Sephiroth's Flash with several players (decided, 2026-12-26: everybody in its way gets their own Block): core/bossrun.lua, core/bossfight.lua (face), core/bdxvm.lua (own words). A made-up
-- boss whose script is written after the rules of his; then REAL: KH2SORA_SEPH_GEN, else SKIP. Both are asked the same questions.
local check = require("lib.check")
local F = require("lib.seph_fix")
local BdxVM = require("kh2sora.core.bdxvm")
local BossRun, BossFight, BossObj, BossGen, BossCmd = require("kh2sora.core.bossrun"), require("kh2sora.core.bossfight"), require("kh2sora.core.bossobj"), require("kh2sora.core.bossgen"), require("kh2sora.core.bosscmd")
local Made = require("lib.seph_flash")
local W, WORD, made = F.W, Made.WORD, Made.def

local function ring(n) local l = {}; for i = 1, n do local a = 2 * math.pi * (i - 1) / n; local r = i == 1 and 200 or 330 + 5 * i; l[i] = { r * math.sin(a), r * math.cos(a) } end return l end -- (1 is the nearest: he aims at 1)
local KINDS = { { "made", made, "flash", "rc" } }
if F.real() then KINDS[2] = { "REAL", F.real, "atk_split_flash", "rc_success" } else print("SKIP REAL (KH2SORA_SEPH_GEN)") end

-- n fighters in the way, `pressed` = { [id] = true } press Block 10 frames after it is offered (o.late: the test presses later) -> t, stopped on the frame after the blow
local function flash(k, at, pressed, o)
	o = o or {}
	local t = F.start(k[2](), { at = at, hp = function() return 60 end, star = o.star, air = o.air, grace = o.grace, rng = 5 })
	t.step(100) -- (his own opening Flash comes at 220)
	for i, p in ipairs(at) do t.at[i] = { p[1] + t.boss.pos.x, p[2] + t.boss.pos.z, p[3] } end
	check.eq(BossObj.act_engine(t.boss, k[1] == "made" and "fl" or k[3]), true)
	t.evs, t.hits, t.offered, t.pressed, t.k = {}, {}, {}, {}, k
	local g = 0
	while t.boss.motion.slot ~= 204 or t.boss.motion.t < 40 do
		t.step(1); g = g + 1; assert(g < 200, "no Flash")
		for id = 1, #at do
			local c = BossCmd.view(t.fight, id)
			if c == 664 and not t.offered[id] then t.offered[id] = t.f end
			if pressed[id] and not o.late and t.offered[id] and t.f == t.offered[id] + 10 then t.pressed[id] = { BossRun.press(t.run, id, 664, 0) } end
		end
	end
	return t
end
local function act(t) return t.k[1] == "made" and ({ fl = t.k[3], rc = t.k[4], ar = "air" })[t.boss.act] or t.boss.act end
local function cap(t, id) local h = BossRun.holds(t.run)[id]; return h and h.slot or 0 end
local function n_of(l, f) local n = 0; for _, e in ipairs(l) do if f(e) then n = n + 1 end end return n end
local function blow(t) local g = 0; while n_of(t.hits, function(h) return h.row == 1353 end) == 0 do t.step(1); g = g + 1; assert(g < 40, "he does not strike") end t.step(3) end
local function ok(t) check.eq(#t.log, 0, t.log[1]); for _, l in ipairs(t.all or {}) do check.eq(l:find("ERROR"), nil, l) end end

for _, k in ipairs(KINDS) do
	local function run(name, fn) check.run(k[1] .. ": " .. name, fn) end

	run("Block is offered to everybody in his reach, for KH2's half a second, once; in the air dark and refused", function()
		for _, n in ipairs({ 1, 4, 8 }) do
			local t = flash(k, ring(n), {}, { air = function(id) return id == 2 end })
			for id = 1, n do
				check.eq(t.offered[id] ~= nil, true, "fighter " .. id); check.eq(BossRun.barred(t.run, id), id == 2)
				local yes, why = BossRun.press(t.run, id, 664, 0); check.eq(yes, id ~= 2); if id == 2 then check.eq(why, "float") end
				t.step(1); if id ~= 2 then check.eq((BossCmd.view(t.fight, id)), 0, "not again to one who blocks") end
			end
			check.eq(t.fight.pick, 1, "he goes on aiming at the same one"); ok(t)
		end
	end)

	run("alone: pressed: he is bounced, he holds nothing back; not pressed: held, 13 blows, one every 4 frames", function()
		local t = flash(k, ring(1), { true }); check.eq(t.pressed[1][1], true); check.eq(cap(t, 1), 252)
		blow(t); check.eq(act(t), k[4]); check.eq(cap(t, 1), 253); check.eq(t.hits[1].refused, true, "met, no harm")
		t.step(100); check.eq(n_of(t.hits, function(h) return not h.refused end), 0, "unharmed"); check.eq(cap(t, 1), 0); check.eq(BdxVM.peek_own(t.vm, 1, W + WORD), 0, "the next Flash asks him anew"); ok(t)
		t = flash(k, ring(1), {}); t.how = function(h) if h.row == 1354 then BossRun.let_go(t.run, h.id) end return "hit" end
		blow(t); check.eq(act(t), k[3]); check.eq(cap(t, 1), 254); check.eq(t.hits[1].refused, nil)
		t.step(110); local b = {}; for _, h in ipairs(t.hits) do if h.row == 1354 then b[#b + 1] = h.f end end
		check.eq(#b, 13); for i = 2, #b do check.eq(b[i] - b[i - 1], 4) end
		check.eq(#t.ev("fly_to_jump"), 1); check.eq(cap(t, 1), 0); ok(t)
	end)

	run("two, all four cases: each is safe by his own Block alone; the one he aims at counts before the friend", function()
		for _, c in ipairs({ { true, true }, { true, false }, { false, true }, { false, false } }) do
			local t = flash(k, ring(2), c)
			blow(t)
			check.eq(act(t), c[1] and k[4] or k[3], "the target's Block decides")
			for id = 1, 2 do
				check.eq(cap(t, id), c[id] and 253 or 254, "fighter " .. id)
				check.eq(n_of(t.hits, function(h) return h.id == id and not h.refused end), c[id] and 0 or 1)
			end
			t.step(20)
			for id = 1, 2 do check.eq(n_of(t.evs, function(e) return e[1] == "screen" and e[2] == "whiteout" and e.who == id end), 1, "white on his own screen, once"); check.eq(n_of(t.evs, function(e) return e[1] == "screen" and e[2] == "whitein" and e.who == id end), 1) end
			check.eq(n_of(t.evs, function(e) return e[1] == "screen" and e.who == nil end), 0)
			for id = 1, 2 do check.eq(BossRun.holds(t.run)[id].watch, true, "his camera looks at Sephiroth") end
			t.step(100); for id = 1, 2 do check.eq(BdxVM.peek_own(t.vm, id, W + WORD), 0); check.eq(cap(t, id), 0) end
			check.eq(n_of(t.hits, function(h) return h.row == 1354 and not h.refused and c[h.id] end), 0, "his Block holds for the blows too"); ok(t)
		end
	end)

	run("eight in the way, three pressed: three unharmed, five held, each in blows of his own, one act", function()
		for _, target in ipairs({ true, false }) do
			local c = { [1] = target or nil, [4] = true, [6] = true, [7] = not target or nil }
			local t = flash(k, ring(8), c)
			local acts, last = 0, act(t)
			local g = 0; while n_of(t.hits, function(h) return h.row == 1353 end) < 8 do t.step(1); if act(t) ~= last then acts, last = acts + 1, act(t) end g = g + 1; assert(g < 30) end
			check.eq(t.hits[1].id, 1, "the one he aims at first")
			for i = 1, 4 do t.step(1); if act(t) ~= last then acts, last = acts + 1, act(t) end end
			check.eq(acts, target and 1 or 0); check.eq(act(t), target and k[4] or k[3])
			for id = 1, 8 do check.eq(cap(t, id), c[id] and 253 or 254, "fighter " .. id) end
			t.how = function(h) if h.row == 1354 then BossRun.let_go(t.run, h.id) end return "hit" end
			t.step(110)
			for id = 1, 8 do local n = n_of(t.hits, function(h) return h.id == id and h.row == 1354 and not h.refused end); if c[id] then check.eq(n, 0, "fighter " .. id) else check.eq(n >= 12 and n <= 14, true, n .. " blows on " .. id) end end
			ok(t)
		end
	end)

	-- seen in a game with four who stood close: 22 blows on the one without a Block, 13 of his own and those of the flurry that follows a friend's Block
	run("close together: 13 blows on each who did not press, however many friends did; two of them: who did parries them, with his sparks", function() -- (with two or more unblocked in one frame no such flurry comes, and he has none: open, only for the eye)
		local near = { { 200, 0 }, { 215, 25 }, { 190, -25 }, { 225, -10 } }
		for _, c in ipairs({ { true }, { true, true }, { false, true }, { true, true, true }, {}, { true, true, true, true } }) do
			for n = 2, 4 do
				local at = {}; for i = 1, n do at[i] = { near[i][1], near[i][2] } end
				local t = flash(k, at, c)
				t.how = function(h) if h.row == 1354 and not h.refused then BossRun.let_go(t.run, h.id) end return "hit" end
				blow(t); t.step(130)
				for id = 1, n do
					local hurt = n_of(t.hits, function(h) return h.id == id and h.row == 1354 and not h.refused end)
					local safe = n_of(t.hits, function(h) return h.id == id and h.row == 1354 and h.refused end)
					local who = n .. " fighters, " .. table.concat({ tostring(c[1]), tostring(c[2]), tostring(c[3]) }, " ") .. ", fighter " .. id
					if c[id] then check.eq(hurt, 0, who); check.eq(k[1] ~= "REAL" or n > 2 or c[1] ~= true or safe >= 8, true, who .. ": " .. safe .. " parried") else check.eq(hurt, 13, who) end
				end
				ok(t)
			end
		end
	end)

	-- the user on Sephiroth's film: a Block without its sparks does not read as one. Alone he parries at the blow and 12 times more, every 4 frames (DATA his script)
	run("whoever blocked has the sparks of 12 parries after the blow, also when the others did not block, or no blow comes near him", function()
		local near, far = { { 200, 0 }, { 215, 25 }, { 190, -25 }, { 225, -10 } }, ring(4)
		for _, c in ipairs({ { true }, { true, true }, { false, true }, { true, true, true }, { false, true, false, true }, {} }) do
			for n = 1, 4 do for _, spots in ipairs({ near, far }) do
				local at = {}; for i = 1, n do at[i] = { spots[i][1], spots[i][2] } end
				local t = flash(k, at, c)
				local seen, blowAt, extra = {}, {}, 0
				for _ = 1, 160 do
					local from, now = #t.hits, {}
					t.step(1)
					for i = from + 1, #t.hits do local h = t.hits[i]
						if h.refused and h.row == 1354 then now[h.id] = (now[h.id] or 0) + 1 elseif h.row == 1353 then blowAt[h.id] = t.f end end
					for _, s in ipairs(BossRun.sparks(t.run)) do check.eq(#s.at, 3); extra = extra + 1; now[s.id] = (now[s.id] or 0) + 1 end
					for id, m in pairs(now) do check.eq(m, 1, "one at a time"); seen[id] = seen[id] or {}; table.insert(seen[id], t.f) end
				end
				if n == 1 and k[1] == "REAL" then -- (the made-up one has no blows after a Block)
				 check.eq(extra, 0, "alone every one is his script's own") end
				for id = 1, n do
					local who = ("%s, %d fighters, pressed %s %s %s %s: fighter %d"):format(spots == near and "near" or "far", n, tostring(c[1]), tostring(c[2]), tostring(c[3]), tostring(c[4]), id)
					local l = seen[id] or {}
					if not c[id] then check.eq(#l, 0, who)
					else
						check.eq(#l >= 11 and #l <= 13, true, who .. ": " .. #l)
						for i = 2, #l do local d = l[i] - l[i - 1]; check.eq(d <= 8, true, who .. ": " .. d .. " frames between two") end
						check.eq(l[1] - blowAt[id] <= 6, true, who); check.eq(l[#l] - blowAt[id] <= 54, true, who)
					end
				end
				ok(t)
			end end
		end
	end)

	if k[1] == "REAL" then run("a Block of an earlier Flash does not count in the next one: a friend's blows do not meet who was out of its reach", function()
		local t = flash(k, { { 200, 0 }, { 215, 25 } }, { true, true })
		blow(t); BossRun.let_go(t.run, 2) -- (a blow of something else took them out of it: the Block stays their last motion)
		t.step(150)
		check.eq(cap(t, 2), 0)
		local p2 = t.at[2]
		t.at[2] = { t.boss.pos.x, t.boss.pos.z + 4000 }
		t.at[1] = { t.boss.pos.x + 200, t.boss.pos.z }
		check.eq(BossObj.act_engine(t.boss, k[1] == "made" and "fl" or k[3]), true); t.hits = {}
		local pressed, back = false, false
		for _ = 1, 260 do
			t.step(1); BossRun.sparks(t.run)
			if not pressed and BossCmd.view(t.fight, 1) == 664 then pressed = BossRun.press(t.run, 1, 664, 0) end
			if not back and n_of(t.hits, function(h) return h.row == 1353 and h.id == 1 and t.f >= h.f + 12 end) > 0 then back = true; -- (that blow's own window is over)
				 t.at[2] = { t.at[1][1] + 15, t.at[1][2] + 20 } end
		end
		check.eq(pressed and back, true, "the second Flash was blocked")
		check.eq(n_of(t.hits, function(h) return h.row == 1354 and h.id == 1 end) > 0, true, "the blows after it")
		check.eq(n_of(t.hits, function(h) return h.row == 1354 and h.id == 2 end), 0, "none on the friend"); ok(t)
	end) end

	run("one held leaves: his blows go with him, the others' go on; the target leaves in his Block: Sephiroth goes on", function()
		local t = flash(k, ring(4), {}); t.how = function(h) if h.row == 1354 then BossRun.let_go(t.run, h.id) end return "hit" end
		blow(t); BossRun.out(t.run, 2, "left"); t.at[2] = nil
		t.step(120); check.eq(n_of(t.hits, function(h) return h.id == 2 and h.row == 1354 end), 0)
		for _, id in ipairs({ 1, 3, 4 }) do check.eq(n_of(t.hits, function(h) return h.id == id and h.row == 1354 end), 13) end ok(t)
		t = flash(k, ring(2), { true, true }); blow(t); BossRun.out(t.run, 1, "dead"); t.at[1] = nil; t.step(200); ok(t); check.eq(BossRun.state(t.run), "on")
		check.eq(t.fight.pick ~= 1, true)
	end)

	run("whom nothing can hurt now and who did not press: neither held nor hurt, and a friend's Block bounces him", function()
		local t = flash(k, ring(2), { false, true }, { star = function(id) return id == 1 end })
		t.how = function(h) return h.id == 1 and "invuln" or "hit" end
		blow(t); check.eq(cap(t, 1), 0); check.eq(cap(t, 2), 253); check.eq(act(t), k[4]); ok(t)
	end)

	run("a press made in time counts over a line of 150 ms, though he has struck by then: the blow waits for as long as that press can take (o.grace); without a delay it does not", function()
		local g = function(id) return id == 1 and 11 or 0 end
		for _, c in ipairs({ { 5, true }, { 9, true }, { 30, false } }) do -- the press comes so many frames after the last offer
			local t = flash(k, ring(2), { [2] = c[3] }, { late = true, grace = g })
			while BossCmd.view(t.fight, 1) == 664 do t.step(1) end
			t.step(c[1] - 1)
			check.eq((BossRun.press(t.run, 1, 664, 0, BossCmd.late_frames(0.15))), c[2], c[1] .. " frames")
			t.step(3); check.eq(cap(t, 1), c[2] and 253 or 254); check.eq(act(t), c[2] and k[4] or k[3], "the target's word counts, though the friend is nearer in time"); check.eq(cap(t, 2), 254)
			check.eq(n_of(t.hits, function(h) return h.row == 1353 and h.id == 1 end), 1); ok(t)
		end
		local t = flash(k, ring(1), {}, { late = true, grace = g }); local a, b
		while not b do t.step(1); if not a and t.boss.motion.t >= 49 then a = t.f end if n_of(t.hits, function(h) return h.row == 1353 end) > 0 then b = t.f end end
		check.near(b - a, 11, 2); t.step(1); check.eq(cap(t, 1), 254)
		t = flash(k, ring(1), {}, { late = true, grace = g, air = function() return true end }); while t.boss.motion.t < 52 do t.step(1) end; check.eq(cap(t, 1), 254, "in the air he could not block")
		t = flash(k, ring(2), {}, { late = true, grace = g }); while t.boss.motion.t < 52 do t.step(1) end; BossRun.out(t.run, 1, "left"); t.at[1] = nil; t.step(20); check.eq(cap(t, 2), 254); ok(t)
	end)
	run("a press after the blow has landed is refused", function()
		local t = flash(k, ring(1), {}, { late = true }); blow(t)
		check.eq(BossRun.press(t.run, 1, 664, 0, BossCmd.late_frames(0.15)), false); check.eq(cap(t, 1), 254); ok(t)
	end)
end

check.run("the launcher: its first blow decides whom he goes on with; a second one does not begin the act again", function()
	local t = F.start(made(), { at = ring(3), rng = 5 })
	t.step(5)
	BossObj.motion_start(t.boss, 202, 0, 0)
	t.at[1], t.at[2] = { 5000, 0 }, { 5000, 100 } -- (only 3 is in reach at first)
	local g = 0; while t.boss.act ~= "ar" do t.step(1); g = g + 1; assert(g < 40) end
	local th = t.boss.act_th
	t.at[1] = { 100, 0 }; t.step(3)
	check.eq(n_of(t.hits, function(h) return h.row == 1145 end), 2); check.eq(t.boss.act_th, th); check.eq(t.word(88), t.h(3), "the act's player is the one it hit")
	check.eq(BossFight.pick_target(t.fight), 3)
	BossRun.out(t.run, 3, "dead"); t.step(2); check.eq(t.word(88), t.h(1), "he is gone: the nearest")
end)

check.run("own words: a thread that is a fighter's reads and writes his copy; before he has written one, the common word; without a fighter the common one", function()
	local A = require("lib.bdxasm")
	local prog = BdxVM.load(A.asm({ "a", { "push.d.wp", 72 }, { "push", 1 }, { "add" }, { "pop.wp", 72 }, { "push.d.wp", 76 }, { "push", 1 }, { "add" }, { "pop.wp", 76 }, { "ret" } }, { triggers = { [5] = "a" }, work = 128 }))
	for _, own in ipairs({ true, false }) do
		local vm = BdxVM.new(prog, {}, nil, nil, own and { 72 } or nil)
		BdxVM.poke(vm, W + 72, 10)
		BdxVM.trigger(vm, 5, {}, 100, { fighter = "a" }); BdxVM.trigger(vm, 5, {}, 100, { fighter = "a" }); BdxVM.trigger(vm, 5, {}, 100, { fighter = "b" }); BdxVM.trigger(vm, 5, {}, 100)
		check.eq(BdxVM.peek(vm, W + 72), own and 11 or 14); check.eq(BdxVM.peek(vm, W + 76), 4, "another word is everybody's")
		check.eq(BdxVM.peek_own(vm, "a", W + 72), own and 12 or 14); check.eq(BdxVM.peek_own(vm, "b", W + 72), own and 11 or 14); check.eq(BdxVM.peek_own(vm, "c", W + 72), own and 11 or 14)
	end
end)

check.run("the tables are Sephiroth's alone", function()
	for _, name in ipairs({ "OWN_WORDS", "RC_ALL", "BLOCKED", "HELD_MET" }) do check.eq(BossGen[name].sephiroth ~= nil, true, name); check.eq(BossGen[name].roxas, nil); check.eq(BossGen[name].axel, nil) end
end)

if F.real() then
	check.run("REAL: the launcher, then three rounds of four blows on the one in the air (100 % to 70 % HP), a friend beside him or not", function()
		for _, n in ipairs({ 1, 2 }) do
			local up = false
			local at = { { 0, 500 }, n == 2 and { 0, 2500 } or nil }
			local t = F.start(F.real(), { at = at, hp = function() return 60 end, air = function(id) return id == 1 and up end, rng = 3 })
			t.step(100); BossObj.act_engine(t.boss, "atk_upper"); t.hits = {}
			local rows = {}
			for _ = 1, 900 do
				for _, h in ipairs(t.step(1)) do up = true; check.eq(h.id, 1); rows[#rows + 1] = h.row end
				if up then t.at[1][3] = math.max((t.at[1][3] or 0) - 6, -180) end -- (thrown up, and kept there)
				if t.boss.act ~= "atk_upper" and t.boss.act ~= "atk_air_slash" then break end
			end
			check.eq(table.concat(rows, " "), "1145" .. (" 1157 1157 1157 1720"):rep(3))
		end
	end)
end
