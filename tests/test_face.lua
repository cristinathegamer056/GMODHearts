local check = require("lib.check")
local F = require("kh2sora.core.face")
local blink = { { 0, 2, 2, 4 }, { 0, 6, 6, 5 }, { 1, 30, 240, 0 }, { 2, 0, 0, -3 } }
local B = { eyes = { dfl = 1, slot = { [0] = 0, [68] = 2 }, script = { { { 1, 2, 2, 0 }, { 2, 0, 0, -1 } }, blink, { { 0, 2, 2, 11 }, { 2, 0, 0, -1 } } } },
	mouth = { dfl = 0, slot = { [76] = 1 }, script = { { { 1, 2, 2, 0 }, { 3, 0, 0, 0 } }, { { 0, 2, 2, 7 }, { 2, 0, 0, -1 } } } },
	motion = { a300 = { { 0, 18, 76 }, { 0, 45, 68 } }, long = { { 5, -1, 68 } } } }
local function low(a) return a end
check.run("test_face_slots", function()
	local e, m = F.slots(B, "a300", 0); check.eq(e, 2); check.eq(m, 1)
	e, m = F.slots(B, "a300", 18); check.eq(e, 2); check.eq(m, 0, "its range is over: the default")
	e, m = F.slots(B, "a300", 45); check.eq(e, 1); check.eq(m, 0)
	check.eq(F.slots(B, "long", 4), 1); check.eq(F.slots(B, "long", 999), 2, "to the end"); check.eq(F.slots(B, "idle", 0), 1, "no rows: the blink")
end)
check.run("test_face_blink", function()
	local st, seen = {}, {}
	for i = 0, 45 do seen[i] = F.step(st, B.eyes, 1, i == 0 and 0 or 1, low) or "skin" end
	check.eq(seen[0], 4); check.eq(seen[1], 4); check.eq(seen[2], 5); check.eq(seen[7], 5); check.eq(seen[8], "skin"); check.eq(seen[37], "skin")
	check.eq(seen[38], 4, "again after 30"); check.eq(seen[40], 5)
end)
check.run("test_face_fixed_and_stop", function()
	local st = {}
	for _ = 1, 9 do check.eq(F.step(st, B.eyes, 2, 1.3, low), 11) end
	check.eq(F.step(st, B.eyes, 1, 1, low), 4, "another script starts at once")
	local m = {}
	for _ = 1, 9 do check.eq(F.step(m, B.mouth, 0, 5, low), nil) end
	check.eq(F.step({}, B.eyes, 99, 1, low), nil, "no such script")
end)
check.run("test_face_long_gap", function() -- a frame of 5 s: no endless loop, and it goes on
	local st = {}
	F.step(st, B.eyes, 1, 0, low); F.step(st, B.eyes, 1, 300, low)
	local n = 0
	for _ = 1, 200 do if F.step(st, B.eyes, 1, 1, low) then n = n + 1 end end
	check.eq(n > 5, true)
end)
-- user, 2026-12-24: in the battle idle Roxas' eyes went the other way than his head. DATA: picture 1 plays in Sora's own bidle while his head is turned
-- to his one side (GFR 18 to 98), in Roxas' own bidle while it is turned to the other (125 to 188), picture 3 the opposite
check.run("test_face_turned", function()
	local eyes = { dfl = 0, cols = 5, slot = { [24] = 1, [28] = 2, [5] = 3 }, script = { { { 0, 2, 2, 4 }, { 1, 30, 240, 0 }, { 2, 0, 0, -3 } },
		{ { 0, 2, 2, 4 }, { 0, 2, 2, 1 }, { 2, 0, 0, -1 } }, { { 0, 2, 2, 3 }, { 2, 0, 0, -1 } }, { { 0, 2, 2, 2 }, { 1, 1, 3, 3 } } } }
	local t = F.turned(eyes)
	check.eq(t.script[2][1][4], 4, "the blink before it"); check.eq(t.script[2][2][4], 3); check.eq(t.script[3][1][4], 1); check.eq(t.script[4][1][4], 2, "down stays down")
	check.eq(t.script[4][2][4], 3, "only pictures shown (op 0)"); check.eq(t.script[2][3][4], -1); check.eq(t.script[1][3][4], -3)
	check.eq(t.slot[24], 1); check.eq(t.cols, 5); check.eq(t.dfl, 0); check.eq(eyes.script[2][2][4], 1, "the data stays")
	check.eq(F.step({}, t, t.slot[28], 0, low), 1)
end)
check.run("test_face_roxas_turned", function() -- the glue: what is painted on each for Sora's battle idle
	local hooks, pic, cur = {}, nil, nil
	local function nop() end
	_G.CLIENT, _G.RT_SIZE_NO_CHANGE, _G.MATERIAL_RT_DEPTH_NONE, _G.IMAGE_FORMAT_BGRA8888, _G.TEXFILTER = true, 0, 0, 0, { POINT = 1 }
	_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
	_G.CreateClientConVar = function(_, d) return { GetBool = function() return d == "1" end, GetString = function() return d end } end
	_G.hook = { Add = function(_, _, fn) hooks[1] = fn end }
	_G.GetRenderTargetEx = function(n) return { GetName = function() return n end } end
	_G.CreateMaterial = function(n) return { n = n, SetTexture = nop } end
	_G.Material = function(n) return { n = n } end
	_G.render = { PushRenderTarget = nop, PopRenderTarget = nop, PushFilterMag = nop, PushFilterMin = nop, PopFilterMag = nop, PopFilterMin = nop }
	_G.cam = { Start2D = nop, End2D = nop }
	_G.surface = { SetDrawColor = nop, SetMaterial = function(m) cur = m.n end, DrawPoly = function(q)
		if cur:find("face/", 1, true) then pic = cur:match("[%w_]+$") .. " " .. math.floor(q[1].u * 512 / 96 + 0.5) end end }
	_G.IsValid = function(e) return e ~= nil end
	_G.RealTime = function() return 0 end
	local function block(n) return { u = 0, v = 0, w = 96, h = 48, cols = 5, y = 0, dfl = n, slot = { [24] = 1, [28] = 2, [5] = 3 },
		script = { { { 1, 2, 2, 0 }, { 3, 0, 0, 0 } }, { { 0, 2, 2, 1 }, { 2, 0, 0, -1 } }, { { 0, 2, 2, 3 }, { 2, 0, 0, -1 } }, { { 0, 2, 2, 2 }, { 2, 0, 0, -1 } } } } end
	local shut = { u = 0, v = 0, w = 48, h = 32, cols = 10, y = 192, dfl = 0, slot = {}, script = { { { 1, 2, 2, 0 }, { 3, 0, 0, 0 } } } }
	local data = { sora = { eyes = block(0), mouth = shut, motion = { bidle = { { 18, 98, 24 }, { 98, 156, 28 }, { 156, 200, 5 } } } }, roxas = { eyes = block(0), mouth = shut, motion = {} },
		cos_wi_sora = { skin = "cos_wi_t0", pic = "cos_wi_sora", sw = 512, sh = 256, eyes = block(0), mouth = shut, motion = {} } }
	local function look(roxas, gfr, cos)
		local ent = { GetModel = function() return roxas and "r" or "s" end, GetMaterials = function() return { "models/kh2sora/" .. (cos and "cos_wi_t0" or roxas and "roxas_t1" or "sora_t1") } end, SetSubMaterial = nop, GetSubMaterial = nop }
		local p = setmetatable({ kh2sora_anim = { pick = { base = "bidle", frame = gfr } }, Alive = function() return true end, IsDormant = function() return false end }, { __index = ent })
		_G.LocalPlayer = function() return p end
		_G.player = { GetAll = function() return { p } end }
		_G.KH2Sora = { Log = nop, GenLoad = { when = function(_, _, _, fn) fn(data) end }, IsSora = function() return true end, AnimActive = function() return true end,
			LookOf = function() return cos or roxas and "roxas" or "sora" end, PartEnt = function(_, n) return n == "skin" and (roxas or cos) and ent or nil end }
		dofile("addon/kh2sora/lua/kh2sora/cl_face.lua")
		pic = nil; hooks[1]()
		return pic
	end
	check.eq(look(false, 40), "sora 1"); check.eq(look(true, 40), "roxas 3", "slot 24"); check.eq(look(false, 120), "sora 3"); check.eq(look(true, 120), "roxas 1", "slot 28")
	check.eq(look(true, 180), "roxas 2", "down"); check.eq(look(true, 5), nil, "ahead: the skin"); check.eq(data.roxas.eyes.script[2][1][4], 1, "his data stays")
	-- the world costumes wear Sora's own face: KH2 plays the same pictures on them for the same motions
	check.eq(look(false, 40, "wi"), "cos_wi_sora 1", "a costume: as Sora"); check.eq(look(false, 120, "wi"), "cos_wi_sora 3")
end)
-- the PC version's sharper face (decided, 2026-12-26): its copy is as big as the screen shows him, not bigger: without smaller versions of it, it would flicker
check.run("test_face_size", function()
	local P = F.PER_UNIT
	check.eq(F.size(4, 6, nil), 1, "KH2's camera, 1080 lines: 6 points of the screen a unit"); check.eq(F.size(4, P, nil), 1)
	check.eq(F.size(4, P * 1.01, nil), 2); check.eq(F.size(4, P * 2.01, nil), 4); check.eq(F.size(4, P * 99, nil), 4); check.eq(F.size(2, P * 99, nil), 2, "no bigger one")
	check.eq(F.size(4, nil, 2), 1, "no view yet")
	check.eq(F.size(4, P * 0.95, 2), 2, "no to and fro at the border"); check.eq(F.size(4, P * 0.8, 2), 1); check.eq(F.size(4, P * 1.9, 4), 4); check.eq(F.size(4, P * 0.5, 4), 1)
end)
check.run("test_face_share", function() -- the big places go to the nearest on the screen
	local P = F.PER_UNIT
	local function share(...) local l = {}; for i, x in ipairs({ ... }) do l[i] = { top = x[3] or 4, px = x[1], now = x[2] } end; F.share(l); local o = {}; for i, x in ipairs(l) do o[i] = x.size end; return table.concat(o, " ") end
	check.eq(share({ P }, { P * 3 }, { P * 1.5 }), "1 4 2")
	check.eq(share({ P * 2.5 }, { P * 9 }, { P * 3 }, { P * 5 }), "2 4 2 4", "two of the biggest: not the first in the list")
	check.eq(share({ P * 9 }, { P * 9 }, { P * 1.1 }, { P * 1.9 }, { P * 1.8 }, { P * 1.7 }, { P * 1.6 }), "4 4 1 2 2 2 2")
	check.eq(share({ P * 5, 4 }, { P * 5.2, 4 }, { P * 5.5, 2 }), "4 4 2", "a little nearer: who has the place keeps it")
	check.eq(share({ P * 5, 4 }, { P * 5.2, 4 }, { P * 7, 2 }), "2 4 4", "much nearer: he gets it")
	check.eq(share({ P * 5.2, 4 }, { P * 5.5, 2 }), "4 4", "a free place: up at once")
	check.eq(share({ P * 9, nil, 2 }, { P * 9 }, { P * 8 }), "2 4 4", "Christmas Town's has no bigger one")
	check.eq(share({ nil }), "1")
end)
