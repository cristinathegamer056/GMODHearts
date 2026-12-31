-- KH2 base-Sora combo (Ref 7.1 / 7.2, EXE gate, EXE pick): the limits, the hit-gated gate (no buffer) and
-- the ptya attack pick. Pure: no entities, no time. Under GMod: local Combo = include("kh2sora/core/combo.lua").
--   Combo.set_data(gen_combat)        gen/combat.lua shape: ptya[idx 0-based, table order = pick order], motion[name lowercase]
--   Combo.new() -> { d74 = 0, d75 = 0 }   d74 = swing count of this combo, d75 = finishers used (status +0xd74 / +0xd75)
--   Combo.motion_info(name, gfr) -> { free, allow_combo, allow_finisher, allow_rc, turn_deg | nil, no_fall_off, no_gravity, cmdlock | nil,
--     snap | nil, lockturn | nil }   lockturn (abilities_a task 3) = {{f, deg}} every frame trigger 21 with f > 0;
--     Combo.lockturn(name, form) -> the same rows without a new table (abila review)
--     (DATA P_EX100.mset: A314 {{28, 30}}), the whole list whatever gfr is
--     name = "A300" / "jump" / "land" (any case, the gen motion keys) or nil. nil = nothing playing (free). A name that is NOT in
--     the data is not free (KH2-safe: the Ref 29 free frames are per motion, e.g. jump from GFR 8, land from 12; a missing
--     row must not open the gate): the data must hold every motion the caller can pass. A motion with no `free_from` (the
--     attacks) is not free until it ends (gfr >= frames). combo_from = ALLOW_COMBO (range 11) from there on;
--     fin = {a, b} ALLOW_FINISHER (range 50; fins = all of them, Final's table only); nofall = {a, b} NO_FALL_OFF (range 29); turn = {{a, b, deg}} (range 22 / 28);
--     nograv = {a, b} NO_GRAVITY (range 3, aircombo2 task 3: Loco holds the height in it with kh2sora_feature_airfinish).
--     nohit (bool; abilities_b task 3) = inside a range 27 NO_HIT run, data nohit = {{a, b}, ...} (a build before it has none).
--     Range ends: the data holds the raw mset EndFrame (as Ref 29 prints it); KH2 runs a range for a <= gfr < b (EXE
--     EXE, end exclusive; our notes). A range whose end is the motion's last frame
--     (b >= frames - 1: the bake writes "to the end" as frames - 1) runs to the end.
--   Combo.press(cs, ctx) -> entry | nil, why
--     ctx = { air, motion = name | nil, gfr, connected, targets = { {dist, dy, cos, h, locked} }, lock = index | nil,
--             edge_ahead }; dist = horizontal cm minus the target radius, dy = KH y DOWN from Sora's part centre (above =
--     negative), cos = cosine of the angle off the PICK DIRECTION, capped at 1: that direction points at the lock when there is one, else
--     it is Sora's facing (combopick.cpp / EXE), so with a lock EVERY target's cos is measured from the lock (the lock's
--     own cos is taken as 1),
--     h = the target part's height term. entry = { idx, id, name, slot, air, finisher, jump, jmax, jmin, smin, smax, distadj }.
--     nil, "refused" = the press is LOST (Ref 7.1: no buffer). Mutates cs (d74 / d75).
--     ctx.limits (aircombo1 task 2, optional) = core/abil.lua's Abil.limits(set): { comboGround, comboAir, finisherCount,
--     comboMaster } replace the Params rows comboGround / comboAir / finisherCount (EXE base + EXE
--     signed per-copy sums, no clamp: the exe's signed compares decide). nil = the Params rows and no Combo Master
--     (today's path; Loco passes nil while kh2sora_feature_aircombo is 0).
--     ctx.stats (aircombo2 task 2, optional) = Abil.limits(set).stats = { [stat id] = true }: a ptya row with Ability ~= 0 is
--     eligible when ctx.stats[Ability] (EXE: the row's Ability is tested against the status +0x5c0 -> +0x1d0
--     equipped-stat table). nil = no ability row is eligible (today's path, D-T3P3-1; Loco passes nil while
--     kh2sora_feature_airfinish is 0).
--     ctx.nofinish (magic 2 task 6) = Berserk Charge while MP Charge runs (EXE): no finisher, the normal swings go on past
--     the limit; the counters count as always. nil = today's path.
-- Gate (EXE): cont = connected OR Combo Master (status +0x1e4 bit 13, EXE; item 539, Kairi
-- src/runtime/sora.c); range 50 && cont && d75 < finisherCount -> d74++, d75++; else range 11 && cont -> d74++; else
-- free -> d74 = d75 = 1 (a new combo); else refused. The limit abilities change the limits only; rows with Ability ~= 0 stay
-- out unless their stat is in ctx.stats (D-T3P3-1: closed for rows whose stat is in ctx.stats). Pick: marks = every
-- target for Type 2, the lock for Type 1, every Type 3 entry, the edge entry (Id 1, grounded + edge_ahead); an entry is
-- eligible by Ability == 0 or ctx.stats[Ability] (EXE), its AIR flag == airborne, and the combo rule
-- (finisher: range 50 or d74 + ComboOffset >= max; normal: refused when (d74 >= max or range 50) and d75 > 1). The first
-- marked entry in table order wins, but a mark that repeats the playing motion falls to its Sub (the entry with Id = Sub);
-- none -> the default (Id 5 ground / 9 air). A ground -> air entry (Jump > 0) sets d74 = d75 = 1. Air: one air combo per
-- jump is NOT a KH2 rule (Ref 7.2): Fall is free, a new combo starts.
-- Drive Forms (drive task 6): Combo.set_data(d, form) keeps one data set per form (form nil / 0 = base Sora's
-- gen/combat.lua; 1 = Valor's gen/valor_combat.lua, DATA 00battle ptya pointer 2 + P_EX100_BTLF.mset). ctx.form picks the
-- set for Combo.press; Combo.motion_info(name, gfr, form) the same; a form with no data uses the base set (Loco raises
-- ev.combo_nodata once at the form's entry). Combo.has_form(form) -> bool. Combo.entry(id, form) -> entry | nil (R7):
-- the ptya row with that Id as an entry (no gate, no pick: the caller gates it), for Valor's Square = Id 11 (B330).
-- Combo.gate(cs, ctx) -> motion_info | nil: the gate alone (magic task 5: a spell asks it with connected = true, core/magic.lua).
-- The condition moves (abilities_c task 2; base Sora only, the caller asks with kh2sora_feature_abilities_c 1). A refused press is lost:
--   Combo.square(cs, ctx) -> entry, "square" | nil, why   Square in a swing (EXE): in
--     range 11 / 50 only, the first eligible Id of Combo.SQUARE_IDS (37 Finishing Leap, 12 Upper Slash, 38 Horizontal Slash; eligible by
--     the counters BEFORE the gate), then the gate. why = "free" (no window, a free range: the caller goes on to Guard / roll) |
--     "nowindow" | "noeligible" | "refused". cs changes only with an entry.
--     By EXE to the letter: a plain row never where a finisher is due (EXE), and only a landed swing counts: Combo Master is not
--     asked, that is for Attack (EXE) (D-GC-9). ctx.form: the form's own rows
--     ctx.guard: he can guard now: a row that plays a form's Guard counts (Limit's Id 12, motion 173) and its entry's name is "guard"
--   ctx.reflect in Combo.press = the attack press in Reflect (EXE: playing motion 42 -> Id 39 Counterguard, when eligible)
--     -> entry, "reflect"; else the pick as always.
--   Combo.retaliate(cs, ctx) -> entry, "blow" | nil, "noeligible"   Square in a blow (EXE): Id 40, d74 = d75 = 1. When in the
--     blow is the caller's (core/aerialrec.lua gate).
--   motion data combo = {{a, b}, ...}: ALLOW_COMBO in those runs only (A321, DATA mset: 22..36 and 44..71); none = from combo_from on.
-- ctx.window35 (optional): the playing cast motion's range 35 is open = ALLOW_COMBO (Magic.window); nil = main.
-- ctx.jumpHeight (cm, optional): the FL_JUMP_HIGH box top is High - the jump height Sora has now (EXE /
-- EXE: the High Jump level's height in KH2); nil = Params jumpHeight (main).
local Params, Attack
if include then
	Params = include("kh2sora/core/params.lua")
	Attack = include("kh2sora/core/attack.lua")
else
	Params = require("kh2sora.core.params")
	Attack = require("kh2sora.core.attack")
end

local Combo = {}

local FL_AIR, FL_JUMP_HIGH, FL_FINISHER, FL_LOW_MINUS, FL_HIGH_PLUS = 1, 2, 4, 8, 16
local ID_EDGE, ID_DEFAULT_GROUND, ID_DEFAULT_AIR = 1, 5, 9

local D = { ptya = {}, motion = {}, order = {}, by_id = {} }
local FORMS = {} -- form id (1..) -> a set shaped as D

local function build(d)
	local t = { ptya = d.ptya or {}, motion = d.motion or {}, order = {}, by_id = {} }
	for idx in pairs(t.ptya) do
		t.order[#t.order + 1] = idx
	end
	table.sort(t.order)
	for _, idx in ipairs(t.order) do
		local id = t.ptya[idx].id
		if t.by_id[id] == nil then
			t.by_id[id] = idx
		end
	end
	return t
end

-- the set of a form: its own, else the base's
local function set_of(form)
	return (form and form ~= 0 and FORMS[form]) or D
end

local function P(k)
	return Params[k].value
end

function Combo.set_data(d, form)
	if form and form ~= 0 then
		FORMS[form] = d and build(d) or nil
		return
	end
	D = build(d or {})
end

function Combo.has_form(form)
	return form == nil or form == 0 or FORMS[form] ~= nil
end

function Combo.new()
	return { d74 = 0, d75 = 0 }
end

-- A motion with no row, or a row without a length, has no end: such a swing would hold Sora for good (a build from before
-- the swing: the ptya row is there, the motion is not). Combo.press / entry never pick it, Loco ends it (Combo.can_end).
-- The SERVER's build decides in both realms: its list (Combo.motion_list) is networked and read here on a client.
local server_motions = nil -- client: function(form) -> the server's list | nil (not here yet); nil = this realm decides itself
function Combo.set_server_motions(fn)
	server_motions = fn
end

local function has_length(m)
	return m ~= nil and (type(m.frames) == "number" or type(m.free_from) == "number")
end

-- the form's set (the base's when the form has none) has this motion, with a length. One rule for the list and for can_end.
function Combo.has_motion(name, form)
	return name ~= nil and has_length(set_of(form).motion[string.lower(name)])
end

-- ",a300,a301,...," = the motions with a length in the form's set (the base's when the form has none, as the pick)
function Combo.motion_list(form)
	local t = {}
	for name in pairs(set_of(form).motion) do
		if Combo.has_motion(name, form) then t[#t + 1] = name end
	end
	table.sort(t)
	return "," .. table.concat(t, ",") .. ","
end

-- false = this motion's end can never come. A client without the server's list says true: the server's state ends the swing.
function Combo.can_end(name, form)
	if name == nil then return true end
	name = string.lower(name)
	if server_motions then
		local l = server_motions(form or 0)
		return l == nil or string.find(l, "," .. name .. ",", 1, true) ~= nil
	end
	return Combo.has_motion(name, form)
end

-- start <= gfr < end (EXE); an end at the motion's last frame = to the end (the bake's -1 / 0xFFFF)
local function in_range(r, gfr, frames)
	if r == nil or gfr < r[1] then
		return false
	end
	return gfr < r[2] or (frames ~= nil and r[2] >= frames - 1)
end

-- free: from free_from, else at the motion's end. "Free at the end" is meant for the swings (A3xx); a hurt motion with no
-- free range (blow_f / blow_b) is held by Loco past its length until it lands, and Loco's hurt_free gates the press.
-- abila review: the motion's frame-trigger-21 rows after frame 0 ({{f, deg}} | nil), no new table (Loco, every locked step)
function Combo.lockturn(name, form)
	local m = name and set_of(form).motion[string.lower(name)]
	return m and m.lockturn or nil
end

-- the motion's row itself (nil = none)
function Combo.motion_row(name, form)
	return name and set_of(form).motion[string.lower(name)]
end
Combo.row = Combo.motion_row -- limit task 7: its name there

-- own (formroot): the form plays its motions exactly as its own file has them: every finisher window (fins), the turn rows
-- unmerged (turnx), range 41 (move). Without it (or a table without those keys) = before formroot
function Combo.motion_info(name, gfr, form, own)
	local m = name and set_of(form).motion[string.lower(name)]
	if not has_length(m or nil) then
		return { free = name == nil, allow_combo = false, allow_finisher = false, allow_rc = false, turn_deg = nil, no_fall_off = false,
			no_gravity = false, nohit = false }
	end
	local free
	if m.free_from then
		free = gfr >= m.free_from
	else
		free = gfr >= m.frames
	end
	local turn
	for _, t in ipairs(own and m.turnx or m.turn or {}) do
		if in_range(t, gfr, m.frames) then
			turn = t[3]
			break
		end
	end
	local rc = false
	for _, t in ipairs(m.rc or {}) do
		if in_range(t, gfr, m.frames) then rc = true break end
	end
	local nohit = false
	for _, t in ipairs(m.nohit or {}) do
		if in_range(t, gfr, m.frames) then
			nohit = true
			break
		end
	end
	local combo = m.combo_from ~= nil and gfr >= m.combo_from
	if m.combo then
		combo = false
		for _, t in ipairs(m.combo) do combo = combo or in_range(t, gfr, m.frames) end
	end
	local fin = in_range(m.fin, gfr, m.frames)
	if own and m.fins then
		for _, t in ipairs(m.fins) do fin = fin or in_range(t, gfr, m.frames) end
	end
	return {
		free = free,
		allow_combo = combo,
		allow_finisher = fin,
		allow_rc = rc, -- range 14 ALLOW_RC (a build before D-MF-14 has no rc rows)
		turn_deg = turn,
		no_fall_off = in_range(m.nofall, gfr, m.frames),
		no_gravity = in_range(m.nograv, gfr, m.frames), -- range 3 NO_GRAVITY, a <= gfr < b (EXE; aircombo2 task 3)
		nohit = nohit, -- range 27 NO_HIT (A315 32..64; abilities_b task 3; a form's own rows: anti task 6)
		cmdlock = m.cmdlock, -- frame trigger 16 DISABLE_COMMAND_TIME at the motion end (GFR; nil = none)
		snap = m.snap, -- frame trigger 21 TURN_TO_LOCK at frame 0: degrees (A332 360; nil = none) (aircombo1 task 3)
		lockturn = m.lockturn, -- frame trigger 21 after frame 0: {{f, deg}, ...} (A314 {{28, 30}}; abilities_a task 3)
		move = own and in_range(m.move, gfr, m.frames) or false, -- range 41: the stick moves him during the swing
		keep = in_range(m.keep, gfr, m.frames), -- range 42: his speed is kept, prty Accel / Brake (forms with a prty Accel: Wisdom, Final)
	}
end

-- A300 = KH2 motion 151 ... A329; A330 = 181 ... (Ref 28.4 header: slot = motion x 4)
local function motion_name(id)
	if id >= 151 and id < 181 then
		return "A" .. (300 + id - 151)
	elseif id >= 181 and id < 200 then
		return "A" .. (330 + id - 181)
	end
	return (Attack.limit_name(id) or "M" .. id):upper()
end

local function motion_id(name)
	local n = name and tonumber(string.match(name, "^[Aa](%d+)$"))
	if not n then
		return Attack.limit_id(name) or 0
	elseif n >= 330 then
		return 181 + n - 330
	end
	return 151 + n - 300
end

-- EXE: the target box (jh = the jump height now, drive task 6; nil = Params)
local function in_box(e, dist, dy, cos, h, jh)
	local hi, lo = e.high, e.low
	if bit.band(e.flag, FL_JUMP_HIGH) ~= 0 then
		hi = hi - (jh or P("jumpHeight"))
	end
	lo = bit.band(e.flag, FL_LOW_MINUS) ~= 0 and lo - h or lo + h
	hi = bit.band(e.flag, FL_HIGH_PLUS) ~= 0 and hi + h or hi - h
	if dist < e.near or e.far <= dist then return false end
	if lo < dy or dy <= hi then return false end
	if e.inmax < cos or cos <= e.inmin then return false end
	return true
end

-- EXE
local function eligible(e, c)
	if (e.motion or 0) == 0 then return false end
	local ab = e.ability or 0
	if ab ~= 0 and not (c.stats and c.stats[ab]) then return false end -- EXE (status +0x5c0 -> +0x1d0)
	if (bit.band(e.flag, FL_AIR) ~= 0) ~= c.air then return false end
	if bit.band(e.flag, FL_FINISHER) ~= 0 then
		return c.allow_fin or c.d74 + (e.offset or 0) >= c.max
	end
	return not ((c.d74 >= c.max or c.allow_fin) and c.d75 > 1)
end

local function mark_target(S, marks, t, ptype, c, cos)
	local dist = t.dist < 0 and 0 or t.dist
	for _, idx in ipairs(S.order) do
		local e = S.ptya[idx]
		if e.type == ptype and eligible(e, c) and in_box(e, dist, t.dy, cos or t.cos, t.h, c.jh) then
			marks[idx] = true
		end
	end
end

-- EXE: the first marked entry in table order; a mark that would repeat the playing motion is skipped, the first such
-- entry with Sub >= 0 gives the fallback (the entry with Id Sub)
-- A row whose motion can never end is passed over (GMod only: KH2 always has its motions); miss.name = the first one, miss.fin = one
-- of them was a finisher.
local function first(S, marks, cur, form, miss)
	local fallback
	local function playable(idx)
		local name = motion_name(S.ptya[idx].motion)
		if Combo.can_end(name, form) then return true end
		miss.name = miss.name or name
		if bit.band(S.ptya[idx].flag, FL_FINISHER) ~= 0 then miss.fin = true end
		return false
	end
	for _, idx in ipairs(S.order) do
		if marks[idx] and playable(idx) then
			local e = S.ptya[idx]
			if e.sub == e.id or e.motion ~= cur then
				return idx, false
			end
			if fallback == nil and e.sub >= 0 then
				fallback = S.by_id[e.sub]
				if fallback and not playable(fallback) then fallback = nil end
			end
		end
	end
	return fallback, fallback ~= nil
end

-- the name a set knows a row's motion by: 173 is a form's Guard (Limit's K322) where the set has one under that name
local ID_GUARD_MOTION = 173
local function row_name(S, e, guard)
	if guard and e.motion == ID_GUARD_MOTION and S.motion.guard then return "guard" end
	return motion_name(e.motion)
end

local function make_entry(idx, e, name)
	return {
		idx = idx, id = e.id, name = name or motion_name(e.motion), slot = e.slot or e.motion * 4,
		air = bit.band(e.flag, FL_AIR) ~= 0 or e.jump > 0,
		finisher = bit.band(e.flag, FL_FINISHER) ~= 0,
		jump = e.jump, jmax = e.jmax, jmin = e.jmin, smin = e.smin, smax = e.smax, distadj = e.distadj,
		leap = bit.band(e.flag, FL_JUMP_HIGH) ~= 0, -- (Attack.start_air, D-BOSS-548)
	}
end

-- R7 (drive task 6): the ptya row with Id `id` of the form's set as an entry; nil when the set has none; nil, name when
-- its motion can never end
function Combo.entry(id, form)
	local S = set_of(form)
	local idx = S.by_id[id]
	if idx == nil then
		return nil
	end
	local name = motion_name(S.ptya[idx].motion)
	if not Combo.can_end(name, form) then return nil, name end
	return make_entry(idx, S.ptya[idx])
end

-- EXE alone: counts the press (cs) and gives the playing motion's motion_info, nil = refused (cs untouched)
function Combo.gate(cs, ctx)
	local info = Combo.motion_info(ctx.motion, ctx.gfr or 0, ctx.form, ctx.own)
	local lim = ctx.limits
	local finCount = lim and lim.finisherCount or P("finisherCount")
	local cont = ctx.connected or (lim and lim.comboMaster) -- Combo Master: EXE (+0x1e4 bit 13)
	if info.allow_finisher and cont and cs.d75 < finCount then
		cs.d74, cs.d75 = cs.d74 + 1, cs.d75 + 1
	elseif (info.allow_combo or ctx.window35) and cont then
		cs.d74 = cs.d74 + 1
	elseif info.free then
		cs.d74, cs.d75 = 1, 1
	else
		return nil
	end
	return info
end

-- what eligible() reads
local function pick_ctx(cs, ctx, info)
	local air, lim = ctx.air and true or false, ctx.limits
	local c = {
		air = air, d74 = cs.d74, d75 = cs.d75, allow_fin = info.allow_finisher, stats = ctx.stats, -- aircombo2 task 2
		jh = ctx.jumpHeight, -- drive task 6
		max = lim and (air and lim.comboAir or lim.comboGround) or (air and P("comboAir") or P("comboGround")),
	}
	if ctx.nofinish then c.allow_fin, c.max = false, math.huge end
	return c
end

-- the row with this Id when it can be played now (never one without its motion: Combo.can_end), else nil
local function by_id(S, id, c, form, guard)
	local idx = S.by_id[id]
	local e = idx and S.ptya[idx]
	if e and eligible(e, c) and Combo.can_end(row_name(S, e, guard), form) then return idx, e end
	return nil
end

local ID_COUNTERGUARD, ID_RETALIATING = 39, 40
Combo.SQUARE_IDS = { 37, 12, 38 } -- EXE step 3: this order

function Combo.square(cs, ctx)
	local S = set_of(ctx.form)
	local info = Combo.motion_info(ctx.motion, ctx.gfr or 0, ctx.form, ctx.own)
	if not info.allow_combo and not info.allow_finisher then return nil, info.free and "free" or "nowindow" end
	if info.free then cs.d74, cs.d75 = 1, 1 end -- both at once (the wall rebound from GFR 40): he counts anew before he asks (EXE)
	local c = pick_ctx(cs, ctx, info)
	for _, id in ipairs(Combo.SQUARE_IDS) do
		local idx, e = by_id(S, id, c, ctx.form, ctx.guard)
		if idx and bit.band(e.flag, FL_FINISHER) == 0 and (c.allow_fin or c.d74 >= c.max) then idx = nil end
		if idx then
			if not ctx.connected or not Combo.gate(cs, ctx) then return nil, "refused" end
			return make_entry(idx, e, row_name(S, e, ctx.guard)), "square"
		end
	end
	return nil, "noeligible"
end

function Combo.retaliate(cs, ctx)
	local c = pick_ctx({ d74 = 1, d75 = 1 }, { air = true, limits = ctx.limits, stats = ctx.stats }, { allow_finisher = false })
	local idx, e = by_id(set_of(ctx.form), ID_RETALIATING, c, ctx.form)
	if not idx then return nil, "noeligible" end
	cs.d74, cs.d75 = 1, 1
	return make_entry(idx, e), "blow"
end

function Combo.press(cs, ctx)
	local S = set_of(ctx.form)
	local d74, d75, miss = cs.d74, cs.d75, {}
	local info = Combo.gate(cs, ctx)
	if not info then return nil, "refused" end
	local air = ctx.air and true or false
	local c = pick_ctx(cs, ctx, info)
	if ctx.reflect then -- abilities_c task 2
		local idx, e = by_id(S, ID_COUNTERGUARD, c, ctx.form)
		if idx then return make_entry(idx, e), "reflect" end
	end
	local cur = motion_id(ctx.motion)
	local marks = {}
	for _, t in ipairs(ctx.targets or {}) do
		mark_target(S, marks, t, 2, c)
	end
	if ctx.lock and ctx.targets and ctx.targets[ctx.lock] then
		mark_target(S, marks, ctx.targets[ctx.lock], 1, c, 1)
	end
	for _, idx in ipairs(S.order) do
		local e = S.ptya[idx]
		if e.type == 3 and eligible(e, c) then
			marks[idx] = true
		end
	end
	if ctx.edge_ahead and not air and S.by_id[ID_EDGE] then
		marks[S.by_id[ID_EDGE]] = true -- EXE step 4: marked with no eligibility test
	end

	local idx, via_sub = first(S, marks, cur, ctx.form, miss)
	if idx == nil then
		local d = S.by_id[air and ID_DEFAULT_AIR or ID_DEFAULT_GROUND]
		if d then
			marks[d] = true
			idx, via_sub = first(S, marks, cur, ctx.form, miss)
		end
	end
	-- at the combo's end a plain swing in a missing finisher's place would go on for ever: refused, the next press from rest
	-- starts a new combo
	if idx ~= nil and miss.fin and (c.allow_fin or c.d74 >= c.max) and bit.band(S.ptya[idx].flag, FL_FINISHER) == 0 then
		idx = nil
	end
	if idx == nil then
		if miss.name then cs.d74, cs.d75 = d74, d75 end -- refused: no swing was counted
		return nil, "no entry", miss.name
	end
	local e = S.ptya[idx]
	if not air and e.jump > 0 then
		cs.d74, cs.d75 = 1, 1 -- ground -> air entry: a new combo, now in the air (EXE)
	end
	return make_entry(idx, e), via_sub and "sub" or "pick", miss.name
end

return Combo
