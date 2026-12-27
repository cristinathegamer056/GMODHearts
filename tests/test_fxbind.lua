-- s9 (wish: Reflect's burst went with Sora): core/fxbind.lua, KH2's own flags for what an effect keeps of its owner
local check = require("lib.check")
local B = require("kh2sora.core.fxbind")
local FX = require("kh2sora.core.fxplay")

check.run("fxbind_mode", function()
	check.eq(B.mode("reflect_1.4"), "start", "Reflect's burst stays"); check.eq(B.mode("reflect_3.16"), "start"); check.eq(B.mode("reflect_1.0"), nil, "the barrier is on him")
	check.eq(B.mode("sora.48"), "start", "Explosion's blast"); check.eq(B.mode("sora.44"), nil, "its glow on the Keyblade")
	check.eq(B.mode("fire_1.0~22"), nil); check.eq(B.mode("cure_2.0~30"), "pos"); check.eq(B.mode("fire_1.2"), "pos"); check.eq(B.mode("fire_2.2"), nil); check.eq(B.mode("w_ex010.0"), nil); check.eq(B.mode(nil), nil)
	local f, t = B.follows("reflect_1.4", true); check.eq(f, false); check.eq(t, false)
	f, t = B.follows("sora.33", false); check.eq(f, true, "his place"); check.eq(t, false, "not his turn")
	f, t = B.follows("sora.0", true); check.eq(f, true); check.eq(t, true); check.eq((B.follows("sora.14", false)), false, "a hit spark")
end)

check.run("fxbind_on_view: what hangs on the camera, as wide as the screen at least (row flag 0x20000)", function()
	check.eq(B.on_view("limit.58") ~= nil, true); check.eq(B.on_view("limit.57"), nil); check.eq(B.on_view("sora.58"), nil); check.eq(B.on_view(nil), nil)
	local r, u, f = { x = 0, y = -1, z = 0 }, { x = 0, y = 0, z = 1 }, { x = 1, y = 0, z = 0 }
	local b = B.view(r, u, f)
	check.eq(b.x.y, -1); check.eq(b.y.z, 1); check.eq(b.z.x, -1, "a tied element's numbers are (x, -y, -z)")
	check.eq(B.view(r, u, f, B.widen("limit.58", 90)).x.y, -1, "a usual screen: KH2's size")
	local wide = B.view(r, u, f, B.widen("limit.58", 130)) -- (its plane goes 355 cm to each side, 209 cm ahead: 119 degrees)
	check.eq(-wide.x.y * 355.2 / 208.6 > math.tan(math.rad(65)), true, "a very wide one: its edge stays outside"); check.near(wide.y.z, -wide.x.y, 1e-9, "the hole stays round"); check.eq(wide.z.x, -1)
end)

check.run("fxbind_move_keeps_the_turn", function()
	local p = FX.new({ frameHz = 60, elements = { a = { frames = { {} } } } })
	FX.spawn(p, "a", { x = 0, y = 0, z = 0 }, 10, 0, "me", { noturn = true })
	FX.spawn(p, "a", { x = 0, y = 0, z = 0 }, 10, 0, "me")
	check.eq(FX.move(p, "me", { x = 5, y = 0, z = 0 }, 90), 2)
	check.eq(p.live[1].pos.x, 5); check.eq(p.live[1].yaw, 10); check.eq(p.live[2].yaw, 90)
end)

-- finalfx: KH2 turns a tied effect by the BONE, not by Sora (EXE); bit 2: the offset by the bone, the rest by nobody
check.run("fxbind_glue", function()
	local K = require("kh2sora.core.units").KHCM_PER_UNIT
	local P = { x = 100, y = 200, z = 300 }
	-- a bone with KH2's +x up, +y along GMod x, +z along GMod y
	local bone = { x = { x = 0, y = 0, z = 1 }, y = { x = 1, y = 0, z = 0 }, z = { x = 0, y = 1, z = 0 } }
	local pos, basis = B.glue("final.52", true, P, bone)
	check.eq(basis, bone, "all of the bone"); check.eq(pos, P)
	pos, basis = B.glue("final.45", false, P, bone)
	check.eq(basis, nil, "his place, the world's turn"); check.near(pos.x, 100, 1e-9); check.near(pos.z, 300, 1e-9)
	-- final.44: 60 cm along the blade (-x): where the recording has it at (60.004, 0, 0) in the world's axes
	pos, basis = B.glue("final.44", false, P, bone)
	check.eq(basis, nil)
	local out = {}
	FX.build_batch(out, { verts = { 60.004, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1 } }, pos, B.WORLD_YAW, { x = 0, y = 0, z = 0 }, { x = 0, y = 0, z = 0 })
	check.near(out[1], 100, 1e-4); check.near(out[2], 200, 1e-4); check.near(out[3], 300 - 60.004 / K, 1e-4, "down the bone's -x")
	check.eq(P.x, 100, "its argument stays as it was")
	check.eq(B.world("final.44", false), true); check.eq(B.world("final.43", false), true, "start + place"); check.eq(B.world("final.52", true), false)
	check.eq(B.world("sora.14", false), false, "not tied")
	-- the root: the yaw's own axes are the ones the recordings were drawn with until now
	local r, a, b = B.root(33), {}, {}
	local bt = { verts = { 10, 20, 30, 0, 0, 0, 0, 1, 1, 1, 1 } }
	FX.build_batch(a, bt, P, 33, P, P, true, 1, 1); FX.build_batch(b, bt, P, 0, P, P, true, 1, 1, r)
	for i = 1, 3 do check.near(a[i], b[i], 1e-9) end
end)

-- finalfx: KH2 ends an effect with its motion when the element says so (flags 0x60), loop or not
check.run("fxbind_ends_with_the_motion", function()
	check.eq(B.ends("final.45"), 0); check.near(B.ends("final.58"), 4 / 60, 1e-9); check.eq(B.ends("final.52"), nil, "plays on"); check.eq(B.ends("sora.1"), nil)
	local e = { frames = {} }
	for i = 1, 60 do e.frames[i] = {} end
	local p = FX.new({ frameHz = 60, elements = { ["final.45"] = e, ["final.52"] = e, ["final.58"] = e } })
	for _, n in ipairs({ "final.45", "final.52", "final.58" }) do FX.spawn(p, n, {}, 0, 0, nil, { owner = "me", tag = "a303" }) end
	check.eq(FX.cut(p, "me", "a303", 0.1, 0.25, nil, B.ends), 2)
	local t = {}
	for i, f in ipairs(FX.frames(p, 0.1 + 2 / 60)) do t[i] = f.elem .. string.format("%.2f", f.alpha) end
	check.eq(table.concat(t, " "), "final.521.00 final.580.50")
	check.eq(#FX.frames(p, 0.1 + 5 / 60), 1)
end)

check.run("fxbind_what_stays_with_the_body: only the loops of a form's start, with a way round behind the flash", function()
	local n = 0
	for _, e in ipairs({ "valor.1", "valor.5", "valor.6", "wisdom.11", "wisdom.12", "wisdom.100", "master.5", "master.6", "master.100", "master.101",
		"final.1", "final.3", "final.12", "final.100", "anti.1", "anti.5", "anti.6" }) do
		local p = B.turn(e)
		check.eq(p ~= nil and p % 2 == 0 and p >= 20 and p <= 102, true, e)
		n = n + 1
	end
	for _, e in ipairs({ "valor.2", "limit.1", "limit.35", "sora.2", "final.2", "final.101", "wisdom.20" }) do check.eq(B.turn(e), nil, e) end
	check.eq(B.ends("sora.2"), 0, "the drive-in's go with the old body, at once"); check.eq(B.ends("sora.13"), 0)
end)
check.run("fxplay_goes_round: past its last frame in the last `turn` frames, never over; FX.drop takes it away", function()
	local e = { loop = true, frames = {} }
	for i = 1, 160 do e.frames[i] = { i } end
	local p = FX.new({ frameHz = 60, elements = { a = e, b = e } })
	FX.spawn(p, "a", {}, 0, 0, nil, { owner = "me", turn = 100 }); FX.spawn(p, "b", {}, 0, 0)
	local function at(f) local r = FX.frames(p, (f + 0.5) / 60) return r[1] and r[1].frame, #r, r[1] and r[1].frame_data[1] end
	check.eq(select(1, at(159)), 159); check.eq(select(2, at(159)), 2)
	check.eq(select(1, at(160)), 60); check.eq(select(2, at(160)), 1, "the other one is over"); check.eq(select(3, at(160)), 61)
	check.eq(select(1, at(259)), 159); check.eq(select(1, at(260)), 60); check.eq(select(1, at(160 + 100 * 1000 + 7)), 67)
	check.eq(FX.drop(p, function(i) return i.owner ~= "me" end), 0); check.eq(FX.drop(p, function(i) return i.owner == "me" end), 1); check.eq(#p.live, 0)
	-- the seam of one that never repeats: the last `mix` frames run into what comes after it, both at once, together as bright as one
	FX.spawn(p, "a", {}, 0, 0, nil, { owner = "me", turn = 100, mix = 10 })
	local function two(f) local r = FX.frames(p, (f + 0.5) / 60) local t = {} for i, o in ipairs(r) do t[i] = ("%d:%.2f"):format(o.frame, o.alpha) end return table.concat(t, " ") end
	check.eq(two(149), "149:1.00"); check.eq(two(150), "150:0.95 50:0.05"); check.eq(two(159), "159:0.05 59:0.95"); check.eq(two(160), "60:1.00"); check.eq(two(255), "155:0.45 55:0.55")
	check.eq(FX.frames(p, 155.5 / 60)[1].inst, FX.frames(p, 155.5 / 60)[2].inst, "one effect"); FX.drop(p, function() return true end)
	FX.spawn(p, "a", {}, 0, 0, nil, { turn = 60, mix = 12, last = 156 }) -- a better place to go back from than its very end
	check.eq(two(155):match("^155:"), "155:"); check.eq(two(156), "96:1.00"); check.eq(two(156 + 60 + 3), "99:1.00"); FX.drop(p, function() return true end)
	local r, m, l = B.turn("final.100"); check.eq(r, 60); check.eq(m, 12); check.eq(l, 156); check.eq(select(3, B.turn("valor.1")), nil)
	local one = FX.new({ frameHz = 60, elements = { a = { loop = true, frames = { {} } } } })
	FX.spawn(one, "a", {}, 0, 0, nil, { turn = 100 }); check.eq(FX.frames(one, 9)[1].frame, 0, "a turn longer than the recording")
end)
