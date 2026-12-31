-- cl_townglow.lua under small GMod stubs: when it glows, the order of its steps, that the screen gets back what it had and the engine its state, whatever goes wrong
local check = require("lib.check")
local hooks, logs, did, st, cvs, view, fail, mats, made, dead, now
local function V(x, y, z) return { x = x or 0, y = y or 0, z = z or 0 } end
_G.Vector, _G.Angle, _G.Color = V, function() return {} end, function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
_G.Matrix = function() return { SetScale = function(s, v) s.scale = v.x end, SetTranslation = function(s, v) s.at = v end } end
for i, n in ipairs({ "MATERIAL_FOG_NONE", "MATERIAL_QUADS", "RT_SIZE_LITERAL", "MATERIAL_RT_DEPTH_NONE", "IMAGE_FORMAT_BGRA8888", "BLEND_ZERO", "BLEND_ONE", "BLENDFUNC_ADD" }) do _G[n] = n end
for _, n in ipairs({ "ALWAYS", "EQUAL", "NOTEQUAL", "KEEP", "REPLACE", "ZERO" }) do _G["STENCIL_" .. n] = n end
_G.CurTime, _G.RealTime, _G.SysTime = function() return now end, function() return now end, function() return now end
_G.EyePos, _G.EyeAngles = function() return V(100, 200, 300) end, function() return "eye" end
_G.ScrW, _G.ScrH = function() return view.w end, function() return view.h end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.hook = { Add = function(ev, id, fn) hooks[ev] = hooks[ev] or {} hooks[ev][id] = fn end, Remove = function(ev, id) if hooks[ev] then hooks[ev][id] = nil end end }
_G.CreateClientConVar = function(n, d) cvs[n] = cvs[n] or d return { GetBool = function() return tonumber(cvs[n]) ~= 0 end } end
_G.GetConVar = function(n) return cvs[n] and { GetBool = function() return tonumber(cvs[n]) ~= 0 end } or nil end

local function act(s) -- one step of the engine's: noted, and it may fail
	did[#did + 1] = s
	if fail and s:find(fail, 1, true) then
		if not fail:find("scene", 1, true) then fail = nil end
		error("boom at " .. s, 0)
	end
end
local function texture(n, w, h) return { n = n, GetName = function() return n end, IsError = function() return false end, Width = function() return w end, Height = function() return h end } end
local SCREEN = { [0] = texture("screen0", 1280, 720), [1] = texture("screen1", 1280, 720) }
_G.GetRenderTargetEx = function(n, w, h, size, depth, flags, _, form)
	assert(size == "RT_SIZE_LITERAL" and depth == "MATERIAL_RT_DEPTH_NONE" and flags == 268 and form == "IMAGE_FORMAT_BGRA8888")
	if view.noTarget then return view.noTarget == "nil" and nil or texture(n, 16, 16) end
	return texture(n:match("_([ab])_"), w, h)
end
_G.CreateMaterial = function(n, _, kv)
	assert(kv["$linearwrite"] == 1 and kv["$gammacolorread"] == 1 and kv["$ignorez"] == 1 and kv["$nofog"] == 1, "in the pictures' own numbers")
	return { n = n, kv = kv, IsError = function() return false end, SetTexture = function(s, _, t) s.tex = t.n end }
end
_G.Material = function(n) return { n = n, tex = n, IsError = function() return n == "gone" end } end
_G.Mesh = function() made = made + 1 return { BuildFromTriangles = function() end, IsValid = function() return true end, Destroy = function() dead = dead + 1 end,
	Draw = function() assert(st.stencil == "ALWAYS REPLACE" and st.blend == "BLEND_ZERO BLEND_ONE" and st.noWrite and st.model, "a lamp leaves its mark and nothing else") act("lamp") end } end
local using
local function nest(t, name) t[#t + 1] = name end
local function unnest(t, name) assert(table.remove(t) == name, "closed in another order: " .. name) end
_G.cam = { Start3D = function() nest(st.open, "3D") end, End3D = function() unnest(st.open, "3D") end, Start2D = function() nest(st.open, "2D") end, End2D = function() unnest(st.open, "2D") end,
	PushModelMatrix = function(m) nest(st.open, "model") st.model = m end, PopModelMatrix = function() unnest(st.open, "model") st.model = nil end }
_G.mesh = { Begin = function(_, n) assert(n == 2) nest(st.open, "quads") st.quad = {} end, Position = function() end, TexCoord = function(_, u, v) st.quad[#st.quad + 1] = { u, v } end,
	Color = function(_, _, _, a) st.quad[#st.quad].a = a end, AdvanceVertex = function() end,
	End = function() unnest(st.open, "quads") act("step " .. using.tex .. ">" .. st.page[#st.page]) end }
_G.render = {
	GetRenderTarget = function() return view.target end, GetScreenEffectTexture = function(i) return SCREEN[i] end,
	CopyRenderTargetToTexture = function(t) act("copy " .. t.n .. (st.black and " marked" or " whole")) end,
	ClearStencil = function() st.stencilClean = true end, SetStencilEnable = function(v) st.on = v end, SetStencilWriteMask = function() end, SetStencilTestMask = function() end,
	SetStencilReferenceValue = function(v) st.ref = v end, SetStencilFailOperation = function() end, SetStencilZFailOperation = function() end,
	SetStencilCompareFunction = function(v) st.cmp = v st.stencil = v .. " " .. (st.pass or "") end, SetStencilPassOperation = function(v) st.pass = v st.stencil = (st.cmp or "") .. " " .. v end,
	OverrideBlend = function(v, a, b) st.blend = v and a .. " " .. b or nil end, OverrideDepthEnable = function(v, w) st.noWrite = v and not w end,
	OverrideAlphaWriteEnable = function(v, w) st.noAlpha = v and not w end,
	ClearBuffersObeyStencil = function(r, g, b, _, depth) assert(r + g + b == 0 and depth == false and st.on and st.stencil == "NOTEQUAL KEEP") act("black") st.black = true end,
	Clear = function(_, _, _, a) assert(#st.page > 0 and a == 255, "never the screen; the small picture's own alpha is whole") end,
	PushRenderTarget = function(t) nest(st.open, "page") st.page[#st.page + 1] = t.n end, PopRenderTarget = function() unnest(st.open, "page") st.page[#st.page] = nil end,
	SetMaterial = function(m) using = m end,
	DrawScreenQuad = function()
		assert(st.fog == "MATERIAL_FOG_NONE" and st.tone.x == 1 and not st.on)
		assert(#st.page == 0 or st.noAlpha, "the screen's alpha does not come along")
		act("sheet " .. using.tex .. ">" .. (st.page[#st.page] or "screen"))
		if using.tex == "screen0" and #st.page == 0 then st.black = false end
	end,
	GetToneMappingScaleLinear = function() return V(5, 5, 5) end, SetToneMappingScaleLinear = function(v) st.tone = v end, -- (the map's exposure, whatever is set)
	GetFogMode = function() return st.fog end, FogMode = function(v) st.fog = v end,
}

local TRI = {} for i = 1, 27 do TRI[i] = i end
local AT = { 1100, 200, 300 }
local function load(cv)
	hooks, logs, did, cvs, view, fail, made, dead, now = {}, {}, {}, { kh2sora_town_glow = cv }, { w = 1280, h = 720 }, nil, 0, 0, 10
	st = { open = {}, page = {}, tone = V(1, 1, 1), fog = "theirs", on = false, noWrite = false, noAlpha = false }
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end,
		TownSkyMark = function(once) assert(st.blend and st.noWrite and st.on and st.stencil == (once and "EQUAL ZERO" or "ALWAYS REPLACE")) st.sky = true act(once and "ground" or "dome") st.sky = false end,
		TownSkyBack = function() st.sky = false end }
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_townglow.lua"))()
end
local function go(t, cv)
	load(cv)
	KH2Sora.TownGlowTake(t or { glow = { on = true, lists = { { mat = "lamp", tris = TRI } } } }, AT, function() end)
	KH2Sora.TownGlowOn()
end
local function count() local n = 0 for _, l in pairs(hooks) do for _ in pairs(l) do n = n + 1 end end return n end
local function done() for _, f in pairs(hooks.PostDrawEffects or {}) do check.eq(f(), nil, "never an answer") end end
local function same(what) -- the engine as it was
	check.eq(#st.open, 0, what) check.eq(st.tone.x, 1, what .. ": the HUD comes next, not under the map's exposure") check.eq(st.fog, "theirs", what) check.eq(st.on, false, what) check.eq(st.blend, nil, what)
	check.eq(st.noWrite, false, what) check.eq(st.noAlpha, false, what) check.eq(st.black ~= true, true, "the screen has its picture again: " .. what) check.eq(st.stencilClean, true, what) check.eq(st.stencil, "ALWAYS KEEP", what) check.eq(st.ref, 0, what) check.eq(st.sky ~= true, true, what)
end

check.run("outside the town nothing stands; taken but not on: no hook; off again and again", function()
	load() check.eq(count(), 0) check.eq(KH2Sora.TownGlowSky(), "bright") KH2Sora.TownGlowOn() check.eq(count(), 0) KH2Sora.TownGlowOff() KH2Sora.TownGlowOff()
	KH2Sora.TownGlowTake({ glow = { lists = { { mat = "lamp", tris = TRI } } } }, AT, function() end) check.eq(count(), 0) check.eq(made, 1)
	KH2Sora.TownGlowOn() KH2Sora.TownGlowOn() check.eq(count(), 1) KH2Sora.TownGlowOff() check.eq(count(), 0) check.eq(dead, 1) check.eq(#logs, 0)
end)

check.run("one picture: copy, marks, all else black, small, twelve soft steps, the screen's own back, the glow over it", function()
	go() check.eq(KH2Sora.TownGlowSky(), "glow") done()
	check.eq(table.concat(did, " | "), "copy screen0 whole | dome | ground | lamp | black | copy screen1 marked | sheet screen0>screen | sheet screen1>a"
		.. (" | step a>b | step b>a"):rep(6) .. " | sheet a>screen")
	same("after it") check.eq(logs[1], "TOWN glow size=320x180 lamps=1") now = 11 KH2Sora.TownGlowSky() done() check.eq(#logs, 1, "said once")
	check.eq(st.quad[1].a, 255) check.eq(st.quad[5].a, 127) check.near(st.quad[5][2], 3 / 104, 1e-9, "KH2's last step: from the third line on") check.near(st.quad[7][2], 1, 1e-9)
end)

check.run("a lamp lies a little nearer than the town's own face, towards the eye", function()
	go() KH2Sora.TownGlowSky()
	local m local push = cam.PushModelMatrix cam.PushModelMatrix = function(a) m = a push(a) end done() cam.PushModelMatrix = push
	check.near(m.scale, 0.998, 1e-9) check.near(m.at.x, 100 + 1000 * 0.998, 1e-6) check.near(m.at.y, 200, 1e-6)
end)

check.run("the switch works at once; off, a mirror, a view in a corner: the sky evenly brighter, and nothing is drawn", function()
	go() cvs.kh2sora_town_glow = "0" check.eq(KH2Sora.TownGlowSky(), "bright") done() cvs.kh2sora_town_glow = "1" check.eq(KH2Sora.TownGlowSky(), "glow") done() check.eq(#did > 5, true) did = {}
	view.target = "mirror" check.eq(KH2Sora.TownGlowSky(), "bright") done() view.target = nil
	view.w = 320 check.eq(KH2Sora.TownGlowSky(), "bright") done() view.w = 1280
	check.eq(#did, 0)
end)

check.run("a mirror inside the screen's picture: its end is not ours, ours comes later", function()
	go() check.eq(KH2Sora.TownGlowSky(), "glow") view.target = "mirror" check.eq(KH2Sora.TownGlowSky(), "bright") done() check.eq(#did, 0) view.target = nil done() check.eq(#did > 5, true)
end)

-- cl_arena.lua's own order: ArenaDraw stands from one Think to another; ArenaCovers is true only while the map is drawn, never at the sky and never at the end
check.run("a boss's arena is on: no glow over it, faded in or not, and none when it breaks off in the middle", function()
	for _, breaks in ipairs({ false, true }) do
		go() local covers = false
		KH2Sora.ArenaDraw, KH2Sora.ArenaCovers = function() end, function() return covers end
		check.eq(KH2Sora.TownGlowSky(), "bright") covers = true KH2Sora.TownGlowTown() covers = false
		if breaks then KH2Sora.ArenaDraw, KH2Sora.ArenaCovers = nil, nil end
		done() check.eq(#did, 0) check.eq(#logs, 0)
		KH2Sora.ArenaDraw, KH2Sora.ArenaCovers = nil, nil check.eq(KH2Sora.TownGlowSky(), "glow", "after the fight") done() check.eq(#did > 5, true)
	end
end)

check.run("a picture whose end never came, then an arena: nothing left over is drawn on it; a mirror's sky changes nothing for the screen's", function()
	go() check.eq(KH2Sora.TownGlowSky(), "glow") KH2Sora.ArenaDraw = function() end check.eq(KH2Sora.TownGlowSky(), "bright") done() check.eq(#did, 0) KH2Sora.ArenaDraw = nil
	check.eq(KH2Sora.TownGlowSky(), "glow") view.target = "mirror" check.eq(KH2Sora.TownGlowSky(), "bright") view.target = nil done() check.eq(#did > 5, true)
end)

check.run("no sky in view (the engine leaves it out): the lamps still shine, and only they", function()
	go() KH2Sora.TownGlowTown() done()
	check.eq(table.concat(did, " "):find("dome"), nil) check.eq(table.concat(did, " "):find("ground"), nil) check.eq(did[2], "lamp") check.eq(did[#did], "sheet a>screen") same("lamps alone")
	did = {} for _ = 1, 9 do KH2Sora.TownGlowSky() KH2Sora.TownGlowTown() done() end check.eq(#logs, 1, "one picture asks twice: nothing missed") check.eq(did[2], "dome")
	go({}) KH2Sora.TownGlowTown() done() check.eq(#did, 0, "no lamps: nothing to do")
	go(nil, "0") KH2Sora.TownGlowTown() done() check.eq(#did, 0) go() view.target = "mirror" KH2Sora.TownGlowTown() view.target = nil done() check.eq(#did, 0)
end)

check.run("no picture to be had, or of another size: today's way, one line", function()
	for _, how in ipairs({ "nil", "small" }) do
		go() view.noTarget = how check.eq(KH2Sora.TownGlowSky(), "bright") check.eq(KH2Sora.TownGlowSky(), "bright") done()
		check.eq(#did, 0) check.eq(#logs, 1) check.eq(logs[1]:find("TOWN glow off: no picture of 320x180", 1, true) ~= nil, true, logs[1])
	end
	go() KH2Sora.TownGlowOff() view.w = 40 KH2Sora.TownGlowTake({}, AT, function() end) KH2Sora.TownGlowOn() check.eq(KH2Sora.TownGlowSky(), "bright") check.eq(#logs, 1)
end)

check.run("an error at any place: the screen has its picture, the engine its state, one line, today's way from then on", function()
	for _, at in ipairs({ "copy screen0", "dome", "ground", "lamp", "black", "copy screen1", "sheet screen1", "step a", "step b", "sheet a" }) do
		go() KH2Sora.TownGlowSky() fail = at done() same(at) check.eq(#logs, 1, at) check.eq(KH2Sora.TownGlowSky(), "bright", at) done() check.eq(#logs, 1, at)
	end
end)

check.run("the end of the picture never comes: after three pictures today's way", function()
	go() for _ = 1, 3 do check.eq(KH2Sora.TownGlowSky(), "glow") end check.eq(KH2Sora.TownGlowSky(), "bright") check.eq(#logs, 1) check.eq(KH2Sora.TownGlowSky(), "bright")
	go() for _ = 1, 9 do check.eq(KH2Sora.TownGlowSky(), "glow") done() end check.eq(#logs, 1)
end)

check.run("several areas: a neighbour's is taken and freed without touching the one that is seen; each has its own lamps and place; one set of pictures", function()
	go() check.eq(KH2Sora.TownGlowSky(), "glow") done()
	local near, last = {}, #logs
	KH2Sora.TownGlowTake({ glow = { on = true, lists = { { mat = "lamp2", tris = TRI }, { mat = "lamp3", tris = TRI } } } }, { 9000, 0, 0 }, function() end, near)
	check.eq(near.glow ~= nil, true) did = {} check.eq(KH2Sora.TownGlowSky(), "glow", "the one that is seen goes on") done() check.eq(select(2, table.concat(did, " "):gsub("lamp", "")), 1) check.eq(dead, 0)
	local bare, none = {}, {} KH2Sora.TownGlowTake({ glow = { on = false } }, AT, function() end, bare)
	KH2Sora.TownGlowShow(near.glow) check.eq(count(), 1) did = {} KH2Sora.TownGlowSky() local m local push = cam.PushModelMatrix cam.PushModelMatrix = function(a) m = a push(a) end done() cam.PushModelMatrix = push
	check.eq(select(2, table.concat(did, " "):gsub("lamp", "")), 2) check.near(m.at.x, 100 + 8900 * 0.998, 1e-6) same("shown") check.eq(dead, 0, "shown is not freed") check.eq(made, 3)
	KH2Sora.TownGlowShow(bare.glow) check.eq(KH2Sora.TownGlowSky(), "plain") check.eq(count(), 0)
	KH2Sora.TownGlowShow(nil) check.eq(KH2Sora.TownGlowSky(), "bright") check.eq(count(), 0) check.eq(#did > 0, true)
	KH2Sora.TownGlowShow(near.glow) KH2Sora.TownGlowSky() KH2Sora.TownGlowShow(nil) did = {} done() check.eq(#did, 0, "nothing left over")
	KH2Sora.TownGlowFree(near.glow) check.eq(dead, 2) KH2Sora.TownGlowFree(bare.glow) KH2Sora.TownGlowOff() check.eq(dead, 2) check.eq(last >= 1, true)
	go() KH2Sora.TownGlowTake({ glow = { lists = { { mat = "lamp", tris = TRI } } } }, AT, function() end, near) KH2Sora.TownGlowFree(near.glow) check.eq(dead, 1) check.eq(KH2Sora.TownGlowSky(), "glow")
end)
check.run("several areas and another screen size: the small pictures follow it, and what failed on the old one is tried anew", function()
	go() KH2Sora.TownGlowSky() done() check.eq(logs[1], "TOWN glow size=320x180 lamps=1")
	local near = {} KH2Sora.TownGlowTake({}, AT, function() end, near) KH2Sora.TownGlowShow(near.glow) check.eq(KH2Sora.TownGlowSky(), "glow") done() check.eq(#logs, 1, "the same size: said once")
	KH2Sora.TownGlowFree(near.glow) view.w, view.h = 800, 600 -- (the loader frees all and builds anew: TownGlowOff never comes)
	near = {} KH2Sora.TownGlowTake({}, AT, function() end, near) KH2Sora.TownGlowShow(near.glow) check.eq(KH2Sora.TownGlowSky(), "glow") done() check.eq(logs[2], "TOWN glow size=200x150 lamps=0")
	view.noTarget, view.w = "nil", 1024 KH2Sora.TownGlowFree(near.glow) near = {} KH2Sora.TownGlowTake({}, AT, function() end, near) KH2Sora.TownGlowShow(near.glow) check.eq(KH2Sora.TownGlowSky(), "bright") check.eq(#logs, 3)
	view.noTarget, view.w = nil, 1280 KH2Sora.TownGlowShow(nil) KH2Sora.TownGlowShow(near.glow) check.eq(KH2Sora.TownGlowSky(), "glow", "another size: tried anew")
end)
check.run("no render target: said once, whatever areas come and go", function()
	go() view.noTarget = "nil" local near = {} KH2Sora.TownGlowTake({}, AT, function() end, near) check.eq(KH2Sora.TownGlowSky(), "bright") check.eq(#logs, 1)
	KH2Sora.TownGlowShow(near.glow) check.eq(KH2Sora.TownGlowSky(), "bright") KH2Sora.TownGlowShow(nil) KH2Sora.TownGlowShow(near.glow) check.eq(KH2Sora.TownGlowSky(), "bright") check.eq(#logs, 1)
end)

check.run("a room without KH2's glow: once, and nothing more", function()
	go({ glow = { on = false, lists = { { mat = "lamp", tris = TRI } } } }) check.eq(KH2Sora.TownGlowSky(), "plain") check.eq(count(), 0) check.eq(made, 0)
end)

check.run("an older table: the sky glows, no lamps; broken lamps cost only themselves", function()
	go({}) check.eq(KH2Sora.TownGlowSky(), "glow") done() check.eq(logs[1], "TOWN glow size=320x180 lamps=0") check.eq(table.concat(did, " "):find("lamp"), nil)
	go({ glow = { on = true, lists = { { mat = "lamp", tris = TRI }, { mat = "lamp", tris = { 1, 2 } } } } }) check.eq(KH2Sora.TownGlowSky(), "glow") check.eq(made, dead) check.eq(#logs, 1)
	go({ glow = { on = true, lists = { { mat = "gone", tris = TRI } } } }) check.eq(made, 0) check.eq(KH2Sora.TownGlowSky(), "glow")
end)

check.run("near a passage: the lamps of both areas, each at its place, also from a room without a glow", function()
	go() local function lamps_(n) return select(2, table.concat(did, " "):gsub("lamp", "")) end
	local a, b, none = {}, {}, {}
	KH2Sora.TownGlowTake({ glow = { on = true, lists = { { mat = "lamp1", tris = TRI } } } }, AT, function() end, a)
	KH2Sora.TownGlowTake({ glow = { on = true, lists = { { mat = "lamp2", tris = TRI }, { mat = "lamp3", tris = TRI } } } }, { 9000, 0, 0 }, function() end, b)
	KH2Sora.TownGlowTake({ glow = { on = false } }, AT, function() end, none)
	local at, push = {}, cam.PushModelMatrix cam.PushModelMatrix = function(m) at[#at + 1] = m.at.x push(m) end
	KH2Sora.TownGlowShow(a.glow, b.glow) did = {} KH2Sora.TownGlowSky() done() check.eq(lamps_(), 3) check.eq(#at, 2) check.near(at[2] - at[1], (9000 - AT[1]) * 0.998, 1e-6) same("both")
	KH2Sora.TownGlowShow(b.glow, a.glow) did = {} KH2Sora.TownGlowSky() done() check.eq(lamps_(), 3, "over the middle") check.eq(count(), 1)
	KH2Sora.TownGlowShow(b.glow, nil) did = {} KH2Sora.TownGlowSky() done() check.eq(lamps_(), 2)
	KH2Sora.TownGlowShow(none.glow, b.glow) did = {} check.eq(KH2Sora.TownGlowSky(), "plain") KH2Sora.TownGlowTown() done() check.eq(lamps_(), 2, "a room without one") same("plain")
	KH2Sora.TownGlowFree(b.glow) did = {} KH2Sora.TownGlowTown() done() check.eq(#did, 0) KH2Sora.TownGlowShow(none.glow, nil) check.eq(count(), 0)
	KH2Sora.TownGlowShow(none.glow, none.glow) KH2Sora.TownGlowTown() done() check.eq(#did, 0) cam.PushModelMatrix = push KH2Sora.TownGlowOff()
end)

-- D-BOSS-504: a boss's room (cl_arena.lua) asks for the same glow at the end of its picture; what is marked, the room says
local function marks() assert(st.stencil == "ALWAYS REPLACE" and st.blend == "BLEND_ZERO BLEND_ONE" and st.noWrite and st.on, "a mark and nothing else") act("heart") return true end
check.run("a boss's room: the same steps with its own marks, without a town; said once; the switch and a mirror: nothing", function()
	load() check.eq(KH2Sora.GlowRoom(marks), true)
	check.eq(table.concat(did, " | "), "copy screen0 whole | heart | black | copy screen1 marked | sheet screen0>screen | sheet screen1>a" .. (" | step a>b | step b>a"):rep(6) .. " | sheet a>screen")
	same("a room") check.eq(count(), 0) check.eq(logs[1], "ARENA glow size=320x180") KH2Sora.GlowRoom(marks) check.eq(#logs, 1)
	did = {} cvs.kh2sora_town_glow = "0" KH2Sora.GlowRoom(marks) check.eq(#did, 0) cvs.kh2sora_town_glow = "1" view.target = "mirror" KH2Sora.GlowRoom(marks) check.eq(#did, 0) view.target = nil
	view.w, view.h = 800, 600 KH2Sora.GlowRoom(marks) check.eq(#did > 5, true, "another screen size") check.eq(logs[2], "ARENA glow size=200x150")
end)
check.run("a boss's room in which nothing is marked: the picture stays as it is, no small ones", function()
	-- the figures' marks are other files' drawing: whatever one of them puts back, the steps after it and the HUD are under no exposure
	local seen load() local copy = render.CopyRenderTargetToTexture render.CopyRenderTargetToTexture = function(...) seen = st.tone.x copy(...) end
	KH2Sora.GlowRoom(function() render.SetToneMappingScaleLinear(render.GetToneMappingScaleLinear()) return true end)
	render.CopyRenderTargetToTexture = copy check.eq(seen, 1, "the steps after the marks") same("a figure that puts the map's exposure back")
	load() KH2Sora.GlowRoom(function() return false end) check.eq(table.concat(did, " "):find("step"), nil) check.eq(table.concat(did, " "):find("black"), nil) same("none")
end)
check.run("a boss's room and an error at any place: the picture and the engine as they were, one line, no more of it; another screen size tries anew", function()
	for _, at in ipairs({ "copy screen0", "heart", "black", "copy screen1", "sheet screen1", "step a", "sheet a" }) do
		load() fail = at check.eq(KH2Sora.GlowRoom(marks), false, at) same(at) check.eq(#logs, 1, at) check.eq(logs[1]:find("ARENA glow off: ", 1, true), 1, at) did = {} KH2Sora.GlowRoom(marks) check.eq(#did, 0, at) check.eq(#logs, 1, at)
	end
	load() view.noTarget = "nil" KH2Sora.GlowRoom(marks) check.eq(#logs, 1) view.noTarget = nil KH2Sora.GlowRoom(marks) check.eq(#did, 0) view.w = 1024 KH2Sora.GlowRoom(marks) check.eq(#did > 5, true)
end)
check.run("the town before and after a boss's room of another size: its own small pictures", function()
	go() KH2Sora.TownGlowSky() done() KH2Sora.ArenaDraw = function() end view.w, view.h = 800, 600 KH2Sora.GlowRoom(marks) KH2Sora.ArenaDraw = nil view.w, view.h = 1280, 720
	did = {} check.eq(KH2Sora.TownGlowSky(), "glow") done() check.eq(#did > 5, true) same("town again") check.eq(logs[#logs], "ARENA glow size=200x150")
end)
