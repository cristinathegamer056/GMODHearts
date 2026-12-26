-- Where Garry's Mod's own movement has him (sh_move.lua engineMoves): a prop under "Drive"
local check = require("lib.check")
local H = require("lib.move_harness")
local IN = H.IN
local FWD = 8

check.run("GMod's Drive (seen live 2026-12-25: the crate fell and ran by his mover): his mover leaves the command alone, on both sides; then he goes on", function()
	for _, server in ipairs({ true, false }) do
		local r = H.realm({ server = server })
		for _ = 1, 20 do r:cmd({ keys = FWD, fwd = 10000 }) end
		check.eq(r.handled, true); check.eq(r.ply:GetMode() ~= 0, true)
		r.ply.driving = true
		check.eq(r.env.KH2Sora.EngineMoves(r.ply), true)
		r.ply.pos = H.Vector(0, 0, 400) -- (drive.StartMove puts the prop's place into the move)
		for _ = 1, 20 do check.eq(#r:cmd({ keys = FWD, fwd = 10000 }), 0) end
		check.eq(r.handled, nil, "drive.Move gets its turn"); check.eq(r.ply.pos.z, 400); check.eq(r.ply:GetMode(), 0)
		r.ply.driving, r.ply.pos = nil, H.Vector(50, 0, 0)
		for _ = 1, 20 do r:cmd({ keys = FWD, fwd = 10000 }) end
		check.eq(r.handled, true); check.eq(r.ply.pos.x > 51, true, "x " .. r.ply.pos.x)
	end
end)

-- A toy of the engine's movement (r.engine) in a pool: water from x 100 on up to z 100, the bottom z 0, a bank at x < 100 as high as the bottom: he is as fast as told; it
-- leaves the water level behind as the real one does
local function pool(server)
	local r = H.realm({ server = server })
	r.water = function(p) return p.x > 100 and p.z < 100 end
	r.took = 0
	r.engine = function(p, mv, c)
		r.took = r.took + 1
		local o, v = mv.o, mv.v
		local wet = (p.level or 0) >= 2
		local vz = wet and (bit.band(c.keys or 0, IN.JUMP) ~= 0 and 150 or -40) or v.z - 9
		v = H.Vector((c.fwd or 0) > 0 and 157 or (c.fwd or 0) < 0 and -157 or 0, 0, vz)
		o = H.Vector(o.x + v.x * r.tick, 0, math.max(0, o.z + v.z * r.tick))
		if o.z == 0 and v.z < 0 then v.z = 0 end
		mv.o, mv.v = o, v
		local function wetAt(h) return r.water(o + H.Vector(0, 0, h)) end
		p.level = wetAt(64) and 3 or wetAt(36) and 2 or wetAt(1) and 1 or 0
	end
	return r
end
local both = { true, false }

check.run("deep water (seen live: he fell to the bottom and ran there): the engine has him from the waist on, also at the surface, and until he stands dry", function()
	for _, server in ipairs(both) do
		local r = pool(server)
		local p = r.ply
		p.pos = H.Vector(60, 0, 0)
		local n = 0
		repeat r:cmd({ keys = FWD, fwd = 10000 }); n = n + 1 until not r.handled or n > 200
		check.eq(p.pos.x > 100 and p.pos.x < 106, true, "x " .. p.pos.x); check.eq(p:GetEngine(), true); check.eq(p:GetEngineWet(), true); check.eq(p:GetMode(), 0)
		check.near(p:GetYaw(), 0, 1e-6)
		local x0 = p.pos.x
		for _ = 1, 400 do r:cmd({ keys = FWD + IN.JUMP, fwd = 10000 }); check.eq(r.handled, nil, "z " .. p.pos.z) end -- up, then bobbing with his waist in and out
		check.eq(p.pos.z > 55 and p.pos.z < 75, true, "at the surface: " .. p.pos.z)
		check.near((p.pos.x - x0) / (400 * r.tick), 157, 0.01, "as fast as the engine lets him"); check.eq(r.env.KH2Sora.EngineMoves(p), true)
		for _ = 1, 2000 do r:cmd({ keys = FWD, fwd = -10000 }); if r.handled then break end end
		check.eq(r.handled, true); check.eq(p.pos.x <= 100, true); check.eq(p:GetEngine(), false); check.eq(p:GetEngineWet(), false)
		check.eq(p:GetYaw() ~= 0, true, "he turned with his way")
	end
end)

check.run("a jump out of the water ends on the ground; a long fall over its edge is his own again", function()
	for _, server in ipairs(both) do
		local r = pool(server)
		local p = r.ply
		p.pos, p.level, p.evel = H.Vector(120, 0, 63), 2, H.Vector(0, 0, 0)
		r:cmd({}); check.eq(r.handled, nil)
		p.pos, p.evel, p.level = H.Vector(95, 0, 70), H.Vector(-100, 0, 200), 0 -- the engine threw him at the bank
		for _ = 1, 15 do r:cmd({ fwd = -10000 }); check.eq(r.handled, nil, "z " .. p.pos.z) end
		local z = p.pos.z
		p.pos, p.evel = H.Vector(60, 0, 900), H.Vector(0, 0, -201)
		r:cmd({}); check.eq(r.handled, true, "a real fall"); check.eq(z > 70, true)
	end
end)

check.run("a swing, a hit, a waiting press end in the water; he comes out with nothing left of them", function()
	local r = pool(true)
	local p = r.ply
	p.pos = H.Vector(130, 0, 200)
	for _ = 1, 10 do r:cmd({}) end
	check.eq(r.handled, true); check.eq(p:GetMode() ~= 0, true)
	p:SetKS_sw_latch(1); p:SetHitSeq(p:GetHitSeq() + 1); p.pos = H.Vector(130, 0, 20)
	r:cmd({}); check.eq(r.handled, nil); check.eq(p:GetMode(), 0); check.eq(p:GetHitDone(), p:GetHitSeq()); check.eq(p:GetKS_sw_latch(), 0)
end)

-- gm_construct's ladder: x -2920, y -1076, z -104.64 to -7.36, moved to the floor here
local function ladderAt(r)
	if not r.hooks["EntityKeyValue/kh2sora_ladders"] then r.env.include("kh2sora/sh_ladders.lua") end
	local add = r.hooks["EntityKeyValue/kh2sora_ladders"]
	local e = { valid = true, GetClass = function() return "func_useableladder" end }
	add(e, "point1", "200 0 97.28"); add(e, "point0", "200 0 0"); add(e, "hammerid", "1")
	add({ valid = true, GetClass = function() return "info_ladder_dismount" end }, "point0", "0 0 0")
	return e
end

check.run("a usable ladder (seen live: he ran on the spot): the engine has him as soon as he walks to it, not beside or away, and lets go when he stands", function()
	local r = H.realm({ server = true })
	local p = r.ply
	ladderAt(r)
	p.pos = H.Vector(120, 0, 0)
	for _ = 1, 60 do r:cmd({ keys = FWD, fwd = 10000 }); if not r.handled then break end end
	check.eq(r.handled, nil); check.eq(p.pos.x >= 168 and p.pos.x < 174, true, "x " .. p.pos.x); check.eq(p:GetEngineWet(), false)
	r:cmd({ fwd = -10000 }); check.eq(r.handled, true, "away from it")
	p:SetMode(0); r:cmd({ side = 10000 }); check.eq(r.handled, true, "along it")
	p.pos = H.Vector(180, 0, 0); r:cmd({}); check.eq(r.handled, true, "stands beside it"); r:cmd({ keys = IN.USE }); check.eq(r.handled, nil, "Use")
	p.movetype = 9 -- the engine put him on it
	r.wall = function(d) return { Hit = d.endpos.y > 20, Fraction = 0.6, HitNormal = H.Vector(0, -1, 0) } end -- its wall is at +y
	for _ = 1, 40 do r:cmd({}); check.eq(r.handled, nil) end
	check.near(p:GetYaw(), 90, 1e-6, "he looks at its wall")
	p.movetype, p.pos, p.evel = 2, H.Vector(200, 0, 100), H.Vector(0, 0, 80) -- over its top
	r:cmd({ keys = FWD, fwd = -10000 }); check.eq(r.handled, nil, "still in the air")
	p.pos, p.evel = H.Vector(100, 0, 0), H.Vector(0, 0, 0); r:cmd({ fwd = -10000 }); check.eq(r.handled, true)
	p.pos = H.Vector(180, 0, 300); r:cmd({ keys = FWD, fwd = 10000 }); check.eq(r.handled, true, "far over it")
end)

check.run("a ladder of brushes; and no ladder in the middle of a swing, a hit or a boss's end", function()
	local r = H.realm({ server = false })
	local p = r.ply
	r.brush = function(s, e) return s.x < 150 and e.x >= 150 end
	p.pos = H.Vector(100, 0, 0)
	for _ = 1, 60 do r:cmd({ keys = FWD, fwd = 10000 }); if not r.handled then break end end
	check.eq(r.handled, nil); check.eq(p.pos.x >= 126 and p.pos.x < 134, true, "x " .. p.pos.x)
	local Pack = require("kh2sora.core.loco_pack")
	for _, m in ipairs({ "attack", "blow", "guard", "roll", "cast", "drive", "hang", "climb", "limit" }) do check.eq(require("kh2sora.core.engmove").FREE[m], nil, m); check.eq(Pack.mode_id(m) > 0, true) end
	p:SetMode(Pack.mode_id("roll")); p:SetEngine(false); r:cmd({ fwd = 10000 }); check.eq(r.handled, true)
end)

-- a server and its clients with the real sh_ladders.lua; timers run when told, messages arrive at once
local function net()
	local N = { sent = 0, made = {}, got = {}, late = {} }
	local wire
	local function realm(server, name)
		local r = H.realm({ server = server })
		r.env.timer = { Simple = function(_, f) N.late[#N.late + 1] = f end, Create = function(id, _, _, f) N.late[id] = f end }
		r.env.ents = { FindByClass = function() local t = {} for _, e in ipairs(N.made) do if e.valid then t[#t + 1] = e end end return t end }
		r.env.net = { Start = function() wire = {} end, WriteUInt = function(v) wire[#wire + 1] = v end, WriteFloat = function(v) wire[#wire + 1] = v end, SendToServer = function() end,
			Send = function(to) N.sent = N.sent + 1 for _, c in ipairs(to[1] and to or { to }) do local w = wire wire = { unpack(w) } c.recv() wire = w end end,
			ReadUInt = function() return table.remove(wire, 1) end, ReadFloat = function() return table.remove(wire, 1) end, Receive = function(_, f) N.got[name] = f end }
		r.env.include("kh2sora/sh_ladders.lua")
		return r
	end
	N.server = realm(true, "server")
	function N.join()
		local c = realm(false, "client")
		local f = N.got.client
		c.ply.recv = function() f() end
		N.got.server(0, c.ply)
		return c
	end
	function N.run() local l = N.late N.late = {} for _, f in pairs(l) do f() end end
	function N.make(pos, top, bottom, class) -- as an addon does it: the engine keeps the points, our hook hears nothing of them
		local e = { valid = true, GetClass = function() return class or "func_useableladder" end, GetPos = function() return pos end }
		e.GetInternalVariable = function(_, k) return k == "m_vecPlayerMountPositionTop" and top or k == "m_vecPlayerMountPositionBottom" and bottom or nil end
		N.made[#N.made + 1] = e
		N.server.hooks["OnEntityCreated/kh2sora_ladders"](e)
		return e
	end
	return N
end
local function knows(r, x, y, z)
	r.ply.pos, r.ply.evel = H.Vector(x - 28, y, z), H.Vector(0, 0, 0)
	r.ply:SetEngine(false)
	r:cmd({ fwd = 10000 })
	return r.handled == nil
end

check.run("the map's ladders are told to a client once, and are the same there", function()
	local N = net()
	ladderAt(N.server); N.run()
	local c = N.join(); check.eq(c.hooks["EntityKeyValue/kh2sora_ladders"], nil); check.eq(N.sent, 1)
	N.got.server(0, c.ply); check.eq(N.sent, 1, "asked twice")
	check.eq(knows(c, 200, 0, 0), true, "he predicts it"); check.eq(knows(N.server, 200, 0, 0), true)
end)

check.run("a ladder made while the game runs (seen live: Sora ran against it): both sides learn it, its points kept in the world or from its own place; gone when it is", function()
	for _, own in ipairs({ false, true }) do
		local N = net()
		local c = N.join(); check.eq(N.sent, 1); check.eq(knows(c, 400, 50, 0), false)
		local pos, top, bottom = H.Vector(400, 40, 0), H.Vector(400, 50, 300), H.Vector(400, 50, 4)
		if own then top, bottom = top - pos, bottom - pos end
		local e = N.make(pos, top, bottom); N.make(pos, top, bottom, "prop_physics")
		check.eq(knows(N.server, 400, 50, 0), false, "not in the tick it is made: it has no points yet"); N.run(); N.run()
		check.eq(knows(N.server, 400, 50, 0), true, tostring(own)); check.eq(knows(c, 400, 50, 0), true); check.eq(N.sent, 2, "one message")
		check.eq(knows(N.join(), 400, 50, 0), true, "a later one too")
		N.run(); N.run(); check.eq(N.sent, 3)
		N.server.hooks["EntityRemoved/kh2sora_ladders"](e); e.valid = false; N.run()
		check.eq(knows(N.server, 400, 50, 0), false); check.eq(knows(c, 400, 50, 0), false)
	end
end)

check.run("a map cleaned up makes its ladders anew: no word to anybody; a saved game loaded: they are read from the ladders themselves", function()
	local N = net()
	local e = ladderAt(N.server); N.made[1] = e; N.run()
	local c = N.join()
	N.server.hooks["EntityRemoved/kh2sora_ladders"](e); e.valid = false; N.made[1] = ladderAt(N.server); N.run(); N.run()
	check.eq(N.sent, 1); check.eq(knows(c, 200, 0, 0), true); check.eq(knows(N.server, 200, 0, 0), true)
	N = net()
	N.make(H.Vector(0, 0, 0), H.Vector(200, 0, 97), H.Vector(200, 0, 0)); N.late = {}
	N.server.hooks["InitPostEntity/kh2sora_ladders"](); N.run(); check.eq(knows(N.server, 200, 0, 0), true)
end)

check.run("what he plays there: swims as he glides, floats as he falls, on a ladder the end of his climb there and back by his height, still when he stops", function()
	local E = require("kh2sora.core.engmove")
	check.eq(E.look("water", false, 150, 0), "glide"); check.eq(E.look("water", false, 5, 0), "fall"); check.eq(E.look("dry", false, 150, 0), "fall")
	check.eq(E.look("dry", true, 150, 0), "run"); check.eq(E.look("dry", true, 5, 0), "idle"); check.eq(E.look(nil, true, 150, 0), nil)
	local lo, hi, last = 99, 0, nil
	for z = -200, 200 do
		local m, f = E.look("ladder", false, 0, z)
		check.eq(m, "climb"); lo, hi = math.min(lo, f), math.max(hi, f)
		if last then check.near(math.abs(f - last), 10 / E.RUNG, 1e-9, "no jump at z " .. z) end
		last = f
	end
	check.near(lo, 20, 1e-9); check.near(hi, 30, 1e-9)
end)

check.run("a Drive Form goes on through water and off a ladder, on both sides and in a command that is run again; not through noclip", function()
	for _, server in ipairs(both) do
		for _, how in ipairs({ "water", "noclip" }) do
			local r = pool(server)
			local p = r.ply
			r.cv.kh2sora_feature_drive = 1
			local fresh = 0
			r.env.KH2Sora.DriveFresh = function() fresh = fresh + 1 end
			p.pos = H.Vector(50, 0, 0)
			for _ = 1, 5 do r:cmd({}) end
			p.kh2sora_drive = { form = 1 }; p:SetKS_form(1); r:cmd({}); fresh = 0; check.eq(p:GetKS_form(), 1)
			if how == "water" then p.pos = H.Vector(130, 0, 10) else p.movetype = 8 end
			for _ = 1, 5 do r:cmd({}); check.eq(r.handled, nil) end
			p.pos, p.movetype, p.evel, p.level = H.Vector(50, 0, 0), 2, H.Vector(0, 0, 0), 0
			local was = r:save()
			for _ = 1, 2 do
				r:restore(was); r:cmd({}); check.eq(r.handled, true)
				for _ = 1, 5 do r:cmd({}) end
				if how == "water" then check.eq(p:GetKS_form(), 1); check.eq(fresh, 0) else check.eq(p:GetKS_form(), 0); check.eq(fresh > 0, server) end
			end
		end
	end
end)

check.run("review I1: who rolls or parries into the water is not left invulnerable there", function()
	for _, server in ipairs(both) do
		local r = pool(server)
		local p = r.ply
		p.pos = H.Vector(50, 0, 0); r:cmd({}); r:cmd({})
		p:SetKS_iframes(20); p:SetKS_guard_inv(80); p.pos = H.Vector(130, 0, 10)
		r:cmd({}); check.eq(r.handled, nil); check.eq(p:GetKS_iframes(), 0); check.eq(p:GetKS_guard_inv(), 0)
	end
end)

check.run("review I2: along a shore with waist-deep water the two movements do not take turns, however uneven the bottom", function()
	for _, server in ipairs(both) do
		for _, uneven in ipairs({ 0.5, 2, 6 }) do
			for _, wave in ipairs({ 75, 377 }) do
				for _, deep in ipairs({ 30, 33, 36, 38 }) do
					local r = pool(server)
					local p = r.ply
					r.water = function(q) return q.z < deep + uneven / 2 * math.sin(2 * math.pi * q.x / wave) end
					local n, was, wet = 0, nil, false
					for _ = 1, 667 do
						r:cmd({ keys = FWD, fwd = 10000 })
						local has = r.handled == nil
						if was ~= nil and has ~= was then n = n + 1 end
						was, wet = has, wet or has
					end
					check.eq(p.pos.x > 1000, true, "he ran along it"); check.eq(n <= 1, true, ("%g u uneven, waves of %d, %d deep: %d changes"):format(uneven, wave, deep, n))
					check.eq(wet, deep + uneven / 2 > 36, "deep " .. deep)
				end
			end
		end
	end
	local r = pool(true) -- a slope up out of it: let go 8 u below the waist, once
	local p = r.ply
	r.water = function(q) return q.z < 60 - q.x / 10 end
	local at = {}
	for _ = 1, 500 do local had = r.handled; r:cmd({ keys = FWD, fwd = 10000 }); if had ~= r.handled then at[#at + 1] = 60 - p.pos.x / 10 end end
	check.eq(#at <= 2 and r.handled, true); check.near(at[#at], 28, 1)
end)

check.run("he wades with his run, swims only when he does not stand with his head out", function()
	local r = pool(false)
	local p, deep = r.ply, r.env.KH2Sora.EngineDeep
	p.pos = H.Vector(130, 0, 0); check.eq(deep(p), true)
	r.water = function(q) return q.z < 50 end; check.eq(deep(p), false)
	p.pos = H.Vector(130, 0, 5); check.eq(deep(p), true, "off the ground")
end)
