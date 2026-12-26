-- cl_townfx.lua under small GMod stubs: when the sun, the smoke and the lens light are drawn and where, and that the engine gets its state back
local check = require("lib.check")
local VM = {} VM.__index = VM
local function V(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, VM) end
VM.__add = function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__sub = function(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
VM.__mul = function(a, k) return V(a.x * k, a.y * k, a.z * k) end
VM.__div = function(a, k) return V(a.x / k, a.y / k, a.z / k) end
function VM:Length() return math.sqrt(self.x ^ 2 + self.y ^ 2 + self.z ^ 2) end
function VM:Dot(b) return self.x * b.x + self.y * b.y + self.z * b.z end
_G.Vector, _G.Color = V, function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
_G.Matrix = function() return { SetScale = function(s, v) s.scale = v.x end, SetTranslation = function(s, v) s.x, s.y = v.x, v.y end, SetUnpacked = function(s, ...) s.m = { ... } end } end
_G.BLEND_SRC_ALPHA, _G.BLEND_ONE, _G.BLENDFUNC_REVERSE_SUBTRACT = 4, 1, 2
_G.MATERIAL_FOG_NONE, _G.MATERIAL_QUADS = "none", "quads"
local hooks, logs, did, cvs, st, fail, dead, now, seen, eye, using
_G.CurTime, _G.RealTime, _G.SysTime = function() return now end, function() return now end, function() return now end
_G.ScrW, _G.ScrH = function() return st.w end, function() return 720 end
_G.EyePos = function() return eye end
_G.EyeAngles = function() return { Right = function() return V(0, -1, 0) end, Up = function() return V(0, 0, 1) end, Forward = function() return V(st.ahead, 0, 0) end } end -- looks along +x
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.hook = { Add = function(ev, id, fn) hooks[ev] = hooks[ev] or {} hooks[ev][id] = fn end, Remove = function(ev, id) if hooks[ev] then hooks[ev][id] = nil end end }
_G.CreateClientConVar = function(n, d) cvs[n] = cvs[n] or d return GetConVar(n) end
_G.GetConVar = function(n) return cvs[n] and { GetBool = function() return tonumber(cvs[n]) ~= 0 end } or nil end
local function act(s) did[#did + 1] = s if fail and s:find(fail, 1, true) then fail = nil error("boom at " .. s, 0) end end
_G.Material = function(n) return { n = n, IsError = function() return n == "gone" end, SetMatrix = function(s, _, m) s.slid = { m.x, m.y } end, SetVector = function(s, _, v) s.colour = V(v.x, v.y, v.z) end } end
_G.Mesh = function() return { BuildFromTriangles = function(_, t) st.built = t end, IsValid = function() return true end, Destroy = function() dead = dead + 1 end, Draw = function()
		if st.model.scale then return act("core " .. st.model.scale) end
		st.faces[#st.faces + 1] = { m = st.model.m, slid = using.slid, colour = using.colour }
		act(using.n .. (st.blend and " dark" or ""))
	end } end
_G.cam = { PushModelMatrix = function(m) st.model = m end, PopModelMatrix = function() assert(st.model) st.model = nil end, IgnoreZ = function(v) st.noZ = v end }
_G.mesh = { Begin = function(_, n) assert(not st.quads) st.quads, st.n, st.c = true, n, {} end, Position = function(v) st.c[#st.c + 1] = { v.x, v.y, v.z } end,
	TexCoord = function(_, u, v) st.c[#st.c].u, st.c[#st.c].v = u, v end, Color = function(r, _, _, a) st.c[#st.c].r, st.c[#st.c].a = r, a act("vertex") end, AdvanceVertex = function() end,
	End = function() assert(st.quads) st.quads = false act("drops " .. using.n) end }
_G.util = { GetPixelVisibleHandle = function() return "eye" end, PixelVisible = function(p, r, h) assert(h == "eye") st.at, st.r = p, r act("look") return seen end }
_G.render = { SetMaterial = function(m) using = m end, GetToneMappingScaleLinear = function() return st.tone end, SetToneMappingScaleLinear = function(v) st.tone = v end, GetFogMode = function() return st.fog end,
	OverrideBlend = function(v, a, b, f) st.blend = v and assert(a == 4 and b == 1 and f == 2) or nil end,
	FogMode = function(v) st.fog = v end, GetRenderTarget = function() return st.target end,
	DrawQuad = function(a, b, c, d, col) st.q = { a, b, c, d } st.col = { col.r, col.g, col.b, col.a } act((st.noZ and "over " or "") .. using.n) end }

local TRI = {} for i = 1, 27 do TRI[i] = i end
local function loop() return { mat = "smoke", len = 10, drops = { 0, 2 }, tris = { 0, 320, 0, 0, -32, 32, 32, 32, -32, -32, 0, 0, 2048, 2048, 200, 200, 200, 0, 4, 320, 0, 128, -32, 32, 32, 32, -32, -32, 0, 0, 2048, 2048, 200, 200, 200, 200 } } end
local function sun() return { at = { 4000, 0, 0 }, core = { mat = "disc", tris = TRI }, halo = { mat = "halo", x = 500, y = 400 }, flash = { mat = "lens", x = 1600, y = 1600, far = 10000, wide = 8000 } } end
local AT = { 100, 200, 300 }
local function load(cv)
	hooks, logs, did, cvs, fail, dead, now, seen, eye = {}, {}, {}, { kh2sora_town_effects = cv }, nil, 0, 100, 1, V(100, 200, 300)
	st = { tone = "theirs", fog = "their fog", w = 1280, ahead = 1 }
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end }
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_townfx.lua"))()
end
local function go(fx, cv) load(cv) KH2Sora.TownFxTake({ fx = fx or { sun = sun(), loops = { loop() } } }, AT, function() end) KH2Sora.TownFxOn() end
local function count() local n = 0 for _, l in pairs(hooks) do for _ in pairs(l) do n = n + 1 end end return n end
local function drawn(...) did, st.faces = {}, {} local a = { ... } if #a == 0 then a = { false, false, false } end for _, f in pairs(hooks.PostDrawTranslucentRenderables or {}) do check.eq(f(a[1], a[2], a[3]), nil) end if not (a[1] or a[3]) then for _, f in pairs(hooks.PreDrawEffects or {}) do check.eq(f(), nil) end end
	check.eq(st.tone, "theirs") check.eq(st.fog, "their fog") check.eq(not st.noZ and not st.quads and not st.model and not st.blend, true, "the engine as it was") return (table.concat(did, " "):gsub("vertex ", "")) end

check.run("taken but not on, nothing here, an older build: no hook; off again and again frees all", function()
	load() check.eq(count(), 0) KH2Sora.TownFxOn() KH2Sora.TownFxOff() check.eq(count(), 0)
	for _, t in ipairs({ {}, { fx = { loops = {} } } }) do KH2Sora.TownFxTake(t, AT, function() end) KH2Sora.TownFxOn() check.eq(count(), 0) check.eq(#logs, 0) KH2Sora.TownFxOff() end
	go() check.eq(count(), 2) check.eq(logs[1], "TOWN effects sun=1 loops=1 drops=1") KH2Sora.TownFxOff() check.eq(count(), 0) check.eq(dead, 1) KH2Sora.TownFxOff() check.eq(dead, 1)
end)

check.run("the sun with the sky, small and at its place; then the smoke by depth, the lens light over everything", function()
	go() KH2Sora.TownFxSky(100) check.eq(table.concat(did, " "), "core 0.01 halo") check.near(st.q[1].x, 40, 1e-9) check.near(st.q[1].y, 5, 1e-9) check.near(st.q[1].z, 4, 1e-9) check.near(st.q[3].y, -5, 1e-9)
	check.eq(drawn(), "drops smoke look over lens")
	check.near(st.at.x, 4100, 1e-9) check.near(st.at.z, 300, 1e-9) check.near(st.r, 72, 1e-9) check.near(st.q[1].z, 1900, 1e-6)
	check.near(st.col[1], 255 * 0.6, 1e-6) check.eq(st.col[4], 255)
end)

check.run("the smoke: its drop at its step, its four corners towards the eye, its part of the picture; between the steps only when asked", function()
	go({ loops = { loop() } }) now = 100 + 2 / 30 + 0.02 check.eq(drawn(), "drops smoke")
	check.eq(st.n, 1) check.eq(#st.c, 4) local a, c = st.c[1], st.c[3]
	check.near(a[1], 110, 1e-9) check.near(a[2], 201, 1e-9) check.near(a[3], 303, 1e-6) check.near(c[2], 199, 1e-9) check.near(c[3], 301, 1e-6) check.eq(a.u, 0) check.eq(c.u, 0.5) check.eq(c.v, 0.5) check.near(a.a, 100, 1e-6)
	cvs.kh2sora_fx_smooth = "1" drawn() check.near(st.c[1][3], 303.6, 1e-6)
	now = 100 + 7 / 30 check.eq(drawn(), "", "none there: nothing is drawn")
	now = 100 KH2Sora.MapDim = function() return 0.5, 0.5, 0.5 end drawn() check.near(st.c[1].r, 100, 1e-6, "a Limit makes it darker too")
end)

local function face(o)
	local l = { mat = "disc", how = "add", face = "eye", at = { 10, 20, 30 }, tris = TRI }
	for k, v in pairs(o or {}) do l[k] = v end
	return l
end
check.run("shapes that face the eye: at their place, before the drops, in the table's order; slid, turned, dark ones blended so", function()
	go({ loops = { loop() }, faces = { face({ mat = "rim", how = "alpha" }), face({ mat = "swirl", how = "sub", u = 0.25, v = 0, turn = math.pi / 120 }), face({ mat = "beam", face = "still", at = false, bright = true }) } })
	now = 1 + 1 / 60
	check.eq(drawn(), "rim swirl dark beam drops smoke") check.eq(logs[1], "TOWN effects sun=0 loops=1 drops=1 faces=3")
	local a, b, c = st.faces[1], st.faces[2], st.faces[3]
	check.eq(table.concat(a.m, " "), "0 0 1 110 -1 0 0 220 0 1 0 330 0 0 0 1") check.eq(a.slid, nil) check.near(a.colour.x, 1, 1e-9)
	check.near(b.slid[1], 0.25, 1e-6) check.near(b.m[5], -math.cos(61 * math.pi / 120), 1e-6)
	check.eq(table.concat(c.m, " "), "1 0 0 100 0 1 0 200 0 0 1 300 0 0 0 1", "still: the area's own axes") check.near(c.colour.x, 255 / 128, 1e-6)
	KH2Sora.MapDim = function() return 0.5, 1, 1 end drawn() check.eq(st.faces[1].colour.x < 1, true, "a Limit makes it darker too")
	KH2Sora.TownFxOff() check.eq(dead, 3)
	go({ faces = { face() } }) check.eq(count(), 1) for _, at in ipairs({ "disc" }) do fail = at drawn() check.eq(#logs, 2) check.eq(drawn(), "") end
	go({ faces = { face({ how = "sub" }) } }) fail = "dark" drawn() check.eq(#logs, 2)
	go({ faces = { face({ tris = { 1 } }) } }) check.eq(count(), 0) check.eq(#logs, 1)
end)

check.run("cl_townorder.lua draws the smoke with the town: then not once more in that view; the lens light alone is left, after every effect", function()
	go() KH2Sora.TownView = 3 did = {} KH2Sora.TownFxSmoke(false, true, false) check.eq((table.concat(did, " "):gsub("vertex ", "")), "drops smoke") check.eq(drawn(), "look over lens")
	KH2Sora.TownView = 4 check.eq(drawn(), "drops smoke look over lens", "nobody drew it: as before") KH2Sora.TownView = nil
	KH2Sora.TownFxOff() check.eq(KH2Sora.TownFxSmoke, nil)
end)

check.run("behind Axel's wall of fire it is dark (cl_bossdark.lua): so is the sun's light in the lens", function()
	go() KH2Sora.BossDark = { light = function() return 0.25 end } check.eq(drawn(), "drops smoke look over lens") check.near(st.col[1], 255 * 0.6 * 0.25, 1) KH2Sora.BossDark = nil drawn() check.near(st.col[1], 255 * 0.6, 1e-6)
end)

check.run("the time of the sun and the lens light is counted with one picture, not with all since the last look", function()
	local clock, on = 0, false local sys, cv = SysTime, GetConVar _G.SysTime = function() clock = clock + 0.001 return clock end
	_G.GetConVar = function(n) if n == "kh2sora_debug_fx_cost" then return { GetBool = function() return on end } end return cv(n) end
	go() for _ = 1, 500 do KH2Sora.TownFxSky(100) drawn() end on = true KH2Sora.TownFxSky(100) drawn() _G.SysTime, _G.GetConVar = sys, cv
	local ms = tonumber(logs[#logs]:match("max=([%d.]+) ms")) check.eq(ms ~= nil and ms < 10, true, logs[#logs])
end)

check.run("its own hook asks for the town first, as every effect hook of ours", function()
	go() local at KH2Sora.TownView = 5 KH2Sora.TownOrder = { first = function(a, b, c) at = #did .. tostring(a) .. tostring(b) .. tostring(c) KH2Sora.TownFxSmoke(a, b, c) end }
	check.eq(drawn(false, true, false), "drops smoke look over lens", "once") check.eq(at, "0falsetruefalse") KH2Sora.TownOrder, KH2Sora.TownView = nil, nil
end)

check.run("the lens light: not when the sun is covered, behind him, or in another view than the screen's", function()
	go({ sun = sun() }) seen = 0 check.eq(drawn(), "look") seen = 0.5 check.eq(drawn(), "look over lens") check.near(st.col[1], 127.5 * 0.6, 1e-6)
	st.ahead = -1 check.eq(drawn(), "", "not even a look") st.ahead = 1 st.target = "mirror" check.eq(drawn(), "") st.target = nil st.w = 300 check.eq(drawn(), "") st.w = 1280 check.eq(drawn(), "look over lens")
end)

check.run("not in the depth's own pass, the sky's, a boss's arena, switched off: at once and back again", function()
	go() check.eq(drawn(true, false, false), "") check.eq(drawn(false, true, true), "") check.eq(drawn(false, true, false) ~= "", true, "gm_twilight_town calls its main pass a sky")
	KH2Sora.ArenaDraw = function() end check.eq(drawn(), "") KH2Sora.TownFxSky(100) check.eq(#did, 0) KH2Sora.ArenaDraw = nil
	cvs.kh2sora_town_effects = "0" check.eq(drawn(), "") KH2Sora.TownFxSky(100) check.eq(#did, 0) cvs.kh2sora_town_effects = "1" check.eq(drawn(), "drops smoke look over lens")
end)

check.run("several areas: only the seen one's sun; a neighbour is taken and freed beside it", function()
	go() local near = {} KH2Sora.TownFxTake({ fx = { loops = { loop() } } }, { 9000, 0, 0 }, function() end, near) check.eq(drawn(), "drops smoke look over lens") check.near(st.c[1][1], 110, 1e-9)
	KH2Sora.TownFxShow(near.fx) check.eq(drawn(), "drops smoke") check.near(st.c[1][1], 9010, 1e-9) KH2Sora.TownFxSky(100) check.eq(#did, 1 + 4) check.eq(dead, 0, "shown is not freed")
	KH2Sora.TownFxShow(nil) check.eq(count(), 0) KH2Sora.TownFxShow(near.fx) check.eq(count(), 1) KH2Sora.TownFxFree(near.fx) check.eq(count(), 0) KH2Sora.TownFxOff()
end)

check.run("an error: said once, all is as before, no more of it; a broken table or a lost picture: none of them, the town goes on", function()
	for _, at in ipairs({ "vertex", "look", "over lens", "drops smoke" }) do go() fail = at drawn() check.eq(logs[2]:sub(1, 29), "TOWN effects off: error: boom") check.eq(drawn(), "") check.eq(#logs, 2) end
	-- several areas: not tried again with each area he walks into; once the town is built again
	go() local near = {} KH2Sora.TownFxTake({ fx = { loops = { loop() } } }, AT, function() end, near) fail = "vertex" drawn() check.eq(#logs, 2)
	KH2Sora.TownFxShow(near.fx) check.eq(drawn(), "") KH2Sora.TownFxShow(nil) KH2Sora.TownFxShow(near.fx) check.eq(drawn(), "") check.eq(count(), 0) check.eq(#logs, 2, "said once")
	KH2Sora.TownFxOff() KH2Sora.TownFxTake({ fx = { loops = { loop() } } }, AT, function() end) KH2Sora.TownFxOn() check.eq(drawn(), "drops smoke")
	go() fail = "core" KH2Sora.TownFxSky(100) check.eq(st.model, nil) check.eq(drawn(), "") check.eq(#logs, 2)
	for _, f in ipairs({ function(t) t.sun.at = nil end, function(t) t.sun.core.tris = { 1 } end, function(t) t.sun.halo.x = 0 / 0 end, function(t) t.sun.flash.far = nil end, function(t) t.sun.core.mat = "gone" end,
		function(t) t.loops[1].tris[4] = nil end, function(t) t.loops[1].mat = nil end }) do
		local t = { sun = sun(), loops = { loop() } } f(t) go(t) check.eq(count(), 0) check.eq(#logs, 1) check.eq(logs[1]:find("this area's do not come", 1, true) ~= nil, true)
	end
end)

check.run("near a passage: both areas' smoke, each at its place, one sun; the other way round nothing is lost, and nothing is freed", function()
	go() local near = {} KH2Sora.TownFxTake({ fx = { sun = sun(), loops = { loop() } } }, { 9000, 0, 0 }, function() end, near)
	local own = {} KH2Sora.TownFxTake({ fx = { loops = { loop() } } }, { 500, 0, 0 }, function() end, own)
	KH2Sora.TownFxShow(own.fx, near.fx) check.eq(count(), 1) check.eq(drawn(), "drops smoke drops smoke", "no sun of the other's") check.near(st.c[1][1], 9010, 1e-9) local n = #did KH2Sora.TownFxSky(100) check.eq(#did, n)
	local said = #logs KH2Sora.TownFxShow(near.fx, own.fx) check.eq(drawn(), "drops smoke drops smoke") check.near(st.c[1][1], 510, 1e-9) n = #did KH2Sora.TownFxSky(100) check.eq(#did > n, true, "his sun now")
	KH2Sora.TownFxShow(near.fx, nil) check.eq(drawn(), "drops smoke")
	local none = {} KH2Sora.TownFxTake({ fx = {} }, AT, function() end, none) KH2Sora.TownFxShow(none.fx, own.fx) check.eq(drawn(), "drops smoke", "only the other has any")
	KH2Sora.TownFxShow(none.fx, own.fx) check.eq(count(), 1) KH2Sora.TownFxFree(own.fx) check.eq(drawn(), "", "the other one goes") KH2Sora.TownFxShow(none.fx, nil) check.eq(count(), 0)
	KH2Sora.TownFxShow(near.fx, own.fx) KH2Sora.TownFxOff() check.eq(count(), 0)
end)
