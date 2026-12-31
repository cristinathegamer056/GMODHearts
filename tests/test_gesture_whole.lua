-- The gestures from the button to every screen, all the real files together: D-pad Left in the command menu (core/cmenu.lua, cmenuinput.lua, gesturemenu.lua), cl_gesture.lua, the press,
-- the Move hook on his PC and on the server, what the others draw. The table has the convert's form (builder/gmod/gestures.py), made-up lengths. And without any of it: as before
local check = require("lib.check")
local X = require("lib.move_world")
local PH, Gesture, Pack = require("kh2sora.core.presshold"), require("kh2sora.core.gesture"), require("kh2sora.core.loco_pack")
local CMenu, In = require("kh2sora.core.cmenu"), require("kh2sora.core.cmenuinput")
local fixture = require("fixtures.combat_ref")
local cv = {}
for l in io.lines("addon/kh2sora/lua/autorun/kh2sora_init.lua") do local n, d = l:match('CreateConVar%("([%w_]+)", "([^"]*)"') if n then cv[n] = tonumber(d) or d end end

local function one(seq, len, loop) return { seq = seq, len = len, loop = loop } end
local function gen(lack)
	local t = {}
	for _, id in ipairs({ "wave", "hi", "victory", "relax", "shrug" }) do t[id] = { one("gs_" .. id, 80, false) } end
	for _, id in ipairs({ "cheer", "arms" }) do t[id] = { one("gs_" .. id .. "_in", 20, false), one("gs_" .. id .. "_loop", 30, 0) } end
	for _, id in ipairs({ "breath", "crouch" }) do t[id] = { one("gs_" .. id .. "_in", 20, false), one("gs_" .. id .. "_loop", 30, 0), one("gs_" .. id .. "_out", 24, false) } end
	t.think, t.look, t.sit = { one("gs_think_in", 20, false), one("gs_think_loop", 40, 39) }, { one("gs_look", 40, 39) }, { one("gs_sit", 40, 0) }
	for id, parts in pairs(t) do t[id] = id ~= lack and { parts = parts, blend_in = 8, blend_out = 16 } or nil end
	return t
end

-- server: his place among n players on the server ; client: his own PC, or a friend's
local function world(server, o)
	local c = {} for k, v in pairs(cv) do c[k] = v end
	c.kh2sora_feature_gestures = o.off and 0 or 1
	local W = X.new({ server = server, cv = c, dt = X.f32(1 / 66), root = o.root, gen = { ["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fixture.ptya, motion = fixture.motion }, ["kh2sora/gen/gestures.lua"] = o.gen } })
	if not server and not o.root then
		W.cmds, W.lines = {}, {}
		W.env.concommand = { Add = function(n, f) W.cmds[n] = f end }
		W.K.OwnLine = function(t) W.lines[#W.lines + 1] = t end
		W.env.include("kh2sora/cl_gesture.lua")
	end
	return W
end
local function pc(o) -- one player's PC: his world, his menu, his sender
	local W = world(false, o)
	return { W = W, p = W:player({ pos = { 0, 0, 0 } }), m = CMenu.new(), S = PH.new(), n = 0 }
end
local function button(A, ev) -- a press as cl_cmenu.lua hands it on
	local st = { form = 0, drive_on = true, drive_rows = {}, gest_rows = A.W.K.GestureRows(true) }
	local a = In.route(A.m, st, ev).action
	if a and a.kind == "gesture" and A.W.K.GestureChoose(a.gesture, "pad") then CMenu.picked(A.m) end
	return a
end
local function choose(A, id) -- the way a player goes there: Left, down to its group, in, down to it
	local LIST = Gesture.LIST[Gesture.number(id)]
	if not A.m.second then button(A, { left = true }) end check.eq(A.m.second, true)
	A.m.cur = 3 button(A, { confirm = true }) check.eq(A.m.page, "gestures")
	local rows = A.W.K.GestureRows()
	local function to(list, want) for i, r in ipairs(list) do if r.id == want then while A.m.sub ~= i do button(A, { down = true }) end return r end end error("no row " .. want) end
	local g = to(rows, LIST.group) button(A, { confirm = true })
	to(g.rows, id) button(A, { confirm = true }) check.eq(A.m.page, "top")
end
local function command(A) A.n = A.n + 1 local v, ph = PH.send(A.S, A.W.K.TakeGesture(), A.n, false) return v ~= 0 and PH.impulse(v, ph) or 0 end
local function run(H, As, n, c)
	for _ = 1, n do
		for i, A in ipairs(As) do
			local imp, k = command(A), c and c[i] or {}
			A.W:cmd(A.p, { imp = imp, fwd = k.fwd, keys = k.keys }) A.W:tick()
			H.W:cmd(H.ps[i], { imp = imp, fwd = k.fwd, keys = k.keys })
		end
		H.W:tick()
	end
end
local function game(n, o)
	local H, As = { W = world(true, o), ps = {} }, {}
	for i = 1, n do H.ps[i] = H.W:player({ pos = { 0, 0, 0 } }) As[i] = pc(o) end
	for i = 2, n do H.ps[i].pos = X.V(i * 200, 0, 0) As[i].p.pos = X.V(i * 200, 0, 0) end
	run(H, As, 10)
	return H, As
end

check.run("each of the twelve, chosen in the menu: his PC and the server play the same frame, a friend's PC draws it", function()
	for _, r in ipairs(Gesture.LIST) do
		local H, As = game(1, { gen = gen() })
		choose(As[1], r.id) run(H, As, 30)
		check.eq(As[1].W.K.GestureOf(As[1].p), r.id) check.eq(H.W.K.GestureOf(H.ps[1]), r.id)
		check.eq(As[1].p:GetModeGFR(), H.ps[1]:GetModeGFR(), r.id)
		local F = pc({ gen = gen() }) F.W:restore(F.p, H.W:save(H.ps[1]))
		local seq, base = F.W.K.GesturePick(F.W.K.GestureAnim(F.p), F.p:GetModeGFR())
		check.eq(base:match("^gs_(%a+)"), r.id) check.eq(seq ~= nil, true) check.eq(As[1].W.K.GestureLast(), r.id)
	end
end)

check.run("1, 4 and 8 players choose at once, each another one; the same row again is the end, a step too; the others go on", function()
	local ids = { "sit", "crouch", "look", "arms", "cheer", "think", "breath", "sit" }
	for _, n in ipairs({ 1, 4, 8 }) do
		local H, As = game(n, { gen = gen() })
		for i, A in ipairs(As) do choose(A, ids[i]) end
		run(H, As, 40)
		for i = 1, n do check.eq(H.W.K.GestureOf(H.ps[i]), ids[i], n .. " " .. i) end
		As[1].m.cur = 3 button(As[1], { confirm = true }) check.eq(As[1].W.K.GestureRows()[1].id, "sit", "the last one on top") button(As[1], { confirm = true })
		run(H, As, 4, { nil, nil, { fwd = 10000 } })
		check.eq(H.W.K.GestureOf(H.ps[1]), nil) check.eq(As[1].W.K.GestureOf(As[1].p), nil)
		if n > 1 then check.eq(H.W.K.GestureOf(H.ps[2]), "crouch") check.eq(H.W.K.GestureOf(H.ps[3]), nil) check.eq(H.W.K.GestureOf(H.ps[4]), "arms") end
		for i = 1, n do check.eq(As[i].p:GetModeGFR(), H.ps[i]:GetModeGFR()) check.eq(As[i].p.pos.x, H.ps[i].pos.x) end
	end
end)

check.run("every word the rules say no with has its own line in the menu", function()
	local Menu, src = require("kh2sora.core.gesturemenu"), io.open("addon/kh2sora/lua/kh2sora/core/gesture.lua"):read("*a")
	local n = 0
	for w in ('"off" "sora" "nobuild" "dead" ' .. src:match("local NOT = {(.-)}")):gmatch('"(%a+)"') do n = n + 1 check.eq(Menu.WHY[w] ~= nil, true, w) end
	check.eq(n, 18)
end)

check.run("a build without gen/gestures.lua, or without one of them: no row, nothing starts, no error, a word for the player", function()
	local H, As = game(1, {}) local A = As[1]
	check.eq(#A.W.K.GestureRows(true), 0) check.eq(button(A, { left = true }), nil) check.eq(button(A, { key_gest = true }).why, "nobuild") check.eq(A.m.page, "top")
	A.W.cmds.kh2sora_gesture(nil, nil, { "wave" }) check.eq(A.W.lines[1], require("kh2sora.core.gesturemenu").WHY.nobuild)
	run(H, As, 10) check.eq(H.W.K.GestureOf(H.ps[1]), nil)
	H, As = game(1, { gen = gen("sit") }) A = As[1]
	for _, g in ipairs(A.W.K.GestureRows(true)) do for _, r in ipairs(g.rows) do check.eq(r.id ~= "sit", true) end end
	choose(A, "wave") run(H, As, 4) check.eq(H.W.K.GestureOf(H.ps[1]), "wave")
end)

check.run("chosen while he runs: grey, a line says why, nothing is sent or kept; standing he does it", function()
	local H, As = game(1, { gen = gen() }) local A = As[1]
	run(H, As, 30, { { fwd = 10000 } })
	check.eq(A.W.K.GestureRows(true)[1].rows[1].state, 5) check.eq(A.W.K.GestureChoose("wave", "pad"), false)
	check.eq(A.W.lines[1], require("kh2sora.core.gesturemenu").WHY.move) check.eq(A.W.K.GestureLast(), nil)
	run(H, As, 60) check.eq(H.W.K.GestureOf(H.ps[1]), nil)
	check.eq(A.W.K.GestureChoose("wave", "pad"), true) run(H, As, 4) check.eq(H.W.K.GestureOf(H.ps[1]), "wave") check.eq(#A.W.lines, 1)
end)

check.run("the host has it off: Left does nothing, the commands start nothing", function()
	local H, As = game(1, { gen = gen(), off = true }) local A = As[1]
	check.eq(A.W.K.GestureRows(true), nil) check.eq(button(A, { left = true }), nil) check.eq(A.m.page, "top")
	A.W.cmds.kh2sora_gesture(nil, nil, { "wave" }) A.W.K.GestureAsk("wave") run(H, As, 10)
	check.eq(H.W.K.GestureOf(H.ps[1]), nil) check.eq(A.W.K.GestureOf(A.p), nil)
end)

-- a long run with everything pressed, spells and items too, as text: every networked bit and the place in every tick
local function trace(server, o)
	local W = world(server, o)
	W.cv.kh2sora_feature_magic, W.cv.kh2sora_feature_items = 1, 1
	local p, S, out, r = W:player({ pos = { 0, 0, 0 } }), PH.new(), {}, 7
	W:npc({ pos = { 80, 0, 0 } })
	for t = 1, 1500 do
		r = (r * 1103515245 + 12345) % 2147483648
		local d = math.floor(r / 65536) % 40
		local v, ph = PH.send(S, d == 1 and 241 or d == 2 and 231 or 0, t, false)
		local c = { fwd = t % 90 < 40 and 10000 or 0, side = t % 130 < 30 and 10000 or 0, yaw = t % 360, imp = v ~= 0 and PH.impulse(v, ph) or 0,
			keys = d == 3 and X.IN.JUMP or d == 4 and X.IN.ATTACK or d == 5 and X.IN.SPEED or d == 6 and X.IN.USE or 0 }
		W:cmd(p, c) W:tick() out[#out + 1] = W:state(p)
	end
	return table.concat(out, "\n")
end
check.run("nobody asks, no table, or the switch off: bit for bit the same, on both sides", function()
	for _, server in ipairs({ true, false }) do
		local a = trace(server, { off = true })
		check.eq(a == trace(server, { gen = gen() }), true, "on, with a build") check.eq(a == trace(server, {}), true, "on, without") check.eq(a == trace(server, { off = true, gen = gen() }), true, "off, with a build")
		check.eq(#a > 1e5, true)
	end
end)

