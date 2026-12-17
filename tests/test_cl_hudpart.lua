-- cl_hud.lua's HudDraw.part (KH2's stretched gauge groups: the enemy HP bar, the MP bar) and HudData.has, on made-up
-- groups; with KH2SORA_HUD_GEN=<gen/hud.lua> the last test asks a real local build for the art both bars need.
local check = require("lib.check")
local Stub = require("lib.hud_stub")
local HudData = require("kh2sora.core.huddata")

check.run("test_hud_data_has", function()
	local T = dofile("tests/fixtures/hud_fake.lua")
	Stub.add_ag(T, 5, {})
	check.eq(HudData.has(T, "gauge", { 0, 1, 5 }), true)
	local ok, why = HudData.has(T, "gauge", { 0, 6 })
	check.eq(ok, false); check.eq(why, "ag 6")
	T = dofile("tests/fixtures/hud_fake.lua"); Stub.add_ag(T, 5, {}) -- a fresh table: its rows are memoised
	T.seqs.gauge.sgroups[T.seqs.gauge.anims[T.seqs.gauge.agroups[5][1]][2]] = nil
	ok, why = HudData.has(T, "gauge", { 5 })
	check.eq(ok, false, "no sprite group"); check.eq(why, "ag 5")
	check.eq(HudData.has({}, "gauge", { 0 }), false, "no table"); check.eq(HudData.has(nil, "gauge", { 0 }), false)
end)

local function rig(opts)
	local S = Stub.new({ groups = { { 5, opts } } })
	S.think()
	function S.draw(...) S.polys = {}; return S.K.HudDraw.part("gauge", 5, 0, ...) end
	return S
end

if not os.getenv("KH2SORA_HUD_GEN") then
	check.run("test_hud_part_scale", function()
		local S = rig({ rect = { 0, -5, 100, 5 }, tx = 0 })
		S.draw(1000, 500, 2, 0.3, -30, 1)
		check.eq(#S.polys, 1)
		local x0, y0, x1, y1 = S.box()
		check.near(x0, 940, 1e-6, "0 x 0.3 - 30 units"); check.near(x1, 1000, 1e-6); check.near(y0, 490, 1e-6); check.near(y1, 510, 1e-6)
		S.draw(1000, 500, 2, 1, 0, 0.5)
		check.near(S.polys[1].a, 127, 1e-6, "the parent's alpha, a whole number as surface makes it")
		check.eq(select(1, S.box()), 1000, "the memoised quad is not changed")
	end)

	check.run("test_hud_part_bright", function()
		local S = rig({ rect = { 0, 0, 10, 10 }, c0 = 0x80c040ff })
		S.draw(0, 0, 1)
		check.eq(#S.polys, 5, "what is over 1.0: added passes, the sum worked out in linear light"); check.eq(S.polys[1].blend, 0)
		check.near(S.polys[1].r, 255, 1e-6)
		for i = 2, 5 do
			check.eq(S.polys[i].blend, 1); check.eq(S.polys[i].g, 0); check.eq(S.polys[i].a, 255)
			check.near(S.polys[i].r, 243.4, 3)
		end
	end)

	check.run("test_hud_part_gradient", function()
		local S = rig({ rect = { 0, -3, 10, 3 }, col4 = { 0x80000080, 0x80000080, 0x80000000, 0x80000000 } })
		S.draw(0, 0, 1)
		check.eq(#S.polys > 3, true, "bands")
		local last = 999
		for _, p in ipairs(S.polys) do check.eq(p.r < last, true, "top bright, bottom dark"); last = p.r end
		local _, y0, _, y1 = S.box()
		check.near(y0, -3, 1e-6); check.near(y1, 3, 1e-6)
		local area = 0
		for _, p in ipairs(S.polys) do area = area + (p[2][1] - p[1][1]) * (p[3][2] - p[1][2]) end
		check.near(area, 60, 1e-6, "no gap, no overlap")
	end)

	check.run("test_hud_part_blend_order", function() -- a strider's 16 pips: bands over 1.0; KH2's picture, few blend switches
		local S = rig({ rect = { 0, -3, 10, 3 }, col4 = { 0x80000080, 0x80000080, 0x800000ff, 0x800000ff } })
		S.switches = 0; S.draw(0, 0, 1)
		local add, base = 0, 0
		for _, p in ipairs(S.polys) do
			if p.blend == 1 then add = add + 1 else base = base + 1; check.eq(add, 0, "every band's plain pass first") end
		end
		check.eq(base > 3, true); check.eq(add >= base, true, "each band brightened"); check.eq(S.switches, 2, "on once, off once")
		S.K.HudDraw.poly({}, S.K.Hud.data.sheets.gauge, { { x = 0, y = 0, u = 0, v = 0 }, { x = 1, y = 0, u = 1, v = 0 }, { x = 1, y = 1, u = 1, v = 1 } }, 0, 0, 1, { 1, 1, 1, 1 }, 0)
		check.eq(S.polys[#S.polys].blend, 0, "nothing left on"); check.eq(S.switches, 2)
	end)

	check.run("test_hud_part_anchor", function()
		local S = rig({ flags = 0x7033, tx = 40, ty = 31 })
		local an = S.draw(0, 0, 1)
		check.eq(an.x, 40); check.eq(an.y, 31)
	end)
else
	check.run("test_hud_real_groups", function()
		local T = dofile(os.getenv("KH2SORA_HUD_GEN"))
		check.eq(select(2, HudData.has(T, "gauge", { 38, 39, 40, 41, 42, 43, 44, 45, 46 })), nil, "enemy bar")
		check.eq(select(2, HudData.has(T, "gauge", { 26, 27, 109, 110, 111, 113, 114, 115, 116, 117, 119, 120 })), nil, "MP bar")
	end)
end
