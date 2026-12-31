-- A boss's whole fight with made-up fighters: his own script through core/bossrun.lua, frame by frame as sv_boss.lua's think runs it, on the flat floor
-- of his ring. Every number about the fighters is ours (GUESS) but for their start place (185 cm from the middle, or core/bossintro.lua spots) and the start scene's length; what he does comes from the def the caller passes.
-- tests/test_axel_fight.lua uses it with a build's gen (never git). A fighter here cannot be beaten: his hits on them are only counted.
--   Sim.new(def, o) -> s      o = { seed, n = fighters (1), damage = a swing's (40), press = { [cmd] = true | function(s, id) -> bool },
--       attack = function(s, id) -> bool (nil: whenever he can be reached), goal = function(s, id) -> x, z | nil (nil: beside him; the middle while he dives; away from a storm),
--       answer = function(s, h) -> "hurt" | "window" | "barrier" | "invuln" (nil: dice), air = function(id), mode }
--   s:step() -> state         one KH2 frame ("on" | "won" | ..); s.f = its number
--   s:play(frames[, stop]) -> state        until stop(s) is true, the frames are over or the fight ends
--   s:strike(id, dmg, o) -> done, spared   a hit on him, as sv_boss.lua's takeHit: dmg x his two element bytes; o = { karma, react, ks1, ks2, kills, el, atkp }
--   s:res(el) -> 0 .. 10000 what of a hit he takes now
--   s:hp([v]) -> now, max; s:fire() -> pattern bit 9 is on: nobody can beat him; s:act(name) -> how many of these acts began; s:dist() -> his from the middle, cm
--   s.acts = { { f, name } .. }, s.slots = { { f, slot } .. } (each start), s.rows = { [row] = his hits }, s.presses = { { f, id, cmd } .. }, s.blades = the same with row,
--   s.dealt = what they took from him, s.last = the last hit's `kills`, s.log = the lines he complained with (step limit, error, a call nobody answers)
package.path = "addon/kh2sora/lua/?.lua;addon/kh2sora/lua/?/init.lua;" .. package.path
local function core(n) return require("kh2sora.core." .. n) end
local BossFight, BossRun, BossCmd, BossHits, BossBody = core("bossfight"), core("bossrun"), core("bosscmd"), core("bosshits"), core("bossbody")
local Ring, Units, BdxCall, BdxVM = core("ring"), core("units"), core("bdxcall"), core("bdxvm")
for _, g in ipairs({ "math", "obj", "battle", "world" }) do core("bdxcall." .. g) end

local Sim = {}
Sim.__index = Sim
Sim.WALK, Sim.REACH, Sim.HIGH = 8, 200, 250 -- cm a GFR; cm on the flat; cm up: how far a swing goes
Sim.EVERY, Sim.REST, Sim.COMBO = 20, 60, 6 -- GFR between two swings, after a finisher; swings a combo, the last a finisher
Sim.KARMA, Sim.KARMA_LAST = 10, 26
Sim.HURT = 40 -- GFR
Sim.PRESS = 10 -- GFR from the offer to the press
Sim.START = 300 -- GFR: the start scene, nobody has control before

function Sim.new(def, o)
	-- (seeds in a row give his script's dice nearly the same first throw: so they are spread; the game's are random)
	local s = setmetatable({ f = 0, o = o, n = o.n or 1, who = {}, ids = {}, acts = {}, slots = {}, rows = {}, presses = {}, blades = {}, dealt = 0, log = {}, far = 0 }, Sim)
	s.dice = (o.seed or 1) * 7919 + 17
	for _ = 1, 8 do s:roll(2) end
	s.edge = def.stop or (def.ring or Units.u_to_khcm(Ring.RADIUS)) - 40
	for i = 1, s.n do
		local a = 2 * math.pi * (i - 1) / s.n
		s.ids[i], s.who[i] = i, { x = 185 * math.sin(a), z = 185 * math.cos(a), yaw = 0, cool = 0, hurt = 0, n = 0, star = 0 }
	end
	for i, p in ipairs(def.start_at and core("bossintro").spots(def.start_at, 0) or {}) do -- (a build with the start scene: KH2's places)
		if s.who[i] then s.who[i].x, s.who[i].z, s.who[i].yaw = p.x, p.z, p.yaw end
	end
	local w = s.who
	s.run = BossRun.new({ bytes = def.bdx, def = def, mode = o.mode or "data", level = 99, fighters = s.ids, rng = (o.seed or 1) * 48271 % 2147483647, registry = BdxCall,
		world = Ring.world({ x = 0, y = 0, z = 0, r = def.ring and Units.khcm_to_u(def.ring) or Ring.RADIUS, stop = def.stop_self and Units.khcm_to_u(def.stop) or nil, leap = def.leap and Units.khcm_to_u(def.leap) or nil }),
		pos = function(id) return w[id].x, 0, w[id].z end, face = function(id) return w[id].yaw end,
		hurting = function(id) return w[id].hurt > 0 end, star = function(id) return w[id].star > 0 end, air = o.air, stick = o.stick and function(id) return o.stick(s, id) end or nil, hp = o.hp,
		log = function(l) if l:find("rror") or l:find("^BDX") and not l:find("^BDX guess") or l:find("^CALL") then s.log[#s.log + 1] = l end end })
	s.boss, s.fight, s.balls = s.run.boss, s.run.fight, BossBody.new(def.hurt)
	return s
end

function Sim:roll(n) self.dice = (self.dice * 16807) % 2147483647; return self.dice % n end
function Sim:hp(v)
	local a = self.fight.sheet_addr
	if v then BdxVM.poke(self.run.vm, a, v) end
	return BdxVM.peek(self.run.vm, a), BdxVM.peek(self.run.vm, a + 4)
end
function Sim:fire() return BossFight.spares(self.fight, true) end
function Sim:act(name) local n = 0; for _, a in ipairs(self.acts) do if a[2] == name then n = n + 1 end end return n end
function Sim:dist() local p = self.boss.pos; return math.sqrt(p.x ^ 2 + p.z ^ 2) end

-- his two element bytes multiplied (10000 = the whole hit; el 1 = fire)
function Sim:res(el)
	local a, vm = self.fight.sheet_addr, self.run.vm
	return BossFight.peek8(vm, a + 0x1A8 + (el or 0)) * BossFight.peek8(vm, a + 0x1AE)
end
function Sim:strike(id, dmg, o)
	local res = self:res(o.el)
	local was = self:hp()
	local ok, spared = BossRun.hit_boss(self.run, id, math.ceil(dmg * res / 10000), o.karma or 0, o.react or 0,
		{ arg = o.arg or 0, ks1 = o.ks1, ks2 = o.ks2, kills = o.kills, immune = res == 0 or nil, atkp = o.atkp })
	self.dealt, self.last = self.dealt + was - self:hp(), o.kills
	return ok, spared
end

local function goal(s, id)
	local b, p = s.boss, s.who[id]
	local a, r = math.atan2(p.x - b.pos.x, p.z - b.pos.z), 120
	if b.act and b.act:find("^atk_assault") then return 0, 0 end -- (he is in the wall, or comes out of it: every dive goes over the middle)
	if b.act == "atk_disorder" then a, r = math.atan2(-b.pos.x, -b.pos.z), 450 end
	return b.pos.x + r * math.sin(a), b.pos.z + r * math.cos(a)
end
function Sim:walk(holds)
	for id, p in ipairs(self.who) do
		local h = holds[id]
		p.cool, p.hurt, p.star = p.cool - 1, math.max(0, p.hurt - 1), math.max(0, p.star - 1)
		local l = not h and p.held and BossRun.left(self.run, id)
		p.held = h ~= nil
		if l then p.x, p.z, p.yaw = l.x, l.z, l.yaw -- (the end of the motion's root, as sv_boss.lua release)
		elseif h then
			if h.place then p.x, p.z, p.yaw = h.place.x, h.place.z, h.place.yaw end
		elseif p.hurt == 0 and self.f > Sim.START then
			local x, z
			if self.o.goal then x, z = self.o.goal(self, id) end
			if not x then x, z = goal(self, id) end
			local d = math.sqrt(x * x + z * z)
			if d > self.edge then x, z = x / d * self.edge, z / d * self.edge end
			local dx, dz = x - p.x, z - p.z
			d = math.sqrt(dx * dx + dz * dz)
			local k = d > Sim.WALK and Sim.WALK / d or 1
			p.x, p.z = p.x + dx * k, p.z + dz * k
			p.yaw = math.atan2(self.boss.pos.x - p.x, self.boss.pos.z - p.z)
		end
	end
end

function Sim:meet(h)
	local p, how = self.who[h.id], self.o.answer and self.o.answer(self, h)
	self.rows[h.row] = (self.rows[h.row] or 0) + 1
	if not how then local r = self:roll(8); how = r < 2 and "window" or r < 4 and "invuln" or "hurt" end
	if how == "hurt" then
		BossRun.let_go(self.run, h.id)
		BossRun.report_hit(self.run, h.r, h.id, h)
		p.hurt = Sim.HURT
	else
		if BossRun.report_block(self.run, h.r, h.id, h, how) then self.stopped = (self.stopped or 0) + 1 end
		p.star = 20
	end
end

-- the hittable balls of this frame, boss space (sv_boss.lua ballsKH)
function Sim:pose()
	local l = self.balls and BossBody.frame(self.balls, self.boss)
	if not l then return nil end
	local o, out = self.boss, {}
	local sn, cs = math.sin(o.dir or 0), math.cos(o.dir or 0)
	for i, r in ipairs(self.balls.rows) do
		local x, y, z = l[i * 3 - 2], l[i * 3 - 1], l[i * 3]
		out[i] = { x = o.pos.x + z * sn - x * cs, y = o.pos.y - y, z = o.pos.z + z * cs + x * sn, r = r.r }
	end
	return out
end

function Sim:offers()
	for _, id in ipairs(self.ids) do
		local p, cmd = self.who[id], (BossCmd.view(self.fight, id))
		if cmd == 0 or cmd ~= p.see then p.see, p.see_at = cmd, self.f end
		local want = cmd ~= 0 and (self.o.press or {})[cmd]
		if type(want) == "function" then want = want(self, id) end
		p.busy = want and true or false -- (he waits for the press: another hit would take the command away)
		if want and self.f - p.see_at >= Sim.PRESS and BossRun.press(self.run, id, cmd, BossCmd.RC) then
			self.presses[#self.presses + 1] = { self.f, id, cmd }
			p.see = nil
		end
	end
end

function Sim:can_reach(id)
	local p, b = self.who[id], self.boss
	local y = b.pos.y
	return self.f > Sim.START and p.cool <= 0 and p.hurt == 0 and not p.busy and not b.hidden and (p.x - b.pos.x) ^ 2 + (p.z - b.pos.z) ^ 2 < Sim.REACH ^ 2 and y > -Sim.HIGH
end
function Sim:swings(holds)
	for _, id in ipairs(self.ids) do
		local p = self.who[id]
		if self:can_reach(id) and not holds[id] and BossFight.is_in(self.fight, id) and (not self.o.attack or self.o.attack(self, id)) then
			if self.f - (p.swung or -99) > 3 * Sim.EVERY + Sim.REST then p.n = 0 end
			p.n, p.swung = p.n + 1, self.f
			local last = p.n % Sim.COMBO == 0
			local dmg = self.o.damage or 40
			self:strike(id, last and 2 * dmg or dmg, { karma = last and Sim.KARMA_LAST or Sim.KARMA, react = last and 7 or 3, ks1 = last and 3 or 100, ks2 = last and 45 or 0,
				kills = last, arg = self:roll(3) })
			p.cool = last and Sim.REST or Sim.EVERY
		end
	end
end

function Sim:step()
	local run, b = self.run, self.boss
	self.f = self.f + 1
	local holds = BossRun.holds(run)
	self:walk(holds)
	BossRun.begin_tick(run)
	local n = b.motion.n
	self.events = BossRun.frame(run)
	if b.act_th ~= self.was_th then self.was_th = b.act_th; if b.act then self.acts[#self.acts + 1] = { self.f, b.act } end end
	if b.motion.n ~= n then self.slots[#self.slots + 1] = { self.f, b.motion.slot } end
	-- (his flag 0: out of the map's collision, on his way through the flames)
	if self.boss.flags and (self.boss.flags[0] or 0) % 2 == 1 then self.leapt = math.max(self.leapt or 0, self:dist()) else self.far = math.max(self.far, self:dist()) end
	local balls = self:pose()
	for _, h in ipairs(BossRun.hits(run)) do self:meet(h) end
	local atkp = run.def_tables.atkp
	for _, h in ipairs(BossRun.capture_hits(run, balls)) do
		local r = BossHits.row(atkp, h.row, h.sub) or {}
		self.blades[#self.blades + 1] = { self.f, h.id, h.row }
		self:strike(h.id, (self.o.damage or 40) * (r.power or 0) / 100, { react = r.react, ks1 = r.ks1, ks2 = r.ks2, kills = BossHits.kills(r), atkp = h.row })
	end
	BossRun.end_frame(run)
	self:offers()
	self:swings(holds)
	return BossRun.state(run)
end

function Sim:play(frames, stop)
	local st = BossRun.state(self.run)
	for _ = 1, frames do
		if st ~= "on" or stop and stop(self) then break end
		st = self:step()
	end
	return st
end

return Sim
