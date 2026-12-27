-- A boss's moving face (Data Axel plan Task 18): core/bossface.lua, and cl_bossface.lua under small GMod stubs with the real cores. The pictures and
-- numbers are made up in the shape of gen/face.lua.
local check = require("lib.check")
local BossFace = require("kh2sora.core.bossface")
local N = require("kh2sora.core.bossfxnet")

local STILL, OTHER, TALK = { { 0, 2, 2, 0 }, { 2, 0, 0, -1 } }, { { 0, 2, 2, 3 }, { 2, 0, 0, -1 } }, { { 0, 4, 4, 1 }, { 0, 8, 8, 2 }, { 2, 0, 0, -2 } }
local function data()
	return { eyes = { u = 0, v = 68, w = 96, h = 32, cols = 5, y = 0, n = 12, dfl = 1, slot = { [0] = 0, [12] = 1, [65] = 2 },
			script = { STILL, { { 0, 2, 2, 4 }, { 0, 4, 4, 5 }, { 1, 30, 30, 0 }, { 2, 0, 0, -3 } }, { { 0, 2, 2, 6 }, { 2, 0, 0, -1 } } } },
		mouth = { u = 20, v = 18, w = 48, h = 32, cols = 10, y = 96, n = 9, dfl = 0, slot = { [30] = 0, [33] = 1, [66] = 2 }, script = { STILL, TALK, OTHER } },
		motion = { [10] = { { 1, 22, 65 }, { 1, 22, 66 } }, [201] = { { 28, 37, 33 } } } }
end
local B = data()
local function pick(slot, gfr, held) return table.concat({ BossFace.pick(B, slot, gfr, held) }, " ") end

check.run("otherwise the blink; a motion's ranges while they are on", function()
	check.eq(pick(0, 50), "1 0"); check.eq(pick(0, 50, {}), "1 0"); check.eq(pick(nil, 0), "1 0", "no motion yet")
	check.eq(pick(10, 0), "1 0"); check.eq(pick(10, 1), "2 2", "hurt: eyes and mouth"); check.eq(pick(10, 22), "1 0")
	check.eq(pick(201, 30), "1 1", "he shouts: the mouth alone, the eyes blink on")
end)

check.run("the script's picture 33: his mouth from on to off, his eyes go on", function()
	local held = {}
	BossFace.hold(held, B, 33, true); check.eq(pick(0, 0, held), "1 1"); check.eq(pick(0, 999, held), "1 1")
	check.eq(pick(10, 5, held), "2 2", "a motion's range counts in its own frames (EXE)"); check.eq(pick(10, 30, held), "1 1", "then his line again")
	BossFace.hold(held, B, 33, false); check.eq(pick(0, 0, held), "1 0"); check.eq(next(held), nil)
end)

check.run("a stop ends what that part of the face shows, whatever its number was; a number nobody has does nothing", function()
	local held = {}
	BossFace.hold(held, B, 66, true); BossFace.hold(held, B, 65, true); check.eq(pick(0, 0, held), "2 2")
	BossFace.hold(held, B, 33, false); check.eq(pick(0, 0, held), "2 0", "EXE: back to the default")
	BossFace.hold(held, B, 77, true); check.eq(pick(0, 0, held), "2 0")
end)

check.run("no face data: nothing, no error", function()
	check.eq(BossFace.pick(nil, 10, 5, {}), nil); BossFace.hold({}, nil, 33, true)
end)

-- ---------------------------------------------------------------- the glue
local OP = N.OP
local function rig(o)
	o = o or {}
	local S = { t = 100, cv = { kh2sora_face = 1 }, painted = {}, logs = {}, passed = 0, list = {}, rts = 0 }
	local hooks = {}
	_G.CLIENT = true
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.IsValid = function(e) return e ~= nil and not e.gone end
	_G.GetConVar = function(n) return { GetBool = function() return (S.cv[n] or 0) ~= 0 end, GetString = function() return S.cv[n] or "" end } end
	_G.hook = { Add = function(ev, _, fn) hooks[ev] = fn end }
	local function place(x) return { x = x, DistToSqr = function(a, b) return (a.x - b.x) ^ 2 end } end
	_G.LocalPlayer = function() return { GetPos = function() return place(S.me or 0) end } end
	_G.math.random = function(a) return a end
	_G.GetRenderTargetEx = function(n) S.rts = S.rts + 1; return { n = n, GetName = function() return n end } end
	_G.CreateMaterial = function(n, _, t) return { n = n, tex = t["$basetexture"], SetTexture = function() end } end
	_G.Material = function(n) return { n = n } end
	_G.RT_SIZE_NO_CHANGE, _G.MATERIAL_RT_DEPTH_NONE, _G.IMAGE_FORMAT_BGRA8888, _G.TEXFILTER = 0, 0, 0, { POINT = 1 }
	local cur, mat
	_G.render = { PushRenderTarget = function(rt) cur = { rt = rt.n } end, PopRenderTarget = function() S.painted[#S.painted + 1] = cur end,
		PushFilterMag = function() end, PushFilterMin = function() end, PopFilterMag = function() end, PopFilterMin = function() end }
	_G.cam = { Start2D = function() end, End2D = function() end }
	_G.surface = { SetDrawColor = function() end, SetMaterial = function(m) mat = m end, DrawPoly = function(p)
		cur[#cur + 1] = ("%s %g,%g+%gx%g @%g,%g"):format(mat.tex or mat.n, p[1].x, p[1].y, p[3].x - p[1].x, p[3].y - p[1].y, p[1].u * 512, p[1].v * 512) end }
	local gen = o.gen
	if gen == nil then gen = { boss_axel = data() } end
	_G.KH2Sora = { Log = function(f, ...) S.logs[#S.logs + 1] = f:format(...) end, GenLoad = { when = function(_, _, _, fn) S.load = function() fn(gen or nil) end; if not o.late then S.load() end end },
		BossList = function() return S.list end, BossDrawnTime = function() return S.t end, BossDrawn = function(e) return not e.standin end, BossPlace = function(e) return place(e.x) end,
		BossFxTable = function(n) return {}, { motions = { [0] = { len = 240, loop_top = 0 }, [10] = { len = 60, loop_top = 60 }, [201] = { len = 84, loop_top = 84 } }, motion_sets = {} } end,
		BossFxEvents = function() S.passed = S.passed + 1 end }
	_G.RealTime, _G.system, package.loaded["kh2sora.cl_rtback"] = function() return S.t end, { HasFocus = function() return S.away ~= true end }, nil
	S.again = function() dofile("addon/kh2sora/lua/kh2sora/cl_bossface.lua") end
	S.again()
	function S.think() hooks.Think() end
	function S.screen() if hooks.OnScreenSizeChanged then hooks.OnScreenSizeChanged() end end
	function S.boss(name)
		local e = { x = 0, sub = {}, nw = { BossName = name or "axel", MSlot = 0, MSet = 1, MStart = 100, MF0 = 0, MSpeed = 1 } }
		for k in pairs(e.nw) do e["Get" .. k] = function(s) return s.nw[k] end end
		function e:EntIndex() return 7 end
		function e:GetSlow() return self.slow or 0 end
		function e:GetModel() return "models/kh2sora/boss/" .. self.nw.BossName .. ".mdl" end
		function e:GetMaterials() return { "models/kh2sora/boss_axel_t0", "models/kh2sora/boss_axel_t1", "models/kh2sora/boss_axel_t1_a" } end
		function e:SetSubMaterial(i, n) self.sub[i] = n end
		function e:GetSubMaterial(i) return self.sub[i] or "" end
		function e:IsDormant() return self.dorm == true end
		S.list[#S.list + 1] = e
		return e
	end
	function S.frame(t) if t then S.t = t end hooks.PreRender(); return S.painted[#S.painted] or {} end
	function S.motion(e, slot, start, set) e.nw.MSlot, e.nw.MStart, e.nw.MSet = slot, start, set or 1 end
	function S.face(e, t, on, id) KH2Sora.BossFxEvents(e, { { op = OP.se, t = t, id = 1 }, { op = OP.face, t = t, id = id or 33, on = on, handle = 0 } }) end
	return S
end
local SKIN = "models/kh2sora/boss_axel_t1 0,0+256x256 @0,0"
local function eyes(n) return ("kh2sora/face/boss_axel 0,68+96x32 @%d,%d"):format(n % 5 * 96, math.floor(n / 5) * 32) end
local function mouth(n) return ("kh2sora/face/boss_axel 20,18+48x32 @%d,96"):format(n * 48) end
local function shows(S, t, ...)
	local p, want = S.frame(t), { SKIN, ... }
	check.eq(table.concat(p, " | "), table.concat(want, " | "), "at " .. (S.t - 100) * 60)
end

check.run("glue: the blink on his own skin, painted only when a picture changes, worn on the face's material alone", function()
	local S = rig(); local e = S.boss()
	shows(S, 100, eyes(4), mouth(0)); check.eq(e.sub[1], "!kh2sora_bossface_1_m"); check.eq(e.sub[0], nil); check.eq(e.sub[2], nil)
	shows(S, 100 + 3 / 60, eyes(5), mouth(0)); shows(S, 100 + 7 / 60, mouth(0)); local n = #S.painted
	for i = 8, 30 do S.frame(100 + i / 60) end
	check.eq(#S.painted <= n + 1, true, "nothing new: only a few times a second (cl_rtback.lua)"); check.eq(table.concat(S.painted[#S.painted], "|"), table.concat(S.painted[n], "|")); check.eq(S.rts, 1)
end)

check.run("glue: a flinch from the drawn time on that it starts at, then the blink", function()
	local S = rig(); local e = S.boss(); S.frame(101)
	S.motion(e, 10, 102); shows(S, 101.9, mouth(0)) -- (known already, not drawn yet)
	shows(S, 102 + 2 / 60, eyes(6), mouth(3)); shows(S, 102 + 23 / 60, eyes(4), mouth(0))
	S.motion(e, 10, 103, 161); S.frame(103 + 5 / 60); check.eq(S.painted[#S.painted][2] ~= eyes(6), true, "a slot of his second set is another motion")
end)

check.run("glue: the line of the start, slot 33, at its own time, on and off", function()
	local S = rig(); local e = S.boss(); S.frame(101)
	S.face(e, 101.2, true); S.face(e, 102.8, false); check.eq(S.passed, 2, "the effects and sounds get every message as before")
	local p = S.frame(101.1); check.eq(p[#p], mouth(0), "not yet")
	local seen = {}
	for i = 0, 95 do local p = S.frame(101.2 + i / 60 + 1e-6); seen[p[#p]] = true end
	check.eq(seen[mouth(1)], true); check.eq(seen[mouth(2)], true); check.eq(seen[mouth(0)], nil)
	p = S.frame(102.8 + 1e-6); check.eq(p[#p], mouth(0), "off")
end)

check.run("glue: out of sight his line goes on and ends; nothing is painted", function()
	local S = rig(); local e = S.boss(); S.frame(101); e.dorm = true
	S.face(e, 101.2, true); S.face(e, 102.8, false); S.frame(101.5); local n = #S.painted; S.frame(103); check.eq(#S.painted, n); check.eq(e.sub[1], nil)
	e.dorm = false; local p = S.frame(103.1); check.eq(p[#p], mouth(0)); check.eq(e.sub[1], "!kh2sora_bossface_1_m"); check.eq(S.rts, 1, "the same copy again")
end)

check.run("glue: far away, switched off, a stand-in, gone: the model's own face", function()
	for _, how in ipairs({ "far", "off", "standin", "gone" }) do
		local S = rig(); local e = S.boss(); S.frame(100); check.eq(e.sub[1] ~= nil, true)
		if how == "far" then S.me = 600 elseif how == "off" then S.cv.kh2sora_face = 0 elseif how == "standin" then e.standin = true else e.gone = true; S.list = {} end
		S.frame(101); if how ~= "gone" then check.eq(e.sub[1], nil, how) end
		S.list = {}; e.gone = true; local f = S.boss(); S.me, S.cv.kh2sora_face = 0, 1; S.frame(102); check.eq(f.sub[1], "!kh2sora_bossface_1_m", how .. ": the copy is free for the next one"); check.eq(S.rts, 1)
	end
end)

check.run("glue: no face data, an old build without him, Roxas: the model's own face, no error", function()
	for _, gen in ipairs({ false, { sora = data() }, { boss_axel = data(), roxas = data() } }) do
		local S = rig({ gen = gen }); local e = S.boss(gen and gen.boss_axel and "roxas" or "axel")
		S.face(e, 100.1, true); S.frame(100); S.frame(101); check.eq(#S.painted, 0); check.eq(next(e.sub), nil); check.eq(S.passed, 1)
	end
	local S = rig({ late = true }); local e = S.boss(); S.face(e, 100.1, true); S.frame(101); check.eq(#S.painted, 0, "the table is not here yet")
	S.load(); local p = S.frame(101.1); check.eq(p[#p], mouth(1), "it is: his line too")
end)

-- his blink starts at 100: eyes 4 for 2 GFR of game time, 5 for 4, the skin's for 30
local function blinkAt(S, t) local p = S.frame(t); return #p == 3 and p[2] or "skin" end

check.run("glue: he has beaten the last one: his face on the game over event's time, 8 GFR, then a tenth", function()
	local S = rig(); local e = S.boss(); S.frame(100)
	for i = 1, 8 do S.frame(100 + i / 60) end
	check.eq(blinkAt(S, 100 + 8 / 60), "skin")
	for i = 9, 34 do S.frame(100 + i / 60) end -- 34 of his 36 GFR have run
	e.slow = 100 + 26 / 60 -- (known a little late, as over the net: the event's 8 GFR at full speed end at 34)
	check.eq(blinkAt(S, 100 + 44 / 60), "skin", "1 GFR of game time later"); check.eq(blinkAt(S, 100 + 53 / 60), "skin")
	check.eq(blinkAt(S, 100 + 57 / 60), eyes(4)); check.eq(blinkAt(S, 100 + 70 / 60), eyes(4)); check.eq(blinkAt(S, 100 + 77 / 60), eyes(5))
end)

check.run("glue: he is beaten: his face stands still with him for 104 GFR, then 22 GFR of full speed, then a tenth", function()
	local S = rig(); local e = S.boss(); S.frame(100); S.frame(100 + 1 / 60)
	KH2Sora.BossFxEvents(e, { { op = OP.death, t = 100 + 1 / 60, id = 0, handle = 16 } })
	for i = 2, 105, 3 do check.eq(blinkAt(S, 100 + i / 60), eyes(4), "frozen " .. i) end
	check.eq(blinkAt(S, 100 + 107 / 60), eyes(5)); check.eq(blinkAt(S, 100 + 112 / 60), "skin")
	for i = 113, 253, 4 do check.eq(blinkAt(S, 100 + i / 60), "skin", "slow " .. i) end
	check.eq(blinkAt(S, 100 + 262 / 60), eyes(4), "30 GFR of game time after the blink: 22 at full speed, the rest at a tenth")
end)

check.run("glue: another screen size: the copy is painted again", function()
	local S = rig(); S.boss(); S.frame(100); local n = #S.painted; S.frame(100); check.eq(#S.painted, n); S.screen(); S.frame(100); check.eq(#S.painted, n + 1)
end)

check.run("glue: a reset of the graphics (his face would stay black until he blinks): painted at once when he is back, a few times a second anyway", function()
	local S = rig(); S.boss(); S.cv.kh2sora_debug_face_pic = "0_0"; S.frame(100); S.think(); local n = #S.painted; S.frame(100.1); S.think(); S.frame(100.2); check.eq(#S.painted, n, "nothing new")
	S.away = true; S.think(); S.away = false; S.think(); S.frame(100.2); check.eq(#S.painted, n + 1, "alt-tab"); S.frame(100.2); check.eq(#S.painted, n + 1, "once")
	n = #S.painted; for i = 1, 60 do S.t = 100.2 + i / 60; S.think(); S.frame() end; check.eq(#S.painted >= n + 2 and #S.painted <= n + 4, true, "a second: " .. #S.painted - n)
	n = #S.painted; S.think(); S.t = S.t + 0.15; S.think(); S.frame(); local soon = #S.painted; S.t = S.t + 5; S.think(); S.frame(); check.eq(#S.painted, soon + 1)
end)
check.run("glue: nothing is kept for one without a face: Roxas, a weapon, also when the table comes later", function()
	local many = {}; for i = 1, 50 do many[i] = { op = OP.face, t = 1000, id = 33, on = true, handle = 0 } end
	local weak = setmetatable({}, { __mode = "k" })
	for _, late in ipairs({ false, true }) do
		local S = rig({ late = late })
		for _, n in ipairs({ "axel_light", "roxas" }) do local e = S.boss(n); KH2Sora.BossFxEvents(e, many); weak[e] = true end
		table.remove(S.list, 1) -- (a weapon is in no list of bosses)
		if late then S.load() end
		S.frame(100)
		S.list = {} -- (not gone for the engine: only a table of ours could still hold him)
		S.frame(101); collectgarbage(); collectgarbage()
		check.eq(next(weak), nil, late and "late" or "at once")
	end
end)

check.run("glue: loaded again, the messages are read once and handed on once", function()
	local S = rig(); S.again(); S.again(); local e = S.boss(); S.face(e, 100, true); check.eq(S.passed, 1)
	local n, is = 0, _G.IsValid; _G.IsValid = function(x) if x == e then n = n + 1 end return is(x) end
	KH2Sora.BossFxEvents(e, {}); _G.IsValid = is; check.eq(n, 1, "one reader, not three"); local p = S.frame(100.01); check.eq(p[#p], mouth(1))
end)

check.run("his real face, when KH2SORA_AXEL_FACE_GEN names a gen/face.lua", function()
	local path = os.getenv("KH2SORA_AXEL_FACE_GEN")
	if not path then print("SKIP KH2SORA_AXEL_FACE_GEN not set") return end
	local b, F, n = dofile(path).boss_axel, require("kh2sora.core.face"), 0
	for slot, rows in pairs(b.motion) do
		n = n + 1
		for _, r in ipairs(rows) do
			local e, m = BossFace.pick(b, slot, r[1], {})
			for _, x in ipairs({ { b.eyes, e }, { b.mouth, m } }) do
				local pic = F.step({}, x[1], x[2], 0, function(a) return a end)
				check.eq(pic == nil or pic < x[1].n, true, slot .. " " .. r[3])
			end
			check.eq((b.eyes.slot[r[3]] or b.mouth.slot[r[3]]) ~= nil, true)
		end
	end
	check.eq(n, 27); check.eq(b.mouth.slot[33] ~= nil and b.eyes.slot[33] == nil, true)
end)

check.run("the PC version's sharper face: as big as the screen shows him", function()
	local gen = { boss_axel = data() }
	gen.boss_axel.hd, gen.boss_axel.sk, gen.boss_axel.pic = 4, "boss_axel", "boss_axel"
	local S = rig({ gen = gen })
	local b = S.boss()
	local function first() S.painted = {}; S.frame(); return S.painted[1] end
	KH2Sora.FacePixels = function() return 6 end
	local p = first(); check.eq(p[1]:match("^%S+ %S+"), "kh2sora/face/boss_axel_skin1 0,0+256x256"); check.eq(p[2]:match("^%S+ %S+"), "kh2sora/face/boss_axel 0,68+96x32")
	KH2Sora.FacePixels = function() return 15 end
	p = first(); check.eq(p[1]:match("^%S+ %S+"), "kh2sora/face/boss_axel_skin2 0,0+512x512"); check.eq(p[2]:match("^%S+ %S+"), "kh2sora/face/boss_axel_2 0,136+192x64")
	KH2Sora.FacePixels = function() return 60 end
	p = first(); check.eq(p[1]:match("^%S+ %S+"), "models/kh2sora/boss_axel_t1 0,0+1024x1024"); check.eq(p[2]:match("^%S+ %S+"), "kh2sora/face/boss_axel_4 0,272+384x128")
	check.eq(b ~= nil, true)
end)

-- DATA N_HB630.mdlx: his face is on the first picture of the body, 512 x 256; gen/face.lua says so (tex, sw, sh)
local function seph() local b = data(); b.tex, b.sw, b.sh = 0, 512, 256; return b end
local function sephBoss(S)
	local e = S.boss("sephiroth")
	e.GetMaterials = function() return { "models/kh2sora/boss_sephiroth_t1", "models/kh2sora/boss_sephiroth_t0_a", "models/kh2sora/boss_sephiroth_t0" } end
	return e
end
check.run("a face on another picture and of another size (Sephiroth): that material is changed, the whole skin is painted; Axel's beside him as ever", function()
	local S = rig({ gen = { boss_axel = data(), boss_sephiroth = seph() } }); local e = sephBoss(S)
	local rts, make = {}, _G.GetRenderTargetEx
	_G.GetRenderTargetEx = function(n, w, h) rts[#rts + 1] = w .. "x" .. h; return make(n) end
	local p = S.frame(100)
	check.eq(e.sub[2], "!kh2sora_bossface_1_m"); check.eq(e.sub[0], nil); check.eq(e.sub[1], nil, "his hair's see-through edge keeps its own")
	check.eq(p[1], "models/kh2sora/boss_sephiroth_t0 0,0+512x256 @0,0"); check.eq(p[2]:match("^%S+ %S+"), "kh2sora/face/boss_sephiroth 0,68+96x32")
	check.eq(rts[1], "512x256")
	-- he goes, Axel comes: a copy of another shape is not for him
	S.list = {}; e.gone = true; S.frame(100.1); local a = S.boss(); p = S.frame(100.2)
	check.eq(rts[2], "256x256"); check.eq(p[1], SKIN); check.eq(a.sub[1], "!kh2sora_bossface_2_m")
end)
check.run("the same with the PC version's sharper pictures", function()
	local gen = { boss_sephiroth = seph() }
	gen.boss_sephiroth.hd, gen.boss_sephiroth.sk, gen.boss_sephiroth.pic = 4, "boss_sephiroth", "boss_sephiroth"
	local S = rig({ gen = gen }); sephBoss(S)
	KH2Sora.FacePixels = function() return 60 end
	local p = S.frame(100); check.eq(p[1]:match("^%S+ %S+"), "models/kh2sora/boss_sephiroth_t0 0,0+2048x1024"); check.eq(p[2]:match("^%S+ %S+"), "kh2sora/face/boss_sephiroth_4 0,272+384x128")
	KH2Sora.FacePixels = function() return 6 end
	p = S.frame(100.1); check.eq(p[1]:match("^%S+ %S+"), "kh2sora/face/boss_sephiroth_skin1 0,0+512x256")
end)
