-- KH2 voice pick and priority per Sora (sound plan Task 4). Pure: no GMod globals.
-- Under GMod: local SndVoice = include("kh2sora/core/sndvoice.lua").
-- Under LuaJIT tests: require("kh2sora.core.sndvoice").
--
-- Pick: EXE (our notes R§2.2): weighted by each choice's weight; all weights zero = equal
-- shares; a silent choice (key false) plays nothing. Rows 4 / 5 are all weight 0, so every trigger plays a uniform pick.
-- No chance roll, no cooldown, no no-repeat rule (Dusklight's own, not KH2: the same clip may repeat).
-- Priority: EXE (accept if free slot or storedPri <= newPri) / EXE (per-frame start/stop).
-- A bark still playing keeps the line unless the new row's priority is at least as high. A win replaces the old bark.
-- "Playing" lasts files[key].dur seconds (the longest take for PS2 variants).
-- The final file of a key comes from SndVariant.pick(files[key]), in the glue, not here.
--
-- API
--   SndVoice.new() -> state
--   SndVoice.play(state, row, sounds, now, rand) -> key or nil
--     row = sounds.vtbl[n] = { pri, choices = { { key | false, w }, ... } }; sounds = { files = { [key] = { dur } } };
--     now in seconds; rand(n) -> 1..n (default math.random). nil: silent choice, lower priority than the playing bark,
--     or a bad row / unknown key. A nil leaves the state unchanged.
local SndVoice = {}

function SndVoice.new()
	return { busy_until = 0, pri = 0 }
end

-- Index of the picked choice, or nil for an empty row.
local function pick(choices, rand)
	local n = #choices
	if n == 0 then return nil end
	local total = 0
	for i = 1, n do total = total + math.max(choices[i][2] or 0, 0) end
	if total <= 0 then return rand(n) end -- all zero: equal shares
	local r = rand(total)
	local acc = 0
	for i = 1, n do
		acc = acc + math.max(choices[i][2] or 0, 0)
		if r <= acc then return i end
	end
	return n
end

function SndVoice.play(state, row, sounds, now, rand)
	if not row or not row.choices then return nil end
	local i = pick(row.choices, rand or math.random)
	local c = i and row.choices[i]
	local key = c and c[1]
	if not key then return nil end -- silent choice
	local f = sounds and sounds.files and sounds.files[key]
	if not f then return nil end
	local pri = row.pri or 0
	-- EXE (accept if free slot or storedPri <= newPri) / EXE (per-frame start/stop)
	if now < state.busy_until and pri < state.pri then return nil end
	state.busy_until = now + (f.dur or 0)
	state.pri = pri
	return key
end

return SndVoice
