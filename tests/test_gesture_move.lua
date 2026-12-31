-- The gestures through the real Move hook (tests/lib/move_world.lua), server and client: the press in the command, all that ends one or forbids it, 1, 4 and 8 players, 100 ms of delay,
-- a late joiner, a build without them. Rules: tests/test_gesture.lua ; drawn: tests/test_gesture_anim.lua
local check = require("lib.check")
local X = require("lib.move_world")
local PH = require("kh2sora.core.presshold")
local Gesture = require("kh2sora.core.gesture")
local Pack = require("kh2sora.core.loco_pack")
local fixture = require("fixtures.combat_ref")
local IN, V = X.IN, X.V
local cv = {}
for l in io.lines("addon/kh2sora/lua/autorun/kh2sora_init.lua") do local n, d = l:match('CreateConVar%("([%w_]+)", "([^"]*)"') if n then cv[n] = tonumber(d) or d end end
check.eq(cv.kh2sora_feature_gestures, 1, "the host's switch, on")
local function new(server, o)
	o = o or {}
	local c = {} for k, v in pairs(cv) do c[k] = v end
	c.kh2sora_feature_gestures = o.off and 0 or 1
	for k, v in pairs(o.cv or {}) do c[k] = v end
	local gen = { ["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fixture.ptya, motion = fixture.motion } }
	if not o.nobuild then gen["kh2sora/gen/gestures.lua"] = require("lib.gesture_fix").gen() end
	local W = X.new({ server = server, cv = c, dt = X.f32(1 / 66), gen = gen })
	W.boxes = o.boxes or {}
	local ps = {}
	for i = 1, o.n or 1 do ps[i] = W:player({ pos = { (i - 1) * 100, 0, 0 } }) end
	return W, ps[1], ps
end
-- one player's own sender, as cl_input.lua has it
local function sender() return { h = PH.new(), n = 0 } end
local function imp(S, want) S.n = S.n + 1 local v, ph = PH.send(S.h, want or 0, S.n, false) return v ~= 0 and PH.impulse(v, ph) or 0 end
local function run(W, p, n, c, S, want) S = S or p.S or sender() p.S = S for i = 1, n do local k = { imp = imp(S, i == 1 and want or 0) } for a, b in pairs(c or {}) do k[a] = b end W:cmd(p, k) W:tick() end end
local function press(id) return Gesture.press(Gesture.number(id) or id) end
local function start(W, p, id) run(W, p, 10) run(W, p, 4, nil, nil, press(id)) check.eq(W.K.GestureOf(p), id) end
local function mode(p) return Pack.mode_name(p:GetMode()) end
local FWD = { fwd = 10000 }

check.run("a press starts it on both sides, his Keyblade is away, he stays on his spot; again: it is over; a crouch gets up first", function()
	for _, server in ipairs({ true, false }) do
		local W, p = new(server)
		check.eq(W.K.WeaponKind(p) ~= nil, true) check.eq(W.K.GestureOf(p), nil)
		start(W, p, "sit") check.eq(W.K.WeaponKind(p), nil)
		local x = p.pos.x run(W, p, 400) check.eq(W.K.GestureOf(p), "sit") check.eq(p.pos.x, x) check.eq(p.pos.z, 0) check.eq(mode(p), "idle")
		run(W, p, 4, nil, nil, press("stop")) check.eq(W.K.GestureOf(p), nil) check.eq(W.K.WeaponKind(p) ~= nil, true) check.eq(p:GetKS_atk(), 0)
		start(W, p, "crouch") run(W, p, 60) run(W, p, 4, nil, nil, press("stop")) check.eq(select(2, W.K.GestureOf(p)), true, "he gets up") run(W, p, 40) check.eq(W.K.GestureOf(p), nil)
		start(W, p, "wave") run(W, p, 80) check.eq(W.K.GestureOf(p), nil, "a short one ends by itself")
	end
end)

check.run("moving, jump, attack, Guard end it and happen at once ; the host's switch too (roll, magic, items: test_gesture.lua)", function()
	for _, c in ipairs({ { FWD, "run" }, { { keys = IN.JUMP }, "jump" }, { { keys = IN.ATTACK }, "attack" }, { { keys = IN.SPEED }, "guard" } }) do
		for _, server in ipairs({ true, false }) do
			local W, p = new(server) start(W, p, "sit") run(W, p, 30) run(W, p, 4, c[1])
			check.eq(W.K.GestureOf(p), nil, c[2]) check.eq(mode(p), c[2])
		end
	end
	local W, p = new(true) start(W, p, "sit") p.S = nil W.cv.kh2sora_feature_gestures = 0 run(W, p, 4) check.eq(W.K.GestureOf(p), nil, "the host switched it off")
end)

check.run("another weapon in his hand: put away meanwhile, its attack ends the gesture", function()
	local W, p = new(true, { cv = { kh2sora_feature_weapons = 1 } })
	p.weapon = W:weapon("weapon_pistol", "pistol")
	check.eq(W.K.WeaponKind(p), "gun") start(W, p, "sit") check.eq(W.K.WeaponKind(p), nil)
	run(W, p, 1, { keys = IN.ATTACK }) run(W, p, 3) check.eq(W.K.GestureOf(p), nil) check.eq(W.K.WeaponKind(p), "gun")
end)

check.run("a melee weapon in his hand (kh2sora_feature_weapons 1): the attack that ends the gesture is KH2's combo, as with the Keyblade, never the weapon's own", function()
	for _, server in ipairs({ true, false }) do
		local W, p = new(server, { cv = { kh2sora_feature_weapons = 1 } }) W.globals.kh2sora_combat_data = true
		p.weapon = W:weapon("weapon_crowbar", "melee") check.eq(W.K.WeaponKind(p), "melee") start(W, p, "sit")
		check.eq(W.K.WeaponKind(p), nil, "empty hands") check.eq(W.K.MeleeCombo(p), true)
		run(W, p, 1, { keys = IN.ATTACK }) check.eq(bit.band(W.lastKeys, IN.ATTACK), 0, "no plain attack") check.eq(bit.band(W.lastKeys, IN.BULLRUSH) ~= 0, true)
		run(W, p, 3) check.eq(W.K.GestureOf(p), nil) check.eq(mode(p), "attack")
	end
	local W, p = new(true, { cv = { kh2sora_feature_weapons = 1 } }) p.weapon = W:weapon("weapon_pistol", "pistol") start(W, p, "sit") check.eq(W.K.MeleeCombo(p), false, "a gun: as before")
end)

check.run("the server says when its build lacks them, a client hears it", function()
	local W = new(true, { nobuild = true }) check.eq(W.globals.kh2sora_gest_nobuild, true) W = new(true) check.eq(W.globals.kh2sora_gest_nobuild ~= true, true)
	local C = new(false) check.eq(C.K.GestureHostLacks(), false) C.globals.kh2sora_gest_nobuild = true check.eq(C.K.GestureHostLacks(), true)
end)

local WORD = { down = "dead", town = "busy" } -- (beaten by a boss, a town door's fade: words of others)
local BANS = {
	duel = function(W, p) W.K.DuelOpp = function(q) return q == p and p or nil end end, fight = function(W, p) W.K.InBossFight = function(q) return q == p end end,
	hit = function(W, p) p.nw2.kh2sora_gest_hit = W.time end, seat = function(_, p) p.vehicle = true end, water = function(_, p) p.water = 2 end, fly = function(_, p) p.movetype = 8 end,
	dead = function(_, p) p.alive = false end, held = function(_, p) p.nw2.kh2sora_cap = 3 p.held = true end, form = function(_, p) p:SetKS_form(1) end,
	down = function(W, p) W.K.DownT0 = function(q) return q == p and W.time or 0 end end, town = function(W, p) W.K.TownPassing = function(q) return q == p end end, ladder = function(_, p) p.movetype = 9 end,
}
check.run("a rule that comes true in the middle ends it; with it he cannot start; the menu's question gives the same word", function()
	for why, f in pairs(BANS) do
		for _, server in ipairs({ true, false }) do
			local W, p = new(server) start(W, p, "sit") f(W, p) run(W, p, 4) check.eq(W.K.GestureOf(p), nil, why)
			W, p = new(server) run(W, p, 10) f(W, p) run(W, p, 1)
			local ok, w = Gesture.can(W.K.GestureState(p)) check.eq(ok, false, why)
			if why == "fly" or why == "ladder" then check.eq(w == "fly" or w == "ladder", true, w) else check.eq(w, WORD[why] or why) end
			run(W, p, 14, nil, nil, press("wave")) check.eq(W.K.GestureOf(p), nil, why .. ": no start")
		end
	end
	local W, p = new(true) check.eq(Gesture.can(W.K.GestureState(p)), false, "no state yet") run(W, p, 10) check.eq(Gesture.can(W.K.GestureState(p)), true)
	run(W, p, 12, { keys = IN.JUMP }) check.eq(select(2, Gesture.can(W.K.GestureState(p))), "air") run(W, p, 90) check.eq(Gesture.can(W.K.GestureState(p)), true)
	p:SetKS_form(1) check.eq(select(2, Gesture.can(W.K.GestureState(p))), "form") p:SetKS_form(0)
	p.ground = { valid = true, kh2sora_towntram = true } check.eq(select(2, Gesture.can(W.K.GestureState(p))), "tram")
	W, p = new(true, { off = true }) run(W, p, 10) check.eq(select(2, Gesture.can(W.K.GestureState(p))), "off") run(W, p, 14, nil, nil, press("wave")) check.eq(W.K.GestureOf(p), nil)
	W, p = new(true, { nobuild = true }) run(W, p, 10) check.eq(select(2, Gesture.can(W.K.GestureState(p))), "nobuild") run(W, p, 14, nil, nil, press("wave")) check.eq(W.K.GestureOf(p), nil)
	local n = 0 for _, l in ipairs(W.logs) do if l:find("GESTURES not in this build", 1, true) then n = n + 1 end end check.eq(n, 1)
end)

check.run("he walks, runs or lands: the menu says so at once, as the step would refuse it", function()
	for _, server in ipairs({ true, false }) do
		local W, p = new(server) run(W, p, 10)
		for i = 1, 30 do run(W, p, 1, FWD) local ok, w = Gesture.can(W.K.GestureState(p)) check.eq(ok, false, "tick " .. i) check.eq(w, "move") end
		run(W, p, 4, FWD, nil, press("wave")) check.eq(W.K.GestureOf(p), nil)
		run(W, p, 40) check.eq(Gesture.can(W.K.GestureState(p)), true, "he stands")
		run(W, p, 2, { keys = IN.JUMP })
		local land = 0
		for _ = 1, 120 do run(W, p, 1) local ok, w = Gesture.can(W.K.GestureState(p)) check.eq(ok, mode(p) == "idle", mode(p)) if mode(p) == "land" then land = land + 1 check.eq(w, "busy") end end
		check.eq(land > 0, true, "he landed")
	end
end)

check.run("the seconds after a hit are over by themselves", function()
	local W, p = new(true) run(W, p, 10) p.nw2.kh2sora_gest_hit = W.time run(W, p, 60) check.eq(select(2, Gesture.can(W.K.GestureState(p))), "hit") run(W, p, 10) check.eq(Gesture.can(W.K.GestureState(p)), true)
end)

check.run("1, 4 and 8 players, each his own: a hit in the middle, one who leaves, one who runs, one who dies; nobody else notices", function()
	local ids = { "sit", "cheer", "look", "crouch", "sit", "look", "cheer", "sit" }
	for _, n in ipairs({ 1, 4, 8 }) do
		local W, _, ps = new(true, { n = n })
		local function all(k, f) for i = 1, k do for j, p in ipairs(ps) do if p.valid then p.S = p.S or sender() local c = f and f(j, i) or {} c.imp = imp(p.S, c.want) W:cmd(p, c) end end W:tick() end end
		all(10) all(6, function(j, i) return { want = i == j % 3 + 1 and press(ids[j]) or nil } end)
		for j, p in ipairs(ps) do check.eq(W.K.GestureOf(p), ids[j], n .. " " .. j) end
		local before = {} for j, p in ipairs(ps) do before[j] = p.pos.x end
		local p = ps[1] p:SetHitReact(3) p:SetHitKs1(50) p:SetHitDir(V(0, 1, 0)) p:SetHitSeq(p:GetHitSeq() + 1)
		if ps[2] then ps[2].valid = false ps[3].alive = false end
		all(4, function(j) return j == 4 and { fwd = 10000 } or {} end)
		check.eq(W.K.GestureOf(ps[1]), nil) check.eq(mode(ps[1]), "flinch")
		if ps[3] then check.eq(W.K.GestureOf(ps[3]), nil) check.eq(W.K.GestureOf(ps[4]), nil) check.eq(mode(ps[4]), "run") end
		all(60)
		for j = 5, n do check.eq(W.K.GestureOf(ps[j]), ids[j]) check.eq(ps[j].pos.x, before[j]) check.eq(ps[j]:GetModeGFR() > 50, true) end -- (66 ticks a second, 60 GFR)
	end
end)

-- his commands reach the server LATE ticks later, the server's answer him as late; he foresees meanwhile and runs again what is not answered yet, as the engine does
local function online(late, script, lose)
	local A, a = new(true) local B, b = new(false)
	local S, cmds, answers, wrong, seen = sender(), {}, {}, 0, {}
	for t = 1, 420 do
		local want, c = script(t)
		c = c or {} c.imp = imp(S, want)
		cmds[t] = c
		B.first = true B:cmd(b, { keys = c.keys, fwd = c.fwd, side = c.side, imp = c.imp })
		local mine = B:state(b)
		seen[t] = { id = B.K.GestureOf(b), g = b:GetModeGFR(), seq = b:GetKS_mseq(), x = b.pos.x }
		local k = t - late
		if k >= 1 then
			local d = cmds[k]
			A:cmd(a, { keys = d.keys, fwd = d.fwd, side = d.side, imp = lose and lose(k) and 0 or d.imp })
			A:tick()
			answers[t + late] = { A:save(a), k }
		end
		local r = answers[t]
		if r then
			B:restore(b, r[1]) B.first = false
			for i = r[2] + 1, t do local d = cmds[i] B:cmd(b, { keys = d.keys, fwd = d.fwd, side = d.side, imp = d.imp }) end
			if B:state(b) ~= mine then wrong = wrong + 1 end
		end
		B:tick()
	end
	return wrong, seen, A, a
end
check.run("100 ms of delay: start, another one, the end by the button, by running, by itself: his own screen is right from the first frame, nothing is ever put right", function()
	local function script(t)
		if t == 20 then return press("sit") elseif t == 80 then return press("crouch") elseif t == 140 then return press("stop") elseif t == 200 then return press("cheer") elseif t == 300 then return press("wave") end
		if t >= 250 and t < 270 then return nil, { fwd = 10000 } end
	end
	for _, late in ipairs({ 1, 3, 4, 7 }) do -- (4 ticks there and 4 back: 120 ms)
		local wrong, seen = online(late, script)
		check.eq(wrong, 0, "corrections at " .. late)
		check.eq(seen[23].id, "sit", "no waiting for the server") check.eq(seen[83].id, "crouch") check.eq(seen[143].id, "crouch") check.eq(seen[190].id, nil) check.eq(seen[203].id, "cheer") check.eq(seen[253].id, nil)
		check.eq(seen[262].x > seen[252].x, true) check.eq(seen[303].id, "wave") check.eq(seen[400].id, nil)
		for t = 21, 249 do check.eq(seen[t].x, seen[20].x, "on his spot") if seen[t].seq == seen[t - 1].seq then check.eq(seen[t].g - seen[t - 1].g >= 0 and seen[t].g - seen[t - 1].g <= 3, true, "the clock never jumps") end end
	end
end)
check.run("lost commands: he starts it all the same, and once", function()
	for from = 20, 28 do
		local _, seen, A, a = online(4, function(t) if t == 20 then return press("sit") end end, function(k) return k >= 20 and k <= from end)
		check.eq(A.K.GestureOf(a), "sit") check.eq(seen[420].id, "sit") check.eq(a:GetModeGFR() > 330, true, "never begun again")
	end
end)

check.run("a late joiner has it from the networked state alone, with its frame", function()
	local W, p = new(true) start(W, p, "crouch") run(W, p, 300)
	local C, q = new(false) C:restore(q, W:save(p))
	check.eq(C.K.GestureOf(q), "crouch")
	local s, _, _, f = C.K.GesturePick(C.K.GestureAnim(q), q:GetModeGFR()) local s2, _, _, f2 = W.K.GesturePick(W.K.GestureAnim(p), p:GetModeGFR())
	check.eq(s, "gs_crouch_loop") check.eq(s, s2) check.eq(f, f2)
	local O, o = new(false, { nobuild = true }) O:restore(o, W:save(p)) check.eq(O.K.GesturePick(O.K.GestureAnim(o), 100), nil, "his build has it not")
	run(O, o, 30) check.eq(O.K.GestureOf(o), "crouch", "his own PC without them does not end it: the server does")
end)

check.run("the switch off or nobody asks: nothing of it moves", function()
	local A, a = new(true) local B, b = new(true, { off = true })
	for t = 1, 300 do local c = { fwd = t % 60 < 30 and 10000 or 0, keys = t % 70 == 0 and IN.JUMP or t % 45 == 0 and IN.ATTACK or 0 } A:cmd(a, { fwd = c.fwd, keys = c.keys }) A:tick() B:cmd(b, { fwd = c.fwd, keys = c.keys }) B:tick() check.eq(A:state(a), B:state(b)) end
end)

check.run("the client's button: asked once, the same again is the end; off: nothing goes out", function()
	local W, p = new(false)
	run(W, p, 10) W.K.GestureAsk("sit") local v = W.K.TakeGesture() check.eq(v, press("sit")) check.eq(W.K.TakeGesture(), 0)
	run(W, p, 4, nil, nil, v) W.K.GestureAsk("sit") check.eq(W.K.TakeGesture(), press("stop")) W.K.GestureAsk("wave") check.eq(W.K.TakeGesture(), press("wave")) W.K.GestureAsk("dance") check.eq(W.K.TakeGesture(), 0)
	W.cv.kh2sora_feature_gestures = 0 W.K.GestureAsk("wave") check.eq(W.K.TakeGesture(), 0)
end)

check.run("sv_gesture.lua: a blow that took something is remembered, others and other people's not", function()
	local W, p, ps = new(true, { n = 2 }) W.env.include("kh2sora/sv_gesture.lua") W.time = 50
	local function hurt(e, d, took) W:run("PostEntityTakeDamage", e, { GetDamage = function() return d end }, took) end
	hurt(p, 5, false) hurt(p, 0, true) check.eq(p.nw2.kh2sora_gest_hit, nil) hurt(p, 5, true) check.eq(p.nw2.kh2sora_gest_hit, 50) check.eq(ps[2].nw2.kh2sora_gest_hit, nil)
	W.cv.kh2sora_feature_gestures = 0 W.time = 60 hurt(p, 5, true) check.eq(p.nw2.kh2sora_gest_hit, 50)
end)
