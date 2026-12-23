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
--   BossCmd.top(fight, who, ids[, key])   the four rows at once (command_override_top)
--   BossCmd.take(fight, who, cmd, slot[, late, key]) -> ok, why   the fighter pressed it ("over" once HP is 0 or nobody is in, B8): ok only if exactly that command is offered
--       to him in that slot now; why "out" | "none" (nothing there) | "cmd" (another command there) | "nothing" (a row
--       whose command has Execute 0, i.e. 104 "?": GUESS, KH2's top-row path for it not read: the press does nothing, the
--       row stays). A taken command clears every offer of that fighter (KH2: the used one is gone; the script decides
--       what comes next).
--       late (frames, D-BOSS-94): a command that went at most so long ago counts as well, while key is still the same: the player pressed it
--       while it was on his screen. -> true, how many frames late. Never a 104. Without late: only what is there now
--   BossCmd.late_frames(ping) -> frames   ping in s: the way to his screen and back + LATE_SLACK (+ LATE_LINE with ping), never over LATE_MAX
--   BossCmd.tick(fight)   once per KH2 frame, after the scripts ran: drops stale offers and every offer of an out fighter
--   BossCmd.view(fight, who) -> rc, t1, t2, t3, t4   what his client shows (0 = nothing; t1..t4 all 0 = no override)
--   BossCmd.key(fight, who) -> string   the view as one string (the glue sends it when it changed)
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
--   BossCmd.hold_view(me, boss, yaw) -> eye, look   the held fighter's camera (GUESS framing: KH2 runs a camera motion
--     from the boss's files, obj_camera_start "00" / "80" / "10", not in the build): from his side of the pair, off the
--     line between them, looking at their middle. me / boss = feet {x, y, z}; yaw = his GMod facing (used when on one spot)
--   BossCmd.release_spot(px, py, bx, by, rp, rb, yaw) -> x, y   where a released fighter stands (flat): out of the boss's
--     body (rp + rb + RELEASE_GAP from his centre), along the line from the boss; on one spot: back from his facing. Ours
-- No other core file: the client loads this one for hud_shows / NAME / hold_frame. A fight = core/bossfight.lua's table (fight.f[id]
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
BossCmd.LATE_SLACK, BossCmd.LATE_LINE, BossCmd.LATE_MAX = 0.1, 0.05, 0.3 -- s (ours). LINE: half his ping more, up to this (0.1 alone lost the last visible frames at ping 108, live); alone, ping 0, nothing more
BossCmd.RC = 0 -- the reaction slot
BossCmd.ROWS = 4 -- the command menu's top rows (EXE: four)
BossCmd.NOTHING = { [104] = true } -- DATA 03system cmd 104: Execute 0
-- the prompt on the target while a command is offered: groups of tt0field 'fiel' (DATA 03system cmd Mark: 675 = 5 -> EXE table EXE = 58; its going =
-- id - 1; "PUSH!" = 77 and the button 30 high on it: EXE). 672 (The End) is a menu row, no reaction: none
BossCmd.MARK = { [675] = { on = 58, off = 57, push = 77, button = 30 } }
BossCmd.LIT = 1.03 -- s a used command stays in the slot (PUBLIC: measured twice, +-0.03; KH2's rule not traced)
BossCmd.NAME = { [672] = "The End", [675] = "Reversal", [104] = "?" } -- PUBLIC (header)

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
	if BossCmd.NOTHING[e.cmd] then return end
	local p = s.past[who]
	if not p then p = {}; s.past[who] = p end
	p[slot] = e
end

function BossCmd.late_frames(ping)
	ping = math.max(ping, 0)
	return math.min(ping + BossCmd.LATE_SLACK + math.min(ping / 2, BossCmd.LATE_LINE), BossCmd.LATE_MAX) * BossCmd.GFR_PER_SECOND
end

function BossCmd.offer(fight, who, cmd, slot, key)
	if not (who and BossFight.is_in(fight, who)) then return false, "out" end
	if not cmd or cmd <= 0 then return false, "cmd" end
	slot = slot or BossCmd.RC
	if slot < 0 or slot > BossCmd.ROWS then return false, "slot" end
	local s = state(fight)
	local m = mine(s, who)
	if m[slot] and m[slot].cmd ~= cmd then over(s, who, slot, m[slot]) end
	m[slot] = { cmd = cmd, frame = s.frame, key = key }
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

function BossCmd.take(fight, who, cmd, slot, late, key)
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
	s.by[who], s.past[who] = nil, nil
	return true, math.max(by, 0)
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
			for slot = 0, BossCmd.ROWS do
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

function BossCmd.key(fight, who)
	return table.concat({ BossCmd.view(fight, who) }, ",")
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
			out[#out + 1] = { id = id, slot = h.slot, n = h.n or 0, t = h.t or 0, len = h.len or 0 }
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

return BossCmd
