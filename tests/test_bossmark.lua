-- The marks of KH2's start scene in the mover (Data Axel plan Task 20): 72 cm apart, as KH2's bodies are 70 cm wide (r 35), so the row stays when it is
-- over; until then nobody is pushed off his mark, by whoever walks into him (here the others stand 60 cm away). The real sh_move.lua in both realms (lib/move_harness.lua).
local check = require("lib.check")
local H, I = require("lib.move_harness"), require("kh2sora.core.bossintro")
local V, U = H.Vector, require("kh2sora.core.units")
local T0 = 0.01 -- (the harness counts its time from 0)
local APART = U.khcm_to_u(60)

local function realm(server, o)
	o = o or {}
	local r = H.realm({ server = server, cvars = { kh2sora_feature_actorpush = 1 } })
	r.env.OBS_MODE_NONE = 0
	local function put(p, x, y)
		p.pos = V(x, y, 0)
		if not o.plain then p.nw2.kh2sora_introt, p.nw2.kh2sora_intro = T0, I.text(T0, o.len or 5, { x, y, 0 }, 0) end
	end
	put(r.ply, 0, 0)
	r.near = {}
	for i = 1, (o.n or 1) - 1 do -- the others beside him, in turns
		local e = H.realm({ server = server }).ply
		put(e, 0, math.ceil(i / 2) * (o.apart or APART) * (i % 2 == 1 and 1 or -1))
		r.near[i] = e
	end
	return r
end
local function idle(r, n) for _ = 1, n do r:cmd({}) end end
local function off(p) return math.sqrt(p.pos.x ^ 2 + p.pos.y ^ 2) end

for _, server in ipairs({ true, false }) do
	local where = server and "server" or "client"
	check.run("he stays on his mark beside the others, and one who walks into him does not move him, " .. where .. "; 1, 4 and 8", function()
		for _, n in ipairs({ 1, 4, 8 }) do
			local r = realm(server, { n = n }); idle(r, 60)
			check.eq(off(r.ply) < 0.05, true, n .. ": " .. off(r.ply))
			if n > 1 then r.near[1].pos = V(8, 4, 0); idle(r, 60); check.eq(off(r.ply) < 0.05, true, "one who skipped stands in him: " .. off(r.ply)) end
		end
		local free = realm(server, { n = 2, plain = true }); idle(free, 60); check.eq(off(free.ply) > 1, true, "anywhere else they part: " .. off(free.ply))
	end)
	check.run("one who has left his mark takes the whole push from one who stands on his; after the scene both are as ever, " .. where, function()
		local function gone(share)
			local r = realm(server, { n = 2 })
			local len = share and 0.001 or 5 -- (the scene is over)
			r.near[1].pos = V(0, 0, 0); r.near[1].nw2.kh2sora_intro = I.text(T0, len, { 0, 0, 0 }, 0)
			r.ply.pos = V(12, 0, 0); r.ply.nw2.kh2sora_intro = I.text(T0, len, { 200, 0, 0 }, 0)
			local x = 12
			for _ = 1, 10 do r:cmd({}); if r.ply.pos.x > x + 0.01 then break end end -- (a step comes every second command)
			return r.ply.pos.x - x
		end
		local whole, half = gone(false), gone(true)
		check.eq(half > 0.1, true, half); check.near(whole, 2 * half, 0.2 * half)
	end)
	check.run("after the scene the row stays as it stands, " .. where .. "; 4 and 8", function()
		for _, n in ipairs({ 4, 8 }) do
			local r = realm(server, { n = n, plain = true, apart = U.khcm_to_u(I.APART) }); idle(r, 60)
			check.eq(off(r.ply) < 0.05, true, n .. ": " .. off(r.ply))
		end
	end)
end
