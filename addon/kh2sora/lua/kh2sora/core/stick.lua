-- KH2's stick model: raw stick -> magnitude, direction, walk / run. Pure: no GMod globals.
-- Under GMod: local Stick = include("kh2sora/core/stick.lua").
--
-- KH2 (KH2 notes 1.1 / 15.1; EXE):
--   per axis: v = byte - 127.5; |v| <= 60 -> 0, else (|v| - 60) / 67.5 with the sign kept (a SQUARE dead zone);
--   mag = length of the two rescaled axes, clamped to 1;
--   mag 0 = no intent, (0, 0.8) = walk (prty WalkSpeed 2 cm/GFR), >= 0.8 = run (prty RunSpeed 8 cm/GFR). Two levels.
-- Because the dead zone is per axis the direction snaps to the camera axes: +-25.2 deg (atan(60 / 127.5)) at full
-- tilt on a round gate, after the PC pad layer below (our notes).
-- Dusklight (core/physics_ground.cpp stick_mag) applies the dead zone to the magnitude instead (radial): see
-- our notes.
--
-- PC pad layer (EXE Steam = EXE Epic; called by the XInput read EXE = Epic EXE
-- and by the other two pad reads EXE): a stick (x, y) = (short + 0.5) / 32767.5 is pushed out
-- along its own direction until max(|x|, |y|) equals its length sqrt(x^2 + y^2), each axis then clamped to -1..1, so
-- a round gate becomes a square (a full-tilt diagonal 0.707, 0.707 -> 1, 1). A length within 2/127 (0.015748) is
-- left as it is. Then byte = (int)(v * 127.5 + 127.5) per axis (EXE = Epic EXE; an axis under 0.2
-- gives 0x80, which KH2's dead zone 60 swallows anyway). Stick.square is the first part; the byte stays a float.
--
-- Input: x, y raw -1..1 as KH2Sora.Pad gives them (x = right, y = +1 for stick UP: the pad module already flips Y).
-- Stick.read squares them as above, then v = x * 127.5, i.e. byte = 127.5 + x * 127.5, kept as a float (no rounding
-- to whole bytes). Values outside -1..1 are clamped; NaN / nil = 0. The keyboard's digital stick (+-1 / 0, the walk
-- key 0.5 per axis) keeps its direction and its walk / run class through the square; KH2 PC's own keyboard path is
-- not traced (GUESS).
-- Output dir: radians, camera-relative, KH2 / Dusklight world-yaw convention atan2(x, z) with z = forward:
--   dir = atan2(rx, ry): 0 = stick up (camera forward), +pi/2 = right, -pi/2 = left, +-pi = back.
--   World yaw = cam_yaw + dir (the caller adds it). With mag == 0 dir is 0 and means nothing: KH2 keeps the facing
--   (EXE writes the facing as the intent with speed 0).
-- Params: GMod include() when present (it returns the module), else require() under the LuaJIT tests.
local Params
if include then
	Params = include("kh2sora/core/params.lua")
	assert(Params, "kh2sora: params.lua failed to load")
else
	Params = require("kh2sora.core.params")
end

local Stick = {}

local function num(v)
	if type(v) ~= "number" or v ~= v then
		return 0
	end
	return v
end

local function clamp1(v)
	if v > 1 then
		return 1
	elseif v < -1 then
		return -1
	end
	return v
end

-- Stick.square(x, y) -> x, y: KH2 PC's round-to-square stick map (EXE Steam / EXE Epic).
function Stick.square(x, y)
	x, y = num(x), num(y)
	local len = math.sqrt(x * x + y * y)
	local keep = Params.stickSquareKeep.value
	if len >= -keep and len <= keep then
		return x, y
	end
	local ax, ay = math.abs(x), math.abs(y)
	local k = math.abs(len / (ax < ay and y or x))
	return clamp1(k * x), clamp1(k * y)
end

local function axis(v)
	if type(v) ~= "number" or v ~= v then
		return 0
	end
	local c = Params.stickCenter.value
	local dz = Params.stickDeadZone.value
	local raw = v * c
	if raw > c then
		raw = c
	elseif raw < -c then
		raw = -c
	end
	local a = math.abs(raw)
	if a <= dz then
		return 0
	end
	local r = (a - dz) / (c - dz)
	return raw < 0 and -r or r
end

-- Walk / run from a rescaled magnitude (exposed for tests and callers that already have one).
function Stick.classify(mag)
	local moving = mag > 0
	local run = moving and mag >= Params.runStick.value
	return { walk = moving and not run, run = run }
end

-- Stick.read(x, y) -> { mag = 0..1, dir = rad, walk = bool, run = bool, rx = -1..1, ry = -1..1 }
function Stick.read(x, y)
	local sx, sy = Stick.square(x, y)
	local rx, ry = axis(sx), axis(sy)
	local mag = math.sqrt(rx * rx + ry * ry)
	if mag > 1 then
		mag = 1
	end
	local dir = 0
	if mag > 0 then
		dir = math.atan2(rx, ry)
	end
	local c = Stick.classify(mag)
	return { mag = mag, dir = dir, walk = c.walk, run = c.run, rx = rx, ry = ry }
end

-- KH2's intent speed for a read, cm/GFR: 0, prty WalkSpeed or prty RunSpeed (EXE).
function Stick.speed(s)
	if s.run then
		return Params.runSpeed.value
	elseif s.walk then
		return Params.walkSpeed.value
	end
	return 0
end

return Stick
