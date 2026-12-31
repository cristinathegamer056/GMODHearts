-- The glass platform's table (gen/arena.lua, builder/gmod/arenadata.py: KH2's own glass, made on this PC from the player's own copy; PC or PS2 disc,
-- each player his own). Pure: no GMod globals. Under GMod: include("kh2sora/core/arenadata.lua"); LuaJIT: require("kh2sora.core.arenadata").
-- Read with KH2Sora.GenLoad:when("kh2sora/gen/arena.lua", { mine = true, once = true }, fn): never the server's, it is only a picture.
--   ArenaData.file(boss) -> rel                  the table his room is in: gen/arena.lua for Roxas and Axel; a large one has a file of its own (OWN), so nobody else's fight loads it
--   ArenaData.entry(t, boss) -> E | nil, why     why = one plain log line: the fight stays on the normal map
--     E = { glass = material, r = cm, source, glow = { mat, r = cm, strength }, clouds = { { mat, solid, add, u, v, tris, n }, .. },
--       wall = { the same, solid and still: the tower below the glass } }   n = triangles
--     or, a room of layers (Data Axel's, builder/arena/roombake.py): E = { layers = { { mat, solid, add, u, v, tris, n, low = cm }, .. }, back = { r, g, b },
--       r = cm, source, fans = { mat, tris, n, at = { { x, up, z }, .. }, turn = rad a GFR } | nil }, in drawing order; no glass, no glow, no clouds.
--       low = its lowest place: over 0 = the ceiling. One bad number: nil, why; in the fans: no fans, and fansWhy = one plain line
--     .. or a land with a sky (Sephiroth's, builder/arena/depthsbake.py): such a room with land = true, in each layer part = "sky" | "far" | "floor" | "near" and shade (shadows lie on it), and
--       cogs = { mat, tris, n, at = { { at = { x, up, z }, size, turn }, .. } } | nil, light = { colours = { { r, g, b, dark }, .. }, faces = { { number from 0, x, y, z, .. }, .. } } | nil
--       (GMod's axes, cm: core/townsky.lua faces); lacks = one plain line for each of the two that does not read
--     .. and those of Saix, Xaldin, Xigbar and Larxene (builder/arena/<boss>room.py): lands too, with places, moon, scope, dragon, haze as they are in the table (cm: left, up, ahead), where the
--       room has them and every number of them is one. Xigbar's has shapes = { [n] = { n, name, layers } }, 0 = the plain floor: the parts "floor" and "near" that are there only in that shape,
--       in the room's own layers there is no floor then. A damaged shape: a line in lacks, the others stay; the plain one: nil, why. story = { its layers, all "near" }: the bridges of his two scenes (D-BOSS-683) | nil. The walls of a room: core/ring.lua plans, the server's
--     bodies = camera.bodies of the table: what stands there and holds the camera (core/ring.lua Ring.bodies)
--     mesh = the camera's own walls, face by face (Xigbar's; core/ring.lua Ring.faces), a shape's own in shapes[n].mesh; damaged or an older build: nil, then the line of the room holds the camera
--     A layer of things that KH2 lets one see Sora through (Larxene's pillars) has spots = { { left, ahead, low, high }, .. } in cm, one for each thing in it; nil = none, or damaged
--     A layer that does KH2's glow has shine = true, Roxas' glass and tower together E.shine (builder/arena/shine.py; D-BOSS-478)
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

local OWN = { sephiroth = true, saix = true, xaldin = true, xigbar = true, larxene = true } -- (builder/gmod/arenadata.py OWN)
function ArenaData.file(boss) return OWN[boss] and "kh2sora/gen/arena_" .. boss .. ".lua" or "kh2sora/gen/arena.lua" end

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

local function spots(t)
	if type(t) ~= "table" or #t == 0 or #t > 16 then return nil end
	local out = {}
	for i, s in ipairs(t) do
		if type(s) ~= "table" then return nil end
		for k = 1, 4 do if not num(s[k], -1e5, 1e5) then return nil end end
		if s[3] > s[4] then return nil end
		out[i] = { s[1], s[2], s[3], s[4] }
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
	return { mat = l.mat, solid = l.solid == true, add = l.add == true, u = l.u, v = l.v, tris = t, n = #t / (3 * w), low = low, part = l.part, shade = l.shade == true or nil, spots = spots(l.spots), shine = l.shine == true or nil }
end

local PARTS = { sky = true, far = true, floor = true, near = true }
local function place(p) return type(p) == "table" and num(p[1], -1e6, 1e6) and num(p[2], -1e6, 1e6) and num(p[3], -1e6, 1e6) end
local function cogs(c)
	if type(c) ~= "table" or type(c.at) ~= "table" or #c.at == 0 or #c.at > 16 then return nil end
	local l = roomLayer({ mat = c.mat, u = 0, v = 0, tris = c.tris })
	if not l then return nil end
	local at = {}
	for i, p in ipairs(c.at) do
		if type(p) ~= "table" or not (place(p.at) and num(p.size, 1e-3, 1e3) and num(p.turn, -1, 1)) then return nil end
		at[i] = { at = { p.at[1], p.at[2], p.at[3] }, size = p.size, turn = p.turn }
	end
	return { mat = l.mat, tris = l.tris, n = l.n, at = at }
end
local function light(t)
	if type(t) ~= "table" or type(t.colours) ~= "table" or type(t.faces) ~= "table" or #t.colours == 0 then return nil end
	local out = { colours = {}, faces = {} }
	for i, c in ipairs(t.colours) do
		for k = 1, 4 do if type(c) ~= "table" or not num(c[k], 0, 255) then return nil end end
		out.colours[i] = { c[1], c[2], c[3], c[4] }
	end
	for i, f in ipairs(t.faces) do
		if type(f) ~= "table" or (#f ~= 10 and #f ~= 13) or not num(f[1], 0, #out.colours - 1) then return nil end
		local g = { f[1] }
		for k = 2, #f, 3 do
			if not place({ f[k], f[k + 1], f[k + 2] }) then return nil end
			g[k], g[k + 1], g[k + 2] = ArenaData.gmod(f[k], f[k + 1], f[k + 2])
		end
		out.faces[i] = g
	end
	return out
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

local MORE = { "places", "moon", "scope", "dragon", "haze", "mesh" }
local function sound(t, deep) -- are all numbers in it numbers?
	if type(t) == "number" then return num(t, -1e7, 1e7) end
	if type(t) ~= "table" then return type(t) == "string" end
	if deep > 4 then return false end
	for _, v in pairs(t) do if not sound(v, deep + 1) then return false end end
	return true
end
local AT_FLOOR = { floor = true, near = true }
local function story(list) -- | nil: damaged
	local out = {}
	for i, l in ipairs(list) do
		out[i] = roomLayer(l)
		if not out[i] or out[i].part ~= "near" then return nil end
	end
	return out[1] and out or nil
end
local function shapes(list, lacks) -- nil: not even the plain floor
	local out = {}
	for _, s in ipairs(type(list) == "table" and list or {}) do
		local got, floor = {}, false
		local good = type(s) == "table" and num(s.n, 0, 63) and s.n % 1 == 0 and type(s.layers) == "table"
		for i, l in ipairs(good and s.layers or {}) do
			got[i] = roomLayer(l)
			if not got[i] or not AT_FLOOR[got[i].part] then good = false break end
			floor = floor or got[i].part == "floor"
		end
		if good and floor then out[s.n] = { n = s.n, name = tostring(s.name), layers = got, mesh = type(s.mesh) == "table" and sound(s.mesh, 1) and s.mesh or nil,
			floor = type(s.floor) == "table" and sound(s.floor, 1) and s.floor or nil }
		else lacks[#lacks + 1] = "the shape " .. tostring(type(s) == "table" and s.name) .. " of this room is damaged in this build (run Setup again): it looks like the plain floor" end
	end
	return out[0] and out or nil
end

local function room(e)
	local b, out = e.back, {}
	if type(e.layers) ~= "table" or #e.layers == 0 or type(b) ~= "table" or not num(e.r, 1, 1e5) then return nil end
	for i = 1, 3 do if not num(b[i], 0, 255) then return nil end end
	for i, l in ipairs(e.layers) do
		out[i] = roomLayer(l)
		if not out[i] or (out[i].part ~= nil) ~= (out[1].part ~= nil) or out[i].part ~= nil and not PARTS[out[i].part] then return nil end
	end
	if out[1].part then
		local c, l, lacks = cogs(e.cogs), light(e.light), {}
		if e.cogs ~= nil and not c then lacks[#lacks + 1] = "the cogs of the castle in this build are damaged (run Setup again): the room without them" end
		if e.light ~= nil and not l then lacks[#lacks + 1] = "the light for the figures in this build is damaged (run Setup again): they are drawn as their pictures are" end
		local got = { land = true, layers = out, back = { b[1], b[2], b[3] }, r = e.r, source = e.source, cogs = c, light = l, lacks = lacks }
		if e.shapes ~= nil then
			got.shapes = shapes(e.shapes, lacks)
			if not got.shapes then return nil end
		end
		if type(e.story) == "table" then
			got.story = story(e.story)
			if not got.story then lacks[#lacks + 1] = "the bridges of this room are damaged in this build (run Setup again): its scenes are without them" end
		end
		for _, k in ipairs(MORE) do if type(e[k]) == "table" and sound(e[k], 1) then got[k] = e[k] end end
		local c = type(e.camera) == "table" and e.camera.bodies
		if type(c) == "table" and sound(c, 1) then got.bodies = c end
		return got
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
	return { glass = e.glass, r = e.r, source = e.source, glow = g, clouds = layers(e.clouds), wall = layers(e.wall), shine = e.shine == true or nil }
end

function ArenaData.scale(e, ring) return e.layers and Units.khcm_to_u(1) or (ring + ArenaData.OVER) / e.r end
function ArenaData.mats(e)
	local out = {}
	if e.glass then out[1] = e.glass end
	if e.glow then out[#out + 1] = e.glow.mat end
	for _, l in ipairs(e.layers or e.clouds) do out[#out + 1] = l.mat end
	for _, l in ipairs(e.wall or {}) do out[#out + 1] = l.mat end
	for n = 0, e.shapes and 63 or -1 do for _, l in ipairs(e.shapes[n] and e.shapes[n].layers or {}) do out[#out + 1] = l.mat end end
	for _, l in ipairs(e.story or {}) do out[#out + 1] = l.mat end
	if e.fans then out[#out + 1] = e.fans.mat end
	if e.cogs then out[#out + 1] = e.cogs.mat end
	return out
end
function ArenaData.uv(e, x, z, r)
	local d = 2 * (r or e.r)
	return 0.5 + x / d, 0.5 + z / d
end
function ArenaData.gmod(x, up, z) return z, x, up end
function ArenaData.shift(l, gfr) return l.u * gfr % 1, l.v * gfr % 1 end

return ArenaData
