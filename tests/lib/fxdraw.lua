-- For builder/tests/test_gmod_fxsteady.py: draws one packed element with the addon's own code and hands the corners back.
--   luajit fxdraw.lua <addon lua dir> <payload file> <out file> <speed> <smooth 0|1> <yaw:pitch> ..
-- out: per camera, frame, batch: n x 3 floats, GMod units. speed: the owner flies along +x, that many units a recorded frame (he has flown for 80).
-- smooth 1: stdout = one line per frame with a triangle that leaves its place though KH2 keeps one there ("torn <frame> <batch> <triangle> <cm>")
local dir, file, out, speed, smooth = arg[1], arg[2], arg[3], tonumber(arg[4]), arg[5] == "1"
package.path = dir .. "/?.lua;" .. package.path
local ffi = require("ffi")
local FxPack, FX, FxFlow = require("kh2sora.core.fxpack"), require("kh2sora.core.fxplay"), require("kh2sora.core.fxflow")
local f = assert(io.open(file, "rb"))
local E = assert(FxPack.decode(f:read("*a")))
f:close()

if smooth then
	local byte = string.byte
	local function i16(a, b) local v = a + b * 256 return v >= 32768 and v - 65536 or v end
	local function mid(p, t)
		local x, y, z = 0, 0, 0
		for v = 0, 2 do
			local a, b, c, d, e, g = byte(p, (t * 3 + v) * 10 + 1, (t * 3 + v) * 10 + 6)
			x, y, z = x + i16(a, b) / 3, y + i16(c, d) / 3, z + i16(e, g) / 3
		end
		return x, y, z
	end
	local function here(fr) -- every triangle of a frame by its picture and place
		local set = {}
		for _, b in ipairs(fr and fr.batches or {}) do
			local s = set[b.tex or 0] or {}
			set[b.tex or 0] = s
			for t = 0, b.n / 3 - 1 do s[b.p:sub(t * 30 + 1, t * 30 + 30)] = true end
		end
		return set
	end
	FxFlow.build(E)
	for i = 1, #E.frames - 1 do
		local next1, next2 = here(E.frames[i + 1]), here(E.frames[i + 2])
		for j, b in ipairs(E.frames[i].batches) do
			for t = 0, b.tk and b.n / 3 - 1 or -1 do
				local cls = (type(b.tk) == "number" and b.tk or byte(b.tk, t + 1)) % 4 -- where its place runs to (core/fxflow.lua)
				if cls > 0 then
					local p, to = b.n1p, b.j1
					if cls == 1 then p, to = b.n2p, b.j2 end
					local g = type(to) == "string" and byte(to, t * 2 + 1) + byte(to, t * 2 + 2) * 256 or t + to
					local x, y, z = mid(b.p, t)
					local X, Y, Z = mid(p, g)
					local d = math.sqrt((X - x) ^ 2 + (Y - y) ^ 2 + (Z - z) ^ 2) * b.q[1]
					local stays = ((cls == 1 and next2 or next1)[b.tex or 0] or {})[b.p:sub(t * 30 + 1, t * 30 + 30)]
					if d > 25 and stays then print("torn", i - 1, j, t, d) break end
				end
			end
		end
	end
	return
end

local o = assert(io.open(out, "wb"))
for c = 6, #arg do
	local yaw, pitch = arg[c]:match("(.*):(.*)")
	yaw, pitch = math.rad(yaw), math.rad(pitch)
	local R = { x = math.sin(yaw), y = -math.cos(yaw), z = 0 }
	local U = { x = math.sin(pitch) * math.cos(yaw), y = math.sin(pitch) * math.sin(yaw), z = math.cos(pitch) }
	for i, fr in ipairs(E.frames) do
		local inst, row = { e = E }, nil
		for k = -80, 0 do
			row = { pos = { x = k * speed, y = 0, z = 0 }, yaw = 0, alpha = 1, u = 0, hz = 60, t = 10 + k / 60, inst = inst, frame = i - 1 }
			if E.aged then FX.trace(row) end
		end
		for _, b in ipairs(fr.batches) do
			local buf, a = {}, ffi.new("float[?]", b.n * 3)
			FX.draw_batch(buf, b, row, R, U, false)
			for v = 0, b.n - 1 do for k = 0, 2 do a[v * 3 + k] = buf[v * 9 + 1 + k] end end
			o:write(ffi.string(a, b.n * 12))
		end
	end
end
o:close()
