-- cl_face.lua on a made-up client: whose pictures are painted on which model: Sora, a form, Roxas, the world costumes with their own skins and sizes
local check = require("lib.check")
local nop = function() end
local hooks, painted, targets, players, me, cv = {}, {}, {}, {}, nil, {}
_G.CLIENT = true
_G.include = function(p) return dofile("addon/kh2sora/lua/" .. p) end
_G.IsValid = function(e) return e ~= nil and not e.gone end
_G.hook = { Add = function(n, _, f) hooks[n] = f end }
_G.CreateClientConVar = function(n, d) cv[n] = d; return { GetBool = function() return cv[n] ~= "0" end, GetString = function() return cv[n] end } end
_G.player = { GetAll = function() return players end }
_G.LocalPlayer = function() return me end
local now = 0
_G.RealTime = function() return now end
_G.RT_SIZE_NO_CHANGE, _G.MATERIAL_RT_DEPTH_NONE, _G.IMAGE_FORMAT_BGRA8888, _G.TEXFILTER = 0, 0, 0, { POINT = 1 }
_G.GetRenderTargetEx = function(n, w, h) targets[#targets + 1] = { n = n, w = w, h = h, GetName = function() return n end }; return targets[#targets] end
local bases = {}
_G.CreateMaterial = function(n, _, t) bases[n] = t["$basetexture"]; return { n = n, SetTexture = nop } end
_G.Material = function(n) return { n = n } end
_G.cam = { Start2D = nop, End2D = nop }
local cur
_G.render = { PushRenderTarget = function(rt, _, _, w, h) cur = { rt = rt, w = w, h = h }; painted[#painted + 1] = cur end, PopRenderTarget = nop, PushFilterMag = nop, PushFilterMin = nop, PopFilterMin = nop, PopFilterMag = nop }
_G.surface = { SetDrawColor = nop, SetMaterial = function(m) cur[#cur + 1] = m.n end, DrawPoly = function(p) cur[#cur + 1] = p[1].x .. " " .. p[1].y .. " " .. p[3].x .. " " .. p[3].y end }
local function block(u, v, w, h) return { u = u, v = v, w = w, h = h, cols = 4, y = 0, n = 2, dfl = 0, slot = { [5] = 1 }, script = { { { 0, 2, 2, 0 }, { 2, 0, 0, -1 } }, { { 0, 2, 2, 1 }, { 2, 0, 0, -1 } } } } end
local function body(motion) return { eyes = block(4, 24, 96, 48), mouth = block(26, 82, 48, 32), motion = motion or {} } end
local gen
local function reset()
	gen = { sora = body({ hit = { { 0, -1, 5 } } }), valor = body({ hit = { { 0, -1, 5 } } }), roxas = body(),
		cos_wi_sora = { skin = "cos_wi_t0", pic = "cos_wi_sora", sw = 512, sh = 256, eyes = block(6, 20, 96, 64), mouth = block(22, 90, 64, 32), motion = {} },
		cos_wi_valor = { as = "cos_wi_sora", skin = "cos_wi_t2", pic = "cos_wi_sora", sw = 512, sh = 256 },
		cos_nm_sora = { skin = "cos_nm_t0", pic = "cos_nm_sora", sw = 128, sh = 128, eyes = block(4, 24, 96, 48), mouth = block(26, 82, 48, 32), motion = {} } }
end
reset()
local function mdl(mats) local e = { subs = {} }; function e:GetModel() return table.concat(mats) end; function e:GetMaterials() return mats end
	function e:GetSubMaterial(i) return self.subs[i] or "" end; function e:SetSubMaterial(i, m) self.subs[i] = m end; return e end
local M = "models/kh2sora/"
_G.KH2Sora = { Log = nop, GenLoad = { when = function(_, _, _, f) f(gen) end }, IsSora = function() return true end, AnimActive = function() return true end,
	FormDrawn = function(p) return p.form end, PartEnt = function(p, n) return n == "skin" and p.skin or n == "body" and p.fbody or nil end, LookOf = function(p) return p.look or "sora" end }
local focus = true; _G.system = { HasFocus = function() return focus end }
dofile("addon/kh2sora/lua/kh2sora/cl_face.lua")
local function ply(i, look, skin, form)
	local p = mdl({ M .. "sora_t0", M .. "sora_t1" })
	p.look, p.skin, p.form, p.fbody = look, skin, form, mdl({ M .. "valor_t1" })
	p.kh2sora_anim = { pick = { base = "idle", frame = 0 } }
	p.Alive, p.IsDormant, p.GetPos, p.EntIndex = function() return not p.dead end, function() return false end, function() return { DistToSqr = function() return 0 end } end, function() return i end
	return p
end
local function draw() now = now + 1 / 60; for i = #painted, 1, -1 do painted[i] = nil end; hooks.PreRender() end
local function costume(key, t) return mdl({ M .. "cos_" .. key .. "_t1_a", M .. "cos_" .. key .. "_t" .. (t or 0) }) end

check.run("Sora, a form, Roxas: as before, 256 x 256 on texture 1", function()
	me = ply(1); players = { me }; draw()
	check.eq(painted[1].w .. "x" .. painted[1].h, "256x256"); check.eq(me.subs[1] ~= nil, true); check.eq(painted[1][2], "0 0 256 256"); check.eq(painted[1][4], "4 24 100 72")
	me.form = "valor"; draw(); check.eq(me.fbody.subs[0] ~= nil, true); check.eq(me.subs[1], nil)
	me.form, me.look, me.skin = nil, "roxas", mdl({ M .. "roxas_t0", M .. "roxas_t1" }); draw(); check.eq(me.skin.subs[1] ~= nil, true); check.eq(painted[1][3], "kh2sora/face/roxas")
	players = {}; me.gone = true; draw(); check.eq(#targets, 1, "one place, used again")
end)
check.run("Timeless River: his own skin, the whole 512 x 256, his own places; the moves' expressions of the body he plays", function()
	me = ply(2, "wi", costume("wi")); players = { me }; draw()
	local p = painted[1]
	check.eq(p.w .. "x" .. p.h, "512x256"); check.eq(p[2], "0 0 512 256"); check.eq(bases[p[1]], "models/kh2sora/cos_wi_t0"); check.eq(p[3], "kh2sora/face/cos_wi_sora"); check.eq(p[4], "6 20 102 84")
	check.eq(me.skin.subs[1] ~= nil, true, "the material without _a"); check.eq(me.skin.subs[0], nil)
	me.kh2sora_anim.pick.base = "hit"; draw(); check.eq(#painted, 1, "Sora's rows for this move")
	me.form, me.skin = "valor", costume("wi", 2); draw(); check.eq(bases[painted[1][1]], "models/kh2sora/cos_wi_t2"); check.eq(painted[1][3], "kh2sora/face/cos_wi_sora"); check.eq(me.skin.subs[1] ~= nil, true)
	me.form, me.skin = "anti", costume("wi", 1); draw(); check.eq(#painted, 0, "no face in Anti Form")
	check.eq(next(me.skin.subs), nil)
end)
check.run("another costume in the middle: another size, the old model is itself again; a build without its face: still", function()
	me = ply(3, "nm", costume("nm")); players = { me }; draw(); check.eq(painted[1].w .. "x" .. painted[1].h, "128x128")
	local old = me.skin
	me.look, me.skin = "wi", costume("wi"); draw(); check.eq(painted[1].w, 512); check.eq(old.subs[1], nil)
	me.look, me.skin = "xm", costume("xm"); draw(); check.eq(#painted, 0); check.eq(next(me.skin.subs), nil)
end)
check.run("12 Soras in two sizes: at most 8 faces move at once, and at most 8 places a size are ever made", function()
	players = {}
	for i = 1, 12 do local k = i % 2 == 0 and "wi" or "nm"; players[i] = ply(i, k, costume(k)) end
	me = players[1]; draw()
	local n = 0; for _, p in ipairs(players) do if p.skin.subs[1] then n = n + 1 end end
	check.eq(n, 8)
	for i, p in ipairs(players) do local k = i % 2 == 0 and "nm" or "wi"; p.look, p.skin = k, costume(k) end
	for _ = 1, 3 do draw() end
	n = 0; for _, p in ipairs(players) do if p.skin.subs[1] then n = n + 1 end end
	check.eq(n, 8)
	local by = {}; for _, t in ipairs(targets) do local s = t.w .. "x" .. t.h; by[s] = (by[s] or 0) + 1 end
	for s, c in pairs(by) do check.eq(c <= 8, true, s) end
	local names = {}; for _, t in ipairs(targets) do check.eq(names[t.n], nil, "one name, one place"); names[t.n] = true end
end)
-- live, 2026-12-24: after a reset of the graphics Sora, Roxas or all of a costume was black until the next blink, up to 4 s
check.run("a reset of the graphics: all faces painted at once when he is back; else each a few times a second, not all in one picture", function()
	local was = players; players = {}; for i = 1, 6 do players[i] = ply(30 + i, "wi", costume("wi")) end; me = players[1]; for _, p in ipairs(was) do p.gone = true end
	local function pic() hooks.Think(); draw(); return #painted end
	for _ = 1, 40 do pic() end
	local sum, most, pics = 0, 0, 0; for _ = 1, 120 do local n = pic(); sum, most, pics = sum + n, math.max(most, n), pics + (n > 0 and 1 or 0) end
	check.eq(sum >= 6 * 6 and sum <= 6 * 8, true, "6 faces, 2 s: " .. sum); check.eq(most < 6, true, "spread: " .. most)
	while pic() > 0 do end
	focus = false; pic(); focus = true; check.eq(pic(), 6, "alt-tab: all at once"); check.eq(pic(), 0, "once"); now = now + 1; check.eq(pic(), 6, "a gap without a picture")
	pic(); local logs = 0; cv.kh2sora_debug_face = "1"; KH2Sora.Log = function() logs = logs + 1 end; for _ = 1, 60 do pic() end; check.eq(logs, 0, "the log says changes only"); KH2Sora.Log, cv.kh2sora_debug_face = nop, "0"
end)
check.run("dead and floating in a costume: his face goes on", function()
	for _, p in ipairs(players) do p.gone = true end
	me = ply(20, "wi", costume("wi")); me.dead = true; players = { me }
	local fl = { body = mdl({ M .. "sora_t1" }), skin = costume("wi"), look = { char = "wi" }, pick = { base = "floating", frame = 0 } }
	fl.body.GetPos = function() return { DistToSqr = function() return 0 end } end
	KH2Sora.FloatOf = function() return fl end; draw(); KH2Sora.FloatOf = nil
	check.eq(painted[1] and painted[1].w, 512); check.eq(fl.skin.subs[1] ~= nil, true)
end)
