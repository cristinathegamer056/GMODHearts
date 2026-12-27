-- Props stop an enemy (decided, 2026-12-26): it passes only where a player could. Forts, fences, crates, doorways, with sv_mobworld.lua's own code on lib/slabs.lua (after the review of e30b607c:
-- its fort.lua, fortrun.lua, fort2.lua, realfort.lua). u; the bodies' real scripts with KH2SORA_MOB_GEN
local check = require("lib.check")
local Slabs = require("lib.slabs")
local O, Ring = require("kh2sora.core.bossobj"), require("kh2sora.core.ring")
local world = Slabs.load()
local slab = Slabs.turned
local GROUND = Slabs.box(-4000, -4000, -64, 4000, 4000, 0)
local function put(things, x, y, z, map)
	local s = Slabs.world(map or { GROUND }, things)
	Slabs.use(s)
	local w, ring = world({ x = 0, y = 0, z = 0 })
	local px, py, pz = Ring.from_gmod(ring, x, y, z or 0)
	local still = { len = 60, loop_top = 0, rg = {}, ft = {} }
	local o = O.new({ motions_exact = true, pos = { px, py, pz }, motions = { [0] = still, [5] = { len = 20, loop_top = 20, rg = {}, ft = {} } } })
	O.motion_start(o, 0, 0, 0)
	return o, w, function() return Ring.to_gmod(ring, o.pos.x, o.pos.y, o.pos.z) end, s.n
end
local function go(o, w, at, tx, ty, speed)
	local x, y = at()
	local gx, gy = tx - x, ty - y
	local l = math.max(1, math.sqrt(gx * gx + gy * gy))
	o.move_req = { x = -gy / l, y = 0, z = gx / l, speed = speed or 6 }
	O.update(o, 1, w)
end
local function fort(R, th, gap, yaw, high)
	local t = {}
	for k = 0, 3 do
		local a = yaw + k * math.pi / 2
		t[k + 1] = slab(R * math.cos(a), R * math.sin(a), th, R + th - gap, a, 0, high or 96)
	end
	return t
end
local function within(x, y, yaw, r)
	local c, s = math.cos(yaw), math.sin(yaw)
	return math.abs(x * c + y * s) < r and math.abs(y * c - x * s) < r
end

check.run("a fence: through gaps of 2 to 31 u nobody comes, high or low; one of 34 lets it through, as a player", function()
	math.randomseed(3)
	for _, high in ipairs({ 80, 30 }) do
		for _, g in ipairs({ 2, 3, 4, 8, 12, 16, 24, 31, 34 }) do
			local through = 0
			for r = 1, 8 do
				local t = {}
				for y = -200, 200, 4 + g do t[#t + 1] = slab(0, y, 2, 2, 0, 0, high) end
				local o, w, at = put(t, -200, math.random(-40, 40))
				for i = 1, 500 do
					go(o, w, at, 200, (g < 32 and 60 or 30) * math.sin(r + i / 60))
					if at() > 10 then through = through + 1 break end
				end
			end
			if g < 32 then check.eq(through, 0, ("gaps of %d u, %d high"):format(g, high)) else check.eq(through > 4, true, "34 u: " .. through) end
		end
	end
end)

check.run("a closed fort, turned any way, thin or thick, with corners that do not quite meet, and it is thrown at it: never in", function()
	math.randomseed(3)
	for _, c in ipairs({ { 1.5, 0 }, { 1.5, 0, 40 }, { 24, 0, 40 }, { 1.5, 1.5 }, { 1.5, 5 }, { 1.5, 16 }, { 1.5, 16, 40 } }) do
		local th, gap, throw = c[1], c[2], c[3]
		local inn = 0
		for r = 1, 12 do
			local yaw, a = math.random() * math.pi, math.random() * 6.28
			local o, w, at = put(fort(100, th, gap, yaw), 350 * math.cos(a), 350 * math.sin(a))
			for i = 1, 700 do
				if throw and i % 97 < 8 then go(o, w, at, 0, 0, throw + math.random() * 40)
				else go(o, w, at, 60 * math.cos(i / 90 + r), 60 * math.sin(i / 70)) end
				local x, y = at()
				if within(x, y, yaw, 100 - th - 2) then inn = inn + 1 break end
			end
		end
		check.eq(inn, 0, ("walls %g u, open by %g at the corners%s"):format(2 * th, gap, throw and ", thrown" or ""))
	end
end)

check.run("a crate dropped on it while it pushes against a wall of the fort: out of the crate it comes, through the wall not", function()
	for _, c in ipairs({ { 80, 20 }, { 80, 15 }, { 90, 10 } }) do
		local t = { slab(103, 0, 3, 800, 0, 0, 96) }
		local o, w, at = put(t, 0, 0)
		for _ = 1, 80 do go(o, w, at, 300, 0) end
		t[2] = slab(c[1], 0, c[2], c[2], 0, 0, 40)
		for _ = 1, 200 do go(o, w, at, 300, 0) end
		check.eq((at()) < 100, true, "x " .. (at()))
		for _ = 1, 200 do go(o, w, at, -300, 5) end
		check.eq((at()) < -100, true, "and away again " .. (at()))
	end
	-- it stands on a floor of theirs, a crate falls on it: the floor stays one
	local t = { Slabs.box(-200, -200, 0, 200, 200, 60) }
	local o, w, at = put(t, 0, 0, 60)
	for _ = 1, 20 do O.update(o, 1, w) end
	t[2] = Slabs.box(-20, -20, 60, 20, 20, 100)
	for _ = 1, 60 do O.update(o, 1, w) end
	local _, _, z = at(); check.near(z, 60, 0.1)
	for _ = 1, 30 do go(o, w, at, 100, 0) end
	_, _, z = at(); check.near(z, 60, 0.1)
end)

check.run("off a crate and straight back: not through it; and it gets away from it", function()
	math.randomseed(5)
	local inn, held = 0, 0
	for r = 1, 400 do
		local o, w, at = put({ slab(0, 0, 30, 30, 0, 0, 60) }, math.random() * 6, 0, 60)
		local k = 0
		for i = 1, 300 do
			if at() > 30 and k == 0 then k = i end
			go(o, w, at, k > 0 and i > k + r % 6 and -300 or 300, 0)
			local x, _, z = at()
			if math.abs(x) < 29.9 and z < 40 then inn = inn + 1 break end -- (one that is hardly off it stays on it)
		end
		local side = at() < 0 and -1 or 1 -- (some went over it: the other side)
		for _ = 1, 300 do go(o, w, at, 900 * side, 0) end
		if at() * side < 60 then held = held + 1 end
	end
	check.eq(inn <= 2, true, inn .. " of 400"); check.eq(held, 0) -- (1: its middle came down within 0.01 u of the side, which counts as in it; 66 before)
end)

check.run("a doorway of the map, half shut by a prop: as a player; steps of props, crates like stairs, a plank: up", function()
	for _, c in ipairs({ { 20, false }, { 29, false }, { 36, true } }) do -- (what is left open)
		local map = { GROUND, Slabs.box(100, 24, 0, 108, 400, 200), Slabs.box(100, -400, 0, 108, -24, 200) }
		local o, w, at = put({ Slabs.box(98, -24, 0, 110, 24 - c[1], 90) }, 0, 24 - c[1] / 2, 0, map)
		for _ = 1, 200 do go(o, w, at, 300, 24 - c[1] / 2) end
		check.eq((at()) > 200, c[2], c[1] .. " u open: x " .. (at()))
	end
	for _, c in ipairs({ { 16, 16 }, { 18, 12 }, { 12, 12 }, { 8, 10 }, { 18, 40 } }) do -- rise, tread
		local t = {}
		for k = 1, 10 do t[k] = slab(40 + (k - 0.5) * c[2], 0, c[2] / 2, 60, 0, 0, k * c[1]) end
		local o, w, at = put(t, 0, 0)
		local top = 0
		for _ = 1, 400 do go(o, w, at, 42 + 9.5 * c[2], 0); local _, _, z = at(); top = math.max(top, z) end
		check.near(top, 10 * c[1], 0.1, ("steps %d u high, %d deep"):format(c[1], c[2]))
	end
end)

check.run("a doorway of props 73 u high: a player fits, so does it; one of 68: neither", function()
	for _, c in ipairs({ { 73, true }, { 68, false } }) do
		local o, w, at = put({ Slabs.box(100, 24, 0, 104, 200, 120), Slabs.box(100, -200, 0, 104, -24, 120), Slabs.box(100, -24, c[1], 104, 24, 120) }, 0, 0)
		for _ = 1, 200 do go(o, w, at, 300, 0) end
		check.eq((at()) > 200, c[2], c[1] .. ": " .. (at()))
	end
end)

check.run("it is never held for good: from the middle of any heap it walks out; beside a door that stands open it goes by", function()
	math.randomseed(9)
	for r = 1, 30 do
		local t = {}
		local o, w, at = put(t, 0, 0)
		for k = 1, 5 do t[k] = slab(math.random(-25, 25), math.random(-25, 25), 14, 14, math.random() * 3, 0, 30 + 20 * k) end
		local a, far = 0, 0
		for i = 1, 1500 do
			if i % 40 == 1 then a = math.random() * 6.28 end
			local x, y = at()
			go(o, w, at, x + 300 * math.cos(a), y + 300 * math.sin(a))
			far = math.max(far, math.sqrt(x * x + y * y))
		end
		check.eq(far > 100, true, "heap " .. r .. ": " .. far)
	end
	local map = { GROUND, Slabs.box(100, 24, 0, 108, 400, 200), Slabs.box(100, -400, 0, 108, -24, 200) }
	local o, w, at = put({ slab(130, 26, 23, 1, 0, 0, 100) }, 0, 0, 0, map)
	for _ = 1, 200 do go(o, w, at, 300, 0) end
	check.eq((at()) > 250, true, "x " .. (at()))
end)

check.run("what it asks for: in the open one sweep a frame; at props and walls a bounded number", function()
	local o, w, at, n = put({}, 0, 0)
	for _ = 1, 60 do go(o, w, at, 9000, 0) end
	n.hull, n.line, n.map = 0, 0, 0
	for _ = 1, 100 do go(o, w, at, 9000, 0) end
	check.eq(n.hull <= 100, true, n.hull); check.eq(n.line + n.map <= 200, true, n.line + n.map)
	o, w, at, n = put({ slab(120, 0, 3, 4000, 0, 0, 96) }, 0, 0)
	for _ = 1, 60 do go(o, w, at, 300, 40) end
	n.hull = 0
	for _ = 1, 100 do go(o, w, at, 9000, 6000) end
	print(("along a wall of props: %.1f sweeps a frame"):format(n.hull / 100))
	check.eq(n.hull <= 1000, true, n.hull)
end)

check.run("the four with their real scripts, two minutes each: not into a fort, not through a fence with gaps of 10 u (KH2SORA_MOB_GEN)", function()
	local dir = os.getenv("KH2SORA_MOB_GEN")
	local C = require("kh2sora.core.bdxcall")
	for _, g in ipairs({ "math", "obj", "battle", "world", "seph", "mob" }) do require("kh2sora.core.bdxcall." .. g) end
	local R, MR, MG = require("kh2sora.core.bossrun"), require("kh2sora.core.mobrun"), require("kh2sora.core.mobgen")
	local ring = { x = 0, y = 0, z = 0, r = 65536 }
	for _, k in ipairs({ "shadow", "dusk", "soldier", "neoshadow" }) do
		local f = dir and io.open(dir .. "/boss_" .. k .. ".lua", "rb")
		if not f then print("SKIP no boss_" .. k .. ".lua") else
			f:close()
			local def = assert(MG.def(k, dofile(dir .. "/boss_" .. k .. ".lua")))
			for _, mode in ipairs({ "fort", "fence", "open" }) do
				for seed = 1, 2 do
					math.randomseed(seed)
					local t = mode == "fort" and fort(150, 1.5, 0, .4, 400) or {}
					if mode == "fence" then for y = -900, 900, 14 do t[#t + 1] = slab(150, y, 2, 2, 0, 0, 400) end end
					local s = Slabs.world({ GROUND }, t)
					Slabs.use(s)
					local w = world({ x = 0, y = 0, z = 0 })
					local pos = { 0, 0 }
					local m = MR.new({ def = def, level = 1, ids = { 1 }, rng = seed * 7, registry = C, world = w, pos = function() return Ring.from_gmod(ring, pos[1], pos[2], 0) end })
					local b, inn, N = m.run.boss, 0, 7200
					b.pos.x, b.pos.y, b.pos.z = Ring.from_gmod(ring, 400, 60, 0)
					for i = 1, N do
						pos[1], pos[2] = mode == "fence" and -100 or (mode == "open" and 500 or 60) * math.cos(i / 200), 60 * math.sin(i / 150)
						MR.frame(m); R.end_frame(m.run)
						local x, y = Ring.to_gmod(ring, b.pos.x, b.pos.y, b.pos.z)
						if mode == "fort" and within(x, y, .4, 146) or mode == "fence" and x < 140 then inn = inn + 1 end
					end
					check.eq(inn, 0, k .. " " .. mode .. " " .. seed)
					print(("%s %s %d: lines %.2f map %.2f sweeps %.2f a frame"):format(k, mode, seed, s.n.line / N, s.n.map / N, s.n.hull / N))
				end
			end
		end
	end
end)
