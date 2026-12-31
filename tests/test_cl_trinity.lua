-- cl_trinity.lua under small GMod stubs, with the menu's core: Break's own rule, "Stop" in Limit's place, the gauge. The state itself: tests/test_trinity_move.lua ; the real menu, the real input
-- and the light: tests/test_cl_cmenu.lua, test_cl_input.lua, test_cl_limit.lua
local check = require("lib.check")
local TrinMove, Gauge = require("kh2sora.core.trinmove"), require("kh2sora.core.tringauge")
local CMenu, In, TM = require("kh2sora.core.cmenu"), require("kh2sora.core.cmenuinput"), require("kh2sora.core.trinmenu")
local hooks, f, asked, slot, rects, words, seqs, alive = {}, nil, 0, {}, {}, 0, { a870 = 5 }, true
local w, h, gone = 1920, 1080, {}
_G.CLIENT = true
_G.IsValid = function(e) return e ~= nil end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.hook = { Add = function(ev, n, fn) hooks[ev] = fn end }
_G.FrameTime = function() return 1 / 60 end
_G.ScrW, _G.ScrH = function() return w end, function() return h end
_G.draw = { NoTexture = function() end }
local col
_G.surface = { SetAlphaMultiplier = function(a) _G.ALPHA = a end, SetDrawColor = function(r, g, b, a) col = r .. "," .. g .. "," .. b end, DrawRect = function(x, y, rw, rh) rects[#rects + 1] = { x = x, y = y, w = rw, h = rh, col = col } end, DrawPoly = function() end }
local me = { Alive = function() return alive end, GetModel = function(s) return s.mdl end, mdl = "sora", LookupSequence = function(_, n) return seqs[n] or -1 end }
_G.LocalPlayer = function() return me end
local menu, hud, dev = true, true, nil
_G.KH2Sora = { IsSora = function() return true end, TrinityOf = function() return f end, TrinityAsk = function() asked = asked + 1 end, CMenuActive = function() return menu end, HudOn = function() return hud end,
	HudLine = function() words = words + 1 return true end, InputDevice = nil,
	ReactionSlot = { set = function(id, e) slot[id] = e end, clear = function(id) slot[id] = nil gone[#gone + 1] = id end } }
local K = KH2Sora
dofile("addon/kh2sora/lua/kh2sora/cl_trinity.lua")
local function st(gfr, d74, d75, bmin) return { mode = "trinity", gfr = gfr, d74 = d74, d75 = d75, bmin = bmin } end
local GAP, STOPPED = 1, 2

check.run("a build without the motion in his model: no Trinity ; another body is asked again", function()
	check.eq(K.TrinityDrawn(), true) seqs = {} check.eq(K.TrinityDrawn(), true, "(asked once a model)") me.mdl = "roxas" check.eq(K.TrinityDrawn(), false) seqs, me.mdl = { a870 = 1 }, "sora" check.eq(K.TrinityDrawn(), true)
end)

check.run("Break: from GFR 215, through the whole next pass, gone with the last motion ; never after Stop ; plain or KH2's slot", function()
	local function b(...) f = st(...) hooks.Think() return slot.trin_break ~= nil end
	f = nil hooks.Think() check.eq(#gone, 0, "nobody's slot is touched")
	check.eq(b(214, 1, 0, 120), false) check.eq(b(215, 1, 0, 104), true) check.eq(slot.trin_break.text, "Break") check.eq(slot.trin_break.glyph, true) check.eq(slot.trin_break.dim, nil, "green, not dark")
	check.eq(b(0, 2, 0, 98), true) check.eq(b(130, 2, 0, 90), true) check.eq(b(0, 1, GAP, 50), true, "the gap") check.eq(b(0, 2, GAP, 0), false)
	check.eq(b(200, 3, 0, 0), true, "to the end of the last motion") check.eq(b(217, 1, STOPPED, 80), false)
	b(215, 1, 0, 104) f = nil hooks.Think() check.eq(slot.trin_break, nil) check.eq(#gone > 0, true)
	menu = false b(215, 1, 0, 104) check.eq(slot.trin_break.text:sub(-5), "Break") menu = true
	alive = false hooks.Think() check.eq(slot.trin_break, nil, "he died") alive = true f = nil
end)

local v = TM.new()
local function state() return { form = 0, drive_on = true, drive_rows = {}, trin_rows = (TM.fill(v, f and "limit" or nil, true)), trin_why = f and "limit" or nil, trin_stop = K.TrinityStops() } end
check.run("the row: Limit, Stop from the first picture, a dark Limit at time 0 or once stopped, Limit again ; Summon and Party dark ; the page stays", function()
	local m = CMenu.new() m.second = true
	local function r() return CMenu.rows(m, state())[4] end
	check.eq(r().label .. r().state, "Limit0") check.eq(TM.fill(v, nil, true)[1].state, 2, "Trinity is orange")
	f = st(0, 1, 0, 180) check.eq(r().id .. r().state, "trinstop0") check.eq(r().label, "Stop") check.eq(r().wide, true) check.eq(r().icon, nil)
	check.eq(CMenu.rows(m, state())[2].state, 5) check.eq(CMenu.rows(m, state())[3].state, 5)
	f = st(130, 3, 0, 0) check.eq(r().label .. r().state, "Limit5") check.eq(r().wide, nil) check.eq(r().why, "limit")
	f = st(60, 1, STOPPED, 180) check.eq(r().label .. r().state, "Limit5") f = nil check.eq(r().label .. r().state, "Limit0") check.eq(m.second, true)
end)

check.run("choosing Stop by pad, mouse and wheel: one press, KH2's sound ; the cursor to Attack ; kh2sora_limit is the keyboard's way there and back ; over: his page as before", function()
	local m = CMenu.new() m.second, m.cur = true, 4 f = st(20, 1, 0, 180)
	for _, ev in ipairs({ { confirm = true }, { attack_key = true }, { key_confirm = true } }) do local o = In.route(m, state(), ev) check.eq(o.action.kind, "trinstop") check.eq(o.sound, "decide") check.eq(o.attack, false, "no swing") end
	check.eq(In.route(m, state(), { right = true }).action, nil, "it opens nothing")
	check.eq(K.TrinityStop(), true) check.eq(asked, 1) CMenu.picked(m) check.eq(m.cur, 1) check.eq(m.second, true)
	f = st(20, 1, STOPPED, 180) check.eq(K.TrinityStop(), false) check.eq(asked, 1) check.eq(In.route(m, state(), { key_limit = true }).action.kind, "error")
	m = CMenu.new() f = st(20, 1, 0, 180)
	check.eq(In.route(m, state(), { key_limit = true }).action.id, "trinstop") check.eq(m.second, true) check.eq(m.cur, 4) check.eq(CMenu.rows(m, state())[4].label, "Stop")
	In.route(m, state(), { key_limit = true }) check.eq(m.second, false) check.eq(m.cur, 1)
	In.route(m, state(), { key_limit = true }) f = nil CMenu.rows(m, state()) check.eq(m.second, false, "the Limit is over: back by itself") check.eq(m.cur, 1)
	check.eq(In.route(m, state(), { key_limit = true }).action.kind, "open") check.eq(m.page, "limits") CMenu.rows(m, state()) check.eq(m.page, "limits", "an open list is left alone")
end)

check.run("the gauge: in from the right edge in GFR 4 to 8, yellow to the right end, empties toward the right, out to the right and fading ; every screen ; not without KH2's screen", function()
	local function paint(n) for _ = 1, n do rects, words = {}, 0 hooks.HUDPaint() end end
	local function yellow() for _, r in ipairs(rects) do if r.col == table.concat(Gauge.COLOUR, ",") then return r end end end
	for _, s in ipairs({ { 1920, 1080 }, { 1280, 800 }, { 800, 600 }, { 2560, 1080 } }) do
		w, h = s[1], s[2]
		f = nil paint(20) check.eq(#rects, 0) f = st(0, 1, 0, 180) paint(4) check.eq(#rects, 0) paint(2) local from = yellow().x paint(6)
		local full = yellow() check.eq(from > full.x, true) check.eq(words, 1) check.eq(full.x > w / 2 and full.x + full.w < w and full.y >= 0 and full.y + full.h < h / 4, true, w)
		f.bmin = 90 paint(1) local half = yellow() check.near(half.w, full.w / 2, 2) check.near(half.x + half.w, full.x + full.w, 1) f.bmin = 0 paint(1) check.eq(yellow(), nil) check.eq(#rects > 0, true, "its frame is still there")
		f.bmin = 90 paint(1) f = nil paint(12) check.eq(yellow().x > half.x, true) check.eq(ALPHA, 1, "put back") paint(12) check.eq(#rects, 0)
	end
	f = st(0, 1, 0, 180) hud = false paint(20) check.eq(#rects, 0) hud = true f = nil paint(80)
end)

check.run("the enemy's bar makes room: down 38 at once, quick then slow, there before the gauge ; stays through Break ; up again 30 GFR after the end ; a new Trinity in between: down again", function()
	local function go(n) for _ = 1, n do hooks.HUDPaint() end return K.TrinityBarDrop() end
	f = nil check.eq(go(80), 0) f = st(0, 1, 0, 180) check.eq(go(2) > 14, true) check.near(go(2), 38 * (1 - 0.6 ^ 2), 0.5) check.near(go(30), 38, 0.1) f = st(0, 2, 0, 90) check.near(go(60), 38, 0.01)
	f = nil check.near(go(28), 38, 0.01) check.eq(go(4) < 30, true) check.eq(go(40), 0)
	f = st(0, 1, 0, 180) go(40) f = nil go(33) f = st(0, 1, 0, 180) check.near(go(30), 38, 0.1) f = nil go(80)
end)

check.run("the files are sent and loaded", function()
	local s = io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb"):read("*a")
	for _, l in ipairs({ 'AddCSLuaFile("kh2sora/core/trinity.lua")', 'AddCSLuaFile("kh2sora/core/trinmove.lua")', 'AddCSLuaFile("kh2sora/core/tringauge.lua")', 'AddCSLuaFile("kh2sora/sh_trinity.lua")', 'AddCSLuaFile("kh2sora/cl_trinity.lua")',
		'include("kh2sora/cl_trinity.lua")', 'include("kh2sora/sh_trinity.lua")', 'include("kh2sora/sv_trinity.lua")' }) do check.eq(s:find(l, 1, true) ~= nil, true, l) end
	check.eq(s:find('AddCSLuaFile("kh2sora/sv_trinity.lua")', 1, true), nil)
end)
