-- KH2's two target marks (s9): which is on, which goes. Pure. Under GMod: local LockMark = include("kh2sora/core/lockmark.lua").
-- The yellow one is on the auto target, the blue one on the locked target. A new target gets a new mark, its coming played again (EXE
-- EXE frees and makes the icon anew); a mark no longer wanted plays its going once, where its target is (from auto to lock: both at once).
--   LockMark.new() -> marks = { auto mark, lock mark }, mark = { kind, mode = nil | "on" | "off", ent, pos (the glue's), seq = HudSeq state }
--   LockMark.step(marks, kind, ent, dt)   kind = "auto" | "lock" | "none"
--   LockMark.over(mark) -> bool           asked after HudSeq.frame: its going is over
--   LockMark.reset(marks)                 nothing drawn, nothing goes
local HudSeq, Params
if include then
	HudSeq, Params = include("kh2sora/core/hudseq.lua"), include("kh2sora/core/params.lua")
else
	HudSeq, Params = require("kh2sora.core.hudseq"), require("kh2sora.core.params")
end
local AG = Params.hudMarkAg.value[1]
local LockMark = {}
LockMark.SCALE = 0.5 -- of the HUD's size (FOOTAGE: PS4, Story and Data Roxas: 66 px wide at 1080p at every distance, the art is 134; the yellow one 46 of 86)

function LockMark.new()
	local out = {}
	for i, k in ipairs({ "auto", "lock" }) do out[i] = { kind = k, seq = HudSeq.new(AG[k]) } end
	return out
end

local function play(m, mode)
	m.mode = mode
	HudSeq.restart(m.seq, AG[mode == "on" and m.kind or m.kind .. "_off"])
end

function LockMark.step(marks, kind, ent, dt)
	for _, m in ipairs(marks) do
		if ent ~= nil and kind == m.kind then
			if m.mode ~= "on" or m.ent ~= ent then
				m.ent = ent
				play(m, "on")
			else
				HudSeq.advance(m.seq, dt)
			end
		elseif m.mode == "on" then
			play(m, "off")
		elseif m.mode then
			HudSeq.advance(m.seq, dt)
		end
	end
end

function LockMark.over(m) return m.mode == "off" and m.seq.done == true end

function LockMark.reset(marks)
	for _, m in ipairs(marks) do m.mode, m.ent, m.pos = nil, nil, nil end
end

return LockMark
