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
