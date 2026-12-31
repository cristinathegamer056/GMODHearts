-- KH2 animation on the Sora player (Task 13). Shared: the server poses him too (hitboxes / bone positions).
--   Behind replicated ConVar kh2sora_feature_anim. When on, for a player of class player_kh2sora whose
--   model is models/kh2sora/sora_body.mdl:
--     * the motion = core/animpick.lua from the NetworkVars Mode (1..11 = AnimPick.MODES, 0 = none), ModeGFR and
--       ClockFrac (Task 12 sets them from core/loco.lua). Mode 0 (no Loco state yet): idle on a local clock.
--     * the sequence is the motion's blend variant (<name>, <name>_b8, <name>_b16: the fade-in = KH2's blend for this
--       change, builder/gmod/qc.py); the cycle is set from the KH2 clock every frame with playback rate 0, so jump /
--       fall wrap to their loop frame (8 / 12) and land holds its end (our notes).
--     * GMod's own gestures (jump, attack, reload) and ear / mouth flex are off; the base UpdateAnimation is skipped.
--   KH2Sora.Anim(ply) -> the AnimPick result for this frame (nil when not active). cl_parts.lua copies it to the parts.
--   kh2sora_debug_anim 1 (client): logs "kh2sora: ANIM seq=%s cycle=%.2f frame=%.2f t=%.2f mode=%s blend=%d
--   body=<sequence> <cycle> src=%s"
--   for the local player on every motion change and every 10 GFR.
--   kh2sora_debug_anim_mode <idle|walk|run|jump|fall|land> (client, test only): while Mode is 0, the local player plays
--   that motion on the local clock (restarted at each change), to see loops / scale keys without Task 12's movement.
--   s7 combo-smooth:
--     kh2sora_feature_battlestance 1: in the battle stance (KH2Sora.StanceMode 1 = KH2's battle mode unless the host set another distance, sh_move.lua / core/bstance.lua) idle / walk / run
--       play bidle / bwalk / brun (slots 0 / 4 / 8), the pose every ground swing starts and ends on. A model built before
--       them (no "bidle" sequence) keeps the field loops (log once: "kh2sora: ANIM no battle sequences ...").
--     kh2sora_feature_drawsmooth 1 (client): the motion time and facing drawn per frame by core/drawsmooth.lua from the
--       per-tick NetworkVars, so the pose and facing move every frame like the engine-drawn origin. Local player
--       (combofix D1): DS.draw reads the mode clock at the origin's render time (UnPredictedCurTime / TickInterval - 1,
--       measured on g1 and on predicted MP clients; the values belong to tick floor(UnPredictedCurTime / TickInterval)), so every motion runs at 60 GFR/s of real time (EXE) and a cut shows on the frame
--       the render time passes it; the motion / battle flag drawn are that time's (so st.pick.mode is the DRAWN mode,
--       up to one tick behind the NetworkVar). Only with kh2sora_feature_drawclock 1 (default 1 since s7); then a call from
--       inside a client prediction re-run (CurTime ~= UnPredictedCurTime) neither samples the clock nor fills the frame
--       cache. Otherwise, and for other players: DS.sample (D5).
--     kh2sora_debug_animframe 1 (client, local player): one line per frame,
--       "kh2sora: AFRAME rt=<RealTime> mode=<mode> seq=<seq> frame=<drawn frame> raw=<ModeGFR+ClockFrac> yaw=<drawn>
--       rawyaw=<Yaw> bm=<KS_bmode>", and after he is drawn "kh2sora: APOSE rt=.. org=<render origin> rh=<b172 R hand>
--       lh=<b080 L hand>" (world, units), to measure per-frame pose jumps (tests/live/combo_smooth.live).
--     kh2sora_debug_drawclock 1 (replicated: every client, every Sora it draws, combofix D1): one line per frame,
--       "kh2sora: DCLK ply=<entindex> loc=<1 = the local player> pred=<calls seen inside prediction so far> rt=<RealTime>
--       ft=<FrameTime> ct=<CurTime> uct=<UnPredictedCurTime> tc=<TickCount> key=<drawn motion> raw=<ModeGFR+ClockFrac>
--       t=<drawn time> g=<ModeGFR> cf=<ClockFrac> yaw=<drawn> ryaw=<tick facing> pos=<GetPos x,y> dp=<DrawPos x,y>
--       seq=<sequence> rkey=<the tick's motion>" (tests/live/drawclock.live, tools/drawclock.py).
--   drive task 9 (kh2sora_feature_drive 1 only; 0 = main exactly): the pick gets KS_form as the form (its motion rows,
--     gen/forms.lua via KH2Sora.FormsGen on this AnimPick instance; pick.form), mode jump with KS_hjump plays "hjump", and
--     KH2Sora.AnimSeq plays idle on a model without the motion (R17). KH2Sora.ApplyDrawOrigin(ply) (client) = the drawn
--     origin step of PrePlayerDraw, for cl_parts.lua's form draw.
KH2Sora = KH2Sora or {}

local AnimPick = include("kh2sora/core/animpick.lua")
assert(AnimPick, "kh2sora: animpick.lua failed to load")
KH2Sora.AnimPick = AnimPick
local EngMove = include("kh2sora/core/engmove.lua")
assert(EngMove, "kh2sora: engmove.lua failed to load")
local Hurt = include("kh2sora/core/hurt.lua")
assert(Hurt, "kh2sora: hurt.lua failed to load")
local Attack = include("kh2sora/core/attack.lua")
assert(Attack, "kh2sora: attack.lua failed to load")
local DS = include("kh2sora/core/drawsmooth.lua")
assert(DS, "kh2sora: drawsmooth.lua failed to load")
local Clock = include("kh2sora/core/clock.lua")
local Units = include("kh2sora/core/units.lua")
local Intro = include("kh2sora/core/bossintro.lua")
local DO = include("kh2sora/core/draworigin.lua") -- combofix drawn-origin fix (b) / (c)
assert(DO, "kh2sora: draworigin.lua failed to load")
assert(Clock, "kh2sora: clock.lua failed to load")
-- Phase 3 Task 10: the swings' lengths = gen/combat.lua's motion frames. sh_move.lua loaded that file once
-- (KH2Sora.CombatGen); given to THIS AnimPick instance (include() returns a new table each call). Missing: the swing
-- modes play idle (no attacks happen without it anyway).
AnimPick.set_attack(KH2Sora.CombatGen and KH2Sora.CombatGen.motion or nil)
-- drive task 9: the form's motion rows (gen/forms.lua, loaded once by sh_move.lua as KH2Sora.FormsGen) on THIS instance;
-- read only with kh2sora_feature_drive 1 (the form is passed to track only then)
local function setForms(gen)
	if not gen then return end
	for id, d in pairs(include("kh2sora/core/forms.lua").DEFS) do -- master task 1: every form row
		local fr = gen[d.key]
		if type(fr) == "table" then AnimPick.set_form(id, fr.seq) end
	end
end
setForms(KH2Sora.FormsGen)
-- release task 1: a remote client with kh2sora_feature_ownbuild 1 gets these tables a few ticks after load (sh_move.lua
-- calls these when its GenLoad:when fires late)
function KH2Sora.OnCombatGen(t) AnimPick.set_attack(t and t.motion or nil) end
KH2Sora.OnFormsGen = setForms
local Glide = include("kh2sora/core/glide.lua") -- final task 4
local SoraDown = include("kh2sora/core/soradown.lua")
assert(SoraDown, "kh2sora: core/soradown.lua did not load")
local BossCmd = include("kh2sora/core/bosscmd.lua") -- plan 4 Task 7: the held fighter's frame (heldPick)
local cvDrive = GetConVar("kh2sora_feature_drive") -- drive task 9 (kh2sora_init.lua)

local SORA_MODEL = "models/kh2sora/sora_body.mdl"
local cvFeature = CreateConVar("kh2sora_feature_anim", "1", FCVAR_REPLICATED,
	"1 = KH2 animation on the Sora player (Task 13)", 0, 1)
local cvDebug = CLIENT and CreateClientConVar("kh2sora_debug_anim", "0", false, false,
	"1 = log the local Sora's motion and cycle", 0, 1)
local cvForce = CLIENT and CreateClientConVar("kh2sora_debug_anim_mode", "", false, false,
	"test: motion the local Sora plays while Mode is 0 (idle walk run jump fall land)")
local cvBattle = GetConVar("kh2sora_feature_battlestance") -- s7
local cvSmooth = GetConVar("kh2sora_feature_drawsmooth")   -- s7
local cvAFrame = CLIENT and CreateClientConVar("kh2sora_debug_animframe", "0", false, false,
	"1 = log the local Sora's drawn motion frame / facing every frame (kh2sora: AFRAME / APOSE)", 0, 1)
local cvClock = GetConVar("kh2sora_feature_drawclock")   -- combofix D1
local cvChain = GetConVar("kh2sora_feature_chaintime") -- combofix D4: KH2's motion clock (0 then 2)
local cvDClock = GetConVar("kh2sora_debug_drawclock")     -- combofix D1 (replicated: every client logs)
local cvDOrg = GetConVar("kh2sora_feature_draworigin")   -- combofix drawn-origin fix (b) / (c)

-- combofix drawn-origin fix (b): the local Sora drawn at our own origin (core/draworigin.lua) while
-- kh2sora_feature_draworigin is 1. For the frame's drawing his client origin is set to it (PrePlayerDraw below) and
-- the engine's is put back: after the frame (PostRender), or at once when the drawn origin ends this frame. The saved
-- engine origin is stamped with its frame (fix round 1, review I2): one from an earlier frame (a PostRender that never
-- ran) is stale and is dropped, never written back (the engine set his origin again since). (SetRenderOrigin is not
-- used: it did not move the bones, review M2.)
local function restoreEngPos(ply, st)
	if not (st and st.engPos) then return end
	if st.engFrame == FrameNumber() then
		ply:SetPos(st.engPos)
	else
		st.engStale = (st.engStale or 0) + 1
	end
	st.engPos, st.engFrame = nil, nil
end
local function setDrawOrigin(ply, st, org)
	if org then
		if st then st.rorg = true end
	elseif st and st.rorg then
		restoreEngPos(ply, st)
		st.rorg = nil
	end
end
-- held (heldPick): the capture motion takes his bones metres away from where he stands (Axel's 254: 4.8 m), and the engine culls him by his render bounds
local WIDE = 600 -- u each way (ours; Axel's 254 with its root: 8 m)
local function wide(ply, st, on)
	if not on and not (st and st.bounds) then return end
	local mdl = ply:GetModel()
	if st.bounds and st.bounds.of ~= mdl then st.bounds = { of = mdl, ply:GetModelRenderBounds() }; st.wide = nil end -- another model since: its own size, not the old one's
	if on and not st.wide then
		st.bounds, st.wide = st.bounds or { of = mdl, ply:GetRenderBounds() }, true
		ply:SetRenderBounds(Vector(-WIDE, -WIDE, -WIDE), Vector(WIDE, WIDE, WIDE))
	elseif not on then
		ply:SetRenderBounds(st.bounds[1], st.bounds[2])
		st.wide = nil
		st.bounds = nil
	end
end
local cvAFinM, cvAFinF -- aircombo2 cleanup: looked up once, lazily (load order)
local cvRecovery = GetConVar("kh2sora_feature_recovery") -- recovery work: KH2's A010 (core/animpick.lua)

-- s7: does this model carry the battle loops (bidle / bwalk / brun)? A build before s7 does not.
local battleSeqs, battleWarned = {}, false
local function hasBattle(ply)
	local mdl = ply:GetModel() or ""
	local v = battleSeqs[mdl]
	if v == nil then
		v = ply:LookupSequence("bidle") >= 0 and ply:LookupSequence("bwalk") >= 0 and ply:LookupSequence("brun") >= 0
		battleSeqs[mdl] = v
		if not v and not battleWarned then
			battleWarned = true
			KH2Sora.Log("ANIM no battle sequences (bidle / bwalk / brun) in %s: field loops (rebuild: Convert-Sora)", mdl)
		end
	end
	return v
end

-- D-BOSS-473: KH2's start scene begins with Sora's battle idle at its frame 0 (FOOTAGE, all six of re_13: at 118 to 156 he is seen from the side and begins to turn his head, at 200 to
-- 242 he looks past the camera, DATA P_EX100.mset slot 0: 300 GFR, his head turned 60 degrees and back), in battle mode from the first picture on. So a fighter KH2's scene has
-- on its place stands in it on the scene's own time, and goes on from there until he does something else (same mode start mseq). -> that time (GFR) | nil
local function sceneIdle(ply, st, mseq, battle)
	local t0, s = ply.GetNW2Float and ply:GetNW2Float("kh2sora_introt", 0) or 0, st.scene
	local now = CLIENT and KH2Sora.BossDrawnTime and KH2Sora.BossDrawnTime() or CurTime()
	if t0 > 0 and now >= t0 then
		local text = ply:GetNW2String("kh2sora_intro", "")
		if not s or s.t0 ~= t0 or s.text ~= text then
			local m = Intro.read(text, t0)
			s = { t0 = t0, text = text, ends = m.at and t0 + m.len or 0 }
			st.scene = s
		end
		if now < s.ends then s.mseq, s.on = mseq, true return (now - t0) * 60 end
	end
	if s and s.on and battle and s.mseq == mseq and now >= s.t0 then return (now - s.t0) * 60 end
	if s then s.on = false end
	return nil
end

-- the empty-hand walk / run (nwalk / nrun)? A build before 2026-12-16 does not: he keeps the Keyblade's
local emptySeqs = {}
local function hasEmpty(ply)
	local mdl = ply:GetModel() or ""
	if emptySeqs[mdl] == nil then
		emptySeqs[mdl] = ply:LookupSequence("nwalk") >= 0 and ply:LookupSequence("nrun") >= 0
		if not emptySeqs[mdl] then KH2Sora.Log("ANIM no empty-hand walk / run in %s (rebuild: Convert-Sora)", mdl) end
	end
	return emptySeqs[mdl]
end

-- recovery work: does this model carry A010 (a010_24 / a010_27)? A build before it does not (then no A010, log once).
local a010Seqs, a010Warned = {}, false
local function hasA010(ply)
	local mdl = ply:GetModel() or ""
	local v = a010Seqs[mdl]
	if v == nil then
		v = ply:LookupSequence("a010_24") >= 0 and ply:LookupSequence("a010_27") >= 0
		a010Seqs[mdl] = v
		if not v and not a010Warned then
			a010Warned = true
			KH2Sora.Log("ANIM no A010 sequences (a010_24 / a010_27) in %s: no recovery (rebuild: Convert-Sora)", mdl)
		end
	end
	return v
end

function KH2Sora.AnimActive(ply)
	return cvFeature:GetBool() and KH2Sora.IsSora(ply) and ply.GetMode ~= nil
		and string.lower(ply:GetModel() or "") == SORA_MODEL
end

-- s3: KH2 Sora holds only the Keyblade. A GMod weapon (physgun etc.) hangs on a hand bone the KH2 skeleton does not
-- drive and floated at his chest with its glow: hide its world model while the KH2 animation runs.
-- s6 fix (our notes "weapon drawn after a switch"): DrawWorldModel(false) only hides the weapon out at that moment and
-- the next weapon's Deploy draws itself again, so the hide is re-applied per weapon (core/wephide.lua: switch, pickup,
-- give, respawn, become). Server: DrawWorldModel (networked EF_NODRAW). Client: the same check every frame before
-- rendering, for every drawn Sora (local and remote), so a predicted switch does not show the weapon for a few frames.
-- Log (only with kh2sora_debug_weapons 1): "kh2sora: WEAPON hide ply=<idx> class=<class> realm=sv|cl" (once per weapon
-- change), "WEAPON show" on leave.
-- Weapons task 6: with kh2sora_feature_weapons 1 a held kind (gun / melee / melee_hold / plain, core/wepdraw.lua) is NOT
-- hidden: GMod's world model draws in his hand on the ValveBiped.Bip01_R_Hand bone (cl_weapons.lua places it). With
-- the feature 0 KH2Sora.WeaponKind is nil for every weapon but the Keyblade, so every weapon stays hidden as before.
local WepHide = include("kh2sora/core/wephide.lua")
assert(WepHide, "kh2sora: wephide.lua failed to load")
local WepDraw = include("kh2sora/core/wepdraw.lua")
assert(WepDraw, "kh2sora: wepdraw.lua failed to load")
local function hideStep(ply, realm)
	ply.kh2sora_wephide = ply.kh2sora_wephide or {}
	local w = ply:GetActiveWeapon()
	local valid = IsValid(w)
	local active = KH2Sora.AnimActive(ply)
	local want = WepDraw.hide_wanted(active, active and KH2Sora.WeaponKind and KH2Sora.WeaponKind(ply) or nil)
	local act = WepHide.step(ply.kh2sora_wephide, want, valid and w or nil,
		valid and not w:GetNoDraw())
	if not act then return end
	if SERVER then
		ply:DrawWorldModel(act == "show")
	elseif act == "hide" then
		w:SetNoDraw(true)   -- client copy only; the server's networked EF_NODRAW agrees a tick later
	else
		return              -- show: the server's DrawWorldModel(true) is networked
	end
	if KH2Sora.WeaponDebug() then   -- kh2sora_debug_weapons 1 (weapons task 3)
		KH2Sora.Log("WEAPON %s ply=%d class=%s realm=%s", act, ply:EntIndex(), valid and w:GetClass() or "none", realm)
	end
end
if SERVER then
	hook.Add("Think", "kh2sora_hide_weapon", function()
		for _, ply in ipairs(player.GetAll()) do hideStep(ply, "sv") end
	end)
else
	hook.Add("PreRender", "kh2sora_hide_weapon", function()
		for _, ply in ipairs(player.GetAll()) do hideStep(ply, "cl") end
	end)
end

-- plan 4 Task 7: held in a boss's capture motion (sv_boss.lua NW2 vars; core/bosscmd.lua header): his model plays the
-- boss's sequence "<boss>_cap<slot>" (builder/gmod/bosscap.py, DATA B_EX390.mset 252..256 for Roxas) at 60 GFR/s from the
-- server time of its frame 0, a cut in and out (GUESS-light: the script passes blend 0 to obj_motion_capture, DATA; out not
-- read), held on its last frame. A model without the sequence (a build before this task) keeps the normal pick (Mode 0:
-- idle), one log line "ANIM no capture sequence <name> in <model> (rebuild: Convert-Sora)".
-- Client (boss clock, D-BOSS-21): the server puts him beside the boss at once, but the boss is drawn there a moment later. So
-- cl_boss.lua's KH2Sora.BossHold says what he is drawn in, on the boss's drawn time, and where (pick.draw_org); while a hold has begun
-- but is not drawn yet he stays as he was drawn last (place, facing, pose), so both, the white and the camera change in one frame.
local heldMissing = {}
local function heldPick(ply, st)
	local seq, len, t0, now, at, root, turned, face
	if CLIENT then
		if not KH2Sora.BossHold then return nil end
		local h, waits = KH2Sora.BossHold(ply)
		if waits and st.pick and st.org then
			if not st.wait then
				st.wait = {}
				for k, v in pairs(st.pick) do st.wait[k] = v end
				st.wait.draw_org, st.wait.draw_yaw = st.org, st.orgYaw
			end
			return st.wait
		end
		st.wait = nil
		if not h then return nil end
		seq, len, t0, now, at, root, face = h.seq, h.len, h.t0, KH2Sora.BossDrawnTime(), h.at, h.root, h.yaw
	else
		if ply:GetNW2Int("kh2sora_cap", 0) <= 0 then return nil end
		seq, len, t0, now = ply:GetNW2String("kh2sora_capseq", ""), ply:GetNW2Int("kh2sora_caplen", 0), ply:GetNW2Float("kh2sora_capt", 0), CurTime()
		if seq == "" then return nil end
	end
	if (ply:LookupSequence(seq) or -1) < 0 then
		local k = seq .. "@" .. tostring(ply:GetModel())
		if not heldMissing[k] then
			heldMissing[k] = true
			KH2Sora.Log("ANIM no capture sequence %s in %s (rebuild: Convert-Sora)", seq, tostring(ply:GetModel()))
		end
		return nil
	end
	local f, c = BossCmd.hold_frame(len, t0, now)
	if root then -- (Axel's 254: up the wall of fire; the real player stays where the script put him)
		local l, u, a, w = BossCmd.hold_root(root, f)
		local yaw = face or KH2Sora.DrawYaw(ply) -- (the hold's own: let go, he may look elsewhere while the hold is still drawn)
		local sn, cs = math.sin(math.rad(yaw)), math.cos(math.rad(yaw))
		at = (at or ply:GetPos()) + Vector(Units.khcm_to_u(a * cs - l * sn), Units.khcm_to_u(a * sn + l * cs), Units.khcm_to_u(u))
		turned = yaw + math.deg(w)
	end
	if not turned and face and KH2Sora.BossHandsFull and KH2Sora.BossHandsFull(ply) then turned = face end -- (he turns by his stick: his body on the clock of his place and of what he carries, D-BOSS-550)
	if not st.held then -- the motion after it starts fresh (a cut)
		st.tr, st.ds, st.held = AnimPick.new(), nil, true
	end
	-- fix round 1 (I1): in a Drive form the form body stays drawn (cl_parts.lua draws it for pick.form). Task 10 fix 1: the form
	-- models carry the capture sequences too (builder/gmod/bosscap.py for_body); a build without them plays idle there
	-- ("PARTS no sequence <seq> on <model>: idle", once per model)
	local form = cvDrive ~= nil and cvDrive:GetBool() and ply.GetKS_form and ply:GetKS_form() or nil
	if form == 0 then form = nil end
	return { seq = seq, base = seq, cycle = c, frame = f, blend_gfr = 0, mode = "held", t = f, raw_t = f, form = form, draw_org = at, draw_yaw = turned,
		src = "plan 4 Task 7: the boss's capture motion (DATA his mset), a cut (GUESS-light)" }
end

-- D-BOSS-80: beaten by a boss: KH2's motion 54 (EXE, blend 0) on the game over event's clock (core/soradown.lua), from the
-- blow's server time, so every screen shows the same
local function downPick(ply, st)
	local t0 = KH2Sora.DownT0 and KH2Sora.DownT0(ply) or 0
	if t0 <= 0 then st.down = nil; return nil end
	if not st.down then st.tr, st.ds, st.wait, st.held, st.down = AnimPick.new(), nil, nil, nil, true end -- a cut
	local g = SoraDown.game(((CLIENT and UnPredictedCurTime() or CurTime()) - t0) * 60)
	local f = math.floor(g)
	local p = AnimPick.track(st.tr, "blow", f, g - f, SoraDown.ANIM, false, false)
	p.mode, p.t, p.raw_t = "blow", g, g
	return p
end

-- a gesture (sh_gesture.lua), the drawn motion's clock t ; a model without it (a build from before): nil, he stands, one log line. The motion after it starts fresh, a standing
-- one with KH2's soft change blend_out, for as long as that motion plays (another name would be another change)
local gestMissing = {}
local function gesturePick(ply, st, anim, t)
	local seq, base, cycle, frame, blend, out = KH2Sora.GesturePick(anim, t)
	if not seq or (ply:LookupSequence(base) or -1) < 0 then
		local k = (base or anim) .. "@" .. tostring(ply:GetModel())
		if not gestMissing[k] then
			gestMissing[k] = true
			KH2Sora.Log("ANIM no gesture %s in %s: he stands (run Setup again)", base or tostring(anim), tostring(ply:GetModel()))
		end
		return nil
	end
	st.tr, st.gestOut, st.gestTo = AnimPick.new(), out, nil
	return { seq = seq, base = base, cycle = cycle, frame = frame, blend_gfr = blend, gesture = true, src = "DATA gen/gestures.lua" }
end
-- D-BOSS-604: his own motions in a boss's arrival and farewell (core/bossending.lua; the Keyblade stays in his hand). A model without them, a Drive form: his battle idle, as in
-- the start scene
local function endingPick(ply, st, form)
	local p = CLIENT and not form and KH2Sora.BossEndingPose and KH2Sora.BossEndingPose(ply) or nil
	if not p or (ply:LookupSequence(p.base) or -1) < 0 then return nil end
	st.tr = AnimPick.new()
	return { seq = KH2Sora.GestureVariant and KH2Sora.GestureVariant(p.base, p.blend) or p.base, base = p.base, cycle = p.frame / p.len, frame = p.frame, blend_gfr = p.blend, src = "DATA P_EX100" }
end
local function gestureOut(st)
	local p = st.pick
	if not st.gestOut or p.gesture then return end
	st.gestTo = st.gestTo or p.base
	if p.base ~= st.gestTo or p.base ~= "idle" and p.base ~= "bidle" then st.gestOut = nil return end
	p.blend_gfr = st.gestOut
	p.seq = KH2Sora.GestureVariant(p.base, st.gestOut)
end

-- once per frame (client) / tick (server) per player
local function stamp()
	if CLIENT then return FrameNumber() end
	return engine.TickCount()
end

function KH2Sora.Anim(ply)
	if not KH2Sora.AnimActive(ply) then
		if CLIENT then
			setDrawOrigin(ply, ply.kh2sora_anim, nil)
			restoreEngPos(ply, ply.kh2sora_anim) -- review I2: the inactive path puts the engine's origin back too
			wide(ply, ply.kh2sora_anim, false)
		end
		ply.kh2sora_anim = nil
		return nil
	end
	local st = ply.kh2sora_anim
	if not st then
		st = { tr = AnimPick.new(), t0 = CurTime(), at = -1 }
		ply.kh2sora_anim = st
	end
	local now = stamp()
	if st.at == now and st.pick then return st.pick end
	-- combofix D1 fix 1: a call from inside a client prediction re-run (CurTime = an older command's time) sees an
	-- older tick's NetworkVars: never let it sample the drawn clock or fill this frame's cache; the last pick stands
	-- (the frame's drawn call recomputes). With kh2sora_feature_drawclock 1 only (0 = the s7 path as it was).
	local predNow = CLIENT and math.abs(CurTime() - UnPredictedCurTime()) > 1e-5
	if predNow then st.predCalls = (st.predCalls or 0) + 1 end -- DCLK pred= (measured in MP)
	local inPred = predNow and cvClock and cvClock:GetBool() or false
	if inPred then
		if st.pick then return st.pick end
	else
		st.at = now
	end
	local held = downPick(ply, st) or heldPick(ply, st) -- D-BOSS-80; plan 4 Task 7
	if held then
		st.pick = held
		if CLIENT and not inPred then
			setDrawOrigin(ply, st, held.draw_org)
			if held.mode == "held" then wide(ply, st, true) end
			if not st.wait then st.org, st.orgYaw = held.draw_org or ply:GetPos(), held.draw_yaw or KH2Sora.DrawYaw(ply) end -- (a second hold right after)
		end
		return held
	end
	st.held = nil
	if CLIENT then wide(ply, st, false) end
	local name = AnimPick.mode_name(ply:GetMode())
	local gfr, frac, anim
	-- drive task 9: with kh2sora_feature_drive 1 the drawn form (KS_form) picks the form's motion rows; 0 = main exactly
	local drive = cvDrive ~= nil and cvDrive:GetBool() or false
	local form = drive and name ~= nil and ply.GetKS_form and ply:GetKS_form() or nil
	if form == 0 then form = nil end
	if name == "trinity" and KH2Sora.TrinityPose and KH2Sora.TrinityPose(ply) then name = KH2Sora.TrinityPose(ply) end -- its motion is over, the Limit is not (sh_trinity.lua)
	if name then
		st.t0 = nil
		gfr, frac = ply:GetModeGFR(), ply:GetClockFrac()
		-- Phase 2: the hurt modes' motion name (flinch_f, blow_b_land...) from the hit side / height NetworkVars,
		-- as core/loco.lua sets state.anim (Hurt.anim); roll plays by its mode name
		if (name == "attack" or name == "airattack" or name == "cast" or name == "limit" or name == "airlimit" or name == "trinity") and ply.GetKS_atk then -- cast: magic task 7
			-- phase 3: the swing = KS_atk (KH2 motion number, core/loco_pack.lua) as its name; frame = ModeGFR (the
			-- swing's own GFR, 0 at each swing start), so no drift against the hits (sv_combat sweeps the same GFR)
			anim = Attack.motion_name(ply:GetKS_atk())
		elseif name == "jump" and drive and ply.GetKS_hjump and ply:GetKS_hjump() then
			anim = "hjump" -- drive task 9: the High Jump's motion (B003 / slot 806, core/animpick.lua)
		elseif name == "idle" and KH2Sora.GestureAnim and KH2Sora.GestureAnim(ply) then
			anim = KH2Sora.GestureAnim(ply) -- a gesture (sh_gesture.lua), which one as a number below 0
		elseif ply.GetKS_hfront then
			anim = Hurt.anim(name, ply:GetKS_hfront(), ply:GetKS_hlow())
		end
	else
		-- Mode 0: no Loco state (before Task 12's glue, or reset): idle on a local 60/s clock
		local force = CLIENT and ply == LocalPlayer() and cvForce:GetString() or ""
		if force ~= "" and AnimPick.mode_id(force) > 0 then name = force end
		if force ~= st.force then st.force, st.t0 = force, nil end
		st.t0 = st.t0 or CurTime()
		local t = (CurTime() - st.t0) * 60
		gfr, frac = math.floor(t), t - math.floor(t)
	end
	-- a ladder, deep water: the engine moves him (sh_engmove.lua), he plays one of his own motions
	local way = name == nil and KH2Sora.EngineWay and KH2Sora.EngineWay(ply) or nil
	local look
	if way then
		if way == "water" and not KH2Sora.EngineDeep(ply) then way = "dry" end -- he wades: his run
		local v, at = ply:GetVelocity(), nil
		look, at = EngMove.look(way, ply:OnGround(), math.sqrt(v.x * v.x + v.y * v.y), ply:GetPos().z)
		if look ~= st.look then st.look, st.t0 = look, CurTime() end
		form = drive and ply.GetKS_form and ply:GetKS_form() or nil
		if form == 0 then form = nil end
		local t = at or (CurTime() - st.t0) * 60 + (look == "fall" and AnimPick.loop("fall", form) or 0) -- (from the Fall's loop on: he does not begin to fall)
		gfr, frac = math.floor(t), t - math.floor(t)
	else st.look = nil end
	local prevSeq = st.pick and st.pick.seq
	-- empty hands: KH2's walk / run without the Keyblade, and no battle stance (it holds one)
	local empty = name ~= nil and form == nil and KH2Sora.EmptyHands ~= nil and KH2Sora.EmptyHands(ply) and hasEmpty(ply) or false
	-- s7: KH2's battle mode -> the battle loops; the drawn motion time / facing between ticks (client)
	local battle = name ~= nil and cvBattle and cvBattle:GetBool() and ply.GetKS_bmode and KH2Sora.StanceMode(ply) == 1
		and not empty and hasBattle(ply) or false
	-- D4 (kh2sora_feature_chaintime): a motion at its GFR 0 shows 2 one frame later (Clock.motion_time, EXE)
	local kq = name ~= nil and cvChain and cvChain:GetBool() or false
	local rawT, drawYaw = kq and Clock.motion_time(gfr, frac) or gfr + frac, nil
	local rawKey = (name or "none") .. ":" .. tostring(anim)
	if name == "glide" and ply.GetKS_gbank_l then -- final task 4: the lean (not in rawKey: the mode's clock goes on through it)
		anim = Glide.motion(name, ply:GetKS_gbank_l() and "l" or ply:GetKS_gbank_r() and "r" or nil)
	end
	local drawOrg = nil -- fix (b): this frame's drawn origin (local Sora, kh2sora_feature_draworigin 1)
	-- recovery fix round 1: the mode start counter of the values drawn (DS.draw hands back the drawn tick's)
	local mseq = name ~= nil and ply.GetKS_mseq and ply:GetKS_mseq() or nil
	if inPred then
		-- no frame cache yet (the first frame): the tick values as they are, the drawn clock untouched
	elseif CLIENT and name and cvSmooth and cvSmooth:GetBool() then
		st.ds = st.ds or DS.new()
		local t
		if ply == LocalPlayer() and cvClock and cvClock:GetBool() then
			-- combofix (D1, kh2sora_feature_drawclock): the mode clock read at the origin's render time (one tick
			-- behind CurTime), so the pose runs at 60 GFR/s of real time; the motion, its battle flag and the facing are
			-- those of that time
			-- the tick a frame's values belong to = floor(CurTime / TickInterval): measured in singleplayer AND on
			-- predicted multiplayer clients (drawclock_mp.live: ct / TI - raw / tick_gfr spans exactly [0, 1)). Not
			-- engine.TickCount(): on a predicted client it lags that by a tick now and then (two commands in one count)
			local ti = engine.TickInterval()
			local c = UnPredictedCurTime() / ti
			local info
			-- D-BOSS-71: in the scene of a beaten boss his clock runs slower, or stands: what this tick ran, for the time between two ticks
			local slow = KH2Sora.BossSceneTick and KH2Sora.BossSceneTick(ply, math.floor(c + 1e-4) * ti)
			t, drawYaw, info = DS.draw(st.ds, c - 1, math.floor(c + 1e-4), rawKey, rawT,
				KH2Sora.DrawYaw(ply), ti * 60, { name = name, anim = anim, battle = battle, mseq = mseq, form = form },
				ply.GetKS_mseq and ply:GetKS_mseq() or nil, -- fix round 2: a new mode start = a cut, however late seen
				kq, slow)
			name, anim, battle, mseq = info.name, info.anim, info.battle, info.mseq
			form = info.form -- drive task 9: the drawn tick's form (nil with the feature off)
			-- fix (b) / (c), kh2sora_feature_draworigin 1: the origin at the same render time r = c - 1 as the pose, from
			-- the mover's end-of-tick origin (DrawPos: the server's / the predicted one) of the last two ticks, never past
			-- the newest (the engine extrapolates past it: B3 overshoot); the facing blended from the same two ticks
			-- review I3: not while the engine moves him (vehicle / seat, noclip, ladder, water, dead): Mode is not ours then
			if cvDOrg and cvDOrg:GetBool() and ply.GetDrawPos
				and not (KH2Sora.EngineMoves and KH2Sora.EngineMoves(ply)) then
				st.dorg = st.dorg or DO.new()
				local dp = ply:GetDrawPos()
				local tk = math.floor(c + 1e-4)
				-- the step's start (StepPrev, ClockFrac GFR ago): the mover's corner, for ticks no frame saw
				local sp = ply.GetStepPrev and ply:GetStepPrev()
				local corner = sp and { tick = tk - ply:GetClockFrac() / math.max(slow or ti * 60, 1e-3), x = sp.x, y = sp.y, z = sp.z } or nil
				DO.push(st.dorg, tk, dp.x, dp.y, dp.z, KH2Sora.DrawYaw(ply), corner)
				-- (fix round 1, review I1, tried and dropped: on a predicting client each predicted command's own
				-- end-of-tick values from FinishMove. Labelled by the command's predicted CurTime they ran ~6 ticks
				-- ahead of UnPredictedCurTime (drawn 7 ticks late); labelled relative to the newest = floor(c) they
				-- measured no better than this per-frame value: r3mp g1 off 0.25 u, 16 frames past the newest)
				local x, y, z, yaw, past = DO.at(st.dorg, c - 1)
				drawOrg, drawYaw = Vector(x, y, z), yaw
				st.dorgPast = past and (st.dorgPast or 0) + 1 or st.dorgPast
			end
		else
			-- other players: per snapshot, not per tick (D5); the local one with kh2sora_feature_drawclock 0 (s7 clock)
			t, drawYaw = DS.sample(st.ds, RealTime(), rawKey, rawT, KH2Sora.DrawYaw(ply), engine.TickInterval())
			if kq then t = DS.kh2_shown(t) end -- D-C1 (DS.draw does it inside)
			-- another player's Sora at his own newest places (DO.other), not at the engine's late one. Where the engine moves him (water,
			-- a seat ..: mode 0, not here) and when he is dead the engine's
			if ply ~= LocalPlayer() and cvDOrg and cvDOrg:GetBool() and ply.GetDrawPos then
				local mine = ply:Alive() and not (KH2Sora.EngineMoves and KH2Sora.EngineMoves(ply))
				st.oth = st.oth or { w = 0 }
				local o, now, e, d = st.oth, RealTime(), ply:GetPos(), ply:GetDrawPos()
				o.w = math.max(0, math.min(1, (o.w or 0) + (mine and 10 or -10) * math.min(now - (o.at or now), 0.1)))
				o.at = now
				if mine then d = Vector(DO.other(o, now, ply:GetMode() * 4096 + ply:GetKS_mseq(), ply:GetModeGFR() + ply:GetClockFrac(), d.x, d.y, d.z, engine.TickInterval())) else o.o = nil end
				if o.w > 0 and e:DistToSqr(d) < 250000 then -- e + (d - e) * o.w
					if mine then d:Sub(e) d:Mul(o.w) d:Add(e) drawOrg = d else drawOrg = e + (d - e) * o.w end -- (mine: d is a new one of ours)
				end
			end
		end
		gfr = math.floor(t)
		frac = t - gfr
	else
		st.ds = nil
		if kq then
			-- D4: the pose at KH2's clock; D-C1: drawn (client) at GFR 0 over a new motion's whole first frame
			local k = CLIENT and Clock.kh2_shown(rawT) or rawT
			gfr, frac = math.floor(k), k - math.floor(k)
		end
	end
	-- recovery work (kh2sora_feature_recovery): KH2's A010 between the battle and field variants (EXE)
	local recovery = name ~= nil and cvRecovery ~= nil and cvRecovery:GetBool() and hasA010(ply) or false
	local scene = name == "idle" and not look and anim == nil and not empty and cvBattle and cvBattle:GetBool() and hasBattle(ply) and sceneIdle(ply, st, mseq, battle) or nil
	if scene then gfr, frac, battle, recovery = math.floor(scene), scene - math.floor(scene), true, false
	elseif st.scene then st.scene.on = false end
	st.pick = name == "idle" and not look and anim == nil and endingPick(ply, st, form)
		or name == "idle" and not look and type(anim) == "number" and gesturePick(ply, st, anim, gfr + frac)
		or AnimPick.track(st.tr, look or name, gfr, frac, type(anim) ~= "number" and anim or nil, battle, recovery, mseq, form, empty)
	gestureOut(st)
	st.pick.form = form -- drive task 9: the form drawn (nil = base; cl_parts.lua draws the form body for it)
	st.pick.mode = name or "none"
	st.pick.swim = way == "water" or nil -- (cl_swim.lua)
	st.pick.engine = look ~= nil or nil -- (no sounds or effects of that motion: cl_sound.lua, cl_fx.lua)
	st.pick.mseq = mseq -- aerialrec task 5: the KS_mseq of the values drawn (cl_sound.lua's instance, as the mode)
	st.pick.t = gfr + frac
	st.pick.raw_t = rawT
	st.pick.draw_yaw = drawYaw
	if CLIENT and not inPred and KH2Sora.BoardFloor then -- the skateboard on a slope (cl_board.lua): on the floor under his middle
		local low = KH2Sora.BoardFloor(ply, st.pick, drawOrg or ply:GetPos())
		if drawOrg then drawOrg.z = drawOrg.z - low end -- (this picture's own Vector)
	end
	if CLIENT and not inPred and drawOrg and KH2Sora.FeetFloor then drawOrg.z = drawOrg.z - KH2Sora.FeetFloor(ply, st.pick, drawOrg) end -- stairs and slopes (cl_feet.lua)
	st.pick.draw_org = drawOrg
	if CLIENT and not inPred then
		if not drawOrg then st.dorg = nil end
		setDrawOrigin(ply, st, drawOrg)
		st.org, st.orgYaw = drawOrg or ply:GetPos(), drawYaw or KH2Sora.DrawYaw(ply) -- (heldPick)
	end
	if CLIENT and cvAFrame:GetBool() and ply == LocalPlayer() then
		KH2Sora.Log("AFRAME rt=%.4f mode=%s seq=%s frame=%.2f raw=%.2f yaw=%.1f rawyaw=%.1f bm=%d", RealTime(),
			st.pick.mode, st.pick.seq, st.pick.frame, rawT, drawYaw or KH2Sora.DrawYaw(ply), ply:GetYaw(),
			ply.GetKS_bmode and ply:GetKS_bmode() or -1)
	end
	-- aircombo2 task 6 fix 1: a REMOTE Sora's range 3 hold as this client sees it (MP proof that the others keep his height).
	-- kh2sora_debug_move 1 + kh2sora_feature_airfinish 1, client, not the local player, mode airattack, one line per network
	-- GFR from 2 GFR before the motion's nograv range to 2 after: "AFIN view ply= swing= gfr=<ModeGFR> hold=0|1 z=<GetPos().z>
	-- dz=<GetDrawPos().z>" (GMod units: z = the engine's interpolated origin, dz = the mover's networked end-of-tick origin)
	if CLIENT and not inPred and name == "airattack" and ply ~= LocalPlayer() then
		cvAFinM, cvAFinF = cvAFinM or GetConVar("kh2sora_debug_move"), cvAFinF or GetConVar("kh2sora_feature_airfinish")
		local cvM, cvF = cvAFinM, cvAFinF
		local m = cvM and cvM:GetBool() and cvF and cvF:GetBool() and KH2Sora.CombatGen and KH2Sora.CombatGen.motion
			and KH2Sora.CombatGen.motion[tostring(anim)]
		local ng = m and m.nograv
		local g = ply.GetModeGFR and ply:GetModeGFR() or -1
		if ng and g >= ng[1] - 2 and g <= ng[2] + 2 then
			local key = tostring(anim) .. ":" .. g .. ":" .. tostring(mseq)
			if st.afinView ~= key then
				st.afinView = key
				local d = ply.GetDrawPos and ply:GetDrawPos() or ply:GetPos()
				KH2Sora.Log("AFIN view ply=%d swing=%s gfr=%d hold=%d z=%.2f dz=%.2f", ply:EntIndex(), tostring(anim), g,
					(g >= ng[1] and g < ng[2]) and 1 or 0, ply:GetPos().z, d.z)
			end
		end
	end
	-- combofix (D1): the drawn clock against the engine's clocks, one line per drawn frame (tools/drawclock.py)
	if CLIENT and cvDClock and cvDClock:GetBool() and not inPred then
		local o, d = ply:GetPos(), ply.GetDrawPos and ply:GetDrawPos() or ply:GetPos()
		local loc = ply == LocalPlayer()
		KH2Sora.Log("DCLK ply=%d loc=%d pred=%d rt=%.5f ft=%.5f ct=%.5f uct=%.5f tc=%d key=%s raw=%.3f t=%.3f g=%d cf=%.3f yaw=%.2f ryaw=%.2f "
			.. "pos=%.3f,%.3f dp=%.3f,%.3f seq=%s rkey=%s ms=%s stl=%d rst=%d hld=%d cn=%d", ply:EntIndex(), loc and 1 or 0, st.predCalls or 0,
			RealTime(), FrameTime(), CurTime(), UnPredictedCurTime(),
			engine.TickCount(), (name or "none") .. ":" .. tostring(anim), rawT, gfr + frac, ply:GetModeGFR(),
			ply:GetClockFrac(), drawYaw or KH2Sora.DrawYaw(ply), KH2Sora.DrawYaw(ply), o.x, o.y, d.x, d.y,
			st.pick.seq, rawKey, ply.GetKS_mseq and tostring(ply:GetKS_mseq()) or "-",
			st.ds and st.ds.stale or 0, st.ds and st.ds.resets or 0, st.ds and st.ds.snap_holds or 0, loc and KH2Sora.CmdNewest or -1)
		if drawOrg then -- fix (b): our drawn origin, and how often it was held at the newest tick
			KH2Sora.Log("DORG rt=%.5f org=%.3f,%.3f,%.3f eng=%.3f,%.3f,%.3f past=%d rst=%d stale=%d", RealTime(),
				drawOrg.x, drawOrg.y, drawOrg.z, o.x, o.y, o.z, st.dorgPast or 0, st.dorg and st.dorg.resets or 0,
				st.engStale or 0)
		end
	end
	if CLIENT and cvDebug:GetBool() and ply == LocalPlayer() then
		local tick = math.floor(gfr / 10)
		if st.pick.seq ~= prevSeq or tick ~= st.logTick then
			st.logTick = tick
			-- body= / bodyseq= : what the player entity holds now (set on the previous frame)
			KH2Sora.Log("ANIM seq=%s cycle=%.2f frame=%.2f t=%.2f mode=%s blend=%d body=%s %.2f src=%s", st.pick.seq,
				st.pick.cycle, st.pick.frame, st.pick.t, st.pick.mode, st.pick.blend_gfr,
				ply:GetSequenceName(ply:GetSequence()), ply:GetCycle(), st.pick.src)
		end
	end
	return st.pick
end

-- combofix fix (b): the skinned body is drawn from its bone matrices, and the engine sets those up at the entity's own
-- origin: SetRenderOrigin alone moved GetRenderOrigin but not the bones (measured fix60 / fix60b: the root bone sat at
-- the engine's origin, also with SetupBones in PrePlayerDraw). So for the frame's drawing the local Sora's origin itself
-- is our drawn origin (bones, attachments, parts and effects follow it), and the engine's is put back after the frame
-- (PostRender), before the next frame's interpolation / prediction reads it
if CLIENT then
	-- drive task 9: also called by cl_parts.lua's form draw (its PrePlayerDraw returns true, which can stop this hook):
	-- idempotent within a frame
	function KH2Sora.ApplyDrawOrigin(ply)
		local st = ply.kh2sora_anim
		if not (st and st.rorg) then return end
		local p = KH2Sora.Anim(ply)
		if not (p and p.draw_org) then return end
		if st.engPos and st.engFrame ~= FrameNumber() then
			st.engPos, st.engFrame = nil, nil -- review I2: an earlier frame's (its PostRender did not run): stale, dropped
			st.engStale = (st.engStale or 0) + 1
		end
		if not st.engPos then st.engPos, st.engFrame = ply:GetPos(), FrameNumber() end
		if ply:GetPos() ~= p.draw_org then
			ply:SetPos(p.draw_org)
			ply:SetupBones()
		end
	end
	hook.Add("PrePlayerDraw", "kh2sora_draworigin", function(ply)
		if KH2Sora.PartsOf == ply then return end -- (cl_parts.lua: the engine asks again for each part that hangs on him)
		KH2Sora.ApplyDrawOrigin(ply)
	end)
	hook.Add("PostPlayerDraw", "kh2sora_draworigin", function(ply)
		if KH2Sora.PartsOf == ply then return end -- (cl_parts.lua: the engine asks again for each part that hangs on him)
		local st = ply.kh2sora_anim
		if not (st and st.engPos and cvDClock and cvDClock:GetBool()) or ply ~= LocalPlayer() then return end
		local id = ply:LookupBone("b000")
		local bp = id and ply:GetBonePosition(id)
		if bp then KH2Sora.Log("DBONE rt=%.5f b000=%.3f,%.3f,%.3f", RealTime(), bp.x, bp.y, bp.z) end
	end)
	hook.Add("PostRender", "kh2sora_draworigin", function()
		for _, ply in ipairs(player.GetAll()) do restoreEngPos(ply, ply.kh2sora_anim) end
	end)
end

-- combofix fix (b): where the local Sora is drawn this frame (the camera follows it): our drawn origin with
-- kh2sora_feature_draworigin 1, else the engine's
function KH2Sora.DrawOrigin(ply)
	local p = CLIENT and KH2Sora.Anim(ply)
	return p and p.draw_org or ply:GetPos()
end

-- the sequence id on this entity: the blend variant, else the plain motion (a model built before the variants)
-- drive task 9 (R17): with kh2sora_feature_drive 1 a model without that motion (base sora_body has no form "entry", a
-- form body has no "drivein") plays idle, no error (feature 0: -1 as before)
local aliasLogged = {} -- one log line per alias
function KH2Sora.AnimSeq(ent, pick)
	local id = ent:LookupSequence(pick.seq)
	if not id or id < 0 then id = ent:LookupSequence(pick.base) end
	if not id or id < 0 then -- master task 5: base Sora drawn for a form whose motion he lacks (AnimPick.FALLBACK)
		local alias = AnimPick.alias(pick.base, function(n) return (ent:LookupSequence(n) or -1) >= 0 end)
		if alias ~= pick.base then
			id = ent:LookupSequence(alias)
			if not aliasLogged[pick.base] then
				aliasLogged[pick.base] = true
				KH2Sora.Log("ANIM alias %s->%s model=%s", pick.base, alias, tostring(ent:GetModel()))
			end
		end
	end
	if (not id or id < 0) and (pick.base == "item" or pick.gesture or cvDrive ~= nil and cvDrive:GetBool()) then id = ent:LookupSequence("idle") end -- "item": a build from before the items
	return id or -1
end

hook.Add("CalcMainActivity", "kh2sora_anim", function(ply)
	local p = KH2Sora.Anim(ply)
	if not p then return end
	local id = KH2Sora.AnimSeq(ply, p)
	if id < 0 then return end
	return ACT_MP_STAND_IDLE, id
end)

hook.Add("UpdateAnimation", "kh2sora_anim", function(ply)
	local p = KH2Sora.Anim(ply)
	if not p then return end
	ply:SetPlaybackRate(0)
	ply:SetCycle(p.cycle)
	-- the body faces Sora's KH2 facing (NetworkVar Yaw, GMod degrees: eye yaw at a reset, Task 12 drives it); with a
	-- gun out the gun facing (KS_gun_face, weapons task 4: KH2Sora.DrawYaw in sh_move.lua)
	-- s7: the per-frame facing from core/drawsmooth.lua when kh2sora_feature_drawsmooth is 1 (p.draw_yaw)
	if CLIENT then
		local yaw = p.draw_yaw or (KH2Sora.DrawYaw and KH2Sora.DrawYaw(ply)) or ply:GetYaw()
		ply:SetRenderAngles(KH2Sora.BoardAngle and KH2Sora.BoardAngle(ply, yaw) or Angle(0, yaw, 0)) -- (BoardAngle: he lies along a hill on the skateboard)
	end
	return true -- skip the gamemode's (playback rate from speed, ear / mouth flex)
end)

-- weapons task 7: the event (fire / reload) goes to the gun pose (cl_gunpose.lua's recoil kick, client only). Every
-- client gets it for every player: the engine sends a remote player's real shot (measured on g2, fix round 1: a bot's
-- smg1 / pistol shots via kh2sora_dbg_fire_as -> "WPN kick ply=2 ... src=anim" on the host's client; a Lua
-- ply:DoAnimationEvent on the server is NOT sent, so kh2sora_dbg_animevent does not test this path)
hook.Add("DoAnimationEvent", "kh2sora_anim", function(ply, event, data)
	if KH2Sora.AnimActive(ply) then
		if CLIENT and KH2Sora.WeaponGesture then KH2Sora.WeaponGesture(ply, event, data, "anim") end
		return ACT_INVALID
	end
end)

-- s7: kh2sora_debug_animframe 1: where the hands were really drawn this frame (bones as set up for the draw)
if CLIENT then
	hook.Add("PostPlayerDraw", "kh2sora_debug_animframe", function(ply)
		if not cvAFrame:GetBool() or ply ~= LocalPlayer() or not KH2Sora.AnimActive(ply) then return end
		local o = ply:GetRenderOrigin() or ply:GetPos()
		local function bone(name)
			local id = ply:LookupBone(name)
			local p = id and ply:GetBonePosition(id)
			return p or o
		end
		local rh, lh = bone("b172"), bone("b080")
		KH2Sora.Log("APOSE rt=%.4f org=%.2f,%.2f,%.2f rh=%.2f,%.2f,%.2f lh=%.2f,%.2f,%.2f", RealTime(), o.x, o.y, o.z,
			rh.x, rh.y, rh.z, lh.x, lh.y, lh.z)
	end)
end
