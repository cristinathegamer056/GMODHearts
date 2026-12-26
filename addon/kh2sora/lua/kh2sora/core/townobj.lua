-- Where the moving things of Twilight Town are (the trains behind the houses, the cloths of the Struggle day). Pure: no GMod globals. Drawn by cl_townobj.lua.
-- Table: gen/town_<key>_pic.lua `objects` (builder/gmod/towndata.py): models = {{lists = {{mat, how, tris, bone | on, bright, u, v}, ..}}, ..},
-- things = {{model, at, start, length, bones = {{parent, rest, curves = {{channel, keys}, ..}}, ..}}, ..}. Units and axes are Garry's Mod's, from the area's middle.
--   TownObj.check(objects) -> true | nil, why
--   TownObj.time(o, seconds) -> GFR (1/60 s) in the thing's round. seconds = CurTime(): the server's clock, so everybody sees it at the same place
--   TownObj.value(keys, t) -> n      keys = {kind, GFR, value, slope in, slope out, ..}, kind of the key before: 0 holds, 1 a line, 2 Hermite, slopes a GFR
--   TownObj.bones(o, t, out) -> out  out[i] = bone i in the area: {xx, xy, xz, x, yx, yy, yz, y, zx, zy, zz, z}; out is filled again, nothing new is made
--   TownObj.point(m, x, y, z) -> x, y, z
--   TownObj.seen(m, r, ex, ey, ez, dx, dy, dz, low) -> bool   the ball of r round the bone: not all behind the eye, not all under the height low
-- tram = {model, sound, jump, jumpon = files | nil, far = u: there they are silent | nil} | nil: a model that no thing of these uses, in its own axes; core/towntram.lua has its place.
-- KH2: the round is start + time, its length taken off when it is over (EXE; start in frames of 1/30 s: EXE, both already GFR in the table).
-- KH2 begins it when one comes into the area, here it runs since the server's start (D-TOWN-2).
local TownObj = {}

local KEY = 5
TownObj.CORNER = 9 -- numbers of a corner

function TownObj.value(k, t)
	local n = #k
	if t <= k[2] then return k[3] end
	if t >= k[n - 3] then return k[n - 2] end
	local i = 1
	while k[i + KEY + 1] <= t do i = i + KEY end
	local a, b = k[i + 2], k[i + KEY + 2]
	if k[i] == 0 then return a end
	local d = k[i + KEY + 1] - k[i + 1]
	local s = (t - k[i + 1]) / d
	if k[i] == 1 then return a + (b - a) * s end
	local s2, s3 = s * s, s * s * s
	return (2 * s3 - 3 * s2 + 1) * a + (s3 - 2 * s2 + s) * d * k[i + 4] + (3 * s2 - 2 * s3) * b + (s3 - s2) * d * k[i + KEY + 3]
end

function TownObj.time(o, seconds)
	if o.length <= 0 then return 0 end
	return (o.start + seconds * 60) % o.length
end

-- size, then the turns about Y, Z, X, then moved (KH2's x, y, z in our axes: builder/town/objects.py)
local function place(v, m)
	local ca, sa, cb, sb, cc, sc = math.cos(v[4]), math.sin(v[4]), math.cos(v[5]), math.sin(v[5]), math.cos(v[6]), math.sin(v[6])
	local x, y, z = v[1], v[2], v[3]
	m[1], m[2], m[3], m[4] = cc * cb * x, -sc * y, cc * sb * z, v[7]
	m[5], m[6], m[7], m[8] = (ca * sc * cb + sa * sb) * x, ca * cc * y, (ca * sc * sb - sa * cb) * z, v[8]
	m[9], m[10], m[11], m[12] = (sa * sc * cb - ca * sb) * x, sa * cc * y, (sa * sc * sb + ca * cb) * z, v[9]
end

local function hang(p, m) -- m = p * m
	for c = 1, 4 do
		local x, y, z, w = m[c], m[c + 4], m[c + 8], c == 4 and 1 or 0
		m[c] = p[1] * x + p[2] * y + p[3] * z + p[4] * w
		m[c + 4] = p[5] * x + p[6] * y + p[7] * z + p[8] * w
		m[c + 8] = p[9] * x + p[10] * y + p[11] * z + p[12] * w
	end
end

local V, ROOT = {}, {}
function TownObj.bones(o, t, out)
	out = out or {}
	place(o.at, ROOT)
	for i, b in ipairs(o.bones) do
		for k = 1, 9 do V[k] = b.rest[k] end
		for _, c in ipairs(b.curves) do V[c[1]] = TownObj.value(c[2], t) end
		local m = out[i] or {}
		out[i] = m
		place(V, m)
		hang(b.parent == 0 and ROOT or out[b.parent], m)
	end
	return out
end

function TownObj.point(m, x, y, z)
	return m[1] * x + m[2] * y + m[3] * z + m[4], m[5] * x + m[6] * y + m[7] * z + m[8], m[9] * x + m[10] * y + m[11] * z + m[12]
end

function TownObj.seen(m, r, ex, ey, ez, dx, dy, dz, low)
	local size = 0
	for c = 1, 3 do size = math.max(size, m[c] * m[c] + m[c + 4] * m[c + 4] + m[c + 8] * m[c + 8]) end
	r = r * math.sqrt(size)
	return m[12] + r >= low and (m[4] - ex) * dx + (m[8] - ey) * dy + (m[12] - ez) * dz + r >= 0
end

-- ---- is the table whole?
local function numbers(t, n)
	if type(t) ~= "table" or n and #t ~= n then return false end
	for i = 1, #t do
		local v = t[i]
		if type(v) ~= "number" or v ~= v or math.abs(v) > 1e9 then return false end
	end
	return true
end
local function whole(v, lo, hi) return type(v) == "number" and v >= lo and v <= hi and v % 1 == 0 end
local function must(ok, what, ...) if not ok then error(what:format(...), 0) end end

local HOWS = { solid = true, cut = true, alpha = true, add = true }

local function check(t)
	must(type(t) == "table" and type(t.models) == "table" and type(t.things) == "table", "no table")
	local most = {} -- the highest bone each model names
	for i, m in ipairs(t.models) do
		must(type(m) == "table" and type(m.lists) == "table" and #m.lists > 0, "model %d", i)
		most[i] = 1
		for _, l in ipairs(m.lists) do
			must(type(l) == "table" and type(l.mat) == "string" and HOWS[l.how] and (l.bright == nil or l.bright == true), "model %d: a list", i)
			must(l.u == nil and l.v == nil or numbers({ l.u, l.v }, 2), "model %d: a movement", i)
			must(numbers(l.tris) and #l.tris > 0 and #l.tris % (3 * TownObj.CORNER) == 0, "model %d: its corners", i)
			local on = l.on or { l.bone }
			must(numbers(on, l.on and #l.tris / TownObj.CORNER or 1), "model %d: its bones", i)
			for _, b in ipairs(on) do
				must(whole(b, 1, 255), "model %d: its bones", i)
				most[i] = math.max(most[i], b)
			end
		end
	end
	if t.tram ~= nil then
		must(type(t.tram) == "table" and most[t.tram.model] == 1 and (t.tram.far == nil or type(t.tram.far) == "number" and t.tram.far > 1), "the tram")
		for _, k in ipairs({ "sound", "jump", "jumpon" }) do must(t.tram[k] == nil or type(t.tram[k]) == "string", "the tram") end
	end
	for i, o in ipairs(t.things) do
		must(type(o) == "table" and most[o.model] and numbers(o.at, 9) and numbers({ o.start, o.length }, 2) and o.length >= 0, "thing %d", i)
		must(type(o.bones) == "table" and #o.bones >= most[o.model], "thing %d: its bones", i)
		for j, b in ipairs(o.bones) do
			must(type(b) == "table" and whole(b.parent, 0, j - 1) and numbers(b.rest, 9) and type(b.curves) == "table", "thing %d: bone %d", i, j)
			for _, c in ipairs(b.curves) do
				local k = type(c) == "table" and whole(c[1], 1, 9) and c[2]
				must(k and numbers(k) and #k > 0 and #k % KEY == 0, "thing %d: a curve", i)
				for a = 1, #k, KEY do must(whole(k[a], 0, 2) and (a == 1 or k[a + 1] > k[a + 1 - KEY]), "thing %d: a curve", i) end
			end
		end
	end
end

function TownObj.check(t)
	local ok, why = pcall(check, t)
	if ok then return true end
	return nil, tostring(why)
end

return TownObj
