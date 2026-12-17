-- GMod's meshes as cl_hudmesh.lua uses them: require("lib.mesh_stub")(S, H) sets Mesh, mesh, cam's matrix, Vector, Matrix and
-- render.SetMaterial. A drawn mesh goes to S.polys = { { mat, blend, r, g, b, a, {x, y, u, v} x4 } .. } under the pushed matrix;
-- S.draws = draw calls, S.built = corners sent, S.alive = IMesh objects not freed, S.nomem = Mesh() gives nothing from now on
--   H = { none = no Mesh at all, blend() = the blend now, rec() = keep the polygons, empty() = meshes hold nothing (counting garbage), drawn(n) = n quads were drawn }
return function(S, H)
	S.draws, S.built, S.alive = 0, 0, 0
	local mx, cur, at, P, U, V, smat = nil, nil, 0, nil, 0, 0, ""
	local dyn = { v = {}, n = 0 }
	local function drawMesh(m)
		S.draws = S.draws + 1
		assert(smat ~= "", "no material")
		H.drawn(m.n / 4)
		if not H.rec() then return end
		for q = 0, m.n / 4 - 1 do
			local p = { mat = smat, blend = H.blend() }
			for c = 1, 4 do
				local i = (q * 4 + c - 1) * 8
				local x, y = m.v[i + 1], m.v[i + 2]
				if mx then x, y = x * mx[1] + mx[3], y * mx[2] + mx[4] end
				p[c] = { x, y, m.v[i + 3], m.v[i + 4] }
				p.r, p.g, p.b, p.a = m.v[i + 5], m.v[i + 6], m.v[i + 7], m.v[i + 8]
			end
			S.polys[#S.polys + 1] = p
		end
	end
	_G.MATERIAL_QUADS = 7
	_G.Mesh = not H.none and function()
		if S.nomem then return nil end
		S.alive = S.alive + 1
		local m = { v = not (H.empty and H.empty()) and {} or dyn.v, n = 0 } -- counting garbage: only ours
		function m:Draw() assert(not self.gone, "a freed mesh drawn"); drawMesh(self) end
		function m:Destroy() assert(not self.gone, "freed twice"); self.gone = true; S.alive = S.alive - 1 end
		return m
	end or nil
	_G.mesh = { Begin = function(a1, a2, a3)
			assert(not cur, "a mesh is open")
			cur = a3 and a1 or dyn; cur.n, at = 0, (a3 or a2) * 4
			assert((a3 and a2 or a1) == MATERIAL_QUADS and at > 0)
		end,
		Position = function(v) P = v end, TexCoord = function(_, x, y) U, V = x, y end,
		Color = function(x, y, z, k) 
			assert(math.min(x, y, z, k) >= 0 and math.max(x, y, z, k) <= 255 and (x + y + z + k) % 1 == 0)
			local i = cur.n * 8
			cur.v[i + 5], cur.v[i + 6], cur.v[i + 7], cur.v[i + 8] = x, y, z, k end,
		AdvanceVertex = function()
			local i = cur.n * 8
			cur.v[i + 1], cur.v[i + 2], cur.v[i + 3], cur.v[i + 4] = P.x, P.y, U, V
			cur.n, S.built = cur.n + 1, S.built + 1
		end,
		End = function() assert(cur.n == at, "corners"); local c = cur; cur = nil; if c == dyn then drawMesh(c) end end }
	_G.render.SetMaterial = function(m) smat = m.n end
	_G.Vector = function(x, y, z)
		return { x = x, y = y, z = z, SetUnpacked = function(s, x1, y1, z1) s.x, s.y, s.z = x1, y1, z1 end }
	end
	_G.Matrix = function()
		return { 1, 1, 0, 0, SetField = function(s, r1, c1, x) s[c1 == 4 and r1 + 2 or r1] = x end }
	end
	_G.cam = { PushModelMatrix = function(m) assert(not mx); mx = m; S.matrix = true end, PopModelMatrix = function() assert(mx); mx = nil; S.matrix = false end }
end
