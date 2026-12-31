-- Trinity Limit through the real Move hook (tests/lib/move_world.lua), server and client: the press in the command, the warp, staying at a target that walks, Break, Stop, the gap, all that cuts it,
-- 1, 4 and 8 players, delay, MP, not hurt, a build without it, the switch off. The rules alone: tests/test_trinity.lua ; the numbers of the motion here are made up (lib/trinity_fix.lua)
local check = require("lib.check")
local X = require("lib.move_world")
local PH = require("kh2sora.core.presshold")
local Pack = require("kh2sora.core.loco_pack")
local Trinity = require("kh2sora.core.trinity")
local TrinMove = require("kh2sora.core.trinmove")
local Loco = require("kh2sora.core.loco")
local Params = require("kh2sora.core.params")
local Units = require("kh2sora.core.units")
local fix = require("lib.trinity_fix")
local Friend = require("kh2sora.core.friend")
local IN, V = X.IN, X.V
local cv = {}
for l in io.lines("addon/kh2sora/lua/autorun/kh2sora_init.lua") do local n, d = l:match('CreateConVar%("([%w_]+)", "([^"]*)"') if n then cv[n] = tonumber(d) or d end end
check.eq(cv.kh2sora_feature_trinity, 1, "the host's switch, on")

local function new(server, o)
	o = o or {}
	local c = {} for k, v in pairs(cv) do c[k] = v end
	c.kh2sora_feature_trinity = o.off and 0 or 1
	for k, v in pairs(o.cv or {}) do c[k] = v end
	local W = X.new({ server = server, cv = c, dt = X.f32(1 / 66), gen = (fix.gen(o)), net = o.net })
	W.boxes = o.boxes or {}
	W.globals.kh2sora_trin_nobuild = o.nobuild and true or false
	local ps = {}
	for i = 1, o.n or 1 do ps[i] = W:player({ pos = { 0, (i - 1) * 300, 0 } }) end
	local e = o.alone or W:npc({ pos = o.at or { 300, 0, 0 }, disp = 1 })
	for i = 2, o.n or 1 do W:npc({ pos = { 300, (i - 1) * 300, 0 }, disp = 1 }) end
	for _, x in ipairs(W.ents) do if x.kind == "npc" then for i = 1, 8 do x.nw2[Friend.hkey(i)] = true end end end -- (sv_friend.lua's)
	return W, ps[1], e, ps
end
local function sender() return { h = PH.new(), n = 0 } end
local function imp(S, want) S.n = S.n + 1 local v, ph = PH.send(S.h, want or 0, S.n, false) return v ~= 0 and PH.impulse(v, ph) or 0 end
local function run(W, p, n, c, want) p.S = p.S or sender() for i = 1, n do local k = { imp = imp(p.S, i == 1 and want or 0) } for a, b in pairs(c or {}) do k[a] = b end W:cmd(p, k) W:tick() end end
local function mode(p) return Pack.mode_name(p:GetMode()) end
local ROW = PH.TRINITY
local function start(W, p) run(W, p, 100) run(W, p, 4, nil, ROW) check.eq(mode(p), "trinity") end
local function brk(W, p) run(W, p, 1, { keys = IN.GRENADE1 }) run(W, p, 3) end
local function upto(W, p, gfr) for _ = 1, 400 do if mode(p) ~= "trinity" or p:GetKS_atk() <= 0 or p:GetModeGFR() >= gfr then return end run(W, p, 1) end end
local function log(W, s) local n = 0 for _, l in ipairs(W.logs) do if l:find(s, 1, true) then n = n + 1 end end return n end
local CM = Units.khcm_to_u(1)

check.run("numbers: the step, the command's ids, the press", function()
	check.eq(Params.physStep.value, 2) check.eq(Trinity.CMD, 620) check.eq(Trinity.BREAK, 621) check.eq(Trinity.STOP, 628) check.eq(Trinity.COST, 255)
	check.eq(ROW, 312) check.eq(PH.impulse(ROW, 0), 251) check.eq((PH.from_impulse(251)), ROW) check.eq(Pack.mode_id("trinity"), 48)
end)

check.run("the row's press: in the next step he is before the target, facing it, no way between ; his own PC does it without the server", function()
	for _, server in ipairs({ true, false }) do
		local W, p, e = new(server) run(W, p, 100) check.eq(p.pos.x, 0)
		local at
		p.S = p.S or sender()
		for i = 1, 4 do W:cmd(p, { imp = imp(p.S, i == 1 and ROW or 0) }) W:tick() if mode(p) == "trinity" and not at then at = p.pos.x end end
		check.near(at, 300 - 16 - 120 * CM, 6, "one step: his body's surface less 120 cm") check.eq(p:GetKS_atk() > 0, true) check.near(p:GetYaw(), 0, 0.01)
		check.eq(e.valid, true)
	end
end)

check.run("no target near: on the spot ; a wall between: he stops at it ; ground that is not level, a low step: he comes over", function()
	local W, p = new(true, { alone = true, cv = { kh2sora_feature_battlestance = 0 } }) start(W, p) check.near(p.pos.x, 0, 2) check.eq(log(W, "TRINITY start ply=1 target=spot"), 1)
	W, p = new(true, { boxes = { { V(100, -2000, 0), V(110, 2000, 3000) } } }) start(W, p) check.near(p.pos.x, 84, 1.5) check.eq(p.pos.x < 84.001, true, "never through a wall")
	W, p = new(true, { boxes = { { V(100, -2000, 0), V(140, 2000, 16) } } }) start(W, p) check.near(p.pos.x, 300 - 16 - 120 * CM, 6)
end)

check.run("the edge of a boss's ring holds him", function()
	local W, p = new(true, { at = { 370, 0, 0 } }) W.K.BossRing = function() return { x = 0, y = 0, z = 0, r = 240 } end
	start(W, p) check.eq(p.pos:Length() <= 240.1, true, tostring(p.pos:Length())) check.eq(p.pos.x > 200, true, tostring(p.pos.x)) run(W, p, 200) check.eq(p.pos:Length() <= 240.1, true, tostring(p.pos:Length()))
end)

check.run("one pass: no fall and no gravity up to GFR 215, the motion's own way, through the target, then he falls ; the clock stands up to 120", function()
	local W, p = new(true, { at = { 300, 0, 200 } }) start(W, p)
	check.eq(p.pos.z > 100, true, "distance and height do not stop him")
	local z = p.pos.z upto(W, p, 100) check.eq(p:GetKS_bmin(), 180, "the time has not begun") check.eq(p.pos.z >= z - 1, true)
	upto(W, p, 214) check.eq(p.pos.z >= z - 1, true) check.near(p:GetKS_bmin(), 180 - 0.8 * (p:GetModeGFR() - 120), 1e-3, "with Combination Boost slower")
	run(W, p, 60) check.eq(mode(p), "trinity") check.near(p.pos.z, 0, 0.1, "he fell") check.eq(p:GetKS_atk(), 0, "the motion is over, Break is still there") check.eq(W.K.TrinityPose(p), "idle")
	check.eq(TrinMove.brk(W.K.TrinityOf(p)), true)
	run(W, p, 100) check.eq(mode(p), "idle") check.eq(log(W, "TRINITY end ply=1 why=done passes=1"), 1)
	W, p = new(true, { cv = { kh2sora_ability_combinationboost = 0 } }) start(W, p) upto(W, p, 200) check.near(p:GetKS_bmin(), 180 - (p:GetModeGFR() - 120), 1e-3)
end)

check.run("Break: from GFR 215 on, from the first frame again at the target, a swing number of its own ; twice with the boost, once without ; earlier presses are lost", function()
	for boost = 0, 1 do
		local W, p = new(true, { cv = { kh2sora_ability_combinationboost = boost } }) start(W, p) upto(W, p, 100) local sw, seq = p:GetKS_swing(), p:GetKS_mseq()
		brk(W, p) check.eq(p:GetKS_swing(), sw, "too early") check.eq(TrinMove.brk(W.K.TrinityOf(p)), false)
		local n = 0
		for _ = 1, 5 do
			upto(W, p, 215) if mode(p) ~= "trinity" then break end
			if n == 0 then check.eq(TrinMove.brk(W.K.TrinityOf(p)), true) end
			brk(W, p) if p:GetKS_swing() == sw then break end
			sw = p:GetKS_swing() n = n + 1 check.eq(p:GetModeGFR() < 10, true) check.eq(TrinMove.brk(W.K.TrinityOf(p)), true, "the label stays through the next pass")
		end
		check.eq(n, boost + 1) run(W, p, 100) check.eq(log(W, "TRINITY end"), 1) check.eq(p:GetKS_mseq() ~= seq, true)
	end
end)

check.run("Stop: the row again ; the motion goes to its end, no Break any more, then it is over ; the row's label", function()
	local W, p = new(true) start(W, p) check.eq(TrinMove.stops(W.K.TrinityOf(p)), true) run(W, p, 20) run(W, p, 4, nil, ROW) check.eq(mode(p), "trinity") check.eq(TrinMove.stops(W.K.TrinityOf(p)), false)
	upto(W, p, 215) check.eq(TrinMove.brk(W.K.TrinityOf(p)), false) brk(W, p) run(W, p, 12) check.eq(mode(p) == "trinity", false) check.eq(log(W, "why=stop passes=1"), 1)
	W, p = new(true) start(W, p) upto(W, p, 215) brk(W, p) upto(W, p, 215) brk(W, p) upto(W, p, 205) check.eq(p:GetKS_bmin(), 0) check.eq(mode(p), "trinity") check.eq(TrinMove.stops(W.K.TrinityOf(p)), false, "time 0: a dark Limit while it still runs")
end)

check.run("MP: all of it at once, MP Charge has begun and stands still for the whole Limit, gaps included, then it runs ; also with little MP ; not while it charges", function()
	local W, p = new(true) run(W, p, 100) W.K.MPSet(p, 7) start(W, p) check.eq(p.nw2.kh2sora_mp, 0) local ch = p.nw2.kh2sora_mpcharge check.eq(ch > 0, true)
	for _ = 1, 260 do run(W, p, 1) if mode(p) == "trinity" then check.eq(p.nw2.kh2sora_mpcharge, ch) end end
	run(W, p, 260) check.eq(mode(p), "idle") check.eq(p.nw2.kh2sora_mpcharge < ch, true) check.eq(p.kh2sora_mp_paused, nil)
	run(W, p, 4, nil, ROW) check.eq(mode(p), "idle") check.eq(log(W, "TRINITY refused ply=1 why=charge"), 1)
end)

check.run("not hurt from the first step to the last, gaps too ; a hit, a block and a Drive that came meanwhile are gone, not kept ; stale: he can be hurt again", function()
	local W, p = new(true) start(W, p) check.eq(W.K.TrinityHolds(p), true)
	p:SetHitReact(3) p:SetHitKs1(50) p:SetHitDir(V(0, 1, 0)) p:SetHitSeq(p:GetHitSeq() + 1) p:SetBlockSeq(p:GetBlockSeq() + 1) p:SetDriveReq(1) p:SetDriveSeq(p:GetDriveSeq() + 1)
	local seen
	for _ = 1, 260 do run(W, p, 1) if mode(p) == "trinity" then check.eq(W.K.TrinityHolds(p), true) check.eq(p:GetKS_iframes() > 0, true) seen = seen or p:GetKS_atk() == 0 end end
	check.eq(seen, true) check.eq(p:GetKS_drive_done(), p:GetDriveSeq()) run(W, p, 200) check.eq(mode(p), "idle") check.eq(p:GetKS_form(), 0) check.eq(p:GetKS_iframes(), 0) check.eq(W.K.TrinityHolds(p), false)
	W, p = new(true) start(W, p) for _ = 1, 300 do W:tick() end check.eq(mode(p), "trinity") check.eq(W.K.TrinityHolds(p), false) check.eq(W.K.LimitStale(p), true)
end)

check.run("a boss's script puts him elsewhere in the middle of it, as Xigbar's room does (sv_xigbar_room.lua put): over at once, he stays there, MP Charge goes on, he can be hurt; the others' go on (1, 4, 8)", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		for _, gap in ipairs({ false, true }) do
			local W, p, _, ps = new(true, { n = n })
			local q = ps[2]
			if q then run(W, q, 100) run(W, q, 4, nil, ROW) check.eq(mode(q), "trinity") end
			start(W, p) if gap then upto(W, p, 222) run(W, p, 4) check.eq(p:GetKS_atk(), 0) else run(W, p, 60) end
			local ch = p.nw2.kh2sora_mpcharge
			p.kh2sora_held_form = p:GetKS_form() p:SetMode(0) p:SetPos(V(-900, -900, 0))
			run(W, p, 1) check.eq(W.K.TrinityOf(p), nil) check.eq(W.K.TrinityHolds(p), false) run(W, p, 30)
			check.near(p.pos.x, -900, 0.5) check.near(p.pos.y, -900, 0.5) check.eq(mode(p), "idle") check.eq(p:GetKS_iframes(), 0) check.eq(p:GetKS_form(), 0)
			check.eq(log(W, "TRINITY end ply=1 why=reset"), 1) check.eq(p.kh2sora_mp_paused, nil) check.eq(p.nw2.kh2sora_mpcharge < ch, true)
			if q then check.eq(log(W, "TRINITY end ply=" .. q:EntIndex() .. " why=reset"), 0) end
		end
	end
end)

check.run("Xigbar warps to his ledge, 1900 cm out and 800 up, while he hits him: he comes to the edge of the floor and no farther, Break too, and is down on it at the end; begun there with a lock from before: the same", function()
	local W, p, e = new(true, { cv = { kh2sora_feature_battlestance = 0 } }) W.K.BossRing = function() return { x = 0, y = 0, z = 0, r = 690 * CM } end
	start(W, p) check.eq(log(W, "TRINITY start ply=1 target=" .. e:EntIndex()), 1) run(W, p, 40) e:SetPos(V(1900 * CM, 0, 800 * CM))
	local far, high = 0, 0
	for i = 1, 900 do run(W, p, 1) far, high = math.max(far, math.sqrt(p.pos.x ^ 2 + p.pos.y ^ 2)), math.max(high, p.pos.z) if i == 100 then upto(W, p, 215) brk(W, p) end end
	check.eq(log(W, "TRINITY break"), 1) check.eq(far <= 690 * CM + 0.1, true, far / CM) check.eq(high <= 800 * CM, true, high / CM) check.eq(mode(p), "idle") check.near(p.pos.z, 0, 0.5)
	W, p, e = new(true, { at = { 1900 * CM, 0, 800 * CM }, cv = { kh2sora_feature_battlestance = 0 } }) W.K.BossRing = function() return { x = 0, y = 0, z = 0, r = 690 * CM } end p:SetPos(V(690 * CM, 0, 0)) p:SetLockTarget(e) run(W, p, 2) check.eq(p:GetLockTarget(), e, "a lock from before holds at the near edge")
	start(W, p) check.eq(log(W, "TRINITY start ply=1 target=" .. e:EntIndex()), 1) far = 0
	for _ = 1, 400 do run(W, p, 1) far = math.max(far, math.sqrt(p.pos.x ^ 2 + p.pos.y ^ 2)) end check.eq(far <= 690 * CM + 0.1, true, far / CM) check.eq(mode(p), "idle") check.near(p.pos.z, 0, 0.5)
end)

local CUTS = {
	off = function(W) W.cv.kh2sora_feature_trinity = 0 end, weapon = function(W, p) p.weapon = W:weapon("weapon_pistol", "pistol") end,
	duel = function(W, p, e) W.K.DuelOpp = function(q) return q == p and e or nil end end, death = function(_, p) p.alive = false end, become = function(_, p) p.class = "player_sandbox" end,
	reset = function(_, p) p.nw2.kh2sora_cap = 3 p.held = true end, water = function(_, p) p.water = 3 end, seat = function(_, p) p.vehicle = true end,
}
check.run("cut in the middle: the switch, another weapon, a duel, death, no Sora any more, a boss's grip, water, a seat: over at once, MP Charge goes on ; one who leaves", function()
	for why, f in pairs(CUTS) do
		for _, gap in ipairs({ false, true }) do
			local W, p, e = new(true) start(W, p) if gap then upto(W, p, 222) run(W, p, 4) check.eq(p:GetKS_atk(), 0) else run(W, p, 60) end
			f(W, p, e) run(W, p, 4)
			local word = (why == "water" or why == "seat") and "reset" or why
			check.eq(log(W, "TRINITY end ply=1 why=" .. word), 1, why) check.eq(mode(p) == "trinity" and p.alive ~= false and p.class == "player_kh2sora", false, why) check.eq(p.kh2sora_mp_paused, nil, why) check.eq(W.K.TrinityHolds(p), false)
		end
	end
	local W, p = new(true, { n = 2 }) start(W, p) p.valid = false W:run("PlayerDisconnected", p) W:tick() W:tick()
end)

check.run("who may not: the word of each ; the menu's question says the same", function()
	local BANS = { duel = CUTS.duel, form = function(_, p) p:SetKS_form(1) end, ability = function(W) W.cv.kh2sora_ability_trinitylimit = 0 end, charge = function(_, p) p.nw2.kh2sora_mpcharge = 1 end,
		battle = function(_, p, e) e.valid = false end, over = function(W, p) W.K.FightOver = function(q) return q == p end end, busy = CUTS.weapon }
	for why, f in pairs(BANS) do
		for _, server in ipairs({ true, false }) do
			local W, p, e = new(server) if why ~= "form" then run(W, p, 100) end f(W, p, e) if why == "battle" then run(W, p, 400) elseif why == "form" then run(W, p, 1) p:SetKS_form(1) end
			check.eq(select(2, Trinity.can(W.K.TrinityState(p))), why) if why ~= "form" and why ~= "charge" then run(W, p, 6, nil, ROW) check.eq(mode(p) ~= "trinity", true, why) end
		end
	end
	local W, p = new(true, { nobuild = true }) run(W, p, 100) check.eq(select(2, Trinity.can(W.K.TrinityState(p))), "nodata") run(W, p, 6, nil, ROW) check.eq(mode(p), "idle") check.eq(log(W, "TRINITY not in this build"), 1)
	W, p = new(true, { off = true, nobuild = true }) run(W, p, 100) check.eq(log(W, "TRINITY"), 0) check.eq(select(2, Trinity.can(W.K.TrinityState(p))), "off")
	W, p = new(true) run(W, p, 100) check.eq(Trinity.can(W.K.TrinityState(p)), true) check.eq(W.K.TrinityState(p).below, true, "KH2's orange, with full MP too")
end)

check.run("out of the air and out of a swing's combo window ; not out of a roll", function()
	local W, p = new(true) run(W, p, 100) run(W, p, 14, { keys = IN.JUMP }) run(W, p, 4, nil, ROW) check.eq(mode(p), "trinity")
	W, p = new(true) run(W, p, 100) run(W, p, 1, { keys = IN.ATTACK }) run(W, p, 3) local early = mode(p) run(W, p, 40, nil, ROW) check.eq(early, "attack")
end)

check.run("the target dies: he goes on without it ; a Break then takes another one", function()
	local W, p, e = new(true) local other = W:npc({ pos = { 500, 200, 0 }, disp = 1 }) start(W, p) run(W, p, 40) check.eq(p:GetKS_cmd_lock(), e.index)
	e.valid = false run(W, p, 10) check.eq(mode(p), "trinity") check.eq(p:GetKS_cmd_lock(), 0) upto(W, p, 215) brk(W, p) check.eq(p:GetKS_cmd_lock(), other.index)
end)

check.run("1, 4 and 8 players, each his own ; one dies, one leaves, nobody else notices", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		local W, _, _, ps = new(true, { n = n })
		local function all(k, f) for i = 1, k do for j, p in ipairs(ps) do if p.valid then p.S = p.S or sender() local c = f and f(j, i) or {} c.imp = imp(p.S, c.want) W:cmd(p, c) end end W:tick() end end
		all(100) all(12, function(j, i) return { want = i == j and ROW or nil } end)
		for j, p in ipairs(ps) do check.eq(mode(p), "trinity", n .. " " .. j) end
		if n > 1 then ps[2].valid = false ps[3].alive = false end
		all(60) for j, p in ipairs(ps) do if j ~= 2 and j ~= 3 then check.eq(mode(p), "trinity") check.eq(W.K.TrinityHolds(p), true) end end
		all(400) check.eq(mode(ps[1]), "idle") check.eq(log(W, "why=done"), n > 1 and n - 2 or 1)
	end
end)

-- his commands reach the server LATE ticks later, its answers and what it says of the targets reach him as late ; an enemy stands on his screen where the server had it LATE ticks ago
-- (all but KS_btimer: how long ago an enemy stood within 12 m is each side's own, and was before this)
local function look(W, p) local v = p:GetKS_btimer() p:SetKS_btimer(0) local s = W:state(p) p:SetKS_btimer(v) return s end
local function online(late, script, o)
	o = o or {}
	local mail = {}
	local function net(out)
		local cur
		local N = { Start = function(name) cur = { name = name } end, Send = function() if cur then out[#out + 1] = cur end cur = nil end, Receive = function(name, fn) N_recv = N_recv or {} N_recv[name] = fn end }
		for _, k in ipairs({ "UInt", "Float", "Bool" }) do
			N["Write" .. k] = function(v) cur[#cur + 1] = k == "Float" and X.f32(v) or v end
			N["Read" .. k] = function() local m = out.reading m.at = (m.at or 0) + 1 return m[m.at] end
		end
		return setmetatable(N, { __index = function() return function() return N end end })
	end
	N_recv = {}
	local sent = {}
	local A, a, ea = new(true, { net = net(sent), at = { 300, 100, 0 }, boxes = o.boxes })
	local inbox = {}
	N_recv = {}
	local B, b, eb = new(false, { net = net(inbox), at = { 300, 100, 0 }, boxes = o.boxes })
	local recv = N_recv
	if o.more then o.more(A, a) o.more(B, b) end
	local way = o.way or function() return 300, 100 end
	local function place(e, t) local x, y = way(math.max(1, t)) e.pos = V(x, y, 0) end
	A.P.LagCompensation = function(_, on) if A.k then place(ea, on and A.k - late or A.t) end end
	local S, cmds, answers, wrong, first, seen = sender(), {}, {}, 0, nil, {}
	for t = 1, 700 do
		for _, m in ipairs(mail[t] or {}) do inbox.reading = m recv[m.name]() end
		local want, c = script(t, b)
		c = c or {} c.imp = imp(S, want) c.up = B.K.TrinitySeen()
		cmds[t] = c
		place(eb, t - late)
		if o.here then o.here(t, B, b, eb) end
		B.first = true B:cmd(b, { keys = c.keys, imp = c.imp, up = c.up })
		local mine = look(B, b)
		seen[t] = { mode = mode(b), x = b.pos.x, y = b.pos.y, gfr = b:GetModeGFR(), pass = b:GetKS_d74() }
		local k = t - late
		place(ea, t)
		if k >= 1 then
			local d = cmds[k]
			A.k, A.t = k, t
			if o.act then o.act(t, A, a, ea) end
			A:cmd(a, { keys = d.keys, imp = o.lose and o.lose(k) and 0 or d.imp, up = d.up })
			local s = A:save(a)
			s.nw2 = {} for i, v in pairs(a.nw2) do s.nw2[i] = v end
			for i, x in pairs(s.dt.Entity) do for _, q in ipairs(B.ents) do if q.index == x.index then s.dt.Entity[i] = q end end end
			answers[t + late] = { s, k }
			for i, m in ipairs(sent) do sent[i] = nil if not (o.drop and o.drop(t)) then mail[t + late] = mail[t + late] or {} table.insert(mail[t + late], m) end end
		end
		A:tick()
		local r = answers[t]
		if r then
			B:restore(b, r[1]) B.first = false b.nw2 = r[1].nw2
			for i = r[2] + 1, t do local d = cmds[i] place(eb, i - late) B:cmd(b, { keys = d.keys, imp = d.imp, up = d.up }) end
			if look(B, b) ~= mine then wrong = wrong + 1 first = first or t if o.when then o.when[#o.when + 1] = t end end
		end
		B:tick()
	end
	return wrong, seen, A, a, first
end
local function script(t) if t == 150 then return ROW elseif t == 400 or t == 401 then return nil, { keys = IN.GRENADE1 } end end
check.run("delay: the warp, the way with a standing and a walking target, Break, the end: nothing is ever put right", function()
	local ways = { stands = nil, walks = function(t) return 300 + t * 0.7, 100 - t * 1.1 end, round = function(t) return 400 * math.cos(t / 50), 400 * math.sin(t / 50) end }
	for name, w in pairs({ stands = false, walks = ways.walks, round = ways.round }) do
		for _, late in ipairs({ 1, 3, 4, 7 }) do
			local wrong, seen, A, a, first = online(late, script, { way = w or nil })
			check.eq(log(A, "TRINITY start ply=1 target="), 1) check.eq(log(A, "TRINITY break"), 1, name .. " " .. late) check.eq(log(A, "TRINITY end"), 1)
			local from = 0 for t = 1, 700 do if seen[t].mode == "trinity" then from = t break end end
			check.eq(from >= 150 and from <= 152, true, "no waiting for the server: " .. from)
			check.eq(wrong, 0, ("corrections, %s at %d, first at %s"):format(name, late, tostring(first)))
			check.eq(seen[700].mode, "idle") check.eq(mode(a), "idle")
		end
	end
end)
check.run("lost commands and lost messages: he does it all the same, once, and both sides end in the same place", function()
	for from = 150, 158, 2 do
		local _, seen, A = online(4, script, { lose = function(k) return k >= 150 and k <= from end, way = function(t) return 300 + t * 0.7, 100 end })
		check.eq(log(A, "TRINITY start"), 1) check.eq(seen[700].mode, "idle")
	end
	local wrong, _, A = online(4, script, { drop = function(t) return t % 3 ~= 0 end, way = function(t) return 300 + t * 0.7, 100 end })
	check.eq(log(A, "TRINITY start"), 1) check.eq(wrong, 0, "an old number is as good as a new one")
end)

check.run("delay, a crowd, the locked one far off: one start, to him, and nothing is put right", function()
	local function more(W, p) -- (all stand: here nothing brings the push of a crowd over to the other side)
		p.crowd = {} for i = 1, 8 do local e = W:npc({ pos = { 60 + i * 20, i % 2 == 0 and 90 or -90, 0 }, disp = 1 }) p.crowd[i] = { e, e.pos } end
		p.far = W:npc({ pos = { 600, 0, 0 }, disp = 1 }) p.crowd[9] = { p.far, p.far.pos }
		for _, x in ipairs(p.crowd) do for k = 1, 8 do x[1].nw2[Friend.hkey(k)] = true end end p:SetLockTarget(p.far)
	end
	local function still(_, _, p) for _, x in ipairs(p.crowd) do x[1].pos = V(x[2].x, x[2].y, x[2].z) end end
	for _, late in ipairs({ 1, 4, 7 }) do
		local to
		local wrong, _, A, a, first = online(late, script, { more = more, here = still, act = function(t, W, p) still(t, W, p) if mode(p) == "trinity" and not to then to = p:GetKS_cmd_lock() end end })
		check.eq(log(A, "TRINITY start"), 1) check.eq(to, a.far.index) check.eq(wrong, 0, "at " .. late .. " first " .. tostring(first))
	end
end)
check.run("delay, and the server's side of things changes in the middle: a teleport, the enemy gone: the place is put right once, then never again", function()
	for _, late in ipairs({ 1, 4, 7 }) do
		local when = {}
		local wrong, _, A, a = online(late, script, { when = when, act = function(t, _, p) if t == 200 then p.pos = V(-1500, 900, 0) end end })
		check.eq(#when, 1, late .. ": " .. table.concat(when, " ")) check.eq(when[1], 200 + late) check.eq(a.pos.x < -1200, true, "he stays where he was put: " .. a.pos.x) check.eq(log(A, "TRINITY end"), 1)
		when = {}
		online(late, script, { when = when, act = function(t, _, _, e) if t == 200 then e.valid = false end end, here = function(t, _, _, e) if t == 200 + late then e.valid = false end end })
		check.eq(#when <= 1 and (when[1] or 0) < 420, true, late .. ": " .. table.concat(when, " "))
	end
end)

check.run("a late joiner has it from the networked state alone ; the packed state is numbers", function()
	local W, p = new(true) start(W, p) upto(W, p, 215) brk(W, p) run(W, p, 30)
	local C, q = new(false) C:restore(q, W:save(p)) local f = C.K.TrinityOf(q) check.eq(f.d74, 2) check.eq(TrinMove.brk(f), true) check.near(TrinMove.left(f), p:GetKS_bmin() / 180, 1e-6)
	local s = Loco.new(1) s.mode, s.atk, s.gfr = "trinity", "a870", 57
	s.trin = { live = true, pass = 3, gfr = 57, time = 12.5, rate = 0.8, id = 77, stopped = true, at = { id = 77, x = 1, y = 2, z = 3, r = 4, h = 5 }, ev = {} }
	local flat = Pack.pack(s) for k, v in pairs(flat) do check.eq(type(v) == "number" or type(v) == "boolean", true, k) end
	local u = Pack.unpack(flat) for _, k in ipairs({ "live", "pass", "gfr", "time", "rate", "id", "stopped" }) do check.eq(u.trin[k], s.trin[k], k) end
	for k, v in pairs(s.trin.at) do check.eq(u.trin.at[k], v, k) end
	check.eq(u.cmd_lock, 0) check.eq(u.push.v, 0) check.eq(u.d74, 0) check.eq(u.d75, 0) check.eq(u.blow.vxz, 0)
end)

check.run("nobody asks, or the switch is off: nothing of it moves, bit for bit ; swings, jumps, rolls, gestures' and spells' presses as before", function()
	local A, a, ea = new(true) local B, b = new(true, { off = true })
	for t = 1, 900 do
		local c = { fwd = t % 60 < 30 and 10000 or 0, keys = (t % 70 == 0 and IN.JUMP or t % 45 == 0 and IN.ATTACK or t % 97 == 0 and IN.SPEED or 0) + (t % 200 < 4 and IN.GRENADE1 or 0), imp = t % 150 < 12 and 241 + t % 150 * 0 or 0 }
		A:cmd(a, { fwd = c.fwd, keys = c.keys, imp = c.imp }) A:tick() B:cmd(b, { fwd = c.fwd, keys = c.keys, imp = c.imp }) B:tick() check.eq(A:state(a), B:state(b), "tick " .. t)
	end
	check.eq(ea.valid, true)
	run(B, b, 100) run(B, b, 6, nil, ROW) check.eq(mode(b) ~= "trinity", true)
end)
