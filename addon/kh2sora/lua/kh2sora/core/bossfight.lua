-- One boss fight on the server: who fights, whom the boss targets, the shared karma (break-out) meter, the boss's
-- stats sheet, the end states. Pure: no GMod globals. Under GMod: include("kh2sora/core/bossfight.lua"); LuaJIT: require.
--
-- The group rules (spec our notes section 2, project decision) live here,
-- not in KH2's script: the script asks for "the player" / its target and gets the fighter picked by rule 7.
--   rule 4  fighters = the ids given to new (the Sora / Roxas players in the ring when it formed); no late join
--           opts.open (an ordinary enemy, core/mobrun.lua): players come and go (BossFight.join, .out), nobody left is no end
--   rule 5  out (dead / left / model / ring) is final until the fight ends; all out = "lost"
--   rule 6  HP x (1 + 0.65 (n - 1)), n = fighters at the start, set once per sheet build
--   rule 7  a new pick before each attack (held in between: re-picked at an act start, attack_new, target_search, or
--           when the held one is gone): the nearest fighter, P = 0.25 (GUESS) the one who hit him last; during a
--           break-out ("revenge" act) the one whose hit filled the meter
--           While the one who has used a reaction command is held (fight.used, core/bossrun.lua press) it is he, without dice: his command's act looks for
--           "the player" when it begins, and in The End the boss may be 7.4 m from him by then
--           An act that his blow on somebody begins (fight.face = { id, th = its thread }, core/bossrun.lua report_hit; Sephiroth's air combo, his bounce off a Block) is about that one, without dice.
--           So are his choice and his visit to one who hides (core/bossrun.lua visit_start)
--           An act that one of several bodies has called the others to is about the caller's one for all of them, without dice (fight.team = { id }, one table for all; core/bosskin.lua). He is
--           gone: whoever asks first picks for all
--           While a chain of reaction commands runs (fight.chain, core/bosschain.lua) it is that chain's owner, without dice
--   group   every fighter's hits fill ONE karma meter
--   rule 8  reaction commands only to the fighter he is attacking; The End = his clash's override, only to the
--           fighter he captured in it (user confirmed 2026-12-21; core/bosscmd.lua), not a finishing hit at HP 0.
--           fight.finisher = the fighter whose hit brought HP to 0 (the finish scene's 'by', not The End)
--
-- KH2 (Steam PC exe, our notes section 5):
--   karma: float at obj+0xD48; every hit adds byte 0x2A of the hitting attack's atkp row (EXE); each
--   frame while an act runs it drains by the frametime, not below 0 (EXE); the limit (obj+0xD4C,
--   100.0 by default, EXE) is set by trap_enemy_set_karma_limit. At motion trigger 0x1C (from his
--   motion data), if obj+0x6C8 bit 4 is set (every battle enemy, EXE) and karma >= limit, the act "revenge"
--   starts (EXE, the motion trigger switch, act start EXE) -> BossFight.revenge_check. No reset
--   of the meter was found: it only drains.
--   sheet: built from the enmp row and a level row (EXE): 32 rows of 12 bytes (cur, max, 0) at +0, row i
--   = ceil(enmp HP[i] x level HP % / 100); +0x188 / +0x18C level words 1 / 2 (16-bit), +0x198 / +0x19C words 3 / 4,
--   +0x1A0 / +0x1A4 = ceil(enmp w44 / w46 x max HP / 10000), +0x1A8.. 7 element bytes.
--   the last HP (D-BOSS-60): BossFight.spares below
--
-- opts of new: boss (BossObj), fighters {id...}, level, data (Data Roxas), rng (the script's random seed, D-BOSS-1),
-- tables {enmp = {[row] = {level, hp = {32}, w44, w46, elem = {7}}}, lv = {[level] = {w0..w4}}} (the player's build,
-- plan 3), pos(id) -> x, y, z (KH2 cm, y down) or nil when that player is gone, lock(id) -> x, y, z of that player's
-- lock-on target or nil, log(line).
local BdxVM, BdxMath, BossObj
if include then
	BdxVM = include("kh2sora/core/bdxvm.lua")
	BdxMath = include("kh2sora/core/bdxcall/math.lua")
	BossObj = include("kh2sora/core/bossobj.lua")
else
	BdxVM = require("kh2sora.core.bdxvm")
	BdxMath = require("kh2sora.core.bdxcall.math")
	BossObj = require("kh2sora.core.bossobj")
end
local peek, poke = BdxVM.peek, BdxVM.poke
local bit = bit or require("bit")

local BossFight = {}

BossFight.HP_STEP = 0.65 -- rule 6 (decided): +65 % HP per extra fighter
BossFight.P_LAST = 0.25 -- rule 7: chance to pick the last hitter (GUESS, D-BOSS-10)
BossFight.KARMA_LIMIT = 100.0 -- obj+0xD4C default (EXE)
BossFight.FIGHTER0 = 0x7E000000 -- fighter handles (stand-ins for KH2 object pointers; outside VM memory)
BossFight.STEP = 64 -- from one to the next: a script may write into the object itself (DATA B_EX140_LV99.bdx L7890: 16 bytes at +32; Saix's claymore reads the stick at +16, core/bossrun.lua stick), and that must not be the next one's record
BossFight.SHEET = BdxVM.SCRATCH + 0x300000 -- the boss's sheet (KH2: obj+0x5C0 points to a 0x278-byte block)
BossFight.SHEET_SIZE = 0x278
BossFight.REVENGE = "revenge" -- the act KH2 starts at a break-out (EXE)

-- tables.solo: an ordinary enemy's HP is the sheet's, however many players there are (D-MOB-2)
function BossFight.hp_scale(n)
	n = math.max(1, n or 1)
	return 1 + BossFight.HP_STEP * (n - 1)
end

function BossFight.new(opts)
	opts = opts or {}
	local fight = {
		boss = opts.boss, level = opts.level, data = opts.data and true or false,
		rng = opts.rng, -- the script's dice (core/bdxcall/math.lua): one seed per fight; the glue passes a fresh one
		pick_seed = ((opts.rng or 0x00020140) * 2654435761 + 1) % 4294967296, -- our own dice for rule 7
		tables = opts.tables or {}, pos = opts.pos or function() end, lock = opts.lock or function() end,
		log = opts.log or function() end,
		f = {}, ids = {}, by_handle = {}, n0 = 0,
		karma = 0, karma_limit = BossFight.KARMA_LIMIT, last_hitter = nil, breakout_by = nil,
		now = 0, pick = nil, pick_now = nil, pick_th = nil, need_pick = false, pick_breakout = false, rolls = 0, hp_zero = false, finisher = nil,
		frametime = 1, attacks = {}, strikes = {}, teamwork = {}, open = opts.open, slots = 0, -- (slots: handles given so far)
	}
	for i, id in ipairs(opts.fighters or {}) do
		if not fight.f[id] then
			local h = BossFight.FIGHTER0 + BossFight.STEP * i
			fight.slots = i
			fight.f[id] = { id = id, handle = h, in_fight = true }
			fight.ids[#fight.ids + 1] = id
			fight.by_handle[h] = id
		end
	end
	fight.n0 = #fight.ids
	return fight
end

-- rule 4: the set is closed once the ring formed (an out fighter cannot come back either)
-- open: true, and whether he is new. Who was in before has his old handle again (his script may still know it), anybody else one never used
function BossFight.join(fight, id)
	if fight.open then
		local f = fight.f[id]
		if f then f.in_fight, f.why = true, nil; return true, false end
		fight.slots = fight.slots + 1
		f = { id = id, handle = BossFight.FIGHTER0 + BossFight.STEP * fight.slots, in_fight = true }
		fight.f[id], fight.by_handle[f.handle] = f, id
		fight.ids[#fight.ids + 1] = id
		return true, true
	end
	fight.log("kh2sora: boss join refused " .. tostring(id) .. " (late)")
	return false, "late"
end

function BossFight.is_in(fight, id)
	local f = fight.f[id]
	return f ~= nil and f.in_fight
end
function BossFight.handle(fight, id) local f = fight.f[id]; return f and f.handle or 0 end
function BossFight.id_of(fight, h) return fight.by_handle[h] end

-- a fighter the boss may aim at: in the fight and still somewhere (pos nil = the entity is gone already)
local function where(fight, id)
	local g = fight.ghost -- the fight is lost: the one who fell last still lies there (BossRun.leave)
	if g and g.id == id then return g.x, g.y, g.z end
	if not BossFight.is_in(fight, id) then return nil end
	return fight.pos(id)
end
function BossFight.alive(fight, id) return where(fight, id) ~= nil end
function BossFight.where(fight, id) return where(fight, id) end

-- rule 5: why = "dead" | "left" | "model" | "ring"
function BossFight.out(fight, id, why)
	local f = fight.f[id]
	if not f or not f.in_fight then return false end
	f.in_fight, f.why = false, why
	if fight.last_hitter == id then fight.last_hitter = nil end
	if fight.breakout_by == id then fight.breakout_by = nil end
	if fight.pick == id then fight.pick = nil end
	fight.log("kh2sora: boss fighter out " .. tostring(id) .. " " .. tostring(why))
	return true
end

function BossFight.state(fight)
	if fight.hp_zero then return "won" end
	if fight.open then return "on" end
	for _, id in ipairs(fight.ids) do if fight.f[id].in_fight then return "on" end end
	return "lost"
end

-- rule 7 dice: ours, not the script's (so the script's own random order stays KH2's)
local function roll(fight)
	fight.pick_seed = (fight.pick_seed * 69069 + 1) % 4294967296
	return fight.pick_seed / 4294967296
end

local function breakout(fight)
	local b = fight.breakout_by
	if not b then return nil end
	local o = fight.boss
	if not o or o.act ~= BossFight.REVENGE then fight.breakout_by = nil; return nil end
	if where(fight, b) then return b end
end

-- the boss's act thread now (a new one = an act boundary)
local function act_mark(fight)
	local o = fight.boss
	return o and o.act_th or nil
end

-- the next pick (rule 7) is made at a boundary: an act start, attack_new, an explicit target_search
function BossFight.repick(fight) fight.need_pick = true end

-- rule 7: the fighter the boss aims at, nil = nobody left. The pick is HELD between boundaries (spec decision 7:
-- "a new pick before each attack", not one per frame): it changes only at an act start (a new act thread), when
-- BossFight.repick was called (attack_new, target_search), when the held one is gone (at once), and when a
-- break-out starts or ends. The dice (P_LAST) are rolled only at such a re-pick. `now` is kept for the log only.
function BossFight.pick_target(fight, now)
	fight.pick_now = now or fight.now
	local c, fc = fight.chain, fight.face
	if fc and fc.th ~= act_mark(fight) then fight.face, fc = nil, nil end
	-- fight.fixed: one whose screen is the boss's now (core/xigbar_snipe.lua): his to its end, whatever is shot meanwhile
	local one = c and c.id or fight.fixed or fight.used or fc and fc.id
	if one and where(fight, one) then
		fight.pick, fight.pick_th, fight.need_pick, fight.pick_breakout = one, act_mark(fight), false, false
		return one
	end
	local b = breakout(fight)
	if b then fight.pick, fight.pick_breakout = b, true; return b end
	local mark, g = act_mark(fight), fight.team
	if g and g.id and where(fight, g.id) then
		fight.pick, fight.pick_th, fight.need_pick, fight.pick_breakout = g.id, mark, false, false
		return g.id
	end
	local held = fight.pick
	if not g and held and where(fight, held) and not fight.need_pick and not fight.pick_breakout and mark == fight.pick_th then
		return held
	end
	fight.need_pick, fight.pick_breakout, fight.pick_th = false, false, mark
	local o = fight.boss
	local bx, by, bz = 0, 0, 0
	if o then bx, by, bz = o.pos.x, o.pos.y, o.pos.z end
	local best, bd
	for _, id in ipairs(fight.ids) do
		local x, y, z = where(fight, id)
		if x then
			local d = (x - bx) ^ 2 + (y - by) ^ 2 + (z - bz) ^ 2
			if not bd or d < bd then best, bd = id, d end
		end
	end
	if not best then fight.pick = nil; return nil end
	local last = fight.last_hitter
	if last and last ~= best and where(fight, last) then
		fight.rolls = (fight.rolls or 0) + 1
		if roll(fight) < BossFight.P_LAST then best = last end
	end
	fight.pick = best
	if g then g.id = best end
	return best
end

-- the handle sysobj_player answers: the current pick (0 = nobody)
-- ctx, th: who asks. A thread that is one fighter's asks for him (core/bossparty.lua; 0 when he is out); the scripts of a boss's weapons that fight
-- for a player ask for that one (core/bossally.lua)
function BossFight.player(fight, ctx, th)
	if th and th.fighter then return BossFight.alive(fight, th.fighter) and fight.f[th.fighter].handle or 0 end
	if fight.ally_player and (ctx and ctx.ally or th and th.ally) then return fight.ally_player() end
	-- a thing that somebody has taken (Saix's claymore): its script means him, not whom the boss aims at. Seen in the game with four: it looked at another one's motion in the
	-- frame of the press (B_EX220_LV99.bdx L4169), found no hold there and left at once; and it gives his flag 8 back at the end (L4189)
	local taker = ctx and ctx.taker and BossFight.id_of(fight, ctx.taker)
	if taker and BossFight.alive(fight, taker) then return ctx.taker end
	local id = BossFight.pick_target(fight, fight.now)
	return id and fight.f[id].handle or 0
end

-- May a hit not take his last HP? kills = the hitting atkp row's Flags has bit 0x20 (+0x12, EXE; DATA: Sora's finishers, most spells
-- and Limits, not his plain swings); nil = no KH2 row (a debug hit): not held back. His class asks when a hit would take it (EXE ->
-- vtable +0xA8 = EXE), with his pattern bits as for the reactions: 9 = never; 10 (every boss, BossObj.BOSS_PATTERNS) = only with
-- the bit. Not here: bit 11 / a second HP row (nobody but Sora may, EXE): all our fighters are Soras
function BossFight.spares(fight, kills)
	local o = fight.boss
	local bits = o and bit.band(bit.bor(o.d14 or 0, o.patterns or 0), bit.bnot(o.d18 or 0)) or 0
	return bit.band(bits, 512) ~= 0 or kills == false and bit.band(bits, 1024) ~= 0
end

-- a fighter's hit on the boss: dmg off the sheet's HP (row 0), karma_add (the hitting atkp row's byte 0x2A) onto
-- the one shared meter; kills: BossFight.spares. false = not counted (not a fighter, out, or the fight is over); else true, spared
-- (he was left 1 HP: everything else of the hit is as ever)
function BossFight.add_karma(fight, who, n) -- (EXE; also for a blow that range 27 refuses)
	if not BossFight.is_in(fight, who) or BossFight.state(fight) ~= "on" then return false end
	fight.karma = fight.karma + (n or 0)
	return true
end
function BossFight.hit_boss(fight, who, dmg, karma_add, kills)
	if not BossFight.add_karma(fight, who, karma_add) then return false end
	fight.last_hitter = who
	local vm, a = fight.vm, fight.sheet_addr
	local spared = false
	if vm and a and dmg and dmg > 0 then
		local hp = peek(vm, a) - math.floor(dmg)
		if hp <= 0 then
			spared = BossFight.spares(fight, kills)
			hp = spared and 1 or 0
		end
		poke(vm, a, hp)
		if hp == 0 then fight.hp_zero, fight.finisher = true, who end
	end
	return true, spared
end

-- motion trigger 0x1C (EXE): karma at or over the limit -> the "revenge" act, aimed at the one hitting him
function BossFight.revenge_check(fight)
	if fight.karma < fight.karma_limit then return false end
	local who = fight.last_hitter
	if not who or not where(fight, who) then who = nil end
	fight.breakout_by = who
	local o = fight.boss
	if o and o.vm and o.acts and o.acts[BossFight.REVENGE] then BossObj.act_start(o, BossFight.REVENGE) end
	fight.log("kh2sora: boss break-out " .. tostring(who))
	return true
end

-- one KH2 frame: the clock (one target pick per frame) and the karma drain (EXE). The act check EXE
-- (plan 4 Task 1): an act runs and the act machine is not interrupted (an act below priority 300 while a hurt / reflect
-- motion plays, BossObj.interrupts, EXE). GUESS: obj+0x4BC bit 2 clear
function BossFight.tick(fight, gfr)
	gfr = gfr or 1
	fight.now = fight.now + gfr
	BossFight.drain(fight, gfr)
end
function BossFight.drain(fight, gfr)
	local o = fight.boss
	if o and o.act and fight.karma > 0 and not ((o.act_prio or 0) < BossObj.INTERRUPT_PRIO and BossObj.interrupts(o)) then
		fight.karma = fight.karma - math.min(gfr, BdxMath.MAX_FT) -- frametime cap 6 (EXE)
		if fight.karma < 0 then fight.karma = 0 end
	end
end

-- The boss's attacks (core/bdxcall/battle.lua makes them): the live ones, for the glue to test against fighters
-- each frame ({atkp_row, shape, bone, owner} -> KH2Sora.HurtTake with that atkp row).
function BossFight.attacks_live(fight)
	local out = {}
	for _, r in pairs(fight.attacks) do if r.flags % 0x1000 < 0x800 then out[#out + 1] = r end end
	table.sort(out, function(x, y) return x.handle < y.handle end)
	return out
end
-- the engine drops freed attacks after the frame
function BossFight.attacks_sweep(fight)
	for h, r in pairs(fight.attacks) do if r.flags % 0x1000 >= 0x800 then fight.attacks[h] = nil end end
end
-- the glue reports what an attack did: how = "hit" (a fighter; flag 2), "bg" (the world; flag 8), "reflect" (the
-- fighter `who` sent it back; flag 0x200, the reflecter). A hit on an out fighter is refused (rule 5).
-- Answers the attack's hit callback {entry, arg} (the glue runs it in the script) or nil.
local FLAG = { hit = 2, bg = 8, reflect = 0x200 }
function BossFight.attack_hit(fight, r, who, how)
	local fl = FLAG[how]
	if not fl or not r then return nil end
	if how ~= "bg" and not BossFight.alive(fight, who) then return nil end
	if math.floor(r.flags / fl) % 2 == 0 then r.flags = r.flags + fl end
	if how == "reflect" then r.reflecter = BossFight.handle(fight, who) end
	if how == "hit" then r.hit_ids = r.hit_ids or {}; r.hit_ids[who] = true end
	return r.callback
end

-- the stats sheet in the script's memory (KH2 trap_btlobj_set_sheet -> EXE)
local function ceil_div(a, b) return math.floor((a + b - 1) / b) end
local function poke8(vm, a, v)
	local w = a - a % 4
	local sh = 8 * (a % 4)
	local old = peek(vm, w)
	local mask = 255 * 2 ^ sh
	local keep = old % (2 ^ (sh + 8)) - old % (2 ^ sh) -- the byte now there
	poke(vm, w, old - keep + (v % 256) * 2 ^ sh)
	return mask
end
BossFight.poke8 = poke8
function BossFight.peek8(vm, a) -- task 10 fix 3: a sheet byte (his element bytes +0x1A8..)
	local sh = 8 * (a % 4)
	return math.floor(peek(vm, a - a % 4) / 2 ^ sh) % 256
end

function BossFight.set_sheet(fight, vm, row)
	local e = fight.tables.enmp and fight.tables.enmp[row]
	if not e then fight.log("kh2sora: boss sheet: no enmp row " .. tostring(row)); return 0 end
	local lvn = fight.level or e.level -- rule 2: the host's level (Data: 99, set by the glue)
	local lv = fight.tables.lv and fight.tables.lv[lvn]
	if not lv then fight.log("kh2sora: boss sheet: no level row " .. tostring(lvn)); return 0 end
	local a = fight.sheet_at or BossFight.SHEET -- (sheet_at: one of several bodies, core/bosskin.lua)
	for i = 0, BossFight.SHEET_SIZE - 4, 4 do poke(vm, a + i, 0) end
	local scale = fight.tables.solo and 1 or BossFight.hp_scale(fight.n0)
	for i = 0, 31 do
		local base = ceil_div((e.hp[i + 1] or 0) * lv[1], 100)
		local hp = math.floor(base * scale + 0.5) -- rule 6, once (our rounding)
		poke(vm, a + 12 * i, hp); poke(vm, a + 12 * i + 4, hp)
	end
	poke(vm, a + 0x188, lv[2] or 0); poke(vm, a + 0x18C, lv[3] or 0)
	poke(vm, a + 0x198, lv[4] or 0); poke(vm, a + 0x19C, lv[5] or 0)
	local max = ceil_div((e.hp[1] or 0) * lv[1], 100) -- KH2's own: rule 6's HP for many players must not make every hit stronger
	poke(vm, a + 0x1A0, ceil_div((e.w44 or 0) * max, 10000))
	poke(vm, a + 0x1A4, ceil_div((e.w46 or 0) * max, 10000))
	for i = 0, 6 do poke8(vm, a + 0x1A8 + i, (e.elem and e.elem[i + 1] or 0)) end
	fight.vm, fight.sheet_addr, fight.sheet_row = vm, a, row
	fight.hp_zero = false
	if fight.boss then fight.boss.sheet_addr = a end
	fight.log(("kh2sora: boss sheet row %d level %s HP %d (x%.2f for %d)"):format(row, tostring(lvn), peek(vm, a + 4), scale, fight.n0))
	return a
end

-- the least and the most that a hit's Strength - Defense counts on him (EXE: +0x1A4, +0x1A0; Damage.kh2) -> lo, hi | nil, nil: a gen without them
function BossFight.bounds(fight)
	local vm, a = fight.vm, fight.sheet_addr
	if not (vm and a) then return nil, nil end
	local lo, hi = peek(vm, a + 0x1A4), peek(vm, a + 0x1A0)
	return lo > 0 and lo or nil, hi > 0 and hi or nil
end

return BossFight
