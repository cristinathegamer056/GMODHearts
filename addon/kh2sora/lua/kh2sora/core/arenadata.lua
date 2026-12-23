-- The glass platform's table (gen/arena.lua, builder/gmod/arenadata.py: KH2's own glass, made on this PC from the player's own copy; PC or PS2 disc,
-- each player his own). Pure: no GMod globals. Under GMod: include("kh2sora/core/arenadata.lua"); LuaJIT: require("kh2sora.core.arenadata").
-- Read with KH2Sora.GenLoad:when("kh2sora/gen/arena.lua", { mine = true, once = true }, fn): never the server's, it is only a picture.
--   ArenaData.entry(t, boss) -> E | nil, why     why = one plain log line: the fight stays on the normal map
--     E = { glass = material, r = cm, source, glow = { mat, r = cm, strength }, clouds = { { mat, solid, add, u, v, tris, n }, .. },
--       wall = { the same, solid and still: the tower below the glass } }   n = triangles
--     A sky or a wall that does not read costs only itself ({}), and so does the glow (nil).
--   ArenaData.scale(E, ring) -> GMod units per cm of the glass: its rim OVER units past the ring, whose edge holds a fighter's middle
--   ArenaData.uv(E, x, z, r) -> u, v             the glass (r nil) or the glow (r = E.glow.r) at a place in cm: x left, z forward
--   ArenaData.gmod(x, up, z) -> x, y, z          the room model's axes (cm; x LEFT, z forward) -> GMod's, not scaled. Not the fight's own space
--                                                (core/ring.lua): its x is right, so its x = -this x. Checked on the video frame: 0.92, mirrored 0.17
--   ArenaData.shift(layer, gfr) -> du, dv        how far a cloud picture has moved, 0 .. 1 (EXE: added each 1/60 s)
local ArenaData = {}
ArenaData.OVER = 10 -- u, ours: KH2 holds Sora's body inside a wall 20 cm past its glass; ours holds his middle, so the glass is a little larger
ArenaData.VERT = 7 -- numbers a corner: x, up, z, u, v, light, alpha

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

function ArenaData.entry(t, boss)
	if type(t) ~= "table" then return nil, "no glass platform in this build (run Setup again): the boss fight stays on the map" end
	if t.v ~= 1 then return nil, "the glass platform of this build is of another version (run Setup again): the boss fight stays on the map" end
	local e = t[boss]
	if type(e) ~= "table" or type(e.glass) ~= "string" or not num(e.r, 1, 1e5) then
		return nil, "no glass platform for " .. tostring(boss) .. " in this build: the boss fight stays on the map"
	end
	local g = e.glow
	g = type(g) == "table" and type(g.mat) == "string" and num(g.r, e.r, 1e5) and num(g.strength, 0, 4) and { mat = g.mat, r = g.r, strength = g.strength } or nil
	return { glass = e.glass, r = e.r, source = e.source, glow = g, clouds = layers(e.clouds), wall = layers(e.wall) }
end

function ArenaData.scale(e, ring) return (ring + ArenaData.OVER) / e.r end
function ArenaData.uv(e, x, z, r)
	local d = 2 * (r or e.r)
	return 0.5 + x / d, 0.5 + z / d
end
function ArenaData.gmod(x, up, z) return z, x, up end
function ArenaData.shift(l, gfr) return l.u * gfr % 1, l.v * gfr % 1 end

return ArenaData
