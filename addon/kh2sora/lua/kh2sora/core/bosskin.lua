-- More objects of a boss's fight with a script of their own (four members plan, B4): Larxene's other bodies, Saix's claymore, the arms Xigbar throws away. Server only, pure.
-- Under GMod: include("kh2sora/core/bosskin.lua"); LuaJIT: require. Only a boss with def.kin has any of this; every other run is a plain table as before.
-- KH2: each is an object like the first, with its script's memory, threads, acts, motion, karma and target for itself, and all stand in one list. Here each body is a view of the
-- run (V) and of its fight (V.fight): what is a body's own (OWN_RUN, OWN_FIGHT) is the view's, everything else is the one run's, read and written through. So core/bossrun.lua's
-- functions do for a V what they do for a run. The run itself answers for the body that leads: who only knows run.boss, run.vm, run.fight.karma .. goes on working.
--   def.kin = { [objentry id] = { name, ai = .bdx, motions, motion_sets, captures, reactions, fx, el, btl_bits, target_height, sheet = "shared" | "own", part, max, unit_args } }
--       with = true: an act that one body calls the others to is about one player, the caller's target, for all who answer (Larxene's five-body dash is laid out round "the player"; KH2 has one),
--           and so is what a new body does first: about its maker's. V.fight.team = { id } | nil, until that act and what is queued after it are over, or a hit begins another one
--       without motions (without ai) = the boss's own (his script). sheet: "shared" = a full body: one HP for all (2,95), may lead. "own": never leads; its HP 0 ends nothing
--       max = how many of its kind stand at once, the first body counted; no more than that: sysobj_appear answers 0 (one log line). def.entry, def.part: the first body's
--   BossKin.new(run, registry, log, api) -> K       by BossRun.new, before the first line of his script. api = what of core/bossrun.lua it needs (that file includes this one)
--   BossKin.appear(K, id, by) -> handle | nil       sysobj_appear (by = whose script asks). There at once for every search; its script begins with its first update (EXE), when its maker has
--                                                   set its unit arguments
--   BossKin.obj(K, h) -> BossObj | nil      BossKin.view(K, h) -> V | nil (nil h: the one that leads)      nil: gone, or leaving
--   BossKin.list(K) -> { { h, name, o, full, lead, begun } .. }     those that are there, the oldest first. begun = false: made in this frame, no motion yet: not to be drawn or hit
--   BossKin.leave(K, h)          gone at once: its act ends, its thread, the windows of its motion; whom it held is free. What else it has started goes on (EXE ends the
--       object's own thread and act alone) and is no more when its threads are over (K.ghosts), GHOST frames at most. It led: the oldest full one left leads now
--   BossKin.of(run, r) -> V      whose script made attack r
--   BossKin.hear(K), begin(K, V), sweep(K)      parts of a frame (core/bossrun.lua frame)
--   BossKin.frame(K)             the end of a frame: who left goes; K.evs = { { h =, evs =, V = } .. } the events of all but the one that leads
--                                def.kin_frame(K) -> { h, .. } | nil: his own word on it, once a frame; those leave (core/boss_larxene.lua)
--   BossKin.take(K) -> evs       K.evs, and none are left: what the glue sends. After every frame, and once more when the fight is over: the last ones of those that vanish
--   BossKin.died(K, V)           the last HP: the struck one leads and is seen dying, the others vanish (DATA B_EX400.bdx act dead: 6,69 larxene_dead). Their last events
--                                (the ends of their effects) join K.evs: no frame comes after it
-- In V: tag (its attacks' keys), full, begun (its script has), captures, reactions.
local BdxVM, BossObj, BossFx, BossFight, Rehit
if include then
	BdxVM, BossObj = include("kh2sora/core/bdxvm.lua"), include("kh2sora/core/bossobj.lua")
	BossFx, BossFight = include("kh2sora/core/bossfx.lua"), include("kh2sora/core/bossfight.lua")
	Rehit = include("kh2sora/core/rehit.lua")
else
	BdxVM, BossObj = require("kh2sora.core.bdxvm"), require("kh2sora.core.bossobj")
	BossFx, BossFight = require("kh2sora.core.bossfx"), require("kh2sora.core.bossfight")
	Rehit = require("kh2sora.core.rehit")
end

local BossKin = {}

BossKin.HANDLE0 = 0x7F000000 -- (outside VM memory, as BossFight.FIGHTER0); a handle is never given twice
BossKin.FX0, BossKin.FX_STEP, BossKin.FX_SLOTS = 0x70000000, 0x100000, 128 -- effect handles, a range for each body
BossKin.SHEETS, BossKin.SHEET_SLOTS = BdxVM.SHARED + 0xF0000, 100 -- the sheets lie in the memory all scripts of the fight share; place 0 = the one for all
BossKin.GHOST = 600 -- GFR (ours, GUESS): the longest that something goes on after its body has left
BossKin.MAX = 6 -- of a kind when def.kin names no number (ours; KH2 has none): B_EX400.bdx waits until one is left, then makes four, and a helper copy may still be there (offline runs of it: 5, once 6)

local shout -- (below)
local function set(...) local s = {}; for _, k in ipairs({ ... }) do s[k] = true end return s end
local OWN_RUN = set("boss", "fight", "vm", "main", "ctx", "prog", "mw", "dmg", "stands", "cbrec", "cbn", "party", "reactions", "captures", "rc_bone",
	"tag", "full", "begun", "h", "heard", "name_of", "id_of", "age")
local OWN_FIGHT = set("boss", "vm", "karma", "karma_limit", "breakout_by", "last_hitter", "pick", "pick_now", "pick_th", "need_pick", "pick_breakout", "face", "used", "took", "sheet_at", "team", "team_on") -- (took: whom it captured last, core/bdxcall/obj.lua 1,29)
local ALONE_RUN, ALONE_FIGHT = { "dead", "dead_act" }, { "sheet_addr", "sheet_row", "hp_zero", "finisher" } -- one with a sheet of its own has these for itself too

local function view(whole, own, more)
	if more then
		local all = {}
		for k in pairs(own) do all[k] = true end
		for _, k in ipairs(more) do all[k] = true end
		own = all
	end
	return setmetatable({}, {
		__index = function(_, k) if own[k] then return nil end return whole[k] end,
		__newindex = function(t, k, v) if own[k] then rawset(t, k, v) else whole[k] = v end end,
	})
end
-- the run (its fight) itself: a body's own things are those of the one that leads
local function leads(whole, own, of)
	return setmetatable(whole, {
		__index = function(_, k) if own[k] then return of()[k] end end,
		__newindex = function(t, k, v) if own[k] then of()[k] = v else rawset(t, k, v) end end,
	})
end

local function blank_fight(f, o)
	f.boss, f.karma, f.karma_limit, f.need_pick, f.pick_breakout = o, 0, BossFight.KARMA_LIMIT, false, false
end

-- the calls of V's script: the run's, and what is this body's own
local function own_ctx(K, V)
	local base = K.ctx
	local c = { boss = V.boss, fight = V.fight, world = base.world, body = V.h, struck = {} }
	c.cmd_top = function(ids, h) K.api.cmd_top(V, ids, h) end
	c.cmd = function(...) K.api.cmd(V, ...) end
	c.holding = function() return K.api.held(V) end
	c.started = function(th, entry, arg, by) K.api.started(V.party, th, entry, arg, by) end
	c.bodies = function() return BossKin.newest(K) end
	c.captures_of = function(h) local v = BossKin.view(K, h); if v then return v.captures, v.full == false end end -- (.., one with a sheet of its own)
	c.same_part = function(o) -- the living with its objentry word +0x4C (6,69 larxene_dead)
		local out = {}
		for _, q in ipairs(BossKin.newest(K)) do if q.part == o.part then out[#out + 1] = q end end
		return out
	end
	c.shout = function(o, act, spread) shout(K, o.handle, act, spread) end
	return setmetatable(c, { __index = base })
end

-- every script knows every body: an object is its own record (core/bossrun.lua)
local function meet(K, V)
	for _, v in ipairs(K.bodies) do
		BdxVM.poke(v.vm, V.h + 4, V.h)
		BdxVM.poke(V.vm, v.h + 4, v.h)
	end
	for _, id in ipairs(K.run.fight.ids) do local h = BossFight.handle(K.run.fight, id); BdxVM.poke(V.vm, h + 4, h) end
	BdxVM.poke(V.vm, K.api.AIM, V.h)
end

local function join(K, V, id, d)
	V.name_of, V.id_of = d.name or K.run.name, id
	V.boss.entry, V.boss.part = id, d.part or id == K.api.def.entry and K.api.def.part or nil
	V.vm.shared, V.vm.bdx_team = K.team.words, K.team
	K.bodies[#K.bodies + 1], K.by[V.h], K.objs[V.h] = V, V, V.boss
	meet(K, V)
end

function BossKin.new(run, registry, log, api)
	local rows = api.def.kin
	if not rows then return nil end
	local fight, boss = run.fight, run.boss
	local K = { run = run, rows = rows, registry = registry, log = log or function() end, api = api, ctx = run.ctx, n = 0, sheets = 0, progs = { [api.def.bdx or 0] = run.prog }, said = {}, calls = {},
		bodies = {}, by = {}, objs = {}, ghosts = {}, evs = {}, team = { words = {}, blocks = {}, top = BdxVM.SHARED } }
	local V, F = view(run, OWN_RUN), view(fight, OWN_FIGHT)
	for k in pairs(OWN_RUN) do V[k] = rawget(run, k); run[k] = nil end
	for k in pairs(OWN_FIGHT) do F[k] = rawget(fight, k); fight[k] = nil end
	V.fight, V.h, V.tag, V.full, V.begun = F, boss.handle, "", true, true
	F.sheet_at, F.vm = BossKin.SHEETS, V.vm
	K.lead = V
	leads(run, OWN_RUN, function() return K.lead end)
	leads(fight, OWN_FIGHT, function() return K.lead.fight end)
	fight.whole, fight.ally_objs = fight, K.objs -- (ally_objs: whose effect a handle is, core/bdxcall/world.lua)
	-- his script has its calls already (they keep this very table)
	local c = own_ctx(K, V)
	for k, v in pairs(c) do K.ctx[k] = v end
	local main = rows[api.def.entry] or {}
	join(K, V, api.def.entry, main)
	local world, w0 = run.world, {}
	w0.appear, w0.part = world.appear, world.part_obj
	world.appear = function(id, th, by) return BossKin.appear(K, id, by) or w0.appear and w0.appear(id, th) or 0 end
	world.part_obj = function(n)
		for _, o in ipairs(BossKin.newest(K)) do if o.part == n then return o.handle end end
		return w0.part and w0.part(n) or 0
	end
	return K
end

-- the living, in the engine's order: a new object stands before the others of its kind (EXE)
function BossKin.newest(K)
	local out = {}
	for i = #K.bodies, 1, -1 do local o = K.bodies[i].boss; if not o.left then out[#out + 1] = o end end
	return out
end

local function living(K, id)
	local n = 0
	for _, V in ipairs(K.bodies) do if V.id_of == id and not V.boss.left then n = n + 1 end end
	return n
end

-- the one that body h is about now, for those it calls or makes
local function team_of(K, V)
	local row = V and K.rows[V.id_of]
	return row and row.with and { id = BossFight.pick_target(V.fight, V.fight.now) } or nil
end
function BossKin.appear(K, id, by)
	local d, run = K.rows[id], K.run
	if not d or run.dead then return nil end
	if living(K, id) >= (d.max or BossKin.MAX) then
		if not K.said[id] then K.said[id] = true; K.log(("kh2sora: BOSS no more than %d of object %d"):format(d.max or BossKin.MAX, id)) end
		return nil
	end
	local def, own = K.api.def, d.motions ~= nil
	local src = own and d or def
	local n = K.n + 1
	K.n = n
	local args = { [2] = run.fight.data and 1 or 0 } -- (as the first body's)
	for k, v in pairs(d.unit_args or {}) do args[k] = v end
	local o = BossObj.new({ handle = BossKin.HANDLE0 + 16 * n, unit_args = args, motions = src.motions, default_len = src.default_len, motion_sets = src.motion_sets or {}, motions_exact = def.motions_exact,
		target_height = src.target_height, pos = { 0, 0, 0 }, dir = math.pi, -- EXE: the middle of the room, facing pi
		groups0 = src.groups0, btl_bits = src.btl_bits, patn = def.patn, patn_order = def.patn_order, fx = d.fx or d.el and { el = d.el } or def.fx, guards = src.guards, lands = true,
		parts = (d.scaleparts or not own and def.scaleparts or {}).parts })
	o.fx0 = BossKin.FX0 + BossKin.FX_STEP * (n % BossKin.FX_SLOTS)
	o.closed = run.leaving or nil
	local full = d.sheet ~= "own"
	local V, F = view(run, OWN_RUN, not full and ALONE_RUN), view(run.fight, OWN_FIGHT, not full and ALONE_FIGHT)
	blank_fight(F, o)
	F.sheet_at = BossKin.SHEETS
	F.team = d.with and team_of(K, K.by[by]) or nil
	if not full then
		K.sheets = K.sheets % (BossKin.SHEET_SLOTS - 1) + 1
		F.sheet_at, F.hp_zero = BossKin.SHEETS + 0x280 * K.sheets, false
	end
	local ai = d.ai or def.bdx
	K.progs[ai] = K.progs[ai] or BdxVM.load(ai)
	V.boss, V.fight, V.h, V.tag, V.full, V.begun = o, F, o.handle, "b" .. n .. ":", full, false
	V.prog, V.dmg, V.party = K.progs[ai], { live = {}, free = {}, n = 0 }, K.api.party(d.ai and (d.each or {}) or def.each)
	V.captures, V.reactions = own and (d.captures or {}) or def.captures or {}, own and (d.reactions or {}) or def.reactions or {}
	if own and not d.twins then
		d.twins = true
		for i, r in ipairs(V.reactions) do r.n = i end -- (BossRun.prompt_at)
		for _, c in pairs(d.captures or {}) do local t = Rehit.twins(c.blade or {}); for i, w in ipairs(c.blade or {}) do w.twin = t[i] end end
	end
	V.ctx = own_ctx(K, V)
	local vm = BdxVM.new(V.prog, (K.registry.lazy or K.registry.table)(V.ctx), K.log, def.max_ctx)
	vm.count_coverage, vm.budget = false, K.lead.vm.budget and K.api.STEPS or nil
	V.vm, F.vm = vm, vm
	join(K, V, id, d)
	K.api.wire(V)
	return o.handle
end

function BossKin.view(K, h)
	local V = h == nil and K.lead or K.by[h]
	if V and not V.boss.left then return V end
end
function BossKin.obj(K, h) local V = K and K.by[h]; return V and not V.boss.left and V.boss or nil end
function BossKin.of(run, r)
	local K = run.kin
	if not (K and r and r.body) then return run end
	if K.by[r.body] then return K.by[r.body] end
	for _, V in ipairs(K.ghosts) do if V.h == r.body then return V end end
	return run
end
-- whose offer a key is (core/bossrun.lua cmd_key begins with the body's tag) -> V | nil: gone (left: or one that has left and still has something running)
function BossKin.by_key(K, key, left)
	local tag = tostring(key or ""):match("^b%d+:") or ""
	for _, V in ipairs(K.bodies) do if V.tag == tag and not V.boss.left then return V end end
	for _, V in ipairs(left and K.ghosts or {}) do if V.tag == tag then return V end end
end
function BossKin.list(K)
	local out = {}
	for _, V in ipairs(K.bodies) do
		if not V.boss.left then out[#out + 1] = { h = V.h, name = V.name_of, o = V.boss, full = V.full, lead = V == K.lead, begun = V.begun } end
	end
	return out
end

-- A call to all (obj_act_shout; EXE, 64 places, more are lost), delivered in the next frame before the objects' updates (EXE): each body whose act table has
-- that act, the caller too, runs the row's answer (act_table_add's argument 10, EXE) with its own record and the caller's; at once, or after random x spread frames
-- (one wait each: a later call takes its place, obj+0x4C0). The act itself is not started
local PLACES = 64
function shout(K, from, act, spread)
	if #K.calls < PLACES then K.calls[#K.calls + 1] = { from, act, spread, team_of(K, K.by[from]) } end
end
local function answer(V, act, from, team)
	local o = V.boss
	local was = o.act_th
	local row = V.begun and not o.left and o.acts[act]
	local entry = row and row.args and row.args[5] or 0
	if entry ~= 0 then BossObj.call(o, entry, "act_call " .. act, { o.script_obj, from }) end
	if team and o.act_th ~= was and o.act_th then V.fight.team, V.fight.team_on = team, nil end
end
function BossKin.hear(K)
	local calls = K.calls
	if not calls[1] then return end
	K.calls = {}
	for _, c in ipairs(calls) do
		for i = #K.bodies, 1, -1 do
			local V = K.bodies[i]
			if c[3] > 0 then
				local vm = V.vm
				V.heard = { act = c[2], from = c[1], team = c[4], t = BdxVM.b2f(vm.calls[0][17](vm, { BdxVM.f2b(c[3]) }, {})[1]) } -- (his script's dice, as KH2's)
			else answer(V, c[2], c[1], c[4]) end
		end
	end
end
-- the beginning of its update: its first (EXE): OBJ_INIT, its main thread comes after; a call it waited to answer (EXE)
function BossKin.begin(K, V)
	if not V.begun then
		V.begun = true
		BdxVM.trigger(V.vm, 0, { V.h }, K.api.INIT)
	end
	local w = V.heard
	if w then
		w.t = w.t - 1
		if w.t <= 0 then V.heard = nil; answer(V, w.act, w.from, w.team) end
	end
end

local function release(K, V)
	local run = K.run
	for h, p in pairs(run.proxies) do
		if p.capture and p.held_by == V.h then K.api.let_go(run, BossFight.id_of(run.fight, h)) end
	end
	for _, r in pairs(run.fight.attacks) do
		if r.body == V.h and r.motion and r.flags % 0x1000 < 0x800 then r.flags = r.flags + 0x800 end
	end
end
-- nothing of it is left: the attacks that hung on its threads, its effects that never end by themselves
local function over(K, V)
	for _, r in pairs(K.run.fight.attacks) do if r.body == V.h and r.flags % 0x1000 < 0x800 then r.flags = r.flags + 0x800 end end
	local o = V.boss
	for h, r in pairs(o.fx or {}) do
		if r.row and r.row.loop and not r.ended then BossFx.loop_end(r); BossObj.event(o, { "fx_loop_end_kill", h, handle = h, id = r.id }) end
	end
	K.objs[V.h] = nil
end

function BossKin.leave(K, h, ends)
	local V = K.by[h]
	if not V then return end
	local o, n = V.boss, 0
	if not o.left then BossObj.fade(o, 0, 0); o.left = true end
	o.closed, o.act_queue = true, {} -- (its on_end starts no other)
	if o.act_th then BossObj.end_act(o) end -- EXE
	if V.main and V.main.pc then BdxVM.kill(V.vm, V.main) end
	V.main = nil
	release(K, V)
	K.by[h] = nil
	for i, v in ipairs(K.bodies) do if v == V then n = i end end
	table.remove(K.bodies, n)
	if V == K.lead then
		for _, v in ipairs(K.bodies) do
			if v.full and not v.boss.left then
				K.lead = v
				K.log(("kh2sora: BOSS body %d leads"):format(v.h))
				break
			end
		end
	end
	if ends then over(K, V) else V.age, K.ghosts[#K.ghosts + 1] = 0, V end
end

local function take(K, V)
	local evs = BossObj.drain(V.boss)
	if evs[1] then K.evs[#K.evs + 1] = { h = V.h, evs = evs, V = V } end
end
function BossKin.take(K)
	local evs = K.evs
	K.evs = {}
	return evs
end

function BossKin.died(K, V)
	if not V.full then return end
	K.lead = V
	local rest = {}
	for _, v in ipairs(K.bodies) do if v ~= V then rest[#rest + 1] = v end end
	for _, v in ipairs(rest) do BossKin.leave(K, v.h, true); take(K, v) end
	for _, g in ipairs(K.ghosts) do over(K, g); take(K, g) end
	K.ghosts, K.calls = {}, {}
end

function BossKin.sweep(K) -- who left in this frame
	local gone = {}
	for _, V in ipairs(K.bodies) do if V.boss.left then gone[#gone + 1] = V.h end end
	for _, h in ipairs(gone) do BossKin.leave(K, h) end
end
function BossKin.frame(K)
	BossKin.sweep(K)
	for _, h in ipairs(K.api.def.kin_frame and K.api.def.kin_frame(K) or {}) do BossKin.leave(K, h) end
	K.evs = {}
	for _, V in ipairs(K.bodies) do
		local f = V.fight
		if f.team then
			if BossObj.act_exec(V.boss) then f.team_on = true elseif f.team_on then f.team, f.team_on = nil, nil end
		end
	end
	for _, V in ipairs(K.bodies) do if V ~= K.lead then take(K, V) end end -- (his: BossRun.frame answers those)
	for i = #K.ghosts, 1, -1 do
		local V = K.ghosts[i]
		V.age = V.age + 1
		BossFx.age(V.boss, 1)
		if BdxVM.live(V.vm) == 0 or V.age > BossKin.GHOST then over(K, V); table.remove(K.ghosts, i) end
		take(K, V)
	end
end

return BossKin
