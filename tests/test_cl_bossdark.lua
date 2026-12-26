-- cl_bossdark.lua: a fight against Axel on a normal map: what lies outside of his wall of fire is dark for the fighters (decided, 2026-12-25: "Darken what's behind"). Judged as the screen is:
-- for a ray from the eye and the place it hits, is that place darkened
local check = require("lib.check")
local cv = true
_G.CreateClientConVar = function(n, d, save, info) check.eq(n .. d .. tostring(save) .. tostring(info), "kh2sora_boss_dark1truefalse") return { GetBool = function() return cv end } end
local hooks, now, eye, tris, logs, st, rt
_G.CLIENT = true
local V = {} V.__index = V
function V:SetUnpacked(x, y, z) self.x, self.y, self.z = x, y, z end
_G.Vector = function(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
_G.hook = { Add = function(e, n, f) hooks[e] = hooks[e] or {} hooks[e][n] = f end, Remove = function(e, n) (hooks[e] or {})[n] = nil end }
_G.RealTime = function() return now end
_G.EyePos = function() return Vector(eye[1], eye[2], eye[3]) end
_G.CreateMaterial = function(n, s, kv) check.eq(kv["$nofog"], 1, "the haze would be laid on it once more") check.eq(kv["$gammacolorread"], 1) check.eq(kv["$linearwrite"], 1) return n end
_G.BLEND_ZERO, _G.BLEND_SRC_COLOR, _G.BLENDFUNC_ADD, _G.MATERIAL_TRIANGLES = 0, 3, 1, 2
_G.cam = { IgnoreZ = function(b) st.through = b end }
_G.render = { GetRenderTarget = function() return rt end, SetMaterial = function() end, OverrideBlend = function(on, a, b) st.blend = on and a .. b or nil end, OverrideDepthEnable = function(on, w) st.deep = on assert(not (on and w), "it leaves no depth") end,
	GetToneMappingScaleLinear = function() return st.tone end, SetToneMappingScaleLinear = function(v) st.tone = type(v) == "table" and v.x or v end }
local open
_G.mesh = { Begin = function(k, n) assert(not open and k == 2) open = { n = n, c = {} } end, Position = function(v) open.p = { v.x, v.y, v.z } end, Color = function(r, g, b, a) check.eq(a, 255) open.col = { r, g, b } end,
	AdvanceVertex = function() open.c[#open.c + 1] = open.p end,
	End = function() check.eq(#open.c, open.n * 3, "as many as were said") check.eq(st.blend, "03") check.eq(st.deep, true) check.eq(st.tone, 1)
		for i = 1, #open.c, 3 do tris[#tris + 1] = { open.c[i], open.c[i + 1], open.c[i + 2], through = st.through, col = open.col } end open = nil end }
local R, C = 748 / 2.54, { 1000, 2000, 50 }
local function load()
	hooks, now, eye, tris, rt, st = {}, 100, { 1000, 2000, 110 }, {}, nil, { tone = 7, through = false, deep = false }
	logs = {} _G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end }
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_bossdark.lua"))()
end
local function draw(k) tris = {} KH2Sora.BossDark.draw(C[1], C[2], C[3], R, k == nil and 1 or k) check.eq(st.tone, 7) check.eq(st.blend, nil) check.eq(st.deep, false) check.eq(st.through, false) end
local function up(k) for _ = 1, 60 do draw(k) now = now + 1 / 60 end draw(k) end
-- how many of the triangles lie over the place p, as the depth test has it
local function over(p)
	local d = { p[1] - eye[1], p[2] - eye[2], p[3] - eye[3] }
	local n, least = 0, 255
	for _, t in ipairs(tris) do
		local a, b, c = t[1], t[2], t[3]
		local e, f = { b[1] - a[1], b[2] - a[2], b[3] - a[3] }, { c[1] - a[1], c[2] - a[2], c[3] - a[3] }
		local px, py, pz = d[2] * f[3] - d[3] * f[2], d[3] * f[1] - d[1] * f[3], d[1] * f[2] - d[2] * f[1]
		local det = e[1] * px + e[2] * py + e[3] * pz
		if math.abs(det) > 1e-9 then
			local s = { eye[1] - a[1], eye[2] - a[2], eye[3] - a[3] }
			local u = (s[1] * px + s[2] * py + s[3] * pz) / det
			local qx, qy, qz = s[2] * e[3] - s[3] * e[2], s[3] * e[1] - s[1] * e[3], s[1] * e[2] - s[2] * e[1]
			local v = (d[1] * qx + d[2] * qy + d[3] * qz) / det
			local far = (f[1] * qx + f[2] * qy + f[3] * qz) / det
			if u > 0 and v > 0 and u + v < 1 and far > 0 and (far < 1 or t.through) then n, least = n + 1, math.min(least, t.col[1]) end
		end
	end
	return n, least
end
local function rand(a, b) return a + (b - a) * math.random() end
local function somewhere(r0, r1, z0, z1) local a, r = rand(0, 2 * math.pi), rand(r0, r1) return { C[1] + r * math.cos(a), C[2] + r * math.sin(a), C[3] + rand(z0, z1) } end

check.run("from inside the ring: every place outside is dark, just once, sky and depth below too; nothing inside is", function()
	load() up() math.randomseed(3)
	for _ = 1, 40 do
		eye = somewhere(0, R - 1, 5, 250) draw()
		for _ = 1, 60 do
			local p = somewhere(R * 1.02, 9000, -900, 5000) check.eq(over(p), 1, "outside")
			local q = somewhere(0, R * 0.97, 0, 900) check.eq(over(q), 0, "inside")
		end
	end
end)

check.run("the camera behind him is outside of the ring: nothing inside is dark, what lies beyond or beside it is, just once", function()
	load() up() math.randomseed(4)
	for _ = 1, 40 do
		eye = somewhere(R + 1, R + 300, 5, 250) draw()
		local ex, ey = eye[1] - C[1], eye[2] - C[2] local d = (ex * ex + ey * ey) ^ 0.5
		for _ = 1, 60 do
			check.eq(over(somewhere(0, R * 0.97, 0, 900)), 0, "inside")
			local p = somewhere(R * 1.05, 9000, -900, 5000)
			local n = over(p) check.eq(n <= 1, true, "never twice")
			-- only what lies between the camera and the ring stays as it is
			local px, py = p[1] - eye[1], p[2] - eye[2] local t = -(px * ex + py * ey) / (px * px + py * py) local miss = ((ex + t * px) ^ 2 + (ey + t * py) ^ 2) ^ 0.5
			if miss > R * 1.02 or t < 0 then check.eq(n, 1, "beside the ring, or behind the camera") elseif miss < R * 0.98 and px * px + py * py > (d + R * 1.05) ^ 2 then check.eq(n, 1, "beyond it") end
		end
	end
end)

check.run("how dark: a quarter of the light is left; it comes and goes in half a second, the fire's own rise slower", function()
	load() local p = { C[1] + 3000, C[2] + 170, C[3] + 200 }
	draw() local _, a = over(p) check.eq(a >= 250, true, "not at once") now = now + 0.25 draw() _, a = over(p) check.eq(a > 140 and a < 175, true, tostring(a)) now = now + 0.25 draw() _, a = over(p) check.eq(a, 64)
	now = now + 0.1 draw(0.5) _, a = over(p) check.eq(a > 64, true) now = now + 1 draw(0.5) _, a = over(p) check.eq(a, 159, "as much as there is of the fire")
	now = now + 1 draw(0) check.eq(#tris, 0, "none: not a triangle")
end)

check.run("a Limit or his storm makes the map dark already: together a quarter, not darker", function()
	load() local dim = nil KH2Sora.MapDim = function() if dim then return dim, dim, dim end end
	up() local p = { C[1] + 3000, C[2] + 170, C[3] + 200 }
	for d, want in pairs({ [0.625] = 102, [0.3] = 213, [0.2] = 255 }) do dim = d draw() local _, a = over(p) check.eq(a, want, tostring(d)) end
end)

check.run("the fire is gone all at once (he is beaten, the switch): the dark goes softly, by itself, and leaves nothing", function()
	load() up() KH2Sora.BossDark.over() local h = hooks.PostDrawOpaqueRenderables.kh2sora_bossdark check.eq(h ~= nil, true)
	h(true, false, false) h(false, false, true) tris = {} rt = {} h(false, false, false) check.eq(#tris, 0, "not in another picture") rt = nil
	now = now + 0.25 tris = {} h(false, false, false) local _, a = over({ C[1] + 3000, C[2] + 170, C[3] + 200 }) check.eq(a > 140 and a < 175, true, tostring(a)) check.near(KH2Sora.BossDark.light(), 0.625, 0.01)
	now = now + 0.3 tris = {} h(false, false, false) check.eq(#tris, 0) check.eq(next(hooks.PostDrawOpaqueRenderables), nil) check.eq(KH2Sora.BossDark.light(), 1)
	-- another fight begins while it goes: its fire has it again
	up() KH2Sora.BossDark.over() draw() check.eq(next(hooks.PostDrawOpaqueRenderables), nil)
	-- none was there: nothing to do
	load() KH2Sora.BossDark.over() check.eq(next(hooks), nil)
	-- in Twilight Town it waits for the town, as the fire
	load() up() KH2Sora.BossDark.over() local late KH2Sora.TownOrder = { late = function(f) late = f return true end } tris = {} hooks.PostDrawOpaqueRenderables.kh2sora_bossdark(false, false, false) check.eq(#tris, 0) late() check.eq(#tris > 0, true)
end)

check.run("the player's switch: off = not there, at once and softly, in the middle of a fight; on again the same", function()
	local p = { C[1] + 3000, C[2] + 170, C[3] + 200 }
	cv = false load() up() check.eq(#tris, 0) check.eq(KH2Sora.BossDark.light(), 1) check.eq(next(hooks), nil)
	cv = true up() check.eq(select(2, over(p)), 64) cv = false now = now + 0.25 draw() local _, a = over(p) check.eq(a > 140 and a < 175, true, tostring(a)) now = now + 0.25 draw() check.eq(#tris, 0) cv = true
end)

check.run("few triangles", function() load() up() check.eq(#tris <= 220, true, tostring(#tris)) eye = { C[1] + R + 100, C[2], 110 } draw() check.eq(#tris <= 220, true, tostring(#tris)) end)

check.run("an error in it: one line, everything put back, the fight goes on without the dark", function()
	load() up() local real = _G.EyePos _G.EyePos = function() error("boom") end draw() draw() check.eq(#logs, 1) check.eq(logs[1]:find("boom", 1, true) ~= nil, true) _G.EyePos = real draw() check.eq(#tris, 0) check.eq(KH2Sora.BossDark.light(), 1)
end)
