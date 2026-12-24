-- His effects as the server keeps them (core/bossfx.lua, plan 5 Task 2): what a start answers, how long an effect is
-- active, where it is; motion trigger 1 and script trigger 16. A made-up element table, no KH2 data. The rules: EXE
-- EXE.
-- Opt-in, his real script and table: KH2SORA_BDX = B_EX390.bdx, KH2SORA_GEN = gen/boss_roxas.lua (a build's, never git).
local check = require("lib.check")
local BossFx = require("kh2sora.core.bossfx")
local BossObj = require("kh2sora.core.bossobj")
local BdxVM = require("kh2sora.core.bdxvm")

local EPS = 1e-3

local function el()
	return {
		[1] = { loop = false, total = 120 },
		[2] = { loop = true, total = 30, tail = 24 },
		[3] = { loop = true, total = 120 },
		[4] = { loop = false, total = 120, bound = true, delay = 1 },
		[71] = { loop = false, total = 120, bone = 0x4000, flags = 3, off = { 0, 0, 918 } },
	}
end
local function obj(more)
	local d = { fx = { el = el() } }
	for k, v in pairs(more or {}) do d[k] = v end
	local o = BossObj.new(d)
	local log = {}
	o.vm = { log = function(l) log[#log + 1] = l end }
	return o, log
end
local function on(o, h) return BossFx.active(o.fx and o.fx[h]) end
-- GFR from now until h is inactive (nil: still active after `most`)
local function lives(o, h, most)
	for n = 0, most do
		if not on(o, h) then return n end
		BossObj.tick(o, 1)
	end
end

check.run("a start answers 0 and sends nothing for an id that is not in the table (-1, 5), or without a table", function()
	local o = obj()
	for _, id in ipairs({ -1, 0xFFFFFFFF, 5 }) do check.eq(BossFx.start(o, id, "pos", 1, 2, 3), 0, "id " .. id) end
	check.eq(#o.events, 0)
	for _, bare in ipairs({ BossObj.new({}), BossObj.new({ fx = {} }) }) do
		for _, k in ipairs({ "start", "pos", "bind", "bind_other", "limit", "motion", "death" }) do
			check.eq(BossFx.start(bare, 1, k), 0, k)
		end
		check.eq(#bare.events, 0)
	end
end)

check.run("a start: handle FX0 + 16 n, one event with its handle and id", function()
	local o = obj()
	for n, k in ipairs({ "start", "pos", "bind", "bind_other", "limit", "motion", "death" }) do
		local h = BossFx.start(o, 1, k, 1, 2, 3)
		check.eq(h, BossObj.FX0 + 16 * n)
		local e = o.events[n]
		check.eq(e[1], k == "start" and "fx" or "fx_" .. k)
		check.eq(e[2], 1); check.eq(e.id, 1); check.eq(e.handle, h)
		check.eq(o.fx[h].id, 1); check.eq(o.fx[h].type, k == "death" and 3 or 0)
	end
	check.eq(o.events[2][5], 3, "a pos start carries its position")
	BossFx.start(o, 1, "bind_other", nil, nil, nil, { 77, 8, 9 })
	local e = o.events[8]
	check.eq(e[3], 77); check.eq(e[5], 9)
end)

check.run("not a loop: active for GFR 0..119, inactive at 120; a loop_end changes nothing", function()
	local o, log = obj()
	check.eq(lives(o, BossFx.start(o, 1, "start"), 500), 120)
	check.eq(next(o.fx), nil, "the record is dropped")
	local h = BossFx.start(o, 1, "start")
	BossFx.loop_end(o.fx[h])
	check.eq(lives(o, h, 500), 120); check.eq(#log, 0, "tail nil is no tail guess here")
end)

check.run("the start delay counts: total 120 + delay 1 = inactive at 121", function()
	local o = obj()
	check.eq(lives(o, BossFx.start(o, 4, "bind"), 500), 121)
end)

check.run("a loop: active 1000 GFR later; after loop_end its tail, a second loop_end does not start it again", function()
	local o, log = obj()
	local h = BossFx.start(o, 2, "start")
	check.eq(lives(o, h, 1000), nil)
	h = BossFx.start(o, 2, "start")
	for _ = 1, 60 do BossObj.tick(o, 1) end
	BossFx.loop_end(o.fx[h])
	check.eq(on(o, h), true)
	for _ = 1, 10 do BossObj.tick(o, 1) end
	BossFx.loop_end(o.fx[h], true)
	check.eq(lives(o, h, 500), 14); check.eq(#log, 0)
end)

check.run("a loop without a tail: TAIL_GUESS = its total, one log line a fight", function()
	local o, log = obj()
	check.eq(BossFx.TAIL_GUESS(el()[3]), 120)
	for _ = 1, 3 do
		local h = BossFx.start(o, 3, "start")
		BossObj.tick(o, 1)
		BossFx.loop_end(o.fx[h])
		check.eq(lives(o, h, 500), 120)
	end
	check.eq(#log, 1); check.eq(log[1], "BOSS fx tail guess id=3")
end)

check.run("kill: at once. fade: inactive after n frames, freed or not (EXE sets 0x20000 too)", function()
	local o = obj()
	local h = BossFx.start(o, 2, "start")
	BossFx.kill(o, h); check.eq(on(o, h), false)
	for _, free in ipairs({ true, false }) do
		h = BossFx.start(o, 2, "start")
		BossFx.fade(o.fx[h], 7, free)
		check.eq(lives(o, h, 500), 7, "free " .. tostring(free))
		h = BossFx.start(o, 2, "start")
		BossFx.fade(o.fx[h], 0, free)
		check.eq(on(o, h), false, "0 frames")
	end
	h = BossFx.start(o, 2, "start") -- a new fade runs from the alpha it has now, over its own frames
	BossFx.fade(o.fx[h], 4, true); BossObj.tick(o, 1); BossFx.fade(o.fx[h], 9, true)
	check.eq(lives(o, h, 500), 9)
end)

check.run("pos: 71 (root, only at the start) = his place - 9.18 m along his facing: his matrix has its z axis at his back", function()
	local o = obj({ pos = { 100, 0, 200 } })
	local h = BossFx.start(o, 71, "motion")
	BossObj.tick(o, 1)
	local x, y, z = BossFx.pos(o, o.fx[h])
	check.near(x, 100, EPS); check.near(y, 0, EPS); check.near(z, -718, EPS)
	BossObj.set_yaw(o, math.pi / 2)
	o.pos.x = 900
	BossObj.tick(o, 1)
	_, _, z = BossFx.pos(o, o.fx[h])
	check.near(z, -718, EPS, "only at the start")
	o.pos.x = 100
	h = BossFx.start(o, 71, "bind")
	BossObj.tick(o, 1)
	x, y, z = BossFx.pos(o, o.fx[h])
	check.near(x, -818, EPS); check.near(z, 200, EPS)
	x, y, z = BossFx.pos(o, o.fx[BossFx.start(o, 1, "pos", 1, 2, 3)])
	check.near(x, 1, EPS); check.near(y, 2, EPS); check.near(z, 3, EPS)
	-- a sideways offset: +x is his left (yaw 0: -x)
	o.def.fx.el[71].off = { 10, -20, 0 }
	BossObj.set_yaw(o, 0)
	h = BossFx.start(o, 71, "motion")
	BossObj.tick(o, 1)
	x, y, z = BossFx.pos(o, o.fx[h])
	check.near(x, 90, EPS); check.near(y, -20, EPS); check.near(z, 200, EPS)
end)

check.run("pos: the place after his move of the start frame; asked before that, the row's bare offset (EXE)", function()
	local rz = {}
	for g = 0, 30 do rz[g] = g < 14 and 0 or 131 * math.min(g - 13, 2) end
	local zero = setmetatable({ [0] = 0 }, { __index = function() return 0 end })
	local yaw = {}
	for g = 0, 30 do yaw[g] = g < 14 and 0 or math.pi / 2 end
	local o = obj({ motions = { [201] = { len = 30, root = { x = zero, y = setmetatable({}, { __index = function() return 0 end }), z = rz, yaw = yaw }, ft = { { 1, 14, { 71 } } } } } })
	local h, early
	o.on_anmatr = function(_, fx) h = fx; early = { BossFx.pos(o, o.fx[fx]) } end
	BossObj.motion_start(o, 201, 0, 10)
	while not h do BossObj.tick(o, 1) end
	check.near(early[1], 0, EPS); check.near(early[3], 918, EPS)
	check.near(o.pos.z, 131, 0.01, "he moved on that frame, along his facing at the motion's start (EXE)")
	check.near(o.dir, -math.pi / 2, 1e-6, "turned to his left")
	local x, _, z = BossFx.pos(o, o.fx[h])
	check.near(x, 918, 0.01); check.near(z, 131, 0.01)
	BossObj.tick(o, 1)
	check.near(o.pos.z, 262, 0.01)
	x, _, z = BossFx.pos(o, o.fx[h])
	check.near(x, 918, 0.01, "not the frame after"); check.near(z, 131, 0.01)
	-- no owner (obj_effect_start): never placed by him; effect_set_pos places it
	h = BossFx.start(o, 71, "start")
	BossObj.tick(o, 1)
	x, _, z = BossFx.pos(o, o.fx[h])
	check.near(x, 0, EPS); check.near(z, 918, EPS)
	BossFx.set_pos(o.fx[h], 4, 5, 6)
	BossObj.tick(o, 1)
	x, _, z = BossFx.pos(o, o.fx[h])
	check.near(x, 4, EPS); check.near(z, 6, EPS)
end)

check.run("motion trigger 1: starts its element once and calls on_anmatr; an id switched off starts nothing", function()
	local o = obj({ motions = { [201] = { len = 266, ft = { { 1, 214, { 71 } }, { 1, 216, { 5 } } } } } })
	local got = {}
	o.on_anmatr = function(id, h) got[#got + 1] = { id, h, math.floor(o.motion.t) } end
	BossObj.motion_start(o, 201, 0, 0)
	for _ = 1, 240 do BossObj.tick(o, 1) end
	check.eq(#got, 2)
	check.eq(got[1][1], 71); check.eq(got[1][2] ~= 0, true); check.eq(got[1][3], 214)
	check.eq(got[2][1], 5); check.eq(got[2][2], 0, "not in the table: the script still hears of it (EXE)")
	check.eq(#o.events, 1); check.eq(o.events[1][1], "fx_motion"); check.eq(o.events[1].id, 71)
	check.eq(o.events[1].handle, got[1][2])
	o.anmatr_off[71] = true
	BossObj.motion_start(o, 201, 0, 0)
	for _ = 1, 214 do BossObj.tick(o, 1) end
	check.eq(#got, 2); check.eq(#o.events, 1)
end)

check.run("a trigger before the loop start fires once, however often the motion loops (EXE scans from loop_top)", function()
	local o = obj({ motions = { [204] = { len = 34, loop_top = 26, ft = { { 1, 20, { 71 } }, { 1, 26, { 1 } }, { 1, 30, { 2 } } } } } })
	local got = {}
	o.on_anmatr = function(id) got[id] = (got[id] or 0) + 1 end
	BossObj.motion_start(o, 204, 0, 0)
	for _ = 1, 600 do BossObj.tick(o, 1) end
	check.eq(got[71], 1); check.eq(got[1], 1, "on loop_top itself: the scan's lower end is open")
	check.eq(got[2] > 60, true, "inside the loop: every round " .. got[2])
	local n = 0
	for _, e in ipairs(o.events) do if e.id == 71 then n = n + 1 end end
	check.eq(n, 1)
end)

-- fix round 1: PAX flags bit 0 + 0x20 tie an effect to the motion it started in (EXE)
local function tied(fade)
	local t = el()
	t[62] = { loop = true, total = 30, tail = 12, flags = 0x2A1 }
	t[63] = { loop = true, total = 30, tail = 12, flags = 0x261, fade = fade }
	t[21] = { loop = true, total = 30, tail = 12, flags = 0x83 }
	return obj({ fx = { el = t }, motions = { [1] = { len = 40 }, [2] = { len = 40 } }, motions_exact = true })
end
local function kinds(o)
	local out = {}
	for _, e in ipairs(BossObj.drain(o)) do out[#out + 1] = e[1] .. " " .. e.id .. (e[1] == "fx_fade" and (" %g %g"):format(e[3], e[4]) or "") end
	table.sort(out)
	return table.concat(out, ", ")
end

check.run("effects tied to a motion end when the next one starts: 0x80 loop_end_kill, 0x40 fade over the row's frames", function()
	for _, how in ipairs({ "start", "same slot", "pushed", "missing slot" }) do
		local o = tied(9)
		BossObj.motion_start(o, 1, 0, 0)
		local h62, h63, h21 = BossFx.start(o, 62, "motion"), BossFx.start(o, 63, "bind"), BossFx.start(o, 21, "motion")
		if how == "pushed" then BossObj.motion_push(o, 2, 0, 0) end
		for _ = 1, 38 do BossObj.tick(o, 1) end
		check.eq(on(o, h62) and on(o, h63) and on(o, h21), true, how)
		kinds(o)
		if how == "pushed" then repeat BossObj.tick(o, 1) until o.motion.slot == 2
		else BossObj.motion_start(o, how == "start" and 2 or how == "same slot" and 1 or 44, 0, 0) end
		check.eq(kinds(o), "fx_fade 63 9 1, fx_loop_end_kill 62", how)
		BossObj.motion_start(o, 1, 0, 0)
		check.eq(kinds(o), "", "once")
		local left = how == "pushed" and 1 or 0 -- (the pushed start's own frame counted already)
		check.eq(lives(o, h63, 100), 9 - left, how)
		check.eq(on(o, h62), true)
		check.eq(lives(o, h62, 100), 3, how)
		check.eq(on(o, h21), true, "no 0x20: only the script ends it")
	end
end)

check.run("not tied: a start without an owner, one on another object, one the script unbound", function()
	local o = tied(9)
	BossObj.motion_start(o, 1, 0, 0)
	for _, k in ipairs({ "start", "pos", "bind_other", "limit" }) do BossFx.start(o, 62, k) end
	BossFx.unbind(o.fx[BossFx.start(o, 62, "bind")])
	BossObj.drain(o)
	BossObj.motion_start(o, 2, 0, 0)
	check.eq(kinds(o), "")
end)

check.run("a table without the fade field: 0 frames, one log line", function()
	local o, log = tied(nil)
	for _ = 1, 3 do
		BossObj.motion_start(o, 1, 0, 0)
		local h = BossFx.start(o, 63, "motion")
		BossObj.motion_start(o, 2, 0, 0)
		check.eq(on(o, h), false)
	end
	check.eq(#log, 1); check.eq(log[1], "BOSS fx no fade frames id=63 (rebuild)")
end)

local bdx, gen = os.getenv("KH2SORA_BDX"), os.getenv("KH2SORA_GEN")
if bdx and gen then
	local BdxCall = require("kh2sora.core.bdxcall")
	for _, m in ipairs({ "math", "obj", "battle", "world" }) do require("kh2sora.core.bdxcall." .. m) end
	local BossRun, BossGen = require("kh2sora.core.bossrun"), require("kh2sora.core.bossgen")
	local Ring = require("kh2sora.core.ring")
	local f = assert(io.open(bdx, "rb")); local bytes = f:read("*a"); f:close()
	local function fight(data)
		local def = assert(BossGen.def("roxas", dofile(gen)))
		local spots = { { 0, 0, 600 }, { 0, 0, -500 }, { 500, 0, 0 }, { -700, 0, 100 } }
		local logs = {}
		local run = BossRun.new({ bytes = bytes, def = def, mode = data and "data" or "story", level = 49, fighters = { 1, 2, 3, 4 }, rng = 7,
			pos = function(id) local p = spots[id]; return p[1], p[2], p[3] end,
			world = Ring.world({ x = 0, y = 0, z = 0, r = 900 }), registry = BdxCall, log = function(l) logs[#logs + 1] = l end })
		return run, logs
	end
	check.run("real script: battle_start starts on the spawn's first frame and lasts the intro camera's 230 (D-BOSS-32)", function()
		for _, data in ipairs({ false, true }) do
			local run = fight(data)
			local n = 0
			for i = 1, 400 do
				BossRun.frame(run); BossRun.end_frame(run)
				if run.boss.act ~= "battle_start" then break end
				n = i
			end
			check.eq(n, 230)
			check.near(n / 60, require("kh2sora.core.bossintro").LEN, 1e-9)
		end
	end)
	check.run("real script: motion 201 f214 brings the atkp 1930 waves, each gone after 12 GFR", function()
		for _, data in ipairs({ false, true }) do
			local run = fight(data)
			for _ = 1, 120 do BossRun.frame(run); BossRun.end_frame(run) end
			local o, first, seen, n, last = run.boss, nil, {}, 0, nil
			BossObj.motion_start(o, 201, 0, 200)
			for i = 1, 200 do
				BossRun.frame(run)
				local live = 0
				for _, r in ipairs(require("kh2sora.core.bossfight").attacks_live(run.fight)) do
					if r.atkp_row == 1930 then
						live = live + 1
						if not seen[r.handle] then
							seen[r.handle] = true; n = n + 1; first = first or i
							print(("INFO wave %d frame +%d at %.0f %.0f %.0f"):format(n, i - first, r.shape.pos[1], r.shape.pos[2], r.shape.pos[3]))
						end
					end
				end
				if live > 0 then last = i end
				BossRun.end_frame(run)
			end
			check.eq(n >= 1, true, "waves " .. n)
			check.eq(last - first < 40, true, "the last wave ended")
		end
	end)
	check.run("real script: the live records stay bounded over 4 minutes", function()
		local run = fight(true)
		local most = 0
		for _ = 1, 4 * 3600 do
			BossRun.frame(run); BossRun.end_frame(run)
			local n = 0
			for _ in pairs(run.boss.fx or {}) do n = n + 1 end
			most = math.max(most, n)
		end
		print("INFO live effect records, most in 4 min: " .. most)
		check.eq(most <= 40, true, "most " .. most)
	end)
	-- His light columns (listing L17479 .. L25571): the attacks 1851 with radius (55, 600). Their acts play motion 212 of the
	-- hooked set 161
	check.run("real script: the light columns 1851 are 55 x 600 upright, and element 14 plays its tail", function()
		local BF = require("kh2sora.core.bossfight")
		for _, name in ipairs({ "atk_spotbeam_sora", "atk_spotbeam_roxas", "atk_spotbeam_core", "atk_spotbeam_homing", "atk_spotbeam_wall",
			"atk_spotbeam_revenge_air", "atk_spotbeam_revenge_land", "atk_final_hard", "atk_final_superhard" }) do
			local run = fight(false)
			local o, n, ended, life = run.boss, 0, {}, {}
			for _ = 1, 60 do BossRun.frame(run); BossRun.end_frame(run) end
			o.motion.hook = 161
			BossObj.act_engine(o, name)
			local killed = {} -- (his take-back act kills the columns that still play: the script's own effect_kill)
			for _ = 1, 700 do
				for _, e in ipairs(BossRun.frame(run)) do if e[1] == "fx_kill" then killed[e.handle] = true end end
				for _, r in ipairs(BF.attacks_live(run.fight)) do
					local sh = r.shape
					if r.atkp_row == 1851 and not r.motion and not sh.line and sh.pos then
						if not life[r.handle] then n = n + 1 end
						life[r.handle] = (life[r.handle] or 0) + 1
						local x, y, z = sh.pos[1], sh.pos[2], sh.pos[3]
						if sh.r ~= 55 or sh.r2 ~= 600 or math.abs(y) > 1 then error(name .. " " .. sh.r .. "x" .. sh.r2 .. " y " .. y) end
						if not BossRun.touch(sh, x, y - 400, z) or BossRun.touch(sh, x, y - 640, z) or BossRun.touch(sh, x + 90, y, z) then
							error(name .. ": 4 m up is in it, 6.4 m up and 90 cm beside it are not")
						end
					end
				end
				for h, r in pairs(o.fx or {}) do if r.id == 14 and r.ended then ended[h] = r.ended end end
				BossRun.end_frame(run)
			end
			local row, tails, most = dofile(gen).fx.el[14], 0, 0
			for h, last in pairs(ended) do
				if not o.fx[h] and not killed[h] then tails = tails + 1; check.eq(last, (row.tail or BossFx.TAIL_GUESS(row)) - 1, name) end
			end
			for _, k in pairs(life) do most = math.max(most, k) end
			print(("INFO %s: %d columns, live up to %d GFR, %d element 14 tails"):format(name, n, most, tails))
			check.eq(n > 0 and tails > 0, true, name)
		end
	end)
	-- atk_torikaeshi (listing L31100): a thread starts element 14, sends loop_end after 200 GFR and waits for is_active 0
	check.run("real script: element 14 plays its own tail after the script's loop_end", function()
		local run, logs = fight(false)
		local o, ended, n = run.boss, {}, 0
		for _ = 1, 60 do BossRun.frame(run); BossRun.end_frame(run) end
		BossObj.act_engine(o, "atk_torikaeshi")
		for _ = 1, 600 do
			BossRun.frame(run)
			for h, r in pairs(o.fx or {}) do if r.id == 14 and r.ended then ended[h] = r.ended end end
			BossRun.end_frame(run)
		end
		local row = dofile(gen).fx.el[14]
		for h, last in pairs(ended) do
			n = n + 1
			check.eq(o.fx[h], nil, "over")
			check.eq(last, (row.tail or BossFx.TAIL_GUESS(row)) - 1, "its last active GFR")
			print("INFO element 14 active until GFR " .. last .. " after loop_end")
		end
		check.eq(n > 0, true)
		local guess = 0
		for _, l in ipairs(logs) do if l:match("tail guess id=14") then guess = guess + 1 end end
		check.eq(guess, row.tail and 0 or 1)
	end)
end
