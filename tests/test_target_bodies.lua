-- sh_target.lua: who can be a target is looked up once a tick (KH2Sora.Bodies) and the engine's sphere is asked only when somebody may be in it (mover
-- speed): the rows must be the ones a look at every entity gives.
local check = require("lib.check")
local X = require("lib.move_world")
local V = X.V

-- as it was: every entity of the sphere, one by one
local function plain(W, p, pos, keep)
	local rad = require("kh2sora.core.units").khcm_to_u(math.max(W.K.LockRange()) + 300)
	local list, seen = {}, {}
	local function add(e) local r = W.K.TargetRow(p, e) if r and not seen[r.id] then seen[r.id] = true list[#list + 1] = r end end
	for _, e in ipairs(W:sphere(pos, rad)) do add(e) end
	if W.env.IsValid(keep) then add(keep) end
	table.sort(list, function(a, b) return a.id < b.id end)
	return list
end
local function same(a, b, l)
	check.eq(#a, #b, l)
	for i = 1, #a do for k, v in pairs(a[i]) do check.eq(b[i][k], v, l .. " " .. k) end end
end
local function world(server)
	local W = X.new({ server = server, cv = { kh2sora_pvp = 0, kh2sora_stance_range = 12, kh2sora_feature_combat = 1, kh2sora_feature_duel = 1 } })
	local p = {}
	for i = 1, 3 do p[i] = W:player({ pos = { i * 40, 0, 0 } }) end
	return W, p
end

check.run("the same rows wherever they stand, on both sides", function()
	for _, server in ipairs({ true, false }) do
		local W, p = world(server)
		local e = { W:npc({ pos = { 0, 0, 0 } }), W:npc({ pos = { 0, 0, 0 }, kind = "nextbot" }), W:npc({ pos = { 0, 0, 0 }, mins = { -300, -20, 0 }, maxs = { 300, 20, 90 } }) }
		local b = W:boss({ pos = { 0, 0, 0 } })
		for i = 1, 30 do W:prop({ pos = { i * 20, 50, 0 } }) end
		for step = 0, 60 do
			local a = step * 0.7
			for i, x in ipairs(e) do x.pos = V(math.cos(a + i) * step * 20, math.sin(a + i) * step * 20, step % 7 * 100) end
			b.pos = V(step * 18, 0, 0)
			b.mins, b.maxs = V(-16, -16, step % 9 * 60), V(16 + step % 4 * 90, 16, step % 9 * 60 + 72) -- (his box goes where his motion has him)
			p[1].nw2.kh2sora_boss = step % 3 == 0 and b or nil
			e[1].disp, e[2].valid = step % 5, step % 11 ~= 3
			W.cv.kh2sora_pvp = step % 4 == 0 and 1 or 0
			W:tick()
			for i = 1, 3 do local pos = p[i].pos same(plain(W, p[i], pos, e[3]), (W.K.TargetCands(p[i], pos, e[3])), "step " .. step) same(plain(W, p[i], pos), (W.K.TargetCands(p[i], pos)), "alone " .. step) end
		end
	end
end)

check.run("somebody who comes in the middle of a tick, or whose class is known late, is seen", function()
	local W, p = world(false)
	W:tick()
	check.eq(#(W.K.TargetCands(p[1], p[1].pos)), 0)
	local n = W:npc({ pos = { 60, 0, 0 } }); check.eq(#(W.K.TargetCands(p[1], p[1].pos)), 1, "the same tick"); n.valid = false
	local b = W:boss({ pos = { 60, 0, 0 } }); b.classname = "class C_BaseEntity"; b.kh2sora_boss = nil
	p[1].nw2.kh2sora_boss = b
	for _ = 1, 20 do W:tick(); check.eq(#(W.K.TargetCands(p[1], p[1].pos)), 0) end
	b.classname, b.kh2sora_boss = "kh2sora_boss", true
	W:tick(); check.eq(#(W.K.TargetCands(p[1], p[1].pos)), 1, "the boss, once the client knows him")
end)

check.run("Twilight Town, several areas: who stands in another one is no target, near or kept from before; the same on both sides", function()
	for _, server in ipairs({ true, false }) do
		local W, p = world(server)
		local near, far = W:npc({ pos = { 60, 0, 0 } }), W:npc({ pos = { 90, 0, 0 } })
		W.K.TownWorld, W.K.TownApart = {}, function(ply, e) check.eq(ply, p[1]) return e == far end
		W:tick()
		local c, by = W.K.TargetCands(p[1], p[1].pos, far)
		check.eq(#c, 1) check.eq(c[1].ent, near) check.eq(by[far:EntIndex()], nil, "the one he had locked went through a door")
		check.eq(W.K.TargetRow(p[1], near).ent, near) check.eq(W.K.TargetRow(p[1], far), nil, "nor do his battle stance and a Limit's shots mean him")
		W.K.TownWorld = nil check.eq(#(W.K.TargetCands(p[1], p[1].pos, far)), 2, "one area: nobody asks") check.eq(W.K.TargetRow(p[1], far).ent, far)
	end
end)
check.run("Twilight Town's ground lifts him (sv_town.lua MoveBy) between two steps, where the mover reads and writes only a part of his state: he goes on from there", function()
	for _, dt in ipairs({ 1 / 33, 0.015, 0.01 }) do -- (at 0.01 every other command has no step of his)
		local W = X.new({ server = true, dt = X.f32(dt), cv = { kh2sora_pvp = 0, kh2sora_stance_range = 12, kh2sora_debug_move = 1 } })
		local p = W:player({ pos = { 0, 0, 0 } })
		local c = { keys = 0, fwd = 10000, side = 0, yaw = 0, imp = 0 }
		for i = 1, 60 do
			W:cmd(p, c) W:tick()
			if i > 20 and i % 7 == 0 then
				local was = p.pos
				W.K.MoveBy(p, V(0, 0, 5))
				check.near(p.pos.z - was.z, 5, 1e-3) check.near(p:GetStepPos().z - p:GetDrawPos().z, 0, 1e-3)
				W.boxes = { { V(-9000, -9000, p.pos.z - 50), V(9000, 9000, p.pos.z) } }
				local x = p.pos.x W:cmd(p, c) W:tick()
				check.near(p.pos.z, was.z + 5, 0.1, "he stays up there, step " .. i .. " dt " .. dt) check.eq(p.pos.x >= x, true, "and runs on")
			end
		end
		for _, l in ipairs(W.logs) do check.eq(l:find("MOVE extern", 1, true), nil, l) end
	end
end)
check.run("nobody near: the engine is not asked; a tick looks through the map once", function()
	local W, p = world(true)
	W:npc({ pos = { 9000, 0, 0 } })
	W:tick(); W.calls = {}
	for i = 1, 3 do W.K.TargetCands(p[i], p[i].pos) end
	check.eq(W.calls.FindInSphere, nil); check.eq((W.calls["ents.GetAll"] or 0) <= 1, true)
	W.calls = {}; for _ = 1, 100 do W:tick(); W.K.TargetCands(p[1], p[1].pos) end
	check.eq(W.calls["ents.GetAll"] <= 100 * 0.015 / 0.25 + 1, true, "nothing came or went: " .. W.calls["ents.GetAll"] .. " times in 100 ticks")
	-- another addon swallows OnEntityCreated: seen by the count, and when that is the same by chance after 0.25 s
	W.hooks.OnEntityCreated = nil
	local n = W:npc({ pos = { 60, 0, 0 } }); W:tick(); check.eq(#(W.K.TargetCands(p[1], p[1].pos)), 1, "one more")
	n.valid = false; local m = W:npc({ pos = { 60, 0, 0 } }); local at
	for i = 1, 20 do W:tick(); if not at and #(W.K.TargetCands(p[1], p[1].pos)) == 1 then at = i end end
	check.eq(at ~= nil and at <= 18, true, "one for another: after " .. tostring(at) .. " ticks"); m.valid = false
end)

check.run("a Heartless: everybody's target, but not of who is held or in a boss's fight; the same on both sides", function()
	for _, server in ipairs({ true, false }) do
		local W, p = world(server)
		local m, b = W:boss({ pos = { 60, 0, 0 } }), W:boss({ pos = { 0, 60, 0 } })
		m.kh2sora_mob, m.classname = true, "kh2sora_mob"
		p[2].nw2.kh2sora_boss = b
		p[3].nw2.kh2sora_cap = 253
		W:tick()
		local function kinds(i) local r = {}; for _, c in ipairs((W.K.TargetCands(p[i], p[i].pos))) do r[#r + 1] = (c.ent == m and "mob " or "boss ") .. c.kind end; return table.concat(r, ",") end
		check.eq(kinds(1), "mob boss"); check.eq(kinds(2), "boss boss"); check.eq(kinds(3), "")
	end
end)
check.run("D-BOSS-548: only an aim at one of the four new bosses is marked for KH2's higher leap; not at an older boss, an NPC or a player", function()
	for _, server in ipairs({ true, false }) do
		for _, name in ipairs({ "saix", "xaldin", "xigbar", "larxene", "roxas", "axel", "sephiroth" }) do
			local W, p = world(server)
			local b = W:boss({ pos = { 60, 0, 0 } })
			b.GetBossName = function() return name end; b.GetBodyBits = function() return 0 end
			p[1].nw2.kh2sora_boss = b
			W:tick()
			local c = W.K.TargetCands(p[1], p[1].pos)[1]
			check.eq(W.K.TargetAim(c, W.K.TargetSora(p[1].pos)).leap, name ~= "roxas" and name ~= "axel" and name ~= "sephiroth", name)
		end
		local W, p = world(server)
		W:npc({ pos = { 60, 0, 0 } }); W:tick()
		check.eq(W.K.TargetAim(W.K.TargetCands(p[1], p[1].pos)[1], W.K.TargetSora(p[1].pos)).leap, false, "an NPC")
	end
end)
check.run("D-BOSS-547: who is held can aim at one of the four new bosses unless that one is attached to him; at an older boss not at all; the same on both sides", function()
	for _, server in ipairs({ true, false }) do
		for _, name in ipairs({ "saix", "xaldin", "xigbar", "larxene", "roxas", "axel", "sephiroth" }) do
			local new = name == "saix" or name == "xaldin" or name == "xigbar" or name == "larxene"
			local W, p = world(server)
			local b = W:boss({ pos = { 60, 0, 0 } })
			local bits = 0
			b.GetBossName = function() return name end; b.GetBodyBits = function() return bits end
			p[1].nw2.kh2sora_boss, p[2].nw2.kh2sora_boss = b, b
			p[1].nw2.kh2sora_cap = 253
			W:tick()
			check.eq(#(W.K.TargetCands(p[1], p[1].pos)), new and 1 or 0, name .. ": held from afar")
			check.eq(#(W.K.TargetCands(p[2], p[2].pos)), 1, name .. ": his friend")
			bits = 32
			check.eq(#(W.K.TargetCands(p[1], p[1].pos)), 0, name .. ": attached"); check.eq(#(W.K.TargetCands(p[2], p[2].pos)), 1, name)
		end
	end
end)

-- the whole mover, his real rows of tests/fixtures: one press of Attack on the floor under a boss whose middle is `up` cm high
check.run("D-BOSS-548: the higher leap ends in no wall, no ceiling and not beyond the ring's edge, and comes down again; the older bosses: the leap as it was", function()
	local fixture, cvars, U = require("fixtures.combat_ref"), {}, 1 / 2.54
	for l in io.lines("addon/kh2sora/lua/autorun/kh2sora_init.lua") do local n, d = l:match('CreateConVar%("([%w_]+)", "([^"]*)"') if n then cvars[n] = tonumber(d) or d end end
	local function leap(server, name, up, o)
		o = o or {}
		local c = {} for k, v in pairs(cvars) do c[k] = v end
		local W = X.new({ server = server, cv = c, dt = X.f32(1 / 66), gen = { ["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fixture.ptya, motion = fixture.motion } } })
		local p = W:player({ pos = { o.x or 0, 0, 0 } })
		local b = W:boss({ pos = { (o.x or 0) + 100 * U, 0, up * U }, name = name })
		p.nw2.kh2sora_boss = b
		p:SetLockTarget(b) -- (KH2 too: rows of type 1 are for whom he has locked on to)
		b.GetRingX, b.GetRingY, b.GetRingZ, b.GetRingR = function() return 0 end, function() return 0 end, function() return 0 end, function() return 700 end
		W.boxes = o.boxes or {}
		for _ = 1, 10 do W:cmd(p, {}); W:tick() end
		local top, far, stuck = 0, 0, 0
		for i = 1, 200 do
			W:cmd(p, { keys = i < 4 and X.IN.ATTACK or 0 }); W:tick()
			local q = p.pos
			top, far = math.max(top, q.z), math.max(far, math.sqrt(q.x ^ 2 + q.y ^ 2))
			local lo, hi = q + V(-16, -16, 0), q + V(16, 16, 72)
			for _, w in ipairs(W.boxes) do if hi.x > w[1].x + 0.1 and lo.x < w[2].x - 0.1 and hi.y > w[1].y + 0.1 and lo.y < w[2].y - 0.1 and hi.z > w[1].z + 0.1 and lo.z < w[2].z - 0.1 then stuck = stuck + 1 end end
		end
		return top / U, far, stuck, p.pos.z
	end
	for _, server in ipairs({ true, false }) do
		for _, up in ipairs({ 180, 200, 300 }) do
			local old = leap(server, "axel", up)
			for _, name in ipairs({ "saix", "xaldin", "xigbar", "larxene" }) do
				local new, _, _, z = leap(server, name, up)
				check.near(old, 117, 0.1, "Axel: the row's JumpMax alone"); check.eq(new > old + 80 and new < up + 130, true, name .. " " .. up .. ": " .. new); check.near(z, 0, 0.1, "on the floor again")
			end
		end
		-- a ceiling 40 u over his head, a wall 20 u before him, the edge of the ring at his back foot's side
		local top, _, stuck, z = leap(server, "xigbar", 300, { boxes = { { V(-900, -900, 112), V(900, 900, 200) } } })
		check.eq(top * U <= 40.1, true, "under the ceiling: " .. top * U); check.eq(stuck, 0); check.near(z, 0, 0.1)
		local _, far, stuck2, z2 = leap(server, "xigbar", 300, { boxes = { { V(36, -900, 0), V(60, 900, 900) } } })
		check.eq(far <= 20.1, true, "before the wall: " .. far); check.eq(stuck2, 0); check.near(z2, 0, 0.1)
		local t3, far3 = leap(server, "xigbar", 300, { x = 690 })
		check.eq(far3 <= 700, true, "inside the ring: " .. far3); check.eq(t3 > 150, true)
	end
end)
