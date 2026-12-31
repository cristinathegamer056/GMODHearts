-- core/bossending.lua (D-BOSS-604): KH2's arrival and farewell round a boss's battle. A made-up scene, no KH2 data.
local check = require("lib.check")
local E, EvCam, I = require("kh2sora.core.bossending"), require("kh2sora.core.evcam"), require("kh2sora.core.bossintro")
local make = require("lib.endcam")
local CM = 2.54

check.run("the frame: Sora's mark is where he stands, and what is straight ahead of the mark in the room is straight ahead of him", function()
	for _, m in ipairs({ { 0, -300, 0 }, { 0, 200, 180 }, { 137.843, -137.843, -45 }, { 50, 20, 70 } }) do
		for _, yaw in ipairs({ 0, 90, -130 }) do
			local s, r = make("arrive"), math.rad(m[3])
			s.mark = m
			local bx, bz = m[1] + s.apart * math.sin(r), m[2] + s.apart * math.cos(r)
			local function key(v) return { { 0, 0, v, 0, 0 } } end
			s.shots = { { 0, 500, { key(m[1]), key(0), key(m[2]), key(bx), key(100), key(bz), key(0), key(40) } } }
			local at = { x = 700, y = -90, z = 12 }
			local pos, turn = E.frame(s, at, yaw)
			local v = EvCam.view(s, 10, pos, turn)
			check.near(v.eye.x, 700, 1e-6); check.near(v.eye.y, -90, 1e-6); check.near(v.eye.z, 12, 1e-6)
			check.near(v.look.x, 700 + math.cos(math.rad(yaw)) * s.apart / CM, 1e-6, "the boss's place"); check.near(v.look.y, -90 + math.sin(math.rad(yaw)) * s.apart / CM, 1e-6)
		end
	end
end)

check.run("his motions, Sora's, what is seen of him, the cubes", function()
	local s = make("arrive")
	check.eq(E.ready(s), true); check.eq(E.ready(nil), false); s.fx = nil; check.eq(E.ready(s), false, "a build from before"); s = make("arrive")
	local h = E.him(s, 0); check.eq(h.slot, 233); check.eq(h.start, 0); check.eq(h.key, "1:0")
	h = E.him(s, 215); check.eq(h.slot, 234); check.eq(h.start, 210); check.eq(h.f0, 0); check.eq(h.blend, 10)
	h = E.him(s, 210 + 100); check.eq(h.key, "2:1", "the loop's end is its top"); check.eq(h.f0, 40); check.eq(h.start, 310); check.eq(h.blend, 0)
	h = E.him(s, 210 + 100 + 60 + 5); check.eq(h.key, "2:2"); check.eq(h.start, 370)
	check.eq((E.seen(s, 100)), false); local on, hide = E.seen(s, 124); check.eq(on, true); check.eq(hide, 72)
	local p = E.sora(s, 190); check.eq(p.base, "gs_scene_stand"); check.eq(p.frame, 10, "it goes round"); check.eq(p.len, 180)
	p = E.sora(s, 230 + 104 + 3); check.eq(p.base, "gs_scene_guard"); check.eq(p.frame, 27); check.eq(p.blend, 10)
	s.sora[1][2] = "OTHER"; check.eq(E.sora(s, 0), nil, "a motion we do not have")
	local Ring, ring = require("kh2sora.core.ring"), { x = 0, y = 0, z = 0, r = 500 }
	for _, dir in ipairs({ 0, math.pi / 2, 2.5 }) do
		local c, yaw = E.cubes(s, 100, 50, dir), math.rad(require("kh2sora.core.bossrun").gmod_yaw(dir))
		local x0, y0 = Ring.to_gmod(ring, 100, 0, 50)
		local x, y = Ring.to_gmod(ring, c.x, 0, c.z)
		check.near(((x - x0) * math.cos(yaw) + (y - y0) * math.sin(yaw)) * CM, -60, 1e-6, "60 cm behind him")
		check.near((-(x - x0) * math.sin(yaw) + (y - y0) * math.cos(yaw)) * CM, -10, 1e-6, "10 to his right")
		check.near(c.turn, dir + 1, 1e-9)
	end
end)

local function run(kind, o)
	local st, s, t0 = E.new(), make(kind), 100
	local i = { t0 = t0, kind = kind == "arrive" and 1 or 2, s = s, want = true, ok = true, press = false }
	for k, v in pairs(o or {}) do i[k] = v end
	return st, i, function(g) i.now = t0 + g / 60; return E.step(st, i) end
end

check.run("the arrival: out of black, the picture, into black, black until the fight's own scene is told", function()
	local st, i, at = run("arrive")
	local on, b, tell = at(-3); check.eq(on, true, "black, no HUD (D-BOSS-653)"); check.eq(b, 1); check.eq(tell, false)
	on, b = at(0); check.eq(on, true); check.near(b, 1, 1e-9)
	on, b = at(15); check.near(b, 0.5, 1e-6); on, b, tell = at(60); check.eq(b, 0); check.eq(tell, false)
	on, b = at(482); check.near(b, 0.5, 1e-6); on, b = at(501); check.eq(b, 1); on, b, tell = at(520); check.eq(on, true); check.eq(b, 1); check.eq(tell, false, "the server knows by itself")
	i.kind, i.t0 = nil, 100 + 521 / 60
	on, b = at(522); check.eq(on, false)
	local st2, _, at2 = run("arrive"); at2(0); on, b, tell = at2(500 + 200); check.eq(on, false, "a server that says nothing"); check.eq(b, 0); check.eq(tell, true)
	on, b, tell = at2(710); check.eq(on, false); check.eq(tell, false); check.eq(b, 0)
end)

check.run("the arrival: a press is told once, the picture goes on; one from before it began is none", function()
	local st, i, at = run("arrive")
	i.press = true; at(0); at(10); local on, b, tell = at(100); check.eq(tell, false, "held since before")
	i.press = false; at(101); i.press = true; on, b, tell = at(102); check.eq(tell, true); check.eq(on, true); on, b, tell = at(103); check.eq(tell, false); check.eq(b, 0)
	i.press = false; at(104); i.press = true; on, b, tell = at(105); check.eq(tell, false, "once")
	st, i, at = run("arrive"); at(0); i.tap = true; on, b, tell = at(10); check.eq(tell, false, "too soon"); on, b, tell = at(40); check.eq(tell, true, "the menu's buttons")
end)

check.run("the farewell: a press makes it dark, then he is through, then out of the dark; at its own end the same", function()
	local st, i, at = run("leave")
	local on, b, tell = at(-3); check.eq(b, 0, "under the white"); on, b = at(0); check.eq(on, true); check.eq(b, 0)
	at(100); i.press = true; on, b, tell = at(101); check.eq(tell, false); on, b, tell = at(107); check.near(b, 0.5, 1e-6); check.eq(on, true)
	on, b, tell = at(113); check.eq(b, 1); check.eq(tell, true); on, b, tell = at(114); check.eq(tell, false); check.eq(b, 1)
	i.t0, i.kind = 0, nil; on, b = at(116); check.eq(on, false); check.eq(b, 1); on, b = at(131); check.near(b, 0.5, 1e-6); on, b = at(147); check.eq(b, 0)
	st, i, at = run("leave"); at(0); on, b = at(422); check.near(b, 0.5, 1e-6); on, b, tell = at(445); check.eq(b, 1); check.eq(tell, false)
	i.t0 = 0; at(446); on, b = at(461); check.near(b, 0.5, 1e-6)
end)

check.run("who cannot see it says so at once: his setting, a build without it, dead or no Sora; an entity not here yet waits", function()
	for _, k in ipairs({ "want", "ok" }) do
		for _, kind in ipairs({ "arrive", "leave" }) do
			local st, i, at = run(kind, { [k] = false }); local on, b, tell = at(1); check.eq(on, false); check.eq(b, 0); check.eq(tell, true, k); on, b, tell = at(2); check.eq(tell, false)
			i[k] = true; on, b, tell = at(3); check.eq(on, false, "it does not begin after all"); check.eq(tell, false)
			st, i, at = run(kind); at(1); i[k] = false; on, b, tell = at(60); check.eq(on, false); check.eq(b, 0); check.eq(tell, true)
			i[k] = true; on, b, tell = at(90); check.eq(on, false, "over is over"); check.eq(b, 0); check.eq(tell, false)
		end
	end
	local st, i, at = run("arrive"); i.s = nil; local on, b, tell = at(1); check.eq(tell, true)
	st, i, at = run("arrive", { early = true }); local s = i.s; i.s = nil; on, b, tell = at(3); check.eq(b, 1); check.eq(tell, false); i.early, i.s = false, s; on, b = at(9); check.eq(on, true)
	check.near(b, 1, 1e-9, "out of black from when he joins")
	st, i, at = run("arrive"); i.press = false; at(-1); st, i, at = run("arrive"); i.tap = true; on, b, tell = at(60); i.tap = false; check.eq(tell, false, "he joins late: what he pressed before is no press"); on, b, tell = at(61); check.eq(on, true); check.eq(tell, false)
	st, i, at = run("arrive", { loads = true }); at(0); on, b = at(60); check.near(b, 1, 1e-9, "the room is still being made"); on, b = at(119); on, b = at(150); check.eq(b < 0.1, true)
end)

check.run("in the game, where there is no require for our files, it and core/bossgen.lua load what they need with include", function()
	local env = {}
	env.include = function(p)
		return setfenv(assert(loadfile("addon/kh2sora/lua/" .. p)), setmetatable({ include = env.include, require = function(n) error("require " .. n) end }, { __index = _G }))()
	end
	check.eq(type(env.include("kh2sora/core/bossending.lua").step), "function"); check.eq(type(env.include("kh2sora/core/bossgen.lua").def), "function")
end)

check.run("what a fighter is told: the kind goes along, and without one it reads as ever", function()
	local r = I.read(I.text(12.5, 8, { 1, 2, 3 }, 90, 1), 12.5); check.eq(r.kind, 1); check.near(r.yaw, 90, 1e-9); check.near(r.len, 8, 1e-9)
	r = I.read(I.text(12.5, 5, { 1, 2, 3 }, 90), 12.5); check.eq(r.kind, nil); check.eq(r.at[3], 3)
end)

check.run("D-BOSS-655: his arrival and his farewell are shown larger than their camera says, by 416 / 346 of the picture (EXE)", function()
	check.near(E.ZOOM, 1.2023121, 1e-6)
	for _, deg in ipairs({ 41, 70, 90 }) do check.near(math.tan(math.rad(deg) / 2) / math.tan(math.rad(E.fov(deg)) / 2), 416 / 346, 1e-9) end
end)
