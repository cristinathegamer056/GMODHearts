-- The closed ways out of the Twilight Town map (town plan Task 11): how near a player is to a wall that closes one, and when the line about it
-- stands on his screen. Pure: tests/test_town_exit.lua; the glue is cl_townexit.lua.
--   TownExit.walls(body, at) -> walls     the faces of kind "x" of gen/town_<key>.lua's body { kind, x, y, z, .. } (3 or 4 corners), moved by at = { x, y, z }
--   TownExit.near(walls, x, y, z) -> u    to the nearest of them; math.huge without one
--   TownExit.new() -> st;  TownExit.step(st, dist, now) -> 0 .. 1     how strongly the line stands
local TownExit = {}

-- ours, no KH2 numbers (KH2 leads into the next area there): u; s
TownExit.NEAR, TownExit.SHOW, TownExit.QUIET, TownExit.FADE = 100, 3, 20, 0.25
TownExit.LINE = "This way is closed right now." -- (a boss fight beside a passage, or the server has not that area)
TownExit.SETUP = "Run Setup to see the rest of the town." -- it stands, but his PC has not its ground (core/townload.lua)

local sqrt, min, max = math.sqrt, math.min, math.max

function TownExit.walls(body, at)
	local ox, oy, oz = 0, 0, 0
	if at then ox, oy, oz = at[1], at[2], at[3] end
	local out = {}
	for _, f in ipairs(body or {}) do
		if f[1] == "x" then
			local w = { p = {} }
			for i = 2, #f, 3 do w.p[#w.p + 1] = { f[i] + ox, f[i + 1] + oy, f[i + 2] + oz } end
			local a, b, c = w.p[1], w.p[2], w.p[3]
			local ux, uy, uz, vx, vy, vz = b[1] - a[1], b[2] - a[2], b[3] - a[3], c[1] - a[1], c[2] - a[2], c[3] - a[3]
			local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
			local l = sqrt(nx * nx + ny * ny + nz * nz)
			if l > 1e-6 then w.n = { nx / l, ny / l, nz / l } end -- (none: a line, only its edges count)
			out[#out + 1] = w
		end
	end
	return out
end

local function toWall(w, x, y, z)
	local n, inside, best = w.n, w.n ~= nil, math.huge
	for i, a in ipairs(w.p) do
		local b = w.p[i + 1] or w.p[1]
		local ex, ey, ez, px, py, pz = b[1] - a[1], b[2] - a[2], b[3] - a[3], x - a[1], y - a[2], z - a[3]
		if inside and (ey * pz - ez * py) * n[1] + (ez * px - ex * pz) * n[2] + (ex * py - ey * px) * n[3] < 0 then inside = false end
		local ee = ex * ex + ey * ey + ez * ez
		local t = ee > 0 and max(0, min(1, (px * ex + py * ey + pz * ez) / ee)) or 0
		local dx, dy, dz = px - t * ex, py - t * ey, pz - t * ez
		best = min(best, sqrt(dx * dx + dy * dy + dz * dz))
	end
	if not inside then return best end
	local a = w.p[1]
	return math.abs((x - a[1]) * n[1] + (y - a[2]) * n[2] + (z - a[3]) * n[3])
end

function TownExit.near(walls, x, y, z)
	local best = math.huge
	for _, w in ipairs(walls) do best = min(best, toWall(w, x, y, z)) end
	return best
end

function TownExit.new() return {} end
function TownExit.step(st, dist, now)
	if dist <= TownExit.NEAR and (not st.at or now >= st.at + TownExit.SHOW + TownExit.QUIET) then st.at = now end
	local age = st.at and now - st.at
	if not age or age >= TownExit.SHOW then return 0 end
	return min(1, (age + 0.02) / TownExit.FADE, (TownExit.SHOW - age) / TownExit.FADE)
end

return TownExit
