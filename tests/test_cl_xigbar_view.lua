-- cl_boss_xigbar.lua under small GMod stubs: what one player's screen shows of Xigbar's scope (four members plan, G3 lane V). The picture is made up; KH2SORA_SCOPE_GEN = a real gen/scope/xigbar.lua
-- of this PC: that one is drawn too (else skipped)
local check = require("lib.check")
local Link = require("kh2sora.core.xigbar_link")
local Units = require("kh2sora.core.units")
local U = Units.khcm_to_u(1)
local V = {}
V.__index = V
local function Vector(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
V.__add = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
V.__sub = function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__mul = function(a, k) return Vector(a.x * k, a.y * k, a.z * k) end
function V:SetUnpacked(x, y, z) self.x, self.y, self.z = x, y, z end
function V:Distance(b) local d = self - b; return math.sqrt(d.x ^ 2 + d.y ^ 2 + d.z ^ 2) end
function V:Angle() return { p = -math.deg(math.atan2(self.z, math.sqrt(self.x ^ 2 + self.y ^ 2))), y = math.deg(math.atan2(self.y, self.x)), r = 0 } end

local function made(edit) -- five groups: an aim, an aim after a shot, the white (once, all of the screen), the end (once), Break
	local base = dofile("tests/fixtures/hud_fake.lua")
	local Stub = require("lib.hud_stub")
	local g = { rect = { -10, -10, 10, 10 }, f1 = 60, loop0 = 30 }
	Stub.add_ag(base, 90, g); Stub.add_ag(base, 91, g); Stub.add_ag(base, 92, { rect = { -343, -231, 343, 240 }, f1 = 60, noloop = 1 }); Stub.add_ag(base, 93, { rect = { -9, -9, 9, 9 }, f1 = 30, noloop = 1 })
	Stub.add_ag(base, 94, { rect = { -50, -50, 50, 50 }, f1 = 60, loop0 = 30 })
	local q = base.seqs.gauge
	local t = { v = 1, key = "xigbar", sheets = { scope = {} }, seqs = { scope = q }, ags = { 90, 91, 94, 93, 92 }, cover = 343 }
	for k, v in pairs(base.sheets[q.sheet]) do t.sheets.scope[k] = v end
	t.sheets.scope.mat = "kh2sora/hud/scope_xigbar.png"; q.sheet = "scope"
	if edit then edit(t) end
	return t
end

local function rig(o)
	o = o or {}
	local S = require("lib.hud_stub").new({ made = true, w = o.w, h = o.h, paint = {} })
	local K, me = S.K, S.me
	_G.Vector = Vector
	S.eye, S.ang = Vector(0, -200, 60), { p = 0, y = 90, r = 0, Forward = function() return Vector(0, 1, 0) end }
	_G.EyePos, _G.EyeAngles = function() return S.eye end, function() return S.ang end
	S.cams = 0
	_G.cam = _G.cam or {}
	_G.cam.Start2D, _G.cam.End2D = function() S.cams = S.cams + 1 end, function() S.cams = S.cams - 1 end
	S.b = { GetBossName = function() return S.name or "xigbar" end, at = Vector(0, 800, 200) }
	me.nw.kh2sora_boss = S.b
	me.GetNW2String, me.GetNW2Vector = me.GetNW2Int, me.GetNW2Int
	S.camera = true
	K.CameraOn = function() return S.camera end
	K.BossHold = function() return S.hold end
	K.BossHolder = function(p) local b = p.nw.kh2sora_boss; return IsValid(b) and b or nil end
	K.BossDrawnTime = function() return S.now - 0.1 end
	K.BossPlace = function(b) return b.at end
	K.MapLine = function(t) return S.wall and S.wall(t) or { Hit = false } end
	S.reads = 0
	K.GenLoad = { read = function(_, rel) S.reads = S.reads + 1; S.rel = rel; if o.gen == false then return nil, "missing" end return o.gen or made() end }
	dofile("addon/kh2sora/lua/kh2sora/cl_boss_xigbar.lua")
	function S.tell(v)
		if not v then me.nw.kh2sora_xigview = "" return end
		me.nw.kh2sora_xigview = Link.text({ scope = v.scope ~= false, t0 = v.t0 or 100, height = 200, closeup = 150, seq = v.seq or 0, t = v.t or v.t0 or 100, x = v.x or 0, y = v.y or 0 })
		if not v.noaim then me.nw.kh2sora_xigaim, me.nw.kh2sora_xigzoom = Vector(0, 0, 20), v.zoom or 0.4 end
	end
	function S.view(shot, last) return K.XigbarView(shot or 0, last) end
	function S.draw() S.polys = {}; S.hooks["PreDrawHUD/kh2sora_xigbar_scope"](); check.eq(S.cams, 0); check.eq(K.HudDraw.ux, nil); return #S.polys end
	return S
end

check.run("his target looks through the scope: from the picture before, to between them, at what he aims at; the drawn body too", function()
	local S = rig()
	S.now = 100.05; S.tell({}); check.eq(S.view(), nil, "he is not drawn there yet"); check.eq(S.draw(), 0)
	S.now = 100.1
	local v = S.view()
	check.near(v.origin.y, -200, 1e-6); check.near(v.angles.y, 90, 1e-6); check.near(v.fov, math.deg(1.5), 1e-6); check.eq(v.drawviewer, true); check.eq(S.K.XigbarOnView(S.b), true)
	for i = 1, 240 do S.now = 100.1 + i / 60; v = S.view(); check.eq(S.draw() > 0, true) end
	local x, y, z = Link.eye(0, 800, 200 + 200 * U, 0, 0, 20, 0.4, 150 * U)
	check.near(v.origin.x, x, 8); check.near(v.origin.y, y, 8); check.near(v.origin.z, z, 8)
	check.near(v.angles.y, -90, 1); check.eq(v.angles.p > 0, true, "down at him"); check.near(v.angles.r, 0, 0.5)
	check.eq(S.seen("scope view on"), 1)
end)

check.run("it goes on from the script's camera; a newer camera of the script goes before it", function()
	local S = rig()
	S.now = 100.1; S.tell({})
	local v = S.view(99.5, { eye = Vector(30, 700, 220), look = Vector(0, 0, 40), roll = 9, fov = 50 })
	check.near(v.origin.x, 30, 1e-6); check.near(v.origin.y, 700, 1e-6); check.near(v.fov, 50, 1e-6); check.near(v.angles.r, 9, 1e-6)
	S.now = 101; check.eq(S.view(100.95) ~= nil, true, "one that is not drawn yet")
	check.eq(S.view(100.85), nil); check.eq(S.K.XigbarOnView(S.b), false); check.eq(not S.K.XigbarNoBar(S.b), true); S.K.BossHoldView = function() return true end check.eq(S.K.XigbarNoBar(S.b), true, "his cuts"); S.K.BossHoldView = nil check.eq(S.seen("scope view off"), 1)
end)

check.run("the end: his last camera takes over in the frame he is drawn in; out of the fight, down, he gone: at once and for good", function()
	local S = rig()
	S.now = 105; S.tell({}); S.view()
	S.tell({ scope = false, seq = 3, t = 105 }); check.eq(S.view() ~= nil, true); check.eq(S.draw() > 0, true)
	S.now = 105.11; check.eq(S.view(), nil); check.eq(S.draw() > 0, true, "the picture fades over the next camera")
	S.now = 105.7; check.eq(S.draw(), 0, "once")
	for _, how in ipairs({ "left", "down", "gone", "other" }) do
		S = rig(); S.now = 105; S.tell({}); check.eq(S.view() ~= nil, true)
		if how == "left" then S.me.nw.kh2sora_boss = nil elseif how == "down" then S.me.alive = false elseif how == "gone" then S.b.gone = true else S.name = "axel" end
		check.eq(S.view(), nil, how); check.eq(S.draw(), 0, how); check.eq(S.K.XigbarOnView(S.b), false, how)
		if how == "down" then S.me.alive = true; check.eq(S.view(), nil, "not back in it") end
	end
end)

check.run("first person, or switched off: his own view, no aim; the white of the room all the same; held: the view", function()
	for _, how in ipairs({ "first", "off" }) do
		local S = rig()
		if how == "first" then S.camera = false else S.cv.kh2sora_boss_scope = 0 end
		S.now = 105; S.tell({}); check.eq(S.view(), nil, how); check.eq(S.draw(), 0, how)
		local again = 0; S.K.SmearAgain = function(paint) again = again + 1; paint() end; check.eq(again, 0)
		S.tell({ scope = false, seq = 4, t = 104.5 }); check.eq(S.draw() > 0, true, how); check.eq(again, 1, "what shows the frame before has the white in it (D-BOSS-502)")
		if how == "off" then S.tell({}); S.draw(); check.eq(again, 1, "nothing is drawn: nothing new")
		else S.camera = true; S.now = 105.2; S.tell({ t = 105 }); S.view(); again = 0; check.eq(S.draw() > 0, true); check.eq(again, 1, "and the scope's picture (D-BOSS-524)"); S.camera = false end
		S.hold = {}; S.tell({ t0 = 104 }); check.eq(S.view() ~= nil, how == "first", how)
	end
end)

check.run("his pictures go by KH2's own curves: Break's rays and rings shoot out at once (D-BOSS-666)", function()
	local gen = made(function(t) for _, a in ipairs(t.seqs.scope.anims) do a[1], a[19], a[20], a[26], a[28] = a[1] - a[1] % 2, 1, 2, 1, 1 end end)
	local S = rig({ gen = gen })
	S.now = 101; S.tell({ seq = 2, t = 101 }); S.view(); check.eq(S.draw() > 0, true)
	local x0, _, x1 = S.box() local w = x1 - x0
	S.now = 101 + 12.2 / 60; S.tell({ seq = 2, t = 101 }); S.view(); S.draw()
	x0, _, x1 = S.box() check.near((x1 - x0) / w, 2 - 0.8 ^ 3, 0.02, "a fifth of its time: half the way, not a tenth")
end)

check.run("a wall: the eye before it; what he aims at on the floor is no wall", function()
	local S = rig()
	S.wall = function(t)
		check.eq(t.start.z > 20 - 200, true)
		if t.endpos.y > 100 then return { Hit = true, HitPos = Vector(t.endpos.x, 100, t.endpos.z), HitNormal = Vector(0, -1, 0) } end
		return { Hit = false }
	end
	S.tell({})
	for i = 0, 200 do S.now = 100.1 + i / 60; local v = S.view(); check.eq(v.origin.y <= 96.001, true, v.origin.y) end
end)

check.run("the aim in the middle and round on every screen; the white covers it all: 4:3, Steam Deck, 16:9, 21:9, 32:9", function()
	for _, s in ipairs({ { 1024, 768 }, { 1280, 1024 }, { 1280, 800 }, { 1920, 1080 }, { 3440, 1440 }, { 5120, 1440 } }) do
		local S = rig({ w = s[1], h = s[2] })
		S.now = 101; S.tell({ x = 4, y = -4 }); S.view(); check.eq(S.draw() > 0, true)
		local x0, y0, x1, y1 = S.box()
		local unit = math.min(s[2] / 416, s[1] / (512 * 13 / 12))
		check.near(x1 - x0, y1 - y0, 0.01, "round"); check.near(x1 - x0, 20 * unit, 0.01)
		check.near((x0 + x1) / 2, s[1] / 2 + 4 * unit, 0.01); check.near((y0 + y1) / 2, s[2] / 2 - 4 * unit, 0.01)
		check.eq(S.polys[1].mat, "kh2sora/hud/scope_xigbar.png")
		S.tell({ scope = false, seq = 4, t = 100.5 }); S.draw()
		x0, y0, x1, y1 = S.box()
		check.eq(x0 <= 0.01 and y0 <= 0.01 and x1 >= s[1] - 0.01 and y1 >= s[2] - 0.01, true, s[1] .. " x " .. s[2])
	end
end)

check.run("a build without the picture, or a damaged one: one line, the view all the same; read once", function()
	for _, gen in ipairs({ false, made(function(t) t.ags = nil end), made(function(t) t.seqs.scope.parts = nil end), made(function(t) t.v = 9 end) }) do
		local S = rig({ gen = gen })
		S.now = 101; S.tell({})
		for _ = 1, 5 do check.eq(S.view() ~= nil, true); check.eq(S.draw(), 0) end
		check.eq(S.seen("no picture"), 1); check.eq(S.reads, 1)
	end
end)

check.run("nobody pays without him: other bosses, no fight, no local player", function()
	local S = rig()
	S.name = "roxas"; check.eq(S.view(), nil); check.eq(S.draw(), 0); S.me.nw.kh2sora_boss = nil; check.eq(S.draw(), 0)
	_G.LocalPlayer = function() return NULL end; check.eq(S.view(), nil); check.eq(S.draw(), 0); check.eq(S.reads, 0)
	S = rig(); S.now = 90; S.draw(); check.eq(S.reads, 1, "with him: before it is needed"); check.eq(S.rel, "kh2sora/gen/scope/xigbar.lua")
end)

if os.getenv("KH2SORA_SCOPE_GEN") then check.run("the real picture: every group in every frame", function()
	_G.CreateMaterial = function(n) return { SetTexture = function() end, GetName = function() return n end } end -- (its light: cl_hud.lua Plain)
	for _, s in ipairs({ { 1280, 800 }, { 3440, 1440 } }) do
		local S = rig({ gen = dofile(os.getenv("KH2SORA_SCOPE_GEN")), w = s[1], h = s[2] })
		for seq = 0, 4 do
			local most = 0
			S.now = 200; S.tell({ t0 = 150, seq = seq, t = 199.9 }); S.view()
			for i = 0, 700 do S.now = 200 + i / 60; most = math.max(most, S.draw()) end
			check.eq(most > 0, true, "picture " .. seq)
		end
		check.eq(S.seen("no picture"), 0)
	end
end) end
