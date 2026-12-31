-- Data Xaldin: what the calls of his script mean with more than one player, and in a room that lies as the fight does (four members plan, X1 to X3). Server only, pure
-- (tests/test_boss_xaldin.lua). core/boss_xaldin.lua puts it into his def; every number here is his script's own (DATA B_EX130.bdx) or marked.
--   Xaldin.fight(dir, x, y, z) -> x, y, z     a place or a way in KH2's room (cm, y down) as this fight lies (dir = its line, BossRun.new)
--   Xaldin.room(dir, x, y, z) -> x, y, z      and back. These two alone turn anything
--   Xaldin.wire(run, o, lib)                  def.wired, before the first line of his script: his run's own calls. lib = core/bossrun.lua's modules
--   Xaldin.proxied(run, p, id)                def.proxied: a fighter's object
--   Xaldin.refuse(run, id, cmd) -> why | nil  def.refuse
-- No file is asked for here (under GMod each include runs a file anew): what it needs comes with wire
local BossObj, BossRun, BossFight, BdxVM, BdxMath

local Xaldin = {}
Xaldin.JUMP = 647 -- DATA 03system cmd: Jump; its Require is 647 too
Xaldin.DRAGON = { [208] = true, [209] = true } -- DATA act "atk_final" (L9664): the two of its motions in which he goes by the room's axes: x 250, along z between -1800 and 1800

Xaldin.SKY = 220 -- DATA act "atk_jump" (L7907): the motion in which he hangs in the sky and goes 10 cm a frame towards whom he aims at, facing the way he goes
Xaldin.THERE = 1 -- cm: so near he is over them and keeps his facing (ours)

-- KH2's room looks down its z axis from him to Sora (DATA ard/us bb15 b_80: he (0, -400), Sora (0, -50)), Ring.turned's third value is the way from the middle to him
function Xaldin.fight(dir, x, y, z)
	local c, s = math.cos(dir), math.sin(dir)
	return x * c + z * s, y, z * c - x * s
end
function Xaldin.room(dir, x, y, z) return Xaldin.fight(-dir, x, y, z) end

local function vec(vm, a) return BdxVM.b2f(BdxVM.peek(vm, a)), BdxVM.b2f(BdxVM.peek(vm, a + 4)), BdxVM.b2f(BdxVM.peek(vm, a + 8)) end
local function put(vm, a, x, y, z)
	BdxVM.poke(vm, a, BdxVM.f2b(x)); BdxVM.poke(vm, a + 4, BdxVM.f2b(y)); BdxVM.poke(vm, a + 8, BdxVM.f2b(z))
end

function Xaldin.wire(run, _, lib)
	BossObj, BossRun, BossFight, BdxVM, BdxMath = lib.BossObj, lib.BossRun, lib.BossFight, lib.BdxVM, lib.BdxMath
	local vm, calls, dir, o = run.vm, run.vm.calls, run.dir or 0, run.boss
	local tmp = BdxMath.alloc(vm, 16)
	local function flown(th) return th ~= nil and th == o.act_th and Xaldin.DRAGON[o.motion.slot] == true end
	local function over(set, id, make)
		local was = calls[set][id]
		calls[set][id] = make(was)
	end
	-- what the dragon's act says is in the room's axes ..
	for _, id in ipairs({ 148, 79, 111 }) do -- obj_set_pos, obj_set_dir, obj_set_movement
		over(1, id, function(was)
			return function(v, a, th)
				if not flown(th) then return was(v, a, th) end
				put(v, tmp, Xaldin.fight(dir, vec(v, a[2])))
				return was(v, { a[1], tmp, a[3] }, th)
			end
		end)
	end
	-- .. and so is what it is told
	for _, id in ipairs({ 147, 120 }) do -- obj_pos, target_pos
		over(1, id, function(was)
			return function(v, a, th)
				local r = was(v, a, th)
				if r and flown(th) then put(v, r[1], Xaldin.room(dir, vec(v, r[1]))) end
				return r
			end
		end)
	end
	-- over whom he aims at he stops (D-BOSS-635): by his script he goes past them, turns, goes past them again, 15 times a second, and every ribbon of his wind with him
	local function left(a, th) -- how far he still has to go (cm)
		if th == nil or th ~= o.act_th or o.motion.slot ~= Xaldin.SKY or BdxVM.peek(run.vm, a[1] + 4) ~= o.handle then return nil end
		local x, z = o.aim()
		return x and math.sqrt((x - o.pos.x) ^ 2 + (z - o.pos.z) ^ 2) or nil
	end
	over(1, 79, function(was)
		return function(v, a, th)
			local d = left(a, th)
			if d and d < Xaldin.THERE then return end
			return was(v, a, th)
		end
	end)
	over(1, 111, function(was)
		return function(v, a, th)
			local d = left(a, th)
			if d and d < 2 * BdxVM.b2f(a[3]) then return was(v, { a[1], a[2], BdxVM.f2b(d / 2) }, th) end -- (a step holds for two frames: EXE)
			return was(v, a, th)
		end
	end)
	-- obj_move_request on a player: only OBJ_ATTACK does it, the wings of the dragon (row 819) push whom they hit along the room's z axis. One who is held is moved by his hold; every other
	-- is the glue's to move (sv_boss_xaldin.lua), each one who was hit
	over(1, 89, function(was)
		return function(v, a, th)
			local h = BdxVM.peek(v, a[1] + 4)
			local id = BossFight.id_of(run.fight, h)
			if not id then return was(v, a, th) end
			local x, y, z = Xaldin.fight(dir, vec(v, a[2]))
			local p = run.proxies[h]
			if p and p.capture then
				put(v, tmp, x, y, z)
				return was(v, { a[1], tmp, a[3] }, th)
			end
			local l, k = math.sqrt(x * x + y * y + z * z), BdxVM.b2f(a[3])
			if l > 0 and k ~= 0 then BossObj.event(o, { "push", x / l * k, y / l * k, z / l * k, who = id }) end
		end
	end)
	-- teamwork_alloc: his script keeps the Jumps in one block for "the player". One for each who has learned any
	over(2, 21, function(was)
		return function(v, a, th)
			if th and th.fighter then return was(v, { "f" .. th.fighter .. ":" .. a[1], a[2] }, th) end
			return was(v, a, th)
		end
	end)
end

-- the wave of a landing (element 14, frame 42 of 253) is an effect of the fighter's own object, and his script hears of it as of his own effects, with that object: EXE starts
-- trigger 16 of the script of whoever captured it. The clients draw it with the motion; here it is only what the attack hangs on (attack_set_effect)
function Xaldin.proxied(run, p, id)
	if not run.prog.triggers[BossRun.KEY_ANMATR] then return end
	p.on_anmatr = function(el)
		local o, x, y, z = run.boss, BossRun.body_at(run, id)
		local row = o.def.fx and o.def.fx.el and o.def.fx.el[el]
		local h = 0
		if row and x then
			o.fx, o.fx_n = o.fx or {}, (o.fx_n or 0) + 1
			h = BossObj.FX0 + 16 * o.fx_n
			o.fx[h] = { id = el, row = row, age = 0, type = 0, pos = { x, y + (row.off and row.off[2] or 0), z } }
		end
		BdxVM.trigger(run.vm, BossRun.KEY_ANMATR, { p.handle, el, h }, BossRun.STEPS, { fighter = id })
	end
end

-- A Jump begins free, or out of the last one from where its motion says so (DATA capture 253: range 26 [647] from frame 50; the same gate as for a row, EXE. That Attack's row
-- asks for it is a GUESS). Before that the row stays, the press does nothing
function Xaldin.refuse(run, id, cmd)
	if cmd ~= Xaldin.JUMP then return nil end
	local p = run.proxies[BossFight.handle(run.fight, id)]
	if p and p.capture and BossRun.cmd26(p) ~= Xaldin.JUMP then return "held" end
	return nil
end

return Xaldin
