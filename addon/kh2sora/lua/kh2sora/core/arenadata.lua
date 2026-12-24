-- The glass platform's table (gen/arena.lua, builder/gmod/arenadata.py: KH2's own glass, made on this PC from the player's own copy; PC or PS2 disc,
-- each player his own). Pure: no GMod globals. Under GMod: include("kh2sora/core/arenadata.lua"); LuaJIT: require("kh2sora.core.arenadata").
-- Read with KH2Sora.GenLoad:when("kh2sora/gen/arena.lua", { mine = true, once = true }, fn): never the server's, it is only a picture.
--   ArenaData.entry(t, boss) -> E | nil, why     why = one plain log line: the fight stays on the normal map
--     E = { glass = material, r = cm, source, glow = { mat, r = cm, strength }, clouds = { { mat, solid, add, u, v, tris, n }, .. },
--       wall = { the same, solid and still: the tower below the glass } }   n = triangles
--     or, a room of layers (Data Axel's, builder/arena/roombake.py): E = { layers = { { mat, solid, add, u, v, tris, n, low = cm }, .. }, back = { r, g, b },
--       r = cm, source, fans = { mat, tris, n, at = { { x, up, z }, .. }, turn = rad a GFR } | nil }, in drawing order; no glass, no glow, no clouds.
--       low = its lowest place: over 0 = the ceiling. One bad number: nil, why; in the fans: no fans, and fansWhy = one plain line
--     A sky or a wall that does not read costs only itself ({}), and so does the glow (nil).
--   ArenaData.scale(E, ring) -> GMod units per cm of the glass: its rim OVER units past the ring, whose edge holds a fighter's middle
--                                                a room of layers: KH2's own size, whatever the ring is
--   ArenaData.mats(E) -> { material, .. }        every picture it needs, in the order they are drawn
--   ArenaData.uv(E, x, z, r) -> u, v             the glass (r nil) or the glow (r = E.glow.r) at a place in cm: x left, z forward
--   ArenaData.gmod(x, up, z) -> x, y, z          the room model's axes (cm; x LEFT, z forward) -> GMod's, not scaled. Not the fight's own space
--                                                (core/ring.lua): its x is right, so its x = -this x. Checked on the video frame: 0.92, mirrored 0.17
--   ArenaData.shift(layer, gfr) -> du, dv        how far a cloud picture has moved, 0 .. 1 (EXE: added each 1/60 s)
local Units
if include then Units = include("kh2sora/core/units.lua") else Units = require("kh2sora.core.units") end

local ArenaData = {}
ArenaData.OVER = 10 -- u, ours: KH2 holds Sora's body inside a wall 20 cm past its glass; ours holds his middle, so the glass is a little larger
ArenaData.VERT = 7 -- numbers a corner: x, up, z, u, v, light, alpha
ArenaData.ROOM_VERT = 9 -- of a room of layers: x, up, z, u, v, r, g, b (128 = the picture as it is), alpha

local function num(x, lo, hi) return type(x) == "number" and x == x and x >= lo and x <= hi end
local function layer(l)
	local t = type(l) == "table" and l.tris
	if type(t) ~= "table" or type(l.mat) ~= "string" or #t == 0 or #t % (3 * ArenaData.VERT) ~= 0 or not (num(l.u, -1, 1) and num(l.v, -1, 1)) then return nil end
	for k = 1, #t do
		local c = k % ArenaData.VERT -- 6 = light, 0 = alpha
		if not num(t[k], (c == 6 or c == 0) and 0 or -1e6, (c == 6 or c == 0) and 255 or 1e6) then return nil end
	end
	return { mat = l.mat, solid = l.solid == true, add = l.add == true, u = l.u, v = l.v, tris = t, n = #t / (3 * ArenaData.VERT) }
end

local function layers(t)
	local out = {}
	for i, l in ipairs(type(t) == "table" and t or {}) do
		out[i] = layer(l)
		if not out[i] then return {} end
	end
	return out
end

local function roomLayer(l)
	local w = ArenaData.ROOM_VERT
	local t = type(l) == "table" and l.tris
	if type(t) ~= "table" or type(l.mat) ~= "string" or #t == 0 or #t % (3 * w) ~= 0 or not (num(l.u, -1, 1) and num(l.v, -1, 1)) then return nil end
	local low = math.huge
	for k = 1, #t do
		local c = (k - 1) % w + 1
		if not num(t[k], c > 5 and 0 or -1e6, c > 5 and 255 or 1e6) then return nil end
		if c == 2 then low = math.min(low, t[k]) end
	end
	return { mat = l.mat, solid = l.solid == true, add = l.add == true, u = l.u, v = l.v, tris = t, n = #t / (3 * w), low = low }
end

local function fans(f)
	if type(f) ~= "table" or type(f.at) ~= "table" or #f.at == 0 or #f.at > 16 or not num(f.turn, -1, 1) then return nil end
	local l = roomLayer({ mat = f.mat, u = 0, v = 0, tris = f.tris })
	if not l then return nil end
	local at = {}
	for i, p in ipairs(f.at) do
		if type(p) ~= "table" or not (num(p[1], -1e5, 1e5) and num(p[2], -1e5, 1e5) and num(p[3], -1e5, 1e5)) then return nil end
		at[i] = { p[1], p[2], p[3] }
	end
	return { mat = l.mat, tris = l.tris, n = l.n, at = at, turn = f.turn }
end

local function room(e)
	local b, out = e.back, {}
	if type(e.layers) ~= "table" or #e.layers == 0 or type(b) ~= "table" or not num(e.r, 1, 1e5) then return nil end
	for i = 1, 3 do if not num(b[i], 0, 255) then return nil end end
	for i, l in ipairs(e.layers) do
		out[i] = roomLayer(l)
		if not out[i] then return nil end
	end
	local f = fans(e.fans)
	return { layers = out, back = { b[1], b[2], b[3] }, r = e.r, source = e.source, fans = f, fansWhy = e.fans ~= nil and not f and "the fans in this build are damaged (run Setup again): the room without them" or nil }
end

function ArenaData.entry(t, boss)
	if type(t) ~= "table" then return nil, "no glass platform in this build (run Setup again): the boss fight stays on the map" end
	if t.v ~= 1 then return nil, "the glass platform of this build is of another version (run Setup again): the boss fight stays on the map" end
	local e = t[boss]
	if type(e) == "table" and e.layers ~= nil then
		local got = room(e)
		if got then return got end
		return nil, "the room for " .. tostring(boss) .. " in this build is damaged (run Setup again): the boss fight stays on the map"
	end
	if type(e) ~= "table" or type(e.glass) ~= "string" or not num(e.r, 1, 1e5) then
		return nil, "no glass platform for " .. tostring(boss) .. " in this build: the boss fight stays on the map"
	end
	local g = e.glow
	g = type(g) == "table" and type(g.mat) == "string" and num(g.r, e.r, 1e5) and num(g.strength, 0, 4) and { mat = g.mat, r = g.r, strength = g.strength } or nil
	return { glass = e.glass, r = e.r, source = e.source, glow = g, clouds = layers(e.clouds), wall = layers(e.wall) }
end

function ArenaData.scale(e, ring) return e.layers and Units.khcm_to_u(1) or (ring + ArenaData.OVER) / e.r end
function ArenaData.mats(e)
	local out = {}
	if e.glass then out[1] = e.glass end
	if e.glow then out[#out + 1] = e.glow.mat end
	for _, l in ipairs(e.layers or e.clouds) do out[#out + 1] = l.mat end
	for _, l in ipairs(e.wall or {}) do out[#out + 1] = l.mat end
	if e.fans then out[#out + 1] = e.fans.mat end
	return out
end
function ArenaData.uv(e, x, z, r)
	local d = 2 * (r or e.r)
	return 0.5 + x / d, 0.5 + z / d
end
function ArenaData.gmod(x, up, z) return z, x, up end
function ArenaData.shift(l, gfr) return l.u * gfr % 1, l.v * gfr % 1 end

return ArenaData
