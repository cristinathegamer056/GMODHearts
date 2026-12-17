-- sh_move.lua's Magic input (magic task 7, review I5): the real file as server and as client under tests/lib/move_harness.lua, one
-- command stream. Data: tests/fixtures (combat_ref + magic_ref).
local check = require("lib.check")
local H = require("lib.move_harness")
local IN = H.IN
local ref, magic, root = require("fixtures.combat_ref"), require("fixtures.magic_ref"), require("fixtures.root_ref")

local motion = {}
for k, v in pairs(ref.motion) do motion[k] = v end
for k, v in pairs(magic.combat) do motion[k] = v end
local GEN = { ["kh2sora/gen/combat.lua"] = { ptya = ref.ptya, motion = motion, atkp = ref.atkp or {} }, ["kh2sora/gen/magic.lua"] = magic,
	["kh2sora/gen/rootmotion.lua"] = root }

local function realm(server, cv, tick)
	local c = { kh2sora_feature_magic = 1, kh2sora_magic_level = 2, kh2sora_feature_combat = 1, kh2sora_feature_lockon = 1,
		kh2sora_feature_roll = 1, kh2sora_feature_airfinish = 1, kh2sora_magic_shortcuts = "fire,blizzard,thunder,cure" }
	for k, v in pairs(cv or {}) do c[k] = v end
	local r = H.realm({ server = server, cvars = c, gen = GEN, tick = tick })
	r.ply.info.kh2sora_magic_shortcuts = c.kh2sora_magic_shortcuts
	return r
end
local function press(r, slot) r.ply:SetKS_cast_latch(slot) end
-- runs n commands; -> the steps of all of them
local function run(r, n, c)
	local out = {}
	for _ = 1, n do
		for _, s in ipairs(r:cmd(c)) do out[#out + 1] = s end
	end
	return out
end
local function find(steps, ev)
	local n, at = 0, nil
	for i, s in ipairs(steps) do
		if s.ev[ev] ~= nil then n, at = n + 1, at or s end
	end
	return n, at
end

for _, side in ipairs({ "server", "client" }) do
	local server = side == "server"
	check.run("cast " .. side, function()
		local r = realm(server)
		run(r, 10)
		press(r, 2)
		local st = run(r, 100)
		check.eq(find(st, "cast_refused"), 0)
		local n, s = find(st, "cast_start")
		check.eq(n, 1); check.eq(s.ev.cast_start.motion, "m059")
		n, s = find(st, "cast_shot")
		check.eq(n, 1); check.eq(s.ev.cast_shot.lv, 2)
		check.eq(find(st, "cast_end"), 1); check.eq(r.ply:GetKS_cast_latch(), 0)
	end)

	check.run("press on a tick without a step " .. side, function()
		local r = realm(server)
		while #r:cmd() > 0 do end -- this command ran no Loco step: the next ones do
		while #r:cmd() > 0 do end
		press(r, 1)
		-- a tick of 0.9 GFR: some commands run no step; the press waits for the one that does
		local st = r:cmd()
		local tries = 0
		while #st == 0 and tries < 5 do
			check.eq(r.ply:GetKS_cast_latch(), 1, "kept")
			st, tries = r:cmd(), tries + 1
		end
		check.eq(find(st, "cast_start"), 1); check.eq(r.ply:GetKS_cast_latch(), 0)
	end)

	check.run("several steps in one tick: one press, one cast " .. side, function()
		local r = realm(server, nil, 0.1) -- 6 GFR a tick = 3 steps
		run(r, 3)
		press(r, 1)
		local st = r:cmd()
		check.eq(#st >= 2, true, "steps " .. #st)
		check.eq(st[1].ev.cast_start ~= nil, true); check.eq(st[2].input.cast_slot, nil, "read by the first step only")
		check.eq(find(st, "cast_start"), 1); check.eq(find(st, "cast_refused"), 0)
		check.eq(find(run(r, 20), "cast_shot"), 1)
	end)

	check.run("Mode 0 drops the latch " .. side, function()
		local r = realm(server)
		run(r, 5)
		r.ply.movetype = 8 -- noclip: the engine moves him
		press(r, 1)
		r:cmd()
		check.eq(r.ply:GetMode(), 0)
		r.ply.movetype = nil
		local st = run(r, 30)
		check.eq(find(st, "cast_start"), 0); check.eq(r.ply:GetKS_cast_latch(), 0)
	end)

	check.run("weapon switch " .. side, function()
		local r = realm(server)
		run(r, 5)
		r.ply.keyblade = false
		press(r, 1)
		local st = run(r, 5)
		check.eq(find(st, "cast_start"), 0, "no Keyblade, no spell"); check.eq(r.ply:GetKS_cast_latch(), 0)
		r.ply.keyblade = true
		press(r, 1)
		st = run(r, 5)
		check.eq(find(st, "cast_start"), 1)
		r.ply.keyblade = false -- mid-cast: the motion plays on and the spell goes out, as a swing does (ours; KH2 has no such switch)
		st = run(r, 100)
		check.eq(find(st, "cast_shot"), 1); check.eq(select(2, find(st, "cast_end")).ev.cast_end, "end")
	end)

	check.run("feature off " .. side, function()
		local r = realm(server)
		run(r, 5)
		press(r, 1)
		r.cv.kh2sora_feature_magic = 0
		local st = run(r, 5)
		check.eq(find(st, "cast_start") + find(st, "cast_refused"), 0); check.eq(r.ply:GetKS_cast_latch(), 0)
		r.cv.kh2sora_feature_magic = 1
		check.eq(find(run(r, 5), "cast_start"), 0, "not kept for later")
		press(r, 1)
		run(r, 10)
		r.cv.kh2sora_feature_magic = 0
		st = run(r, 5)
		check.eq(select(2, find(st, "cast_end")).ev.cast_end, "off")
	end)
end

-- task 9: the press as the command carries it
for _, side in ipairs({ "server", "client" }) do
	check.run("the command's impulse " .. side, function()
		for id, want in pairs({ [1] = "m056", [2] = "m059", [5] = "m056", [8] = "m065" }) do
			local r = realm(side == "server", { kh2sora_magic_shortcuts = "fire,blizzard,none,none" })
			run(r, 5)
			local st = r:cmd({ imp = 240 + id })
			for _, s in ipairs(run(r, 5)) do st[#st + 1] = s end
			local n, s = find(st, "cast_start")
			check.eq(n, 1, "id " .. id); check.eq(s.ev.cast_start.motion, want)
		end
		local r = realm(side == "server", { kh2sora_magic_shortcuts = "fire,blizzard,none,none" })
		run(r, 5)
		local st = r:cmd({ imp = 243 })
		for _, s in ipairs(run(r, 5)) do st[#st + 1] = s end
		check.eq(select(2, find(st, "cast_refused")).ev.cast_refused, "noslot", "an empty slot")
		for _, imp in ipairs({ 0, 100, 101, 240, 249, 255, 203 }) do
			r:cmd({ imp = imp })
			check.eq(r.ply:GetKS_cast_latch() % 16, 0); check.eq(find(run(r, 3), "cast_start"), 0, "impulse " .. imp)
		end
	end)

	check.run("the impulse in 12 commands: one cast, also when the first ones are lost " .. side, function()
		for lost = 0, 11 do
			local r = realm(side == "server")
			run(r, 5)
			local n, refused = 0, 0
			for i = 1, 60 do
				if i > lost then
					local st = r:cmd({ imp = i <= 12 and 241 or 0 })
					n, refused = n + find(st, "cast_start"), refused + find(st, "cast_refused")
				end
			end
			check.eq(n, 1, "lost " .. lost); check.eq(refused, 0); check.eq(r.ply:GetKS_cast_latch(), 0)
		end
		-- refused once, not tried again by the repeats
		local r = realm(side == "server", { kh2sora_magic_shortcuts = "none,blizzard,none,none" })
		run(r, 5)
		check.eq(find(run(r, 12, { imp = 241 }), "cast_refused"), 1)
	end)

	-- core/presshold.lua: 231..250 with phase 0, 20 less with phase 1; the next press has the other one
	check.run("the same spell twice without a command between: two presses " .. side, function()
		local r = realm(side == "server", { kh2sora_magic_shortcuts = "none,blizzard,none,none" })
		run(r, 5)
		check.eq(find(run(r, 5, { imp = 221 }), "cast_refused"), 1, "phase 1"); check.eq(find(run(r, 5, { imp = 241 }), "cast_refused"), 1, "the next one")
		check.eq(find(run(r, 2, { imp = 100 }), "cast_refused"), 0); check.eq(find(run(r, 5, { imp = 241 }), "cast_refused"), 0, "the flashlight in between ends nothing")
		r = realm(side == "server"); run(r, 5)
		local st = run(r, 5, { imp = 222 })
		check.eq(select(2, find(st, "cast_start")).ev.cast_start.motion, "m059")
	end)
	check.run("the memory of the press: gone in noclip, kept by a fresh state, never there with both features off " .. side, function()
		local r = realm(side == "server"); run(r, 5)
		run(r, 2, { imp = 241 }); check.eq(r.ply:GetKS_cast_latch(), 16 * 2 * 241)
		r.ply:SetMode(0); r:cmd({ imp = 241 }); check.eq(r.ply:GetKS_cast_latch(), 16 * 2 * 241, "fresh")
		r.ply.movetype = 8; r:cmd({ imp = 241 }); check.eq(r.ply:GetKS_cast_latch(), 0, "noclip"); r.ply.movetype = nil
		r = realm(side == "server", { kh2sora_feature_magic = 0, kh2sora_feature_items = 0 }); run(r, 5); run(r, 3, { imp = 241 })
		check.eq(r.ply:GetKS_cast_latch(), 0, "off")
	end)

	check.run("the impulse on a tick without a step waits " .. side, function()
		local r = realm(side == "server")
		run(r, 5)
		for _ = 1, 30 do
			local st = r:cmd({ imp = 241 })
			if #st == 0 then
				check.eq(r.ply:GetKS_cast_latch() % 16, 1)
				check.eq(find(run(r, 3), "cast_start"), 1)
				return
			end
			run(r, 80)
			r:cmd()
		end
		check.eq(false, true, "no tick without a step found")
	end)

	check.run("the impulse with nothing to cast it " .. side, function()
		local r = realm(side == "server")
		run(r, 5)
		r.ply.keyblade = false
		r:cmd({ imp = 241 }); check.eq(r.ply:GetKS_cast_latch() % 16, 0, "no Keyblade")
		r.ply.keyblade = true
		check.eq(find(run(r, 5), "cast_start"), 0)
		r.ply.movetype = 8
		r:cmd({ imp = 241 }); check.eq(r.ply:GetMode(), 0)
		r.ply.movetype = nil
		local st = r:cmd({ imp = 241 }) -- the command of the fresh state: dropped
		for _, s in ipairs(run(r, 5)) do st[#st + 1] = s end
		check.eq(find(st, "cast_start"), 0, "Mode 0")
		r.cv.kh2sora_feature_magic = 0
		st = r:cmd({ imp = 241 }); check.eq(r.ply:GetKS_cast_latch(), 0); check.eq(find(st, "cast_start"), 0, "feature 0")
	end)
end

-- review M2: only a range 28 window refills the auto target's hold (Target.auto), not Thunder's range 22
check.run("auto target hold", function()
	for slot, want in pairs({ [2] = true, [3] = false }) do
		local r = realm(true)
		local e = H.ent({ pos = H.Vector(100, 0, 0) })
		r.byId = { [50] = e }
		r.cands = { { id = 50, x = 0, y = 70, z = 250, r = 30, h = 90, alive = true, kind = "npc", ent = e, aim = { dx = 0, dz = 250, dist = 250, dy = 0, radius = 30 } } }
		run(r, 5)
		press(r, slot)
		run(r, 8)
		check.eq(r.ply:GetAutoTarget(), e)
		check.eq(r.ply:GetAutoHold() > 0, want, "slot " .. slot)
	end
end)

-- one stream of commands: walk, cast, jump + cast in the air, swings
local function stream(i)
	local c = { keys = 0, fwd = 0 }
	if i < 20 then c.fwd = 10000 end
	if i % 100 == 5 then c.keys = IN.ATTACK end
	if i >= 180 and i < 200 then c.keys = IN.JUMP end
	if i == 70 then c.slot = 1 elseif i == 190 then c.slot = 2 elseif i == 320 then c.slot = 4 end -- (320: after the landing; at 290 he still falls)
	return c
end
local function key(r)
	local s = r:save()
	local t = { string.format("%.6f %.6f %.6f", s.pos.x, s.pos.y, s.pos.z) }
	local names = {}
	for k in pairs(s.nv) do names[#names + 1] = k end
	table.sort(names)
	for _, k in ipairs(names) do
		local v = s.nv[k]
		if type(v) == "table" then v = v.x and string.format("%.6f %.6f %.6f", v.x, v.y, v.z) or "ent" end
		t[#t + 1] = k .. "=" .. tostring(v)
	end
	return table.concat(t, "\n")
end

check.run("server and client: the same state after every command", function()
	local a, b = realm(true), realm(false)
	local casts = 0
	for i = 1, 360 do
		local c = stream(i)
		if c.slot then c.imp = 240 + c.slot end
		casts = casts + find(a:cmd(c), "cast_shot")
		b:cmd(c)
		check.eq(key(b), key(a), "command " .. i)
	end
	check.eq(casts, 3)
end)

check.run("a replay from a restored state gives the same, and casts no second time", function()
	local a = realm(false)
	local at, shots = nil, {}
	local states = {}
	for i = 1, 130 do
		local c = stream(i)
		if i == 70 then at = a:save() end
		if c.slot then c.imp = 240 + c.slot end -- (the press is in the command: a replay sends it again)
		shots[i] = find(a:cmd(c), "cast_shot")
		states[i] = key(a)
	end
	local sum = 0
	for i = 70, 130 do sum = sum + shots[i] end
	check.eq(sum, 1)
	for _ = 1, 3 do
		a:restore(at)
		a.first = false
		for i = 70, 130 do
			local c = stream(i)
			if c.slot then c.imp = 240 + c.slot end
			local n = find(a:cmd(c), "cast_shot")
			check.eq(n, shots[i], "shot, command " .. i); check.eq(key(a), states[i], "state, command " .. i)
		end
	end
end)

check.run("a late MP Charge value: the server's word wins", function()
	local a, b = realm(true), realm(false)
	for _ = 1, 5 do a:cmd() b:cmd() end
	a.ply.nw2.kh2sora_mpcharge = 0.5 -- the client does not know yet
	press(a, 1) press(b, 1)
	local sa, sb = run(a, 4), run(b, 4)
	check.eq(select(2, find(sa, "cast_refused")).ev.cast_refused, "charge")
	check.eq(find(sb, "cast_start"), 1, "predicted wrongly")
	b:wire(a)
	check.eq(b.ply:GetMode(), a.ply:GetMode()); check.eq(key(b), key(a))
	sa, sb = run(a, 30), run(b, 30)
	check.eq(find(sa, "cast_shot"), 0); check.eq(find(sb, "cast_shot"), 0); check.eq(key(b), key(a))
end)

check.run("feature 0 = main: no magic input, the latch is never read", function()
	local a = realm(true, { kh2sora_feature_magic = 0 })
	local b = realm(true, { kh2sora_feature_magic = 0 })
	local H2 = H.realm({ server = true, cvars = { kh2sora_feature_combat = 1, kh2sora_feature_lockon = 1, kh2sora_feature_roll = 1,
		kh2sora_feature_airfinish = 1 }, gen = { ["kh2sora/gen/combat.lua"] = GEN["kh2sora/gen/combat.lua"],
		["kh2sora/gen/rootmotion.lua"] = root } }) -- no gen/magic.lua, no magic ConVar
	for i = 1, 300 do
		local c = stream(i)
		if c.slot then press(b, c.slot) c.imp = 240 + c.slot end
		local sa = a:cmd(c)
		b:cmd(c) H2:cmd(c)
		for _, s in ipairs(sa) do check.eq(s.input.magic, nil); check.eq(s.input.cast_slot, nil) end
		check.eq(key(b), key(a), "a set latch changes nothing, command " .. i); check.eq(key(H2), key(a), "command " .. i)
	end
end)

-- magic 2: Reflect casts on the step of the press (cast frame 0), Magnet at 34; only with kh2sora_feature_magic2, the same on both sides
local magic2 = require("fixtures.magic2_ref")
local motion2 = {}
for k, v in pairs(ref.motion) do motion2[k] = v end
for k, v in pairs(magic2.combat) do motion2[k] = v end
for _, side in ipairs({ "server", "client" }) do
	local function world2(cv)
		local c = { kh2sora_feature_magic = 1, kh2sora_feature_magic2 = 1, kh2sora_magic_level = 2, kh2sora_feature_combat = 1,
			kh2sora_magic_shortcuts = "reflect,magnet,fire,none" }
		for k, v in pairs(cv or {}) do c[k] = v end
		local r = H.realm({ server = side == "server", cvars = c, gen = { ["kh2sora/gen/combat.lua"] = { ptya = ref.ptya, motion = motion2, atkp = {} },
			["kh2sora/gen/magic.lua"] = magic2, ["kh2sora/gen/rootmotion.lua"] = root } })
		r.ply.info.kh2sora_magic_shortcuts = c.kh2sora_magic_shortcuts
		return r
	end
	check.run("magic2 cast " .. side, function()
		local r = world2()
		run(r, 10)
		press(r, 1)
		local st = run(r, 110)
		local n, s = find(st, "cast_shot")
		check.eq(n, 1); check.eq(s.ev.cast_start ~= nil, true, "the same step"); check.eq(s.ev.cast_shot.first, true)
		check.eq(s.ev.cast_shot.spell, "reflect"); check.eq(s.atk, "m071")
		check.eq(find(st, "cast_end"), 1)
		press(r, 2)
		st = run(r, 110)
		n, s = find(st, "cast_shot")
		check.eq(n, 1); check.eq(s.atk, "m068"); check.eq(s.gfr >= 34 and s.gfr <= 36, true); check.eq(s.ev.cast_shot.first, nil)
		press(r, 9) -- the menu's own id for Magnet
		check.eq(find(run(r, 5), "cast_start"), 1)
	end)
	check.run("magic2 off " .. side, function()
		local r = world2({ kh2sora_feature_magic2 = 0 })
		run(r, 10)
		press(r, 1)
		local n, s = find(run(r, 10), "cast_refused")
		check.eq(n, 1); check.eq(s.ev.cast_refused, "noslot")
	end)
	check.run("berserk: no finisher while MP Charge runs " .. side, function()
		local r = world2()
		local set = {}
		r.env.KH2Sora.AbilSet = function() return set end
		local st = run(r, 4)
		check.eq(st[1].input.nofinish, nil)
		r.ply.nw2.kh2sora_mpcharge = 0.5
		check.eq(run(r, 4)[1].input.nofinish, nil, "not equipped")
		set.berserkcharge = 1
		check.eq(run(r, 4)[1].input.nofinish, true)
		r.cv.kh2sora_feature_magic = 0
		st = run(r, 4)
		check.eq(st[1].input.nofinish, true, "Limit's MP Charge too"); check.eq(st[1].input.magic, nil)
	end)
end

check.run("magic2: server and client the same after every command, with lag a replay too", function()
	local function w(server)
		local c = { kh2sora_feature_magic = 1, kh2sora_feature_magic2 = 1, kh2sora_magic_level = 3, kh2sora_feature_combat = 1, kh2sora_feature_airfinish = 1,
			kh2sora_magic_shortcuts = "reflect,magnet,fire,none" }
		local r = H.realm({ server = server, cvars = c, gen = { ["kh2sora/gen/combat.lua"] = { ptya = ref.ptya, motion = motion2, atkp = {} },
			["kh2sora/gen/magic.lua"] = magic2, ["kh2sora/gen/rootmotion.lua"] = root } })
		r.ply.info.kh2sora_magic_shortcuts = c.kh2sora_magic_shortcuts
		r.env.KH2Sora.AbilSet = function() return { berserkcharge = 1 } end
		return r
	end
	local a, b = w(true), w(false)
	local shots, old = 0, nil
	local PRESS = { [72] = 1, [174] = 2, [292] = 1, [420] = 10 }
	local function cmdOf(i)
		return { n = i, imp = PRESS[i] and 240 + PRESS[i] or 0, keys = i >= 280 and i < 300 and IN.JUMP or i % 90 == 5 and i ~= 185 and IN.ATTACK or 0, fwd = i % 200 < 15 and 10000 or 0 }
	end
	for i = 1, 520 do
		if i == 300 then a.ply.nw2.kh2sora_mpcharge, b.ply.nw2.kh2sora_mpcharge = 0.5, 0.5 end
		if i == 400 then a.ply.nw2.kh2sora_mpcharge, b.ply.nw2.kh2sora_mpcharge = nil, nil end
		if i % 12 == 0 then old = { at = i, st = b:save() } end
		shots = shots + find(a:cmd(cmdOf(i)), "cast_shot")
		b:cmd(cmdOf(i))
		check.eq(key(b), key(a), "command " .. i)
		if old and i == old.at + 10 and not (i > 300 and old.at <= 300) and not (i > 400 and old.at <= 400) then -- the snapshot of 11 commands ago: all of them again
			b:restore(old.st)
			b.first = false
			for j = old.at, i do b:cmd(cmdOf(j)) end
			b.first = true
			check.eq(key(b), key(a), "replay to " .. i)
		end
	end
	check.eq(shots, 4)
end)
