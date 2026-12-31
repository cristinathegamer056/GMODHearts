-- cl_hudmp.lua / cl_hud.lua under GMod stubs (MP bar plan task 2): when KH2's MP bar draws instead of the stand-in, its
-- pieces, the change to MP Charge and back, forms, no garbage per frame. KH2SORA_HUD_GEN=<gen/hud.lua>: on a real local
-- build; with SHOT=<dir> it also writes the polygons of a few states for tools/hud_shot.py.
local check = require("lib.check")
local Stub = require("lib.hud_stub")

-- made-up groups with the real ids
local function groups(skip)
	local L = { 0, 0, 20, 10 }
	local B = { -100, -4, 0, 4 }
	local g = {
		{ 110, { flags = 0x7033, tx = -40, ty = 31, rect = L, f1 = 79, noloop = 1 } }, { 111, { flags = 0x7033, tx = -40, ty = 31, rect = L, f1 = 119, loop0 = 40 } },
		{ 116, { flags = 0x7033, tx = -40, ty = 31, rect = L, f1 = 79, noloop = 1 } }, { 117, { flags = 0x7033, tx = -40, ty = 31, rect = L, f1 = 30, loop0 = 30 } },
		{ 109, { rect = B, f1 = 79 } }, { 113, { rect = B } }, { 114, { rect = { -3, -4, 0, 4 } } }, { 115, { rect = B } }, { 119, { rect = B } }, { 120, { rect = { -3, -4, 0, 4 } } },
		{ 26, { flags = 0x7033, tx = -79, ty = 24, f1 = 120, loop0 = 40, loop1 = 119 } }, { 23, { flags = 0x7033, tx = -79, ty = 24 } }, { 27, { f1 = 120, loop0 = 40, loop1 = 119 } },
	}
	local out = {}
	for _, x in ipairs(g) do if x[1] ~= skip then out[#out + 1] = x end end
	return out
end

local function rig(o)
	o = o or {}
	local S = Stub.new({ groups = groups(o.skip), files = { "cl_hudmp.lua", "cl_mp.lua" }, paint = { "kh2sora_hud", "kh2sora_mp" }, w = o.w, h = o.h,
		cv = { kh2sora_feature_drive = o.drive or 0 } })
	S.calls = {}
	local track = true
	for _, fn in ipairs({ "part", "seq" }) do
		local f0 = S.K.HudDraw[fn]
		S.K.HudDraw[fn] = function(seq, ag, f, ox, oy, u, a, b, c, d)
			if track then S.calls[#S.calls + 1] = { ag = ag, f = f, x = ox, y = oy, sx = fn == "part" and a or nil, dx = fn == "part" and b or nil } end
			return f0(seq, ag, f, ox, oy, u, a, b, c, d)
		end
	end
	local cost = S.cost
	function S.cost() track = false; local c = cost(); track = true; return c end
	function S.mp(mp, max, ch) S.me.nw = { kh2sora_mp = mp, kh2sora_mpmax = max, kh2sora_mpcharge = ch or 0 } end
	function S.draw(n) for _ = 1, n or 1 do S.calls = {}; S.paint() end end
	function S.call(ag) for _, c in ipairs(S.calls) do if c.ag == ag then return c end end end
	function S.ags() local t = {}; for _, c in ipairs(S.calls) do if c.ag >= 109 and c.ag <= 120 then t[#t + 1] = c.ag end end return table.concat(t, " ") end
	S.think()
	return S
end

check.run("test_hudmp_pool", function()
	local S = rig()
	S.draw(); check.eq(S.K.HudDrawsMP(), false, "no pool"); check.eq(S.ags(), ""); check.eq(S.rects, 0)
	S.mp(100, 100); check.eq(S.K.HudDrawsMP(), true); S.draw(90); check.eq(S.ags(), "117 119 115 120", "KH2's order"); check.eq(S.rects, 0, "no stand-in")
	check.eq(S.seen("HUD mp=100/100 charge=0 len=100.0 fill=100.0"), 1, "once")
	S.mp(0, 0); S.draw(); check.eq(S.ags(), ""); S.mp(60, 100); S.draw(); check.eq(S.ags():match("^%d+"), "116", "slides in again")
	S.cv.kh2sora_feature_hud = 0; check.eq(S.K.HudDrawsMP(), false); S.draw(); check.eq(S.ags(), ""); check.eq(S.rects > 0, true, "feature 0: the stand-in")
	S.cv.kh2sora_feature_hud = 1; S.sora = false; check.eq(S.K.HudDrawsMP(), false, "not Sora"); S.sora = true; S.me.alive = false; check.eq(S.K.HudDrawsMP(), false, "dead")
end)

check.run("made anew after a start scene it slides in again, and one press has it there (D-BOSS-581)", function()
	for _, ch in ipairs({ 0, 1e6 }) do
		local S = rig()
		S.mp(100, 100, ch); S.draw(90)
		local stands = S.ags()
		S.K.HudAnew(); S.draw(2); check.eq(S.ags():match("^%d+"), ch > 0 and "110" or "116", "it slides in")
		S.K.HudPress(); S.draw(); check.eq(S.ags(), stands, "there")
	end
end)

check.run("test_hudmp_pieces", function()
	local S = rig()
	S.mp(37, 120); S.draw(90)
	local L, an, b = require("kh2sora.core.hudlayout").frame(1920, 1080), S.call(117), S.call(119)
	check.near(b.x - an.x, -40 * L.ux, 1e-6, "at the label's anchor"); check.near(b.y - an.y, 31 * L.unit, 1e-6)
	check.near(b.sx, 1.201, 1e-9); check.near(S.call(115).sx, 0.371, 1e-9); check.eq(S.call(120).dx, -120, "the end, whole")
	S.mp(999, 999); S.draw(); check.near(S.call(119).sx, 2.001, 1e-9, "cap"); check.eq(S.call(120).dx, -200)
end)

check.run("test_hudmp_switch", function()
	local S = rig()
	S.mp(10, 100); S.draw(40); check.eq(S.ags():sub(1, 3), "116", "still sliding in")
	S.mp(0, 100, 1); S.draw(); check.eq(S.ags(), S.real and "110" or "110 113 109 114"); check.eq(S.call(110).f <= 1, true, "from its start")
	S.draw(90); check.eq(S.ags(), "111 113 109 114"); check.eq(S.call(109).sx, 1, "full"); check.eq(S.call(113).sx, 1)
	S.mp(0, 100, 0.25); S.draw(); check.near(S.call(109).sx, 0.25, 1e-9, "drains"); check.eq(S.call(114).dx, -100)
	check.eq(S.call(27) ~= nil, true, "sparks")
	S.mp(100, 100, 0); S.draw(); check.eq(S.ags():sub(1, 3), "116", "full: the blue bar slides in"); check.eq(S.call(27), nil)
	check.eq(S.seen("charge=1 len=100.0 fill=100.0"), 1); check.eq(S.seen("HUD mp="), 3, "not one line per charge step")
end)

check.run("test_hudmp_form", function() -- the Drive plate and the sparks
	local S = rig({ drive = 1 })
	local idle = S.real and S.bake.pieces.drive.ag_idle or 23 -- the fixture's is the orb's frame group too
	S.bake.pieces.drive.ag_idle = idle
	S.mp(0, 100, 1); S.draw(400); check.eq(S.call(26) ~= nil, true, "plate in MP Charge"); check.eq(S.call(idle), nil); check.eq(S.call(27) ~= nil, true)
	S.me.form, S.me.total, S.me.left = 1, 1800, 1800; S.draw(); check.eq(S.call(26), nil, "form"); check.eq(S.call(27), nil); check.eq(S.call(109) ~= nil, true, "the bar stays")
	S.me.form, S.me.total, S.me.left = 0, 0, 0; S.draw(); check.eq(S.call(26) ~= nil, true, "reverted, still charging"); check.eq(S.call(27) ~= nil, true)
	S.mp(100, 100, 0); S.draw(); check.eq(S.call(26), nil); check.eq(S.call(idle) ~= nil, true)
end)


check.run("test_hudmp_screens", function()
	for _, r in ipairs({ { 1024, 768 }, { 1920, 1080 }, { 2560, 1080 }, { 640, 480 } }) do
		local S = rig({ w = r[1], h = r[2] })
		S.mp(999, 999); S.draw(90)
		local u, c, b = r[2] / 448, S.call(120), S.call(119)
		check.eq(c.x + (c.dx - 3) * u > 150 * u, true, "clear of the command menu " .. r[1]); check.eq(b.x < r[1] and b.y < r[2], true, r[1] .. "x" .. r[2])
	end
end)

check.run("test_hudmp_garbage", function()
	local S = rig({ drive = 1 })
	S.mp(70, 100); S.draw(100); local c = S.cost(); check.eq(c < 0.25, true, string.format("%.3f KB a frame", c))
	S.mp(0, 100, 0.5); S.draw(400); c = S.cost(); check.eq(c < 0.25, true, string.format("MP Charge: %.3f KB a frame", c))
end)

if not os.getenv("KH2SORA_HUD_GEN") then
	check.run("test_hudmp_no_art", function()
		local S = rig({ skip = 109 })
		S.mp(50, 100); check.eq(S.K.HudDrawsMP(), false); S.draw(3); check.eq(S.ags(), ""); check.eq(S.rects > 0, true, "the stand-in stays")
		check.eq(S.seen("HUD MP bar off: no art in the hud bake (ag 109)"), 1, "said once"); check.eq(#S.polys > 0, true, "the HP gauge still draws")
	end)
else
	check.run("test_hudmp_shots", function()
		local S = rig({ drive = 1 })
		local function shot(name, n) S.draw(n or 1); S.shot(name) end
		S.me.pts = 250
		S.mp(100, 100); shot("intro_f40", 40); shot("full_100", 400); S.mp(37, 100); shot("mp_37"); S.mp(0, 100); shot("mp_0"); S.mp(120, 120); shot("max_120"); S.mp(999, 999); shot("max_999")
		S.mp(0, 100, 1); shot("charge_start_f45", 45); shot("charge_bright", 60); S.mp(0, 100, 0.5); shot("charge_half", 40); S.mp(0, 100, 0.005); shot("charge_end", 30)
		S.me.form, S.me.total, S.me.left = 1, 1800, 1500; S.mp(0, 100, 0.6); shot("charge_in_form", 60)
		S.me.form, S.me.total, S.me.left = 0, 0, 0; S.mp(100, 100); shot("after_f45", 45); S.me.max, S.me.hp = 600, 600; shot("long_hp", 60)
	end)
end
