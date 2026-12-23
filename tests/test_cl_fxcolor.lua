-- cl_fxcolor.lua (TEST ONLY command) on a small model of GMod's UnlitGeneric (Source SDK 2013, PUBLIC): picture and corner colour ^2.2, times
-- $color2 and (HDR) the map's exposure, cut at 1, blended in linear light, back ^(1 / 2.2). $gammacolorread + $linearwrite: none of that. Run from the repo root.
local check = require("lib.check")

check.run("fxcolor_ways", function()
	local logs, hooks, cmd, out = {}, {}, nil, {}
	local old = {}
	local function put(k, v) old[#old + 1] = { k, rawget(_G, k) } _G[k] = v end
	local V = {}
	V.__index = V
	V.__add = function(a, b) return setmetatable({ x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }, V) end
	V.__mul = function(a, k) return setmetatable({ x = a.x * k, y = a.y * k, z = a.z * k }, V) end
	local function vec(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
	function V:ToScreen() return { x = 500 + self.y * 10, y = 500 - self.z * 10 } end
	local rts, cur, screen = {}, nil, { quads = {} }
	local mat, q
	local function rt(n) rts[n] = rts[n] or { quads = {}, GetName = function() return n end } return rts[n] end
	put("KH2Sora", { Log = function(...) logs[#logs + 1] = string.format(...) end })
	put("GetConVar", function() return { GetBool = function() return true end } end)
	put("concommand", { Add = function(_, f) cmd = f end })
	put("hook", { Add = function(e, _, f) hooks[e] = f end, Remove = function(e) hooks[e] = nil end })
	put("GetRenderTarget", rt); put("Vector", vec); put("MATERIAL_QUADS", 7)
	put("CreateMaterial", function(_, _, kv) return kv end)
	put("EyePos", function() return vec(0, 0, 0) end)
	put("EyeAngles", function() return { Forward = function() return vec(1, 0, 0) end, Right = function() return vec(0, 1, 0) end, Up = function() return vec(0, 0, 1) end } end)
	put("BLEND_SRC_ALPHA", 1); put("BLEND_ONE", 2); put("BLENDFUNC_REVERSE_SUBTRACT", 3)
	local scale, take = 1, false
	put("RealTime", function() return 0 end)
	put("cam", { Start2D = function() end, End2D = function() end, IgnoreZ = function() end })
	local col
	put("surface", { SetDrawColor = function(v) col = v end, DrawRect = function(x, y, w, h) cur.quads[#cur.quads + 1] = { x0 = x, y0 = y, x1 = x + w, y1 = y + h, flat = col } end })
	put("mesh", { Begin = function() q = {} end, Position = function(p) q.p = q.p or {} local s = cur == screen and p:ToScreen() or p q.p[#q.p + 1] = s end, TexCoord = function() end,
		Color = function(c, _, _, a) q.c, q.a = c / 255, a / 255 end, AdvanceVertex = function() end,
		End = function() cur.quads[#cur.quads + 1] = { x0 = q.p[1].x, y0 = q.p[1].y, x1 = q.p[3].x, y1 = q.p[3].y, mat = mat, c = q.c, a = q.a, s = scale, take = take } end })
	local function pixel(t, x, y)
		local d = 0
		for _, k in ipairs(t.quads) do
			if x >= k.x0 and x < k.x1 and y >= k.y0 and y < k.y1 then
				if k.flat then d = k.flat / 255
				else
					local m, name = k.mat, k.mat["$basetexture"]
					local p = name == "vgui/white" and 1 or pixel(rts[name], (x - k.x0) / (k.x1 - k.x0) * 128, 8) / 255
					local g = m["$linearwrite"] and 1 or 2.2
					local gain = tonumber((m["$color2"] or "[1 "):match("%[([%d%.]+)"))
					local s = math.min(1, p ^ g * k.c ^ g * (gain > 1 and gain or gain ^ 2.2) * k.s)
					local e = d ^ g
					if k.take then e = math.max(0, e - s * k.a) elseif m["$additive"] then e = e + s * k.a elseif m["$translucent"] then e = e * (1 - k.a) + s * k.a else e = s end
					d = math.min(1, e) ^ (1 / g)
				end
			end
		end
		return math.floor(d * 255 + 0.5)
	end
	local at
	put("render", { PushRenderTarget = function(r) cur = r r.quads = {} end, PopRenderTarget = function() cur = screen end, Clear = function() end, CapturePixels = function() at = cur end,
		ReadPixel = function(x, y) return pixel(at, x, y) end, SetMaterial = function(m) mat = m end, GetHDREnabled = function() return false end, GetFogMode = function() return 0 end,
		GetToneMappingScaleLinear = function() return vec(scale, scale, scale) end, SetToneMappingScaleLinear = function(v) scale = v.x end,
		OverrideBlend = function(on) take = on end, GetRenderTarget = function() return cur ~= screen and cur or nil end })
	cur = screen
	dofile("addon/kh2sora/lua/kh2sora/cl_fxcolor.lua")
	local M = KH2Sora.FxColor
	check.eq(M.want(100, 1.5, 0.5, 0, 90), 165); check.eq(M.want(200, 2, 0.5, 0, 0), 127.5); check.eq(M.want(100, 2, 0.5, 1, 90), 145); check.eq(M.want(200, 2, 1, 3, 90), 255); check.eq(M.want(100, 1.5, 1, 2, 90), 0)
	cmd(nil, nil, {})
	hooks.HUDPaint()
	scale = 0.6 -- a map with HDR
	local water = rt("_rt_WaterReflection")
	for _ = 1, 100 do
		if not hooks.PostRender then break end
		screen.quads = {}
		cur = water; hooks.PostDrawTranslucentRenderables(false, false, false); cur = screen -- the water's pass comes first
		hooks.PostDrawTranslucentRenderables(false, false, false)
		hooks.PostRender()
	end
	check.eq(hooks.PostRender, nil, "it ends by itself")
	local sum = {}
	for _, l in ipairs(logs) do
		local k, o, v = l:match("^FXCOLOR sum place=(.-) off=([%d%.]+) over=(%-?%d+)")
		if k then sum[k] = { tonumber(o), tonumber(v) } if os.getenv("FXCOLOR_SHOW") then print(l) end end
	end
	check.eq(#water.quads, 0, "nothing is drawn into the water's picture"); check.eq(scale, 0.6, "the exposure is given back")
	for _, mode in ipairs({ "add", "alpha", "minus", "solid" }) do
		local function near(place, way) local s = sum[place .. " way=" .. way .. " mode=" .. mode] return s[1] < 1.6 and s[2] <= 3 end
		check.eq(near("rt", "raw"), true, "rt raw " .. mode); check.eq(near("world", "flat"), true, "world flat " .. mode); check.eq(near("world", "soft"), true, "world soft " .. mode)
		check.eq(near("world", "raw"), false, "the exposure moves raw " .. mode); check.eq(near("rt", "old"), false, "old " .. mode)
	end
	check.eq(logs[#logs], "FXCOLOR done hdr=0 fog=0 exposure=0.60 skipped=_rt_waterreflection")
	for i = #old, 1, -1 do _G[old[i][1]] = old[i][2] end
end)
