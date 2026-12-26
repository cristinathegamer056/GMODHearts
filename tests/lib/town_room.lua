-- A made-up area for the town's tests, in the shape of gen/town_<area>.lua (builder/town/bake.py). All numbers ours, nothing of KH2.
--   room(o) -> t      a closed square of 2 x HALF, walls HIGH, a bench in it, three ways in, one exit closed by a wall of kind x
--     o.bench = false: without it ; o.key ; o.high = a stage: the ground of the middle tiles that much higher (another day)
--   room.text(t) -> the Lua text of the table, as a build has it on the disk
local M = { HALF = 600, HIGH = 300, TILE = 200, BENCH = { 180, -40, 300, 40, 18 } }

local function quad(kind, a, b, c, d)
	return { kind, a[1], a[2], a[3], b[1], b[2], b[3], c[1], c[2], c[3], d[1], d[2], d[3] }
end
-- a block standing on the ground: four sides seen from outside and the top
local function block(out, x0, y0, x1, y1, h, side, top)
	out[#out + 1] = quad(top, { x0, y0, h }, { x1, y0, h }, { x1, y1, h }, { x0, y1, h })
	out[#out + 1] = quad(side, { x0, y0, 0 }, { x1, y0, 0 }, { x1, y0, h }, { x0, y0, h })
	out[#out + 1] = quad(side, { x1, y0, 0 }, { x1, y1, 0 }, { x1, y1, h }, { x1, y0, h })
	out[#out + 1] = quad(side, { x1, y1, 0 }, { x0, y1, 0 }, { x0, y1, h }, { x1, y1, h })
	out[#out + 1] = quad(side, { x0, y1, 0 }, { x0, y0, 0 }, { x0, y0, h }, { x0, y1, h })
end

function M.room(o)
	o = o or {}
	local H, Z, T = M.HALF, M.HIGH, M.TILE
	local body, attack = {}, {}
	for x = -H, H - T, T do
		for y = -H, H - T, T do
			body[#body + 1] = quad("g", { x, y, 0 }, { x + T, y, 0 }, { x + T, y + T, 0 }, { x, y + T, 0 })
		end
	end
	for a = -H, H - T, T do -- the walls, seen from inside ; the one at x = H in the middle closes an exit
		local b = a + T
		body[#body + 1] = quad("w", { -H, a, 0 }, { -H, b, 0 }, { -H, b, Z }, { -H, a, Z })
		body[#body + 1] = quad(a == 0 and "x" or "w", { H, b, 0 }, { H, a, 0 }, { H, a, Z }, { H, b, Z })
		body[#body + 1] = quad("w", { b, -H, 0 }, { a, -H, 0 }, { a, -H, Z }, { b, -H, Z })
		body[#body + 1] = quad("w", { a, H, 0 }, { b, H, 0 }, { b, H, Z }, { a, H, Z })
	end
	if o.bench ~= false then
		local b = M.BENCH
		block(body, b[1], b[2], b[3], b[4], b[5], "w", "g")
	end
	if o.high then block(body, -T, -T, T, T, o.high, "w", "g") end
	for i, f in ipairs(body) do attack[i] = f end
	return {
		v = 1, key = o.key or "tt04", body = body, attack = attack,
		camera = { { 0, -H, H, 0, -H, -H, 0, -H, -H, Z } },
		light = { { 1, -H, -H, 0, 0, -H, 0, 0, 0, 0 } },
		entries = { { 0, -500, 0, 0, 0 }, { 0, -590, 300, 0, 0 }, { 1, 500, -100, 0, 180 }, { 2, 0, 500, 0, 270 } }, -- (the second: no room for a body, by the wall)
		exits = { { 5, H, 100, 0, 0, 100, 20, 100 } },
	}
end

local function text(v)
	if type(v) == "table" then
		local out = {}
		for i, x in ipairs(v) do out[i] = text(x) end
		for k, x in pairs(v) do if type(k) == "string" then out[#out + 1] = k .. " = " .. text(x) end end
		return "{" .. table.concat(out, ", ") .. "}"
	end
	if type(v) == "boolean" then return tostring(v) end
	return type(v) == "string" and string.format("%q", v) or string.format("%.17g", v)
end
function M.text(t) return "-- made up for a test\nreturn " .. text(t) .. "\n" end

return M
