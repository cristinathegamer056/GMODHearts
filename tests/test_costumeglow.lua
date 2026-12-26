-- Space Paranoids' lines: which picture of the glow for this view, how bright; cl_costumeglow.lua sets it once a pass, only while somebody wears it
local check = require("lib.check")
local G = require("kh2sora.core.costumeglow")
local P = { -75, -50, -25, 0, 25, 50, 75 }
check.run("the picture of a view: 64 round, 7 up and down (builder/gmod/costumeglow.py)", function()
	check.eq(G.frame(0, 0, 64, P), 3 * 64); check.eq(G.frame(90, 0, 64, P), 3 * 64 + 16); check.eq(G.frame(-90, 0, 64, P), 3 * 64 + 48); check.eq(G.frame(359, 0, 64, P), 3 * 64, "round")
	check.eq(G.frame(2.9, 0, 64, P), 3 * 64 + 1); check.eq(G.frame(0, -89, 64, P), 0); check.eq(G.frame(0, 89, 64, P), 6 * 64); check.eq(G.frame(0, 13, 64, P), 4 * 64); check.eq(G.frame(0, 350, 64, P), 3 * 64, "350 is -10")
	for y = -400, 800, 7 do for p = -90, 90, 9 do local f = G.frame(y, p, 64, P); check.eq(f >= 0 and f < 448 and f == math.floor(f), true) end end
end)
check.run("the tint: KH2's own colours with HDR on or off, in the dark and in the sun", function()
	check.near(G.tint(false, 1), 1, 1e-9); check.near(G.tint(true, 1), (1 / 16) ^ (1 / 2.2), 1e-9); check.near(G.tint(false, 4), .25 ^ (1 / 2.2), 1e-9); check.eq(G.tint(true, 0) < 1e9, true)
end)

local hooks, mats, spec, ang, loaded, hdr, scale, who = {}, {}, true, { p = 0, y = 0 }, nil, false, 1, {}
_G.include = function(p) return dofile("addon/kh2sora/lua/" .. p) end
_G.hook = { Add = function(n, _, f) hooks[n] = f end }
_G.Vector = function(x) return x end
_G.EyeAngles = function() return ang end
_G.GetConVar = function(n) check.eq(n, "mat_specular"); return { GetBool = function() return spec end } end
_G.render = { GetHDREnabled = function() return hdr end, GetToneMappingScaleLinear = function() return { x = scale } end }
_G.player = { GetAll = function() return who end }
local function fromDisk(m, n) m["$envmapframe"], m["$envmaptint"], m["$basetexture"] = 0, 1, { GetName = function() return "models/kh2sora/" .. n end } end -- as its .vmt says
_G.Material = function(n)
	n = n:gsub("models/kh2sora/", "")
	if not mats[n] then
		local m = { sets = 0, name = n }
		fromDisk(m, n)
		m.IsError = function() return n:find("gone") ~= nil end
		local function set(_, k, v) m.sets = m.sets + 1; m[k] = v end
		m.SetInt, m.SetVector, m.SetTexture = set, set, set
		m.GetInt, m.GetTexture = function(_, k) return m[k] end, function(_, k) return m[k] end
		mats[n] = m
	end
	return mats[n]
end
local function reload() for n, m in pairs(mats) do fromDisk(m, n) end end -- the engine loads its materials anew
_G.KH2Sora = { GenLoad = { when = function(_, rel, o, f) check.eq(rel, "kh2sora/gen/costumes.lua"); check.eq(o.mine, true); loaded = f end }, CostumeOf = function(p) return p.wears end }
dofile("addon/kh2sora/lua/kh2sora/cl_costumeglow.lua")
local function pass(depth, sky, sky3d) hooks.PreDrawOpaqueRenderables(depth or false, sky or false, sky3d) end
local function build()
	mats, hdr, scale, spec, ang = {}, false, 1, true, { p = 0, y = 0 }
	loaded({ v = 1, glow = { yaws = 64, pitches = P, mats = { sora = { cos_tr_s0 = "cos_tr_s0f", cos_tr_b0 = "cos_tr_b0f" }, valor = { cos_tr_s1 = "cos_tr_s1f", cos_tr_b0 = "cos_tr_b0f" } } } })
end
local function shown(n) return mats[n]["$basetexture"].GetName():gsub("models/kh2sora/", "") .. " " .. mats[n]["$envmapframe"] .. (" %.4f"):format(mats[n]["$envmaptint"]) end
local form = 0
local ply = { wears = "tr", GetKS_form = function() return form end }
check.run("nobody wears it: no material is touched; somebody does: this view's picture, again only when it has changed", function()
	build(); who = { { wears = "wi" }, {} }; pass(); check.eq(next(mats), nil)
	who = { { wears = "nm" }, ply }; pass(); local m = mats.cos_tr_s0; check.eq(shown("cos_tr_s0"), "cos_tr_s0 192 1.0000"); check.eq(shown("cos_tr_b0"), "cos_tr_b0 192 1.0000")
	local n = m.sets; pass(); check.eq(m.sets, n); pass(true); pass(false, true); check.eq(m.sets, n)
	pass(false, true, true); check.eq(m.sets, n, "the 3D sky's own pass")
	ang = { p = 0, y = 90 }; pass(false, true, false); check.eq(m["$envmapframe"], 208); check.eq(m.sets, n + 2, "the picture and, should the material be a new one, the light")
	hdr, scale = true, 2; pass(); check.near(m["$envmaptint"], (1 / 32) ^ (1 / 2.2), 1e-9)
end)
check.run("only the bodies somebody wears are loaded; a form's at once with it", function()
	build(); form = 0; pass(); check.eq(mats.cos_tr_s1, nil, "nobody is in Valor Form"); check.eq(mats.cos_tr_s0f, nil, "nor the painted one")
	form = 1; pass(); check.eq(shown("cos_tr_s1"), "cos_tr_s1 192 1.0000"); form = 0; ang = { p = 0, y = 90 }; pass(); check.eq(shown("cos_tr_s1"), "cos_tr_s1 208 1.0000", "his way back: it stays right")
	form = 77; pass(); form = 0
end)
check.run("mat_specular 0: the painted picture, and back while playing", function()
	build(); pass(); local m = mats.cos_tr_s0
	spec = false; pass(); check.eq(shown("cos_tr_s0"):match("%S+"), "cos_tr_s0f"); check.eq(shown("cos_tr_b0"):match("%S+"), "cos_tr_b0f")
	local n = m.sets; pass(); check.eq(m.sets, n)
	form = 1; pass(); check.eq(shown("cos_tr_s1"):match("%S+"), "cos_tr_s1f", "a form that is first worn meanwhile"); form = 0
	spec = true; ang = { p = 0, y = 90 }; pass(); check.eq(shown("cos_tr_s0"), "cos_tr_s0 208 1.0000"); check.eq(shown("cos_tr_s1"), "cos_tr_s1 208 1.0000")
end)
check.run("the engine loads the materials anew (mat_specular, a new screen mode): all is set again", function()
	for _, y in ipairs({ 0, 90 }) do for _, p in ipairs({ 0, -80 }) do -- (the picture number 0 is what the file says too)
		build(); hdr, scale, ang = true, 2, { p = p, y = y }; pass(); local want = shown("cos_tr_s0"); check.eq(want ~= "cos_tr_s0 0 1.0000", true)
		reload(); pass(); check.eq(shown("cos_tr_s0"), want)
		spec = false; pass(); reload(); check.eq(shown("cos_tr_s0"):match("%S+"), "cos_tr_s0"); pass(); check.eq(shown("cos_tr_s0"):match("%S+"), "cos_tr_s0f", "the lines would be black")
		reload(); spec = true; pass(); check.eq(shown("cos_tr_s0"), want)
	end end
end)
check.run("another exposure for a while (the arenas): the same colours, and back", function()
	for _, s in ipairs({ 0.5, 2 }) do for _, h in ipairs({ true, false }) do
		build(); hdr, scale = h, s; pass(); local map = shown("cos_tr_s0")
		KH2Sora.CostumeGlow(1); check.near(mats.cos_tr_s0["$envmaptint"], (h and 1 / 16 or 1) ^ (1 / 2.2), 1e-9); check.eq(mats.cos_tr_s0["$envmapframe"], 192)
		KH2Sora.CostumeGlow(s); check.eq(shown("cos_tr_s0"), map); local n = mats.cos_tr_s0.sets; pass(); check.eq(mats.cos_tr_s0.sets, n)
	end end
	build(); who = {}; KH2Sora.CostumeGlow(1); pass(); KH2Sora.CostumeGlow(1); check.eq(next(mats), nil, "nobody wears it")
	loaded(nil); KH2Sora.CostumeGlow(1); who = { ply }
end)
check.run("a build without that costume, a material that is gone: no error", function()
	loaded(nil); pass(); loaded({ v = 1 }); pass(); loaded({ v = 1, glow = { yaws = 64, pitches = P, mats = { sora = "?" } } }); pass()
	mats = {}; loaded({ v = 1, glow = { yaws = 64, pitches = P, mats = { sora = { cos_gone = "cos_gonef", cos_tr_s0 = "cos_gonef" } } } }); pass(); check.eq(mats.cos_tr_s0["$envmapframe"], 192); check.eq(mats.cos_gone.sets, 0)
	spec = false; pass(); check.eq(shown("cos_tr_s0"):match("%S+"), "cos_tr_s0", "no painted one: it stays"); spec = true
end)
