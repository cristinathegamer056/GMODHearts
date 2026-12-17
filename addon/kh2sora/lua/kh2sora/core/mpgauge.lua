-- KH2's MP bar from the networked MP (MP bar plan task 1, our notes). Pure: no
-- GMod globals. Under GMod: local MpGauge = include("kh2sora/core/mpgauge.lua").
--   MpGauge.view(mp, max, charge [, out]) -> { charging, len (the bar), fill } in HUD units (out reused)
--     normal: 1 unit per MP (EXE), past hudMpCap the share of max (ours)
--     charge > 0 (kh2sora_mpcharge: the part of MP Charge still to run): CHARGE_LEN units, fill = that part, so it starts full
--     and drains (EXE)
--   MpGauge.track(st, charging) -> bool   true = this look starts now (first sight, MP Charge on or off): play its slide-in
--   MpGauge.reset(st)                     nothing shown
local Params
if include then Params = include("kh2sora/core/params.lua") else Params = require("kh2sora.core.params") end

local MpGauge = {}
MpGauge.CHARGE_LEN = 100 -- EXE

function MpGauge.view(mp, max, charge, out)
	local v = out or {}
	v.charging = charge > 0
	if v.charging then
		v.len = MpGauge.CHARGE_LEN
		v.fill = math.min(1, charge) * v.len
	else
		max = math.max(1, max)
		v.len = math.min(max, Params.hudMpCap.value)
		v.fill = math.max(0, math.min(mp, max)) / max * v.len
	end
	return v
end

function MpGauge.track(st, charging)
	if st.on == charging then return false end
	st.on = charging
	return true
end

function MpGauge.reset(st) st.on = nil end

return MpGauge
