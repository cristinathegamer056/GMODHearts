-- cl_boss_saix.lua's HUDPaint under small stubs: the berserk gauge from KH2's own sequences or, without them, a plain one; only for a fighter of Saix
local check = require("lib.check")
local hooks, rects, texts, parts = {}, {}, {}, {}
local on, hudon, boss, now, W, H = true, true, nil, 0, 1920, 1080
_G.GetConVar = function() return { GetBool = function() return on end } end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end }
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.FrameTime, _G.RealTime, _G.ScrW, _G.ScrH = function() return 1 / 60 end, function() return now end, function() return W end, function() return H end
_G.TEXT_ALIGN_LEFT = 0
local col
_G.Color = function(r, g, b) return { r = r, g = g, b = b } end
_G.surface = { CreateFont = function() end, SetDrawColor = function(r, g, b, a) col = { r, g, b, a } end, DrawRect = function(x, y, w, h) rects[#rects + 1] = { x, y, w, h, col } end }
_G.draw = { SimpleText = function(t, f, x, y) texts[#texts + 1] = { t, x, y } end }
_G.KH2Sora = { Log = function() end, HudOn = function() return hudon end, BossBar = function() return boss, 1, 1 end, Hud = {} }
dofile("addon/kh2sora/lua/kh2sora/cl_boss_saix.lua")
local function saix(v, max, who)
	return { v = v, GetGauge = function(s) return s.v end, GetGaugeMax = function() return max end, GetBossName = function() return who or "saix" end }
end
local function paint(n)
	for _ = 1, n or 1 do rects, texts, parts = {}, {}, {}; now = now + 1 / 60; hooks["HUDPaint/kh2sora_saix_gauge"]() end
	return #rects + #parts
end

check.run("the plain gauge: where KH2's is, as long as it is full, for his fighters only", function()
	boss = saix(5000, 10000)
	check.eq(paint() > 0, true)
	local bar -- (the yellow one)
	for _, r in ipairs(rects) do if r[5][1] == 255 and r[5][2] == 255 and r[5][3] == 0 then bar = r end end
	check.near(bar[2], 27 * H / 416, 1e-6)
	check.near(bar[4], 13 * H / 416, 1e-6)
	local half = bar[3]
	boss.v = 10000; paint()
	for _, r in ipairs(rects) do if r[5][1] == 255 and r[5][2] == 255 and r[5][3] == 0 then bar = r end end
	check.near(bar[3], half * 2, 1e-6)
	check.eq(texts[1][1], "BERSERK")
	boss = saix(5000, 0); check.eq(paint(), 0, "his mission has not begun one")
	boss = saix(5000, 10000, "roxas"); check.eq(paint(), 0, "another boss")
	boss = { GetGauge = 1 }; check.eq(paint(), 0, "an old boss entity")
	boss = nil; check.eq(paint(), 0)
	boss = saix(1, 10000); hudon = false; check.eq(paint(), 0, "GMod's HUD"); hudon = true
end)

check.run("whoever carries his claymore has no Keyblade in hand (FOOTAGE), nobody else", function()
	local holds = { a = { slot = 252, seq = "saix_claymore_cap252" }, b = { slot = 254, seq = "saix_claymore_cap254" }, c = { slot = 252, seq = "larxene_cap252" }, d = { key = "" } }
	KH2Sora.BossHold = nil; check.eq(KH2Sora.BossHandsFull("a"), false)
	KH2Sora.BossHold = function(p) return holds[p] end
	for p, want in pairs({ a = true, b = true, c = false, d = false, e = false }) do check.eq(KH2Sora.BossHandsFull(p), want, p) end
end)

check.run("D-BOSS-609: where he looks while he floats by his stick, as he is drawn (cl_camera.lua); not in the two strikes, not in another's hold, not free", function()
	local h = nil
	KH2Sora.BossHold = function() return h end
	check.eq(KH2Sora.BossFloatYaw("a"), nil, "free")
	h = { slot = 252, seq = "saix_claymore_cap252", yaw = 30 }; check.eq(KH2Sora.BossFloatYaw("a"), 30)
	h.yaw = 47.5; check.eq(KH2Sora.BossFloatYaw("a"), 47.5); h.yaw = nil; check.eq(KH2Sora.BossFloatYaw("a"), nil, "not here yet")
	for _, s in ipairs({ "saix_claymore_cap253", "saix_claymore_cap254", "saix_cap252", "axel_cap252", "roxas_cap252", "sephiroth_cap252", "samurai_cap252", "xigbar_cap252", "xaldin_cap252" }) do
		h = { slot = tonumber(s:match("%d+$")), seq = s, yaw = 30 }; check.eq(KH2Sora.BossFloatYaw("a"), nil, s)
	end
	KH2Sora.BossHold = nil; check.eq(KH2Sora.BossFloatYaw("a"), nil)
end)

check.run("KH2's own: frame, bar, claymore; it glows past the half (FOOTAGE), and the bar is as long as the gauge", function()
	KH2Sora.Hud = { berserk = true, data = {} }
	local HudSeq = require("kh2sora.core.hudseq")
	local f0, n0, e0, asked = HudSeq.frame, HudSeq.length, HudSeq.ends, {}
	HudSeq.ends = function(d, seq, ag) check.eq(d, KH2Sora.Hud.data); asked[#asked + 1] = seq .. ag end
	HudSeq.frame, HudSeq.length = function(_, seq, st) st.done = st.t >= 60; return math.floor(st.t) end, function() return 61 end
	KH2Sora.HudDraw = { part = function(seq, ag, f, x, y, unit, sx, dx) parts[#parts + 1] = { seq = seq, ag = ag, f = f, x = x, y = y, sx = sx, ux = KH2Sora.HudDraw.ux } end }
	boss = saix(5000, 10000)
	paint(); check.eq(parts[1].ag, 3, "it slides in")
	paint(70); check.eq(#rects, 0)
	check.eq(table.concat({ parts[1].ag, parts[2].ag, parts[3].ag }, " "), "0 12 6")
	check.near(parts[2].sx, 0.5, 1e-9); check.near(parts[2].y, 40 * H / 416, 1e-6)
	check.eq(KH2Sora.HudDraw.ux, nil, "nothing left set")
	boss.v = 5100; paint(); check.eq(parts[3].ag .. " " .. parts[3].f, "10 0")
	paint(5); check.eq(parts[3].f, 5)
	boss.v = 0; paint(); check.eq(#parts, 2, "no bar at all"); check.eq(parts[2].ag, 6)
	boss = nil; paint(); boss = saix(100, 10000); paint(); check.eq(parts[1].ag, 3, "the next fight's comes anew")
	-- D-BOSS-474: beaten: it stays in his end scene as it was (FOOTAGE AP 572 to 581, DM), and does not slide in again
	paint(70); boss.v = 2500; paint()
	local s, body = boss, nil
	KH2Sora.BossFinishBody = function() return body end
	boss, s.hp = nil, 0; s.GetBossHp = function(b) return b.hp end
	paint(3); check.eq(#parts, 3, "no gap before the scene's own word is here"); check.eq(parts[1].ag, 0)
	body = s; paint(200); check.eq(#parts, 3); check.eq(parts[1].ag, 0, "it stands"); check.near(parts[2].sx, 0.25, 1e-9)
	body = nil; paint(20); check.eq(#parts, 0, "with the scene it goes")
	body = saix(5000, 10000, "roxas"); check.eq(paint(), 0, "another boss's end"); KH2Sora.BossFinishBody = nil
	HudSeq.frame, HudSeq.length, HudSeq.ends = f0, n0, e0
	check.eq(table.concat(asked, " "), "berserk10", "the glow of one frame is never drawn twice; asked for once")
end)
