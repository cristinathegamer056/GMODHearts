-- L1 + a face button = KH2's shortcut menu (magic task 9). Pure. Under GMod: local Shortcut = include("kh2sora/core/shortcut.lua").
-- Slots: 1 Triangle, 2 Square, 3 Cross, 4 Circle (the order of kh2sora_magic_shortcuts; GUESS: Kairi's order). The same bits on an
-- Xbox pad (Y, X, A, B; cl_pad.lua). L1 is free with the Keyblade out; with a gun it reloads (cl_input.lua).
--   Shortcut.route(st) -> slot | nil, consumed      st = { l1, face = "tri" | "sq" | "x" | "o" | nil, fresh, keyblade, gun_out,
--       feature = kh2sora_feature_magic, picker_open = stage 1's Drive picker, duel_top = a duel slot shows (changes nothing) }
--       consumed = nothing else may see this button
--   Shortcut.new() -> L ; Shortcut.step(L, held, lp, st, real) -> slot | nil, strip
--       once per command: held = the pad's (or the live file's) buttons, lp = its short presses, real = not a scratch command (those
--       change nothing). st without l1 / face / fresh. strip = the face buttons to hide from everything else: those pressed while L1 was
--       held, each until it is let go (L1 let go first must not turn a spell into a jump). One held before L1 goes on as it was.
local band, bor, bnot = bit.band, bit.bor, bit.bnot

local Shortcut = {}

local L1 = 0x0010 -- cl_pad.lua Pad.BTN.L1
local BITS = { 0x0008, 0x0004, 0x0001, 0x0002 } -- Triangle, Square, Cross, Circle
local FACE = { "tri", "sq", "x", "o" }
local SLOT = { tri = 1, sq = 2, x = 3, o = 4 }
local FACES = 0x000F

function Shortcut.route(st)
	local slot = st.face and SLOT[st.face]
	if not (slot and st.fresh and st.l1 and st.feature and st.keyblade) or st.gun_out or st.picker_open then return nil, false end
	return slot, true
end

function Shortcut.new() return { last = 0, strip = 0 } end

local ask = {}
function Shortcut.step(L, held, lp, st, real)
	local strip, slot = band(L.strip, held), nil
	local new = band(bor(band(held, bnot(L.last)), lp), FACES)
	if new ~= 0 then
		ask.l1, ask.fresh = band(bor(held, lp), L1) ~= 0, true
		ask.keyblade, ask.gun_out, ask.feature, ask.picker_open = st.keyblade, st.gun_out, st.feature, st.picker_open
		for i, b in ipairs(BITS) do
			if band(new, b) ~= 0 then
				ask.face = FACE[i]
				local n, consumed = Shortcut.route(ask)
				slot = slot or n
				if consumed then strip = bor(strip, b) end
			end
		end
	end
	if not real then return nil, strip end
	L.last, L.strip = held, band(strip, held)
	return slot, strip
end

return Shortcut
