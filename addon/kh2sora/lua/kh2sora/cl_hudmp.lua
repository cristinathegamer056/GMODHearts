-- KH2's MP bar, client (MP bar plan our notes; pure part core/mpgauge.lua).
-- cl_hud.lua calls KH2Sora.HudMP while it draws KH2's HUD; cl_mp.lua's plain bar asks KH2Sora.HudDrawsMP() and stays away.
--   KH2Sora.HudDrawsMP() -> bool   KH2Sora.HudOn(), the bake has the bar's art and the local player has an MP pool
--     (NW2 kh2sora_mpmax > 0: sv_mp.lua). A bake without the art: "HUD MP bar off: no art in the hud bake (ag <n>)" once
--     and the plain bar stays.
--   KH2Sora.HudMP.draw(me, ox, oy, unit, dt)     the bar around the orb (ox, oy px), between the HP gauge and the Drive plate
--   KH2Sora.HudMP.plate(form) -> ag | nil        the Drive plate's idle group during MP Charge (EXE), not in a form
--   KH2Sora.HudMP.sparks(me, ox, oy, unit, dt)   MP Charge's sparks, over everything, not in a form
--   KH2Sora.HudMP.reset()
-- Look (EXE): the label slides in once (ag 116), then idles (117); at its anchor the dark back as long as max MP
-- (119), the blue MP (115), the left end (120). In MP Charge the same with 110 / 111 / 113 / 109 / 114: pink on dark red, 100
-- units long, showing the time still to run, so it drains; after it the blue bar slides in again, full.
-- Everything from the networked MP, max and charge (sv_mp.lua; each player draws his own). No garbage per frame.
-- Log (kh2sora_debug_hud 1, on a change of MP, max or look): "HUD mp=%d/%d charge=%d len=%.1f fill=%.1f"
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local HudData = include("kh2sora/core/huddata.lua")
local HudSeq = include("kh2sora/core/hudseq.lua")
local MpGauge = include("kh2sora/core/mpgauge.lua")
local Params = include("kh2sora/core/params.lua")
assert(HudData and HudSeq and MpGauge and Params, "kh2sora: a HUD core file did not load")

local cvDebug = GetConVar("kh2sora_debug_hud")
local NORMAL, CHARGE = Params.hudMpAg.value[1], Params.hudMpAg.value[2]
local SEQ = "gauge"
local ART = { CHARGE.plate, CHARGE.sparks }
for _, g in ipairs({ NORMAL, CHARGE }) do
	for _, k in ipairs({ "intro", "label", "back", "fill", "cap" }) do ART[#ART + 1] = g[k] end
end

local HudMP = {}
KH2Sora.HudMP = HudMP

local st, view = {}, {}
local label, fill, sparks = HudSeq.new(NORMAL.intro), HudSeq.new(NORMAL.fill), HudSeq.new(CHARGE.sparks)
local lastMp, lastMax, lastCh = nil, nil, nil
local artOf, artOk = nil, false -- the bake the art was looked up in

local function hasArt(d)
	if d ~= artOf then
		local why
		artOf = d
		artOk, why = HudData.has(d, SEQ, ART)
		if not artOk then KH2Sora.Log("HUD MP bar off: no art in the hud bake (%s)", why) end
	end
	return artOk
end

function KH2Sora.HudDrawsMP()
	if not KH2Sora.HudOn() then return false end
	return LocalPlayer():GetNW2Int("kh2sora_mpmax", 0) > 0 and hasArt(KH2Sora.Hud.data)
end

function HudMP.reset()
	MpGauge.reset(st)
	lastMp, lastMax, lastCh = nil, nil, nil
end

local function inForm(me) return me.GetKS_form ~= nil and me:GetKS_form() ~= 0 end

function HudMP.draw(me, ox, oy, unit, dt, cut) -- cut: its coming in ends now (cl_hud.lua HudAnew; EXE: ag 0x75 / 0x6F)
	if not KH2Sora.HudDrawsMP() then
		HudMP.reset()
		return
	end
	local mp, max = me:GetNW2Int("kh2sora_mp", 0), me:GetNW2Int("kh2sora_mpmax", 0)
	local v = MpGauge.view(mp, max, me:GetNW2Float("kh2sora_mpcharge", 0), view)
	local g = v.charging and CHARGE or NORMAL
	if MpGauge.track(st, v.charging) then
		HudSeq.restart(label, g.intro)
		HudSeq.restart(fill, g.fill)
		HudSeq.restart(sparks, CHARGE.sparks)
	end
	if mp ~= lastMp or max ~= lastMax or v.charging ~= lastCh then
		lastMp, lastMax, lastCh = mp, max, v.charging
		if cvDebug and cvDebug:GetBool() then
			KH2Sora.Log("HUD mp=%d/%d charge=%d len=%.1f fill=%.1f", mp, max, v.charging and 1 or 0, v.len, v.fill)
		end
	end
	local d, part = KH2Sora.Hud.data, KH2Sora.HudDraw.part
	HudSeq.advance(label, dt)
	HudSeq.advance(fill, dt)
	local f = HudSeq.frame(d, SEQ, label)
	if label.ag == g.intro and (cut or label.done) then
		HudSeq.restart(label, g.label)
		f = HudSeq.frame(d, SEQ, label)
	end
	local an = part(SEQ, label.ag, f, ox, oy, unit)
	if not an then return end
	local alpha = math.min(1, an.c[4])
	if alpha <= 0 then return end -- before it slides in
	local x, y = ox + an.x * (KH2Sora.HudDraw.ux or unit), oy + an.y * unit
	local more = v.charging and 0 or 0.1 -- EXE: an empty bar keeps a tenth of a unit
	part(SEQ, g.back, 0, x, y, unit, (v.len + more) / 100, 0, alpha)
	part(SEQ, g.fill, HudSeq.frame(d, SEQ, fill), x, y, unit, (v.fill + more) / 100, 0, alpha)
	part(SEQ, g.cap, 0, x, y, unit, 1, -math.floor(v.len), alpha)
end

function HudMP.plate(form)
	return st.on == true and not form and CHARGE.plate or nil
end

function HudMP.sparks(me, ox, oy, unit, dt)
	if st.on ~= true then return end
	HudSeq.advance(sparks, dt)
	if inForm(me) then return end
	KH2Sora.HudDraw.seq(SEQ, CHARGE.sparks, HudSeq.frame(KH2Sora.Hud.data, SEQ, sparks), ox, oy, unit, 1)
end
