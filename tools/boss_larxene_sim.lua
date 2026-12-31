-- Larxene's whole fights offline: her own script with all her bodies through core/bossrun.lua, from the start to the last blow. No KH2 content in here: the gen table is a file of a build.
--   luajit tools/boss_larxene_sim.lua <gen/boss_larxene.lua> <data|story> <fighters> <seed> [style]      (cwd = repo root)
-- style: press (default: most Merges are pressed) | never (nobody presses) | soft (no finisher on her last HP for 60 blows) | gone (who is held in Merge goes down or leaves, every second time) | both (all press at once, the same frame)
-- The fighters are made up, every number about them is ours (GUESS): they run to a body each, swing at it (a fifth blow is a finisher), guard, roll through or take her blows; of four or more
-- one goes down after a while and one leaves. TIME: a fight should last some two minutes. Out: one line of what was seen, a line for each thing that is wrong; exit code 1 then.
-- Wrong = a call that nobody answers, a limit of the script machine, HP counted twice, an act or a hold without end, one twin alone, nobody to be hit for long, no end of the fight.
package.path = "addon/kh2sora/lua/?.lua;addon/kh2sora/lua/?/init.lua;" .. package.path
local gen, mode, nf, seed, style = arg[1], arg[2], tonumber(arg[3]), tonumber(arg[4]), arg[5] or "press"
if not (seed and nf and (mode == "data" or mode == "story")) then io.stderr:write("boss_larxene_sim: <gen> <data|story> <fighters> <seed> [press|never|soft|gone|both]\n"); os.exit(2) end
local function core(n) return require("kh2sora.core." .. n) end
local BossGen, BossFight, BossObj, BossRun, Ring, BossKin, BossCmd, BossHits, BdxCall, BdxVM = core("bossgen"), core("bossfight"), core("bossobj"), core("bossrun"), core("ring"), core("bosskin"),
	core("bosscmd"), core("bosshits"), core("bdxcall"), core("bdxvm")
for _, g in ipairs({ "math", "obj", "battle", "world", "seph", "org", "mob" }) do core("bdxcall." .. g) end
local TRACE = os.getenv("GMODSORA_SIM_TRACE")
local def = assert(BossGen.def("larxene", assert(loadfile(gen))()))
local MERGE, TIME, MOST, HURT = 682, 6500, 120000, 40
local ACT_MOST, HOLD_MOST, LONE_MOST, HIDDEN_MOST = 1200, 330, 240, 900
local dice = seed * 7919 + 17
local function roll(n) dice = (dice * 16807) % 2147483647; return dice % n end
for _ = 1, 8 do roll(2) end

local weak = 0 -- blows on her last HP
local died, safe, safest, SAFE_MOST = "-", 0, 0, 1800
local wrong, wrongs, refused = {}, 0, "no"
local f = 0
local function bad(what) if not wrong[what] then wrong[what] = f; wrongs = wrongs + 1 end end
local ids, who = {}, {}
for i = 1, nf do ids[i] = i; who[i] = { x = 400 * math.sin(i * 2.1), z = 400 * math.cos(i * 2.1), cool = 0, hurt = 0, star = 0, n = 0 } end
local seen = { act = {}, row = {}, press = {}, body = {} }
local function count(t, k) t[k] = (t[k] or 0) + 1 end
local STOP = BossGen.stop("larxene", def.ring)
local run = BossRun.new({ bytes = def.bdx, def = def, mode = mode, level = 32, fighters = ids, rng = seed, registry = BdxCall, world = Ring.world({ x = 0, y = 0, z = 0, r = def.ring / 2.54, stop = STOP / 2.54 }),
	pos = function(id) return who[id].x, 0, who[id].z end, hurting = function(id) return who[id].hurt > 0 end, star = function(id) return who[id].star > 0 end,
	fighter_hp = function() return 60, 120 end,
	log = function(s)
		if TRACE then print(f, s) end
		if s == "ACT start weak_mode" then count(seen.act, "weak_mode") end
		if s:find("^BDX") and not s:find("^BDX guess") and not s:find("^BDX say") or s:find("^CALL.*%?") then bad(s) end
		if s:find("no more than") then refused = "yes" end -- (one helper less in that combo: several break-outs at once)
	end })
local K = run.kin
local function hp() return BdxVM.peek(run.vm, run.fight.sheet_addr), BdxVM.peek(run.vm, run.fight.sheet_addr + 4) end
local function put(p, x, z) local d = math.sqrt(x * x + z * z); if d > STOP then x, z = x / d * STOP, z / d * STOP end; p.x, p.z = x, z end
local function open(e) return e.begun and not BossObj.check_flag(e.o, 3) and not BossObj.check_flag(e.o, 5) end
local IDLE, waited = { [0] = true, [1] = true, [2] = true, [5] = true }, 0
local gone, held_n, ctx, peak, lone, hidden, long, holdt, offers, seconds = {}, 0, 0, 0, 0, 0, {}, {}, 0, 0
local function out(i, why) if not gone[i] then gone[i] = true; BossRun.out(run, i, why) end end
local _, max = hp()
local each = math.max(1, math.floor(max * 5 / (TIME / 28 * nf) / 9 * 2.2)) -- (a finisher counts five times; most swings meet nobody)

local lines, t0 = {}, os.clock()
while f < MOST and BossRun.state(run) == "on" do
	f = f + 1
	local bodies, holds = BossKin.list(K), BossRun.holds(run)
	if nf >= 4 and seed % 2 == 0 and f == 2500 then out(nf, "dead") end
	if nf >= 4 and seed % 2 == 0 and f == 4000 then out(nf - 1, "left") end
	if next(holds) then held_n = held_n + 1 end
	for i, p in ipairs(who) do
		p.cool, p.star, p.hurt = p.cool - 1, math.max(0, p.star - 1), math.max(0, p.hurt - 1)
		local h = holds[i]
		if h then
			if h.place then p.x, p.z = h.place.x, h.place.z end
			holdt[i] = (holdt[i] or 0) + 1
			if holdt[i] > HOLD_MOST then bad("held without end") end
			if h.slot == 252 and holdt[i] > 3 and (h.cam ~= "00" or not h.place or h.place.x ^ 2 + h.place.z ^ 2 > 1) then bad("Merge without its camera, or not in the middle") end
			if h.slot == 252 and holdt[i] > 3 and holdt[i] < 300 and #bodies ~= 2 then bad("Merge with " .. #bodies .. " bodies") end
			if style == "gone" and nf > 1 and h.slot == 252 and holdt[i] == 120 then seconds = seconds + 1; local left = 0; for k = 1, nf do left = left + (gone[k] and 0 or 1) end; if seconds % 2 == 1 and left > 1 then out(i, roll(2) == 0 and "dead" or "left") end end
		else
			holdt[i] = nil
			if not gone[i] and p.hurt == 0 then
				local e
				for k = 0, #bodies - 1 do local q = bodies[(i + math.floor(f / 400) + k) % #bodies + 1]; if open(q) then e = q; break end end
				if e and not (style == "never" and seed % 2 == 1 and f % 1500 < 600) then -- (now and then nobody strikes)
					local o = e.o
					local dx, dz = o.pos.x + 120 * math.sin(i) - p.x, o.pos.z + 120 * math.cos(i) - p.z
					local d = math.sqrt(dx * dx + dz * dz)
					if d > 8 then put(p, p.x + dx / d * 8, p.z + dz / d * 8) end
					if p.cool <= 0 and math.sqrt((p.x - o.pos.x) ^ 2 + (p.z - o.pos.z) ^ 2) < 230 and math.abs(o.pos.y) < 260 and f > 200 then
						p.n = p.n + 1
						local last, was = p.n % 5 == 0, hp()
						if was <= 1 then weak = weak + 1 end
						if style == "soft" and (was < max * 0.1 and weak < 60) then last = false end
						local dmg = math.ceil(each * (last and 5 or 1) * BossFight.peek8(run.vm, run.fight.sheet_addr + 0x1AE) / 100) -- (her rate for everything: 0 in the join and in Raigou)
						local ok, spared = BossRun.hit_boss(run, i, dmg, last and 20 or 10, last and 7 or 3, { h = e.h, kills = last, arg = roll(3), ks1 = last and 30 or 10, ks2 = last and 20 or 0 })
						local now = hp()
						if ok and not spared and now ~= math.max(0, was - dmg) and now ~= 1 then bad(("HP %d - %d = %d"):format(was, dmg, now)) end
						if run.dead and ok then
							died = #BossKin.list(K) .. " of " .. #bodies .. " twin " .. tostring(o.unit_args[1] or 0)
							if run.boss ~= o or o.act ~= "dead" or #BossKin.list(K) ~= 1 or #bodies < 1 then bad("the struck one does not die alone") end
						end
						if ok then count(seen.body, o.unit_args[1] or 0) end
						p.cool = last and 100 + roll(200) or 24
					end
				end
			end
		end
	end
	-- Merge
	local now = {}
	for i in ipairs(who) do
		if not gone[i] and not run.dead and BossCmd.view(run.fight, i) == MERGE then
			offers = offers + 1
			if style == "both" or style ~= "never" and roll(5) == 0 then now[#now + 1] = i end
		end
	end
	for _, i in ipairs(now) do local ok, why = BossRun.press(run, i, MERGE, 0); count(seen.press, ok and "ok" or tostring(why)) end

	BossRun.begin_tick(run); BossRun.frame(run)
	for _, h in ipairs(BossRun.hits(run)) do
		local p, r = who[h.id], roll(8)
		count(seen.row, h.row)
		if r < 3 then p.star = r < 2 and 80 or 20 end
		if r < 2 then BossRun.report_block(run, h.r, h.id, h, "window") elseif r == 2 then BossRun.report_block(run, h.r, h.id, h, "invuln")
		else BossRun.let_go(run, h.id); BossRun.report_hit(run, h.r, h.id, h); p.hurt = HURT end
	end
	BossRun.end_frame(run)

	-- what may be wrong
	safe = BossFight.peek8(run.vm, run.fight.sheet_addr + 0x1AE) == 0 and safe + 1 or 0
	safest = math.max(safest, safe)
	if safe > SAFE_MOST then bad("nothing hurts her any more") end
	local l = BossKin.list(K)
	peak = math.max(peak, #l)
	local any, twins = false, 0
	for _, e in ipairs(l) do
		local o, a = e.o, e.o.unit_args[1] or 0
		any = any or open(e)
		if a == 20 or a == 30 then twins = twins + 1 end
		local q = long[e.h]
		if not q or q.th ~= o.act_th then
			q = { th = o.act_th, n = 0 }; long[e.h] = q
			if o.act then count(seen.act, o.act) end
		end
		q.n = q.n + 1
		q.go = #l > 1 and q.go or (q.go or 0) + 1
		-- (one who has called the other to a common act waits for her, unseen, as long as she is being struck: DATA her script L13096, no limit. So: only while the other stands about)
		local wait = o.act and o.act:find("_start$") and o.act ~= "battle_start"
		if wait and #l > 1 then
			local busy = false
			for _, x in ipairs(l) do if x.h ~= e.h and (x.o.act or not IDLE[x.o.motion.slot]) then busy = true end end
			q.idle = busy and 0 or (q.idle or 0) + 1
			if q.idle > 120 then bad("waits for nothing: " .. o.act) end
			waited = math.max(waited, q.n)
		elseif q.th and q.go > ACT_MOST and o.act ~= "battle_start" and not run.dead then bad("act without end: " .. tostring(o.act)) end
	end
	for _, V in ipairs(K.bodies) do ctx = math.max(ctx, BdxVM.live(V.vm)) end
	lone = #l == 1 and twins == 1 and not run.dead and lone + 1 or 0
	if lone > LONE_MOST then bad("one twin alone") end
	hidden = any and 0 or hidden + 1
	if hidden > HIDDEN_MOST and not run.dead then bad("nobody to be hit") end
	if next(BossRun.holds(run)) and BossRun.state(run) ~= "on" then bad("held after the end") end
	if TRACE then
		local q = {}
		for _, e in ipairs(l) do q[#q + 1] = (e.lead and "*" or "") .. e.h % 65536 / 16 .. ":" .. (e.o.unit_args[1] or 0) .. "/" .. tostring(e.o.act) .. ">" .. tostring(BossKin.view(K, e.h).fight.pick) end
		q = table.concat(q, "  "); if q ~= lines.was then lines.was = q; print(f, hp(), q) end
	end
end
local ended = BossRun.state(run)
if ended ~= "won" then bad("no end: " .. ended .. " HP " .. hp()) end
for _, c in ipairs(BdxCall.missing(run.prog)) do bad("nobody answers " .. c) end
local function show(t) local l = {}; for k, v in pairs(t) do l[#l + 1] = tostring(k) .. "=" .. v end; table.sort(l); return table.concat(l, " ") end
print(("%s fighters %d seed %d %s: %s after %d s, HP %d, bodies %d, made %d, refused %s, contexts %d, held %d, offered %d, waited %d, left at her death %s, unhurt %d, %.2f ms | pressed %s | acts %s | rows %s | hit %s"):format(mode, nf, seed, style, ended, f / 60, max, peak, K.n, refused, ctx,
	held_n, offers, waited, died, safest, (os.clock() - t0) * 1000 / f, show(seen.press), show(seen.act), show(seen.row), show(seen.body)))
for k, at in pairs(wrong) do print("WRONG at " .. at .. ": " .. k) end
os.exit(wrongs > 0 and 1 or 0)
