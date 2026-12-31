-- sv_boss.lua under the stubs of tests/lib/svboss_stub.lua: Data Xigbar behind his own switch, the smaller ring on a map without the room for KH2's, whose view hides him, and a shot of his that
-- comes back to him is the hit of who sent it (four members plan, G1). Made-up script and numbers, no KH2 data.
setfenv(1, require("lib.svboss_stub"))
local A = require("lib.bdxasm")
local U = require("kh2sora.core.units").khcm_to_u
local BdxVM = require("kh2sora.core.bdxvm")
-- each frame: W8 = obj_is_culling(him)
local bytes = A.asm({ "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" },
	"main", { "push.d.wp", 4 }, { "syscall", 1, 56 }, { "pop.wp", 8 }, { "halt" }, { "b", "main" } }, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
local hp, lv = {}, {}
for i = 1, 32 do hp[i] = 1000 end
for l = 1, 99 do lv[l] = { 100, 30, 10, 0, 0, 0 } end
local run, reg, asked, room, HELD
local function rings(big) -- what the server asks of its map: a ring over `big` cm finds no room
	local find = KH2Sora.RingFind
	KH2Sora.RingFind = function(at, ply, r, quiet)
		asked[#asked + 1] = { r, quiet and true or false }
		if r and r > U(big or 1e6) then return nil, "small" end
		return find(at, ply, r, quiet)
	end
	KH2Sora.RingRoom = function() room = room + 1 end
end
local function server(on, big)
	_G.file = { Exists = function(rel) return rel == "kh2sora/gen/boss_xigbar.lua" or rel == "kh2sora/gen/boss_roxas.lua" end }
	_G.include = function(p)
		if p:find("gen/boss_", 1, true) then
			local sheet = { id = 1, level = 99, hp = hp, w44 = 0, w46 = 0, elem = { 100, 100, 100, 100, 100, 100, 100 } }
			return { v = 1, name = p:match("boss_(%w+)"), ai = bytes, motions = { [0] = { len = 200, loop_top = 0 } }, lv = lv, fx = { el = {} }, sheets = { data = sheet, story = sheet },
				captures = HELD, atkp = { [1319] = { power = 100, react = 3, refself = 0 } } }
		end
		local m = assert(loadfile("addon/kh2sora/lua/" .. p))()
		if p == "kh2sora/core/bossrun.lua" then local new = m.new; m.new = function(o) reg = o.registry; run = new(o); return run end end
		if p == "kh2sora/sv_ring.lua" then rings(big) end
		return m
	end
	cv.kh2sora_feature_bosses, cv.kh2sora_feature_xigbar, cv.kh2sora_debug_tools = "1", on, "0"
	logs, chat, players, asked, room = {}, {}, { p1 }, {}, 0
	p1.alive, p1.pos, p1.nw2, p1.eye = true, Vector(100, 0, 0), {}, nil
	assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))()
	return g2.kh2sora_boss_list
end
local function call(mode) now = now + 2; local n = #made; cmds.kh2sora_boss_spawn(p1, nil, { "xigbar", mode or "data" }); return #made > n and made[#made] or nil end
local function no_error() check.eq(count("ERROR"), 0, has("ERROR") or table.concat(logs, " | ")) end

check.run("his button only with his own switch, which is on as the addon comes; off: he cannot be called", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local s = f:read("*a"); f:close()
	check.eq(s:find('CreateConVar("kh2sora_feature_xigbar", "1"', 1, true) ~= nil, true)
	check.eq(server("0"):find("xigbar"), nil); check.eq(count("xigbar"), 0, "not a word of him"); check.eq(call(), nil); check.eq(chat[1], "1: This boss is switched off on this server.")
	check.eq(server("1"):find("xigbar=Xigbar") ~= nil, true, g2.kh2sora_boss_list)
	check.eq(call() ~= nil, true, table.concat(chat)); no_error()
end)

check.run("the whole room where the map has the ground for it; else the smaller ring, asked for first without a word, and without the room's walls", function()
	server("1"); local e = call()
	check.near(e.nw.RingR, U(1800), 1e-3); check.eq(#asked, 1); check.eq(asked[1][2], true); check.eq(room, 1); no_error()
	server("1", 900); e = call()
	check.near(e.nw.RingR, U(780), 1e-3); check.eq(#asked, 2); check.eq(asked[2][2], false, "if that is too much too, the player is told"); check.eq(room, 0); no_error()
	server("1", 500); check.eq(call(), nil); no_error()
end)

check.run("out of the picture: of the fighter he aims at, wherever the others look (1, 4, 8 fighters)", function()
	local extra = {}
	for _, n in ipairs({ 1, 4, 8 }) do
		server("1")
		p1.pos, p2.pos, p1.alive, p2.alive, p2.nw2 = Vector(100, 0, 0), Vector(-100, 0, 0), true, true, {}
		if n > 1 then players[2] = p2 end
		for i = 3, n do extra[i] = extra[i] or mkply(80 + i, 0, 0); players[i] = extra[i]; extra[i].pos, extra[i].nw2 = Vector(150 * math.cos(i), 150 * math.sin(i), 0), {} end
		local e = call()
		for i, p in ipairs(players) do p.pos = Vector(300 * math.cos(i), 300 * math.sin(i), 0) end -- (not so near that he stands between a player and the camera)
		local function culled(away) -- away: who looks away: "him" = the one he aims at | "others"
			for _ = 1, 6 do
				local who = Player(require("kh2sora.core.bossfight").pick_target(run.fight, run.fight.now))
				for _, p in ipairs(players) do
					local d = e:GetPos() - p.pos
					local a = math.deg(math.atan2(d.y, d.x))
					p:SetEyeAngles(Angle(0, (p == who) == (away == "him") and a + 180 or a, 0))
				end
				now = now + 1 / 60; e:Think()
			end
			return BdxVM.peek(run.vm, require("lib.seph_fix").W + 8)
		end
		check.eq(#run.fight.ids, n); check.eq(culled("others"), 0, n .. ": he sees him"); check.eq(culled("him"), 1, n .. ": he does not"); no_error()
	end
end)

check.run("the scope's state goes to his target's client alone, through the whole server; the fight's end takes it back", function()
	local Link, X = require("kh2sora.core.xigbar_link"), require("lib.xigbar_fix")
	server("1"); players[2] = p2; p2.pos, p2.alive, p2.nw2 = Vector(-100, 0, 0), true, {}
	local e = call()
	now = now + 1 / 60; e:Think()
	local st = Link.state(run.fight)
	run.boss.act = "scope_start"; X.scope(st, p2.id, 0); now = now + 1 / 60; e:Think()
	local v = Link.read(p2.nw2.kh2sora_xigview)
	check.eq(v ~= nil and v.scope, true); check.near(v.t0, now, 0.1); check.eq(Link.read(p1.nw2.kh2sora_xigview), nil)
	check.eq(p2.nw2.kh2sora_xigaim ~= nil, true); no_error()
	for _, p in ipairs({ p1, p2 }) do p.alive = false; hooks["PlayerDeath/kh2sora_boss"](p) end
	for _ = 1, 900 do if count("^BOSS lost$") > 0 then break end now = now + 1 / 60; e:Think() end
	check.eq(count("^BOSS lost$"), 1); check.eq(Link.read(p2.nw2.kh2sora_xigview), nil); no_error()
end)

check.run("every client is sent him wherever he is, inside a wall or outside the map too (his far ledge), from the fight's first moment on; a boss of another name as ever", function()
	server("1"); local e = call()
	check.eq(e.transmit, TRANSMIT_ALWAYS); no_error()
	check.eq(ENTS.kh2sora_boss.UpdateTransmitState, nil, "the others' class is as it was")
end)

check.run("the controls: his scope's cut takes them from his target alone, a change of the room from everybody; nobody's when that target is out", function()
	server("1"); players[2] = p2; p2.pos, p2.alive, p2.nw2 = Vector(-100, 0, 0), true, {}; p1.nw2 = {}
	local e = call()
	now = now + 1 / 60; e:Think()
	local BF, BO = require("kh2sora.core.bossfight"), require("kh2sora.core.bossobj")
	local function off(p) return p.nw2.kh2sora_nocontrol == true end
	local function go(act, on) run.boss.act = act; if on ~= nil then BO.event(run.boss, { "obj_control", 0, on }) end; now = now + 1 / 60; e:Think() end
	local id = BF.pick_target(run.fight); local a, b = p1, p2; if id == p2.id then a, b = p2, p1 end
	go("scope_start", false); check.eq(off(a), true); check.eq(off(b), false)
	go("change_space"); check.eq(off(a) and off(b), true)
	go("scope_start", true); check.eq(off(a) or off(b), false); no_error()
end)

check.run("a shot that comes back is the hit of who sent it: his own numbers, once", function()
	server("1"); players[2] = p2; p2.pos, p2.alive, p2.nw2 = Vector(-100, 0, 0), true, {}
	local e = call()
	for _ = 1, 5 do now = now + 1 / 60; e:Think() end
	local F = require("lib.seph_fix")
	local t = { vm = run.vm, run = run }
	local h = require("kh2sora.core.bossfight").handle(run.fight, p2.id)
	local W = F.W
	F.rec(t, W + 40, h)
	local function on(a, b, args) return (reg.get(a, b).fn(run.vm, args, run.ctx, {}) or {})[1] end
	local a = on(2, 10, { W + 40, 1319, -1, 0 })
	on(2, 11, { a, BdxVM.f2b(60), 0 })
	local p = run.boss.pos
	on(2, 12, { a, F.vec(t, W + 32, p.x, p.y - 80, p.z) })
	local before = BdxVM.peek(run.vm, run.fight.sheet_addr)
	logs = {}
	for _ = 1, 3 do now = now + 1 / 60; e:Think() end
	check.eq(BdxVM.peek(run.vm, run.fight.sheet_addr) < before, true, table.concat(logs, " | ")); check.eq(count("^BOSS hit by=" .. p2.id .. " "), 1, table.concat(logs, " | ")); no_error()
end)

check.run("the cut at the scope's end outlasts its act: until it is over the controls are off for its player alone, or for nobody when he is out (2, 4, 8 fighters)", function()
	local BF, BO = require("kh2sora.core.bossfight"), require("kh2sora.core.bossobj")
	local extra = {}
	for _, n in ipairs({ 2, 4, 8 }) do for _, out in ipairs({ false, true }) do
		server("1"); players[2] = p2; p2.pos, p2.alive, p2.nw2 = Vector(-100, 0, 0), true, {}
		for i = 3, n do extra[i] = extra[i] or mkply(80 + i, 0, 0); players[i] = extra[i]; extra[i].pos, extra[i].nw2, extra[i].alive = Vector(150 * math.cos(i), 150 * math.sin(i), 0), {}, true end
		local e = call()
		local function tick() now = now + 1 / 60; e:Think() end
		tick()
		local st, id = require("kh2sora.core.xigbar_link").state(run.fight), BF.pick_target(run.fight)
		st.who = id
		run.boss.act = "scope_end_player"; run.fight.control_off = { [0] = true }
		BO.event(run.boss, { "obj_control", 0, false }); BO.event(run.boss, { "camera", "20" }); tick()
		local function off() local l = {}; for _, p in ipairs(players) do if p.nw2.kh2sora_nocontrol == true then l[#l + 1] = p.id end end return table.concat(l, ",") end
		check.eq(off(), tostring(id))
		if out then falls(Player(id)); tick() end
		run.boss.act = "atk_shot"
		for i = 1, 170 do tick(); check.eq(off(), out and "" or tostring(id), n .. " frame " .. i) end
		for _ = 1, 15 do tick() end
		check.eq(off(), ""); check.eq(run.fight.control_off[0], nil); no_error()
	end end
end)

-- D-BOSS-543. A held one in the air: v = where his script puts him (boss space, cm), walls = what stands in the way
local function hang(v, o)
	o = o or {}
	local slot = o.slot or 254
	HELD = { [slot] = { len = 20, loop_top = 20, name = "a", rg = { { 3, 0, -1, {} } } } }
	server("1"); local e = call(); local h = run.fight.f[p1.id] and run.fight.f[p1.id].handle or require("kh2sora.core.bossfight").FIGHTER0
	local function step(n) for _ = 1, n do now = now + 1 / 60; e:Think() end end
	step(2)
	run.world.obj(h); run.world.obj(run.boss.handle)
	local vm = run.vm
	check.eq(vm.calls[1][29](vm, { run.boss.handle, h, slot, 0 }, { fighter = p1.id })[1] ~= 0, true)
	for i = 1, 4 do BdxVM.poke(vm, BdxVM.WORK + 16 + 4 * i, BdxVM.f2b(v[i] or 1)) end
	vm.calls[1][217](vm, { h, BdxVM.WORK + 20 })
	local line, hull = util.TraceLine, util.TraceHull
	if o.line then util.TraceLine = function(t) return o.line(t) or line(t) end end
	if o.hull then util.TraceHull = function(t) return o.hull(t) or hull(t) end end
	local ok, err = pcall(function()
		step(5); if o.held then o.held(e) end
		if o.stop then o.stop(e, step) else step(30) end
	end)
	util.TraceLine, util.TraceHull = line, hull
	assert(ok, err)
	check.eq(p1.nw2.kh2sora_cap or 0, 0); no_error()
	return e
end
check.run("Warp Snipe: the real player hangs where the script puts him, every client is told that place, and he falls from there", function()
	hang({ 100, -395, -60 }, { held = function() check.near(p1.pos.z, U(395), 0.01); check.near(p1.nw2.kh2sora_capat.z, U(395), 0.01) end })
	check.near(p1.pos.z, U(395), 0.01, "let go in the air: his own fall takes him down")
end)
local function flat() return math.sqrt(p1.pos.x ^ 2 + p1.pos.y ^ 2) end
check.run("Warp Snipe outside the ring: there while he is held, inside it once he is free, however the hold ends", function()
	for _, way in ipairs({ "end", "won" }) do
		hang({ 0, -300, -2600 }, { slot = 255, held = function() check.eq(flat() > U(2500), true) end, stop = way == "won" and function(e) e:Remove() end or nil })
		check.eq(flat() <= U(1800), true, way .. " " .. flat()); check.near(p1.pos.z, U(300), 0.01)
	end
end)
check.run("D-BOSS-549: Warp Snipe on the blue bolt: inside the ring from the first moment, so that nothing moves him aside when he is let go", function()
	for _, v in ipairs({ { 0, -300, -2600 }, { 2600, -950, 100 }, { 1300, -950, 1300 } }) do
		local x, y, z
		hang(v, { held = function() x, y, z = p1.pos.x, p1.pos.y, p1.pos.z; check.eq(flat() <= U(1800), true, "held: " .. flat()); check.near(z, U(-v[2]), 0.01) end })
		check.near(p1.pos.x, x, 0.5); check.near(p1.pos.y, y, 0.5); check.near(p1.pos.z, z, 0.5)
	end
end)
check.run("Warp Snipe on a normal map: a wall of the map between him and the place keeps him on his side, at the height; something solid at the end: down onto the floor, else where it began", function()
	local X = U(400)
	local function side(t) return math.abs(t.endpos.y) > X and math.abs(t.start.y) <= X + 1e-6 end
	local function at(t) local k = (X - math.abs(t.start.y)) / (math.abs(t.endpos.y) - math.abs(t.start.y)); local s = t.endpos.y > 0 and 1 or -1
		return { Hit = true, StartSolid = false, Fraction = k, HitPos = t.start + (t.endpos - t.start) * k, HitNormal = Vector(0, -s, 0) } end
	for _, v in ipairs({ { 900, -300, 0 }, { -900, -300, 0 } }) do
		hang(v, { line = function(t) return side(t) and at(t) end, hull = function(t) return side(t) and at(t) end, held = function() check.eq(math.abs(p1.pos.y) <= X + 1e-3, true); check.near(p1.pos.z, U(300), 1) end })
		check.eq(math.abs(p1.pos.y) <= X + 1e-3, true)
	end
	hang({ 100, -300, -60 }, { hull = function(t) if t.start.z > U(200) then return { Hit = true, StartSolid = true, Fraction = 0, HitPos = t.start, HitNormal = Vector(0, 0, 1) } end end })
	check.eq(p1.pos.z < U(200), true)
end)
