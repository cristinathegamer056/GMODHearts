-- The pad as Garry's Mod itself reads it, for a player without our kh2pad module (Steam Deck, Linux; the module is a Windows file). Pure: no GMod
-- globals. cl_pad.lua hands in input.GetAnalogValue / input.IsButtonDown and gives every reader the table the module gives.
--   EP.flat(st, axis, down, linux) -> 7 | 8      once a picture: the right stick's left / right axis (the other one is up / down)     EP.flat_now(st, linux) = without learning
--   EP.sample(axis, down, linux, flat) -> { lx, ly, rx, ry, l2, r2, buttons }   as KH2Sora.Pad.Read(); triggers 0 | 1
--   EP.trust(st, found, linux) -> bool, why, unsure     may this pad be read at all: found = the ConVar joy_xcontroller_found
--   EP.step(st, sample, busy, unsure) -> pad | nil, settings      nil until a pad has been touched; busy (menu, other window) = idle, and what is held then waits
--     unsure (Linux: the game does not call it an Xbox pad) = only a real button counts as touched: an axis of a wheel or a throttle rests at its end
--   EP.lost(st)     EP.takes(code) = our game takes this button's bind     EP.is_pad(code)
--   EP.mouse_view(p, y, mx, my, m_yaw, m_pitch) -> pitch, yaw              the view angles after the mouse alone
-- Sources: button numbers = wiki.facepunch.com/gmod/Enums/KEY (KEY_XBUTTON_*); axes = Enums/ANALOG and Valve's public
-- source-sdk-2013 public/inputsystem/InputEnums.h (R and U change places on Linux). Stick clicks on Linux: Valve's own
-- cfg/360controller-linux.cfg ("STICK1" = "Right Stick Down"); not seen on a Deck by us. The Windows numbers, axes and signs: seen live in the 64-bit game
-- with a made-up XInput pad (2026-12-26, our notes).
local bit = bit or require("bit") -- luacheck: ignore
local band, bor, bnot = bit.band, bit.bor, bit.bnot

local EP = {}

local BUTTONS = { -- number -> cl_pad.lua Pad.BTN
	[114] = 0x0001, [115] = 0x0002, [116] = 0x0004, [117] = 0x0008, -- A B X Y
	[118] = 0x0010, [119] = 0x0020, [120] = 0x0200, -- LB RB View (Menu, START below, is the engine's own: it opens and closes its menu with it, bound or not)
	[122] = 0x0040, [123] = 0x0080, -- left / right stick click
	[146] = 0x1000, [147] = 0x8000, [148] = 0x2000, [149] = 0x4000, -- D-pad up right down left
}
local L3, R3 = 0x0040, 0x0080
local START, LT, RT = 121, 154, 155
local FIRST, LAST = 114, 161
local MAX = 32767
-- Windows: what the engine has taken off a stick before we see it (XInput's own dead zones, the rest stretched to 1; measured live with a made-up pad: 0.5 gave
-- 0.342 left, 0.320 right). Put back, so that KH2's dead zone and walk begin at the same tilt as with our module. Linux: not known, taken as it comes
local GONE_L, GONE_R = 7849 / MAX, 8689 / MAX
local REST = 0.1 -- a stick this near its middle is at rest (GUESS; KH2's own dead zone is far wider)
local TOUCH = 0.5 -- a stick this far out = somebody plays with it (GUESS)
local REAL = 0xF03F -- A B X Y, the shoulders, the D-pad
local L2_BIT, R2_BIT = 0x10000, 0x20000 -- the triggers among the held buttons (as in the live file)

local function axis(v, gone)
	if type(v) ~= "number" or v ~= v then return 0 end
	v = math.max(-1, math.min(1, v / MAX))
	if gone then return v == 0 and 0 or (v > 0 and 1 or -1) * (gone + math.abs(v) * (1 - gone)) end
	return math.abs(v) < REST and 0 or v
end

-- On Linux only Valve's header says which it is. The game's own keys of that stick (156 / 157 S2_RIGHT / S2_LEFT, 158 / 159 S2_DOWN / S2_UP) should tell as
-- well, when it is pushed one way only: the axis that is out belongs to them (so on Windows; not seen on Linux). Believed after LEARN pictures in a row
local LEARN = 5
function EP.flat_now(st, linux) return not linux and 8 or st.flat or 7 end
function EP.flat(st, get, down, linux)
	if not linux then return 8 end
	local says
	local lr, ud = down(156) or down(157), down(158) or down(159)
	if lr ~= ud then
		local a7, a8 = math.abs(axis(get(7))), math.abs(axis(get(8)))
		if a7 > TOUCH and a8 == 0 then says = lr and 7 or 8 elseif a8 > TOUCH and a7 == 0 then says = lr and 8 or 7 end
	end
	st.votes = says and (says == st.says and st.votes + 1 or 1) or 0
	st.says = says
	if st.votes >= LEARN then st.flat = says end
	return EP.flat_now(st, linux)
end

function EP.sample(get, down, linux, flat)
	local b = 0
	for code, bits in pairs(BUTTONS) do
		if down(code) then
			if linux and bits == L3 then bits = R3 elseif linux and bits == R3 then bits = L3 end
			b = bor(b, bits)
		end
	end
	flat = flat or linux and 7 or 8
	local l, r = not linux and GONE_L or nil, not linux and GONE_R or nil
	return { lx = axis(get(4), l), ly = 0 - axis(get(5), l), rx = axis(get(flat), r), ry = 0 - axis(get(15 - flat), r),
		l2 = down(LT) and 1 or 0, r2 = down(RT) and 1 or 0, buttons = b }
end

function EP.new() return { seen = false, latch = 0, had = false, chord = 0, view = false, votes = 0 } end

function EP.trust(st, found, linux)
	if found == "1" then st.had = true return true, "Xbox-type pad", false end
	if linux and not st.had then return true, "Linux: from its first button on", true end
	return false, st.had and "the pad went away" or "no Xbox-type pad (joy_xcontroller_found=" .. tostring(found) .. ")"
end

function EP.lost(st) st.seen, st.latch, st.chord = false, 0, 0 end

-- L1 held + View pressed = the settings (decided, 2026-12-26: Garry's Mod keeps the Menu button). settings = true once per press; from then on nobody else sees
-- the two until each is let go: no spell list, no item menu, and nothing a page would close by
local L1, VIEW = 0x0010, 0x0200
local function chord(st, b, held)
	local view = band(held, VIEW) ~= 0
	local on = view and not st.view and band(b, VIEW) ~= 0 and band(held, L1) ~= 0 and band(st.latch, L1) == 0
	st.view = view
	st.chord = on and bor(L1, VIEW) or band(st.chord, held)
	return band(b, bnot(st.chord)), on
end

function EP.step(st, s, busy, unsure)
	local held = bor(s.buttons, s.l2 > 0 and L2_BIT or 0, s.r2 > 0 and R2_BIT or 0)
	st.latch = busy and held or band(st.latch, held)
	if not st.seen then
		if busy or unsure and band(held, REAL) == 0 or held == 0 and math.max(math.abs(s.lx), math.abs(s.ly), math.abs(s.rx), math.abs(s.ry)) < TOUCH then return nil end
		st.seen = true
	end
	if busy then
		st.view = band(held, VIEW) ~= 0
		return { lx = 0, ly = 0, rx = 0, ry = 0, l2 = 0, r2 = 0, buttons = 0 }, false
	end
	local b, settings = chord(st, band(s.buttons, bnot(st.latch)), held)
	if st.latch == 0 and b == s.buttons then return s, settings end
	return { lx = s.lx, ly = s.ly, rx = s.rx, ry = s.ry, l2 = band(st.latch, L2_BIT) ~= 0 and 0 or s.l2, r2 = band(st.latch, R2_BIT) ~= 0 and 0 or s.r2,
		buttons = b }, settings
end

function EP.is_pad(code) return type(code) == "number" and code >= FIRST and code <= LAST end
function EP.takes(code) return EP.is_pad(code) and code ~= START end -- START stays Garry's Mod's menu

-- source-sdk-2013 in_mouse.cpp ApplyMouse: yaw -= m_yaw * x, pitch += m_pitch * y, pitch within cl_pitchup / cl_pitchdown (89)
function EP.mouse_view(p, y, mx, my, m_yaw, m_pitch)
	return math.max(-89, math.min(89, p + m_pitch * my)), y - m_yaw * mx
end

-- what the game really gives, for a player to send us: down = number/its name/its bind
function EP.raw_line(get, down, name, bind)
	local a, d = {}, {}
	for i = 4, 9 do
		local v = get(i)
		a[#a + 1] = type(v) == "number" and string.format("%d", v) or "?"
	end
	for c = FIRST, LAST do
		if down(c) then d[#d + 1] = c .. "/" .. tostring(name(c) or "?") .. "/" .. tostring(bind(c) or "-") end
	end
	return "axes=" .. table.concat(a, ",") .. " down=" .. (#d > 0 and table.concat(d, ",") or "none")
end

return EP
