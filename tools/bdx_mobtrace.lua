-- An ordinary enemy's life, offline, written down frame by frame (tools/boss_trace.lua is the bosses'): the guard for changes that must leave it alone, and the check
-- that a new kind's own script runs. The same code, files, seed, fighters and frames give the same bytes. The enemy is core/mobrun.lua's, on a flat floor without a map.
--   luajit tools/bdx_mobtrace.lua <name> <gen/boss_<name>.lua | kit.lua> <seed> <fighters> <frames> <out | -> [level]      (cwd = repo root)
-- kit.lua, for a kind without a built gen: returns { sheet, bdx = path, gen = path (its motions), tables = path, captures = path | nil, rows = path (builder/gmod/bossdata.py atkp_rows) | nil }.
--   Such a kind has no baked bones: each attack window gets one ball ahead of it (GUESS: for the script's way only, not for its reach).
-- The fighters are made up (ours, GUESS): they walk round it at changing distances, swing now and then, press what is offered, are hurt or guard.
-- One line a frame: slot, time, place, facing, act, HP | its attacks | hits | hits on it | offers and presses | who is held | events | what the script machine complained of.
-- stdout: how it ended, acts, motions, rows, presses, events, calls nobody answers, complaints. All of it is KH2-derived: never in git.
package.path = "addon/kh2sora/lua/?.lua;addon/kh2sora/lua/?/init.lua;" .. package.path
local function core(n) return require("kh2sora.core." .. n) end
local BdxCall, BdxVM = core("bdxcall"), core("bdxvm")
for _, g in ipairs({ "math", "obj", "battle", "world", "seph", "org", "xigbar", "mob" }) do core("bdxcall." .. g) end
local BossRun, BossFight, BossCmd, MobRun, MobGen, MobWorld = core("bossrun"), core("bossfight"), core("bosscmd"), core("mobrun"), core("mobgen"), core("mobworld")
local name, file, seed, nf, frames, out, level = arg[1], arg[2], tonumber(arg[3]), tonumber(arg[4]), tonumber(arg[5]), arg[6], tonumber(arg[7] or 20)
if not (out and seed and nf and frames) then io.stderr:write("bdx_mobtrace: <name> <gen | kit> <seed> <fighters> <frames> <out | -> [level]\n"); os.exit(2) end

local t = assert(loadfile(file))()
local def
if t.bdx then
	local f = assert(io.open(t.bdx, "rb")); local bytes = f:read("*a"); f:close()
	local gen, tb = dofile(t.gen), dofile(t.tables)
	local cap = t.captures and dofile(t.captures) or {}
	for _, m in pairs(gen.motions) do
		if not m.hits then
			m.hits = {}
			for _, r in ipairs(m.rg or {}) do
				if r[1] == 10 and r[4] and r[4][2] then
					m.hits[#m.hits + 1] = { atkp = r[4][1], group = r[4][2], n = -1, start = r[2], stop = r[3], shapes = { { kind = 0, r = 100, at = { 0, 60, 90 } } } }
				end
			end
		end
	end
	local atk = {}
	if t.rows then atk = dofile(t.rows) end
	def = { name = name, bdx = bytes, tables = { enmp = tb.enmp, lv = tb.lv, atkp = atk, cmd = {} }, motions = gen.motions, motion_sets = gen.motion_sets or {}, missing_slots = {},
		motions_exact = true, captures = cap.captures or {}, reactions = cap.reactions or {}, groups0 = 129, btl_bits = 2, patn = {}, patn_order = {}, hurt = {}, fx = { el = {} } }
	local cmds = {}
	for _, r in ipairs(def.reactions) do if r.cmd then cmds[r.cmd] = true end end
	for id in pairs(t.cmds or {}) do cmds[id] = true end
	MobGen.adopt(name, def, MobGen.ROWS[name] or { label = name, sheet = t.sheet, cost = 10, cmds = cmds, fly = t.fly })
else def = assert(MobGen.def(name, t)) end

local dice = seed * 7919 + 17
local function roll(n) dice = (dice * 16807) % 2147483647; return dice % n end
for _ = 1, 8 do roll(2) end
local ids, who, said, seen = {}, {}, {}, { act = {}, slot = {}, row = {}, press = {}, ev = {}, say = {} }
local function count(k, v) seen[k][v] = (seen[k][v] or 0) + 1 end
for i = 1, nf do ids[i] = i; who[i] = { x = 400 * math.sin(i * 2.1), y = 0, z = 400 * math.cos(i * 2.1), yaw = 0, hurt = 0, star = 0, cool = 0 } end
local mob = MobRun.new({ def = def, level = level, ids = ids, rng = seed, registry = BdxCall, world = (MobWorld.new({ x = 0, y = 0, z = 0 })),
	pos = function(i) local p = who[i]; return p.x, p.y, p.z end, face = function(i) return who[i].yaw end,
	hurting = function(i) return who[i].hurt > 0 end, star = function(i) return who[i].star > 0 end,
	log = function(l)
		if (l:find("^BDX") or l:find("^CALL")) and not l:find("^BDX guess") then said[#said + 1] = l; count("say", (l:gsub("%d+", "#"):sub(1, 90))) end
	end })
local run, o = mob.run, mob.run.boss

local function num(v) return ("%.9g"):format(v + 0) end
local function text(v)
	if type(v) == "number" then return num(v) end
	if type(v) ~= "table" then return tostring(v) end
	local ks, l = {}, {}
	for k in pairs(v) do ks[#ks + 1] = k end
	table.sort(ks, function(a, b) if type(a) == type(b) then return a < b end return type(a) == "number" end)
	for _, k in ipairs(ks) do l[#l + 1] = (type(k) == "string" and k .. "=" or "") .. text(v[k]) end
	return "(" .. table.concat(l, " ") .. ")"
end
local function counts(k)
	local l = {}
	for v, n in pairs(seen[k]) do l[#l + 1] = tostring(v) .. "=" .. n end
	table.sort(l)
	return table.concat(l, " ")
end

local REACT = { { 3, 100, 0 }, { 4, 30, 40 }, { 1, 0, 0 }, { 3, 10, 0 }, { 5, 100, 100 }, { 11, 10, 10 }, { 7, 0, 0 } } -- reaction, knock, up: made up, one of each kind
local lines, nhit, see = {}, 0, {}
for f = 1, frames do
	local holds = BossRun.holds(run)
	for i, p in ipairs(who) do
		p.hurt, p.star, p.cool = math.max(0, p.hurt - 1), math.max(0, p.star - 1), p.cool - 1
		local h = holds[i]
		if h then if h.place then p.x, p.z, p.yaw = h.place.x, h.place.z, h.place.yaw end
		else
			local a, r = i * 2.1 + f / 400, 330 + 280 * math.sin(f / 170 + i * 1.3)
			local dx, dz = o.pos.x + r * math.sin(a) - p.x, o.pos.z + r * math.cos(a) - p.z
			local d = math.sqrt(dx * dx + dz * dz)
			if d > 8 and p.hurt == 0 then p.x, p.z = p.x + dx / d * 8, p.z + dz / d * 8 end
			p.yaw = math.atan2(o.pos.x - p.x, o.pos.z - p.z)
		end
	end
	local events, atk, hits, own, off = MobRun.frame(mob), {}, {}, {}, {}
	for _, e in ipairs(events) do count("ev", tostring(e[1])) end
	for _, r in ipairs(BossFight.attacks_live(run.fight)) do
		for _, s in ipairs(r.motion and r.shapes or { r.shape }) do
			if s.pos then atk[#atk + 1] = tostring(r.atkp_row) .. ":" .. num(s.r or 0) .. "/" .. num(s.h or s.r2 or 0) .. ":" .. num(s.pos[1] or s.pos.x) .. "," .. num(s.pos[2] or s.pos.y) .. "," .. num(s.pos[3] or s.pos.z) end
		end
	end
	for _, h in ipairs(MobRun.hits(mob)) do
		local p, r = who[h.id], roll(6)
		count("row", h.row)
		if r == 0 then p.star = 60; BossRun.report_block(run, h.r, h.id, h, "window")
		elseif r == 1 then p.star = 20; BossRun.report_block(run, h.r, h.id, h, "invuln")
		else BossRun.let_go(run, h.id); BossRun.report_hit(run, h.r, h.id, h); p.hurt = 40 end
		hits[#hits + 1] = h.id .. ":" .. tostring(h.row) .. ":" .. r
	end
	BossRun.end_frame(run)
	for i, p in ipairs(who) do
		local v = { BossCmd.view(run.fight, i) }
		for s = 1, #v do
			local k = i .. "/" .. s
			if v[s] ~= 0 and not BossCmd.NOTHING[v[s]] then
				if not (see[k] and see[k][1] == v[s]) then see[k] = { v[s], roll(4) > 0 and f + 4 + roll(9) or math.huge } end
				off[#off + 1] = i .. ":" .. s .. ":" .. v[s]
				if f >= see[k][2] then
					see[k][2] = math.huge
					local ok, why = BossRun.press(run, i, v[s], s - 1, 0)
					count("press", v[s] .. (ok and "" or "(" .. tostring(why) .. ")"))
					off[#off] = off[#off] .. (ok and "!" or "?")
				end
			else see[k] = nil end
		end
		if f > 200 and f % 900 < 500 and p.cool <= 0 and p.hurt == 0 and not holds[i] and (p.x - o.pos.x) ^ 2 + (p.z - o.pos.z) ^ 2 < 220 * 220 then
			nhit, p.cool = nhit + 1, 70 + roll(40)
			local r, _, max = REACT[(nhit - 1) % #REACT + 1], MobRun.hp(mob)
			MobRun.hit(mob, i, math.max(1, math.floor(max * 1.6 * 70 / frames)), { revenge = 10, react = r[1], ks1 = r[2], ks2 = r[3], type = 1 }, { arg = nhit % 2 })
			own[#own + 1] = i .. ":" .. r[1]
		end
	end
	local held = {}
	for i, h in pairs(BossRun.holds(run)) do held[#held + 1] = i .. ":" .. h.slot .. ":" .. num(h.t) .. (h.place and ":" .. num(h.place.x) .. "," .. num(h.place.z) or "") end
	table.sort(held)
	if o.act ~= seen.last then seen.last = o.act; if o.act then count("act", o.act) end end
	if o.motion.slot ~= seen.lslot then seen.lslot = o.motion.slot; count("slot", o.motion.slot) end
	lines[#lines + 1] = ("%d %d %s %s,%s,%s %s %s %s | %s | %s | %s | %s | %s | %s | %s"):format(f, o.motion.slot, num(o.motion.t), num(o.pos.x), num(o.pos.y), num(o.pos.z), num(o.dir or 0), tostring(o.act), num((MobRun.hp(mob))),
		table.concat(atk, " "), table.concat(hits, " "), table.concat(own, " "), table.concat(off, " "), table.concat(held, " "), text(events), table.concat(said, "; "))
	said = {}
	if MobRun.state(mob) == "gone" then break end
end
if out ~= "-" then local fh = assert(io.open(out, "wb")); fh:write(table.concat(lines, "\n"), "\n"); fh:close() end
print(("%s seed %d fighters %d: %s after %d, HP %d, steps a frame %.0f"):format(name, seed, nf, MobRun.state(mob), #lines, (MobRun.hp(mob)), run.vm.steps / #lines))
for _, k in ipairs({ "act", "slot", "row", "press", "ev", "say" }) do print("  " .. k .. ": " .. counts(k)) end
print("  unanswered: " .. table.concat(BdxCall.missing(run.prog), ", "))
