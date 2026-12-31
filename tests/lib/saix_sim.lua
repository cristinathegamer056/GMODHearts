-- Data Saix's whole fight with made-up fighters (tests/lib/axel_sim.lua: every number about them is ours): his own script and his claymores', from a build's gen (never git).
--   Saix.def(path) -> def
--   Saix.fight(def, o) -> s     o = { seed, n, mode, frames (15000), who = "all" | "none" | "guard" (takes every command | never presses | guards what can be guarded, and takes them),
--                                     loss = GFR in which whoever carries a claymore goes down | nil, damage }
--   s.state, s.rc = { [cmd] = presses }, s.longest = the longest hold, s.carried = GFR a claymore was in somebody's hands, s.own = { [row] = a fighter's hits on him with it },
--   s.kicks = blows a carrier kept his hold in, s.lost = carriers lost, s.stuck = what was wrong after a loss | nil, s.gauge = { low, high }, s.full = times it was full, s.kin = most claymores at once,
--   s.cast = { [row] = true } every attack that was there, met or not, s.missing = calls nobody answers, s.threads = most at once
local Sim = require("lib.axel_sim")
local function core(n) return require("kh2sora.core." .. n) end
for _, g in ipairs({ "seph", "org", "mob" }) do core("bdxcall." .. g) end
local BossRun, BossFight, BossKin, BossCmd, BdxCall, BossGen = core("bossrun"), core("bossfight"), core("bosskin"), core("bosscmd"), core("bdxcall"), core("bossgen")
local Saix = { COMMANDS = { [493] = true, [658] = true, [659] = true } }

function Saix.def(path) return assert(BossGen.def("saix", dofile(path))) end

function Saix.fight(def, o)
	local g = def.tables.gauge
	g.value = g.max
	local s
	s = Sim.new(def, { seed = o.seed, n = o.n, mode = o.mode, damage = o.damage or 24, press = o.who ~= "none" and Saix.COMMANDS or {},
		answer = o.who == "guard" and function(_, h) return h.id % 2 == 1 and "window" or nil end or nil,
		stick = function(q, id) -- to him
			local p, b = q.who[id], q.boss.pos
			local x, z = b.x - p.x, b.z - p.z
			local d = math.sqrt(x * x + z * z)
			if d < 60 then return 0, 0, 0 end
			return x / d, z / d, 1
		end,
		hp = function() return 60 end })
	s.cast, s.rc, s.own, s.longest, s.carried, s.kicks, s.lost, s.kin, s.full, s.threads, s.gauge = {}, {}, {}, 0, 0, 0, 0, 0, 0, 0, { 1e9, -1e9 }
	local run, since, was = s.run, {}, false
	-- a blow on a carrier: the push alone, he keeps hold of it (sv_hurt.lua)
	local meet = s.meet
	function s:meet(h)
		local r = core("bosshits").row(run.def_tables.atkp, h.row, h.sub) or {}
		local p, b = self.who[h.id], self.boss.pos
		if BossRun.held_hit(run, h.id, r.react or 0, r.ks1 or 0, p.x - b.x, p.z - b.z) then
			BossRun.report_hit(run, h.r, h.id, h)
			self.rows[h.row] = (self.rows[h.row] or 0) + 1
			self.kicks = self.kicks + 1
			return
		end
		return meet(self, h)
	end
	local st
	for f = 1, o.frames or 15000 do
		st = s:step()
		for _, p in ipairs(s.who) do if p.swung == s.f then p.cool = p.cool + s:roll(9) end end -- (nobody swings in step with him: his break-out comes 20 GFR after a flinch, a swing of axel_sim's too)
		local holds = BossRun.holds(run)
		for _, id in ipairs(s.ids) do
			since[id] = holds[id] and (since[id] or 0) + 1 or 0
			s.longest = math.max(s.longest, since[id])
		end
		local who
		for _, V in ipairs(run.kin.bodies) do who = who or BossRun.carried(run, V) end
		if who then
			s.carried = s.carried + 1
			if o.loss and since[who] == o.loss and s.lost < s.n then
				s.lost = s.lost + 1
				BossRun.out(run, who, s.lost % 2 == 1 and "dead" or "left")
				if BossRun.holds(run)[who] then s.stuck = "still held" end
				for _, V in ipairs(run.kin.bodies) do if BossRun.carried(run, V) == who then s.stuck = "still his" end end
			end
		end
		for _, r in ipairs(BossFight.attacks_live(run.fight)) do s.cast[r.atkp_row] = true end
		s.kin, s.threads = math.max(s.kin, #BossKin.list(run.kin)), math.max(s.threads, #run.vm.threads)
		if run.fight.gauge then
			local v = run.fight.gauge.value
			s.gauge[1], s.gauge[2] = math.min(s.gauge[1], v), math.max(s.gauge[2], v)
			local full = v >= run.fight.gauge.max
			if full and not was then s.full = s.full + 1 end
			was = full
		end
		if st ~= "on" then break end
	end
	for _, p in ipairs(s.presses) do s.rc[p[3]] = (s.rc[p[3]] or 0) + 1 end
	for _, b in ipairs(s.blades) do s.own[b[3]] = (s.own[b[3]] or 0) + 1 end
	s.state, s.missing = st, table.concat(BdxCall.missing(run.prog), ",")
	return s
end
return Saix
