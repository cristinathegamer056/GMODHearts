-- KH2's two reaction commands with which Sora gets onto the tram of Tram Common (D-TOWN-22): "Jump" at its ends, and out of the air "Jump on". Pure: no GMod globals.
-- Under GMod: local Leap = include("kh2sora/core/leap.lua"). The rules: where they are offered, what they do; core/loco.lua has the modes leap / leapon, sh_towntram.lua the tram.
--   Leap.offer(t, p, x, y, z) -> 1 | 2 | nil         which one is offered to who stands (his feet) there: t = the ground table's `tram`, p = its place (core/towntram.lua Tram.pose), all in the
--                                                     area, u. The second goes first: the first one cannot be used in the air, where alone the second is reached (EXE)
--   Leap.go(t, p, back, x, y, kind) -> { kind, x, y, speed }    the jump: x, y = the way it goes in the area (length 1), speed in cm a GFR ; back = its place a moment ago
--   Leap.usable(mode, gfr, kind) -> bool | nil       in the first jump's own motion: the second from GFR 8, nothing else ; nil = he is in none: the ordinary rule decides
--   Leap.KINDS[kind] = { mode, high, off, turn, move, text }      Leap.MODES[mode] = kind
-- KH2 (DATA F_TT000.mdlx, its script's trigger 11, L77 / L464 / L230; F_TT000.mset 252 AX70, 253 AX71; 03system cmd 437, 438, 623):
--   he turns to its middle at once and jumps there, `high` cm up. How fast: from behind (it drives away from him) 20 cm a GFR; else the first jump 10, the second so that he would be there
--   when a jump of 220 cm is at its top. The air slows him as in every jump (EXE): he gets about two thirds of the way by then
--   5 GFR before the top he falls as after any jump (EXE) and moves freely again
--   Where: his own body's egg (P_EX100.mdlx row type 1, the same in every form but Anti) meets the place's (EXE)
--   Who: Sora, Roxas and every Drive Form (00objentry; EXE); Anti sees it dark and cannot (EXE). The first only from the ground (cmd flag bit 1, EXE)
local Leap = {}
local CM = 1 / 2.54 -- core/units.lua

Leap.KINDS = {
	{ mode = "leap", text = "Jump", high = 220, off = 4, turn = { 4, 45 }, move = 8, near = 10, away = 20 }, -- off: GFR on the ground ; turn: { GFR, degrees a GFR } ; move: from this GFR the stick steers (range 41)
	{ mode = "leapon", text = "Jump on", high = 300, off = 0, turn = { 2, 180 }, away = 20 },
}
Leap.MODES = { leap = 1, leapon = 2 }
Leap.CHAIN = 8 -- GFR of the first: the second may follow (its range 26)
Leap.ANTI = 6 -- core/forms.lua
local AIM = 220 -- cm: the script asks for this jump's time, for both
local GRAVITY = 0.40816327929496765 -- core/params.lua `gravity` (EXE)
local ACROSS, HIGH, MIDDLE = 35 * CM, 55 * CM, 85 * CM -- his egg

local sqrt, abs = math.sqrt, math.abs

function Leap.check(t) -- the table's half of it (nil: a build without, or a damaged one: then nothing is offered)
	if type(t.react) ~= "table" or type(t.aim) ~= "table" or #t.react == 0 or #t.react > 32 then return false end
	local function number(v) return type(v) == "number" and v == v and abs(v) <= 2000 end
	if not number(t.aim[1]) or not number(t.aim[2]) then return false end
	for _, r in ipairs(t.react) do
		if type(r) ~= "table" or not Leap.KINDS[r[1]] then return false end
		for i = 2, 6 do if not number(r[i]) then return false end end
		if r[5] <= 0 or r[6] <= 0 then return false end
	end
	return true
end

function Leap.offer(t, p, x, y, z)
	local dx, dy, best = x - p[1], y - p[2], nil
	local lx, ly, lz = p.c * dx + p.s * dy, p.c * dy - p.s * dx, z - p[3] + MIDDLE
	for _, r in ipairs(t.react) do
		local a, b = r[5] + ACROSS, r[6] + HIGH
		if ((lx - r[2]) ^ 2 + (ly - r[3]) ^ 2) / (a * a) + (lz - r[4]) ^ 2 / (b * b) < 1 and r[1] > (best or 0) then best = r[1] end
	end
	return best
end

function Leap.go(t, p, back, x, y, kind)
	local k = Leap.KINDS[kind]
	local ax, ay = p[1] + p.c * t.aim[1] - p.s * t.aim[2] - x, p[2] + p.s * t.aim[1] + p.c * t.aim[2] - y
	local d = sqrt(ax * ax + ay * ay)
	if d < 1e-3 then ax, ay, d = p.c, p.s, 1 end
	local speed = k.near or d / CM / sqrt(2 * AIM / GRAVITY)
	if (p[1] - back[1]) * (p[1] - x) + (p[2] - back[2]) * (p[2] - y) > 0 then speed = k.away end
	return { kind = kind, x = ax / d, y = ay / d, speed = speed }
end

function Leap.usable(mode, gfr, kind)
	if not Leap.MODES[mode] then return nil end
	return mode == "leap" and kind == 2 and gfr >= Leap.CHAIN
end

return Leap
