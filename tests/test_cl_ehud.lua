-- cl_ehud.lua under GMod stubs (HUD H3 task 20): which target gets KH2's enemy HP bar, where its pieces go, the ghost,
-- no garbage per frame. KH2SORA_HUD_GEN=<gen/hud.lua>: on a real local build; with SHOT=<dir> it also writes the
-- polygons of a few states for tools/hud_shot.py.
local check = require("lib.check")
local Stub = require("lib.hud_stub")

-- made-up groups with the real ids: the glue places what the bake has
local function groups(skip)
	local g = { { 38, { flags = 0x7033, tx = 400, ty = 50, rect = { 0, 0, 5, 5 } } }, { 39, { rect = { 0, -5, 100, 5 } } }, { 40, { rect = { -1, -5, 1, 5 } } },
		{ 41, { rect = { 0, -3, 99, 3 }, f1 = 90, loop0 = 100 } }, { 42, { rect = { -200, -5, 0, 5 } } }, { 43, { rect = { 0, -3, 100, 3 } } },
		{ 44, { rect = { -30, 4, -20, 14 }, text_x = 11 } }, { 45, { rect = { -30, 4, -20, 14 }, text_x = 11 } },
		{ 46, { rect = { -30, 4, -20, 14 }, text_x = 11, f1 = 90, loop0 = 100 } } }
	local out = {}
	for _, x in ipairs(g) do if x[1] ~= skip then out[#out + 1] = x end end
	return out
end

local function npc(id)
	return { EntIndex = function() return id end, IsPlayer = function() return false end, IsNPC = function() return true end }
end

local function rig(o)
	o = o or {}
	local S = Stub.new({ groups = groups(o.skip), files = { "cl_ehud.lua" }, paint = { "kh2sora_ehud" }, w = o.w, h = o.h, cv = { kh2sora_pvp = 0 } })
	S.K.DuelCanHit = function() return S.duel end
	S.calls = {}
	local part = S.K.HudDraw.part
	local track = true
	function S.K.HudDraw.part(seq, ag, f, ox, oy, u, sx, dx, a)
		if track then S.calls[#S.calls + 1] = { ag = ag, f = f, x = ox, y = oy, sx = sx or 1, dx = dx or 0 } end
		return part(seq, ag, f, ox, oy, u, sx, dx, a)
	end
	function S.msg_(id, hp, max) S.msg = { id, hp, max }; S.nets.kh2sora_ehud() end
	function S.draw() S.calls = {}; return S.paint() end
	function S.ags() local t = {}; for _, c in ipairs(S.calls) do t[#t + 1] = c.ag end return table.concat(t, " ") end
	function S.call(ag, n) for _, c in ipairs(S.calls) do if c.ag == ag then n = (n or 1) - 1; if n == 0 then return c end end end end
	local cost = S.cost
	function S.cost() track = false; local c = cost(); track = true; return c end
	S.think()
	S.me.lock = npc(70)
	return S
end

check.run("test_cl_ehud_who", function()
	local S = rig()
	check.eq(S.draw(), 0, "no message yet")
	S.msg_(70, 50, 50); check.eq(S.draw() > 0, true, "the locked one")
	check.eq(S.seen("hp=50 max=50 bars=1 len=50"), 1); S.draw(); check.eq(S.seen("EHUD target"), 1, "logged on a change only")
	S.me.lock = npc(71); check.eq(S.draw(), 0, "the message is about another one"); check.eq(S.seen("EHUD none"), 1)
	S.msg_(71, 30, 30); check.eq(S.draw() > 0, true); S.msg_(0, 0, 0); check.eq(S.draw(), 0, "none")
	S.msg_(71, 30, 30); S.me.lock = _G.NULL; check.eq(S.draw(), 0, "lock gone before the message")
	S.me.lock = npc(71); S.draw(); S.me.lock.gone = true; check.eq(S.draw(), 0, "removed")
	S.me.lock = npc(71); check.eq(S.draw() > 0, true); S.me.alive = false; check.eq(S.draw(), 0, "dead")
	S.me.alive = true; S.cv.kh2sora_feature_hud = 0; check.eq(S.draw(), 0, "feature 0")
	S.cv.kh2sora_feature_hud = 1; S.sora = false; check.eq(S.draw(), 0, "not Sora"); S.sora = true
	S.K.AbilMenuOpen = function() return true end; check.eq(S.draw(), 0, "under the Abilities page")
end)

check.run("test_cl_ehud_room_for_trinity", function() -- the whole bar goes down with it, nothing else changes
	local S = rig() S.msg_(70, 50, 50) S.draw() local a = {} for i, c in ipairs(S.calls) do a[i] = c.y end
	S.K.TrinityBarDrop = function() return 38 end S.draw() local by = S.calls[1].y - a[1] check.eq(by > 38, true)
	for i, c in ipairs(S.calls) do check.near(c.y - a[i], by, 0.01, i) end
end)

check.run("test_cl_ehud_player", function() -- E5: PvP off / the duel over hides it in that frame
	local S = rig()
	S.me.lock.IsPlayer = function() return true end
	S.msg_(70, 100, 100)
	check.eq(S.draw(), 0); S.cv.kh2sora_pvp = 1; check.eq(S.draw() > 0, true)
	S.K.BossFriends = function() return true end; check.eq(S.draw(), 0, "a friend in a boss fight"); S.K.BossFriends = nil; S.cv.kh2sora_pvp = 0; check.eq(S.draw(), 0)
	S.duel = true; check.eq(S.draw() > 0, true); S.duel = false; check.eq(S.draw(), 0)
end)

check.run("test_cl_ehud_pieces", function()
	local S = rig()
	S.msg_(70, 500, 500); S.draw()
	check.eq(S.ags(), "38 42 39 40 43 45 44 45 44", "KH2's order")
	local L = require("kh2sora.core.hudlayout").frame(1920, 1080)
	if not S.real then
		check.near(S.call(39).x, (require("kh2sora.core.hudlayout").px(L, 400, 0, "right")), 1e-6, "the anchor on the right"); check.near(S.call(39).y, 50 * L.unit, 1e-6)
	end
	check.eq(S.call(39).sx, 1); check.eq(S.call(39).dx, -100); check.eq(S.call(40).dx, -100); check.eq(S.call(43).dx, -100)
	check.eq(S.call(45, 2).dx, -11, "right to left")
	S.msg_(70, 350, 500); S.draw()
	check.eq(S.ags(), "38 39 40 41 43 45 44 45 46", "350 / 500: a full frame, the second pip just lost")
	check.eq(S.call(39).sx, 2); check.eq(S.call(39).dx, -200); check.eq(S.call(43).sx, 1.5); check.eq(S.call(43).dx, -150); check.eq(S.call(41).sx, 2)
end)

check.run("test_cl_ehud_ghost", function()
	local S = rig()
	S.msg_(70, 50, 50); S.draw(); S.msg_(70, 20, 50); S.draw()
	check.eq(S.call(41).sx, 0.5); check.eq(S.call(41).f, 0); S.run(30); S.draw(); check.eq(S.call(41).f, 31)
	S.msg_(70, 10, 50); S.draw(); check.eq(S.call(41).f, 0, "a hit restarts it"); check.eq(S.call(41).sx, 0.2)
	S.run(85); S.draw(); check.eq(S.call(41) ~= nil, true); S.run(20); S.draw(); check.eq(S.call(41), nil, "gone at 100")
	S.msg_(70, 0, 50); S.draw(); check.eq(S.call(43), nil, "dead: no green"); check.eq(S.call(41).sx, 0.1)
	S.me.lock = npc(72); S.msg_(72, 30, 40); S.draw(); check.eq(S.call(41), nil, "another target: no ghost")
end)

check.run("test_cl_ehud_screens", function() -- the bar stays on the screen at 4:3 and 21:9
	for _, r in ipairs({ { 1024, 768 }, { 1920, 1080 }, { 2560, 1080 }, { 640, 480 } }) do
		local S = rig({ w = r[1], h = r[2] })
		S.msg_(70, 5000, 5000); S.draw()
		local x0, y0, x1, y1 = S.box()
		check.eq(x0 >= 0 and y0 >= 0 and x1 <= r[1] and y1 <= r[2], true, r[1] .. "x" .. r[2])
	end
end)

check.run("test_cl_ehud_garbage", function()
	local S = rig()
	S.msg_(70, 500, 500); S.draw(); local c = S.cost(); check.eq(c < 0.25, true, string.format("%.3f KB a frame", c))
	S.run(5); S.msg_(70, 350, 500); c = S.cost(); check.eq(c < 0.25, true, string.format("after a hit: %.3f KB a frame", c))
end)

if not os.getenv("KH2SORA_HUD_GEN") then
	check.run("test_cl_ehud_no_art", function()
		local S = rig({ skip = 42 })
		S.msg_(70, 50, 50); check.eq(S.draw(), 0); S.draw()
		check.eq(S.seen("HUD enemy bar off: no art in the hud bake (ag 42)"), 1, "said once")
		local S2 = rig({ skip = 42 }); S2.cv.kh2sora_feature_hud = 0; S2.msg_(70, 50, 50); S2.draw()
		check.eq(S2.seen("enemy bar"), 0, "feature 0: not a word")
	end)
else
	check.run("test_cl_ehud_shots", function()
		local S = rig()
		local function shot(name) S.draw(); S.shot(name) end
		S.msg_(70, 50, 50); shot("zombie_full"); S.msg_(70, 20, 50); shot("zombie_hit_f0"); S.run(39); shot("zombie_hit_f40"); S.run(34); shot("zombie_hit_f75")
		S.me.lock = npc(71); S.msg_(71, 500, 500); shot("guard_full"); S.msg_(71, 350, 500); S.run(20); shot("guard_350_f20"); S.run(100); shot("guard_350_later")
		S.me.lock = npc(72); S.msg_(72, 5000, 5000); shot("strider_5000"); S.me.lock = npc(73); S.msg_(73, 50, 50); S.draw(); S.msg_(73, 0, 50); S.run(120); shot("dead")
	end)
end
