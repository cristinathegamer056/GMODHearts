-- KH2 Limit Form's commands (limit task 7): Sonic Rave, Ars Arcanum, Strike Raid, Ragnarok as pure logic. No GMod globals.
-- Under GMod: local Limit = include("kh2sora/core/limit.lua"). Plan our notes Task 7.
--
-- A Limit command = a chain of motions K400..K437 in Loco's two modes `limit` (on the floor) and `airlimit` (the JUMP physics; from
-- Ragnarok's K431 on). No new packed field: state.atk names the motion (its tens = the command), and in these modes
--   state.d75 = the presses left (Sonic Rave 5, Strike Raid 3), or the shots of K436 / K437 (10 / 17 / 25)
--   state.d74 = 2 after Judgment (its catch offers nothing), else 0
-- (the combo counters mean nothing here; both are 0 after the Limit, and the next Attack restarts the combo).
--
-- The motion's windows come from gen/limit_combat.lua (builder/gmod/msetraw.py, DATA P_EX100_KH1F.mset), each a <= gfr < b (EXE
-- EXE): fu1 / fu2 (ranges 16 / 17), react (range 20 + its cmd), nohit (27), noland (49), move (41), nograv (3), t7 / t9.
--   Limit.offer(s, row) -> cmd | nil: what a press does now (DATA `limi` script W36 + the windows):
--     K401: 699 Rave while presses are left, else 700 Finish; K423 (not after Judgment): 705 Raid, else 706 Judgment;
--     K410..K414: 702 Bash, K415: 703 The End; K435: 684 Shoot / 685 Impact / 686 Giga Impact by its window
--   A press with no offer is lost (KH2 has no buffer: EXE).
--   Press: 699 -> K401 again, 700 -> K402, both turning him round (below); 705 -> K421; 706 -> K422; 702 -> the next K41x (the
--     order: GUESS-light, the script's branch is not decoded); 703 -> K416; 684 / 685 -> K436, 686 -> K437 with the hitback
--     (DATA trap_obj_hitback 50 / 100 / 200 through the hit push: EXE, along -facing).
--   No press: K400 -> K401 (one automatic Rave), K420 -> K421 (one automatic throw), K421 / K422 -> K423 (the catch), K430 -> K431 ->
--     .. -> K435 (no press: GUESS-light); any other motion's end = the Limit's end.
--   K431..K435 start as the ptya rows 52..56 (DATA limi trap_obj_party_attack; 00battle ptya pointer 66): a KH2 air start toward
--     the target (core/attack.lua start_air). K435 .. K437 hold the height in their range 3, then fall.
--   A touchdown in range 49 leaves the motion running on the floor; outside it he lands and the Limit ends.
--   No hit in range 27 (Limit.nohit_left -> Loco's iframes), no invulnerability else.
--   Limit.start / Limit.tick write state.ev: limit_start = key, limit_step = motion, limit_press = cmd, limit_throw = "raid" |
--     "judgment" (the trigger 9 GFR of K421 / K422), limit_ring = n (the trigger 7 GFR of K436 / K437), limit_lost = true (a press with
--     no offer), limit_end = "done" | "land" | "fall" | "hit" | "revert" | "off" (Loco), limit_refused = why.
--   Limit.decide(m, idx, c) -> true | nil, why   the server's check of a request (sv_limit.lua), in this order: queue, off, noform,
--     nodata, air, busy (on the floor and free: GUESS, Kairi), limit (one runs), then MP.usable's why ("charge").
--     c = { queued, on, form, data, st = Loco.drive_state, running }, m = the MP pool, MP = core/mp.lua
--   Limit.react_input(L, on, tri, e, tap, real) -> press, hide    cl_input.lua's reaction button: L = {} kept by the caller, on =
--     takes_react now, tri / e = Triangle (Y) / E is down, tap = a press shorter than a command, real = a command that is sent. press:
--     the follow-up is asked (once a press); hide: nobody else sees the button, also until it is let go after the Limit
--   Limit.react_send(L, press, num) -> 0 | 1 | 2    once per sent command (num = its number): the button that carries the press. A press in
--     one command is lost with that command (ping, loss), so it stays down for REACT_HOLD commands, and the next press uses the other button:
--     the mover's own edge (mv:KeyPressed) counts each once. A gap in num ends it.
--   Limit.react_off(L)   a full screen has the input: the hold ends, a button held since then is no press
--   Limit.cue(st, motion, seq, frame, row) -> "raid" | "judgment" | "ring" | "charge" | nil, late   a drawn motion reached the GFR its
--     Keyblade / shots / K435's charge effect start at (the trigger 9 / 7 GFR), once per swing; late = GFR ago; st = {} per Sora. Seen
--     first more than CUE_LATE GFR after it: nothing (it is somewhere else by now: GUESS)
--   Limit.takes_react(mode) -> bool: the reaction button belongs to the follow-up (project decision 3): exactly while a Limit runs.
--   L1 in Limit Form (D-LIM-23): KH2's shortcut page has the form's four commands in it, a fixed table; what he put on the shortcuts himself
--     waits until the form ends, and no setting changes the four (EXE PC EXE, table EXE = 698, 701, 704, 683;
--     the disc's program SLPM_666.75 has the same table). Slot = button: Circle, Triangle, Square, Cross, from the top down (DATA disc: the
--     pad table 0x2000, 0x1000, 0x8000, 0x4000; comw ag 67 / 69 / 68 / 66 = its rows, each with that button's picture; PUBLIC: "L1 + O" = the first)
--   Limit.short_row(slot) -> 1..4   the page's row (= Limit.CMDS) of our shortcut slot (core/shortcut.lua: 1 Triangle, 2 Square, 3 Cross, 4 Circle)
--   Limit.short_rows(rows, out) -> out   the page: rows = core/drivemenu.lua's in Limit Form; out[1..4] = { key, name, cost, slot = its button,
--     state 0 | 2 = less MP than it costs | 5 = grey, why }, refilled in place. A command that is not in rows is grey ("off")
local Params, Attack, Hurt
if include then
	Params = include("kh2sora/core/params.lua")
	Attack = include("kh2sora/core/attack.lua")
	Hurt = include("kh2sora/core/hurt.lua")
else
	Params = require("kh2sora.core.params")
	Attack = require("kh2sora.core.attack")
	Hurt = require("kh2sora.core.hurt")
end

local Limit = {}

local function P(k)
	return Params[k].value
end

Limit.FORM = 3 -- Forms.ID.limit
Limit.REQ = 16 -- DriveReq = REQ + the command's index: the Drive queue carries it (core/drive.lua)
Limit.MODES = { limit = true, airlimit = true }

-- DATA 03system cmd 698 / 701 / 704 / 683 Cost; start motions DATA limi script; names PUBLIC
-- label = the Kingdom Hearts 1 names, the user's wish (2026-12-19, D-LIM-NAME). KH2's US text: Sonic Rave, Last Arcanum, Strike Raid, Infinity (DATA sys.bar 20222 / 20225 / 20228 / 20214)
Limit.CMDS = {
	{ key = "sonic_rave", cmd = 698, mp = 60, start = "k400", label = "Sonic Blade" },
	{ key = "ars_arcanum", cmd = 701, mp = 75, start = "k410", label = "Ars Arcanum" },
	{ key = "strike_raid", cmd = 704, mp = 65, start = "k420", label = "Strike Raid" },
	{ key = "ragnarok", cmd = 683, mp = 80, start = "k430", label = "Ragnarok" },
}
-- DATA limi script + 03system cmd 684 / 685 / 686: the motion, the shots, trap_obj_hitback's power
Limit.FINISH = {
	[684] = { motion = "k436", shots = 10, push = 50 },
	[685] = { motion = "k436", shots = 17, push = 100 },
	[686] = { motion = "k437", shots = 25, push = 200 },
}
-- the follow-ups' names (DATA sys.bar 20215.. / 20223.. / 20229..; PUBLIC English)
Limit.LABEL = { [699] = "Rave", [700] = "Finish", [702] = "Bash", [703] = "The End", [705] = "Raid", [706] = "Judgment",
	[684] = "Shoot", [685] = "Impact", [686] = "Giga Impact" }

local AUTO = { k400 = "k401", k420 = "k421", k421 = "k423", k422 = "k423", k430 = "k431", k431 = "k432", k432 = "k433",
	k433 = "k434", k434 = "k435" }
local PTYA = { k431 = 52, k432 = 53, k433 = 54, k434 = 55, k435 = 56 }
local BASH = { k410 = "k411", k411 = "k412", k412 = "k413", k413 = "k414", k414 = "k415" }

function Limit.id_of(key)
	for i, c in ipairs(Limit.CMDS) do
		if c.key == key then return i end
	end
	return nil
end

function Limit.short_row(slot) return slot % 4 + 1 end

function Limit.short_rows(rows, out)
	for i, c in ipairs(Limit.CMDS) do
		local o = out[i] or {}
		out[i] = o
		o.key, o.name, o.cost, o.slot, o.state, o.why = c.key, c.label, c.mp, (i + 2) % 4 + 1, 5, "off"
		for _, r in ipairs(rows) do
			if r.id == c.key then o.state, o.why = r.grey and 5 or r.below and 2 or 0, r.why end
		end
	end
	return out
end

-- the command a motion belongs to (1..4) | nil
function Limit.cmd_of(atk)
	local n = atk and tonumber(string.match(atk, "^k4(%d)%d$"))
	return n and Limit.CMDS[n + 1] and n + 1 or nil
end

local function inside(r, gfr, frames)
	return r ~= nil and gfr >= r[1] and (gfr < r[2] or r[2] >= frames - 1)
end
Limit.inside = inside

function Limit.offer(s, row)
	if not row or not Limit.MODES[s.mode] then return nil end
	local g, n = s.gfr, row.frames
	if s.atk == "k401" or s.atk == "k423" then
		local raid = s.atk == "k423"
		if raid and s.d74 == 2 then return nil end
		if (s.d75 or 0) > 0 then
			return inside(row.fu1, g, n) and (raid and 705 or 699) or nil
		end
		return inside(row.fu2, g, n) and (raid and 706 or 700) or nil
	end
	for _, r in ipairs(row.react or {}) do
		if inside(r, g, n) then return r[3] end
	end
	return nil
end

-- GFR of NO_HIT left from gfr on (0 = he can be hit)
function Limit.nohit_left(row, gfr)
	for _, r in ipairs(row and row.nohit or {}) do
		if inside(r, gfr, row.frames) then
			return (r[2] >= row.frames - 1 and row.frames or r[2]) - gfr
		end
	end
	return 0
end

function Limit.keeps_air(row, gfr)
	for _, r in ipairs(row and row.noland or {}) do
		if inside(r, gfr, row.frames) then return true end
	end
	return false
end

-- range 41: the stick moves him
function Limit.moves(row, gfr)
	return row ~= nil and inside(row.move, gfr, row.frames)
end

-- the motion clock went from a to b: did it reach frame f?
local function crossed(a, b, f)
	return a < f and f <= b
end

-- starts motion `name`. env = { entry(id) -> ptya entry (core/combo.lua), aim } | nil
local function go(s, name, env)
	local entry = PTYA[name] and env and env.entry and env.entry(PTYA[name]) or nil
	local air = s.mode == "airlimit"
	if entry then
		Attack.start_air(s, entry, env.aim)
		s.mode = "airlimit"
	else
		Attack.begin(s, { name = name }, air and "airlimit" or "limit")
		s.vel.x, s.vel.y, s.vel.z = 0, 0, 0
	end
	s.atk = name
	s.ev.swing_start = nil -- (not a combo swing)
	s.ev.limit_step = name
end

-- Rave and Finish: the wanted yaw = behind him (DATA limi script L2681 / L2742: trap_obj_wish_dir(-trap_obj_dir); EXE ->
-- EXE), the body follows at TurnSpeed; range 28 (K401 GFR 0..6) turns him to a target instead
local function behind(s, name, env)
	go(s, name, env)
	s.want_yaw = (s.yaw + 2 * math.pi) % (2 * math.pi) - math.pi
end

-- the checks of Loco's side (the server decided already: Limit.decide); free = on the floor in idle / walk / run / Land
function Limit.start(s, idx, env)
	local c = Limit.CMDS[idx]
	if not c then
		s.ev.limit_refused = "form"
		return false
	end
	s.d75 = idx == 1 and P("limitRaves") or (idx == 3 and P("limitRaids") or 0)
	s.d74 = 0
	s.push.v = 0
	go(s, c.start, env)
	s.ev.limit_start = c.key
	return true
end

-- one Loco step of a running Limit, after the motion clock went from `prev` to s.gfr. env as go() + { react = a follow-up press,
-- cut = function(s): a motion cut by the next one gives its root yaw back }
-- -> true while it runs; false = the last motion is over (Loco leaves the mode)
function Limit.tick(s, row, prev, env)
	for _, f in ipairs(row.t9 or {}) do
		if crossed(prev, s.gfr, f) and (s.atk == "k421" or s.atk == "k422") then
			s.ev.limit_throw = s.atk == "k422" and "judgment" or "raid"
		end
	end
	for _, t in ipairs(row.t7 or {}) do
		if crossed(prev, s.gfr, t[1]) and (s.atk == "k436" or s.atk == "k437") then
			s.ev.limit_ring = s.d75
		end
	end
	if env.react then
		local cmd = Limit.offer(s, row)
		if cmd then
			if env.cut then env.cut(s) end
			s.ev.limit_press = cmd
			local fin = Limit.FINISH[cmd]
			if cmd == 699 then
				s.d75 = s.d75 - 1
				behind(s, "k401", env)
			elseif cmd == 700 then
				behind(s, "k402", env)
			elseif cmd == 705 then
				s.d75 = s.d75 - 1
				go(s, "k421", env)
			elseif cmd == 706 then
				s.d74 = 2
				go(s, "k422", env)
			elseif cmd == 702 then
				go(s, BASH[s.atk] or "k416", env)
			elseif cmd == 703 then
				go(s, "k416", env)
			elseif fin then
				go(s, fin.motion, env)
				s.d75 = fin.shots
				s.push = Hurt.push_start(fin.push)
				s.pdir = { x = -math.sin(s.yaw), z = -math.cos(s.yaw) }
			end
			return true
		end
		s.ev.limit_lost = true
	end
	if s.gfr >= row.frames then
		local n = AUTO[s.atk]
		if not n then return false end
		s.spin_yaw = 0 -- the run-out keeps its yaw
		go(s, n, env)
	end
	return true
end

function Limit.decide(m, idx, c, MP)
	if c.queued then return nil, "queue" end
	if not c.on or not Limit.CMDS[idx] then return nil, "off" end
	if c.form ~= Limit.FORM then return nil, "noform" end
	if not c.data then return nil, "nodata" end
	if c.running then return nil, "limit" end
	if c.over then return nil, "over" end -- the fight is decided (EXE, D-HUD-65)
	local st = c.st
	if not st or not st.grounded then return nil, "air" end
	if not st.free then return nil, "busy" end
	if not MP.usable(m) then return nil, "charge" end
	return true
end

function Limit.takes_react(mode)
	return Limit.MODES[mode] == true
end

function Limit.react_input(L, on, tri, e, tap, real)
	if not real then return false, on or L.hold or false end
	local press = on and (tri and not L.tri or e and not L.e or tap) or false
	L.hold = on or (L.hold and (tri or e)) or false
	L.tri, L.e = tri, e
	return press, L.hold
end

local REACT_HOLD = 12 -- commands (ours, as magic's and the lock's presses): 0.18 s at 66 per second
function Limit.react_send(L, press, num)
	if L.num and num ~= L.num and num ~= L.num + 1 then L.left = 0 end
	L.num = num
	if press then L.key, L.left = L.key == 1 and 2 or 1, REACT_HOLD end
	if (L.left or 0) <= 0 then return 0 end
	L.left = L.left - 1
	return L.key
end

function Limit.react_off(L)
	L.tri, L.e, L.left = true, true, 0
end

local CUE = { k421 = "raid", k422 = "judgment", k435 = "charge", k436 = "ring", k437 = "ring" }
local CUE_LATE = 30 -- GFR (GUESS)
function Limit.cue(st, motion, seq, frame, row)
	local what = CUE[motion or ""]
	if not what or not row then return nil end
	local f
	if what == "ring" then f = row.t7 and row.t7[1] and row.t7[1][1] else f = row.t9 and row.t9[1] end
	if not f or frame < f or (st.motion == motion and st.seq == seq) then return nil end
	st.motion, st.seq = motion, seq
	local late = frame - f
	if late > CUE_LATE then return nil end
	return what, late
end

return Limit
