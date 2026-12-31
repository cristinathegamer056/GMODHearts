-- Finish A (plan 3 Task 6; spec rule 10; our notes option A). Pure: no GMod globals
-- (tests/test_bossfinish.lua). Under GMod: include("kh2sora/core/bossfinish.lua"); LuaJIT: require.
--
-- KH2's boss finish is two mission events, both read by builder/boss/evcam.py (one event frame = 2 GFR at speed 1, EXE; their
-- clock runs on slowed time):
--   re_deadboss (DATA msn/us/<mission>.bar, "-0a": the same bytes in 37 missions): a flash (fade type 5, "from white", frame 0, one frame),
--     everybody frozen to frame 52 (no character update, EXE), then normal, the whole game at 0.1 from frame 63 on
--     (EXE), a blur trail from frame 64. Camera: Sora, from frame 25 on the boss, from 52 on nearer with a shake.
--   re_deadboss2 (DATA 00battle.bin; EXE: starts when 4 frames of the first are left, so its return to normal speed never comes):
--     0.1 all through, Sora from above, from frame 6 the fade to white. Both end under full white.
--   Real time: PUBLIC, two recordings (Data 349.95 s, Story 308.45 s), frame by frame: cuts at 51, 105 and 310 GFR, white from 420 to 547.
-- Sound: system sound 23 of se000 at the start (DATA mission header +0x14, EXE). At HP 0 the boss class (EXE) starts effect 0
-- of his file, and its death routine starts his act "dead" (EXE; core/bossrun.lua hit_boss): Roxas' plays
-- voice 9 5, motion 132 in the air (where a finisher's blow has just put him, D-BOSS-72), 131 on the ground, hangs, waits 30 of its own time,
-- then motion speed 0.05 (DATA script L35294 / L35318). He keeps his Keyblades.
-- A GMod server cannot slow the whole game for one fight: HIS object (the act "dead" and his motion: BossObj.update with that frametime, drawn
-- by motion records) and the fighters who are still in (sh_move.lua steps them on this time, D-BOSS-71) run on the scene's game speed; everybody
-- else keeps theirs. The cameras, the flash, the white, the sound and the blur are on those fighters' screens only (D-BOSS-23, D-BOSS-70).
--   BossFinish.scale(gfr) -> the scene's game speed at that GFR: 0 (frozen), 1, 0.1
--   BossFinish.game(gfr) -> GFR of game time that have run by then (scale's sum)
--   BossFinish.lag(gfr, dt) -> s   how much of the last dt seconds (real) before that GFR the scene did not run
--   BossFinish.held(t0, now) -> gfr | nil   a fighter's own scene (its start t0, 0 = none): he is in it until the full white, by the time alone
--   BossFinish.tick(t0, now, dt) -> GFR of the scene's time that run in the dt seconds from now on | nil: not in it
--   BossFinish.keys(mem, n, keys, on) -> keys   his buttons on command n (mem = his own table, {}): none while on; one still down when the scene
--       ends does nothing until it was let go. The same n again (a client's prediction runs commands again) = the same answer
--   BossFinish.cam(gfr) -> 1 | 2, clock | nil   which of the two events shows, and its own time (GFR)
--   BossFinish.on(list, clock[, keys]) -> whom, since | nil   gen finish[i].on: whom that camera goes with (1 the player, 2 the boss) and from when. keys (the four newest
--       bosses, D-BOSS-658): from when the camera's own key there counts, a whole 1/512 s up to 0.12 GFR earlier. KH2 has whole GFR only, where both come together; a picture
--       that fell between them had the boss's shot round Sora
--   BossFinish.start(run, t0, cores) -> fin   run = core/bossrun.lua's (its fight is over), t0 = the server time, cores =
--     { BossObj =, BossRun = } (sv_boss.lua's; LuaJIT may leave it out). The act "dead" started at the hit; its first
--     slice runs here, at the kill, on both hit paths (Task 7 pre-live 1b; GUESS that KH2's event freezes him after the
--     death routine's act start). His death burst starts here too (plan 5 Task 6): element 0 of his file bound on him, type
--     3 = it runs through the freeze (EXE: the death routine, then EXE(him, 0, 1, 0, 0) and fx+8 = 3);
--     no such element: none. fin.recs = the frozen record ({slot, set, start, f0, speed}, core/bossdraw.lua)
--   BossFinish.advance(fin, now, each) -> { new records }, done   (each(g), optional: called after every scene frame, g =
--     its GFR from the start: sv_boss.lua takes that frame's events, plan 5 Task 4)   one object update per GFR up to `now` at the scene's speed;
--     a boss without the act "dead": his motion only (BossObj.tick: no script), the same speeds
--   BossFinish.screen(gfr, boss) -> {flash = 0..1 white, white = 0..1, blur = bool, done = bool}   gfr = KH2 frames since the finish
--   BossFinish.who(fight) -> {id, ...}   the fighters still in the fight (core/bossfight.lua), in their order
local bit = bit or require("bit")
local BossDraw
local WhiteFade
if include then BossDraw, WhiteFade = include("kh2sora/core/bossdraw.lua"), include("kh2sora/core/whitefade.lua")
else BossDraw, WhiteFade = require("kh2sora.core.bossdraw"), require("kh2sora.core.whitefade") end
-- the server's cores: sv_boss.lua passes its own (Task 7 pre-live 1c: under GMod an include() runs a file again, new
-- module tables); LuaJIT tests may leave them out (require returns the loaded ones)
local function cores(c)
	if c and c.BossObj and c.BossRun then return c.BossObj, c.BossRun end
	assert(not include, "BossFinish.start: pass { BossObj =, BossRun = } (sv_boss.lua's cores)")
	return require("kh2sora.core.bossobj"), require("kh2sora.core.bossrun")
end

local BossFinish = {}

local GFR = 60
-- GFR of real time from the start (event frame x 2 to 126; from there on PUBLIC, the two recordings above, both the same to 2 GFR)
BossFinish.FLASH = 2         -- event frame 0, one frame: fade type 5 (white: OpenKH's name, PUBLIC; the recordings show it)
BossFinish.FREEZE_END = 104  -- event frame 52: freeze off
BossFinish.SLOW_AT = 126     -- event frame 63: speed 1.0 -> 0.1
BossFinish.BLUR_ON = 144     -- event frame 64: blur trail on
BossFinish.SECOND = 310      -- the second event begins
BossFinish.FADE = 420        -- its frame 6: the fade to white
BossFinish.WHITE = 547       -- full white
BossFinish.END = 577         -- ours: 0.5 s of white (KH2 loads the next scene here, 1.45 to 1.7 s); he is gone, the fighters are free
BossFinish.DONE = 614        -- the picture is back: 37 GFR, as the Data fight's next scene comes (PUBLIC, 360.5 to 361.15 s)
BossFinish.SLOW = 0.1        -- DATA: the event's game speed
BossFinish.SOUND = "boss_finish" -- gen/sounds.lua ui name of se000 #23 (DATA; builder mine_misc.py SYSTEM)

function BossFinish.scale(g)
	if g < BossFinish.FREEZE_END then return 0 end
	if g >= BossFinish.SLOW_AT then return BossFinish.SLOW end
	return 1
end
function BossFinish.game(g)
	return math.max(0, math.min(g, BossFinish.SLOW_AT) - BossFinish.FREEZE_END) + math.max(0, g - BossFinish.SLOW_AT) * BossFinish.SLOW
end

function BossFinish.lag(g, dt)
	local from = g - dt * GFR
	return dt - (BossFinish.game(g) - BossFinish.game(from) + math.max(0, -from)) / GFR
end

local EARLY = 0.25 -- s: how far ahead of now a start may lie (his frames run one GFR ahead, a client's clock a little behind)
function BossFinish.held(t0, now)
	if not t0 or t0 <= 0 or now < t0 - EARLY then return nil end
	local g = (now - t0) * GFR
	if g >= BossFinish.END then return nil end
	return math.max(0, g)
end

function BossFinish.tick(t0, now, dt)
	local g = BossFinish.held(t0, now)
	return g and BossFinish.game(g + dt * GFR) - BossFinish.game(g) or nil
end

local KEPT = 128 -- commands a client may run again (ours: 2 s at 66 a second)
function BossFinish.keys(mem, n, keys, on)
	local at = mem.at or {}
	mem.at = at
	local down = n > 0 and at[n] or nil -- the buttons that are still down from the scene, this command's
	if not down then
		down = on and keys or bit.band(at[n - 1] or mem.down or 0, keys)
		if n > 0 then mem.down, at[n], at[n - KEPT] = down, down, nil end
	end
	return on and 0 or bit.band(keys, bit.bnot(down))
end

local LAST1, FADE2 = 146, 12 -- the events' own GFR when the second begins (4 frames of 77 left, EXE) and when its fade does (DATA frame 6)
function BossFinish.cam(g)
	if g >= BossFinish.END then return nil end
	if g < BossFinish.SLOW_AT then return 1, math.max(0, g) end
	if g < BossFinish.SECOND then
		return 1, BossFinish.SLOW_AT + (g - BossFinish.SLOW_AT) * (LAST1 - BossFinish.SLOW_AT) / (BossFinish.SECOND - BossFinish.SLOW_AT)
	end
	return 2, (g - BossFinish.SECOND) * FADE2 / (BossFinish.FADE - BossFinish.SECOND)
end
function BossFinish.on(list, clock, keys)
	local who, since
	for _, r in ipairs(list or {}) do
		if (keys and math.floor(r[1] * 512 / GFR) * GFR / 512 or r[1]) <= clock then who, since = r[2], r[1] end
	end
	return who, since
end

-- one step of his object at game speed k (0 = frozen: nothing runs), then his drawn motion at the speed of the next GFR
local function step(fin, k, draw_k)
	local o = fin.run.boss
	local BossObj = fin.BossObj
	if k > 0 then
		fin.run.fight.frametime = k -- trap_frametime (core/bdxcall/math.lua): the act's waits run on the scene's time
		if fin.run.dead_act then BossObj.update(o, k, fin.run.world) else BossObj.tick(o, k, fin.run.world) end
		fin.run.fight.frametime = 1
	end
	local st = BossDraw.now(o)
	if st then st.speed = st.speed * draw_k end
	local rec = BossDraw.anchor(o.def, fin.rec, st, fin.t0 + fin.g / GFR)
	if rec then fin.rec = rec end
	return rec
end

function BossFinish.start(run, t0, c)
	local BossObj, BossRun = cores(c)
	local fin = { run = run, t0 = t0, g = 0, rec = nil, recs = {}, BossObj = BossObj, BossRun = BossRun }
	BossRun.begin_tick(run)
	BossObj.fx_start(run.boss, 0, "death") -- plan 5 Task 6: his burst (header); the act "dead" itself was started at the hit
	-- Task 7 pre-live 1b: the act "dead"'s first slice runs here, at the kill, before the freeze, whichever path beat him
	-- (a Sora's hit between two thinks, a reaction-command strike inside one; core/bossrun.lua runs no frame of his after
	-- HP 0). Only the act, no motion step (GUESS: KH2 starts the act in the death routine EXE and the event's
	-- freeze holds his update from the next frame; D-BOSS-23)
	if run.dead_act then BossObj.act_update(run.boss) end
	local rec = step(fin, 0, BossFinish.scale(0))
	if rec then fin.recs[#fin.recs + 1] = rec end
	return fin
end

function BossFinish.advance(fin, now, each)
	local out = {}
	local target = math.min(BossFinish.END, math.floor((now - fin.t0) * GFR + 1e-6))
	if fin.g < target then fin.BossRun.begin_tick(fin.run) end
	while fin.g < target do
		local k = BossFinish.scale(fin.g)
		fin.g = fin.g + 1
		local rec = step(fin, k, BossFinish.scale(fin.g))
		if rec then out[#out + 1] = rec; fin.recs[#fin.recs + 1] = rec end
		if each then each(fin.g) end
	end
	return out, fin.g >= BossFinish.END
end

BossFinish.BACK = BossFinish.DONE - BossFinish.END
local WHITE = { from = BossFinish.FADE, full = BossFinish.WHITE, hold = BossFinish.END, done = BossFinish.DONE }
-- KH2's flash is longer and fuller for every boss; the ones published before keep the look they were approved with (D-BOSS-561)
local KH2_FLASH = { saix = true, xaldin = true, xigbar = true, larxene = true }
function BossFinish.screen(gfr, boss)
	local flash = KH2_FLASH[boss] and WhiteFade.from(gfr, BossFinish.FLASH) or math.max(0, 1 - gfr / BossFinish.FLASH)
	return { flash = flash, white = WhiteFade.at(WHITE, gfr), blur = gfr >= BossFinish.BLUR_ON and gfr < BossFinish.END,
		done = gfr >= BossFinish.DONE }
end
function BossFinish.who(fight)
	local out = {}
	for _, id in ipairs(fight and fight.ids or {}) do
		local f = fight.f[id]
		if f and f.in_fight then out[#out + 1] = id end
	end
	return out
end

return BossFinish
