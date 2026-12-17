-- KH2's HP gauge from GMod health (HUD plan H1 task 4; spec G2, decision 3: the real GMod health and max, no fake
-- level). Pure: no GMod globals. Under GMod: local HpGauge = include("kh2sora/core/hpgauge.lua").
-- Every piece (the black back = max HP, the ghost, the green = HP) has its length by ONE rule on its own HP
-- (our notes 5.1; EXE ring, EXE bar):
--   HpGauge.span(h) -> radians of ring clockwise from 9 o'clock: 4.5 deg per KH2 HP, full (270 deg) at 60 HP
--   HpGauge.bar(h)  -> HUD frame units of bar leftwards from the ring's 6 o'clock end: 3.0 per KH2 HP above 60
--   HpGauge.layout(hp, max, hp_scale [, out]) -> g = { (out: reused)
--     kh2max = max / hp_scale (spec G2: 100 / 5 = 20 = DATA 00battle plrp Sora Hp),
--     back   = kh2max, at most Params.hudHpCapKh2 (ours: KH2 has no cap; GMod's max health can be thousands),
--     fill   = hp / hp_scale (0 .. kh2max); past the cap its share of the capped gauge,
--     low    = 0 < KH2 HP <= floor(kh2max / 4) (EXE) }
--   max <= 0 -> back / fill 0, low false (no divide by zero).
--   HpGauge.ghost_new() -> gh; HpGauge.ghost_step(gh, fill, back, frames) -> length (KH2 HP), frame | nil (no ghost):
--     on any HP change its length becomes max(HP before, HP now) and its clock restarts; it never drains (5.2; EXE
--     EXE). What the clock does (bright, steady, fading, gone) is the bake's ag 126 / 127. Another back = a new
--     gauge: no ghost. HpGauge.ghost_end(gh): its animation is over. HpGauge.ghost_reset(gh)
local Params
if include then
	Params = include("kh2sora/core/params.lua")
else
	Params = require("kh2sora.core.params")
end

local HpGauge = {}

local DEG, RING, PX = Params.hudHpDeg.value, Params.hudHpRing.value, Params.hudHpPx.value
local CAP, LOW = Params.hudHpCapKh2.value, Params.hudLowDiv.value

function HpGauge.span(h) return math.rad(DEG * math.max(0, math.min(h, RING))) end
function HpGauge.bar(h) return PX * math.max(0, h - RING) end

function HpGauge.layout(hp, max, hp_scale, out)
	hp, max, hp_scale = tonumber(hp) or 0, tonumber(max) or 0, tonumber(hp_scale) or 1
	if hp_scale <= 0 then hp_scale = 1 end
	local g = out or {}
	if max <= 0 then
		g.kh2max, g.back, g.fill, g.low = 0, 0, 0, false
		return g
	end
	g.kh2max = max / hp_scale
	g.back = math.min(g.kh2max, CAP)
	g.fill = math.max(0, math.min(1, hp / max)) * g.back
	g.low = hp > 0 and hp / hp_scale <= math.floor(g.kh2max / LOW)
	return g
end

function HpGauge.ghost_new() return {} end

function HpGauge.ghost_end(gh) gh.len, gh.t = nil, nil end

function HpGauge.ghost_reset(gh) gh.len, gh.t, gh.last, gh.back = nil, nil, nil, nil end

function HpGauge.ghost_step(gh, fill, back, frames)
	if gh.back ~= back then
		gh.len, gh.t, gh.last, gh.back = nil, nil, fill, back
	elseif fill ~= gh.last then
		gh.len, gh.t, gh.last = math.max(gh.last, fill), 0, fill
	elseif gh.len then
		gh.t = gh.t + (tonumber(frames) or 0)
	end
	return gh.len, gh.t
end

return HpGauge
