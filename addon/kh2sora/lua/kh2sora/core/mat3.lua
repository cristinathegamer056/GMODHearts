-- Row-major 3x3 rotation matrices and {x, y, z} vectors, pure (no GMod globals). Angles in rad.
-- Under GMod: local M3 = include("kh2sora/core/mat3.lua"). Used by core/gunpose.lua.
local M3 = {}

local sin, cos, sqrt, atan2, acos = math.sin, math.cos, math.sqrt, math.atan2 or math.atan, math.acos

function M3.I()
	return { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } }
end

function M3.mul(A, B)
	local R = {}
	for i = 1, 3 do
		R[i] = {}
		for j = 1, 3 do
			R[i][j] = A[i][1] * B[1][j] + A[i][2] * B[2][j] + A[i][3] * B[3][j]
		end
	end
	return R
end

function M3.tr(A)
	return {
		{ A[1][1], A[2][1], A[3][1] },
		{ A[1][2], A[2][2], A[3][2] },
		{ A[1][3], A[2][3], A[3][3] },
	}
end

function M3.apply(A, v)
	return {
		A[1][1] * v[1] + A[1][2] * v[2] + A[1][3] * v[3],
		A[2][1] * v[1] + A[2][2] * v[2] + A[2][3] * v[3],
		A[3][1] * v[1] + A[3][2] * v[2] + A[3][3] * v[3],
	}
end

-- k must be a unit vector.
function M3.axis_angle(k, rad)
	local c, s = cos(rad), sin(rad)
	local C = 1 - c
	local x, y, z = k[1], k[2], k[3]
	return {
		{ c + x * x * C, x * y * C - z * s, x * z * C + y * s },
		{ y * x * C + z * s, c + y * y * C, y * z * C - x * s },
		{ z * x * C - y * s, z * y * C + x * s, c + z * z * C },
	}
end

-- Smallest rotation taking direction a to direction b (any lengths); identity when parallel. (Antiparallel: about an
-- arbitrary perpendicular axis.)
function M3.from_to(a, b)
	local cx = a[2] * b[3] - a[3] * b[2]
	local cy = a[3] * b[1] - a[1] * b[3]
	local cz = a[1] * b[2] - a[2] * b[1]
	local s = sqrt(cx * cx + cy * cy + cz * cz)
	local d = a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
	local na2, nb2 = a[1] ^ 2 + a[2] ^ 2 + a[3] ^ 2, b[1] ^ 2 + b[2] ^ 2 + b[3] ^ 2
	if na2 < 1e-18 or nb2 < 1e-18 then -- a zero vector has no direction: no rotation
		return M3.I()
	end
	if s < 1e-9 * sqrt(na2 * nb2) then
		if d >= 0 then
			return M3.I()
		end
		-- antiparallel: pick an axis perpendicular to a
		local px, py, pz = 0, -a[3], a[2]
		if px * px + py * py + pz * pz < 1e-12 then
			px, py, pz = -a[2], a[1], 0
		end
		local l = sqrt(px * px + py * py + pz * pz)
		return M3.axis_angle({ px / l, py / l, pz / l }, math.pi)
	end
	return M3.axis_angle({ cx / s, cy / s, cz / s }, atan2(s, d))
end

-- -> unit axis k, angle rad in [0, pi]. Identity gives k = {0, 0, 1}, rad 0.
function M3.to_axis_angle(A)
	local c = (A[1][1] + A[2][2] + A[3][3] - 1) / 2
	c = math.max(-1, math.min(1, c))
	local x, y, z = A[3][2] - A[2][3], A[1][3] - A[3][1], A[2][1] - A[1][2]
	local s = sqrt(x * x + y * y + z * z)
	if s > 1e-9 then
		return { x / s, y / s, z / s }, atan2(s / 2, c)
	end
	if c > 0 then
		return { 0, 0, 1 }, 0
	end
	-- angle pi: axis from the symmetric part (A + I) / 2 = k k^T
	local kx, ky, kz = (A[1][1] + 1) / 2, (A[2][2] + 1) / 2, (A[3][3] + 1) / 2
	local i = (kx >= ky and kx >= kz) and 1 or (ky >= kz and 2 or 3)
	local col = { (A[1][i] + (i == 1 and 1 or 0)) / 2, (A[2][i] + (i == 2 and 1 or 0)) / 2, (A[3][i] + (i == 3 and 1 or 0)) / 2 }
	local l = sqrt(col[1] ^ 2 + col[2] ^ 2 + col[3] ^ 2)
	return { col[1] / l, col[2] / l, col[3] / l }, math.pi
end

-- Same axis, angle times w.
function M3.scale(A, w)
	local k, a = M3.to_axis_angle(A)
	return M3.axis_angle(k, a * w)
end

-- About +z (GMod up).
function M3.yaw(rad)
	return M3.axis_angle({ 0, 0, 1 }, rad)
end

return M3
