-- The jump out of the water (D-EM-4): core/engmove.lua's rules, core/loco.lua's arc that starts under the surface, and both in the Move hook against a toy of the engine's swimming
local check = require("lib.check")
local H = require("lib.move_harness")
local E = require("kh2sora.core.engmove")
local Loco = require("kh2sora.core.loco")
local Stick = require("kh2sora.core.stick")
local Units = require("kh2sora.core.units")
local IN = H.IN
local FWD = 8
local both = { true, false }

-- ------------------------------------------------------------------ the rules
local function sea(top) return function(h) return h < top end end

check.run("the surface: his eyes out of the water, the water no lower than 20 u over his feet; how deep his feet are, to a unit", function()
	for _, top in ipairs({ 21, 28, 36, 47.3, 60, 64 }) do check.near(E.depth(sea(top)), top, 0.5, "water " .. top) end
	check.eq(E.depth(sea(65)), nil, "his eyes are under it"); check.eq(E.depth(sea(500)), nil); check.eq(E.depth(sea(19)), nil, "he is over it"); check.eq(E.depth(sea(-1)), nil)
end)

check.run("how far he is lifted: swimming to the surface, standing in it no more than what is over his waist, so nothing leaps where the engine lets go of him", function()
	check.eq(E.lift(50, false), 50); check.eq(E.lift(25, false), 25)
	check.eq(E.lift(36, true), 0); check.eq(E.lift(28, true), 0); check.eq(E.lift(60, true), 24)
end)

check.run("which of his modes the water does not take while he rises", function()
	check.eq(E.leaves("jump", false, 0), true, "the take-off"); check.eq(E.leaves("idle", true, 0), true, "the press waits for a step"); check.eq(E.leaves("idle", false, 0), false)
	for _, m in ipairs({ "fall", "adodge", "airattack", "cast", "airlimit" }) do check.eq(E.leaves(m, false, 50), true, m); check.eq(E.leaves(m, false, 0), false, m); check.eq(E.leaves(m, false, -5), false, m) end
	for _, m in ipairs({ "blow", "airflinch", "run", "roll", "glide", "hang" }) do check.eq(E.leaves(m, false, 50), false, m) end
end)

-- ------------------------------------------------------------------ the arc
local function jump(lift, hold, form, lv)
	local s, y, rows = Loco.new(), 0, {}
	if form then s.form = form end
	local w = { on_ground = true, got_dz = 0, req_dz = 0 }
	for i = 0, 90 do
		local req = Loco.step(s, { stick = Stick.read(0, 0), jump_down = i < hold, jump_pressed = i == 0, lift = i == 0 and lift or nil, cam_yaw = 0, drive_on = form ~= nil, form_lv = lv }, w)
		y = y + req.move.y
		w = { on_ground = false, got_dz = req.move.y, req_dz = req.move.y }
		rows[#rows + 1] = { y = y, mode = s.mode, air = s.air, vy = s.vel.y, still = req.still, launch = s.ev.launch }
		if req.move.y < 0 then break end
	end
	return rows
end
local function top(rows) local m = 0 for _, r in ipairs(rows) do m = math.max(m, r.y) end return m end

check.run("over the surface the arc is KH2's: the same height as from the ground, held and tapped, High Jump and forms too", function()
	for _, lift in ipairs({ 1, 60, 91, 162.5 }) do
		for _, hold in ipairs({ 1, 90 }) do check.near(top(jump(lift, hold)) - lift, top(jump(nil, hold)), hold == 1 and 14 or 0.6, lift .. " hold " .. hold) end
		check.near(top(jump(lift, 90, 1, { [1] = 1 })) - lift, 235, 0.6, "Valor")
		check.near(top(jump(lift, 90, 5, { [5] = 1 })) - lift, 585, 0.6, "Final")
	end
	check.near(top(jump(nil, 90)), 185, 0.6)
end)

check.run("through the water he goes with the jump's own first speed; still during the take-off; a jump from the ground is what it was", function()
	local rows = jump(162.5, 90)
	local v = 185 * (math.pi / 2) ^ 2 / Loco.apex_gfr(185)
	check.eq(rows[1].still, true); check.eq(rows[2].still, true); check.eq(rows[3].launch, true); check.eq(rows[3].still, nil)
	local n = 0
	for i = 3, #rows do if rows[i].air < 0 then n = n + 1; check.near(rows[i].vy, v, 1e-6) end end
	check.eq(n >= 4 and n <= 6, true, "steps in the water: " .. n)
	for _, r in ipairs(jump(nil, 90)) do check.eq(r.still, nil) end
	check.eq(jump(nil, 90)[3].y, Loco.arc_at({ h = 185, apex = Loco.apex_gfr(185), base = 0 }, 2))
end)

check.run("no Aerial Dodge while he is still under the surface", function()
	local s = Loco.new()
	local w, refused, done = { on_ground = true, got_dz = 0, req_dz = 0 }, 0, nil
	for i = 0, 20 do
		local under = s.air < 0
		local req = Loco.step(s, { stick = Stick.read(0, 0), jump_down = true, jump_pressed = true, lift = i == 0 and 162 or nil, cam_yaw = 0, adodge_on = true, form_lv = { [1] = 7, [2] = 7, [3] = 7, [4] = 7, [5] = 7, [6] = 7 } }, w)
		w = { on_ground = false, got_dz = req.move.y, req_dz = req.move.y }
		if s.ev.adodge_refused == "early" then refused = refused + 1 end
		if s.ev.adodge then done = s.y check.eq(under and s.gfr < 0, false) break end
	end
	check.eq(done ~= nil and done >= 150, true, "dodged at " .. tostring(done)); check.eq(refused > 3, true)
end)

-- ------------------------------------------------------------------ in the Move hook
-- the sea: water up to z 300 over a bottom at z 0; the engine's toy: Space up, else he sinks slowly; it leaves the level behind, and nobody else changes it
local TOP = 300
local function lake(server, o)
	o = o or {}
	local r = H.realm({ server = server, tick = o.tick, cvars = o.cvars })
	r.water = function(p) return p.z < (r.sea or TOP) end
	r.engine = function(p, mv, c)
		r.took = (r.took or 0) + 1
		local q, v = mv.o, mv.v
		local wet = (p.level or 0) >= 2
		local up = mv:GetUpSpeed()
		if bit.band(c.keys or 0, IN.JUMP) == 0 and up == 0 and (c.fwd or 0) == 0 then up = -60 end -- (Source: who presses nothing sinks)
		local vz = wet and (bit.band(c.keys or 0, IN.JUMP) ~= 0 and 100 or math.max(v.z, -300) * 0.94 + up * 0.06) or v.z - 9
		v = H.Vector((c.fwd or 0) > 0 and 157 or 0, 0, vz)
		local f = r.floor and r.floor(q) or 0
		q = H.Vector(q.x + v.x * r.tick, 0, math.max(f, q.z + v.z * r.tick))
		if q.z == f and v.z < 0 then v.z = 0 end
		mv.o, mv.v = q, v
		local function at(h) return r.water(q + H.Vector(0, 0, h)) end
		p.level = at(64) and 3 or at(36) and 2 or at(1) and 1 or 0
	end
	local p = r.ply
	p.pos, p.evel = H.Vector(0, 0, TOP - 45), H.Vector(0, 0, 0)
	p.OnGround = function(s) return s.pos.z <= (r.floor and r.floor(s.pos) or 0) + 0.01 end
	for _ = 1, 2 do r:cmd({}) end -- (the engine has him)
	p.pos, p.evel = H.Vector(0, 0, o.z or TOP - 45), H.Vector(0, 0, 0)
	return r, p
end
-- n commands; -> the highest z, how often the two movements took turns, the steps' events
local function go(r, n, c)
	local hi, turns, ev, was = -1e9, 0, {}, r.handled
	for i = 1, n do
		for _, s in ipairs(r:cmd(type(c) == "function" and c(i) or c)) do for k in pairs(s.ev) do ev[k] = (ev[k] or 0) + 1 end end
		if r.handled ~= was then turns, was = turns + 1, r.handled end
		hi = math.max(hi, r.ply.pos.z)
	end
	return hi, turns, ev
end
local H185 = Units.khcm_to_u(185)

check.run("a fresh press at the surface: he jumps as high over it as from the ground, on both sides, and swims again; the movements change twice, no more", function()
	for _, server in ipairs(both) do
		for _, depth in ipairs({ 30, 45, 62 }) do
			local r, p = lake(server, { z = TOP - depth })
			check.eq(r.handled, nil, "he swims"); check.eq(p:GetEngine(), true)
			local hi, turns, ev = go(r, 160, { keys = IN.JUMP })
			check.near(hi, TOP + H185, 1.5, "depth " .. depth); check.eq(turns, 2); check.eq(ev.jump_start, 1); check.eq(ev.launch, 1)
			check.eq(r.handled, nil, "he swims again"); check.eq(p:GetMode(), 0)
		end
	end
end)

check.run("held on: no second jump, however long; let go and pressed again: the next", function()
	local r = lake(true)
	local _, turns, ev = go(r, 1200, { keys = IN.JUMP }); check.eq(turns, 2); check.eq(ev.jump_start, 1)
	go(r, 1, {}); _, turns, ev = go(r, 160, { keys = IN.JUMP }); check.eq(ev.jump_start, 1); check.eq(turns, 2)
end)

check.run("under water the button swims up; held till he is up he does not jump; not while his eyes are under, nor in the air over it", function()
	for _, server in ipairs(both) do
		local r, p = lake(server, { z = 100 })
		local hi, turns, ev = go(r, 600, { keys = IN.JUMP })
		check.eq(turns, 0); check.eq(ev.jump_start, nil); check.eq(hi < TOP - 15, true, "he only bobs: " .. hi); check.eq(hi > TOP - 45, true)
		r, p = lake(server, { z = TOP - 70 }); _, turns = go(r, 5, { keys = IN.JUMP }); check.eq(turns, 0)
		r, p = lake(server); p.level = 3; _, turns = go(r, 1, { keys = IN.JUMP }); check.eq(turns, 0, "the engine has his eyes under: it would drown him on land")
		r, p = lake(server); p.pos = H.Vector(0, 0, TOP + 5); _, turns = go(r, 3, { keys = IN.JUMP }); check.eq(turns, 0, "thrown out by the engine")
	end
end)

check.run("a tap jumps lower, as on the ground", function()
	local r = lake(true)
	local hi = go(r, 160, function(i) return { keys = i <= 3 and IN.JUMP or 0 } end)
	check.near(hi, TOP + Units.khcm_to_u(115), 6)
end)

check.run("not during the engine's own hop onto an edge, not as he plunges in, not under a ceiling", function()
	local r, p = lake(true); p.flag = 8; local _, turns = go(r, 1, { keys = IN.JUMP }); check.eq(turns, 0)
	r, p = lake(true); p.evel = H.Vector(0, 0, -250); _, turns = go(r, 1, { keys = IN.JUMP }); check.eq(turns, 0)
	for _, over in ipairs({ 30, 200 }) do -- the ceiling's height over the surface
		r, p = lake(true)
		r.hull = function(d, plain)
			local t, z = plain(d), TOP + over - 72
			if d.endpos.z > z and d.start.z <= z then t.Hit, t.Fraction, t.HitPos, t.HitNormal = true, (z - d.start.z) / (d.endpos.z - d.start.z), H.Vector(d.endpos.x, d.endpos.y, z), H.Vector(0, 0, -1) end
			return t
		end
		_, turns = go(r, 160, { keys = IN.JUMP }); check.eq(turns, over == 30 and 0 or 2, "ceiling " .. over)
	end
end)

-- a floor of its own height at each x, for traces and the toy engine
local function ground(r, f)
	r.floor = function(q) return f(q.x) end
	r.hull = function(d)
		local s, e = d.start, d.endpos
		local t = { StartSolid = false, AllSolid = false, Fraction = 1, Hit = false, HitPos = H.Vector(e.x, e.y, e.z), HitNormal = H.Vector(0, 0, 0) }
		if s.z < f(s.x) - 1e-6 then t.StartSolid, t.Hit, t.Fraction, t.HitPos = true, true, 0, H.Vector(s.x, s.y, s.z) return t end
		local n = math.max(1, math.ceil((e - s):Length()))
		for i = 1, n do
			local q = s + (e - s) * (i / n)
			if q.z < f(q.x) then
				local a = s + (e - s) * ((i - 1) / n)
				local wall = a.z < f(q.x) - 1.01
				t.Hit, t.Fraction, t.HitNormal = true, (i - 1) / n, wall and H.Vector(-1, 0, 0) or H.Vector(0, 0, 1)
				t.HitPos = wall and a or H.Vector(q.x, q.y, f(q.x))
				return t
			end
		end
		return t
	end
end

check.run("onto a pier 40 u over the water: he lands there and stands as his own, though the engine's water level is the old one", function()
	for _, server in ipairs(both) do
		local r, p = lake(server)
		ground(r, function(x) return x > 60 and TOP + 40 or 0 end)
		local hi, turns, ev = go(r, 160, { keys = IN.JUMP + FWD, fwd = 10000 })
		check.eq(turns, 1, "one change: out"); check.eq(ev.landed, 1); check.near(p.pos.z, TOP + 40, 0.5); check.eq(p.pos.x > 80, true)
		check.eq(p.level, 2, "nobody has told the engine"); check.eq(r.handled, true); check.eq(r.env.KH2Sora.EngineMoves(p), false); check.eq(r.env.KH2Sora.EngineWay(p), nil)
	end
end)

check.run("standing in the water with the head out: from the bottom he stands on, no lower than at the shore; along a slope and in waves the two do not take turns", function()
	for _, deep in ipairs({ 30, 35, 37, 45, 60 }) do
		local r, p = lake(true, { z = 0 }); r.sea = deep
		go(r, 20, {})
		local hi, turns = go(r, 160, { keys = IN.JUMP })
		check.near(hi, H185 + math.max(0, deep - 36), 1.5, "deep " .. deep); check.eq(turns <= 2, true, deep .. ": " .. turns)
	end
	for _, per in ipairs({ 40, 400 }) do -- the surface itself goes up and down by 6 u
		local r = lake(false)
		local n = 0
		local _, turns, ev = go(r, 600, function(i) n = i; r.sea = TOP + 6 * math.sin(i / per * 2 * math.pi); return { keys = i % 200 >= 5 and IN.JUMP or 0 } end)
		check.eq(ev.jump_start, 3, "waves " .. per); check.eq(turns, 6)
	end
end)

check.run("the server and a client that runs its commands again agree, tick for tick, at every tickrate; the press is not lost between two steps", function()
	for _, tick in ipairs({ 0.015, 1 / 33, 1 / 128 }) do
		local s, c = lake(true, { tick = tick }), lake(false, { tick = tick })
		c:wire(s); c.ply.level, c.ply.evel = s.ply.level, s.ply.evel
		local jumps = 0
		for i = 1, math.floor(3 / tick) do
			local cmd = { keys = i % math.floor(1.4 / tick) > 3 and IN.JUMP + FWD or FWD, fwd = 10000 }
			local ev, lev = c.ply.evel, c.ply.level
			local was = c:save()
			c:cmd(cmd); c:restore(was); c.ply.evel, c.ply.level = ev, lev; c:cmd(cmd)
			for _, e in ipairs(s:cmd(cmd)) do if e.ev.jump_start then jumps = jumps + 1 end end
			check.near((s.ply.pos - c.ply.pos):Length(), 0, 1e-9, tick .. " tick " .. i); check.eq(s.ply:GetMode(), c.ply:GetMode()); check.eq(s.ply:GetEngine(), c.ply:GetEngine())
		end
		check.eq(jumps >= 2, true, tick .. ": " .. jumps)
	end
end)

check.run("the Drive Form stays, and gives its own height", function()
	for _, server in ipairs(both) do
		local r, p = lake(server, { cvars = { kh2sora_feature_drive = 1 } })
		p.kh2sora_drive = { form = 1 }; p:SetKS_form(1)
		local hi = go(r, 200, { keys = IN.JUMP }); check.eq(p:GetKS_form(), 1); check.near(hi, TOP + Units.khcm_to_u(235), 1.5)
	end
end)

check.run("the others: he is not in the water any more as soon as he jumps, so he is drawn at his own place, in the jump", function()
	local r, p = lake(true)
	local K = r.env.KH2Sora
	check.eq(K.EngineMoves(p), true); check.eq(K.EngineWet(p), true)
	go(r, 1, { keys = IN.JUMP }); check.eq(p.level, 2); check.eq(K.EngineMoves(p), false); check.eq(K.EngineWay(p), nil); check.eq(K.EngineWet(p), false)
	go(r, 6, { keys = IN.JUMP }); check.eq(p:GetMode(), require("kh2sora.core.loco_pack").mode_id("jump"))
end)

check.run("after it all of a jump in the air: the Aerial Dodge on a second press, Final's Glide on Square; the water has him again once he falls", function()
	for _, server in ipairs(both) do
		local r, p = lake(server, { cvars = { kh2sora_feature_aerialdodge = 1, kh2sora_master_level = 7 } })
		local hi, turns, ev = go(r, 300, function(i) return { keys = (i <= 50 or i > 53) and IN.JUMP or 0 } end)
		check.eq(ev.adodge, 1); check.eq(hi > TOP + H185 + 20, true, "higher: " .. hi); check.eq(turns, 2)
		r, p = lake(server, { cvars = { kh2sora_feature_drive = 1, kh2sora_feature_final = 1, kh2sora_final_level = 7 } })
		p.kh2sora_drive = { form = 5 }; p:SetKS_form(5)
		local glid = false
		for i = 1, 400 do r:cmd({ keys = (i <= 60 and IN.JUMP or 0) + (i > 90 and IN.SPEED or 0) + FWD, fwd = 10000 }); glid = glid or p:GetMode() == require("kh2sora.core.loco_pack").mode_id("glide") end
		check.eq(glid, true, "he glides"); check.eq(p:GetKS_form(), 5)
	end
end)

-- the engine's level is as old as its last move of him; dead, in a seat: nobody asks
check.run("out of the water by death or a seat: back on land the engine has him for one command, so its old level 3 does not drown him there", function()
	for _, server in ipairs(both) do
		for _, how in ipairs({ "dead", "seat" }) do
			local r, p = lake(server, { z = 100 })
			ground(r, function(x) return x > 60 and TOP + 40 or 0 end)
			go(r, 3, {}); check.eq(p.level, 3)
			local swims = r.engine
			r.engine = function() end
			local alive, seat = p.Alive, p.InVehicle
			if how == "dead" then p.Alive = function() return false end else p.InVehicle = function() return true end end
			go(r, 5, {}); check.eq(p.level, 3, how)
			p.Alive, p.InVehicle, r.engine, p.pos, p.evel = alive, seat, swims, H.Vector(200, 0, TOP + 40), H.Vector(0, 0, 0)
			local _, turns = go(r, 20, {})
			check.eq(p.level, 0, how .. ": the engine has looked again"); check.eq(r.handled, true); check.eq(turns <= 1, true); check.eq(p:GetMode() ~= 0, true)
		end
	end
end)

check.run("who presses nothing at the surface floats there: calm, from wherever he stopped, for as long as he likes, and a press always jumps", function()
	for _, server in ipairs(both) do
		for _, depth in ipairs({ 37, 45, 55, 63 }) do
			local r, p = lake(server, { z = TOP - depth })
			go(r, 200, {})
			local lo, hi, last, back = p.pos.z, p.pos.z, p.pos.z, 0
			local way = 0
			for _ = 1, 2000 do
				r:cmd({}); check.eq(r.handled, nil)
				local d = p.pos.z - last
				if math.abs(d) > 1e-3 then if way * d < 0 then back = back + 1 end way = d end
				lo, hi, last = math.min(lo, p.pos.z), math.max(hi, p.pos.z), p.pos.z
			end
			check.near(TOP - p.pos.z, E.FLOAT, 1, "from " .. depth); check.eq(hi - lo < 0.5, true, "calm: " .. hi - lo); check.eq(back <= 1, true, "back and forth " .. back)
			local top = go(r, 160, { keys = IN.JUMP }); check.near(top, TOP + H185, 1.5, "a press after 33 s")
		end
	end
end)

check.run("he still goes where he wants: Ctrl / Square down, the stick as ever, under water nothing holds him; standing in the water neither", function()
	local r, p = lake(true)
	go(r, 200, { up = -10000 }); check.eq(p.pos.z < TOP - 100, true, "dives")
	r, p = lake(true, { z = TOP - 45 }); go(r, 200, { keys = IN.DUCK }); check.eq(TOP - p.pos.z > 64, true, "Ctrl")
	r, p = lake(true, { z = TOP - 90 }); go(r, 60, {}); check.eq(p.pos.z < TOP - 110, true, "under water he sinks as in Garry's Mod")
	local up
	r, p = lake(true); local swims = r.engine
	r.engine = function(q, mv, c) up = mv:GetUpSpeed(); swims(q, mv, c) end
	go(r, 1, {}); check.eq(up ~= 0, true, "he floats")
	for _, c in ipairs({ { fwd = 10000 }, { fwd = -10000 }, { side = 10000 }, { side = -10000 } }) do go(r, 1, c); check.eq(up, 0, "the stick") end
	go(r, 1, { keys = IN.JUMP }); up = nil
	r, p = lake(true, { z = 0 }); r.sea = 50; swims = r.engine; r.engine = function(q, mv, c) up = mv:GetUpSpeed(); swims(q, mv, c) end
	go(r, 5, {}); check.eq(up, 0, "he stands")
end)

-- (seen live 2026-12-26: Source's CheckWaterJump asks for no key: waist deep, an edge close before his view, not moving away from it: a floating Sora hopped at a boat again and again)
check.run("he floats beside an edge and stays there; swimming against it the engine hops him onto it as ever", function()
	for _, server in ipairs(both) do
		for _, view in ipairs({ 0, 90, 200 }) do
			local r, p = lake(server)
			local swims, hops = r.engine, 0
			local f = math.rad(view)
			r.engine = function(q, mv, c)
				local d = mv.v.x * math.cos(f) + mv.v.y * math.sin(f)
				if q.level == 2 and mv.v.z > -180 and not (d < 0) then hops = hops + 1 end
				swims(q, mv, c)
			end
			go(r, 5, { view = view }); hops = 0
			local x = p.pos.x
			go(r, 2000, { view = view }); check.eq(hops, 0, "view " .. view); check.near(p.pos.x, x, 2, "nor drifts he away")
			if view == 0 then go(r, 5, { view = 0, fwd = 10000 }); check.eq(hops >= 4, true, "against it") end
		end
	end
end)

check.run("let go of the stick he glides out of his stroke, is not stopped dead", function()
	local r, p = lake(true)
	r:cmd({}); p.evel = H.Vector(150, 0, 0)
	local seen; r.engine = function(_, mv) seen = mv.v.x end
	r:cmd({}); check.eq(seen, 150); p.evel = H.Vector(15, 0, 0); r:cmd({}); check.eq(seen < 0 and seen > -1, true)
end)

-- ------------------------------------------------------------------ the splash (decided, 2026-12-26). The engine makes one when its own level goes from 0 to more; after a jump
-- out of the water that level is still 2
local function splashes(r) return #r.effects, #r.sounds end

check.run("he falls back in: one splash on the surface where he is, with the water's sound, for everybody; the server makes the picture, the sound comes on both sides", function()
	for _, server in ipairs(both) do
		local r, p = lake(server)
		go(r, 40, { keys = IN.JUMP }); check.eq(#r.effects, 0, "not on the way out"); check.eq(#r.sounds, 0)
		go(r, 400, {})
		check.eq(#r.effects, server and 1 or 0); check.eq(#r.sounds, 1); check.eq(r.sounds[1], "Player.Swim")
		if server then
			local e = r.effects[1]
			check.eq(e.name, "watersplash"); check.near(e.Origin.z, TOP, 0.5); check.eq(e.all, true); check.eq(e.Scale >= 6 and e.Scale <= 8, true); check.eq(e.Flags or 0, 0)
		end
	end
end)

check.run("a slow one makes a ring as the engine's (under 300 u/s), a fast one the splash; slime its own colour", function()
	local name, scale = E.splash(299, 0.5); check.eq(name, "waterripple"); check.eq(scale, 11)
	name, scale = E.splash(300, 0); check.eq(name, "watersplash"); check.eq(scale, 6)
	local r = lake(true); r.slime = true
	go(r, 200, { keys = IN.JUMP }); check.eq(r.effects[1].Flags, 1)
end)

check.run("none while he floats, bobs, swims, dives, is held on, runs into the water; none of ours when the engine makes its own", function()
	for _, c in ipairs({ {}, { fwd = 10000 }, { up = -10000 } }) do local r = lake(true); go(r, 400, c); check.eq(splashes(r), 0) end
	local r, p = lake(true, { z = 100 }); go(r, 900, { keys = IN.JUMP }); check.eq(splashes(r), 0, "comes up and bobs")
	r, p = lake(true, { z = TOP + 200 }); r.ply.level = 0; r.ply:SetEngine(false); p:SetMode(0) -- off a bridge: dry, so the engine sees 0 -> 2 itself
	go(r, 200, {}); check.eq(r.handled, nil); check.eq(splashes(r), 0, "the engine's own")
	r, p = lake(true); p:SetEngine(false); p.level = 1; ground(r, function(x) return math.max(0, 290 - x / 4) end); p.pos = H.Vector(0, 0, 290) -- waded, then on into the deep
	for _ = 1, 400 do r:cmd({ keys = FWD, fwd = 10000 }) if not r.handled then break end end
	check.eq(r.handled, nil); check.eq(splashes(r), 0, "walks in")
end)

check.run("a second one for the second jump, and for a jump back in from the pier he climbed; a command that is run again makes none", function()
	local r = lake(true)
	go(r, 160, { keys = IN.JUMP }); go(r, 200, { keys = IN.JUMP }); go(r, 60, {}); r.ply.pos = H.Vector(0, 0, TOP - 45); go(r, 200, { keys = IN.JUMP }); check.eq(#r.effects, 2)
	local c, p = lake(false)
	for i = 1, 200 do
		local was, ev, lev = c:save(), p.evel, p.level
		c.first = true; c:cmd({ keys = IN.JUMP })
		for _ = 1, 3 do c.first = false; c:restore(was); p.evel, p.level = ev, lev; c:cmd({ keys = IN.JUMP }) end
	end
	check.eq(#c.sounds, 1); check.eq(#c.effects, 0)
end)
