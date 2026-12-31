-- Saix, his client half: only what no other boss has (four members plan). Run at the end of cl_boss.lua on every client
-- His BERSERK gauge (S1): KH2's own picture and sequences out of his mission (sheet "berserk", builder/hud/pieces.py BERSERK; KH2Sora.Hud.berserk), or a plain one
-- in the same place when the build has none. For his fighters, as long as the fight's gauge counts (NetworkVars Gauge / GaugeMax on him, sv_boss.lua), under
-- KH2Sora.HudOn(). KH2 shows the value as it is, without easing (FOOTAGE, 15 pictures a second).
-- Nothing here is predicted or sent.
-- Whoever carries his claymore has it in both hands and no Keyblade until it flies off (FOOTAGE AP 440.4 to 444.9 s; how KH2 puts the Keyblade away was not
-- found): cl_parts.lua asks KH2Sora.BossHandsFull(ply)
local CARRIED = "^saix_claymore_cap%d"
function KH2Sora.BossHandsFull(ply)
	local h = KH2Sora.BossHold and KH2Sora.BossHold(ply)
	return h ~= nil and h.seq ~= nil and h.seq:find(CARRIED) ~= nil
end
-- KH2Sora.BossFloatYaw(ply) -> where he looks (GMod degrees) while he floats with it by his stick (DATA B_EX220_LV99.bdx: obj_hover in motion 252; the strikes are 253 and 254), as he is
-- drawn | nil. cl_camera.lua: KH2's camera turns behind him in it too (D-BOSS-609)
local FLOATS = "^saix_claymore_cap252$"
function KH2Sora.BossFloatYaw(ply)
	local h = KH2Sora.BossHold and KH2Sora.BossHold(ply)
	return h and h.seq and h.seq:find(FLOATS) and h.yaw or nil
end

local HudSeq = include("kh2sora/core/hudseq.lua")
local HudLayout = include("kh2sora/core/hudlayout.lua")

local SEQ = "berserk"
-- the groups of his mission's 'gage' SEQD (DATA EH15_MS104.bar): the frame slides in / stands, the bar (it pulses once a second), the claymore calm / glowing
local IN, FRAME, BAR, CALM, LIT = 3, 0, 12, 6, 10
-- where the bar and the claymore hang (KH2's 512 x 416 screen; the frame's groups carry their own places). FOOTAGE 1080p: the bar x 161 to 518, y 70 to 104 px
local X, Y = 57, 40
local LONG, HIGH = 127, 13 -- DATA the bar's part
-- the claymore glows past the half: FOOTAGE (calm at 50 %, glowing at 51 % and at 64 %, calm at 0 %; no KH2 number was found for it)
local GLOW = 0.5

local st, icon, bar, glow = HudSeq.new(IN), HudSeq.new(CALM), HudSeq.new(BAR), false
local whose, layout, font, told
local fonts = {}

local function plain(L, r)
	local x, y = HudLayout.px(L, X, Y - HIGH, "left")
	local w, h = LONG * L.ux, HIGH * L.unit
	surface.SetDrawColor(0, 0, 0, 150)
	surface.DrawRect(x, y, w, h)
	surface.SetDrawColor(235, 235, 235, 255) -- the frame: under it and at its right end (FOOTAGE)
	surface.DrawRect(x, y + h + 1.5 * L.unit, w + 3 * L.ux, 2 * L.unit)
	surface.DrawRect(x + w + 1 * L.ux, y - 1 * L.unit, 2 * L.ux, h + 4.5 * L.unit)
	surface.SetDrawColor(255, 255, 0, 255)
	if r > 0 then surface.DrawRect(x, y, w * r, h) end
	local px = math.max(8, math.floor(12 * L.unit))
	if not fonts[px] then
		fonts[px] = "kh2sora_saix_" .. px
		surface.CreateFont(fonts[px], { font = "Verdana", size = px, weight = 900 })
	end
	font = fonts[px]
	draw.SimpleText("BERSERK", font, x, y + h + 4 * L.unit, Color(255, 255, 0), TEXT_ALIGN_LEFT)
end

local function own(L, r, dt)
	local d, D = KH2Sora.Hud.data, KH2Sora.HudDraw
	if told ~= d then told = d; HudSeq.ends(d, SEQ, LIT) end -- (the glow's animations follow one another, D-BOSS-631)
	HudSeq.advance(st, dt)
	HudSeq.advance(icon, dt)
	HudSeq.advance(bar, dt)
	if st.ag == IN then
		HudSeq.frame(d, SEQ, st)
		if st.done then HudSeq.restart(st, FRAME) end
	end
	local on = r > GLOW
	if on ~= glow then glow = on; HudSeq.restart(icon, on and LIT or CALM) end
	local ox, oy = HudLayout.px(L, 0, 0, "left")
	local x, y = HudLayout.px(L, X, Y, "left")
	D.ux = L.ux
	D.part(SEQ, st.ag, HudSeq.frame(d, SEQ, st), ox, oy, L.unit)
	if st.ag == FRAME then -- (the frame is at its place)
		if r > 0 then D.part(SEQ, BAR, HudSeq.frame(d, SEQ, bar), x, y, L.unit, r) end
		D.part(SEQ, icon.ag, HudSeq.frame(d, SEQ, icon), x, y, L.unit)
	end
	D.ux = nil
end

-- He is beaten: his HP bar goes, the gauge stays as it was until the end scene is white (FOOTAGE, both fights; D-BOSS-474). The scene's own word may come a few
-- pictures after his bar went: LATE s (ours) for a boss without HP, else it would go and slide in again
local LATE, last, lastT = 0.25, nil, 0
local function shown()
	if not (KH2Sora.HudOn and KH2Sora.HudOn()) then return nil end
	local b = KH2Sora.BossBar and KH2Sora.BossBar() or KH2Sora.BossFinishBody and KH2Sora.BossFinishBody() or nil
	if b then last, lastT = b, RealTime() return b end
	if IsValid(last) and RealTime() - lastT < LATE and last.GetBossHp and last:GetBossHp() <= 0 then return last end
	return nil
end
hook.Add("HUDPaint", "kh2sora_saix_gauge", function()
	local b = shown()
	local max = b and b.GetGaugeMax and b:GetBossName() == "saix" and b:GetGaugeMax() or 0
	if max <= 0 then whose = nil return end
	if whose ~= b then
		whose, glow = b, false
		HudSeq.restart(st, IN)
		HudSeq.restart(icon, CALM)
	end
	local w, h = ScrW(), ScrH()
	if not layout or layout.w ~= w or layout.h ~= h then layout = HudLayout.frame(w, h) end
	local r = math.min(1, math.max(0, b:GetGauge() / max))
	if KH2Sora.Hud and KH2Sora.Hud.berserk then own(layout, r, FrameTime()) else plain(layout, r) end
end)
