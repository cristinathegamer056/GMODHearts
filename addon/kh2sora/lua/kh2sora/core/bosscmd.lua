-- A boss fight's reaction commands and command-menu overrides, per fighter (plan 3 Task 5). Pure: no GMod globals.
-- Under GMod: include("kh2sora/core/bosscmd.lua"); LuaJIT: require("kh2sora.core.bosscmd").
--
-- What KH2 does (Steam PC exe, EXE re: = RVAs; DATA = Roxas' own files, read through the player's build):
--   * The reaction slot (the player's command record player+0xDD0, slot 1: EXE) is filled each frame by
--     the reaction search (EXE): among others every object's reaction collision rows (type 5; the row's
--     word at +2 is the command id, EXE) whose group is on (motion range 4 [group]: EXE case 4
--     -> EXE; tested EXE) and that touch the player's body. Roxas: one row, group 14, command 675
--     (Reversal), a ball r 300 cm, 115 cm over his feet (DATA B_EX390.mdlx collision); range 4 [14] is in slot 246
--     GFR 19..49 (DATA B_EX390.mset), the motion of his act atk_torikaeshi ("take back").
--   * command_override_top (EXE): the four slots of the command menu get four ids, aimed
--     at the boss, priority 100. Roxas calls it EVERY frame while the player is captured in his act atk_duelbaut_a
--     (the clash; DATA script): 672 (The End) in one slot it drew at random (trap_random_get 4), 104 ("?") in the
--     others, while the player's captured motion has range 4 (Data) / 3 (Story) on; outside that window four 104s.
--   * Pressing a reaction command runs the boss script's REACTION_CALLBACK (trigger 11; EXE
--     -> EXE) with (the player, the command id, the aim record). Roxas: 672 -> act rc_duelbaut, 675 -> act
--     rc_slideturn (DATA script).
--   * cmd 672 has the Require gate (03system cmd Flags bit 6, Require 672: usable only while the player's motion has
--     range 26 = 672, EXE); his clash capture motion AR11 has it (DATA). cmd 104 has
--     Execute 0 (DATA).
--
-- Ours (spec rule 8, decided s15): only the fighter he is attacking gets a reaction command or an override. The glue
-- (core/bossrun.lua) decides who that is; this file keeps what each fighter has and checks a press against it.
--   BossCmd.offer(fight, who, cmd, slot[, key]) -> ok, why   slot 0 = the reaction slot, 1..4 = the command menu's four rows.
--       why: "out" (not a fighter now: rule 5), "cmd" (no command), "slot". An offer lives while it is renewed: KH2
--       searches / overrides every frame. GUESS (EXE, how long an override lasts, not read): an offer not
--       renewed in the next frame goes (BossCmd.STALE frames).
--       key: what goes on while it is offered (BossRun: his motion's start, the capture), for a late press
--   BossCmd.offer(fight, who, cmd, BossCmd.ATTACK, nil, count)   a command in Attack's own row with its count (command_override's slot 0: EXE put it in place
--       of the row whose icon is 1; DATA 03system cmd 1 Attack). why "count": none left, the row is Attack's again (ours: EXE dims only a command of Execute 3 at 0, and KH2's one
--       script with a count does not ask at 0). It lives beside the others: its press takes nothing of theirs and theirs nothing of it. A late press does not count: it is there as long as
--       the script says so, so what is gone was used up or lost
--   BossCmd.offer(fight, who, cmd, 0, key, nil, ball)   ball = the attack of his that carries the command: its sign flies with it
--   BossCmd.reaction(fight, who) -> { cmd, key, ball .. } | nil   what stands in his reaction slot now
--   BossCmd.attack(fight, who) -> cmd, count   what stands in his Attack row (0, 0 = Attack)
--   BossCmd.top(fight, who, ids[, key])   the four rows at once (command_override_top)
--   BossCmd.take(fight, who, cmd, slot[, late, key]) -> ok, why   the fighter pressed it ("over" once HP is 0 or nobody is in, B8): ok only if exactly that command is offered
--       to him in that slot now; why "out" | "none" (nothing there) | "cmd" (another command there) | "nothing" (a row
--       whose command has Execute 0, i.e. 104 "?": GUESS, KH2's top-row path for it not read: the press does nothing, the
--       row stays). A taken command clears every offer of that fighter (KH2: the used one is gone; the script decides
--       what comes next).
--       late (frames, D-BOSS-94): a command that went at most so long ago counts as well, while key is still the same: the player pressed it
--       while it was on his screen. -> true, how many frames late. Never a 104. Without late: only what is there now
--       veto() -> why | nil: asked last, about a press that would count: a reason refuses it and the offer stays (core/bossrun.lua)
--   BossCmd.late_frames(ping) -> frames   how late a press may come that was made while the command was on his screen; ping in s. The news that it is gone needs half
--       a ping, his press the other half; both are reliable messages, and one of those waits until the last one is confirmed, up to a ping each (GUESS from the
--       live times: the presses came in two groups a ping apart). So LATE_WAYS pings, and LATE_SLACK for the ticks, pictures and packets between; never over
--       LATE_MAX. An honest client never presses what is not on its screen (cl_bosshud.lua), so this limit is only for one that lies
--   BossCmd.tick(fight)   once per KH2 frame, after the scripts ran: drops stale offers and every offer of an out fighter
--   BossCmd.view(fight, who) -> rc, t1, t2, t3, t4   what his client shows (0 = nothing; t1..t4 all 0 = no override)
--   BossCmd.key(fight, who) -> string   the view as one string, and ",<cmd>x<count>" while Attack's row is taken (the glue sends it when it changed)
--   BossCmd.hud_shows(o) -> bool   the boss HP bar (o = { feature, fighter = I was a fighter, in_fight = still in,
--       state = the fight's "on" | ... }): fighters only (spec 4.4); a watcher never (an out fighter is a watcher)
--   BossCmd.NAME[cmd]   the command's text where the bake has none (PUBLIC: KH2's English names; DATA sys.bar ids
--       1192 / 20094 / 1283 = MessageId & 0x7FFF of cmd rows 675 / 672 / 104)
-- The held fighter (plan 4 Task 7; spec analysis behaviour.md (b) 3, D-BOSS-21). KH2 puts the player into the capture motion
-- (obj_motion_capture: a motion of the boss's own file, DATA B_EX390.mset 252..256 for Roxas; the capture bit EXE
-- EXE) and the player plays it, not his own control. Ours: core/bossrun.lua BossRun.holds says who is held in what;
-- sv_boss.lua tells each player (NW2 vars), sh_move.lua stops his own movement / attacks, sh_anim.lua draws the motion.
--   BossCmd.hold_sync(book, holds) -> changes   book = {[id] = key} what each player was told last (the glue keeps it);
--       holds = BossRun.holds; changes = { { id, slot, n, t, len } } for each id whose hold changed (a new capture: another
--       slot or capture count n), a release = slot 0 (no longer in holds: the motion ended, he is out, the fight is over)
--   BossCmd.hold_clear(book) -> changes   every held id released (the fight ends: won, lost, left, error, switch off)
--   BossCmd.hold_frame(len, t0, now) -> frame, cycle   the drawn frame of a hold that started at t0 (s): 60 GFR/s (EXE
--       EXE: one motion frame per GFR), held on its last frame (DATA: the five have loop_top = len, no loop)
--   BossCmd.hold_seq(boss, slot) -> "<boss>_cap<slot>"   the sequence on Sora's models (builder/gmod/bosscap.py seq_name)
--   Plan 4 Task 7b (GMod units, pure; sv_boss.lua / cl_boss.lua):
--   BossCmd.hold_white(now, wo, wo_n, wi, wi_n) -> alpha 0..1   the white of func_screen_whiteout / whitein (the fader EXE
--     EXE, its step EXE): out from server time wo in wo_n even steps, the first on its own first frame (0: white
--     at once); back from wi: two white frames (EXE +0x104 = 1), then wi_n steps down, the last one is 0. wi alone (wo 0) is
--     white from wi. wo / wi <= 0 = never; an older wi than wo is over
--   BossCmd.white_seen(st, now, wo, wi) -> wo, wi   the same times for this client (st = {} kept by it): each begins with the
--     first frame drawn at or after it, so neither a late message nor a slow PC skips KH2's three white frames (ours). Told more than
--     WHITE_LATE s late: left as it is
--   BossCmd.CAM_WHITE[name] = { after, frames }   the whitein inside his camera motion of that name (DATA B_EX390.a.us, type 22 "80", event
--     op 0x12 {1, 4, 5}: EXE type 5 = the fader to EXE with 4, x 2 frames). after = KH2 frames from the capture
--     (FOOTAGE: one frame of the new picture, then white). "00" and "10" have none
--   BossCmd.cam_text({ t, x, y, z, yaw, name[, cancel, ease] }) -> string, BossCmd.cam_read(string) -> the same | nil   a camera his
--     script started on a fighter, as ONE network value (its parts can never arrive apart). t = start, cancel = when the script ended it
--     (0 = not): server times, rounded to 32 bits like the hold's NW2Floats, so both begin in the same picture
--   BossCmd.hold_root(root, frame) -> left, up, ahead (cm), yaw (rad)   how far the capture motion itself has taken him
--   BossCmd.hold_view(me, boss, yaw) -> eye, look   the held fighter's camera (GUESS framing: KH2 runs a camera motion
--     from the boss's files, obj_camera_start "00" / "80" / "10", not in the build): from his side of the pair, off the
--     line between them, looking at their middle. me / boss = feet {x, y, z}; yaw = his GMod facing (used when on one spot)
--   BossCmd.release_spot(px, py, bx, by, rp, rb, yaw) -> x, y   where a released fighter stands (flat): out of the boss's
--     body (rp + rb + RELEASE_GAP from his centre), along the line from the boss; on one spot: back from his facing. Ours
-- No other core file but the names in core/mobrows.lua: the client loads this one for hud_shows / NAME / hold_frame. A fight = core/bossfight.lua's table (fight.f[id]
-- .in_fight = rule 5's "still in").
local BossCmd = {}

local BossFight = { is_in = function(fight, id) local f = fight.f and fight.f[id]; return f ~= nil and f.in_fight end }
-- core/bossfight.lua's BossFight.state ~= "on", read the same way: HP 0, or nobody in (B8)
function BossFight.over(fight)
	if fight.hp_zero then return true end
	for _, f in pairs(fight.f or {}) do if f.in_fight then return false end end
	return true
end

BossCmd.STALE = 1 -- frames an offer outlives its last renewal (GUESS, see the header)
BossCmd.LATE_WAYS, BossCmd.LATE_SLACK, BossCmd.LATE_MAX = 3, 0.1, 0.7 -- pings, s, s (ours): 200 ms is the longest line that gets all of it
BossCmd.RC = 0 -- the reaction slot
BossCmd.ATTACK = 5 -- Attack's own row (KH2's slot 0)
BossCmd.ROWS = 4 -- the command menu's top rows (EXE: four)
BossCmd.NOTHING = { [104] = true } -- DATA 03system cmd 104: Execute 0
-- the prompt on the target while a command is offered: groups of tt0field 'fiel' (DATA 03system cmd Mark: 675 = 5 -> EXE table EXE = 58; its going =
-- id - 1; "PUSH!" = 77 and the button 30 high on it: EXE). 672 (The End) is a menu row, no reaction: none
-- Axel's: Mark 3 / 4 / 8 -> 54 / 56 / 64 in the same table; EXE puts a button and a "PUSH!" (64: 80) on 58 to 66 only, so 54 and 56 have none
BossCmd.MARK = { [675] = { on = 58, off = 57, push = 77, button = 30, curve = true },
	[664] = { on = 58, off = 57, push = 77, button = 30, curve = true }, -- (Sephiroth's Block: DATA cmd Mark 5, as 675.
	-- curve: KH2's own way through its frames (core/hudseq.lua exact). With it every sign is the marks' half size at 60 frames a second: FOOTAGE, two Blocks (PS3), Reversal, Burst Frontier,
	-- Clear Light (PS4). With the sine Block had looked 1.5 x as wide as a half at each picture: it was only further on)
	[444] = { on = 54, off = 53, curve = true }, [490] = { on = 56, off = 55, curve = true },
	[443] = { on = 64, off = 63, push = 80, button = 30, curve = true, at = { 666, 550, 150 } },
	-- Heartless and Nobodies: Mark 1 (24) and 2 -> 50 and 52 in the same table: the big triangle that closes round it, no button and no "PUSH!". FOOTAGE (PS4, Cyclone and
	-- three Reversals, by the distance of its lines): the marks' half size and KH2's own curve at 60 frames a second, as the bosses' signs (decided, 2026-12-26, beside KH2)
	[24] = { on = 50, off = 49, curve = true }, [35] = { on = 52, off = 51, curve = true }, [105] = { on = 52, off = 51, curve = true }, [676] = { on = 52, off = 51, curve = true },
	[269] = { on = 52, off = 51, curve = true }, [301] = { on = 52, off = 51, curve = true }, [37] = { on = 54, off = 53, curve = true },
	[300] = { on = 54, off = 53, curve = true }, [427] = { on = 54, off = 53, curve = true }, -- (Mark 3 both: DATA cmd)
	-- Mark 7 and 8 (DATA cmd; EXE [7] = 62, [8] = 64; EXE: 62 has "PUSH!" 79, 64 has 80, both the button)
	[36] = { on = 64, off = 63, push = 80, button = 30, curve = true }, [480] = { on = 62, off = 61, push = 79, button = 30, curve = true },
	[285] = { on = 62, off = 61, push = 79, button = 30, curve = true }, [34] = { on = 52, off = 51, curve = true }, [69] = { on = 52, off = 51, curve = true }, [331] = { on = 52, off = 51, curve = true },
	-- Saix's, Xaldin's, Xigbar's and Larxene's (DATA 03system cmd Mark; EXE [6] = 60; EXE: 60 has "PUSH!" 78). Jump (647) stands in Attack's row: no sign
	[493] = { on = 58, off = 57, push = 77, button = 30, curve = true }, [658] = { on = 60, off = 59, push = 78, button = 30, curve = true },
	[659] = { on = 62, off = 61, push = 79, button = 30, curve = true }, [649] = { on = 52, off = 51, curve = true }, [682] = { on = 56, off = 55, curve = true },
	[491] = { on = 64, off = 63, push = 80, button = 30, curve = true }, [492] = { on = 54, off = 53, curve = true },
	[597] = { on = 62, off = 61, push = 79, button = 30, curve = true }, [598] = { on = 62, off = 61, push = 79, button = 30, curve = true } }
BossCmd.GOES_ON = 427 -- Rising Sun's next dive: offered also when its first enemy is gone
-- at: the sign's place, cm to his left, up, ahead: KH2 puts it on the type 3 collision row of the command's own group (EXE,
-- EXE). Only group 21 has one (DATA B_EX110_LV99.mdlx row 38: 666, -430, -150, ph 120), and Sora is there by then (FOOTAGE,
-- 57.68 s); else his lock-on part, group 0
-- So Learn's sign is on Xaldin, not on the lance that is near (DATA B_EX130_LV99.mdlx: one type 3 row). A command on a ball that flies: on the ball (EXE). On
-- another body than the one that leads, or on a ball, the server says where (BossRun.sign_at, net "kh2sora_boss_mark"):
--   BossCmd.mark_push(list, t, whose, x, y, z)   one place of it, at server time t; whose = a number that is another one for another body or ball
--   BossCmd.mark_at(list, t) -> x, y, z | nil   where it is drawn at t: between two places of the same one; nil: nothing heard of it for MARK_OLD s
BossCmd.MARK_OLD, BossCmd.MARK_KEEP = 0.5, 32 -- s, places (ours)
function BossCmd.mark_push(l, t, whose, x, y, z)
	local n = #l
	if n > 0 and t <= l[n].t then return end -- (they may overtake each other)
	if n >= BossCmd.MARK_KEEP then table.remove(l, 1) end
	l[#l + 1] = { t = t, whose = whose, x, y, z }
end
function BossCmd.mark_at(l, t)
	local n = #l
	if n == 0 or t - l[n].t > BossCmd.MARK_OLD then return nil end
	local i = n
	while i > 1 and l[i].t > t do i = i - 1 end
	local a, b = l[i], l[i + 1]
	if l[n].whose ~= a.whose then -- (it has gone over to another one: there at once)
		repeat i = i + 1 until l[i].whose == l[n].whose
		a, b = l[i], nil
	end
	local k = b and b.whose == a.whose and math.max(0, math.min((t - a.t) / (b.t - a.t), 1)) or 0
	if k == 0 then return a[1], a[2], a[3] end
	return a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k
end
-- "COMBO!" over the row: 03system cmd Flags bit 3 (EXE); of the bosses' commands only Clear Light has it (DATA)
function BossCmd.combo(row) return row ~= nil and row.flags ~= nil and math.floor(row.flags / 8) % 2 == 1 end
BossCmd.LIT = 1.03 -- s a used command stays in the slot (PUBLIC: measured twice, +-0.03; KH2's rule not traced)
BossCmd.LIT_OF = { [444] = 1.23, [443] = 3.2 } -- those that stay longer (FOOTAGE: Data Axel, 1.23 once and 1.2 twice until the next one took its place; 3.2 three times)
-- .. and one that stays while Sora is in these motions of the boss's file, then goes with them, whatever time that is. Block: 252 waits for the blow, 253 stops it (FOOTAGE: five times,
-- 82 to 84 GFR after the blow; DATA N_HB630.mset 253: 80)
-- Duel Stance: while the duel waits (252); The End pressed (253): gone at once; not pressed: LIT_AFTER s more, past the blow (FOOTAGE W53: 47.42 to 49.03 s)
BossCmd.LIT_HELD = { [664] = { [252] = true, [253] = true }, [301] = { [252] = true }, [682] = { [252] = true }, -- (Merge: the whole hold, gone with the cut back: FOOTAGE Data Larxene, 213.9 to 219.2 s)
	[493] = { [252] = true }, [658] = { [253] = true }, [659] = { [254] = true } } -- (Saix's claymore: each until the next one or the end of the hold: FOOTAGE Data Saix, 440 to 444.8 s)
BossCmd.LIT_AFTER = { [301] = 1.6 }
BossCmd.NAME = { [672] = "The End", [675] = "Reversal", [104] = "?", -- PUBLIC (header)
	[444] = "Burst Frontier", [490] = "Overtaker", [443] = "Clear Light", -- Axel's, PUBLIC
	[664] = "Block", -- Sephiroth's, PUBLIC
	[649] = "Learn", [647] = "Jump", [493] = "Berserk", [658] = "Eclipse", [659] = "Magna Storm", [682] = "Merge", -- Xaldin's, Saix's, Larxene's (PUBLIC; DATA cmd MessageId in msg/us/sys.bar)
	[491] = "Break", [492] = "Warp Snipe", [597] = "Warp Snipe", [598] = "Warp Snipe", -- Xigbar's, the same
	-- Large Body, Hook Bat, Rapid Thruster, Samurai: those that follow another command have no row of their own on the enemy (PUBLIC; DATA msg/us/sys.bar 1182 .. 1184 for 35 to 37)
	[35] = "Guard", [36] = "Kickback", [37] = "Full Swing", [480] = "Full Swing", [105] = "Bat Cry", [676] = "Bat Cry", [269] = "Speed Trap", [285] = "Aero Blade",
	[301] = "Duel Stance", [302] = "The End" }
-- The capture motions of the enemy's file that a command begins with (DATA the REACTION_CALLBACK of M_EX050, 520, 660, 760, 910.bdx): a build without one of them does not offer it. Rising
-- Sun: all it goes through, or he would be let go in the middle of the air
BossCmd.NEEDS = { [35] = { 252 }, [36] = { 254 }, [37] = { 255 }, [480] = { 255 }, [105] = { 252 }, [676] = { 252 }, [269] = { 252 }, [285] = { 253 }, [300] = { 252, 253, 254 },
	[427] = { 253, 254 }, [301] = { 252 }, [302] = { 253 } }
-- Heartless and Nobodies: each kind's own (core/mobrows.lua cmds: 69 and 24 Reversal, 34 Cyclone, 331 Wind Dance), so a later kind needs no line here
local MobRows
if include then MobRows = include("kh2sora/core/mobrows.lua") else MobRows = require("kh2sora.core.mobrows") end
for _, r in pairs(MobRows.ROWS) do for id, name in pairs(r.cmds) do BossCmd.NAME[id] = name end end

local function state(fight)
	local s = fight.cmd
	if not s then
		s = { frame = 0, by = {}, past = {} }
		fight.cmd = s
	end
	return s
end
BossCmd.state = state

local function mine(s, who)
	local m = s.by[who]
	if not m then m = {}; s.by[who] = m end
	return m
end

-- an offer that is over, kept for a press that is still on its way
local function over(s, who, slot, e)
	if BossCmd.NOTHING[e.cmd] or slot == BossCmd.ATTACK then return end
	local p = s.past[who]
	if not p then p = {}; s.past[who] = p end
	p[slot] = e
end

function BossCmd.late_frames(ping)
	return math.min(BossCmd.LATE_WAYS * math.max(ping, 0) + BossCmd.LATE_SLACK, BossCmd.LATE_MAX) * BossCmd.GFR_PER_SECOND
end

function BossCmd.offer(fight, who, cmd, slot, key, count, ball)
	if not (who and BossFight.is_in(fight, who)) then return false, "out" end
	if not cmd or cmd <= 0 then return false, "cmd" end
	slot = slot or BossCmd.RC
	if slot < 0 or slot > BossCmd.ATTACK then return false, "slot" end
	if slot == BossCmd.ATTACK and (count or 0) <= 0 then return false, "count" end
	local s = state(fight)
	local m = mine(s, who)
	if m[slot] and m[slot].cmd ~= cmd then over(s, who, slot, m[slot]) end
	m[slot] = { cmd = cmd, frame = s.frame, key = key, count = count, ball = ball }
	return true
end

function BossCmd.top(fight, who, ids, key)
	local ok = true
	for i = 1, BossCmd.ROWS do
		if not BossCmd.offer(fight, who, ids[i], i, key) then ok = false end
	end
	return ok
end

local function live(s, e) return e ~= nil and e.frame >= s.frame - BossCmd.STALE end

function BossCmd.take(fight, who, cmd, slot, late, key, veto)
	-- boss fix wave B8: no press once the fight is over (HP 0 or every fighter out): "over"
	if BossFight.over(fight) then return false, "over" end
	if not (who and BossFight.is_in(fight, who)) then return false, "out" end
	local s = state(fight)
	local m = s.by[who]
	local e = m and m[slot or BossCmd.RC]
	local by = 0
	if not live(s, e) or e.cmd ~= cmd then
		local p = late and s.past[who] and s.past[who][slot or BossCmd.RC]
		by = p and s.frame - p.frame - BossCmd.STALE
		if not (p and p.cmd == cmd and p.key == key and by <= late) then return false, live(s, e) and "cmd" or "none" end
	end
	if BossCmd.NOTHING[cmd] then return false, "nothing" end
	local no = veto and veto()
	if no then return false, no end
	if slot == BossCmd.ATTACK then m[slot] = nil
	else s.by[who], s.past[who] = m and m[BossCmd.ATTACK] and { [BossCmd.ATTACK] = m[BossCmd.ATTACK] } or nil, nil end
	return true, math.max(by, 0)
end

-- the key of the offer that a press of cmd is for: what is on his screen, else the one that went last | nil (whose it is: core/bosskin.lua)
local function entry(fight, who, cmd, slot) -- the offer that a press answers, a late one too
	local s = state(fight)
	slot = slot or BossCmd.RC
	local e = s.by[who] and s.by[who][slot]
	if not (live(s, e) and e.cmd == cmd) then e = s.past[who] and s.past[who][slot] end
	return e and e.cmd == cmd and e or nil
end
function BossCmd.key_of(fight, who, cmd, slot)
	local e = entry(fight, who, cmd, slot)
	return e and e.key or nil
end
-- the attack it was offered on (core/bossrun.lua offer_ball) | nil: his body
function BossCmd.ball_of(fight, who, cmd, slot)
	local e = entry(fight, who, cmd, slot)
	return e and e.ball or nil
end

function BossCmd.tick(fight)
	local s = state(fight)
	s.frame = s.frame + 1
	for who in pairs(s.past) do if not BossFight.is_in(fight, who) then s.past[who] = nil end end
	for who, m in pairs(s.by) do
		if not BossFight.is_in(fight, who) then
			s.by[who] = nil
		else
			local any = false
			for slot = 0, BossCmd.ATTACK do
				if m[slot] and not live(s, m[slot]) then over(s, who, slot, m[slot]); m[slot] = nil end
				if m[slot] then any = true end
			end
			if not any then s.by[who] = nil end
		end
	end
end

function BossCmd.view(fight, who)
	local s = state(fight)
	local m = who and BossFight.is_in(fight, who) and s.by[who]
	if not m then return 0, 0, 0, 0, 0 end
	local function c(slot) local e = m[slot]; return live(s, e) and e.cmd or 0 end
	local t1, t2, t3, t4 = c(1), c(2), c(3), c(4)
	if t1 == 0 or t2 == 0 or t3 == 0 or t4 == 0 then t1, t2, t3, t4 = 0, 0, 0, 0 end -- an override is all four rows
	return c(0), t1, t2, t3, t4
end

function BossCmd.reaction(fight, who)
	local s = state(fight)
	local e = who and BossFight.is_in(fight, who) and s.by[who] and s.by[who][BossCmd.RC] or nil
	return live(s, e) and e or nil
end

function BossCmd.attack(fight, who)
	local s = state(fight)
	local e = who and BossFight.is_in(fight, who) and s.by[who] and s.by[who][BossCmd.ATTACK]
	if not live(s, e or nil) then return 0, 0 end
	return e.cmd, e.count
end

function BossCmd.key(fight, who)
	local cmd, n = BossCmd.attack(fight, who)
	return table.concat({ BossCmd.view(fight, who) }, ",") .. (cmd ~= 0 and "," .. cmd .. "x" .. n or "")
end

function BossCmd.hud_shows(o)
	return (o and o.feature and o.fighter and o.in_fight and o.state == "on") and true or false
end

-- ---------------------------------------------------------------- the held fighter (plan 4 Task 7; header)
local function hold_key(h) return h.slot .. ":" .. h.n end

function BossCmd.hold_sync(book, holds)
	local out = {}
	for id, h in pairs(holds) do
		if h.slot and h.slot > 0 and book[id] ~= hold_key(h) then
			book[id] = hold_key(h)
			out[#out + 1] = { id = id, slot = h.slot, n = h.n or 0, t = h.t or 0, len = h.len or 0, of = h.of }
		end
	end
	for id in pairs(book) do
		local h = holds[id]
		if not (h and h.slot and h.slot > 0) then
			book[id] = nil
			out[#out + 1] = { id = id, slot = 0, n = 0, t = 0, len = 0 }
		end
	end
	return out
end

function BossCmd.hold_clear(book)
	local out = {}
	for id in pairs(book) do out[#out + 1] = { id = id, slot = 0, n = 0, t = 0, len = 0 } end
	for _, c in ipairs(out) do book[c.id] = nil end
	return out
end

BossCmd.GFR_PER_SECOND = 60 -- EXE (as core/clock.lua)
function BossCmd.hold_frame(len, t0, now)
	local f = (now - t0) * BossCmd.GFR_PER_SECOND
	if f < 0 then f = 0 end
	if len and len > 0 then
		if f > len then f = len end
		return f, f / len
	end
	return 0, 0
end

-- the capture motion's root at that frame (gen captures[slot].root, 0-based by GFR; Data Axel plan Task 9): KH2 moves his object with it (EXE
-- EXE), our sequences have it taken out -> left, up, ahead (KH cm, in the facing he was put in), yaw (rad, to the left)
function BossCmd.hold_root(r, f)
	local n = #r.z
	local a = math.max(0, math.min(math.floor(f), n))
	local b, k = math.min(a + 1, n), math.max(0, math.min(f - a, 1))
	local function at(t) return t[a] + (t[b] - t[a]) * k end
	return at(r.x), at(r.y), at(r.z), at(r.yaw)
end

function BossCmd.hold_seq(boss, slot) return tostring(boss) .. "_cap" .. tostring(slot) end

local function clamp01(v) if v < 0 then return 0 elseif v > 1 then return 1 end return v end
BossCmd.CAM_WHITE = { ["80"] = { 1, 8 } }
BossCmd.WHITE_LATE = 0.5 -- s (ours)
local EPS = 1e-3 -- frames
function BossCmd.hold_white(now, wo, wo_n, wi, wi_n)
	wo, wi = wo or 0, wi or 0
	local G = BossCmd.GFR_PER_SECOND
	if wi > 0 and wi >= wo and now >= wi then
		local g = (now - wi) * G + EPS
		if g < 2 then return 1 end
		if (wi_n or 0) <= 0 then return 0 end
		return clamp01(1 - (g - EPS - 1) / wi_n)
	end
	if wo <= 0 or now < wo then return 0 end
	if (wo_n or 0) <= 0 then return 1 end
	return clamp01(((now - wo) * G + 1) / wo_n)
end
local function seen(st, k, now, t)
	if not t or t <= 0 or now < t then return t or 0 end
	local s = st[k]
	if not s or s.t ~= t then
		s = { t = t, late = now - t }
		if s.late > BossCmd.WHITE_LATE then s.late = 0 end
		st[k] = s
	end
	return t + s.late
end
function BossCmd.white_seen(st, now, wo, wi)
	return seen(st, "wo", now, wo), seen(st, "wi", now, wi)
end

local function f32(t)
	local m, e = math.frexp(t)
	return math.ldexp(math.floor(m * 2 ^ 24 + 0.5), e - 24)
end
function BossCmd.cam_text(c)
	return ("%.17g|%.4f|%.4f|%.4f|%.4f|%.17g|%d|%s"):format(f32(c.t), c.x, c.y, c.z, c.yaw, f32(c.cancel or 0), c.ease and 1 or 0, c.name or "")
end
function BossCmd.cam_read(s)
	local t, x, y, z, yaw, cancel, ease, name = tostring(s or ""):match("^([^|]+)|([^|]+)|([^|]+)|([^|]+)|([^|]+)|([^|]+)|([01])|(.*)$")
	if not t then return nil end
	return { t = tonumber(t), x = tonumber(x), y = tonumber(y), z = tonumber(z), yaw = tonumber(yaw), cancel = tonumber(cancel), ease = ease == "1", name = name }
end

BossCmd.VIEW_DIST = 170 -- u: the side camera's distance from the pair's middle at least (GUESS, ours)
BossCmd.VIEW_UP = 60 -- u above the feet: the look point (GUESS, ours)
BossCmd.VIEW_RISE = 30 -- u: the eye above the look point (GUESS, ours)
BossCmd.VIEW_BACK = 0.45 -- of the distance: how far behind the held fighter's side (GUESS, ours)
BossCmd.VIEW_LEAD, BossCmd.VIEW_LIFT = 60, 20 -- u: how far the look point goes from the held fighter toward the boss, up at most (GUESS, ours)
function BossCmd.hold_view(me, boss, yaw)
	local dx, dy = boss.x - me.x, boss.y - me.y
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 1 then
		local r = math.rad(yaw or 0)
		dx, dy, len = math.cos(r), math.sin(r), 1
	end
	local ux, uy = dx / len, dy / len -- from him to the boss
	local sx, sy = -uy, ux -- his left
	-- between the two, but never farther from him than this: The End throws the boss up and away (p242), the held one stays in the picture
	local out = math.min(len / 2, BossCmd.VIEW_LEAD)
	local up = math.max(-BossCmd.VIEW_LIFT, math.min((boss.z - me.z) / 2, BossCmd.VIEW_LIFT))
	local d = math.max(BossCmd.VIEW_DIST, out * 2.4)
	local mx, my, mz = me.x + ux * out, me.y + uy * out, me.z + up + BossCmd.VIEW_UP
	local look = { x = mx, y = my, z = mz }
	local eye = { x = mx + sx * d - ux * d * BossCmd.VIEW_BACK, y = my + sy * d - uy * d * BossCmd.VIEW_BACK,
		z = mz + BossCmd.VIEW_RISE }
	return eye, look
end

--   BossCmd.free_spot(px, py, rp, blockers, yaw) -> x, y   (fix round 1, ours MP) the same against every blocker
--     { x, y, r } (the boss's body, the other fighters): a few passes, each pushing him out of the ones he is in
BossCmd.RELEASE_GAP = 2 -- u (ours)
BossCmd.FREE_PASSES = 4 -- (ours)
function BossCmd.free_spot(px, py, rp, blockers, yaw)
	for _ = 1, BossCmd.FREE_PASSES do
		local moved = false
		for _, b in ipairs(blockers) do
			local x, y = BossCmd.release_spot(px, py, b.x, b.y, rp, b.r, yaw)
			if x ~= px or y ~= py then px, py, moved = x, y, true end
		end
		if not moved then break end
	end
	return px, py
end
---   BossCmd.free_in(px, py, rp, blockers, yaw, keep) -> x, y   the same, but he stays where his room lets him be (D-BOSS-686): keep(x, y) -> the nearest such place. Pushed into the wall he
---     goes along it, to the side he is on already; shut in on all sides: the wall counts, not the others
BossCmd.IN_PASSES, BossCmd.IN_STEP = 40, 1 -- (ours) times, u along the wall each time
function BossCmd.free_in(px, py, rp, blockers, yaw, keep)
	local x, y = BossCmd.free_spot(px, py, rp, blockers, yaw)
	local kx, ky = keep(x, y)
	local side
	for _ = 1, BossCmd.IN_PASSES do
		local wx, wy = x - kx, y - ky -- (into the wall)
		local l = math.sqrt(wx * wx + wy * wy)
		if l < 1e-6 then return kx, ky end
		local tx, ty = -wy / l, wx / l
		side = side or ((kx - px) * tx + (ky - py) * ty < 0 and -1 or 1)
		x, y = BossCmd.free_spot(kx, ky, rp, blockers, yaw)
		if math.abs(x - kx) + math.abs(y - ky) < 1e-3 then return kx, ky end -- (out of all of them)
		x, y = BossCmd.free_spot(kx + tx * side * BossCmd.IN_STEP, ky + ty * side * BossCmd.IN_STEP, rp, blockers, yaw)
		kx, ky = keep(x, y)
	end
	return kx, ky
end
function BossCmd.release_spot(px, py, bx, by, rp, rb, yaw)
	local need = rp + rb + BossCmd.RELEASE_GAP
	local dx, dy = px - bx, py - by
	local len = math.sqrt(dx * dx + dy * dy)
	if len >= need then return px, py end
	if len < 1e-6 then
		local r = math.rad(yaw or 0)
		dx, dy, len = -math.cos(r), -math.sin(r), 1
	end
	return bx + dx / len * need, by + dy / len * need
end

-- The hint in a fight (decided, 2026-12-24: beat him down to his last health, saw no way on; D-BOSS-217), at most one of each kind a fight, ours:
--   BossCmd.hint(st, now, spared, fire) -> kind | nil   asked at every hit on him. st = {} kept for the fight; spared = it left him his last HP; fire = his floor burns,
--       so nothing beats him. HINT_FIRE: the first such hit. HINT_LAST: only a last blow is missing, and has been for HINT_WAIT s (in every fight some of a
--       combo's hits come before its last one: that is nobody stuck)
--   BossCmd.hint_text(kind, name, button) -> string | nil
BossCmd.HINT_FIRE, BossCmd.HINT_LAST, BossCmd.HINT_WAIT = 1, 2, 10
BossCmd.BUTTON = { ps = "Triangle", xbox = "Y" } -- (a keyboard: the key of +use)
function BossCmd.hint(st, now, spared, fire)
	if not spared then return nil end
	if fire then
		st.since = nil
		if st.fire then return nil end
		st.fire = true
		return BossCmd.HINT_FIRE
	end
	st.since = st.since or now
	if st.last or now - st.since < BossCmd.HINT_WAIT then return nil end
	st.last = true
	return BossCmd.HINT_LAST
end
function BossCmd.hint_text(kind, name, button)
	if kind == BossCmd.HINT_FIRE then
		return ("The floor is burning: %s can't be beaten now. Keep hitting him, and when he vanishes into the flames, go to the middle and press %s for Burst Frontier."):format(name, button)
	elseif kind == BossCmd.HINT_LAST then
		return ("Plain hits can't beat %s now. Land a whole combo, to its last blow."):format(name)
	end
end

return BossCmd
