-- A boss's own weapons as objects that fight for the player who won his reaction command (D-BOSS-55; Roxas: after The End his two
-- Keyblades stay with Sora until the take-back). Pure: no GMod globals. Under GMod: include("kh2sora/core/bossally.lua"); LuaJIT: require.
-- KH2's own scripts do it all, here as there:
--   * the boss's script makes the objects (sysobj_appear), one thread (def.entry) watches the player's motion and form and gives each blade
--     its answer: a swing, flights through the boss, a throw (DATA B_EX390.bdx L35823, tables L39735 / L40661);
--   * each object has a script of its own (.bdx of its .mdlx): place, turn, shown or hidden, its ribbon and glitter. The two talk through
--     the teamwork blocks (2,21), so those words are the same memory in all three VMs.
-- "The player" of all these scripts is the winner (KH2 has one player), never rule 7's pick, and his own target is the boss.
--
--   def.ally = { hands = { light = { id, model, ai, motions, el }, dark = .. } (gen), entry, off, word, part }   (core/bossgen.lua)
--   BossAlly.new(run, registry, log) -> A      before the boss's first script line runs. A.hands[h] = { o = BossObj, vm, main, hand }
--   BossAlly.appear(A, id) -> handle | nil     sysobj_appear
--   BossAlly.obj(A, handle) -> BossObj | nil
--   BossAlly.on(A) -> bool                     they fight for A.owner now (the script's own word)
--   BossAlly.player(A) -> handle               the winner: whom he held when they were given; kept until the next one
--   BossAlly.frame(A)                          one KH2 frame of both blades, after the boss's threads. A winner who is out gives them up
--   BossAlly.hits(A, balls) -> { { r, id, row, sub, pos, hand, ball } }   the winner's attacks that touch the boss: balls = { {x, y, z, r} .. }
--       boss space; a row's Interval lets it hit again (DATA atkp: 12 GFR for the swings), 0 = once
local BdxVM, BossObj, BossFx, BossFight
if include then
	BdxVM, BossObj = include("kh2sora/core/bdxvm.lua"), include("kh2sora/core/bossobj.lua")
	BossFx, BossFight = include("kh2sora/core/bossfx.lua"), include("kh2sora/core/bossfight.lua")
else
	BdxVM, BossObj = require("kh2sora.core.bdxvm"), require("kh2sora.core.bossobj")
	BossFx, BossFight = require("kh2sora.core.bossfx"), require("kh2sora.core.bossfight")
end

local BossAlly = {}

-- a sequence of Sora's models (builder/gmod/slots.json) -> KH2's motion number: DATA P_EX100*.mset slot / 4. a300 = 151 .., k400 = 211 .. (only Limit
-- Form's file has those: the script's second table, form 3, is Limit's), m056 = 56 ..
local NUMBER = { idle = 0, walk = 1, run = 2, jump = 3, fall = 4, land = 5, bidle = 0, bwalk = 1, brun = 2, nwalk = 1, nrun = 2, hang = 7, climb = 8, item = 9,
	flinch_f = 10, flinch_f_low = 11, flinch_b = 12, flinch_b_low = 13, airflinch_f = 14, airflinch_b = 15, blow_f = 16, blow_f_land = 17, blow_b = 18,
	blow_b_land = 19, airrecover = 40, wall = 41, reflect = 42, airwall = 43, drivein = 52, entry = 53, guard = 173, hjump = 201, a160 = 202, qrun = 203, qrun_end = 204,
	glide = 205, glide_l = 206, glide_r = 207, hover = 208, roll = 209 }
local LOOPS = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [7] = true, [203] = true, [205] = true, [206] = true, [207] = true, [208] = true }
--   BossAlly.motion(seq, frame) -> number, frame, loops
function BossAlly.motion(seq, frame)
	seq = seq:gsub("_b%d+$", "")
	local n = NUMBER[seq]
	if not n then
		local k, v = seq:match("^([akm])(%d%d%d)$")
		v = tonumber(v)
		n = k == "a" and v >= 300 and v - 149 or k == "k" and v - 189 or k == "m" and v or 0
	end
	return n, frame or 0, LOOPS[n] or false
end

BossAlly.HANDS = { "light", "dark" }
BossAlly.HANDLE0 = 0x7D000000 -- (outside VM memory, as BossFight.FIGHTER0)
BossAlly.FX0, BossAlly.FX_STEP = 0x7C000000, 0x800000 -- their effect handles, apart from his
BossAlly.STEPS = 20000

-- the words of the teamwork blocks are his VM's
local function shared(run, own)
	local blocks = run.fight.tw_blocks
	local function other(a)
		for i = 1, #blocks do
			local b = blocks[i]
			if a >= b[1] and a <= b[2] then return true end
		end
		return false
	end
	return setmetatable(own, {
		__index = function(_, a) if other(a) then return run.vm.mem[a] end end,
		__newindex = function(t, a, v) if other(a) then run.vm.mem[a] = v else rawset(t, a, v) end end,
	})
end

function BossAlly.new(run, registry, log)
	local d = run.ally_def
	if not (d and d.hands) then return nil end
	local A = { run = run, def = d, hands = {}, by = {}, registry = registry, log = log or function() end, was = false }
	run.fight.tw_vm, run.fight.tw_blocks = run.vm, run.fight.tw_blocks or {}
	run.fight.ally_player = function() return BossAlly.player(A) end
	run.fight.ally_entry = d.entry
	return A
end

function BossAlly.obj(A, h) return A and A.by[h] or nil end

function BossAlly.appear(A, id)
	for k, hand in ipairs(BossAlly.HANDS) do
		local r = A.def.hands[hand]
		if r and r.id == id and not A.hands[hand] then
			local h = BossAlly.HANDLE0 + 16 * k
			local o = BossObj.new({ handle = h, motions = r.motions, motions_exact = true, fx = { el = r.el or {} } })
			o.fx0 = BossAlly.FX0 + BossAlly.FX_STEP * (k - 1)
			o.ally = hand
			A.by[h] = o
			local prog = BdxVM.load(r.ai)
			local ctx = { boss = o, world = A.run.world, fight = A.run.fight, ally = A }
			local vm = BdxVM.new(prog, A.registry.table(ctx), A.log)
			vm.count_coverage = false
			vm.mem = shared(A.run, vm.mem)
			o.vm = vm
			BdxVM.poke(vm, h + 4, h)
			BdxVM.poke(A.run.vm, h + 4, h)
			local e = { o = o, vm = vm, hand = hand }
			A.hands[hand] = e
			BdxVM.trigger(vm, 0, { h }, BossAlly.STEPS)
			return h
		end
	end
	return nil
end

function BossAlly.on(A)
	local mgr = BdxVM.peek(A.run.vm, BdxVM.WORK + A.def.word)
	return mgr ~= 0 and BdxVM.peek(A.run.vm, mgr + 64) ~= 0
end

function BossAlly.player(A)
	local fight, on = A.run.fight, BossAlly.on(A)
	if on and not A.was then
		A.owner = fight.captured and BossFight.id_of(fight, fight.captured) or A.owner
		A.log(("kh2sora: BOSS ally on for %s"):format(tostring(A.owner)))
	elseif A.was and not on then A.log("kh2sora: BOSS ally off") end
	A.was = on
	if A.owner then return BossFight.handle(fight, A.owner) end
	return BossFight.player(fight)
end

local function step(A, e)
	local o, vm = e.o, e.vm
	local n0, t0 = o.motion.n, o.motion.t
	BossObj.begin(o, 1, A.run.world)
	-- the sounds his motion names (KH2: EXE case 8); an event each, as his script's own
	local m = o.motion
	for _, r in ipairs(m.ft or {}) do
		if r[1] == 8 and r[3][2] and (m.n ~= n0 and r[2] <= m.t or m.n == n0 and r[2] > t0 and r[2] <= m.t) then
			BossObj.event(o, { "se", r[3][1] * 1000 + r[3][2], o.pos.x, o.pos.y, o.pos.z })
		end
	end
	local main = e.main
	if main and main.pc then
		if BdxVM.resume(vm, main, BossAlly.STEPS) == "done" then BdxVM.release(vm, main); e.main = nil end
	else
		e.main = BdxVM.trigger(vm, 1, {}, BossAlly.STEPS)
		if e.main and e.main.pc then BdxVM.own(vm, e.main) end
	end
	BossFx.age(o, 1)
end

function BossAlly.frame(A)
	local run = A.run
	BossAlly.player(A)
	if A.was and A.owner and not BossFight.alive(run.fight, A.owner) then -- ours: KH2's player cannot leave
		BdxVM.spawn(run.vm, A.def.off, {}, "ally_off")
	end
	for _, hand in ipairs(BossAlly.HANDS) do
		local e = A.hands[hand]
		if e then step(A, e) end
	end
end

-- the distance from a point to a segment
local function dist(a, b, x, y, z)
	local dx, dy, dz = b[1] - a[1], b[2] - a[2], b[3] - a[3]
	local l = dx * dx + dy * dy + dz * dz
	local k = l > 0 and ((x - a[1]) * dx + (y - a[2]) * dy + (z - a[3]) * dz) / l or 0
	k = k < 0 and 0 or k > 1 and 1 or k
	local px, py, pz = a[1] + dx * k, a[2] + dy * k, a[3] + dz * k
	return math.sqrt((x - px) ^ 2 + (y - py) ^ 2 + (z - pz) ^ 2), px, py, pz
end

function BossAlly.hits(A, balls)
	local run, out = A.run, {}
	local fight, atkp = run.fight, run.def_tables and run.def_tables.atkp or {}
	if run.dead or not balls then return out end
	for _, r in ipairs(BossFight.attacks_live(fight)) do
		local s = r.shape
		if r.owner_fighter and s and s.pos and (s.r or 0) > 0 and BossFight.alive(fight, r.owner_fighter) then
			r.age = (r.age or -1) + 1
			local row = atkp[r.atkp_row] or {}
			local gap = row.interval or 0
			if not r.hit_at or gap > 0 and r.age - r.hit_at >= gap then
				for i, b in ipairs(balls) do
					local d, px, py, pz = dist(s.pos, s.line and s.from or s.pos, b.x, b.y, b.z)
					if d <= s.r + b.r then
						r.hit_at = r.age
						local pax = A.by[r.pax]
						out[#out + 1] = { r = r, id = r.owner_fighter, row = r.atkp_row, sub = r.sub or 0, pos = { px, py, pz }, hand = pax and pax.ally or nil, ball = i }
						break
					end
				end
			end
		end
	end
	return out
end

return BossAlly
