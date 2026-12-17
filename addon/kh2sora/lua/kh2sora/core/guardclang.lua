-- The Guard clang fallback (sndfix2; kh2sora_feature_guardclang). Pure: no GMod globals.
-- KH2's Reflect has no sound row of its own; its only sound is the Guard spark element 0xB = 00effect.bar system.11 =
-- se000 #108 (DATA sounds_recipe.json "effects", EXE; our notes).
-- cl_fx.lua plays it with the spark (needs kh2sora_feature_fx 1 and a usable gen/fx.lua). When cl_fx.lua will not,
-- cl_sound.lua plays the same row from its own BlockSeq watch, so the clang never depends on the fx data, and is never
-- played twice (cl_fx.lua plays it: the fallback stays silent).
--   GuardClang.ELEM = "sys11"   the gen/sounds.lua effects row (cl_fx.lua GUARD_ELEM)
--   GuardClang.SPARK_ELEM = "sys13"   the same for a spark-only deflect (cl_fx.lua SPARK_ELEM, SparkSeq; guesses2-ghidra 10)
--   GuardClang.step(prev, seq, dormant, feature, fx_plays) -> fire, keep   FxPick.guard_step's rule (a rise over the
--       value seen; first sight / dormant never fire), and fire only with the feature on and cl_fx.lua not playing it.
--       keep is always the value guard_step keeps, so turning fx off later plays no old block.
--   GuardClang.reflect_line(tbl) -> string   the once-per-load log line (without the "kh2sora: " prefix) for the Reflect:
--       its sound is the spark row sys11 (key or none).
local FxPick
if include then
	FxPick = include("kh2sora/core/fxpick.lua")
else
	FxPick = require("kh2sora.core.fxpick")
end

local GuardClang = {}
GuardClang.ELEM = "sys11"
GuardClang.SPARK_ELEM = "sys13"

function GuardClang.step(prev, seq, dormant, feature, fx_plays)
	local fire, keep = FxPick.guard_step(prev, seq, dormant)
	return (fire and feature and not fx_plays) and true or false, keep
end

function GuardClang.reflect_line(tbl)
	local key = type(tbl) == "table" and type(tbl.effects) == "table" and tbl.effects[GuardClang.ELEM] or nil
	local s = "SOUND reflect = guard spark " .. GuardClang.ELEM .. " key=" .. (key and tostring(key) or "none")
	if not (type(tbl) == "table" and type(tbl.motions) == "table" and tbl.motions.reflect) then
		s = s .. " (motion reflect not in this build: rebuild with Convert-Sora)"
	end
	return s
end

return GuardClang
