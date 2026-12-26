-- Twilight Town's own effects (D-TOWN-17): the rounds of smoke and water, and how strong the sun's light in the lens is. Pure: no GMod globals (tests/test_townfx.lua).
-- Drawn by cl_townfx.lua. The numbers come from each player's own files: builder/town/areafx.py has the fields and KH2's formulas.
local Fx = {}

Fx.KEY = 18 -- numbers a key: step, x y z, three corners in the view (right, up), u0 v0 u1 v1, r g b a
Fx.PLACE, Fx.TURN = 32, 4096 -- builder/gmod/towndata.py
Fx.STEPS = 30 -- a second
Fx.LOW = 0.6 -- KH2 takes (1 - cos) / 2 of 0.3
local KEY, floor = Fx.KEY, math.floor

local function num(x) return type(x) == "number" and x == x and math.abs(x) < 1e9 end

-- a round's table -> { len, { born, first key's place, keys, life }, .. } | nil, why
function Fx.round(l)
	local v, d, n = l.tris, l.drops, l.len
	if type(v) ~= "table" or type(d) ~= "table" or not num(n) or n < 1 or #d == 0 or #d % 2 ~= 0 then return nil, "no round" end
	local out, at = { len = n, tris = v }, 1
	for i = 1, #d, 2 do
		local born, keys = d[i], d[i + 1]
		if not num(born) or born < 0 or born >= n or not num(keys) or keys < 1 or at + keys * KEY - 1 > #v then return nil, "drop " .. (i + 1) / 2 .. " is broken" end
		local last = -1
		for k = at, at + (keys - 1) * KEY, KEY do
			local sum = 0
			for a = k, k + KEY - 1 do
				if type(v[a]) ~= "number" then return nil, "drop " .. (i + 1) / 2 .. " is broken" end
				sum = sum + v[a]
			end
			if sum ~= sum or v[k] <= last then return nil, "drop " .. (i + 1) / 2 .. " is broken" end
			last = v[k]
		end
		if last + 1 > n then return nil, "drop " .. (i + 1) / 2 .. " outlives its round" end
		out[#out + 1] = { born = born, at = at, keys = keys, life = last + 1, now = 0 }
		at = at + keys * KEY
	end
	if at - 1 ~= #v then return nil, "numbers left over" end
	return out
end

-- every drop that is there at `step` (any number, also between two steps): fn(place of the key in tris, x, y, z, r, g, b, a) -> how many
function Fx.each(o, step, fn)
	local v, n = o.tris, 0
	for _, d in ipairs(o) do
		local age = (step - d.born) % o.len
		if age < d.life then
			local k = d.now -- (the key of the last picture: time goes on, so it is this one or the next)
			if v[d.at + k * KEY] > age then k = 0 end
			while k + 1 < d.keys and v[d.at + (k + 1) * KEY] <= age do k = k + 1 end
			d.now = k
			local a = d.at + k * KEY
			local x, y, z, r, g, b, w = v[a + 1], v[a + 2], v[a + 3], v[a + 14], v[a + 15], v[a + 16], v[a + 17]
			if k + 1 < d.keys then
				local e = a + KEY
				local t = (age - v[a]) / (v[e] - v[a])
				x, y, z = x + (v[e + 1] - x) * t, y + (v[e + 2] - y) * t, z + (v[e + 3] - z) * t
				r, g, b, w = r + (v[e + 14] - r) * t, g + (v[e + 15] - g) * t, b + (v[e + 16] - b) * t, w + (v[e + 17] - w) * t
			end
			n = n + 1
			fn(a, x, y, z, r, g, b, w)
		end
	end
	return n
end

function Fx.count(o, step)
	local n = 0
	for _, d in ipairs(o) do if (step - d.born) % o.len < d.life then n = n + 1 end end
	return n
end

-- the step of this moment; smooth = also between two of KH2's steps
function Fx.step(now, smooth)
	local s = now * Fx.STEPS
	return smooth and s or floor(s + 1e-4)
end

-- a shape that faces the eye (builder/town/areafx.py faces) -> nil | why it cannot be drawn
local HOWS, FACES, CORNERS = { add = true, alpha = true, sub = true }, { eye = true, up = true, still = true }, 27
function Fx.face(l)
	if not HOWS[l.how] or not FACES[l.face] then return "a shape of an unknown kind" end
	local at = l.at
	if l.face ~= "still" and not (type(at) == "table" and num(at[1]) and num(at[2]) and num(at[3])) then return "a shape without a place" end
	if l.turn ~= nil and not num(l.turn) or (l.u ~= nil or l.v ~= nil) and not (num(l.u) and num(l.v)) then return "a shape's speed is no number" end
	if type(l.tris) ~= "table" or #l.tris == 0 or #l.tris % CORNERS ~= 0 then return "a shape is broken" end
	for i = 1, #l.tris do if not num(l.tris[i]) then return "a shape is broken" end end
	return nil
end

-- which way its right, up and away look on the map (nine numbers, row by row; each a column), turned by `angle` counterclockwise. fx .. uz = the view's forward,
-- right, up. "up": it stands upright, its right as near to the view's as can be (KH2's third camera: core/fxplay.lua turned())
function Fx.basis(face, angle, fx, fy, fz, rx, ry, rz, ux, uy, uz)
	if face == "still" then return 1, 0, 0, 0, 1, 0, 0, 0, 1 end
	if face == "up" then
		local x, y = fy, -fx
		local l = math.sqrt(x * x + y * y)
		if l < 1e-4 then -- he looks straight up or down
			x, y = rx, ry
			l = math.sqrt(x * x + y * y)
		end
		rx, ry, rz, ux, uy, uz = x / l, y / l, 0, 0, 0, 1
		fx, fy, fz = -ry, rx, 0
	end
	local c, s = math.cos(angle), math.sin(angle)
	return rx * c + ux * s, ux * c - rx * s, fx, ry * c + uy * s, uy * c - ry * s, fy, rz * c + uz * s, uz * c - rz * s, fz
end

-- KH2's light in the lens (EXE). dist = u to the sun, cos = of the angle between the view's middle and the sun ->
-- how strong (0 .. 1, without what covers it), how much wider, how much lower
function Fx.lens(dist, cos, far, wide)
	if cos <= 0 or dist >= far then return 0, 1, 1 end
	local beside = dist * math.sqrt(math.max(0, 1 - cos * cos)) / wide
	local facing = 1 - (1 - cos) / Fx.LOW
	if facing <= 0 or beside >= 1 then return 0, 1, 1 end
	return facing * (1 - dist / far) * (1 - beside), 1 + beside, 1 - beside
end

return Fx
