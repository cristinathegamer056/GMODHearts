-- KH2 Keyblade effects, client (FX plan task 5): the Keyblade trail, the hit sparks and the Guard spark, drawn on every
-- client for every Sora it sees. Off (every hook returns at once) unless kh2sora_feature_fx 1.
-- Data (KH2-derived build output, git-ignored, made by Setup / Convert-Sora): lua/kh2sora/gen/fx.lua (the recorded
--   elements + the trail's look, builder/gmod/fxdata.py) and gen/blade.lua (per motion: `win` hit windows, `trail`
--   range-12 windows). This client's own build first (GAME path, compiled with an empty environment, as cl_sound.lua),
--   else the server's (LUA path). No gen/fx.lua (missing or stale): one line "kh2sora: FX no data (run Setup)", nothing
--   is drawn, no error, and the Guard spark's sound is NOT played here either (Think returns before the Guard spark);
--   with kh2sora_feature_guardclang 1 cl_sound.lua plays it instead (KH2Sora.FX.guard_plays). Materials:
--   materials/kh2sora/fx/<tex>.vtf.
-- Trail (core/trail.lua, KH2's pppRyjDrawShipolyBone): per Sora drawn this frame (PostPlayerDraw stamps him), once per
--   frame in the translucent pass (after every opaque draw, so the Keyblade part's bones are this frame's):
--   Trail.update with the drawn motion / frame (KH2Sora.Anim: pick.base, pick.frame), the key
--   motion # KS_mseq # KS_swing (core/fxpick.lua trail_key), base = the origin of the Keyblade part's bone TRAIL_BONE
--   "kb02" (= W_EX010 bone 2: the converter names Keyblade bone n "kb%02d", builder/gmod/compile.py) and axis = that
--   bone's local TRAIL_AXIS (0,-1,0) = KH2's bone 2 -X through skel.to_source (A M A^-1, KH2_TO_SOURCE maps KH x to
--   Source -> bone-local y), DATA + EXE (KH2's pppRyjDrawShipolyBone spans bone 2's -X, research B 1.3). Measured live
--   (fix round 1): kb02's farthest blade vertex sits at (-1.20, -30.67, 0) u in its frame = 78 KH cm on -y, KH2's tip
--   edge (trailOuter 78.1 cm = 30.75 u). The blade bones move against b178 in the swings (the old b178 + blade-line
--   basis was 10.6 .. 45 u off the drawn tip). A Keyblade model without kb02: b178 + KH2Sora.KbLine (cl_weapons.lua)
--   as before (GUESS for other models). window = gen/blade.lua motion.trail. No trail while the Keyblade part is not
--   drawn (KH2Sora.BladeDrawn, cl_parts.lua) or Sora is not anim-active (dead, not Sora). A Sora not drawn this frame
--   is neither stepped nor drawn.
--   Look: gen/fx.lua kiseki tex / blend / color, Trail.strip(r, kiseki.segs) as quads (core/fxpick.lua trail_quads).
--   GUESS: kiseki.keys (element 10's colour keys) are not decoded: flat colour.
-- Hit spark (core/fxplay.lua): the hit message kh2sora_snd (sv_sound.lua sends it while sound OR fx is on; cl_sound.lua's
--   receiver hands it here first) -> the attacker's drawn swing -> its atkp row's effect (core/fxpick.lua hit_element:
--   1 hit, 2 hit_finish, else none) -> spawned at the sent position (the target may already be gone), the attacker's
--   drawn yaw (GUESS: KH2 orients from the attack, EXE).
-- Guard spark: a Sora's BlockSeq goes up (sv_hurt.lua bumps it per blocked hit) -> element GUARD_ELEM at
--   core/fxpick.lua guard_spot (chest, towards the attacker: GUESS) + its own sound (cl_sound.lua play_effect: the recipe
--   "effects" row of that element). KH2 picks element 0xB or 0xC by owner +0x6C8 bit 7 (EXE), set for a
--   player (EXE): 0xB = sys11.
-- Deflect spark (guesses2-ghidra 10): a block by atkp 162 (RefactSelf 2: Guard Break, Flash Step 17..22, the Reflect's window) shows element
--   0xD = system.13: a Sora's SparkSeq goes up -> SPARK_ELEM at the same spot (SparkDir), same dormancy rule, its own sound
--   row sys13 (se000 #107).
-- Wall spark (fx plan task 6): a Sora's mode goes into the wall rebound (mode wall / airwall, KS_mseq moved: core/fxpick.lua
--   wall_step) -> "hit_guard" (W_EX010 element 3, EXE) at the blade's contact with the world: the drawn Keyblade's
--   grip -> tip line (kb02 basis, as the trail) traced against the map (MASK_SOLID_BRUSHONLY) when this client sees the mode
--   start (no netvar for the spot; GUESS: he has moved a few units with the rebound by then), turned from the hit normal
--   (FxPick.wall_yaw), + the wall clank (cl_sound.lua play_effect "wall" = se500 #10, EXE, needs kh2sora_feature_sound
--   and a build that carries the clip). The blade line missed or starts inside the wall (the rebound pose points it elsewhere):
--   a trace along his facing from his own axis at the blade's height, 3 blade lengths; still none: a blade length ahead of him,
--   turned back against his facing.
-- Drawing: PostDrawTranslucentRenderables (not the depth / skybox passes): one material per (texture, blend), UnlitGeneric
--   $additive (blend 0) / $translucent (blend 1), $vertexcolor $vertexalpha $nocull (no texture: vgui/white);
--   sparks = triangle lists (fxrec batches), trail = quads, mesh.Begin / mesh.End per batch.
-- Drive Forms (drive task 9, kh2sora_feature_drive 1 only): a form drawn by cl_parts.lua (KH2Sora.FormDrawn) gets a
--   ribbon per hand from gen/<form>_blade.lua r / l (each hand's own trail windows): right = the form's right Keyblade
--   (PartEnt "keyblade", kb02), left = PartEnt "keyblade_l" (kc02, same axis: GUESS); no left Keyblade = right only;
--   no gen/<form>_blade.lua = one line, the base trail. Trail lines then end " hand=valor_r|valor_l".
--   KH2Sora.FX.stamp(ply) = PostPlayerDraw's drawn stamp (the form draw).
-- Drive form effects (fxhook job, kh2sora_feature_drive 1 AND kh2sora_feature_fx 1; our notes D-DF-5): the packs
--   data_static/kh2sora/fx/<pack>.dat + their index gen/fxdrive.lua (formfx job, our notes; core/fxpack.lua
--   reads them, util.Decompress for the LZMA blocks; core/fxdrive.lua = the pure part). Per Sora this client sees, the drawn
--   motion (KH2Sora.Anim pick.base / pick.frame / pick.mseq) runs through core/sndtrig.lua against the effect trigger rows of
--   the drawn form (DATA recipe effect_caster rows): base Sora's drive-in A120 ("drivein", slot 210 GFR 0: sora.1 sphere +
--   sora.2..13 limb glows), a form's entry A121 ("entry", slot 215 GFR 0: <form>.1..12 + .100..102), Valor's swings (a303 /
--   a304 / a332 / a333) and its Aerial Recovery ("airrecover" GFR 0: valor.0, in place of base Sora's gen/fx.lua aerialrec).
--   Revert (KS_form back to 0, no motion): sora.15..27 (Kairi FX_REVERT set, GUESS-light). Placement (FxDrive.bone_name):
--   bone 16384 = his origin; 16387 = the drawn Keyblade's tip (Pub.tip; not drawn: the hand), 16393 = Params.soraMiddleUp above his
--   origin (both GUESS, fx hookup task 1); 16389 / 16390 = the right / left Keyblade's own bone (EXE; not drawn: the hand); else body bone b%03d of the drawn
--   body (the form's body while cl_parts.lua draws a form, else the player); placed and turned by that bone's
--   whole matrix (finalfx, EXE: the element's own offset goes along the bone's axes). A bound element follows the bone
--   every drawn frame (core/fxbind.lua: some take his place but not his turn, some only their start); an unbound one stays where it started. A LOOP element (sora.2..13, valor.1 / .5 / .6) ends when the
--   motion that started it ends (pick.base / mseq change), fading DRIVE_FADE s (GUESS: Kairi fm_fx_end(FXS_ENTER, 15)).
--   Decode: lazy per element, in slices, DRIVE_BUDGET_MS per frame (master review I5; an LZMA block of at most 512 KB raw is the longest uncut call); base Sora's drive set (change + revert) and the forms' elements
--   are queued when a drive-in (or a Sora already in a form) is first seen; a trigger that fires before its element is
--   decoded plays from its trigger time once decoded (DRIVE_MAXWAIT s at most; a late loop whose motion has ended is not
--   started). Everything decoded, queued, waiting and the pack bytes are dropped DRIVE_GRACE s after the last drive-in /
--   form / Drive effect anywhere, and at once when kh2sora_feature_drive or _fx goes 0 (packed strings,
--   core/fxpack.lua: all seven forms 66 MB). Pool: each Sora's Drive effects have their own DRIVE_CAP slots (FX extra.cap), apart from the shared spark
--   slots (Params.fxSlots), so two Drives never recycle each other or hit sparks; recorded-invisible elements are skipped.
--   Logs: once "FX drive index packs=%d forms=%s", per pack "FX drive pack <pack> bytes=%d elements=%d" and its first
--   decode "FX drive decode <elem> ok=1|0 ms=%.1f method=%d err=%s" (method 1 = LZMA via util.Decompress); "FX drive
--   drop n=%d why=idle|off"; no gen/fxdrive.lua: ONE "FX no drive effects (no gen/fxdrive.lua: run Convert-Sora)", nothing drawn; a
--   missing pack file: ONE "FX no drive pack <file>" (its elements stay undrawn). Debug (kh2sora_debug_fx 1): "FX drive
--   fire ply=%d motion=%s f=%.1f elem=%s", "FX drive spawn ply=%d elem=%s bone=%s bound=%d loop=%d tag=%s", "FX drive
--   cut ply=%d tag=%s n=%d", "FX drive revert ply=%d n=%d", "FX drive late elem=%s wait=%.2f", "FX drive skip
--   elem=%s why=%s".
-- Ability effects (fx hookup task 2; kh2sora_feature_fx 1 only, kh2sora_feature_drive not needed): base Sora's Guard Break, Flash
--   Step, Aerial Finish .. (FxDrive.ABILITY; packs "ground" / "air" of the same index) go the same way as the Drive effects. With
--   Drive 0 a Sora is watched from the networked start of such a move to the end of the drawn one; nobody else costs anything,
--   nothing is read before the first such move. A pack nobody needs for DRIVE_GRACE s is dropped alone ("why=unworn form=ground").
--   An index without them: ONE "FX no ability effects for <move> ..".
-- KH2Sora.FX.spawn(elemName, pos, yaw) -> bool   (task 6 uses it for the wall spark) pos Vector, yaw GMod degrees.
-- KH2Sora.FX.code(ply, what, at, tag) / .code_end(ply, tag)   effects started by code (fx hookup task 4; no caller yet: Limit)
-- KH2Sora.FX.on_hit(attacker, pos, n, yaw)        (cl_sound.lua's receiver) the spark of the window's owner (fx hookup task 3): the
--   Keyblade's, or for a body volume / atkp Flags & 2 the form's own (packs) / base Sora's (pack "ground" / "air")
-- Logs: "kh2sora: FX no data (run Setup)" (once), "kh2sora: FX data elements=%d frameHz=%d blade=%d ms=%.0f" (once);
--   with kh2sora_debug_fx 1: "kh2sora: FX spawn <elem> pos=%.0f,%.0f,%.0f", "kh2sora: FX trail on|off <motion> gfr=%d
--   ply=%d", "kh2sora: FX hit atk=%d motion=%s f=%.1f drawn=%.1f atkp=%s elem=%s", "kh2sora: FX guard ply=%d seq=%d elem=%s snd=%s",
--   "kh2sora: FX blade line ply=%d len=%.2f tip=%.2f b230=%s" (fallback basis only, once per Keyblade model),
--   "kh2sora: FX trail skip ply=%d why=%s" (once per reason), the off line adds "now=<motion> quads=<most ribbon quads
--   drawn in one frame>", once per (model, bone) "kh2sora: FX trail tip vertex <model>#<bone> bone=<its weight bone>
--   far=%.2f", and every drawn trail frame "kh2sora: FX trail tip ply=%d <motion> gfr=%.1f d=%.2f along=%.2f
--   off=%.2f": the ribbon's newest outer point vs the drawn Keyblade's tip vertex (skinned by its own weight bone, not
--   through the trail's base / axis), in units; along = the part along the blade (+ = the tip beyond the ribbon edge),
--   off = off it.
if not CLIENT then return end
KH2Sora = KH2Sora or {}
KH2Sora.FX = KH2Sora.FX or {}
local Pub = KH2Sora.FX

local function need(path)
	local m = include(path)
	assert(m, "kh2sora: " .. path .. " did not load")
	return m
end
local FX = need("kh2sora/core/fxplay.lua")
local Trail = need("kh2sora/core/trail.lua")
local FxPick = need("kh2sora/core/fxpick.lua")
local Units = need("kh2sora/core/units.lua")
local Params = need("kh2sora/core/params.lua")
local Attack = need("kh2sora/core/attack.lua")
local FxFlow = need("kh2sora/core/fxflow.lua") -- fxsmooth
local FxPack = need("kh2sora/core/fxpack.lua")
local FxDrive = need("kh2sora/core/fxdrive.lua")
local FxBind = need("kh2sora/core/fxbind.lua")
local SndTrig = need("kh2sora/core/sndtrig.lua")
local SndEvent = need("kh2sora/core/sndevent.lua")
local Forms = need("kh2sora/core/forms.lua")

local cvFeature = GetConVar("kh2sora_feature_fx")
local cvDebug = GetConVar("kh2sora_debug_fx")

local GUARD_ELEM = "sys11" -- system.11: the full Guard deflect (EXE, header)
local SPARK_ELEM = "sys13" -- system.13: the spark-only deflect (EXE, header)
local TRAIL_BONE = "kb02" -- W_EX010 bone 2 in the Keyblade part (DATA, header)
local TRAIL_AXIS = Vector(0, -1, 0) -- KH2's bone 2 -X in the converted bone frame (header)
local STRIDE = 9           -- FX.build / FxPick.trail_quads vertex stride

local function on()
	return cvFeature ~= nil and cvFeature:GetBool()
end

local function dbg(fmt, ...)
	if cvDebug and cvDebug:GetBool() then KH2Sora.Log(fmt, ...) end
end

-- ---- data ----
local state = "unchecked" -- "unchecked" | "on" | "off"
local fxData, bladeData, fxp = nil, nil, nil -- fxp = the spark player (core/fxplay.lua)

-- a gen file: this client's own build (GAME path, a table literal compiled with no globals), else the server's;
-- KH2Sora.GenLoad (sh_gen.lua, release task 1; kh2sora_feature_ownbuild 1 = only this PC's own build).
-- -> tbl | nil, pending (the server's mode not known yet: a remote client's first ticks)
local function readGen(rel)
	local t, why = KH2Sora.GenLoad:read(rel, { ownfirst = true, once = true })
	return t, why == "pending"
end

local function check()
	if state ~= "unchecked" then return state == "on" end
	local t0 = SysTime()
	local d, pending = readGen("kh2sora/gen/fx.lua")
	if pending then return false end -- ask again next frame
	state = "off"
	if type(d) ~= "table" or type(d.elements) ~= "table" then
		KH2Sora.Log("FX no data (run Setup)")
		return false
	end
	fxData = d
	bladeData = readGen("kh2sora/gen/blade.lua")
	fxp = FX.new(fxData)
	state = "on"
	local n, odd = 0, 0
	for _, e in pairs(fxData.elements) do
		n = n + 1
		for _, f in ipairs(e.frames or {}) do
			for _, b in ipairs(f.batches or {}) do
				if (#b.verts / 11) % 3 ~= 0 then odd = odd + 1 end
			end
		end
	end
	KH2Sora.Log("FX data elements=%d frameHz=%d blade=%d ms=%.0f", n, fxData.frameHz or 60, bladeData and 1 or 0,
		(SysTime() - t0) * 1000)
	if odd > 0 then KH2Sora.Log("FX %d batches are not whole triangles: their extra vertices are dropped", odd) end
	if not bladeData then KH2Sora.Log("FX no gen/blade.lua: no trail, no hit spark (run Setup)") end
	return true
end

-- ---- materials ----
local mats = {}
local function matFor(tex, blend)
	local name = FxPick.mat_name(tex, blend)
	local m = mats[name]
	if m then return m end
	local kv = {
		["$basetexture"] = tex and ("kh2sora/fx/" .. tex) or "vgui/white",
		["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$nocull"] = 1,
	}
	if blend == 1 then kv["$translucent"] = 1 else kv["$additive"] = 1 end
	m = CreateMaterial(name, "UnlitGeneric", kv)
	mats[name] = m
	return m
end

local VP = Vector(0, 0, 0)
-- per = vertices per primitive (3 triangles, 4 quads); a count that is not whole primitives drops the rest
-- n = the vertices of v to draw (nil = all of them)
local function drawVerts(mat, v, prim, per, n)
	local np = math.floor((n or #v / STRIDE) / per)
	if np < 1 then return end
	render.SetMaterial(mat)
	mesh.Begin(prim, np)
	for i = 1, np * per * STRIDE, STRIDE do
		VP:SetUnpacked(v[i], v[i + 1], v[i + 2])
		mesh.Position(VP)
		mesh.TexCoord(0, v[i + 3], v[i + 4])
		mesh.Color(v[i + 5], v[i + 6], v[i + 7], v[i + 8])
		mesh.AdvanceVertex()
	end
	mesh.End()
end

-- ---- drawn between KH2's steps (fxsmooth job) ----
-- KH2 steps its effects at 30 Hz; with 1 what has a partner in the next step runs to it (core/fxflow.lua), drawing only. 0 = the
-- recording as it is. This client's own, read every frame.
local cvSmooth = CreateClientConVar("kh2sora_fx_smooth", "0", true, false, "1 = draw KH2's effects between their 30 Hz steps (this client only)", 0, 1)
local flowQ, flowOf, flowJob = {}, setmetatable({}, { __mode = "k" }), nil -- elements waiting for their flow, seen ones, the one at work
local function wantFlow(e, front)
	if flowOf[e] or e.flow or e.packed and e.packed.flow then return end
	flowOf[e] = true
	table.insert(flowQ, front and 1 or #flowQ + 1, e)
end
-- one Think's share; -> the ms used
local function flowTick(budget)
	local t0 = SysTime()
	local function clock() return (SysTime() - t0) * 1000 end
	while clock() < budget do
		if not flowJob then
			local e = table.remove(flowQ, 1)
			if not e then break end
			flowJob = { e = e, ms = 0, max = 0 }
		end
		local job, a = flowJob, clock()
		local done, st, err = FxDrive.slice(job, function(pause)
			local b = job.e.frames[1]
			for _, f in ipairs(job.e.frames) do if f.batches[1] then b = f break end end
			return FxFlow.build(b and b.batches[1] and b.batches[1].verts and FxFlow.packed(job.e) or job.e, pause)
		end, clock, budget - a)
		a = clock() - a
		job.ms, job.max = job.ms + a, math.max(job.max, a)
		if not done then break end
		flowJob = nil
		if not st then
			KH2Sora.Log("FX smooth failed: %s", tostring(err)) -- it plays in KH2's steps
		else
			dbg("FX smooth bone=%s frames=%d paired=%d/%d blended=%d/%d ms=%.1f longest=%.1f", tostring(job.e.boneName or "-"), #job.e.frames,
				st.paired, st.tris, st.blended, st.moved, job.ms, job.max)
		end
	end
	return clock()
end

local flowAll, flowSeen -- the decoded set whose flows are asked for
local vbuf = {} -- every effect batch is built in this one table, then drawn (no garbage per frame)

-- cl_magic.lua's decoded elements: their flow before they are drawn; where its followed effects stand this frame
function Pub.flow_ahead(e) if cvSmooth:GetBool() then wantFlow(e) end end
-- where another player's Sora is drawn (sh_anim.lua DO.other); the local one and everything else: the entity's own place, as before
local function at(ply) return ply.GetDrawPos and ply ~= LocalPlayer() and Pub.origin(ply) or ply:GetPos() end
Pub.place = at
function Pub.origin(ply) return cvSmooth:GetBool() and KH2Sora.DrawOrigin and KH2Sora.DrawOrigin(ply) or ply:GetPos() end

-- draws FX.frames' list (also cl_magic.lua's, magic task 9)
function Pub.draw(live)
	if #live == 0 then return end
	local ang = EyeAngles()
	local right, up = ang:Right(), ang:Up()
	local smooth = cvSmooth:GetBool()
	for _, f in ipairs(live) do
		local basis = f.inst and f.inst.basis
		local fd, e = f.frame_data, smooth and f.inst and f.inst.e
		if e then
			wantFlow(e, true)
			if e.packed and e.packed.flow then fd = e.packed.frames[f.frame + 1] end
		end
		for _, b in ipairs(fd.batches) do
			local n
			if e and b.tk then
				n = FX.build_between(vbuf, b, f.pos, f.yaw, right, up, f.bound, f.alpha, f.u, f.scale, basis)
			else
				n = FX.build_batch(vbuf, b, f.pos, f.yaw, right, up, f.bound, f.alpha, f.scale, basis)
			end
			drawVerts(matFor(b.tex, b.blend), vbuf, MATERIAL_TRIANGLES, 3, n)
		end
	end
end

-- ---- public ----
function Pub.spawn(elem, pos, yaw)
	if not on() or not check() then return false end
	local ok = FX.spawn(fxp, elem, { x = pos.x, y = pos.y, z = pos.z }, yaw or 0, UnPredictedCurTime())
	if ok then dbg("FX spawn %s pos=%.0f,%.0f,%.0f", elem, pos.x, pos.y, pos.z) end
	return ok
end

-- sndfix2: true when this file plays the Guard spark (and its sound) for a BlockSeq rise: fx on and gen/fx.lua usable
-- (the Think below returns before the Guard spark otherwise). cl_sound.lua's Guard clang fallback stays silent then.
function Pub.guard_plays()
	return on() and check()
end

local function yawOf(ply)
	return KH2Sora.DrawYaw and KH2Sora.DrawYaw(ply) or ply:GetAngles().y
end

-- ---- per-Sora state ----
local per = setmetatable({}, { __mode = "k" }) -- ply -> { r = ribbon, frame, tag, motion, gfr, bseq }
local function stOf(ply)
	local s = per[ply]
	if not s then
		s = { r = Trail.new() }
		per[ply] = s
	end
	return s
end

-- s = a hand's trail state (the Sora's own for the base / right hand, s.lh for Valor's left); s.hand = nil (base) or
-- "valor_r" / "valor_l" (drive task 9: the lines end " hand=<hand>")
local function trailTag(s, tag, motion, gfr, ply)
	if tag == s.tag then return end
	local hs = s.hand and (" hand=" .. s.hand) or ""
	-- off: the frame (and motion, now=) that ended it; quads = the most ribbon quads drawn in one frame of that trail
	if s.tag then
		dbg("FX trail off %s gfr=%d ply=%d now=%s quads=%d%s", tostring(s.motion), math.floor(gfr or s.gfr or 0), ply:EntIndex(),
			tostring(motion), s.maxq or 0, hs)
	end
	if tag then dbg("FX trail on %s gfr=%d ply=%d%s", tostring(motion), math.floor(gfr or 0), ply:EntIndex(), hs) end
	s.tag, s.maxq = tag, 0
end

local function trailStop(ply, s, motion, gfr)
	if s.r.active then s.r = Trail.new() end
	trailTag(s, nil, motion, gfr, ply)
end

-- keyblades task 8: the span of the Keyblade drawn in that hand (this PC's gen/kbtrail.lua); nil = Params, the Kingdom Key
-- (feature 0, set 00, no row: one "KB fallback why=notrail"). One table per set: Trail.set_span restarts the ribbon on a change
local Keyblades = need("kh2sora/core/keyblades.lua")
local kbTrail = nil -- gen/kbtrail.lua | false
local spans = {}
local function spanOf(ply, left)
	if not (KH2Sora.KbOn and KH2Sora.KbOn() and KH2Sora.DrawnKb) then return nil end
	local set = KH2Sora.DrawnKb(ply, left)
	if set == "00" then return nil end
	if spans[set] ~= nil then return spans[set] or nil end
	if kbTrail == nil then
		local t, pending = readGen("kh2sora/gen/kbtrail.lua")
		if pending then return nil end
		kbTrail = type(t) == "table" and t or false
	end
	if not (kbTrail and kbTrail[set]) then
		KH2Sora.KbFallback("notrail", set)
		spans[set] = false
		return nil
	end
	spans[set] = Keyblades.trail(kbTrail, set)
	return spans[set]
end

local lineLogged = {}
local function logLine(ply, L)
	local kb = KH2Sora.PartEnt and KH2Sora.PartEnt(ply, "keyblade")
	local path = IsValid(kb) and kb:GetModel() or "?"
	if lineLogged[path] then return end
	lineLogged[path] = true
	local off = "none"
	local b2, b178 = IsValid(kb) and kb:LookupBone("b230"), IsValid(kb) and kb:LookupBone("b178")
	local m2, m178 = b2 and kb:GetBoneMatrix(b2), b178 and kb:GetBoneMatrix(b178)
	if m2 and m178 then off = string.format("%.2f", (m2:GetTranslation() - m178:GetTranslation()):Length()) end
	dbg("FX blade line ply=%d len=%.2f tip=%.2f b230=%s", ply:EntIndex(), L.len, Units.khcm_to_u(Params.trailOuter.value), off)
end
-- keyblades task 8: once per Keyblade and hand with the feature on
local function logSpan(ply, s, span, left)
	if not cvDebug or not cvDebug:GetBool() or not (KH2Sora.KbOn and KH2Sora.KbOn()) then return end
	local set = KH2Sora.DrawnKb(ply, left)
	if s.spanSaid == set then return end
	s.spanSaid = set
	local t = span or Keyblades.trail(nil, set)
	dbg("FX blade line ply=%d hand=%s kb=%s inner=%.2f tip=%.2f samples=%d", ply:EntIndex(), left and "l" or "r", set,
		Units.khcm_to_u(t.inner), Units.khcm_to_u(t.outer), t.samples)
end

-- The drawn Keyblade's tip, for the live check of the ribbon's place (kh2sora_debug_fx 1 only): the model vertex farthest
-- along the trail axis in the trail bone's bind frame, put in the world the way the GPU skins it (its own weight bone's
-- matrix x that bone's bind matrix), so it does not go through the trail's base / axis. Per (model, bone):
-- { pos = model-space Vector, bone = index, bind = its bind matrix }
local tips = {}
local function tipOf(kb, bone, laxis)
	local id = kb:GetModel() .. "#" .. bone
	local t = tips[id]
	if t ~= nil then return t or nil end
	tips[id] = false
	local meshes, binds = util.GetModelMeshes(kb:GetModel())
	local bp = binds and (binds[bone] or binds[bone + 1])
	if not meshes or not bp then return nil end
	local best, bd
	for _, mesh in ipairs(meshes) do
		for _, v in ipairs(mesh.verticies or mesh.triangles or {}) do
			local d = (bp.matrix * v.pos):Dot(laxis)
			if not bd or d > bd then best, bd = v, d end
		end
	end
	if not best then return nil end
	local wb = best.weights and best.weights[1] and best.weights[1].bone or 0
	local wbp = binds[wb] or binds[wb + 1]
	if not wbp then return nil end
	t = { pos = Vector(best.pos), bone = wb, bind = wbp.matrix }
	tips[id] = t
	dbg("FX trail tip vertex %s bone=%s far=%.2f", id, tostring(kb:GetBoneName(wb)), bd)
	return t
end

-- the drawn Keyblade's tip (bone word 0x4003 of the spells' elements: GUESS), its hand bone when it has none, nil = no Keyblade drawn
-- left = the left one (0x4004), in a form with two
function Pub.tip(ply, left)
	local kb = KH2Sora.PartEnt and KH2Sora.PartEnt(ply, left and "keyblade_l" or "keyblade")
	if not IsValid(kb) then return nil end
	local b = kb:LookupBone(TRAIL_BONE)
	local t = b and tipOf(kb, b, TRAIL_AXIS)
	local bm = t and kb:GetBoneMatrix(t.bone)
	if bm then return (bm * t.bind) * t.pos end
	local h = kb:LookupBone("b178")
	bm = h and kb:GetBoneMatrix(h)
	return bm and bm:GetTranslation() or nil
end

-- one line per drawn trail frame: the ribbon's newest outer point vs the drawn tip, same frame
local function logTip(ply, s, kb, bone, laxis, axis, gfr)
	if not IsValid(kb) or not bone then return end
	local t = tipOf(kb, bone, laxis)
	local head = Trail.samples(s.r)[1]
	local bm = t and kb:GetBoneMatrix(t.bone)
	if not head or not bm then return end
	local tip = (bm * t.bind) * t.pos
	local d, along, off = FxPick.tip_gap(head.outer, tip, axis)
	dbg("FX trail tip ply=%d %s gfr=%.1f d=%.2f along=%.2f off=%.2f", ply:EntIndex(), tostring(s.motion), gfr, d, along, off)
end

-- why a Sora's swing draws no trail, once per reason (kh2sora_debug_fx 1)
local function skip(ply, s, why)
	s.skips = s.skips or {}
	if s.skips[why] then return end
	s.skips[why] = true
	dbg("FX trail skip ply=%d why=%s", ply:EntIndex(), why)
end

-- drive task 9: Valor's per-hand blade data (gen/valor_blade.lua {r, l}: name -> {win, seg, trail}), read on the first
-- Valor trail only (kh2sora_feature_drive 1: FormDrawn is nil otherwise). Missing: one line, the base trail on the right.
local formBlade = {} -- form key -> table | false
local FormsFx = include("kh2sora/core/forms.lua")
local function formBladeOf(key)
	local t = formBlade[key]
	if t == nil then
		local r, pending = readGen("kh2sora/gen/" .. key .. "_blade.lua")
		if pending then return nil end
		t = r or false
		-- master1 review: a one-hand form (Forms.hands 1) needs r only
		if t and (type(t.r) ~= "table" or (FormsFx.hands(FormsFx.id_of(key)) == 2 and type(t.l) ~= "table")) then
			t = false
		end
		if not t then KH2Sora.Log("FX no gen/%s_blade.lua: base trail on the right hand only (run Setup)", key) end
		formBlade[key] = t
	end
	return t or nil
end
local TRAIL_BONE_L = "kc02" -- the left Keyblade's W_EX010 bone 2 (builder/gmod/forms.py prefix "kc"); same axis (GUESS)

-- one hand's ribbon: s = its trail state, data = name -> {trail}, kb = the Keyblade model drawn in that hand, bone = its
-- trail bone; base = true allows the base Keyblade's b178 + blade line fallback
local function handStep(ply, s, now, pick, data, kb, bone, base)
	local m = data[pick.base]
	local window = type(m) == "table" and m.trail or nil
	if not window then return trailStop(ply, s, pick.base, pick.frame) end
	-- KH2's basis: the Keyblade part's kb02 (W_EX010 bone 2), its local -y (KH -X). Without kb02: the part's b178 + the
	-- measured blade line (the body's b178 has no bone matrix here, measured s7; the body is the last fallback)
	local ent = IsValid(kb) and kb or ply
	local b, laxis = IsValid(kb) and kb:LookupBone(bone) or nil, TRAIL_AXIS
	local L
	if not b and not base then
		skip(ply, s, "no " .. bone .. " on the " .. tostring(s.hand) .. " Keyblade")
		return trailStop(ply, s, pick.base, pick.frame)
	end
	if not b then
		L = KH2Sora.KbLine and KH2Sora.KbLine(ply)
		b = ent:LookupBone("b178")
		laxis = L and Vector(L.dir[1], L.dir[2], L.dir[3]) or nil
	end
	local bm = b and ent:GetBoneMatrix(b)
	if not laxis or not bm then
		skip(ply, s, string.format("axis=%s bone=%s matrix=%s", laxis and "ok" or "none", tostring(b), bm and "ok" or "none"))
		return trailStop(ply, s, pick.base, pick.frame)
	end
	if L then logLine(ply, L) end
	local base = bm:GetTranslation()
	local axis = Vector(laxis)
	axis:Rotate(bm:GetAngles())
	axis:Normalize()
	local key = FxPick.trail_key(pick.base, ply.GetKS_mseq and ply:GetKS_mseq() or nil,
		ply.GetKS_swing and ply:GetKS_swing() or nil)
	local span = spanOf(ply, bone == TRAIL_BONE_L)
	Trail.set_span(s.r, span)
	Trail.update(s.r, key, pick.frame, base, axis, now, window)
	logSpan(ply, s, span, bone == TRAIL_BONE_L)
	local tag = s.r.active and (tostring(s.r.key) .. ":" .. tostring(s.r.widx)) or nil
	trailTag(s, tag, pick.base, pick.frame, ply)
	s.motion, s.gfr = pick.base, pick.frame
	if s.r.active and cvDebug and cvDebug:GetBool() then logTip(ply, s, kb, IsValid(kb) and b or nil, laxis, axis, pick.frame) end
end

local function trailStep(ply, s, now)
	local pick = KH2Sora.Anim(ply)
	if not pick or not bladeData or not KH2Sora.BladeDrawn or not KH2Sora.BladeDrawn(ply) then
		if pick then skip(ply, s, bladeData and "keyblade not drawn" or "no blade data") end
		if s.lh then trailStop(ply, s.lh, pick and pick.base, pick and pick.frame) end
		return trailStop(ply, s, pick and pick.base, pick and pick.frame)
	end
	-- drive task 9: a form drawn by cl_parts.lua (kh2sora_feature_drive 1 only) -> a ribbon per hand from the form's blade
	local form = KH2Sora.FormDrawn and KH2Sora.FormDrawn(ply) or nil
	local fb = form and formBladeOf(form)
	if fb then
		if not s.hand then trailStop(ply, s, pick.base, pick.frame) end -- into the form: the right ribbon starts fresh
		s.hand = form .. "_r" -- master task 1: hand keys <key>_r / <key>_l
		s.lh = s.lh or { r = Trail.new(), hand = form .. "_l" }
		s.lh.hand = form .. "_l"
		handStep(ply, s, now, pick, fb.r, KH2Sora.PartEnt(ply, "keyblade"), TRAIL_BONE, false)
		local kl = fb.l and KH2Sora.PartEnt(ply, "keyblade_l") -- a one-hand form: the right ribbon only
		if IsValid(kl) then
			handStep(ply, s.lh, now, pick, fb.l, kl, TRAIL_BONE_L, false)
		else
			trailStop(ply, s.lh, pick.base, pick.frame) -- the right blade only (no left set in this build)
		end
		return
	end
	if s.hand then
		trailStop(ply, s, pick.base, pick.frame) -- out of the form: the base ribbon starts fresh
		s.hand = nil
	end
	if s.lh then trailStop(ply, s.lh, pick.base, pick.frame) end
	handStep(ply, s, now, pick, bladeData, KH2Sora.PartEnt and KH2Sora.PartEnt(ply, "keyblade"), TRAIL_BONE, true)
end

-- a Sora drawn this frame (his parts, the Keyblade included, are drawn from PostPlayerDraw too); the trail steps in the
-- translucent pass below, after every opaque draw, so the Keyblade's bones are this frame's
hook.Add("PostPlayerDraw", "kh2sora_fx", function(ply)
	if not on() or state ~= "on" then return end
	stOf(ply).drawn = FrameNumber()
end)
-- drive task 9: cl_parts.lua's form draw stops PostPlayerDraw (its PrePlayerDraw returns true): it stamps here instead
function Pub.stamp(ply)
	if not on() or state ~= "on" then return end
	stOf(ply).drawn = FrameNumber()
end

-- Guard / deflect spark: BlockSeq / SparkSeq went up on a Sora this client sees
local function guardSpark(ply, seq, elem, dir)
	local p, yaw = FxPick.guard_spot(at(ply), dir, yawOf(ply))
	local pos = Vector(p.x, p.y, p.z)
	Pub.spawn(elem, pos, yaw)
	local key = KH2Sora.Sound and KH2Sora.Sound.play_effect and KH2Sora.Sound.play_effect(pos, elem) or nil
	dbg("FX guard ply=%d seq=%d elem=%s snd=%s", ply:EntIndex(), seq, elem, key and tostring(key) or "none")
end

-- items (cl_items.lua): where KH2 shows an item's effect (core/items.lua). sys0 = in his raised left palm, left there (no bone here: his
-- origin, as KH2 without the row); sys1..4 = over ent's origin, bound to it. The palm: the form's body / his own model, else the fingers part,
-- posed on the trigger frame (cl_itempalm.lua, log at=palm1 / palm2); only if that fails the bones as last drawn (at=hand1 / hand2).
-- -> drawn, why = "elem": this build has no such effect
local Items = need("kh2sora/core/items.lua")
local Palm = need("kh2sora/cl_itempalm.lua")
function Pub.item(ent, elem)
	if not on() or not check() then return false, "off" end
	local p, ply = at(ent), ent:IsPlayer()
	local pos, yaw, up, how, hand = p, 0, nil, "origin", nil
	if elem == "sys0" and ply then
		local form = KH2Sora.FormDrawn and KH2Sora.FormDrawn(ent) or nil
		local along = Units.khcm_to_u(Params.itemFxHand.value)
		local cyc = Items.use_frame(form) / (KH2Sora.AnimPick and KH2Sora.AnimPick.length("item", form and ent:GetKS_form() or nil) or Params.itemFrames.value)
		for i = 1, 2 do
			local e = i == 2 and KH2Sora.PartEnt and KH2Sora.PartEnt(ent, "fingers")
				or i == 1 and (form and KH2Sora.PartEnt and KH2Sora.PartEnt(ent, "body") or ent)
			local b = IsValid(e) and e:LookupBone(Items.FX_HAND)
			local m = b and e:GetBoneMatrix(b)
			-- KH2 +x = the converted bone's +y (builder/gmod/skel.py)
			hand = m and LocalToWorld(Vector(0, along, 0), Angle(0, 0, 0), m:GetTranslation(), m:GetAngles()) or nil
			local posed = b and Palm.at(e:GetModel(), "item", cyc, Items.FX_HAND, along, p, yawOf(ent)) or nil
			if posed or hand then
				pos, how = posed or hand, (posed and "palm" or "hand") .. i
				break
			end
		end
	elseif elem ~= "sys0" then
		local sora = ply and KH2Sora.IsSora(ent)
		up = sora and Units.khcm_to_u(Items.fx_up(Forms.name(ent.GetKS_form and ent:GetKS_form() or 0))) or ent:OBBMaxs().z * Params.itemFxOther.value
		yaw, how = ply and yawOf(ent) or ent:GetAngles().y, "body"
	end
	local ok = FX.spawn(fxp, elem, FX.raise({ x = pos.x, y = pos.y, z = pos.z }, up), yaw, UnPredictedCurTime(), up and ent or nil, { up = up })
	dbg("FX item ent=%d elem=%s at=%s rel=%.0f,%.0f,%.0f drawnhand=%s ft=%.0f", ent:EntIndex(), elem, how, pos.x - p.x, pos.y - p.y,
		pos.z - p.z + (up or 0), hand and string.format("%.0f", hand.z - p.z) or "-", RealFrameTime() * 1000) -- ft: ms, the last frame
	return ok, not ok and "elem" or nil
end

local WALL_ELEM = "hit_guard"
local function wallSpark(ply, mseq)
	local pos, normal, hit, how = nil, nil, false, "tip"
	local kb = KH2Sora.PartEnt and KH2Sora.PartEnt(ply, "keyblade")
	local b = IsValid(kb) and kb:LookupBone(TRAIL_BONE) or nil
	local bm = b and kb:GetBoneMatrix(b)
	-- keyblades task 8: the same length as the rebound's line (sh_move.lua wallTrace)
	local reach = Units.khcm_to_u(KH2Sora.HeldWallReach and KH2Sora.HeldWallReach(ply) or FxPick.WALL_REACH)
	local base, axis
	if bm then
		base = bm:GetTranslation()
		axis = Vector(TRAIL_AXIS)
		axis:Rotate(bm:GetAngles())
		axis:Normalize()
		local tr = util.TraceLine({ start = base, endpos = base + axis * reach, mask = MASK_SOLID_BRUSHONLY, filter = ply })
		if tr.Hit and not tr.StartSolid then
			pos, normal, hit, how = tr.HitPos, tr.HitNormal, true, "blade"
		end
	end
	if not pos then
		-- the rebound pose points the blade elsewhere by now (or into the wall): the wall he was facing, at the blade's
		-- height, from his own axis so the trace never starts inside it (GUESS)
		local o = ply:GetPos()
		local from = Vector(o.x, o.y, base and base.z or (o.z + Units.khcm_to_u(FxPick.GUARD_UP)))
		local t2 = util.TraceLine({ start = from, endpos = from + Angle(0, yawOf(ply), 0):Forward() * reach * 3,
			mask = MASK_SOLID_BRUSHONLY, filter = ply })
		dbg("FX wall facing trace ply=%d from=%.0f,%.0f,%.0f yaw=%.0f hit=%s startsolid=%s frac=%.2f", ply:EntIndex(), from.x, from.y,
			from.z, yawOf(ply), tostring(t2.Hit), tostring(t2.StartSolid), t2.Fraction)
		if t2.Hit and not t2.StartSolid then
			pos, normal, hit, how = t2.HitPos, t2.HitNormal, true, "facing"
		else
			pos = from + Angle(0, yawOf(ply), 0):Forward() * reach
		end
	end
	local yaw = normal and FxPick.wall_yaw(normal) or (yawOf(ply) + 180)
	Pub.spawn(WALL_ELEM, pos, yaw)
	local key = KH2Sora.Sound and KH2Sora.Sound.play_effect and KH2Sora.Sound.play_effect(pos, "wall", nil, ply) or nil
	dbg("FX wall ply=%d mseq=%d elem=%s trace=%s snd=%s", ply:EntIndex(), mseq, WALL_ELEM, how,
		key and tostring(key) or "none")
end

-- Aerial Recovery flip: KH2's own sora.0 at Sora's origin, following him (aerialrec task 4)
local function aerialSpark(ply, mseq)
	local ok = FX.spawn(fxp, "aerialrec", at(ply), yawOf(ply), UnPredictedCurTime(), ply)
	dbg("FX aerial ply=%d mseq=%d", ply:EntIndex(), mseq)
	return ok
end

-- Drive form effects (fxhook, header): kh2sora_feature_drive 1 (and fx 1: the Think returns before otherwise)
local cvDrive = GetConVar("kh2sora_feature_drive")
-- decode time per frame (ours, not KH2): for an effect that should play now, and ahead of time. A slice may run on past it by its own
-- length (a chunk of util.Decompress, about 1.5 ms: one call, it cannot be cut), so a frame stays under 4 ms (fxsmooth)
local DRIVE_BUDGET_MS, AHEAD_BUDGET_MS = 2.2, 1
-- one budget per frame for every decoder (the forms' pump and flows here, the spells' pump in cl_magic.lua): whoever comes
-- second gets what the first left
local spentAt, spentMs = -1, 0
function Pub.budget(ms)
	local f = FrameNumber()
	if f ~= spentAt then spentAt, spentMs = f, 0 end
	return math.max(0, math.min(ms, DRIVE_BUDGET_MS - spentMs))
end
function Pub.spent(ms) spentMs = spentMs + ms end
local DRIVE_FADE = 0.25     -- s, a loop's fade at its motion's end (GUESS: Kairi sora_form.h fm_fx_end(FXS_ENTER, 15) at 60 Hz)
local DRIVE_MAXWAIT = 2     -- s, a fired element not decoded by then is not played
local DRIVE_CAP = 48        -- live Drive effects per Sora, his own pool (ours; one Drive holds ~28: review I1)
-- Enough for Final (counted from the recordings, visible elements live at once in one motion): entry 15 (Valor 12, Master 15),
-- E303 14, E332 and E300 6, the rest at most 4; not his 61 together
-- s with no drive-in / form / Drive effect anywhere before everything decoded is dropped (ours). fxsmooth: 5 before, so that every
-- Drive decoded it all again; over DRIVE_MAXBYTES the old 5 s (all ten packs decoded with their flows hold about 65 MB)
local DRIVE_GRACE, DRIVE_GRACE_FULL, DRIVE_MAXBYTES = 180, 5, 96 * 1024 * 1024
local dBytes = 0 -- what is decoded now, about (FxDrive.bytes)
local dIdx                  -- gen/fxdrive.lua | false (none)
local dPacks, dPackIdx, dFirst = {}, {}, {} -- pack -> bytes | false; pack -> FxPack index | false; pack -> first decode logged
local dPackMissing = false
local dCache = FxDrive.cache()
local dPend = {}
local dIdle = FxDrive.idle()
local dEpoch = 1 -- bumped by every full drop (driveReset): the Sora's preload keys (FxDrive.want_key) go stale
local dWorn = {} -- FxDrive.unworn's state: form key -> last time somebody wore it
local dNeed = {} -- this Think's needs (FxDrive.need), emptied each time
local dWas = false -- kh2sora_feature_drive at the last Think
local dHeld = false -- anything decoded / queued / pending / read (FxDrive cache, pack bytes): driveReset has work

local function driveOn() return cvDrive ~= nil and cvDrive:GetBool() end

local function driveIndex()
	if dIdx == nil then
		local t, pending = readGen("kh2sora/gen/fxdrive.lua")
		if pending then return nil end -- release task 1: the server's mode not known yet, ask again
		if type(t) == "table" and type(t.packs) == "table" and type(t.pack_of) == "table" then
			dIdx = t
			local np, fs = 0, {}
			for _ in pairs(t.packs) do np = np + 1 end
			for k in pairs(t.forms or {}) do fs[#fs + 1] = k end
			table.sort(fs)
			KH2Sora.Log("FX drive index packs=%d forms=%s", np, #fs > 0 and table.concat(fs, ",") or "-")
		else
			dIdx = false
			KH2Sora.Log("FX no drive effects (no gen/fxdrive.lua: run Convert-Sora)")
		end
	end
	return dIdx or nil
end

-- a pack's file, read piece by piece (fxsmooth: before, all of its bytes at once); GAME path: data_static is not on the DATA path.
-- The handle is closed as soon as nothing waits to be decoded (driveTick) and opened again for the next one.
local function packFile(pk, path)
	local P = { path = path or dIdx.packs[pk] and dIdx.packs[pk].file }
	function P.close()
		if P.f then P.f:Close() end
		P.f = nil
	end
	function P.read(off, len)
		if P.all then return P.all:sub(off + 1, off + len) end
		P.f = P.f or file.Open(P.path, "rb", "GAME")
		if not P.f then return nil end
		P.f:Seek(off)
		return P.f:Read(len)
	end
	if not P.path then return nil end
	if file.Open then
		P.f = file.Open(P.path, "rb", "GAME")
		P.size = P.f and P.f:Size() or 0
	else
		P.all = file.Read(P.path, "GAME")
		P.size = P.all and #P.all or 0
	end
	return P.size > 0 and P or nil
end
function Pub.pack_file(path) return packFile(nil, path) end -- (cl_magic.lua)

-- FxDrive.pump's loader: the pack's index once, then one element
local function loadElem(name, pause)
	local pk = dIdx and dIdx.pack_of[name]
	if not pk then return nil, "in no pack" end
	if dPacks[pk] == nil then
		local P = packFile(pk)
		if not P then
			dPacks[pk] = false
			if not dPackMissing then
				dPackMissing = true
				local info = dIdx.packs[pk]
				KH2Sora.Log("FX no drive pack %s", info and info.file or pk)
			end
		else
			local n, idx, err = 4096, nil, nil
			repeat
				idx, err = FxPack.index(P.read(0, math.min(n, P.size)) or "", P.size)
				n = n * 4
			until err ~= "more"
			dPacks[pk], dPackIdx[pk] = P, idx or false
			KH2Sora.Log("FX drive pack %s bytes=%d elements=%d%s", pk, P.size, idx and #idx.names or 0, idx and "" or (" err=" .. tostring(err)))
		end
	end
	local P, idx = dPacks[pk], dPackIdx[pk]
	if not P or not idx then return nil, "no pack " .. pk end
	-- ms = the CPU time of all its slices; max = the longest one (a frame's share)
	local t0, ms, max = SysTime(), 0, 0
	local function lap()
		local d = (SysTime() - t0) * 1000
		ms, max = ms + d, math.max(max, d)
	end
	local E, err = FxPack.element(P.read, name, util.Decompress, idx, pause and function()
		lap()
		pause()
		t0 = SysTime()
	end)
	lap()
	if ms > 20 then dbg("FX drive decoded elem=%s ms=%.1f longest=%.1f lua=%.0f MB", name, ms, max, collectgarbage("count") / 1024) end
	if not dFirst[pk] then
		dFirst[pk] = true
		local ent = idx.entries[name]
		KH2Sora.Log("FX drive decode %s ok=%d ms=%.1f longest=%.1f method=%s err=%s", name, E and 1 or 0, ms, max,
			ent and tostring(ent.method) or "-", tostring(err or "-"))
	elseif not E then
		KH2Sora.Log("FX drive decode %s ok=0 ms=%.1f err=%s", name, ms, tostring(err))
	end
	if E then E.boneName = FxDrive.bone_name(E.bone) end
	return E, err
end

-- the drawn body: the form's while cl_parts.lua draws one, else the player
local boneIds = {}
local CENTRE = Vector(0, 0, Units.khcm_to_u(Params.soraMiddleUp.value)) -- "@centre", as cl_magic.lua's
-- KH2's axes of a bone in a converted model: +x = the matrix's y, +y = its z, +z = its x (builder/gmod/skel.py KH2_TO_SOURCE), unit vectors
local function boneBasis(m)
	local function col(c)
		local v = Vector(m:GetField(1, c), m:GetField(2, c), m:GetField(3, c))
		v:Normalize()
		return v
	end
	return { x = col(2), y = col(3), z = col(1) }
end
-- the drawn Keyblade's W_EX010 bone 2 -> its matrix | nil
local function gripAt(ply, left)
	if not (KH2Sora.BladeDrawn and KH2Sora.BladeDrawn(ply)) then return nil end
	local kb = KH2Sora.PartEnt and KH2Sora.PartEnt(ply, left and "keyblade_l" or "keyblade")
	local b = IsValid(kb) and kb:LookupBone(left and TRAIL_BONE_L or TRAIL_BONE)
	return b and kb:GetBoneMatrix(b) or nil
end
-- -> its place, its axes (finalfx; nil = only a place: turned as he is)
local function boneAt(ply, name)
	if name == "@root" then return at(ply), FxBind.root(yawOf(ply)) end
	if name == "@centre" then return at(ply) + CENTRE end
	if name == "@right" or name == "@left" then
		local m = gripAt(ply, name == "@left")
		if m then return m:GetTranslation(), boneBasis(m) end
		return nil
	end
	if name == "@tip" then
		local p = KH2Sora.BladeDrawn and KH2Sora.BladeDrawn(ply) and Pub.tip(ply) or nil
		local m = p and gripAt(ply)
		return p, m and boneBasis(m) or nil
	end
	local ent = KH2Sora.FormDrawn and KH2Sora.FormDrawn(ply) and KH2Sora.PartEnt and KH2Sora.PartEnt(ply, "body") or ply
	if not IsValid(ent) then ent = ply end
	local mdl = ent:GetModel() or ""
	local ids = boneIds[mdl]
	if not ids then
		ids = {}
		boneIds[mdl] = ids
	end
	local b = ids[name]
	if b == nil then
		b = ent:LookupBone(name) or false
		ids[name] = b
		if not b then dbg("FX drive skip elem=- why=no bone %s on %s (his origin)", name, mdl) end
	end
	local m = b and ent:GetBoneMatrix(b)
	if m then return m:GetTranslation(), boneBasis(m) end
	if b then -- a bone without vertices (the hand's b178 with no Keyblade): a parent's place, not its turn
		m = FxDrive.bone_up(b, function(i) return ent:GetBoneMatrix(i) end, function(i) return ent:GetBoneParent(i) end)
	end
	return m and m:GetTranslation() or nil
end
local function bonePos(ply, name)
	local order = FxDrive.place_order(name)
	for i, n in ipairs(order) do
		local p, basis = boneAt(ply, n)
		if p then return p, i == 1 and basis or nil end -- the hand for a Keyblade that is not drawn: its place only
	end
	return nil
end
-- finalfx: an effect on his bone stands as KH2 has it (core/fxbind.lua glue): at the bone as drawn this frame
local function stand(inst, ply, bone)
	local p, basis = bonePos(ply, bone)
	if not p then return false end
	inst.pos, inst.basis = FxBind.glue(inst.elem, inst.e.bound, p, basis)
	return true
end

-- at (fx hookup task 3) = a point, or a function giving one (task 4): the effect stays there, its bone word is not used
local function drivePlace(ply, name, e, t0, tag, at)
	if not FxDrive.visible(e) then -- review Minor 6: recorded-invisible (valor.100-102 ..): no slot, no build
		dbg("FX drive skip elem=%s why=invisible", name)
		return
	end
	local bone = e.boneName or FxBind.offset(name) and "@root" or nil
	local pos = at or bonePos(ply, bone) or Pub.place(ply)
	if type(at) == "function" then
		pos = at()
		if not pos then return end -- gone before it was decoded
	end
	local follows, turns = FxBind.follows(name, e.bound) -- s9: KH2's flags: a burst stays where it started
	follows = follows and not at
	-- finalfx: KH2 turns a tied one by its bone, or (bit 2) not at all: drawPass stands it, one tied at its start only the first time it is drawn
	local tied = not at and (follows or FxBind.mode(name) ~= nil)
	FX.spawn(fxp, name, pos, not at and FxBind.world(name, e.bound) and FxBind.WORLD_YAW or type(at) == "table" and at.yaw or yawOf(ply), t0, follows and ply or nil,
		{ e = e, owner = ply, tag = tag, bone = tied and bone or nil, noturn = not turns,
			-- review minor: his hit sparks have slots of their own (as many as the shared ones), so they never recycle his aura
			cap = tag == "hit" and Params.fxSlots.value or DRIVE_CAP, pool = tag == "hit" and "hit" or nil })
	if type(at) == "function" then fxp.live[#fxp.live].at = at end -- drawPass asks it every drawn frame
	dbg("FX drive spawn ply=%d elem=%s bone=%s bound=%d loop=%d tag=%s", ply:EntIndex(), name, at and "point" or e.boneName or "origin",
		follows and 1 or 0, e.loop and 1 or 0, tostring(tag))
end

local function packDrop(pk)
	if dPacks[pk] then dPacks[pk].close() end
	dPacks[pk], dPackIdx[pk] = nil, nil
end

-- review I2 / I3: forget every decoded element, the queue, the waiting triggers and the pack bytes (dIdx stays: small)
-- keep (fx hookup task 2) = the packs that stay, pack -> true (the ability packs while kh2sora_feature_drive goes 0)
local function driveReset(why, keep)
	if not dHeld then return end
	local function goes(name) return not (keep and keep[dIdx and dIdx.pack_of[name] or ""]) end
	local n = FxDrive.drop(dCache, goes)
	for i = #dPend, 1, -1 do
		if goes(dPend[i].name) then table.remove(dPend, i) end
	end
	local held = #dPend > 0 or FxDrive.busy(dCache) or next(dCache.elems) ~= nil
	for pk in pairs(dPacks) do
		if keep and keep[pk] then
			held = true
		else
			packDrop(pk)
			dWorn[pk] = nil
		end
	end
	if held then
		KH2Sora.Log("FX drive drop n=%d why=%s", n, why)
		return
	end
	dPacks, dPackIdx, dWorn = {}, {}, {}
	dHeld = false
	dEpoch = dEpoch + 1
	dIdle = FxDrive.idle()
	KH2Sora.Log("FX drive drop n=%d why=%s", n, why)
end

local function driveSpawn(ply, name, t0, tag, at)
	local e = FxDrive.get(dCache, name)
	if e == false then
		dbg("FX drive skip elem=%s why=%s", name, tostring(FxDrive.err(dCache, name)))
		return
	end
	if e == nil then -- not decoded yet: it plays from t0 once it is
		FxDrive.want(dCache, { name }, true)
		dHeld = true
		FxDrive.defer(dPend, { name = name, ply = ply, t0 = t0, tag = tag, at = at })
		return
	end
	drivePlace(ply, name, e, t0, tag, at)
end

-- limit task 10: the spark of a Limit projectile's hit (atkp 1862 / 1866 / 1867), missed = on a wall. Whose spark (the Keyblade's or the
-- form's own pack element) is the fx hookup's rule (FxPick.hit_owner / hit_spark, driveSpawn's place); without it only the
-- Keyblade's own is known
function Pub.shot_spark(ply, atkp, pos, missed)
	if not on() or not check() then return end
	local g = KH2Sora.FormGen and KH2Sora.FormGen[3]
	local row = g and g.atkp and g.atkp[atkp]
	if not row then return end
	local owner = FxPick.hit_owner and (missed and "body" or FxPick.hit_owner(row.flags)) or "key"
	local elem
	if FxPick.hit_spark then
		elem = FxPick.hit_spark(owner == "body" and driveOn() and driveIndex() or nil, "limit", owner, row.effect, missed)
	elseif not missed then
		elem = FxPick.effect_element(row.effect)
	end
	dbg("FX hit atk=%d motion=limit atkp=%d missed=%d elem=%s owner=%s", ply:EntIndex(), atkp, missed and 1 or 0, elem or "none", owner)
	if not elem then return end
	if owner == "body" then
		driveSpawn(ply, elem, UnPredictedCurTime(), "hit", { x = pos.x, y = pos.y, z = pos.z })
	else
		Pub.spawn(elem, pos, yawOf(ply))
	end
end

local function driveCut(ply, s, now)
	if s.dtag then
		local n = FX.cut(fxp, ply, s.dtag, now, DRIVE_FADE, nil, FxBind.ends)
		if n > 0 then dbg("FX drive cut ply=%d tag=%s n=%d", ply:EntIndex(), s.dtag, n) end
		s.dtag = nil
	end
end

-- the form a Sora's Aerial Recovery plays in, when the index has its own element (base gen/fx.lua aerialrec stays out);
-- review Minor 4: that element failed or its pack is missing -> base aerialrec plays after all
local function formAerial(ply)
	local idx = driveOn() and driveIndex()
	local f = idx and ply.GetKS_form and ply:GetKS_form() or 0
	local name = idx and f ~= 0 and FxDrive.aerialrec(idx, Forms.name(f)) or nil
	if not name then return false end
	local pk = idx.pack_of[name]
	return FxDrive.get(dCache, name) ~= false and pk ~= nil and dPacks[pk] ~= false
end

-- fx hookup task 2: is this Sora in an ability move with effects of its own (by the networked swing, or still by the drawn one)?
-- The only test made for a Sora while kh2sora_feature_drive is 0: no pick, no index and no pack for anybody else
local function abilityNow(ply, s, mname)
	local m = FxPick.hit_motion(mname, ply.GetKS_atk and ply:GetKS_atk() or nil, Attack.motion_name)
	return FxDrive.ABILITY[m or ""] or s.dtrig ~= nil and FxDrive.ABILITY[s.dtb or ""] or false
end

local bodyVol = {} -- file -> its motion table | false: gen/bodyvol.lua = base Sora's abilities, DEFS bodyHits = a form's (anti task 6)
local function bodyVolOf(motion, rel)
	rel = rel or "kh2sora/gen/bodyvol.lua"
	if bodyVol[rel] == nil then
		local t, pending = readGen(rel)
		if pending then return nil end
		bodyVol[rel] = type(t) == "table" and type(t.motion) == "table" and t.motion or false
	end
	return bodyVol[rel] and bodyVol[rel][motion] or nil
end

local dNoAbil = false
-- base Sora's ability move: its elements are queued when it begins (its pack is read then)
local function abilityWant(s, idx, motion)
	if not FxDrive.ABILITY[motion] then
		s.awant = nil
		return
	end
	if s.awant == motion then return end
	s.awant = motion
	if not FxDrive.ability_of(idx, motion) then
		if not dNoAbil then
			dNoAbil = true
			KH2Sora.Log("FX no ability effects for %s in gen/fxdrive.lua (run Convert-Sora)", motion)
		end
		return
	end
	local gen = KH2Sora.CombatGen
	FxDrive.want(dCache, FxDrive.move_elems(idx, motion, bodyVolOf(motion), gen and gen.atkp))
	dHeld = true
end

local dNoForm = {} -- form key -> logged
-- drive = kh2sora_feature_drive; without it only an ability move is watched (abilityNow)
local function driveWatch(ply, s, dorm, now, drive)
	local idx = driveIndex()
	if not idx then return end
	if not s.dtrig then
		s.dtrig = SndTrig.new()
		-- first sight mid-motion: a resume, no burst (as cl_sound.lua). Without Drive the watch begins with the move, so a Sora
		-- seen before it gets its frame-0 triggers
		if drive or not s.seen then SndTrig.pause(s.dtrig) end
	end
	local form = drive and ply.GetKS_form and ply:GetKS_form() or 0
	local rfire, rkeep = FxPick.revert_step(s.fseq, form, dorm)
	s.fseq = drive and rkeep or nil
	if rfire then
		local set = FxDrive.revert(idx)
		for _, n in ipairs(set) do driveSpawn(ply, n, now, "revert") end
		dbg("FX drive revert ply=%d n=%d", ply:EntIndex(), #set)
	end
	local pick = not dorm and KH2Sora.Anim and KH2Sora.Anim(ply) or nil
	if not pick or not pick.base then
		SndTrig.pause(s.dtrig)
		driveCut(ply, s, now)
		s.dtb = nil
		return
	end
	local fkey = drive and pick.form and pick.form ~= 0 and Forms.name(pick.form) or nil
	-- master task 7: a form this build's recording lacks: one line, no effect
	if fkey and not (idx.forms and idx.forms[fkey]) and not dNoForm[fkey] then
		dNoForm[fkey] = true
		KH2Sora.Log("FX form %s: no form effects", fkey)
	end
	-- review I2: decode lazily: base Sora's drive-in + revert sets and the chosen form's elements from the first drive-in seen
	-- (or a Sora seen already in a form, for his revert); queued once per drive-in / form spell (review Minor 1)
	-- the key carries the cache epoch: an idle drop / feature off during a drive-in or form queues it again (re-review)
	local to = drive and pick.base == "drivein" and ply.GetKS_drive_to and Forms.name(math.floor(ply:GetKS_drive_to() + 0.5)) or nil
	if to == "base" then to = nil end
	local want = drive and FxDrive.want_key(pick.base, fkey, dEpoch, to) or nil
	if want and s.dwant ~= want then
		s.dwant = want
		local sets = FxDrive.want_sets(idx, pick.base, fkey, to)
		for i = #sets, 1, -1 do FxDrive.want(dCache, sets[i], true) end -- before what is only decoded ahead; the first set first
		dbg("FX drive want ply=%d key=%s", ply:EntIndex(), want)
		dHeld = true
	elseif not want then
		s.dwant = nil
	end
	if not fkey then abilityWant(s, idx, pick.base) end
	local seq = pick.mseq
	if seq == nil then seq = ply.GetKS_mseq and ply:GetKS_mseq() or 0 end
	-- the tag string only when the motion instance changes (review Minor 1)
	if s.dtb ~= pick.base or s.dts ~= seq or s.dtf ~= fkey or not s.dtag then
		local tag = pick.base .. "#" .. tostring(seq) .. "#" .. tostring(fkey or "base")
		if s.dtag ~= tag then driveCut(ply, s, now) end
		s.dtag, s.dtb, s.dts, s.dtf = tag, pick.base, seq, fkey
	end
	local tag = s.dtag
	local fired = SndTrig.advance(s.dtrig, pick.base, seq, pick.frame or 0, FxDrive.motion_tables(idx, fkey)[pick.base], now)
	for _, t in ipairs(fired) do
		dbg("FX drive fire ply=%d motion=%s f=%.1f elem=%s", ply:EntIndex(), pick.base, pick.frame or 0, t.elem)
		driveSpawn(ply, t.elem, now, tag)
	end
end

local function driveForget(s)
	s.fseq, s.dtrig, s.dtag, s.dwant, s.dtb, s.awant, s.dnear = nil, nil, nil, nil, nil, nil, nil
end

-- fx hookup task 3: the windows a hit of this Sora can come from: the hands of the form he wears (its own rows), else base Sora's
-- Keyblade and the body volumes of his ability -> keys, body, atkp rows, form key
local function hitTables(atk, base)
	local gen = KH2Sora.CombatGen
	local id = driveOn() and atk.GetKS_form and atk:GetKS_form() or 0
	local fkey = id ~= 0 and Forms.name(id) or nil
	local onBody = fkey and Forms.DEFS[id].bodyHits
	if onBody then -- anti task 6: every hit is his body's, with his own rows; never a Keyblade's spark
		local v, fg = bodyVolOf(base, onBody), KH2Sora.FormGen and KH2Sora.FormGen[id]
		return {}, v and v.win, fg and fg.atkp, fkey
	end
	local fb = fkey and formBladeOf(fkey)
	if fb then
		local keys, r, l = {}, fb.r[base], fb.l and fb.l[base]
		if type(r) == "table" and r.win then keys[1] = r.win end
		if type(l) == "table" and l.win then keys[#keys + 1] = l.win end
		local fg = KH2Sora.FormGen and KH2Sora.FormGen[id] or gen
		if #keys > 0 then return keys, nil, fg and fg.atkp, fkey end
	end
	local m, v = bladeData and bladeData[base], not fkey and FxDrive.ABILITY[base] and bodyVolOf(base) or nil
	return { FxPick.key_windows(type(m) == "table" and m.win or nil, v and v.win) }, v and v.win, gen and gen.atkp, fkey
end

local cvAbilA
-- n (review I1) = the sound number of the hit message: whose window it was when both hands are live; nil = not known
-- yaw (finalfx) = KH2's turn of the spark, from him to what he hit (GMod degrees; core/blade.lua contact); nil = his own facing
function Pub.on_hit(atk, pos, n, yaw)
	if not on() or not check() then return end
	if not IsValid(atk) or not atk:IsPlayer() then
		dbg("FX hit atk=0 motion=- f=-1 atkp=- elem=none")
		return
	end
	-- RULE (p1 hit-frame hitch): no KH2Sora.Anim call in a net message. This runs inside the hit message, at the packet's
	-- tick time, and KH2Sora.Anim caches its pick for the whole frame, so one call here draws that frame at the packet time.
	-- The swing comes from the netvars (mode + KS_atk, as sh_anim.lua derives it) and its time from ModeGFR + ClockFrac.
	-- tests/test_no_net_anim.lua scans this function and the kh2sora_snd receiver for a KH2Sora.Anim call.
	local mode = atk.GetMode and KH2Sora.AnimPick and KH2Sora.AnimPick.mode_name(atk:GetMode()) or nil
	local base = FxPick.hit_motion(mode, atk.GetKS_atk and atk:GetKS_atk() or nil, Attack.motion_name)
	local shot = KH2Sora.LimitHitAtkp and KH2Sora.LimitHitAtkp(atk, base) -- limit task 10: a thrown Keyblade / shot has no window
	if shot then return Pub.shot_spark(atk, shot, pos, false) end
	local f = base and atk.GetModeGFR and atk.GetClockFrac and (atk:GetModeGFR() + atk:GetClockFrac()) or nil
	cvAbilA = cvAbilA or GetConVar("kh2sora_feature_abilities_a")
	local elem, atkp, row, isBody, owner, fkey
	-- abilities_b: a swing with body windows gets no hit from a Power 0 window (its deflect 162), whatever abilities_a is
	if base then
		local keys, body, rows
		keys, body, rows, fkey = hitTables(atk, base)
		atkp, isBody, row = FxPick.hit_window(keys, body, f, rows, body ~= nil or cvAbilA ~= nil and cvAbilA:GetBool(), n and function(r)
			return r ~= nil and SndEvent.hit_send(r, true, true, true) == n
		end)
		owner = FxPick.hit_owner(row and row.flags, isBody)
		elem = row and FxPick.hit_spark(owner == "body" and driveIndex() or nil, fkey, owner, row.effect)
	end
	dbg("FX hit atk=%d motion=%s f=%.1f atkp=%s elem=%s owner=%s form=%s", atk:EntIndex(), base or mode or "-", f or -1, tostring(atkp),
		elem or "none", owner or "-", fkey or "-")
	if not elem then return end
	if owner == "body" then -- Sora's or his form's own spark (a pack element): at the hit point, no bone
		driveSpawn(atk, elem, UnPredictedCurTime(), "hit", { x = pos.x, y = pos.y, z = pos.z, yaw = yaw })
		return
	end
	Pub.spawn(elem, pos, yaw or yawOf(atk))
end

-- fx hookup task 4: the effects KH2's code starts, for the form he wears (Limit's charge, shot, trail, catch, arcanum; the Limit plan
-- calls it, on every client, from what is networked). at = nil (on him, at the element's own bone), a point, or a function giving a
-- point per drawn frame. -> how many elements were started.
function Pub.code(ply, what, at, tag)
	if not on() or not driveOn() or not check() or not IsValid(ply) then return 0 end
	local id, idx = ply.GetKS_form and ply:GetKS_form() or 0, driveIndex()
	local names = idx and id ~= 0 and FxDrive.code(idx, Forms.name(id), what) or {}
	for _, n in ipairs(names) do driveSpawn(ply, n, UnPredictedCurTime(), "code#" .. tostring(tag), at or false) end
	return #names
end

-- the end of everything started with that tag (loops or not, also the ones still waiting to be decoded) -> how many
function Pub.code_end(ply, tag)
	local n, t = 0, "code#" .. tostring(tag)
	for i = #dPend, 1, -1 do
		if dPend[i].ply == ply and dPend[i].tag == t then
			table.remove(dPend, i)
			n = n + 1
		end
	end
	return n + (fxp and FX.cut(fxp, ply, t, UnPredictedCurTime(), DRIVE_FADE, true) or 0)
end

-- fxsmooth: a Sora in view whose gauge pays a form (or half a bar before): its effects and the drive-in's are decoded ahead, so that nothing is
-- left to do at the transformation; asked once a second, and they count as needed (packs out[key] = true)
local function driveAhead(ply, s, now, out)
	if not s.dnear or now >= (s.dnearT or 0) or now < s.dnearT - 2 then
		s.dnearT = now + 1
		local idx = driveIndex()
		s.dnear = idx and ply.GetDrivePts and FxDrive.near(idx, Forms.DEFS, ply:GetDrivePts(), function(id)
			return Forms.enabled(id, function(n)
				local cv = GetConVar(n)
				return cv ~= nil and cv:GetBool()
			end)
		end) or {}
		if #s.dnear > 0 then
			FxDrive.want(dCache, FxDrive.preload(idx, nil))
			for _, k in ipairs(s.dnear) do FxDrive.want(dCache, FxDrive.preload(idx, k)) end
			dHeld = true
		end
	end
	for _, k in ipairs(s.dnear) do out[k] = true end
end

-- once per Think: decode a little, start the waiting triggers, drop everything once nobody needed it for
-- DRIVE_GRACE s (review I2: base Sora's sets too, the pack bytes as well: Minor 3)
-- soon = somebody is in a drive-in or a form (else it is all ahead of time); -> the ms used
local function driveTick(now, anyForm, worn, soon)
	if not dIdx or not dHeld then return 0 end
	local t0, used = SysTime(), 0
	local left = Pub.budget((soon or #dPend > 0) and DRIVE_BUDGET_MS or AHEAD_BUDGET_MS)
	if left > 0 and FxDrive.busy(dCache) then
		local n = FxDrive.pump(dCache, loadElem, function() return SysTime() * 1000 end, left)
		used = (SysTime() - t0) * 1000
		Pub.spent(used) -- the spells' pump and the flows get what is left of the frame
		if n > 0 then dBytes = FxDrive.bytes(dCache) end
		if not FxDrive.busy(dCache) then
			for _, P in pairs(dPacks) do if P then P.close() end end
			dbg("FX drive ready n=%d MB=%.1f", FxDrive.count(dCache), dBytes / 1048576)
		end
	end
	if #dPend > 0 then
		local ready = FxDrive.flush(dPend, dCache, now, DRIVE_MAXWAIT)
		for _, p in ipairs(ready) do
			local st = per[p.ply]
			-- review Minor 5: a late LOOP element whose motion already ended (its tag was cut) is not started
			if IsValid(p.ply) and not (p.e.loop and p.tag ~= "revert" and p.at == nil and not (st and st.dtag == p.tag)) then
				drivePlace(p.ply, p.name, p.e, p.t0, p.tag, p.at)
				dbg("FX drive late elem=%s wait=%.2f", p.name, now - p.t0)
			end
		end
	end
	local busy = anyForm or #dPend > 0 or FxDrive.busy(dCache)
	if not busy then
		for _, inst in ipairs(fxp.live) do
			if inst.cap ~= nil then busy = true break end -- a Drive effect still playing
		end
	end
	local grace = dBytes > DRIVE_MAXBYTES and DRIVE_GRACE_FULL or DRIVE_GRACE
	for _, k in ipairs(FxDrive.unworn(dWorn, worn, now, grace)) do -- master review I5: a form nobody wears any more
		local n = FxDrive.drop(dCache, function(name) return (dIdx.pack_of[name] or FxDrive.form_of(name)) == k end)
		packDrop(k)
		dBytes = FxDrive.bytes(dCache)
		for _, p in pairs(per) do p.dwant, p.awant, p.dnear = nil, nil, nil end -- everyone asks again for what he still needs
		KH2Sora.Log("FX drive drop n=%d why=unworn form=%s", n, k)
	end
	if FxDrive.idle_step(dIdle, busy, now, grace) then driveReset("idle") end
	return used
end

hook.Add("Think", "kh2sora_fx", function()
	if not on() then
		if fxp and #fxp.live > 0 then fxp.live = {} end -- off: no spark left to finish later
		driveReset("off") -- review I3: fx 0 keeps no Drive effect data
		return
	end
	if not check() then return end -- no data (missing or stale gen/fx.lua): fxp is nil, nothing to do (one log line from check)
	local drive, anyForm, now = driveOn(), false, UnPredictedCurTime()
	local worn = dNeed -- the packs in use (FxDrive.need): forms worn or driven into, ability moves
	for k in pairs(worn) do worn[k] = nil end
	for _, ply in ipairs(player.GetAll()) do
		-- release task 2: no sparks for a Sora drawn as the stand-in model (no build here)
		if IsValid(ply) and ply.GetBlockSeq and KH2Sora.IsSora(ply) and not (KH2Sora.StandIn and KH2Sora.StandIn(ply)) then
			local s = stOf(ply)
			local seq = ply:GetBlockSeq()
			-- first sight (joined, feature just on) and every return from dormancy (came back into view): remember the
			-- value, no spark, so a block made out of view never plays late (FxPick.guard_step)
			local dorm = ply:IsDormant()
			if dorm ~= (s.dorm or false) then
				s.dorm = dorm
				dbg("FX dormant ply=%d %s seq=%d", ply:EntIndex(), dorm and "out of view" or "back in view", seq)
			end
			local fire, keep = FxPick.guard_step(s.bseq, seq, dorm)
			s.bseq = keep
			if fire then guardSpark(ply, seq, GUARD_ELEM, ply:GetBlockDir()) end
			if ply.GetSparkSeq then
				local sseq = ply:GetSparkSeq()
				local sfire, skeep = FxPick.guard_step(s.sseq, sseq, dorm)
				s.sseq = skeep
				if sfire then guardSpark(ply, sseq, SPARK_ELEM, ply:GetSparkDir()) end
			end
			-- the wall rebound (same dormancy rule)
			local mid = ply.GetMode and ply:GetMode() or 0
			local mname = KH2Sora.AnimPick and KH2Sora.AnimPick.mode_name(mid)
			local wfire, wkeep = FxPick.wall_step(s.wseq, ply.GetKS_mseq and ply:GetKS_mseq() or 0,
				mname == "wall" or mname == "airwall", dorm)
			s.wseq = wkeep
			if wfire then wallSpark(ply, wkeep) end
			-- the Aerial Recovery flip (same dormancy rule); live sparks follow him
			local afire, akeep = FxPick.wall_step(s.aseq, ply.GetKS_mseq and ply:GetKS_mseq() or 0, mname == "airrecover", dorm)
			s.aseq = akeep
			-- fxhook: in a form with its own Aerial Recovery element the form's trigger table plays it (driveWatch)
			if afire and not formAerial(ply) then aerialSpark(ply, akeep) end
			local abil = not drive and not dorm and abilityNow(ply, s, mname)
			if drive or abil then -- drive task 9 / fxhook (same dormancy rule); fx hookup task 2: an ability move without Drive
				driveWatch(ply, s, dorm, now, drive)
			end
			if drive then
				-- review round 3 F6: a dormant Sora's NetworkVars are old: he wears nothing here (dropped after DRIVE_GRACE,
				-- decoded again when he is back in view)
				local f = not dorm and ply.GetKS_form and ply:GetKS_form() or 0
				if dorm then mname = nil end
				if f ~= 0 or mname == "drive" or mname == "entry" then anyForm = true end
				local to = mname == "drive" and ply.GetKS_drive_to and math.floor(ply:GetKS_drive_to() + 0.5) or 0
				FxDrive.need(worn, dIdx, not dorm and s.dtb or nil, true, f ~= 0 and (Forms.name(f) or "") or nil,
					to ~= 0 and (Forms.name(to) or "") or nil)
				if f == 0 and to == 0 and not dorm then driveAhead(ply, s, now, worn) end
			elseif abil then
				FxDrive.need(worn, dIdx, s.dtb, false)
			else
				if s.dtag then driveCut(ply, s, now) end
				driveForget(s) -- drive final fix (T9-M2): feature 0 = a first sight on re-enable, no stale revert
			end
			s.seen = not dorm
			if not dorm then FX.move(fxp, ply, at(ply), yawOf(ply)) end
		elseif IsValid(ply) and per[ply] then
			per[ply].bseq, per[ply].sseq, per[ply].wseq, per[ply].aseq = nil, nil, nil, nil -- not Sora now: a later Sora is a first sight
			driveForget(per[ply])
			per[ply].seen = nil
		end
	end
	if not drive and dWas and dHeld then -- review I3: drive 0 keeps no Drive effect data, none of its effects play on
		FX.clear(fxp, function(inst) return not FxDrive.ABILITY_PACK[dIdx and dIdx.pack_of[inst.elem] or ""] end)
		driveReset("off", FxDrive.ABILITY_PACK)
	end
	dWas = drive
	local used = driveTick(now, anyForm or next(worn) ~= nil, worn, anyForm)
	if cvSmooth:GetBool() then
		if flowAll ~= dCache.elems or flowSeen ~= dBytes then -- what is decoded, once it changed (a flow changes the size too)
			flowAll, flowSeen = dCache.elems, dBytes
			for _, e in pairs(dCache.elems) do if e then wantFlow(e) end end
		end
		local left = used < 1 and (flowJob or #flowQ > 0) and Pub.budget(#fxp.live > 0 and DRIVE_BUDGET_MS or AHEAD_BUDGET_MS) or 0
		if left > 0 then
			Pub.spent(flowTick(left))
			if not flowJob and #flowQ == 0 then
				dBytes = FxDrive.bytes(dCache)
				flowSeen = dBytes
				dbg("FX smooth ready n=%d MB=%.1f", FxDrive.count(dCache), dBytes / 1048576)
			end
		end
	elseif flowAll then
		flowAll, flowQ, flowOf, flowJob = nil, {}, setmetatable({}, { __mode = "k" }), nil
	end
end)

-- The Keyblade appears / disappears (user 2026-12-16): W_EX010 element 0 (EXE) on the weapon's own bone 2, kept on it
-- while it plays; gone already = where it was in his palm. Normal Sora only (a Drive has its own effects).
-- Log (kh2sora_debug_fx 1): "FX keyblade ply=%d appear=0|1"
local KB_PALM = "b177"
local function bladeStep(ply, s, now)
	local drawn = KH2Sora.BladeDrawn ~= nil and KH2Sora.BladeDrawn(ply)
	if not ply:Alive() or KH2Sora.FormDrawn and KH2Sora.FormDrawn(ply) then
		s.kbWas, s.kbM = nil, nil
		return
	end
	local pb = ply:LookupBone(KB_PALM)
	local palm = pb and ply:GetBoneMatrix(pb)
	if drawn then
		local kb = KH2Sora.PartEnt and KH2Sora.PartEnt(ply, "keyblade")
		local b = IsValid(kb) and kb:LookupBone(TRAIL_BONE)
		s.kbM = b and kb:GetBoneMatrix(b) or nil
		if s.kbM and palm then s.kbRel = palm:GetInverse() * s.kbM end
	else
		s.kbM = s.kbRel and palm and palm * s.kbRel or nil
	end
	-- seen the frame before, too: not at his spawn, nor when he comes into view
	if s.kbWas ~= nil and s.kbWas ~= drawn and now - (s.kbAt or 0) < 0.25 and s.kbM then
		local ok = FX.spawn(fxp, "kbappear", s.kbM:GetTranslation(), 0, now, nil, nil)
		if ok then fxp.live[#fxp.live].kb = ply end
		dbg("FX keyblade ply=%d appear=%d ok=%s", ply:EntIndex(), drawn and 1 or 0, tostring(ok))
	end
	s.kbWas, s.kbAt = drawn, now
end

local function drawPass()
	local fn = FrameNumber()
	-- the trail follows the blade as drawn: once per frame per Sora drawn this frame
	local now = UnPredictedCurTime()
	for ply, s in pairs(per) do
		if IsValid(ply) and s.drawn == fn and s.frame ~= fn then
			s.frame = fn
			trailStep(ply, s, now)
			bladeStep(ply, s, now)
		end
	end
	local K = fxData.elements.kiseki
	if K then
		local mat, col, segs = matFor(K.tex, K.blend or 0), K.color or { 255, 255, 255 }, K.segs or 64
		for ply, s in pairs(per) do
			if IsValid(ply) and s.frame == fn then
				for _, h in ipairs({ s, s.lh }) do -- drive task 9: s.lh = Valor's left hand
					if h.r.active then
						local v = FxPick.trail_quads(Trail.strip(h.r, segs), col)
						h.maxq = math.max(h.maxq or 0, #v / (4 * STRIDE))
						drawVerts(mat, v, MATERIAL_QUADS, 4)
					end
				end
			end
		end
	end
	local live = FX.frames(fxp, now)
	local smooth = cvSmooth:GetBool()
	for _, f in ipairs(live) do
		-- fxhook: a bound Drive element follows its bone as drawn this frame
		local inst = f.inst
		if inst and inst.kb then
			local m = IsValid(inst.kb) and per[inst.kb] and per[inst.kb].kbM
			if m then
				inst.pos, inst.basis = m:GetTranslation(), boneBasis(m)
				f.pos = inst.pos
			end
		elseif inst and inst.bone and IsValid(inst.owner) then
			if stand(inst, inst.owner, inst.bone) then f.pos = inst.pos end
			if not inst.follow then inst.bone = nil end -- tied at its start only: it stays there
		elseif inst and inst.at then -- fx hookup task 4: a flying Keyblade or shot; nil = stay
			local p = inst.at()
			if p then inst.pos, f.pos = p, p end
		elseif inst and inst.up and IsValid(inst.follow) then -- an item's effect on anyone, as drawn this frame
			inst.pos = FX.raise(at(inst.follow), inst.up)
			f.pos = inst.pos
		elseif smooth and inst and (f.bound or inst.noturn) and IsValid(inst.follow) and KH2Sora.DrawOrigin then
			-- on him without a bone: where he is drawn this frame (Think put it on his engine origin, up to a tick ahead of the body)
			f.pos = KH2Sora.DrawOrigin(inst.follow)
		end
	end
	Pub.draw(live)
end

-- cost log (kh2sora_debug_fx_cost 1, this client only): the CPU time of the trail step + draw submission per frame that
-- drew the pass. Frames are split in two buckets: "swing" (a ribbon or a spark drawn this frame) and "idle"; one line per
-- ~300 frames (also written when the swing bucket reaches 100 frames). Lua side only (GPU time is not measured). Task 7.
local cvCost = CreateClientConVar("kh2sora_debug_fx_cost", "0", false, false, "1 = log the fx draw time per frame", 0, 1)
local function bucket() return { n = 0, sum = 0, max = 0 } end
local cost = { swing = bucket(), idle = bucket(), n = 0 }
-- with it one "FX mem" line: this client's whole Lua heap now / its peak, the KB it grows per frame (garbage of every addon,
-- mean and the largest frame; a frame with a collection counts as 0), and the real frame time (mean, max, frames over 20 ms)
local mem = { n = 0, kb = 0, kbmax = 0, peak = 0, dt = 0, dtmax = 0, slow = 0 }
local memKB, memT
local function memStep()
	local kb, t = collectgarbage("count"), SysTime()
	if memKB then
		local d, dt = math.max(0, kb - memKB), (t - memT) * 1000
		mem.n, mem.kb, mem.kbmax = mem.n + 1, mem.kb + d, math.max(mem.kbmax, d)
		mem.peak, mem.dt, mem.dtmax = math.max(mem.peak, kb), mem.dt + dt, math.max(mem.dtmax, dt)
		if dt > 20 then mem.slow = mem.slow + 1 end
	end
	memKB, memT = kb, t
end

local function costLine()
	local sw, id = cost.swing, cost.idle
	KH2Sora.Log("FX cost swing n=%d mean=%.3f ms max=%.3f ms | idle n=%d mean=%.3f ms max=%.3f ms | players=%d fps=%.0f",
		sw.n, sw.n > 0 and sw.sum / sw.n or 0, sw.max, id.n, id.n > 0 and id.sum / id.n or 0, id.max, #player.GetAll(),
		1 / math.max(FrameTime(), 1e-4))
	cost.swing, cost.idle, cost.n = bucket(), bucket(), 0
	local n = math.max(mem.n, 1)
	KH2Sora.Log("FX mem lua=%.1f MB peak=%.1f MB | grows mean=%.1f KB max=%.0f KB a frame | frame mean=%.2f ms max=%.1f ms over20=%d n=%d",
		(memKB or 0) / 1024, mem.peak / 1024, mem.kb / n, mem.kbmax, mem.dt / n, mem.dtmax, mem.slow, mem.n)
	mem = { n = 0, kb = 0, kbmax = 0, peak = 0, dt = 0, dtmax = 0, slow = 0 }
end

hook.Add("PostDrawTranslucentRenderables", "kh2sora_fx", function(depth, sky, sky3d)
	if depth or sky or sky3d or not on() or state ~= "on" then return end
	if not cvCost:GetBool() then
		memKB = nil
		return drawPass()
	end
	memStep()
	local t0 = SysTime()
	drawPass()
	local ms = (SysTime() - t0) * 1000
	local fn, busy = FrameNumber(), fxp ~= nil and #fxp.live > 0
	if not busy then
		for _, s in pairs(per) do
			if s.frame == fn and s.r and s.r.active then busy = true break end
		end
	end
	local b = busy and cost.swing or cost.idle
	b.n, b.sum, b.max = b.n + 1, b.sum + ms, math.max(b.max, ms)
	cost.n = cost.n + 1
	if cost.n >= 300 or cost.swing.n >= 100 then costLine() end
end)
