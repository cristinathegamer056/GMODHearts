-- Magic on the client (magic task 9): the spell presses (L1 shortcuts, keyboard, the command menu's Magic page), the shortcut list,
-- the drawing and the sounds of every Sora's spells. Off with kh2sora_feature_magic 0: no press, nothing read, drawn or logged.
--   Presses: KH2Sora.MagicCast(id, src) -> ok, why    id = core/magic.lua's press id (1..4 a shortcut slot, 5..8 a spell). Kept for the
--       next real command: cl_input.lua takes it (KH2Sora.TakeCast, once; its sender repeats it) into the command's impulse, the shared mover casts (sh_move.lua).
--       An empty slot or a greyed spell (MP Charge, a form) = the error sound and no press (KH2; Kairi sora.c); the server decides the rest.
--     Sources: cl_input.lua (pad / live pad: L1 + a face button), cl_cmenu.lua (the Magic page), here: +kh2sora_shortcut (hold; unbound by
--       default) with the keys 1..4 (slot1..slot4, taken only while it is held) and kh2sora_cast <1..4>.
--   Limit Form (D-LIM-23, core/limit.lua short_rows): the four slots are the form's own commands, his spells are not on them. A press goes the
--     way of the menu's Limit page (KH2Sora.DriveMenuPick: grey check, then the request to the server), no command carries it. Key n = row n.
--     This needs no Magic: with kh2sora_feature_magic 0 L1 works in Limit Form only. KH2Sora.LimitShort(ply) -> bool: it is so for him now.
--   KH2Sora.MagicOn() ; KH2Sora.MagicRows() -> rows, charging (cl_cmenu.lua; reused tables) | nil ; KH2Sora.ShortcutHeld() -> bool ;
--     KH2Sora.ShortcutRows(drive rows | nil) -> { { spell | nil, name, cost, state, slot = its button (nil = the row's number) } x 4 } ;
--     KH2Sora.ShortcutL1(held) (cl_input.lua)
--   The list while L1 / the key is held: KH2's shortcut page in the command menu (cl_cmenu.lua), without it a plain box (place GUESS).
--   Spells: the server's ring (NW2 kh2sora_spell1..4, sv_magic.lua) says what, where and when; a new serial starts its recorded elements
--     (core/spelldraw.lua; this PC's own build: gen/fxdrive.lua + data_static/kh2sora/fx/magic.dat) at the server's time, so a spell that
--     arrives late joins at the right frame. kh2sora_feature_fx 0 or no pack: one glow per attack volume instead (a spell that hurts
--     must be seen), without a usable gen/magic.lua one glow of fixed size and life where the spell started, and once "MAGIC no fx (run Setup)" when the pack is missing. The elements are decoded when the cast is seen.
--     Sounds: each element's own (gen/sounds.lua magic; the glow's with the cast motion), voices: cl_sound.lua KIND_VOICE.
--   Magic 2 (kh2sora_feature_magic2 1): two more rows and spells. Magnet's later elements wait in sp.later; Reflect's flash and burst come
--     when its slot's count / burst change (the same serial: the server writes it again), so every client shows them at the server's word.
--   Who else a Cure healed (net kh2sora_curefx, sv_magic.lua): KH2's element 4 with its sound on each, whoever he is; once while two come at once.
-- Logs, kh2sora_debug_fx 1: "SCUT %d spell=%s state=%d src=%s", "SCUT %d limit=%s ok=%d why=%s src=%s", "SPELLDRAW spawn ply=%d kind=%s serial=%d fx=%d",
--   "SPELLDRAW elem=%s late=%.0f" (drawn now, late = GFR after its start: not decoded before), "SPELLDRAW stop ply=%d serial=%d"; kh2sora_debug_move 1: "CAST pred start spell=%s motion=%s".
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local Spells = need("kh2sora/core/spells.lua")
local Magic = Spells.Magic -- this file's own instance: the data is set on it here
local SpellDraw = need("kh2sora/core/spelldraw.lua")
SpellDraw.Magic = Magic
local FX = need("kh2sora/core/fxplay.lua")
local FxPack = need("kh2sora/core/fxpack.lua")
local FxDrive = need("kh2sora/core/fxdrive.lua")
local FxBind = need("kh2sora/core/fxbind.lua")
local Ready = need("kh2sora/core/fxready.lua")
local M = need("kh2sora/core/movemath.lua")
local Limit = need("kh2sora/core/limit.lua")
local Units = need("kh2sora/core/units.lua")
local Params = need("kh2sora/core/params.lua")

KH2Sora.GenLoad:when("kh2sora/gen/magic.lua", { shared = true }, function(t) Magic.set_data(t) end)

local cvMagic = GetConVar("kh2sora_feature_magic")
local cvMagic2 = GetConVar("kh2sora_feature_magic2")
local cvForm = GetConVar("kh2sora_feature_formmagic")
local cvLevel = GetConVar("kh2sora_magic_level")
local cvShort = GetConVar("kh2sora_magic_shortcuts")
local cvFx = GetConVar("kh2sora_feature_fx")
local cvDebugFx = GetConVar("kh2sora_debug_fx")
local cvDebugMove = GetConVar("kh2sora_debug_move")

local function dbg(fmt, ...)
	if cvDebugFx and cvDebugFx:GetBool() then KH2Sora.Log(fmt, ...) end
end
local function ui(name)
	if KH2Sora.Sound and KH2Sora.Sound.play_ui then KH2Sora.Sound.play_ui(name) end
end

function KH2Sora.MagicOn() return cvMagic ~= nil and cvMagic:GetBool() end
local function two() return cvMagic2 ~= nil and cvMagic2:GetBool() end
local function level() return cvLevel and cvLevel:GetInt() or 1 end

-- ---------------------------------------------------------------- what a press may do
local function able(ply)
	return IsValid(ply) and KH2Sora.IsSora(ply) and ply:Alive() and KH2Sora.HasKeyblade(ply)
		and not KH2Sora.EngineMoves(ply) and not (KH2Sora.AbilMenuOpen and KH2Sora.AbilMenuOpen())
		and not (KH2Sora.ItemsMenuOpen and KH2Sora.ItemsMenuOpen()) -- no spell behind a full screen
end
local function usable(ply) return KH2Sora.MagicOn() and able(ply) end
local function charging(ply) return ply:GetNW2Float("kh2sora_mpcharge", 0) > 0 end
local function formOf(ply) return ply.GetKS_form and ply:GetKS_form() or 0 end
function KH2Sora.LimitShort(ply) return IsValid(ply) and formOf(ply) == Limit.FORM and KH2Sora.DriveRows ~= nil and KH2Sora.DriveMenuPick ~= nil end
local limitShort = KH2Sora.LimitShort
local function shortUsable(ply) return (KH2Sora.MagicOn() or limitShort(ply)) and able(ply) end
local function casts(ply) return Magic.casts(formOf(ply), cvForm ~= nil and cvForm:GetBool()) end
local function stateOf(ply, spell)
	if not spell then return 5, "noslot" end
	if not casts(ply) then return 5, "form" end
	local s = Magic.entry_state(ply:GetNW2Int("kh2sora_mp", 0), charging(ply), spell)
	return s, s == 5 and "charge" or nil
end

local rows, rowsOf = {}, nil
function KH2Sora.MagicRows()
	if not KH2Sora.MagicOn() then return nil end
	local ply = LocalPlayer()
	local l = Magic.spells(two())
	if rowsOf ~= l then
		rows, rowsOf = {}, l
		for i, s in ipairs(l) do rows[i] = { id = s } end
	end
	for _, r in ipairs(rows) do r.state, r.why = stateOf(ply, r.id) end
	return rows, charging(ply), casts(ply)
end
function KH2Sora.SpellName(spell) return Magic.name(spell, level()) end

local slots, list, listOf, listTwo = { {}, {}, {}, {} }, nil, nil, nil
local function shortcuts()
	local str = cvShort and cvShort:GetString() or ""
	local t = two()
	if str ~= listOf or t ~= listTwo then list, listOf, listTwo = Magic.shortcuts(str, t), str, t end
	return list
end
local limitSlots = {}
function KH2Sora.ShortcutRows(drive)
	local ply = LocalPlayer()
	if limitShort(ply) then return Limit.short_rows(drive or KH2Sora.DriveRows(), limitSlots) end
	local l, lv = shortcuts(), level()
	for i, r in ipairs(slots) do
		r.spell = l[i]
		r.state = stateOf(ply, r.spell)
		r.name, r.cost = r.spell and Magic.name(r.spell, lv) or nil, r.spell and Magic.cost(r.spell) or nil
	end
	return slots
end

-- row i of the page in Limit Form. No sound when it is taken: KH2 has none here (EXE), as with a spell
local function limitCast(i, id, src)
	local key = Limit.CMDS[i].key
	local ok, why = KH2Sora.DriveMenuPick(key)
	dbg("SCUT %d limit=%s ok=%d why=%s src=%s", id, key, ok and 1 or 0, ok and "-" or tostring(why), src)
	if not ok then ui("error") end
	return ok == true, why
end

local pending = 0
function KH2Sora.MagicCast(id, src)
	if KH2Sora.BossIntroPress then KH2Sora.BossIntroPress() end -- D-BOSS-32: also the keyboard's shortcuts
	if KH2Sora.HudPress then KH2Sora.HudPress() end
	local ply = LocalPlayer()
	if id >= 1 and id <= 4 and limitShort(ply) then
		if not able(ply) then return false, "off" end
		return limitCast((src == "pad" or src == "live") and Limit.short_row(id) or id, id, src)
	end
	if not usable(ply) then return false, "off" end
	local spell = Magic.cast_slot(shortcuts(), id, two())
	local state, why = stateOf(ply, spell)
	dbg("SCUT %d spell=%s state=%d src=%s", id, tostring(spell or "none"), state, src)
	if state == 5 then
		ui("error")
		return false, why
	end
	pending = id
	return true
end
function KH2Sora.TakeCast()
	local id = pending
	pending = 0
	return usable(LocalPlayer()) and id or 0
end
function KH2Sora.MagicImpulse(id) return Magic.impulse(id) end
function KH2Sora.MagicPick(spell, src) return KH2Sora.MagicCast(Magic.direct(spell, two()) or 0, src) end

-- L1 (cl_input.lua) / the key: the list shows, KH2's page sound both ways
local padL1, key, shown = false, false, false
function KH2Sora.ShortcutL1(held) padL1 = held end
function KH2Sora.ShortcutHeld() return (padL1 or key) and shortUsable(LocalPlayer()) end
function KH2Sora.ShortcutPad() return padL1 and shortUsable(LocalPlayer()) end -- (the pad's Triangle is a spell's then)
concommand.Add("+kh2sora_shortcut", function() key = true end, nil, "Hold: the keys 1 to 4 cast the spell shortcuts, in Limit Form its four attacks (Keyblade out)")
concommand.Add("-kh2sora_shortcut", function() key = false end)
concommand.Add("kh2sora_cast", function(_, _, args)
	local n = tonumber(args[1] or "")
	if not (n == 1 or n == 2 or n == 3 or n == 4) then return KH2Sora.Log("ERROR usage: kh2sora_cast 1..4") end
	if not (KH2Sora.MagicOn() or limitShort(LocalPlayer())) then return KH2Sora.Log("kh2sora_cast: kh2sora_feature_magic is 0") end
	KH2Sora.MagicCast(n, "cmd")
end, nil, "Cast spell shortcut 1 to 4 (kh2sora_magic_shortcuts), in Limit Form its attack 1 to 4")
hook.Add("PlayerBindPress", "kh2sora_magic", function(ply, bind, pressed, code)
	if KH2Sora.PadBind and KH2Sora.PadBind(code) then return true end -- a pad button through Garry's Mod: cl_pad.lua reads it
	if not key or not pressed or not shortUsable(ply) then return end
	local n = tonumber(string.match(bind, "^slot([1-4])$") or "")
	if not n then return end
	KH2Sora.MagicCast(n, "key")
	return true
end)

-- the mover's hook (sh_move.lua, as sv_magic.lua's on the server): the predicted line once per press, not per replay
function KH2Sora.MagicStep(_, s)
	local c = s.ev.cast_start
	if c and cvDebugMove and cvDebugMove:GetBool() and IsFirstTimePredicted() then
		KH2Sora.Log("CAST pred start spell=%s motion=%s", c.spell, c.motion)
	end
end

-- ---------------------------------------------------------------- the list without the command menu (place, size, colours GUESS)
local GLYPH = { "Y / Triangle", "X / Square", "A / Cross", "B / Circle" }
local STATE_COL = { [0] = Color(230, 230, 230), [2] = Color(255, 167, 0), [5] = Color(130, 130, 130) }
local BOX, EDGE = Color(10, 20, 50, 200), Color(140, 190, 255, 255)
hook.Add("HUDPaint", "kh2sora_magic", function()
	if not (KH2Sora.MagicOn() or limitShort(LocalPlayer())) then
		shown = false
		return
	end
	local held = KH2Sora.ShortcutHeld()
	if held ~= shown then
		shown = held
		ui("page")
	end
	if not held or (KH2Sora.CMenuActive and KH2Sora.CMenuActive()) then return end
	local s = math.max(0.7, ScrH() / 1080)
	local h, w, x = math.floor(34 * s), math.floor(400 * s), math.floor(40 * s)
	local y = ScrH() - math.floor(60 * s) - 4 * h
	surface.SetDrawColor(BOX)
	surface.DrawRect(x, y, w, 4 * h)
	surface.SetDrawColor(EDGE)
	surface.DrawOutlinedRect(x, y, w, 4 * h, 1)
	for i, r in ipairs(KH2Sora.ShortcutRows()) do
		local c, ty = STATE_COL[r.state], y + (i - 0.5) * h
		draw.SimpleText(key and tostring(i) or GLYPH[r.slot or i], "DermaDefaultBold", x + 10 * s, ty, c, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(r.name or "-", "DermaLarge", x + 120 * s, ty, c, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		if r.cost then
			draw.SimpleText(r.cost == 255 and "all MP" or r.cost .. " MP", "DermaDefaultBold", x + 310 * s, ty, c, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end
end)

-- ---------------------------------------------------------------- the recorded elements of this PC's build
local BUDGET_MS = 2.2 -- decode time per frame at most; shared with cl_fx.lua's own decoders (KH2Sora.FX.budget)
local MAXWAIT = 2 -- s: an element not decoded by then is not played
local AHEAD_S = 1 -- s: in a boss fight, how often it is asked what this player can cast (cl_fxready.lua)
local GRACE = 60 -- s without a spell before the decoded ones go (~88 bytes a vertex; ours)
local CAP = 32 -- elements of one Sora at once (ours: 4 spells x 4, twice)
local fxp = FX.new(nil)
local cache, wait, idle = FxDrive.cache(), {}, FxDrive.idle()
local idx, pack, packIdx, held = nil, nil, nil, false

local function fxOn() return cvFx ~= nil and cvFx:GetBool() and KH2Sora.FX ~= nil and KH2Sora.FX.draw ~= nil end
local said = false
local function none()
	if not said then KH2Sora.Log("MAGIC no fx (run Setup)") end
	said = true
end
-- gen/fxdrive.lua with a `magic` part | false (none) | nil (the server's mode is not known yet)
local function index()
	if idx ~= nil then return idx end
	local t, why = KH2Sora.GenLoad:read("kh2sora/gen/fxdrive.lua", { ownfirst = true, once = true })
	if why == "pending" then return nil end
	idx = type(t) == "table" and type(t.magic) == "table" and type(t.packs) == "table" and t.packs.magic
		and file.Exists(t.packs.magic.file, "GAME") and t or false
	if not idx then none() end
	return idx
end
local function loadElem(name, pause) -- pause: the sliced decode (core/fxpack.lua)
	if pack == nil then
		pack = KH2Sora.FX.pack_file(idx.packs.magic.file) or false -- read by pieces (fxsmooth)
		local n, err = 4096, nil
		while pack do
			packIdx, err = FxPack.index(pack.read(0, math.min(n, pack.size)) or "", pack.size)
			if err ~= "more" then break end
			n = n * 4
		end
		if not packIdx then
			pack = false
			none()
		end
	end
	if not pack then return nil, "no pack" end
	local E, err = FxPack.element(pack.read, name, util.Decompress, packIdx, pause)
	if E then E.store = name end
	return E, err
end
local function drop()
	if not held then return end
	FxDrive.drop(cache, function() return true end)
	wait, fxp.live = {}, {}
	held = false
	if pack then
		pack.close()
		pack, packIdx = nil, nil
	end
end

-- ---------------------------------------------------------------- one Sora's spells
local per = setmetatable({}, { __mode = "k" }) -- ply -> { str = { slot strings }, serial = { .. }, live = { spells }, motion, mseq }
local glowMat = nil
local BLIND_GFR, BLIND_U = 60, 120 -- a spell without data: its glow's length (1 s) and size (GUESS, ours)

local function yawOf(ply) return KH2Sora.DrawYaw and KH2Sora.DrawYaw(ply) or ply:GetAngles().y end
local function gm(p) return Vector(M.to_gmod(p)) end
local CENTRE = Vector(0, 0, Units.khcm_to_u(Params.soraMiddleUp.value)) -- his middle (KH2's bone word 0x4009)
local function placeAt(ply, d, o, now)
	if d.at == "tipl" then return KH2Sora.FX.tip and (KH2Sora.FX.tip(ply, true) or KH2Sora.FX.tip(ply)) or KH2Sora.FX.origin(ply) + CENTRE end
	if d.at == "tip" then return KH2Sora.FX.tip and KH2Sora.FX.tip(ply) or KH2Sora.FX.origin(ply) + CENTRE end
	if d.at == "friend" then
		if KH2Sora.IsSora(ply) then return KH2Sora.FX.origin(ply) + CENTRE end
		return KH2Sora.FX.place(ply) + Vector(0, 0, ply:OBBMaxs().z * Params.itemFxOther.value) -- (GUESS, as the items' effect)
	end
	if d.at == "centre" then return KH2Sora.FX.origin(ply) + CENTRE end
	if d.at == "feet" then return KH2Sora.FX.origin(ply) end
	if d.at == "shot" then
		local g, p = (now - o.t) * 60, nil
		if o.sim then p = Spells.part_pos(o.sim, d.part, math.max(0, g) % 1) else p = SpellDraw.shot(o, o.row, g) end
		return p and gm(p) or nil
	end
	return gm(d.pos or o.pos)
end
-- a form's shards and bolts: this client's own object up to GFR n, the ends the server saw (o.stops), homing on the same target
local Actor = include("kh2sora/core/actor.lua")
local function simTo(o, sim, n, ctx)
	local e, vols = o.target and ents.GetByIndex(o.target) or nil, {}
	if IsValid(e) then
		local c = Actor.point_drawn(e)
		ctx.target = M.from_gmod(c.x, c.y, c.z)
	end
	for _ = sim.gfr + 1, n do
		if sim.done then break end
		for i, g in pairs(o.stops or {}) do
			if sim.parts[i] and sim.gfr > g then sim.parts[i].done = true end
		end
		for _, v in ipairs(Spells.step(sim, 1, ctx)) do vols[#vols + 1] = v end
	end
	return vols
end
local function turned(o, d) -- which way an element that does not follow him looks
	local p = d.part and o.sim and o.sim.parts[d.part]
	return M.gmod_yaw(p and p.yaw or o.yaw)
end
local function place(ply, d, o, now)
	local p = placeAt(ply, d, o, now)
	if p and (d.up or 0) ~= 0 then p = p + Vector(0, 0, Units.khcm_to_u(d.up)) end
	return p
end
local function sound(elem, at, when, sp)
	local S = KH2Sora.Sound
	if elem and S and S.spell_sound then
		local w = S.spell_sound(elem)
		if w then sp.snd[#sp.snd + 1] = { elem = elem, at = at, t = when + w / 60 } end
	end
end

-- an element that starts now or later: decoded first, then played from its own frame 0 at t0
local function later(sp, ply, d, t0)
	sp.later = sp.later or {}
	sp.later[#sp.later + 1] = { name = d.elem, ply = ply, sp = sp, d = d, t0 = t0 }
end

-- Reflect: what its slot says now (a blocked hit more, the burst)
local function reflectNews(ply, sp, o, now)
	local old, kind, lv = sp.o, sp.o.kind, sp.o.lv
	local ix = not sp.plain and fxOn() and index() or nil
	if o.count > old.count then
		old.count = o.count
		if now >= (sp.flashEnd or 0) then -- (one at a time: DATA script)
			sp.flashEnd = now + Params.reflectFlash.value / 60
			local d = ix and SpellDraw.flash(kind, lv, old.air, ix, old.form)
			if d then later(sp, ply, d, now) end
			sound(SpellDraw.event(kind, lv, old.air, nil, old.form), ply, now, sp)
		end
	end
	if o.burst and not old.burst then
		old.burst = o.burst
		if o.burst < 1 then return end
		local t0 = old.t + Params.reflectLife.value / 60
		local d = ix and SpellDraw.burst(kind, lv, o.burst, old.row, ix, old.form)
		if d then later(sp, ply, d, t0) end
		sound(SpellDraw.event(kind, lv, old.air, o.burst, old.form), ply, t0, sp)
	end
end

local function begin(ply, o, now)
	local st = per[ply]
	o.row = Magic.row(o.kind, o.lv, o.fin, o.form)
	if not o.row then -- no usable gen/magic.lua here, but the spell can hurt this player: a glow where it started (GUESS size and life)
		none()
		if (now - o.t) * 60 >= BLIND_GFR then return end
		dbg("SPELLDRAW spawn ply=%d kind=%s serial=%d fx=0", ply:EntIndex(), o.kind, o.serial)
		st.live[#st.live + 1] = { o = o, snd = {}, blind = true }
		return
	end
	if SpellDraw.late(o, o.row, (now - o.t) * 60) then return end
	local sp = { o = o, snd = {} }
	local ix = fxOn() and index() or nil
	local motion = st.motion
	if motion and Magic.spell_of(motion) ~= o.kind then motion = nil end
	o.sim = o.form and Spells.spawn(o.kind, o.lv, o.fin, o) or nil
	local plan = ix and pack ~= false and SpellDraw.plan(o.kind, o.lv, o.air, o.row, ix, motion, o.sim) or nil
	dbg("SPELLDRAW spawn ply=%d kind=%s serial=%d fx=%d", ply:EntIndex(), o.kind, o.serial, plan and 1 or 0)
	-- (the elements have their own sounds: they play with or without the pack)
	for _, e in ipairs(SpellDraw.sounds(o.kind, o.lv, o.air, o.sim)) do sound(e.elem, e.point and gm(e.pos or o.pos) or ply, o.t + (e.t0 and e.t0(o.row) or 0) / 60, sp) end
	if plan then
		local names = {}
		for i, d in ipairs(plan) do
			names[i] = d.elem
			if d.t0 > 0 then
				later(sp, ply, d, o.t + d.t0 / 60)
			else
				wait[#wait + 1] = { name = d.elem, ply = ply, sp = sp, d = d, t0 = o.t + d.t0 / 60 }
			end
		end
		if o.kind == "reflect" then names = SpellDraw.names(o.kind, o.lv, ix, nil, o.form) end -- (its flash and bursts too)
		FxDrive.want(cache, names, true)
		held = true
	else -- the plain look: this client's own copy of the object, stepped to the same GFR
		sp.plain = o.sim or Spells.spawn(o.kind, o.lv, o.fin, { pos = o.pos, yaw = o.yaw, air = o.air })
	end
	st.live[#st.live + 1] = sp
	if o.kind == "reflect" then -- joined late: no flash for old hits, the burst if it runs
		local b = o.burst
		o.burst = nil
		if b then reflectNews(ply, sp, { count = o.count, burst = b }, now) end
	end
end

local function start(p, now)
	local d, o, e = p.d, p.sp.o, p.e
	if p.sp.over or not IsValid(p.ply) or not FxDrive.visible(e) then return end
	local pos = place(p.ply, d, o, now)
	if not pos then return end
	local yaw = d.at == "friend" and FxBind.WORLD_YAW or d.follow and yawOf(p.ply) or turned(o, d) -- (a friend may be an NPC; KH2 turns this one with nobody)
	if not FX.spawn(fxp, p.name, pos, yaw, p.t0, nil, { e = e, owner = p.ply, cap = CAP }) then return end
	dbg("SPELLDRAW elem=%s late=%.0f", p.name, (now - p.t0) * 60)
	local inst = fxp.live[#fxp.live]
	inst.sp, inst.d, inst.ply, inst.bind = p.sp, d, p.ply, FxBind.mode(d.elem)
	if d.fade then inst.fade0, inst.fadeLen = o.t + d.fade / 60, d.fade_len / 60 end
end

-- the cast motion of a Sora: which glow goes with it, its sound from the motion's start, its elements decoded before the shot
local function watchCast(ply, st, now)
	local AP = KH2Sora.AnimPick
	if not AP or not ply.GetMode or AP.mode_name(ply:GetMode()) ~= "cast" then
		st.mseq = nil
		return
	end
	local pick = KH2Sora.Anim and KH2Sora.Anim(ply)
	local kind = pick and Magic.spell_of(pick.base)
	if not kind or st.mseq == (pick.mseq or 0) then return end
	st.mseq, st.motion = pick.mseq or 0, pick.base
	local lv = level()
	local sp = { snd = {}, o = { t = now }, sound_only = true }
	local form = formOf(ply)
	sound(SpellDraw.glow_sound(kind, lv, form), ply, now - (pick.frame or 0) / 60, sp)
	st.live[#st.live + 1] = sp
	local ix = fxOn() and pack ~= false and index()
	if ix then
		local l = SpellDraw.names(kind, lv, ix, pick.base, form)
		if kind == "cure" and #player.GetAll() > 1 then l[#l + 1] = SpellDraw.friend(lv) end -- (it may heal them too)
		FxDrive.want(cache, l, true)
		held = true
	end
end

local function cut(ply, sp)
	sp.over = true
	dbg("SPELLDRAW stop ply=%d serial=%d", ply:EntIndex(), sp.o.serial or 0)
end

local function watchRing(ply, st, now)
	for i = 1, Spells.RING do
		local str = ply:GetNW2String("kh2sora_spell" .. i, "")
		if str ~= st.str[i] then
			st.str[i] = str
			local o = Spells.unpack(str)
			if o and o.serial ~= st.serial[i] then
				st.serial[i] = o.serial
				begin(ply, o, now)
			elseif o and o.stop then -- it ended early: a wall, a Guard, its Sora gone
				for _, sp in ipairs(st.live) do
					if sp.o.serial == o.serial then sp.o.stop = o.stop end
				end
			elseif o and o.stops then -- (formmagic) some of its shards
				for _, sp in ipairs(st.live) do
					if sp.o.serial == o.serial then sp.o.stops = o.stops end
				end
			elseif o and o.kind == "reflect" then
				for _, sp in ipairs(st.live) do
					if sp.o.serial == o.serial and not sp.blind then reflectNews(ply, sp, o, now) end
				end
			end
		end
	end
end

local function step(ply, st, now)
	local keep, SND = {}, KH2Sora.Sound
	for _, sp in ipairs(st.live) do
		local o = sp.o
		local gfr = (now - o.t) * 60
		for i = #sp.snd, 1, -1 do
			local s = sp.snd[i]
			if now >= s.t then
				if now - s.t < 0.5 and SND and SND.play_spell then SND.play_spell(s.at, s.elem) end
				table.remove(sp.snd, i)
			end
		end
		local alive = #sp.snd > 0
		if not sp.sound_only then
			if o.stop and gfr >= o.stop and not sp.over then cut(ply, sp) end
			if o.sim and o.sim.parts and o.kind == "blizzard" and not sp.plain then simTo(o, o.sim, math.floor(gfr) + 1, {}) end
			if sp.later then
				for i = #sp.later, 1, -1 do
					if sp.over then
						sp.later[i] = nil
					elseif now >= sp.later[i].t0 then
						wait[#wait + 1] = table.remove(sp.later, i)
						held = true
					end
				end
			end
			if sp.blind then
				alive = not sp.over and gfr < BLIND_GFR
			elseif not sp.over then
				alive = alive or not SpellDraw.late(o, o.row, gfr)
			end
		end
		if alive then keep[#keep + 1] = sp end
	end
	st.live = keep
end

-- who else a Cure healed: { live = { sp .. } } as a Sora's own spells, sp.ent = he
local healed = { live = {} }
local AGAIN = 0.5 -- s: a second Cure on the same friend that soon shows nothing more (ours: many casters at once)
net.Receive("kh2sora_curefx", function()
	local t, lv, n = net.ReadFloat(), net.ReadUInt(2), net.ReadUInt(6)
	if not KH2Sora.MagicOn() then return end
	local ix = fxOn() and pack ~= false and index() or nil
	local name = SpellDraw.friend(lv)
	for _ = 1, n do
		local ent, seen = net.ReadEntity(), false
		for _, sp in ipairs(healed.live) do seen = seen or sp.ent == ent and math.abs(t - sp.o.t) < AGAIN end
		if IsValid(ent) and not ent:IsDormant() and not seen then
			local sp = { ent = ent, o = { kind = "cure", lv = lv, t = t }, snd = {}, plain = not ix }
			healed.live[#healed.live + 1] = sp
			sound(name, ent, t, sp)
			dbg("SPELLDRAW friend ent=%d lv=%d fx=%d", ent:EntIndex(), lv, ix and 1 or 0)
			if ix then
				wait[#wait + 1] = { name = name, ply = ent, sp = sp, d = { elem = name, at = "friend", follow = true }, t0 = t }
				FxDrive.want(cache, { name }, true)
				held = true
			end
		end
	end
end)

-- a boss fight of this player's (cl_fxready.lua): what he can cast is decoded before he does, base Sora's and each form's
local aheadAt = 0
local function ahead(now)
	if now < aheadAt and now > aheadAt - AHEAD_S - 1 then return end
	local ix = fxOn() and pack ~= false and index()
	if not ix then return end
	aheadAt = now + AHEAD_S
	local lv, on = level(), cvForm ~= nil and cvForm:GetBool()
	for _, kind in ipairs(Ready.spells(function(s) return Magic.known(s, two()) end, shortcuts(), KH2Sora.FxReady.lean)) do
		FxDrive.want(cache, SpellDraw.names(kind, lv, ix))
		for _, form in ipairs(KH2Sora.FxReady.forms()) do
			if Magic.casts(form, on) then FxDrive.want(cache, SpellDraw.names(kind, lv, ix, nil, form)) end
		end
	end
	held = held or FxDrive.busy(cache)
end
function KH2Sora.MagicDecoded() -- -> { busy, rough = not all smoothed, n, mb } | nil: the magic is off (cl_fxready.lua)
	if not (KH2Sora.MagicOn() and fxOn()) or pack == false or idx == false then return nil end
	return { busy = FxDrive.busy(cache), rough = KH2Sora.FX.unsmoothed ~= nil and KH2Sora.FX.unsmoothed(cache.elems), n = FxDrive.count(cache), mb = FxDrive.bytes(cache) / 1048576 }
end

local was = false
hook.Add("Think", "kh2sora_magic", function()
	if not KH2Sora.MagicOn() then
		if was then
			was, pending, per = false, 0, setmetatable({}, { __mode = "k" })
			healed.live = {}
			drop()
		end
		return
	end
	was = true
	local now = UnPredictedCurTime()
	local busy = false
	for _, ply in ipairs(player.GetAll()) do
		if IsValid(ply) and KH2Sora.IsSora(ply) and not ply:IsDormant() then
			local st = per[ply]
			if not st then
				st = { str = {}, serial = {}, live = {} }
				per[ply] = st
			end
			watchCast(ply, st, now)
			watchRing(ply, st, now)
			step(ply, st, now)
			if #st.live > 0 then busy = true end
		elseif per[ply] and not (IsValid(ply) and KH2Sora.IsSora(ply)) then
			per[ply] = nil
		end
	end
	if #healed.live > 0 then
		for i = #healed.live, 1, -1 do if not IsValid(healed.live[i].ent) then table.remove(healed.live, i) end end
		step(nil, healed, now)
		busy = true
	end
	local hold = KH2Sora.FxReady ~= nil and KH2Sora.FxReady.held()
	if hold then ahead(now) end
	if not held then return end
	local FXP = KH2Sora.FX
	local left = 0
	if FxDrive.busy(cache) and FXP and FXP.budget then
		if hold and #wait == 0 and not FxDrive.hurried(cache) and FXP.small then left = FXP.small() else left = FXP.budget(BUDGET_MS) end
	end
	if left > 0 then
		local t0 = SysTime()
		local n = FxDrive.pump(cache, loadElem, function() return SysTime() * 1000 end, left)
		FXP.spent((SysTime() - t0) * 1000)
		if n > 0 then
			for _, e in pairs(cache.elems) do if e then FXP.flow_ahead(e) end end
		end
		if pack and not FxDrive.busy(cache) then pack.close() end -- opened again for the next element
	end
	for _, p in ipairs(FxDrive.flush(wait, cache, now, MAXWAIT)) do start(p, now) end
	if not fxOn() then fxp.live = {} end
	if FxDrive.idle_step(idle, busy or hold or #wait > 0 or #fxp.live > 0, now, GRACE) then drop() end
end)

-- ---------------------------------------------------------------- drawing
local PLAIN = { fire = Color(255, 120, 40), blizzard = Color(150, 220, 255), thunder = Color(255, 240, 120), cure = Color(120, 255, 140), magnet = Color(170, 90, 255), reflect = Color(190, 255, 240) } -- GUESS
local CURE_GFR = 60 -- the plain Cure glow's length (GUESS)
local function plainDraw(ply, sp, now)
	local o, p = sp.o, sp.plain
	local gfr = math.floor((now - o.t) * 60)
	if gfr < 0 then return end
	local col = PLAIN[o.kind] or PLAIN.fire
	glowMat = glowMat or Material("sprites/light_glow02_add")
	if sp.blind then
		render.SetMaterial(glowMat)
		return render.DrawSprite(gm(o.pos), BLIND_U, BLIND_U, col)
	end
	if o.kind == "cure" then
		if gfr >= CURE_GFR then return end
		render.SetMaterial(glowMat)
		return render.DrawSprite(KH2Sora.FX.place(ply) + CENTRE, 120, 120, col)
	end
	if o.kind == "magnet" or o.kind == "reflect" then -- (both have parts without an attack: straight from the data row)
		local row, at, r = o.row, gm(o.pos), nil
		if o.kind == "magnet" then
			r = row[20] * SpellDraw.scale(o, row, gfr)
		else
			at = KH2Sora.FX.place(ply) + CENTRE
			local life = Params.reflectLife.value
			r = gfr < life and row[21] or (o.burst or 0) > 0 and gfr < SpellDraw.life(o.kind, row) and row[21 + 3 * o.burst] or 0
		end
		if r <= 0 then return end
		render.SetMaterial(glowMat)
		return render.DrawSprite(at, Units.khcm_to_u(r) * 2, Units.khcm_to_u(r) * 2, col)
	end
	-- each GFR once (a frame can hold none or some): the volumes of the newest one
	if not p.done and gfr >= p.gfr then
		local pos = KH2Sora.FX.place(ply)
		local ctx = { owner_pos = M.from_gmod(pos.x, pos.y, pos.z) }
		local vols = p.parts and simTo(o, p, gfr + 1, ctx) or Spells.step(p, gfr - p.gfr + 1, ctx)
		sp.vols = {}
		for _, v in ipairs(vols) do
			if v.g >= gfr then sp.vols[#sp.vols + 1] = v end
		end
	end
	if p.done and gfr >= p.gfr then return end
	render.SetMaterial(glowMat)
	for _, v in ipairs(sp.vols or {}) do
		render.DrawSprite(gm(v.c), Units.khcm_to_u(v.r) * 2, Units.khcm_to_u(v.h) * 2, col)
	end
end

local function ready(now) -- the recordings of the spells, each at its place in this picture
	local keep = {}
	for _, inst in ipairs(fxp.live) do
		local k = inst.sp.o.kind
		local ok = not (inst.sp.over and (inst.d.at == "shot" or k == "magnet" or k == "reflect" or k == "fire" and inst.sp.o.form)) and IsValid(inst.ply)
		if inst.d.scale and (now - inst.sp.o.t) * 60 >= SpellDraw.life(k, inst.sp.o.row) then ok = false end -- (the recording is as long as Master's)
		if inst.d.scale then inst.scale = SpellDraw.scale(inst.sp.o, inst.sp.o.row, (now - inst.sp.o.t) * 60) end
		-- s9 (decided): KH2 ties some to him at their start only (Reflect's bursts): from then on they stay
		if ok and (inst.d.follow and not (inst.bind == "start" and now > inst.t0) or inst.d.at == "shot") then
			local pos = place(inst.ply, inst.d, inst.sp.o, now)
			ok = pos ~= nil
			inst.pos = pos or inst.pos
			if inst.d.follow then inst.yaw = inst.bind == "pos" and inst.yaw or yawOf(inst.ply) elseif inst.d.part then inst.yaw = turned(inst.sp.o, inst.d) end
		end
		if ok then keep[#keep + 1] = inst end
	end
	fxp.live = keep
	local rows = FX.frames(fxp, now)
	if KH2Sora.BossAlone then -- (cl_boss.lua: a scene that shows one Sora)
		for i = #rows, 1, -1 do if rows[i].inst and KH2Sora.BossAlone(rows[i].inst.ply) then table.remove(rows, i) end end
	end
	return rows
end
KH2Sora.FxAnew = KH2Sora.FxAnew or {}
function KH2Sora.FxAnew.magic(who) FX.drop(fxp, function(i) return who(i.ply) end) end -- (D-BOSS-651: cl_boss.lua)
local given = nil -- the picture whose spells are drawn in a boss's list (cl_fx.lua FxGives)
KH2Sora.FxGives = KH2Sora.FxGives or {}
function KH2Sora.FxGives.magic()
	if not was or #fxp.live == 0 or not fxOn() or given == FrameNumber() then return nil end
	given = FrameNumber()
	local rows = ready(UnPredictedCurTime())
	KH2Sora.FX.sight(rows)
	return rows
end
hook.Add("PostDrawTranslucentRenderables", "kh2sora_magic", function(depth, sky, sky3d)
	if KH2Sora.TownOrder then KH2Sora.TownOrder.first(depth, sky, sky3d) end -- what Twilight Town still owes (cl_townorder.lua)
	if KH2Sora.ArenaDraw then KH2Sora.ArenaDraw(depth, sky, sky3d) end -- then the glass platform, over all of the map (cl_arena.lua)
	if depth or sky or sky3d or not was then return end
	local now = UnPredictedCurTime()
	if KH2Sora.BossFxFirst then KH2Sora.BossFxFirst() end -- (one list with a boss's: cl_bossfx.lua)
	if KH2Sora.BossDry and KH2Sora.BossDry("magic", fxp.live) then return end -- (the water's pictures in a boss fight: cl_bossfx.lua)
	if given == FrameNumber() then given = nil -- (drawn already)
	elseif #fxp.live > 0 and fxOn() then KH2Sora.FX.draw(ready(now), true) end
	for _, sp in ipairs(healed.live) do
		if sp.plain and IsValid(sp.ent) and not sp.ent:IsDormant() and not (KH2Sora.BossAlone and KH2Sora.BossAlone(sp.ent)) then plainDraw(sp.ent, sp, now) end
	end
	for ply, st in pairs(per) do
		if IsValid(ply) and not ply:IsDormant() and not (KH2Sora.BossAlone and KH2Sora.BossAlone(ply)) then
			for _, sp in ipairs(st.live) do
				if (sp.plain or sp.blind) and not sp.over then plainDraw(ply, sp, now) end
			end
		end
	end
end)
