-- PS2 sound-effect variations (PS2 plan Task 11 follow-up): a sound whose PS2 render draws from the driver's random
-- generator is baked as several takes; the sounds table (mined/kh2_sounds.kh.json) lists the extra takes as
-- "variants" = { "<dir>/<NNN>_v1.wav", ... } beside "file" (take 0). Each play picks one take uniformly, so it varies
-- in GMod as it does on the PS2. Entries without "variants" (every PC sound, every PS2 sound that never draws) give
-- "file" without touching the random source, so a PC build plays exactly as before.
-- Pure: no GMod globals. Under GMod: local SndVariant = include("kh2sora/core/sndvariant.lua").
-- Under LuaJIT tests: require("kh2sora.core.sndvariant").
local SndVariant = {}

-- number of takes of a table entry (1 + #variants), 0 for nil
function SndVariant.count(entry)
	if entry == nil then return 0 end
	local v = entry.variants
	return 1 + (type(v) == "table" and #v or 0)
end

-- the file to play: entry.file or one of entry.variants, picked by rand(n) -> 1..n (default math.random).
-- rand is only called when the entry has variants; an out-of-range value falls back to entry.file.
function SndVariant.pick(entry, rand)
	if entry == nil then return nil end
	local n = SndVariant.count(entry)
	if n <= 1 then return entry.file end
	local k = (rand or math.random)(n)
	if type(k) ~= "number" or k < 2 or k > n or k ~= math.floor(k) then return entry.file end
	return entry.variants[k - 1]
end

return SndVariant
