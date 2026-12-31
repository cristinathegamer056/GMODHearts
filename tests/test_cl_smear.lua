-- cl_smear.lua: when the local player's picture smears and what is drawn (GMod faked)
local check = require("lib.check")
local hooks, now, conv, blur, me, drawn, copies, logs = {}, 100, 1, {}, nil, {}, 0, {}
local gen = { el = { ["sora.110"] = { n = 3, d = { [1] = { 0, 0, 100, 10, 0, 40, 1, 0, 50, 100, 10, 0, 40, 0.5 }, [2] = { 0, 0, 100, 10, 0, 40, 1 } } }, ["sora.1"] = { n = 2, b = { [1] = { 0, 0, 100, 160, -120, 0.4 } } } } }
_G.CLIENT, _G.SERVER, _G.MATERIAL_TRIANGLES, _G.MATERIAL_QUADS = true, false, 2, 7
local VM = {}
VM.__index = VM
function VM:SetUnpacked(x, y, z) self.x, self.y, self.z = x, y, z end
function VM:ToScreen() return { x = self.y, y = self.z, visible = true } end
_G.Vector = function(x, y, z) return setmetatable({ x = x, y = y, z = z }, VM) end
_G.CreateClientConVar = function() return { GetBool = function() return conv ~= 0 end } end
_G.hook = { Add = function(ev, _, f) hooks[ev] = f end }
_G.IsValid = function(e) return e ~= nil end
_G.UnPredictedCurTime = function() return now end
_G.LocalPlayer = function() return me end
_G.DrawMotionBlur = function(a, b, c) blur[#blur + 1] = { a, b, c } end
_G.ScrW, _G.ScrH = function() return 1000 end, function() return 500 end
_G.EyePos = function() return Vector(-200, 0, 0) end
_G.EyeAngles = function() return { Right = function() return Vector(0, -1, 0) end, Up = function() return Vector(0, 0, 1) end, Forward = function() return Vector(1, 0, 0) end } end
local used, kept
local tint = {}
_G.CreateMaterial = function(n) return { name = n, SetTexture = function(s, _, t) s.tex = t end, SetVector = function(_, _, v) tint[#tint + 1] = v.x end } end
_G.GetRenderTarget = function(n) return n end
local target
local uv, loose = { 0, 0 }, false
_G.render = { UpdateScreenEffectTexture = function() copies = copies + 1 end, SetMaterial = function(m) used = m end, CopyRenderTargetToTexture = function(t) kept[#kept + 1] = t end, GetRenderTarget = function() return target end }
_G.mesh = { Begin = function(_, n) drawn[#drawn + 1] = n end, Position = function() end, TexCoord = function(_, u, v) uv[1], uv[2] = math.min(uv[1], u), math.max(uv[2], u); assert(loose or u >= 0 and u <= 1 and v >= 0 and v <= 1) end,
	Color = function() end, AdvanceVertex = function() end, End = function() end }
local whole = 0 -- how often the screen's own alpha was made whole (its colours stay)
local alpha, mix = false, nil
_G.BLEND_ZERO, _G.BLEND_ONE, _G.BLENDFUNC_ADD = "0", "1", "+"
_G.render.OverrideAlphaWriteEnable = function(on, v) alpha = on and v end
_G.render.OverrideBlend = function(on, ...) mix = on and table.concat({ ... }) or nil end
_G.surface = { SetDrawColor = function() end, DrawRect = function(x, y, w, h) if alpha and mix == "01+10+" and w == 1000 and h == 500 then whole = whole + 1 end end }
_G.cam = { Start2D = function() end, End2D = function() end, IgnoreZ = function() end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.math.Clamp = function(v, a, b) return v < a and a or v > b and b or v end
local GL = { read = function(self, rel) assert(self.read and rel == "kh2sora/gen/fxsmear.lua") return gen end }
_G.KH2Sora = { GenLoad = GL, IsSora = function() return true end, Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end,
	AnimPick = { mode_name = function(m) return m end } }
dofile("addon/kh2sora/lua/kh2sora/cl_smear.lua")
local mode, gfr = "idle", 0
me = { Alive = function() return true end, GetMode = function() return mode end, GetModeGFR = function() return gfr end }
local function frame(n) for _ = 1, n do now = now + 1 / 60; if mode == "drive" then gfr = gfr + 1 end; hooks.Think() end end
local fnum = 0 -- (a picture)
_G.FrameNumber = function() return fnum end
local function draw() fnum = fnum + 1; drawn, copies = {}, 0; hooks.PostDrawTranslucentRenderables(false, false, false); hooks.PreDrawEffects() end
local at = function() return Vector(0, 0, 0), nil, 0 end

check.run("the Drive: dark at once, the trail from its 30th frame, both gone after it", function()
	frame(1); mode, gfr = "drive", 0
	frame(20); check.eq(KH2Sora.DriveDark.w, 1); hooks.RenderScreenspaceEffects(); check.eq(#blur, 0)
	frame(15); hooks.RenderScreenspaceEffects(); check.eq(#blur, 1); check.near(blur[1][1], 1 - 0x70 / 0x80, 1e-9); check.eq(blur[1][2], 1)
	mode = "idle"; frame(30); blur = {}; hooks.RenderScreenspaceEffects(); check.eq(#blur, 0); check.eq(KH2Sora.DriveDark.w, 0)
end)

check.run("an effect's discs: one copy of the picture and one mesh a frame, for as long as it lasts", function()
	KH2Sora.Smear("sora.999", now, at); draw(); check.eq(#drawn, 0, "no such pass")
	KH2Sora.Smear("sora.110", now, at); draw(); check.eq(copies, 1); check.eq(#drawn, 1); check.eq(drawn[1], 8, "two discs of four quads")
	hooks.PostDrawTranslucentRenderables(false, true, false); check.eq(#drawn, 1, "not in the sky")
	target = {}; hooks.PostDrawTranslucentRenderables(false, false, false); target = nil; check.eq(#drawn, 1, "nor in the water's picture")
	frame(2); draw(); check.eq(drawn[1], 4); frame(2); draw(); check.eq(#drawn, 0); check.eq(copies, 0, "nothing to draw: no copy")
	KH2Sora.Smear("sora.1", now, at); draw(); check.eq(#drawn, 1); frame(10); draw(); check.eq(#drawn, 0); check.eq(#logs, 0, tostring(logs[1]))
	KH2Sora.Smear("sora.110", now, function() return nil end); draw(); check.eq(copies, 0, "its owner is gone"); frame(10)
end)

check.run("the Drive's lens shows the last KH2 step's picture, with the ball in it: one kept a step, only while it runs (D-FX-17)", function()
	gen.el["sora.1"].n = 4; for i = 2, 4 do gen.el["sora.1"].b[i] = gen.el["sora.1"].b[1] end
	kept = {}; hooks.RenderScreenspaceEffects(); check.eq(#kept, 0, "nothing runs")
	KH2Sora.Smear("sora.1", now, at)
	draw(); check.eq(used.name, "kh2sora_smear", "the first step: the picture as it is"); check.eq(copies, 1)
	hooks.RenderScreenspaceEffects(); check.eq(#kept, 1)
	now = now + 1 / 120; draw(); hooks.RenderScreenspaceEffects(); check.eq(#kept, 1, "the same step: not again, whatever the frame rate"); check.eq(used.name, "kh2sora_smear")
	frame(2); draw(); check.eq(used.name, "kh2sora_smear_last"); check.eq(used.tex, kept[1]); check.eq(copies, 0, "no other copy for it")
	hooks.RenderScreenspaceEffects(); check.eq(#kept, 2)
	now = now + 1 / 120; draw(); check.eq(used.name, "kh2sora_smear_last", "still in that step: the same picture"); check.eq(used.tex, kept[1]); check.eq(kept[1] ~= kept[2], true)
	frame(2); draw(); check.eq(used.tex, kept[2])
	frame(12); hooks.RenderScreenspaceEffects(); check.eq(#kept, 2, "over")
	KH2Sora.Smear("sora.1", now, at); draw(); check.eq(used.name, "kh2sora_smear", "the next Drive does not show the last one's"); frame(12)
end)

-- D-BOSS-433: Xaldin's Jump
check.run("pieces of glass show the step before, each lighter than it is", function()
	loose = true; gen.el["made.12"] = { n = 3, m = {}, f = { [7] = { i = { 1, 2, 3 }, a = { 1, 1, 1 } } } }
	for i = 1, 3 do gen.el["made.12"].m[i] = { { 7, 0, 0, 100, 1.25, 1, 120, 0, { 0, 0, 0, 10, 0, 0, 0, 10, 0 } }, { 7, 0, 0, 100, 1, 1, 120, 0, { 0, 0, 0, 10, 0, 0, 0, 10, 0 } } } end
	kept, tint = {}, {}; KH2Sora.Smear("made.12", now, at)
	draw(); check.eq(#drawn, 2); check.eq(used.name, "kh2sora_smear", "the first step: the picture as it is"); check.eq(tint[1], 1.25); check.eq(tint[#tint], 1, "put back")
	hooks.RenderScreenspaceEffects(); frame(2); draw(); check.eq(used.name, "kh2sora_smear_last"); check.eq(used.tex, kept[1]); check.eq(#drawn, 2)
	frame(8); draw(); check.eq(#drawn, 0); check.eq(#logs, 0, tostring(logs[1])); loose = false
end)

-- D-BOSS-502: Xigbar's room change: a ball round him and one round each fighter, and the white picture in front of them (EXE: all show the one frame before)
check.run("several pieces of glass at once all show the one picture of the step before; the newest one out of sight does not take it away", function()
	loose = true; for i = 4, 9 do gen.el["made.12"].m[i] = gen.el["made.12"].m[1] end; gen.el["made.12"].n = 9
	local mats, sm = {}, render.SetMaterial
	render.SetMaterial = function(m) mats[#mats + 1] = m.name; sm(m) end
	kept = {}; KH2Sora.Smear("made.12", now, at); KH2Sora.Smear("made.12", now, at); KH2Sora.Smear("made.12", now, function() return Vector(-900, 0, 0), nil, 0 end)
	draw(); hooks.RenderScreenspaceEffects(); check.eq(#kept, 1, "one is kept for all"); frame(2); mats = {}; draw()
	check.eq(table.concat(mats, " "), ("kh2sora_smear_last "):rep(4):sub(1, -2)); check.eq(copies, 0)
	render.SetMaterial = sm; check.eq(#logs, 0, tostring(logs[1]))
	hooks.RenderScreenspaceEffects(); check.eq(#kept, 2, "and one for the next step")
	frame(20); gen.el["made.12"].n = 3; for i = 4, 9 do gen.el["made.12"].m[i] = nil end; loose = false
end)

-- D-BOSS-509: the picture behind Xigbar's shots, moved; the strips of his Break; Xaldin's rings on the floor
check.run("moved pieces: each point is asked for once; who shows the picture as it is keeps none; over everything; a shot never takes the place of the large glass", function()
	local S = require("kh2sora.core.smear") loose = true
	local f = { [1] = { i = { 1, 2, 3, 3, 2, 1 }, a = { 1, 1, 1 }, v = { 0, 0, 0, 10, 0, 0, 0, 10, 0 } } }
	local function el(s, bits) return { n = 4, s = s, f = f, m = { [1] = { { 1, 0, 0, 100, 1, 1, 60, 0, { 1, 0, 0, 0, 1, 0, 0, 0, 1 }, false, bits } } } } end
	gen.el["made.20"], gen.el["made.21"], gen.el["made.22"] = el(1, S.ACROSS), el(2, S.LIES + S.NOW), el(1, S.LIES + S.OVER)
	for _, n in ipairs({ "made.20", "made.22" }) do gen.el[n].m[2] = gen.el[n].m[1] end
	local asked, was, z, noz = 0, VM.ToScreen, {}, nil
	VM.ToScreen = function(s) asked = asked + 1 return was(s) end
	local camz = cam.IgnoreZ cam.IgnoreZ = function(v) z[#z + 1] = tostring(v) end
	kept = {} KH2Sora.Smear("made.21", now, at) hooks.RenderScreenspaceEffects() check.eq(#kept, 0) draw() check.eq(#drawn, 1) check.eq(drawn[1], 2) check.eq(asked, 3) check.eq(copies, 1) check.eq(#z, 0)
	frame(10) KH2Sora.Smear("made.22", now, at) hooks.PreDrawEffects() check.eq(#kept, 1) frame(2) draw() check.eq(used.name, "kh2sora_smear_last") check.eq(table.concat(z, " "), "true false")
	frame(10) gen.el["made.12"].n = 60 KH2Sora.Smear("made.12", now, at) for _ = 1, 12 do KH2Sora.Smear("made.20", now, at) end
	draw() check.eq(#drawn, 2 + 7, "the oldest shots go, the glass stays") check.eq(#logs, 0, tostring(logs[1]))
	asked = 0 f[1].v = {} for i = 1, 3 * 300 do f[1].v[i], f[1].a[math.ceil(i / 3)] = 1, 1 end draw() check.eq(asked, 2 * 3 + 3 * 300, "never more than so many points a picture")
	VM.ToScreen, cam.IgnoreZ = was, camz frame(200) loose = false gen.el["made.12"].n = 3
end)

-- draw1 of the review: every piece asked all of them for their place, twice: with eight at once 150 asks and 500 Vectors a picture
check.run("each place is asked for once a picture, however many pieces of glass there are, and again in the next one", function()
	loose = true local g, n, all, made, V = gen.el["made.12"], 0, {}, 0, _G.Vector g.n = 9 for i = 1, 9 do g.m[i] = g.m[1] end
	for i = 1, 8 do all[i] = KH2Sora.Smear("made.12", now, function() n = n + 1 return at() end) all[i].hosted, all[i].born = true, i end
	local function glass() local rows = {} KH2Sora.GlassRows(rows) check.eq(#rows, 8) for _, r in ipairs(rows) do for _, to in ipairs({ 3, 90, math.huge }) do KH2Sora.GlassAt(r.inst.glass, to) end end end
	kept = {}
	for _ = 1, 4 do n = 0 hooks.PostDrawTranslucentRenderables(false, false, false) glass() hooks.PreDrawEffects() hooks.RenderScreenspaceEffects() check.eq(n, 8) fnum = fnum + 1 now = now + 1 / 60 end
	_G.Vector = function(...) made = made + 1 return V(...) end glass() _G.Vector = V
	check.eq(made <= 8 + 5, true, "its own place, and the view: " .. made)
	frame(20) g.n = 3 for i = 4, 9 do g.m[i] = nil end loose = false check.eq(#logs, 0, tostring(logs[1]))
end)

-- D-BOSS-565: the engine lays its own glow over the picture between PreDrawEffects and RenderScreenspaceEffects; in the kept picture it came back at each step and the ball
-- filled up to a solid white one. The gain by brightness is the one measured in the game (HDR, bloom on; of 255)
local GAIN = { { 0, 0.5 }, { 32, 0.8 }, { 64, 1.7 }, { 96, 3.3 }, { 128, 7 }, { 160, 13 }, { 192, 18 }, { 224, 19 }, { 255, 0 } }
local function glowed(v)
	for i = 2, #GAIN do
		local a, b = GAIN[i - 1], GAIN[i]
		if v <= b[1] then return math.min(255, v + a[2] + (b[2] - a[2]) * (v - a[1]) / (b[1] - a[1])) end
	end
	return 255
end
check.run("the engine's glow never comes into what glass shows: a ball stays as bright as it is, at every frame rate, with that glow or without", function()
	loose = true local g = gen.el["made.12"] g.n = 60 for i = 1, 60 do g.m[i] = { { 7, 0, 0, 100, 1, 1, 120, 0, { 0, 0, 0, 10, 0, 0, 0, 10, 0 } } } end
	local copy, begin, scr, texs = render.CopyRenderTargetToTexture, mesh.Begin, 0, {}
	render.CopyRenderTargetToTexture = function(t) texs[t] = scr copy(t) end
	mesh.Begin = function(...) if used.name == "kh2sora_smear_last" then scr = texs[used.tex] end begin(...) end -- (the ball is all that is there: what it shows is what is seen)
	for _, fps in ipairs({ 30, 60, 144 }) do
		for _, glow in ipairs({ true, false }) do
			kept = {} KH2Sora.Smear("made.12", now, at)
			local top = 0
			for i = 1, fps do
				if i - 1 < fps / 30 - 1e-6 then scr = 150 end -- the light in it in its first step
				draw() local seen = scr
				if glow then scr = glowed(scr) end
				hooks.RenderScreenspaceEffects() top = math.max(top, seen) now = now + 1 / fps
			end
			check.eq(top, 150, fps .. " " .. tostring(glow)) check.eq(#kept >= 28 and #kept <= 31, true, "one a step: " .. #kept)
			frame(150)
		end
	end
	render.CopyRenderTargetToTexture, mesh.Begin = copy, begin
	g.n = 3 for i = 4, 60 do g.m[i] = nil end loose = false check.eq(#logs, 0, tostring(logs[1]))
end)
check.run("the script's picture is laid into what glass shows by itself, not the screen with the engine's glow; who draws later in PreDrawEffects comes in too", function()
	loose = true local g = gen.el["made.12"] kept, whole = {}, 0
	local to, painted = {}, {}
	render.PushRenderTarget = function(t) to[#to + 1] = t end render.PopRenderTarget = function() to[#to] = nil end
	local function paint() painted[#painted + 1] = to[#to] or "screen" end
	KH2Sora.Smear("made.12", now, at) draw() check.eq(#kept, 1) KH2Sora.SmearMore() check.eq(#kept, 2, "with what came after it") check.eq(kept[2], kept[1])
	hooks.RenderScreenspaceEffects() KH2Sora.SmearAgain(paint) check.eq(#kept, 2, "no copy of the screen") check.eq(#painted, 1) check.eq(painted[1], kept[1]) check.eq(#to, 0)
	KH2Sora.SmearAgain(paint) check.eq(#painted, 1, "once") KH2Sora.SmearMore() check.eq(#kept, 2, "that late no more")
	now = now + 1 / 120 draw() KH2Sora.SmearMore() KH2Sora.SmearAgain(paint) check.eq(#kept .. #painted, "21", "the same step: nothing")
	frame(2) draw() check.eq(#kept, 3) fnum = fnum + 1 KH2Sora.SmearMore() KH2Sora.SmearAgain(paint) check.eq(#kept .. #painted, "31", "nor in the next picture")
	frame(2) draw() local ok = pcall(KH2Sora.SmearAgain, function() error("x", 0) end) check.eq(ok, false) check.eq(#to, 0, "put back all the same")
	frame(20) loose = false check.eq(#logs, 0, tostring(logs[1]))
end)

-- D-BOSS-665: after Xigbar's storm the ball was a small glow, in KH2 it is solid white: the white that goes lay over our screen alone
check.run("the white of a hold is laid into what glass shows, beside the script's picture; not into the older lenses'", function()
	loose = true kept, whole = {}, 0
	local to, painted = {}, {}
	render.PushRenderTarget = function(t) to[#to + 1] = t end render.PopRenderTarget = function() to[#to] = nil end
	local function paint() painted[#painted + 1] = to[#to] or "screen" end
	KH2Sora.Smear("made.12", now, at) draw() KH2Sora.SmearWhite(paint) check.eq(#painted, 1) check.eq(painted[1], kept[1], "alone")
	frame(2) draw() KH2Sora.SmearAgain(paint) KH2Sora.SmearWhite(paint) check.eq(#painted, 3, "both") check.eq(painted[3], painted[2]) check.eq(painted[3] ~= painted[1], true, "this step's")
	fnum = fnum + 1 KH2Sora.SmearWhite(paint) check.eq(#painted, 3, "not in the next picture")
	frame(20) painted = {} KH2Sora.Smear("sora.110", now, at) KH2Sora.Smear("sora.1", now, at) draw() hooks.RenderScreenspaceEffects() KH2Sora.SmearWhite(paint) check.eq(#painted, 0) frame(20)
	loose = false check.eq(#logs, 0, tostring(logs[1]))
end)

-- D-BOSS-523: a copy brings the screen's alpha along and it counted in the blending: while the white was thin the ball was not seen (PC)
check.run("what a piece of glass shows is whole, whatever alpha the screen has; the older lenses' copies stay as they were", function()
	loose = true local g = gen.el["made.12"] kept, whole = {}, 0
	KH2Sora.Smear("made.12", now, at) draw() check.eq(copies, 1) check.eq(#kept, 1) check.eq(whole, 2, "the picture as it is now, and the kept one") check.eq(alpha, false) check.eq(mix, nil, "all put back")
	render.PushRenderTarget, render.PopRenderTarget = function() end, function() end KH2Sora.SmearAgain(function() end) check.eq(#kept, 1) check.eq(whole, 3, "and the one with the white")
	frame(2) draw() check.eq(whole, 4, "only the next step's") frame(20)
	kept, whole = {}, 0 KH2Sora.Smear("sora.110", now, at) KH2Sora.Smear("sora.1", now, at) draw() hooks.RenderScreenspaceEffects() check.eq(#kept, 1) KH2Sora.SmearAgain() check.eq(whole, 0) frame(20)
	KH2Sora.Smear("sora.110", now, at) KH2Sora.Smear("made.12", now, at) draw() check.eq(copies, 2, "the disc's, then a whole one") check.eq(whole, 2) frame(20)
	g.n = 3 loose = false check.eq(#logs, 0, tostring(logs[1]))
end)

-- D-BOSS-528: with all glass before the pictures the flash of a warp was added once more each step: a white ball
check.run("the glass of a boss's effect is drawn in KH2's order: over what lies under it in the file, under the rest", function()
	loose = true
	local p = { 7, 0, 0, 100, 1, 1, 120, 0, { 0, 0, 0, 10, 0, 0, 0, 10, 0 } }
	gen.el["made.30"] = { n = 3, m = { [1] = { p, p, p } }, u = { [1] = { 0, 6, 30 } }, f = { [7] = { i = { 1, 2, 3 }, a = { 1, 1, 1 } } } }
	local l = KH2Sora.Smear("made.30", now, at) check.eq(l.hosted, nil) draw() check.eq(#drawn, 3, "nobody's: as before") frame(10)
	l = KH2Sora.Smear("made.30", now, at) l.hosted = true
	local own = { inst = { glass = l, key = 200, born = 5 } }
	draw() check.eq(#drawn, 0, "not in this file's own hook, whose place among the others nobody knows")
	local rows = { own } KH2Sora.GlassRows(rows) check.eq(#rows, 1) check.eq(#drawn, 0)
	KH2Sora.GlassAt(l, 3) check.eq(#drawn, 1, "what has nothing under it") KH2Sora.GlassAt(l, 18) check.eq(#drawn, 2)
	KH2Sora.GlassAt(l, 18) check.eq(#drawn, 2, "once") KH2Sora.GlassAt(l, math.huge) check.eq(#drawn, 3)
	-- its element has no picture (Xaldin's 11) or it is over: a row of its own, by KH2's order: 200 u ahead, begun at 5
	l.born = 5 local function other(key, born) return { inst = { key = key, born = born } } end
	rows = { other(300, 9), other(200, 4), other(200, 6), other(100, 1) } KH2Sora.GlassRows(rows)
	check.eq(#rows, 5) check.eq(rows[3].inst.glass, l) check.eq(#rows[3].frame_data.batches, 0) drawn = {} KH2Sora.GlassAt(l, math.huge) check.eq(#drawn, 3)
	drawn, target, rows = {}, {}, {} KH2Sora.GlassRows(rows) target = nil KH2Sora.GlassAt(l, math.huge) check.eq(#drawn + #rows, 0, "not in the water's picture")
	conv = 0 KH2Sora.GlassRows(rows) KH2Sora.GlassAt(l, math.huge) conv = 1 check.eq(#drawn + #rows, 0)
	frame(10) loose = false check.eq(#logs, 0, tostring(logs[1]))
end)

-- D-BOSS-524: the lines of his Break lie over its grain (FOOTAGE ps 3951.30), which is an effect of the same hook as ours
check.run("what nothing hides is drawn after every effect of the picture", function()
	local S = require("kh2sora.core.smear") loose = true
	local m = { 1, 0, 0, 100, 1, 1, 60, 0, { 1, 0, 0, 0, 1, 0, 0, 0, 1 }, false, S.LIES + S.OVER }
	local n = { 1, 0, 0, 100, 1, 1, 60, 0, { 1, 0, 0, 0, 1, 0, 0, 0, 1 }, false, S.LIES }
	gen.el["made.23"] = { n = 2, s = 1, f = { [1] = { i = { 1, 2, 3 }, a = { 1, 1, 1 }, v = { 0, 0, 0, 10, 0, 0, 0, 10, 0 } } }, m = { [1] = { m, n } } }
	KH2Sora.Smear("made.23", now, at) drawn = {}
	hooks.PostDrawTranslucentRenderables(false, false, false) check.eq(#drawn, 1) hooks.PreDrawEffects() check.eq(#drawn, 2)
	hooks.PreDrawEffects() check.eq(#drawn, 2, "once a picture") frame(20) draw() check.eq(#drawn, 0) check.eq(#logs, 0, tostring(logs[1])) loose = false
end)

-- They stand at the eye itself, not in front of it (cl_bossfx.lua eyeIn): that counted as out of sight, no picture was kept and they showed the grain they lie on (measured: 324 of 324)
check.run("what stands at the eye shows the picture of the step before as well", function()
	local S = require("kh2sora.core.smear") loose = true
	local m = { 1, 0, 0, 100, 1, 1, 60, 0, { 1, 0, 0, 0, 1, 0, 0, 0, 1 }, false, S.LIES + S.OVER }
	gen.el["made.24"] = { n = 3, s = 1, f = { [1] = { i = { 1, 2, 3 }, a = { 1, 1, 1 }, v = { 0, 0, 0, 10, 0, 0, 0, 10, 0 } } }, m = { { m }, { m }, { m } } }
	kept = {} KH2Sora.Smear("made.24", now, function() local _, axes, yaw = at() return EyePos(), axes, yaw end)
	draw() hooks.RenderScreenspaceEffects() check.eq(#kept, 1, "one is kept for it") frame(2) drawn = {}
	hooks.PostDrawTranslucentRenderables(false, false, false) hooks.PreDrawEffects() check.eq(#drawn, 1) check.eq(used.name, "kh2sora_smear_last") check.eq(used.tex, kept[1])
	frame(20) check.eq(#logs, 0, tostring(logs[1])) loose = false
end)

-- D-BOSS-270: PPP 145, the dash of Sephiroth's Flash: a soft disc that shows the picture of the step before where it is (EXE, setPrevFrameTex)
check.run("the afterimage: the step before's picture, unshifted; none in its first step, and it waits for a lens", function()
	loose = true; gen.el["made.42"] = { n = 4, p = {} }; for i = 1, 4 do gen.el["made.42"].p[i] = { 0, 0, 100, 0, 0, 40, 1 } end
	kept = {}; KH2Sora.Smear("made.42", now, at)
	draw(); check.eq(#drawn, 0, "no picture from before it: nothing"); check.eq(copies, 0)
	hooks.RenderScreenspaceEffects(); check.eq(#kept, 1); hooks.RenderScreenspaceEffects(); check.eq(#kept, 1, "one a step")
	frame(2); draw(); check.eq(#drawn, 1); check.eq(drawn[1], 4, "eight triangles"); check.eq(used.name, "kh2sora_smear_last"); check.eq(used.tex, kept[1]); check.eq(copies, 0)
	local same, outside, was, pos = true, false, { mesh.Position, mesh.TexCoord }, nil
	mesh.Position = function(v) pos = { v.y, v.z } end
	mesh.TexCoord = function(_, u, v) same, outside = same and math.abs(u - pos[1] / 1000) < 1e-9 and math.abs(v - pos[2] / 500) < 1e-9, outside or pos[1] < 0 end
	draw(); mesh.Position, mesh.TexCoord = was[1], was[2]; check.eq(outside, true, "the disc goes over the screen's edge")
	check.eq(same, true, "every corner shows its own place, one off the screen too: the rest of the disc would be stretched")
	hooks.RenderScreenspaceEffects(); local mine = kept[2]
	KH2Sora.Smear("sora.1", now, at); draw(); check.eq(#drawn, 1, "the player's own lens has the kept pictures"); check.eq(used.name, "kh2sora_smear")
	hooks.RenderScreenspaceEffects(); check.eq(#kept, 3); check.eq(mine ~= nil, true)
	conv = 0; frame(1); draw(); check.eq(#drawn, 0, "the switch"); conv = 1; frame(10)
	KH2Sora.Smear("made.42", now, at); frame(9); kept = {}; draw(); hooks.RenderScreenspaceEffects(); check.eq(#drawn + #kept, 0, "over: no copy any more"); check.eq(#logs, 0, tostring(logs[1])); loose = false
end)

check.run("the afterimage costs nothing for who is far off or looks away, and an old picture never comes back", function()
	local x = 5000; loose = true
	KH2Sora.Smear("made.42", now, function() return Vector(x, 0, 0), nil, 0 end); kept = {}
	draw(); hooks.RenderScreenspaceEffects(); check.eq(#drawn + #kept, 0, "far off")
	x = -300; frame(1); draw(); hooks.RenderScreenspaceEffects(); check.eq(#drawn + #kept, 0, "behind the eye")
	x = 0; draw(); hooks.RenderScreenspaceEffects(); check.eq(#kept, 1); frame(1); draw(); check.eq(#drawn, 1)
	x = 5000; draw(); hooks.RenderScreenspaceEffects(); check.eq(#drawn + #kept, 1); x = 0; frame(2); draw(); check.eq(#drawn, 0, "the picture from before he was far off is forgotten"); frame(10)
	check.eq(#logs, 0, tostring(logs[1])); loose = false
end)

check.run("a disc is KH2's eight triangles as four quads, and each of its nine points is asked for on the screen once", function()
	local asked, was, old, got, at_ = 0, VM.ToScreen, {}, {}, nil
	for k, f in pairs(mesh) do old[k] = f end
	VM.ToScreen = function(s) asked = asked + 1; return { x = s.y * 1.5 + s.x, y = s.z } end
	mesh.Begin = function(prim, n) check.eq(prim, 7); check.eq(n, 8) end
	mesh.Position = function(v) at_ = string.format("%.4f %.4f %.4f", v.x, v.y, v.z) end
	mesh.TexCoord = function(_, u, v) at_ = at_ .. string.format(" | %.6f %.6f", u, v) end
	mesh.Color = function(_, _, _, a) got[#got + 1] = at_ .. " | " .. math.floor(a) end
	KH2Sora.Smear("sora.110", now, at); draw()
	VM.ToScreen = was; for k, f in pairs(old) do mesh[k] = f end
	check.eq(#got, 32); check.eq(asked, 18)
	for d = 0, 16, 16 do
		local tri = {}
		for q = d, d + 12, 4 do for _, c in ipairs({ 1, 2, 3, 1, 3, 4 }) do tri[#tri + 1] = got[q + c] end end -- (Source cuts a quad 0 1 2, 0 2 3)
		for k = 0, 7 do
			check.eq(tri[k * 3 + 1], got[d + 1], "the middle"); check.eq(tri[k * 3 + 3], tri[(k + 1) % 8 * 3 + 2], "the next one begins where it ends")
			check.eq(tri[k * 3 + 2] ~= tri[k * 3 + 3], true)
		end
	end
	check.eq(got[1] ~= got[17], true, "another disc: its own"); check.eq(got[1]:match("%d+$"), "255"); check.eq(got[17]:match("%d+$"), "127"); check.eq(got[2]:match("%d+$"), "0")
	frame(10)
end)

check.run("the switch: off = none of it, also what runs", function()
	KH2Sora.Smear("sora.110", now, at); conv = 0; frame(1); draw(); check.eq(#drawn, 0)
	mode, gfr = "drive", 0; frame(40); blur = {}; hooks.RenderScreenspaceEffects(); check.eq(#blur, 0); check.eq(KH2Sora.DriveDark.w, 1, "the dark has its own switch")
	KH2Sora.Smear("sora.110", now, at); conv = 1; mode = "idle"; draw(); check.eq(#drawn, 0)
end)

-- Data Axel plan Task 15: the heat over his burning floor is one that never ends (a loop of KH2's), before the camera
check.run("a pass that goes on: its last two thirds again and again until who asked for it says it is over", function()
	local e, live = gen.el["sora.110"], true
	loose = true
	gen.el["made.12"] = { n = 9, d = {} }
	for i = 1, 9 do gen.el["made.12"].d[i] = {}; for _ = 1, i do for _, v in ipairs(e.d[2]) do local d = gen.el["made.12"].d[i]; d[#d + 1] = v end end end
	KH2Sora.Smear("made.12", now, at, function() return live end)
	local seen = {}
	for i = 0, 24 do draw(); check.eq(logs[1], nil); check.eq(#drawn, 1, "at " .. i); seen[#seen + 1] = drawn[1] / 4; frame(2) end
	check.eq(table.concat(seen, " "), "1 2 3 4 5 6 7 8 9 4 5 6 7 8 9 4 5 6 7 8 9 4 5 6 7")
	-- its discs are wider than the picture: a corner outside takes its colour from outside (the picture's edge), else the whole disc would be squeezed into the picture
	gen.el["made.12"].d[1] = { 0, 0, 100, 0, 0, 2000, 1 }; uv = { 0, 0 }
	KH2Sora.Smear("made.12", now, at, function() return live end); draw(); check.eq(uv[1] < -0.1 and uv[2] > 0.1, true, uv[1] .. " " .. uv[2]); loose = false
	live = false; frame(1); draw(); check.eq(#drawn, 0); live = true; frame(1); draw(); check.eq(#drawn, 0, "over is over")
end)
check.run("the map's exposure does not touch the picture that is drawn again (it came out grey where it was white)", function()
	local scale, during = "map", nil
	render.GetToneMappingScaleLinear, render.SetToneMappingScaleLinear = function() return scale end, function(v) scale = v end
	local sm = render.SetMaterial; render.SetMaterial = function(m) during = scale; sm(m) end
	KH2Sora.Smear("sora.110", now, at); draw(); check.eq(#drawn, 1); check.eq(during.x == 1 and during.y == 1 and during.z == 1, true); check.eq(scale, "map", "put back")
	render.SetMaterial = function() error("made up") end; draw(); check.eq(scale, "map", "after an error too"); check.eq(#logs, 1); logs = {}
	render.SetMaterial, render.GetToneMappingScaleLinear = sm, nil; frame(10)
end)

-- D-BOSS-504, 509: in the middle of the 3D picture what the engine names is what it draws with, and the weapon in the hand still comes: there it goes back, never a 1 left.
-- At the end of the picture (the glow, the HUD), where the name is wrong, none of these passes runs
check.run("moved pieces and glass: under no exposure, the engine's own after them; nothing of theirs at the picture's end", function()
	frame(100); local scale, during = "map", {}
	render.GetToneMappingScaleLinear, render.SetToneMappingScaleLinear = function() return scale end, function(v) scale = v end
	local sm = render.SetMaterial; render.SetMaterial = function(m) during[#during + 1] = type(scale) == "table" and scale.x or scale; sm(m) end
	local f = { [1] = { i = { 1, 2, 3 }, a = { 1, 1, 1 }, v = { 0, 0, 0, 10, 0, 0, 0, 10, 0 } } }
	loose = true
	for _, m in ipairs({ false, 1, 3, 5, 8 }) do -- the glass's older form; lying; as it is now; over everything; across
		local piece = { 1, 0, 0, 100, 1, 1, 60, 0, { 1, 0, 0, 0, 1, 0, 0, 0, 1 }, false, m or nil }
		gen.el["made.tone"] = { n = 4, s = m and 1 or nil, f = f, m = { { piece }, { piece } } }
		KH2Sora.Smear("made.tone", now, at); hooks.RenderScreenspaceEffects(); frame(2); during = {}
		drawn = {}; hooks.PostDrawTranslucentRenderables(false, false, false)
		if m == 5 then -- over everything: at the picture's end, and there the exposure stays 1 for what comes next
			check.eq(#drawn, 0); check.eq(scale, "map"); hooks.PreDrawEffects(); check.eq(type(scale), "table"); check.eq(scale.x, 1); scale = "map"
		end
		check.eq(#drawn > 0 and #during > 0, true, "drawn " .. tostring(m)); for _, v in ipairs(during) do check.eq(v, 1, m) end
		check.eq(scale, "map", "given back " .. tostring(m)); drawn = {}; hooks.PreDrawEffects(); check.eq(#drawn, 0); check.eq(scale, "map"); frame(30)
	end
	check.eq(hooks.PostDrawEffects, nil); KH2Sora.Smear("made.tone", now, at); hooks.RenderScreenspaceEffects(); check.eq(scale, "map", "only copies there"); check.eq(#logs, 0, tostring(logs[1]))
	render.SetMaterial, render.GetToneMappingScaleLinear = sm, nil; loose = false; frame(30)
end)

check.run("one that goes on is never pushed out by others, and only hidden while the switch is off", function()
	frame(200); local live = true
	KH2Sora.Smear("made.12", now, at, function() return live end); loose = true
	for _ = 1, 12 do KH2Sora.Smear("sora.110", now, at) end
	draw(); check.eq(#drawn, 8, "eight at once, as before"); frame(20); draw(); check.eq(#drawn, 1, "the one that goes on is left")
	conv = 0; frame(3); draw(); check.eq(#drawn, 0); conv = 1; frame(1); draw(); check.eq(#drawn, 1, "back")
	conv = 0; frame(1); KH2Sora.Smear("made.12", now, at, function() return live end); live = false; frame(1); live = true; conv = 1; draw(); check.eq(#drawn, 0, "over while it was hidden")
	conv = 0; KH2Sora.Smear("made.12", now, at, function() return live end); conv = 1; frame(1); draw(); check.eq(#drawn, 1, "begun while it was off"); live = false; frame(1); loose = false
end)

-- user, 2026-12-24: "a blue outline around them": taken before the lava lay on the floor, the picture had the room's turquoise lines in it
check.run("the heat over the burning floor takes the finished picture, after every effect; the other passes stay among the effects", function()
	local hot = true
	_G.KH2Sora.Smear("sora.110", now, at); loose = true
	KH2Sora.Smear("made.12", now, at, function() return hot end)
	drawn, copies = {}, 0; hooks.PostDrawTranslucentRenderables(false, false, false); check.eq(#drawn .. " " .. copies, "1 1", "sora.110 alone")
	drawn, copies = {}, 0; hooks.PreDrawEffects(); check.eq(#drawn .. " " .. copies, "1 1", "then the heat, from a new copy")
	target = {}; hooks.PreDrawEffects(); target = nil; check.eq(#drawn, 1, "not in the water's picture")
	hot = false; frame(1); hooks.PreDrawEffects(); check.eq(#drawn, 1, "over"); loose = false
end)
