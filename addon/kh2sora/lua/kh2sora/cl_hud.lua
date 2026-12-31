-- KH2 field HUD, client (HUD plan H1: our notes; spec
-- our notes decisions 1, 3, 5, 8, 9; goals G2, G3, G10).
-- Nothing here runs unless kh2sora_feature_hud 1: feature 0 = exactly main (no load, no log, GMod's HUD, stage 1's
-- Drive gauge piece).
--
-- Bake (task 1): this client's own build's lua/kh2sora/gen/hud.lua (GAME path, a table literal compiled with an empty
-- environment, as cl_fx.lua / cl_sound.lua read theirs; the server never sends it: each client draws from its own
-- build and its own materials/kh2sora/hud/*.vmt), checked by core/huddata.lua, loaded the first time the feature is 1.
--   ok:     "kh2sora: HUD bake loaded sprites=%d groups=%d labels=%d" (the bake's counts)
--   not ok: "kh2sora: HUD fallback: no hud bake (<why>)" once per client session, only while the feature is 1 (a later
--           flip to 1 logs it then); why = missing (also: does not compile) | <HudData.check why> | material <sheet>. GMod's HUD stays.
-- API for the HUD stages: KH2Sora.Hud = { data, mats = { [sheet] = IMaterial }, ok, why, ok2, why2 } (ok2 / why2 = the
-- command menu's parts of the bake, HUD H2: cl_cmenu.lua; without them H1's gauges still draw); KH2Sora.HudOn() = feature 1
-- AND the bake loaded AND the local player is Sora AND alive.
--
-- The command menu's other looks (menu looks plan task 5; core/menustyle.lua): KH2Sora.HudLook(key) -> ok, why reads this
--   PC's gen/looks/<key>.lua (GenLoad opts.mine: never the server's) + its texture and puts it behind the sequence name
--   "command" (Hud.look = { key, data, mat }, nil = Twilight Town, gen/hud.lua's own). One look at a time: the old one is
--   let go first. why: "unknown" | "missing" | HudData.check_look's | "damaged" | "material look_<name>"; then Twilight Town is drawn.
--   KH2Sora.HudCostume(key | "none") -> ok, why: the portraits of a world costume from this PC's gen/costume/<key>.lua, over today's of the same name;
--   read when his costume changes (Think), one that is missing or damaged alone falls back to today's. Source keeps a loaded picture until the map
--   changes: who tries all four costumes has up to 56 MB more in memory by then.
--   KH2Sora.HudBake(seq) -> data, material of a sequence's sheet: every draw asks this. Textures go when Source drops them.
--
-- Draw (task 7), only while KH2Sora.HudOn() (read live every call: Sora off / death / feature 0 brings GMod's HUD back
-- the same frame). Layout core/hudlayout.lua from ScrW() / ScrH() every frame; everything around Sora's orb (bake
-- pieces.hp (455, 355), side "right" = + KH2 PC's widescreen shift).
--   HP gauge (spec G2; core/hpgauge.lua; our notes section 5): the portrait frame (ag 137:
--     disc + rim), the black back (sg 91 ring, 92 bar) as long
--     as max HP with its end cap (ag 123 sg 97) turned to that end, the red ghost (sg 95 / 96, colour of ag 126 / 127: bright,
--     steady, faded out at GFR 90), the green (sg 93 / 94) as long as HP, then Sora's face over all of them (KH2's own: seqs.face at the orb,
--     Params.hudFaceAg by state; else the shop portrait, FACE_SIZE / FACE_DY: his hair reaches over the ring's top; KH2's order EXE, see drawFrame). The ring is
--     cut along its path from 9 o'clock (core/hudclip.lua ring_part), the bar's left end moved. Low HP: the green stays; the
--     back takes the colour of ag 122 / 125 and the frame is ag 132 (red to normal and back, 41 GFR, with a growing red
--     ring); the danger sound (se000 #9) runs until HP is no longer low or the HUD goes (death).
--   Drive plate (spec G3; core/drivegauge.lua; only with kh2sora_feature_drive 1): plate ag 21 once then 23 at the orb,
--     at its anchor (the active animation's child context, alpha passed down as OpenKH does) the fill ag 25 cut by the
--     SECTOR_MASK (pieces.drive mask, HudClip.outside_rect, angle DriveGauge.view), the digit ag 28 + bars at
--     anchor + pieces.drive digit_dx / dy, ag 22 once on a bar-up (+ drive_bar sound), ag 20 looping while full (+ drive_full
--     on reaching it). Stage 1's gauge piece (cl_drive.lua) is not drawn while HudOn.
--   Form gauge (D-HUD-6; Params.hudFormAg): in any form the same plate with KH2's form groups (label FORM), the digit = the
--     bars behind the running one, a burst at the orb on entering and on the plate on leaving; no glow, bar-up or sound. KH2
--     keeps a rise of the digit for the Revert: then the bar-up burst and its sound (core/drivegauge.lua track).
--     A bake without them: one log line and the Drive plate stands in, as before.
--   GMod HUD hide: HUDShouldDraw false for core/hudhide.lua's six names while HudOn.
--   All ids / offsets come from the bake's pieces (builder/hud/pieces.py, each with its src tag) and core/params.lua.
-- No per-frame garbage (review I1): the bake rows and quads are memoised (core/huddata.lua, core/hudseq.lua), each
--   quad's polygon / colour once (quadInfo), the face once per bake, the back / cap / ghost / fill paths and
--   their cut polygons rebuilt only when their length / angle / frame changes (single-entry memos), each rebuild
--   into its memo's reused list and HudClip pool (the Drive fill is cut every frame, into a pool too), the layout per
--   screen size, and the gauge state tables reused (HpGauge.layout / DriveGauge.view / track out tables).
-- Logs (kh2sora_debug_hud 1, on a change only; nothing per frame otherwise):
--   "HUD on hide=CHudHealth,CHudBattery,CHudAmmo,CHudSecondaryAmmo,CHudCrosshair,CHUDQuickInfo" / "HUD off"
--   "HUD hp=%d/%d kh2=%g back=%.1f/%.1f fill=%.1f/%.1f"   (degrees of ring / units of bar: max HP, HP)
--   "HUD low on hp=%d" / "HUD low off"
--   "HUD drive pts=%d bars=%d form=%d fill=%.0f ev=%s"   (ev = DriveGauge.evstr: intro, mode, digit, barup, full_on ...)
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local HudData = include("kh2sora/core/huddata.lua")
local HudLayout = include("kh2sora/core/hudlayout.lua")
local HudSeq = include("kh2sora/core/hudseq.lua")
local KH2Text = include("kh2sora/core/kh2text.lua")
local HudClip = include("kh2sora/core/hudclip.lua")
local HudMesh = include("kh2sora/cl_hudmesh.lua")
local HudHide = include("kh2sora/core/hudhide.lua")
local HpGauge = include("kh2sora/core/hpgauge.lua")
local DriveGauge = include("kh2sora/core/drivegauge.lua")
local MenuStyle = include("kh2sora/core/menustyle.lua")
local Params = include("kh2sora/core/params.lua")
local Forms = include("kh2sora/core/forms.lua")
assert(Forms and MenuStyle and HudMesh and HudData and HudLayout and HudSeq and HudClip and HudHide and HpGauge and DriveGauge and Params,
	"kh2sora: a HUD core file did not load")

local cvHud = GetConVar("kh2sora_feature_hud")
CreateClientConVar("kh2sora_test_hudbright", "1", false, false, "TEST ONLY: 0 = HUD art clamped at 1.0 as before (darker than KH2), to compare pictures and cost")
CreateClientConVar("kh2sora_test_hudpoly", "0", false, false, "TEST ONLY: 1 = every HUD polygon drawn by itself instead of meshes (same picture, slower)")
HudMesh.cv = GetConVar("kh2sora_test_hudpoly")
local cvDebug = GetConVar("kh2sora_debug_hud")
local cvDrive = GetConVar("kh2sora_feature_drive")
local cvDriveMax = GetConVar("kh2sora_drive_max")
local cvHpScale = GetConVar("kh2sora_hp_scale")
local GEN = "kh2sora/gen/hud.lua"

KH2Sora.Hud = KH2Sora.Hud or {}
local Hud = KH2Sora.Hud
Hud.data, Hud.mats, Hud.ok, Hud.why = nil, {}, false, "not loaded"
Hud.extra = {} -- KH2Sora.HudExtra
Hud.ok2, Hud.why2 = false, "not loaded"
Hud.ok4, Hud.why4 = false, "not loaded" -- HUD H4: the ability screen's parts (cl_abilmenu.lua)
Hud.look = nil
Hud.costume = nil

local function featureOn() return cvHud ~= nil and cvHud:GetBool() end

-- this client's own build, through KH2Sora.GenLoad (sh_gen.lua, release task 1; gen/hud.lua is never sent by the server).
-- nil, why: "pending" = the server's mode is not known yet (a remote client's first ticks: ask again), else "missing"
local function readGen()
	local t, why = KH2Sora.GenLoad:read(GEN, { ownfirst = true, once = true })
	if t then return t, nil end
	return nil, why == "pending" and "pending" or "missing"
end

-- a sheet's material, or nil
local function sheetMat(sh)
	local m = Material(sh.mat, "smooth")
	local tex = m and not m:IsError() and m:GetTexture("$basetexture")
	-- a VMT whose VTF is missing passes IsError() and draws the checkerboard: check its texture too
	if not m or m:IsError() or not tex or tex:IsError() then return nil end
	return m
end

-- the materials of the named sheets into Hud.mats; nil, or why one is missing
local function loadMats(t, sheets)
	for _, s in ipairs(sheets) do
		local m = sheetMat(t.sheets[s])
		if not m then return "material " .. s end
		Hud.mats[s] = m
	end
	return nil
end

-- every animation group the command menu draws (cl_cmenu.lua): a look must have them all
local function menuGroups()
	local out = {}
	for _, p in ipairs(HudData.PIECES_H2) do
		for k, v in pairs(Hud.data.pieces[p]) do
			if k:sub(1, 3) == "ag_" and type(v) == "number" then out[#out + 1] = v end
		end
	end
	for _, id in ipairs(Params.cmenuIcons.value) do out[#out + 1] = id end
	for _, id in pairs(Params.cmenuForms.value[1]) do out[#out + 1] = id end
	for _, id in pairs(Params.cmenuItems.value[1]) do out[#out + 1] = id end
	for _, id in pairs(Params.cmenuMagic.value[1]) do out[#out + 1] = id end
	for _, id in pairs(Params.cmenuLimit.value[1]) do out[#out + 1] = id end
	out[#out + 1] = Params.cmenuLimitIcon.value
	for _, id in ipairs(Params.cmenuShort.value) do out[#out + 1] = id end
	table.sort(out)
	return out
end

function KH2Sora.HudLook(key)
	Hud.look = nil
	HudMesh.drop()
	if key == MenuStyle.DEFAULT then return true end
	if not Hud.ok2 then return false, "no hud bake" end
	local rel = MenuStyle.rel(key)
	if not rel then return false, "unknown" end
	local groups = menuGroups()
	local t = KH2Sora.GenLoad:read(rel, { mine = true, once = true })
	if not t then return false, "missing" end
	local ok, why = HudData.check_look(t, groups)
	if not ok then return false, why end
	-- every row the menu will draw, once: a damaged file is found here, not as an error in every HUDPaint
	if not pcall(function()
		for _, id in ipairs(groups) do
			HudSeq.frame(t, "command", HudSeq.new(id))
			for _, a in ipairs(HudData.anims(t, "command", id)) do HudSeq.quads(t, "command", id, a[3]) end -- [3] = its first frame
		end
	end) then return false, "damaged" end
	HudSeq.look_through(t, "command", groups)
	local m = sheetMat(t.sheets.command)
	if not m then return false, "material " .. t.sheets.command.mat:match("[^/]*$") end
	Hud.look = { key = key, data = t, mat = m }
	return true
end

local FACE_AGS = Params.hudFaceAg.value[1]
local FORM_FACE = {} -- form id -> its portrait's sheet and sequence
for id, f in pairs(Forms.DEFS) do FORM_FACE[id] = "face_" .. f.key end
local toRead = {} -- the costume's portraits still to be read: a PNG takes about 7 ms, so one a frame, the one on the screen first
local function readFace()
	local C, name = Hud.costume, table.remove(toRead)
	if not (C and name) then return end
	local m = sheetMat(C.data.sheets[C.data.seqs[name].sheet])
	if not m then return "material " .. name end
	C.mats[name] = m
	HudSeq.look_through(C.data, name)
end
function KH2Sora.HudCostume(key)
	Hud.costume = nil
	toRead = {}
	HudMesh.drop()
	if key == "none" then return true end
	if not Hud.ok then return false, "no hud bake" end
	local t = KH2Sora.GenLoad:read("kh2sora/gen/costume/" .. key .. ".lua", { mine = true, once = true })
	if type(t) ~= "table" or type(t.seqs) ~= "table" then return false, "missing" end
	local why
	local me = LocalPlayer()
	local now = IsValid(me) and me.GetKS_form and FORM_FACE[me:GetKS_form()] or "face"
	for name in pairs(t.seqs) do
		local ok, w = HudData.check_face(t, name)
		-- every row once, as for a look: a damaged file is found here, not as an error in every HUDPaint
		if ok and not pcall(function()
			for _, id in pairs(FACE_AGS) do
				HudSeq.frame(t, name, HudSeq.new(id))
				for _, a in ipairs(HudData.anims(t, name, id)) do HudSeq.quads(t, name, id, a[3]) end
			end
		end) then ok, w = false, "damaged " .. name end
		if ok then toRead[#toRead + 1] = name else why = w end
	end
	if #toRead == 0 then return false, why or "empty" end
	table.sort(toRead, function(a, b) return a ~= now and (b == now or a > b) end) -- (taken from the end)
	Hud.costume = { key = key, data = t, mats = {} }
	return true, readFace() or why
end

-- KH2Sora.HudExtra(seq, table) -> ok, why     a sequence of somebody else's own table (shaped as a costume's), drawn with HudDraw.part like the HUD's from then on (cl_boss_xigbar.lua: his scope)
function KH2Sora.HudExtra(seq, t)
	Hud.extra[seq] = nil
	local ok, why = HudData.check_face(t, seq)
	if not ok then return false, why end
	local m = sheetMat(t.sheets[t.seqs[seq].sheet])
	if not m then return false, "material " .. seq end
	Hud.extra[seq] = { data = t, mat = m }
	return true
end
function KH2Sora.HudBake(seq)
	local X = Hud.extra[seq]
	if X then return X.data, X.mat end
	local C = Hud.costume
	if C and C.mats[seq] then return C.data, C.mats[seq] end
	local L, d = Hud.look, Hud.data
	if L and seq == "command" then return L.data, L.mat end
	local q = d and d.seqs[seq]
	return d, q and Hud.mats[q.sheet]
end


local tried = false
local function load()
	if tried then return Hud.ok end
	local t, why = readGen()
	if why == "pending" then return false, true end
	tried = true
	if t then
		local ok, w = HudData.check(t)
		if not ok then t, why = nil, w end
	end
	if t then
		why = loadMats(t, HudData.REQUIRED_H1)
		if why then t = nil end
	end
	if not t then
		Hud.data, Hud.ok, Hud.why, Hud.mats = nil, false, why, {}
		return false
	end
	Hud.data, Hud.ok, Hud.why = t, true, nil
	Hud.ok2, Hud.why2 = HudData.check(t, 2)
	if Hud.ok2 then
		Hud.why2 = loadMats(t, HudData.REQUIRED_H2)
		Hud.ok2 = Hud.why2 == nil
	end
	Hud.ok4, Hud.why4 = HudData.check(t, 4)
	if Hud.ok4 then
		Hud.why4 = loadMats(t, HudData.REQUIRED_H4)
		Hud.ok4 = Hud.why4 == nil
	end
	if not Hud.ok4 then KH2Sora.Log("ABIL fallback: %s", tostring(Hud.why4)) end
	-- the Roxas skin's portrait and those of the forms (all now: one read at a Drive would be a stutter in the fight); none (an older build) = Sora's
	if t.sheets.face_roxas then loadMats(t, { "face_roxas" }) end
	for _, n in pairs(FORM_FACE) do if t.sheets[n] and t.seqs[n] then loadMats(t, { n }) end end
	for name in pairs(t.seqs) do -- the gauges, the portraits; the menu's when it draws: menuGroups below, and each look (HudLook)
		if name == "gauge" or name:sub(1, 4) == "face" then HudSeq.look_through(t, name) end
		if name == "gauge" then for ag in pairs(t.seqs.gauge.agroups or {}) do HudSeq.learn(t, "gauge", ag) end end -- its digits burn: many equal frames
	end
	if Hud.ok2 then HudSeq.look_through(t, "command", menuGroups()) end
	Hud.mark = t.sheets.mark ~= nil and t.seqs.mark ~= nil and loadMats(t, { "mark" }) == nil -- s9: KH2's target marks (cl_lockmark.lua)
	Hud.berserk = t.sheets.berserk ~= nil and t.seqs.berserk ~= nil and loadMats(t, { "berserk" }) == nil -- org4: Saix's gauge (cl_boss_saix.lua)
	local c = t.counts or {}
	KH2Sora.Log("HUD bake loaded sprites=%d groups=%d labels=%d", tonumber(c.sprites) or 0, tonumber(c.groups) or 0,
		tonumber(c.labels) or 0)
	return true
end

-- the first time the feature is seen on: load, and the fallback line once if that failed
local fallbackSaid = false
local function poll()
	if not featureOn() then return end
	KH2Sora.HudDraw.abort()
	local ok, pending = load()
	if not ok and not pending and not fallbackSaid then
		fallbackSaid = true
		KH2Sora.Log("HUD fallback: no hud bake (%s)", tostring(Hud.why))
	end
end

function KH2Sora.HudOn()
	if not featureOn() or not Hud.ok then return false end
	local me = LocalPlayer()
	return IsValid(me) and KH2Sora.IsSora(me) and me:Alive()
end

hook.Add("Think", "kh2sora_hud_load", poll)
local dressed = "none" -- the costume whose portraits were asked for
hook.Add("Think", "kh2sora_hud_costume", function()
	if not featureOn() or not Hud.ok or not KH2Sora.CostumeOf then return end
	local me = LocalPlayer()
	local key = IsValid(me) and KH2Sora.CostumeOf(me) or "none"
	if key == dressed then
		local lack = toRead[1] and readFace()
		if lack then KH2Sora.Log("HUD costume portraits %s: %s: Sora's are shown for it", key, lack) end
		return
	end
	dressed = key
	local _, why = KH2Sora.HudCostume(key)
	if why then KH2Sora.Log("HUD costume portraits %s: %s: Sora's are shown for it", key, why) end
end)

-- ---------------------------------------------------------------- drawing helpers (KH2Sora.HudDraw: H2 / H3 / H4 reuse)
local function dbg(fmt, ...)
	if cvDebug and cvDebug:GetBool() then KH2Sora.Log(fmt, ...) end
end

local SEQ = "gauge" -- es0field 'gaug' (DATA, the bake's seq name)
-- The portrait. KH2's own when the bake has it (seqs.face / seqs.face_roxas: the actor's 'face' SEQD + picture, builder
-- pieces.ACTOR_FACE): its sequence anchored at the orb (DATA: the eyes then sit 6 units up, centred, as in the user's vanilla
-- screenshot), ag by state (Params.hudFaceAg).
-- Fallback (an older bake / a missing file): the shop portrait (menu/shopface), whole, not cut to a circle (EXE:
-- a plain sprite). Size and place GUESS, fitted to the user's vanilla screenshot 2026-12-21: there the eyes are 13.0 units
-- apart, 6.2 above the orb, centred (in the shop picture 80.4 of 384 px apart, at 256 px) -> side 62, centre 16.5 up; the
-- hair then spans 0.69 of the ring's outer width and reaches over its top. It ends at the collar (14.5 below the centre),
-- KH2's own at the chain (36 below).
local FACE_SIZE = 62 -- HUD units, the picture's side (GUESS, see above)
local FACE_DY = -16.5 -- HUD units, its centre above the orb's (GUESS, see above)

KH2Sora.HudDraw = KH2Sora.HudDraw or {}
local HudDraw = KH2Sora.HudDraw
if HudDraw.mesh then HudDraw.mesh.drop() end -- the file loaded again (Lua refresh)
HudDraw.mesh = HudMesh
-- HudDraw.ux: px per unit across (HudLayout's; the ability page's are wider than tall, as KH2's), set by each HUD hook while it draws, else nil = unit

-- one convex polygon (HUD units around the origin ox, oy in px, `unit` px per HUD unit; u / v in PS2 px of `sheet`)
-- in colour c = {r, g, b, a} (1.0 = KH2 0x80; clamped to 1: surface cannot brighten), blend 0 normal / 1 add / 2 sub
local verts, spare = {}, {} -- spare = every vertex table made (a shorter polygon takes them out of verts)
-- held: the blend HudDraw.batch leaves on (without meshes) between its polygons (nil = every polygon turns its own off): a switch costs more than a quad
local held = nil
local function byte(v) return math.floor(math.min(255, math.max(0, v * 255))) end -- as surface.SetDrawColor makes it
local blendOn = 0 -- what the last call left: for HudDraw.abort
local function setBlend(b)
	blendOn = b
	if b == 0 then return render.OverrideBlend(false) end
	render.OverrideBlend(true, BLEND_SRC_ALPHA, BLEND_ONE, b == 2 and BLENDFUNC_REVERSE_SUBTRACT or BLENDFUNC_ADD)
end
-- HudDraw.batch(true) -> opened ... HudDraw.batch(false): what HudDraw draws between them goes out in as few draws as KH2's order allows
-- (cl_hudmesh.lua; without meshes: only a change of the blend is a switch). false = one is already open (its opener ends it).
-- Nothing but HudDraw's own drawing (poly, lit, seq, part, keep) may be in between
local opened = false -- .. as meshes
function HudDraw.batch(on)
	if on then
		if HudMesh.on or held then return false end
		if HudMesh.ready() then
			opened = true
			HudMesh.begin()
		else
			held = 0
		end
		return true
	end
	if opened then
		opened = false
		HudMesh.finish(setBlend)
	end
	if held and held ~= 0 then setBlend(0) end
	held = nil
end

-- times (gathering only): as many equal passes
function HudDraw.poly(mat, sheet, poly, ox, oy, unit, c, blend, times)
	blend = (blend == 1 or blend == 2) and blend or 0
	local n = #poly
	if n < 3 or not mat then return end
	local a = math.min(1, math.max(0, c[4]))
	if a <= 0 then return end
	local sc, tw, th = sheet.scale or 1, sheet.tw, sheet.th
	local ux = HudDraw.ux or unit -- HUD H4: the camp page's units are wider than tall
	for i = 1, n do
		local p = poly[i]
		local v = spare[i]
		if not v then v = {}; spare[i] = v end
		verts[i] = v
		v.x, v.y = ox + p.x * ux, oy + p.y * unit
		v.u, v.v = (p.u * sc + 0.5 * (p.du or 0)) / tw, (p.v * sc + 0.5 * (p.dv or 0)) / th
	end
	for i = n + 1, #verts do verts[i] = nil end
	-- KH2 draws both sides of a polygon; a sheet that is a PNG (a costume's, Xigbar's scope) has a material of GMod's own making, which shows only those that run clockwise: a mirrored
	-- sprite was not there (the disc's scope: the right half of its dark, three of its four arcs)
	local p, q, r = verts[1], verts[2], verts[3]
	if (q.x - p.x) * (r.y - p.y) < (r.x - p.x) * (q.y - p.y) then
		for i = 1, math.floor(n / 2) do verts[i], verts[n + 1 - i] = verts[n + 1 - i], verts[i] end
	end
	if HudMesh.on then
		return HudMesh.add(mat, blend, verts, byte(c[1]), byte(c[2]), byte(c[3]), math.floor(a * 255), times)
	end
	if blend ~= (held or 0) then setBlend(blend) end
	surface.SetMaterial(mat)
	surface.SetDrawColor(math.min(255, math.max(0, c[1] * 255)), math.min(255, math.max(0, c[2] * 255)),
		math.min(255, math.max(0, c[3] * 255)), a * 255)
	surface.DrawPoly(verts)
	if held then held = blend elseif blend ~= 0 then setBlend(0) end
end

-- a rect / quad polygon; a zero-width sprite (one texel column / row, KH2 stretches it) samples the texel's centre
local function spritePoly(x0, y0, x1, y1, s, pool)
	local p = HudClip.rect(x0, y0, x1, y1, s[1], s[2], s[3], s[4], pool)
	if s[1] == s[3] then for _, v in ipairs(p) do v.du = 1 end end
	if s[2] == s[4] then for _, v in ipairs(p) do v.dv = 1 end end
	return p
end

local function quadPoly(q, pool)
	local p = HudClip.quad(q, pool)
	if q.u0 == q.u1 then for i = 1, 4 do p[i].du = 1 end end
	if q.v0 == q.v1 then for i = 1, 4 do p[i].dv = 1 end end
	return p
end

local function avg(c4, o)
	local r, g, b, a = 0, 0, 0, 0
	for i = 1, 4 do r, g, b, a = r + c4[i][1], g + c4[i][2], b + c4[i][3], a + c4[i][4] end
	o = o or {}
	o[1], o[2], o[3], o[4] = r / 4, g / 4, b / 4, a / 4
	return o
end

-- sprite colour (its four corner colours, 0x80 = 1.0) as one colour; once per sprite row (the bake is static)
local scol = setmetatable({}, { __mode = "k" })
local function kcol(v)
	v = tonumber(v) or 0
	return { (v % 256) / 128, (math.floor(v / 256) % 256) / 128, (math.floor(v / 65536) % 256) / 128,
		(math.floor(v / 16777216) % 256) / 128 }
end
local function spriteCol(s)
	local c = scol[s]
	if not c then
		c = avg({ kcol(s[7]), kcol(s[8]), kcol(s[9]), kcol(s[10]) })
		scol[s] = c
	end
	return c
end

-- a memoised quad's polygon and colour, once per quad table (HudSeq.quads returns the same tables per frame; a long
-- group's are written over, q.gen: then this one is too)
local qinfo = setmetatable({}, { __mode = "k" })
local function quadInfo(q)
	local i = qinfo[q]
	if not i then
		i = { poly = quadPoly(q), col = avg(q.c), gen = q.gen }
		qinfo[q] = i
	elseif i.gen ~= q.gen then
		i.pool = i.pool or HudClip.pool()
		HudClip.reset(i.pool)
		i.poly, i.gen = quadPoly(q, i.pool), q.gen
		avg(q.c, i.col)
	end
	return i
end

-- one scratch colour (HudDraw.poly reads it at once)
local tmpc = { 1, 1, 1, 1 }
local function colA(c, alpha)
	tmpc[1], tmpc[2], tmpc[3], tmpc[4] = c[1], c[2], c[3], c[4] * (alpha or 1)
	return tmpc
end

-- display lists: { n, [i] = { mat, sheet, poly, col, blend } }, built when their inputs change, drawn every frame
local function listAdd(L, mat, sheet, poly, col, blend)
	L.n = L.n + 1
	local e = L[L.n] -- entries reused across rebuilds
	if not e then e = {}; L[L.n] = e end
	e[1], e[2], e[3], e[4], e[5] = mat, sheet, poly, col, blend or 0
end

-- a memo's list and pool emptied for a rebuild (both reused: no new tables once warm)
local function begin(m)
	m.L = m.L or { n = 0 }
	m.L.n = 0
	m.pool = m.pool or HudClip.pool()
	HudClip.reset(m.pool)
	return m.L, m.pool
end

local cvBright -- TEST ONLY: 0 = the art clamped at 1.0, as it was before the user chose KH2's brightness (2026-12-15)
local function clamped()
	cvBright = cvBright or GetConVar("kh2sora_test_hudbright")
	return cvBright ~= nil and not cvBright:GetBool()
end
local function listDraw(L, ox, oy, unit, alpha)
	if not L then return end
	local own = HudDraw.batch(true)
	for i = 1, L.n do
		local e = L[i]
		HudDraw.lit(e[1], e[2], e[3], ox, oy, unit, e[4], e[5], alpha)
	end
	if own then HudDraw.batch(false) end
end

-- single-entry memo: true (and the keys stored) when m's list was built for other keys (or m.ok was cleared)
local function stale(m, a, b, c)
	if m.ok and m[1] == a and m[2] == b and m[3] == c then return false end
	m[1], m[2], m[3], m.ok = a, b, c, true
	return true
end

-- The same sheet, but added on the picture's own numbers, as KH2 adds, not in linear light: there a faint light comes out far too strong and wide (cl_white.lua). For
-- HudDraw.light, and for the added pieces of the sequences named here: only Saix's glow (D-BOSS-630), the published HUD stays as it is
local Plain = { seqs = { berserk = true }, of = setmetatable({}, { __mode = "k" }), is = setmetatable({}, { __mode = "k" }) } -- material -> that one; that one -> true
function Plain.get(seq, mat)
	local own = Plain.of[mat]
	if not own then
		own = CreateMaterial("kh2sora_light_" .. seq, "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1, ["$nocull"] = 1, ["$nofog"] = 1,
			["$ignorez"] = 1, ["$gammacolorread"] = 1, ["$linearwrite"] = 1 })
		own:SetTexture("$basetexture", mat:GetTexture("$basetexture"))
		Plain.of[mat], Plain.is[own] = own, true
	end
	return own
end

-- a polygon in a colour that may be over 1.0: KH2 brightens, GMod clamps and adds in linear light, so the rest goes into added passes
-- (core/kh2text.lua). THE way to draw such a colour: the ability screen, the gauges (polyTint), the menu texts' passes are the same
-- only = 1 / 2: just the first pass / just the added ones (polygons that do not overlap: all first passes, then all added ones = the same
-- picture with two blend switches). Returns true when the colour has added passes
function HudDraw.lit(mat, sheet, poly, ox, oy, unit, c, blend, alpha, only)
	blend = blend or 0
	if blend == 2 or (c[1] <= 1 and c[2] <= 1 and c[3] <= 1) or clamped() then
		if only ~= 2 then HudDraw.poly(mat, sheet, poly, ox, oy, unit, colA(c, alpha), blend) end
		return false
	end
	if Plain.is[mat] then -- (own numbers: twice as bright = the same once more; at most 0xFF / 0x80, so two passes do)
		for i = only == 2 and 2 or 1, only == 1 and 1 or 2 do
			for k = 1, 3 do tmpc[k] = math.min(1, math.max(0, c[k] - (i - 1))) end
			tmpc[4] = c[4] * (alpha or 1)
			HudDraw.poly(mat, sheet, poly, ox, oy, unit, tmpc, blend)
		end
		return true
	end
	local p, a = KH2Text.lit(c[1], c[2], c[3]), c[4] * (alpha or 1)
	local last = only == 1 and 1 or #p
	if HudMesh.on then last = math.min(last, 2) end -- the added passes are all equal: one mesh, drawn that often
	for i = only == 2 and 2 or 1, last do
		local q = p[i]
		tmpc[1], tmpc[2], tmpc[3], tmpc[4] = q[1], q[2], q[3], a
		HudDraw.poly(mat, sheet, poly, ox, oy, unit, tmpc, i == 1 and blend or 1, i == 2 and #p - 1 or 1)
	end
	return #p > 1
end

-- Drawing with few draws (cl_hudmesh.lua; a HUD file needs no more than these; without meshes they draw polygon by polygon):
--   HudDraw.keep(o, a, b, ox, oy, unit, fn): fn(ox, oy, unit, o, a, b) draws with HudDraw.poly / lit something that looks the same
--     every time for the same o (a table), a, b (table keys; not nil): run once, kept as meshes, then placed at (ox, oy) px. fn must not
--     use surface itself, fade by anything but a / b, or make fresh tables for o / a / b per frame (each would be kept anew)
--   HudDraw.batch(true) .. HudDraw.batch(false): for what changes every frame
-- HudDraw.seq and HudDraw.part keep a step by themselves (alpha 1, no clip): nothing to call
local building = false -- inside keep's fn: pieces go into the same meshes
local STEPS = 8192 -- more than any group has frames (the looks' loops: 6001)
local LONG = 1024 -- a longer loop comes round after 17 s or more: its steps are gathered, not kept (the gauges' longest is 1001)

local BIG = 80000 -- quads all steps of a loop may take (only The Tower's 1001 frames of smoke take more, 247000): else gathered
local big = setmetatable({}, { __mode = "k" }) -- [sequence][ag] = true

local function keepable(d, seq, ag, f, alpha)
	local b = big[d.seqs[seq]]
	if b and b[ag] then return false end
	return not building and f == math.floor(f) and (alpha or 1) >= 1 and HudMesh.ready() and HudSeq.length(d, seq, ag) <= LONG
end

local function gather(flat, fn, ...)
	local ux = HudDraw.ux
	HudDraw.ux, building = nil, true
	HudMesh.begin(flat)
	local an = fn(0, 0, 1, ...)
	HudDraw.ux, building = ux, false
	return an
end
local function build(flat, o, a, b, fn, ...) -- fn(0, 0, 1, ...) as meshes; its result = the anchor
	return HudMesh.store(o, a, b, gather(flat, fn, ...), setBlend)
end

function HudDraw.keep(o, a, b, ox, oy, unit, fn)
	if building or not HudMesh.ready() then fn(ox, oy, unit, o, a, b) return end
	local e = HudMesh.find(o, a, b) or build(true, o, a, b, fn, o, a, b)
	if not e then fn(ox, oy, unit, o, a, b) return end
	HudMesh.paint(ox, oy, HudDraw.ux or unit, unit, setBlend, e)
end

local cutting = false -- partEdge has a part of the screen cut off
function HudDraw.abort() -- an error in a HUD hook left something open: the next frame starts clean
	HudMesh.abort()
	if cutting then
		cutting = false
		render.SetScissorRect(0, 0, 0, 0, false)
	end
	if blendOn ~= 0 then setBlend(0) end
	held, opened, building = nil, false, false
	HudDraw.ux = nil
end

-- a quad whose colour runs top to bottom or side to side (smoke, flames, shine) is drawn in bands: surface has one colour per polygon.
local BANDS, BANDS_MAX = 6, 16 -- ours: one per 4 units, at least / at most so many ..
local BAND_STEP = 0.06 -- .. but fewer when the colour hardly changes (1.0 = 0x80)
local strip, stripCol = { {}, {}, {}, {} }, { 0, 0, 0, 0 } -- one scratch polygon and its colour

local function mixv(a, b, t, o)
	o.x, o.y, o.u, o.v = a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.u + (b.u - a.u) * t, a.v + (b.v - a.v) * t
	o.du, o.dv = a.du, a.dv
end

-- how many bands quad q needs, and the corner its colour runs to (3 = bottom, 2 = right; nil: one colour, the average)
local function bandsOf(q)
	local c = q.c -- colours TL TR BL BR
	local down, across, d = true, true, 0
	for k = 1, 4 do
		if c[1][k] ~= c[2][k] or c[3][k] ~= c[4][k] then down = false end
		if c[1][k] ~= c[3][k] or c[2][k] ~= c[4][k] then across = false end
		d = math.max(d, math.abs(c[4][k] - c[1][k]))
	end
	if down == across then return 1, nil end
	local to = down and 3 or 2
	local len = math.max(math.abs(q.x[to] - q.x[1]), math.abs(q.y[to] - q.y[1]))
	return math.max(1, math.min(BANDS_MAX, math.max(BANDS, math.ceil(len / 4)), math.ceil(d / BAND_STEP))), to
end

-- band i of n into strip / stripCol, stretched by sx and moved by dx
local function bandOf(q, i, n, to, sx, dx)
	local qi = quadInfo(q)
	local p, v = qi.poly, strip -- TL TR BR BL
	if not to then
		for k = 1, 4 do mixv(p[k], p[k], 0, v[k]); stripCol[k] = qi.col[k] end
	else
		local c, t0, t1 = q.c, (i - 1) / n, i / n
		for k = 1, 4 do stripCol[k] = c[1][k] + (c[to][k] - c[1][k]) * (t0 + t1) / 2 end
		if to == 3 then
			mixv(p[1], p[4], t0, v[1]); mixv(p[2], p[3], t0, v[2]); mixv(p[2], p[3], t1, v[3]); mixv(p[1], p[4], t1, v[4])
		else
			mixv(p[1], p[2], t0, v[1]); mixv(p[1], p[2], t1, v[2]); mixv(p[4], p[3], t1, v[3]); mixv(p[4], p[3], t0, v[4])
		end
	end
	for k = 1, 4 do v[k].x = v[k].x * sx + dx end
end

-- an animation group at frame f around (ox, oy) px; alpha = the parent's (OpenKH child context); clip(poly) -> polys
-- (clip(poly, pool) must take its tables from pool; pass a memo table m and a number key that changes whenever clip's
-- result would: the clipped list is rebuilt only then, into m's reused list and pool). Returns the group's anchor
-- (units, relative to ox / oy) or nil. Without clip it is HudDraw.part without a stretch.
function HudDraw.seq(seq, ag, f, ox, oy, unit, alpha, clip, m, key)
	local d, mat = KH2Sora.HudBake(seq)
	if not clip then return HudDraw.part(seq, ag, f, ox, oy, unit, 1, 0, alpha) end
	local sheet = HudData.sheet(d, seq)
	local quads, anchor = HudSeq.quads(d, seq, ag, f)
	if not mat then return anchor end
	m = m or {}
	if stale(m, quads, key, quads[1] and quads[1].gen) then
		local L, pool = begin(m)
		for _, q in ipairs(quads) do
			local qi = quadInfo(q)
			for _, cp in ipairs(clip(qi.poly, pool)) do listAdd(L, mat, sheet, cp, qi.col, q.blend) end
		end
	end
	listDraw(m.L, ox, oy, unit, alpha or 1)
	return anchor
end

-- the parts of a sprite group (sgroup) into list L (polygons from pool), each through fn(poly, pool, part) -> poly | nil
local function sgAdd(L, sg, fn, pool)
	local d = Hud.data
	local sheet, mat = HudData.sheet(d, SEQ), Hud.mats.gauge
	for _, pt in ipairs(HudData.sgroup(d, SEQ, sg) or {}) do
		local s = HudData.sprite(d, SEQ, pt[5])
		if s then
			local p = spritePoly(pt[1], pt[2], pt[3], pt[4], s, pool)
			if fn then p = fn(p, pool, pt) end
			if p and #p >= 3 then listAdd(L, mat, sheet, p, spriteCol(s), 0) end
		end
	end
end

-- a polygon in colour c x tint, over 1.0 as KH2 shows it
local tint4 = { 0, 0, 0, 0 }
local function polyTint(mat, sheet, p, ox, oy, unit, c, t, blend, only)
	tint4[1], tint4[2], tint4[3], tint4[4] = c[1] * t[1], c[2] * t[2], c[3] * t[3], c[4] * t[4]
	return HudDraw.lit(mat, sheet, p, ox, oy, unit, tint4, blend, nil, only)
end

local function listTint(L, ox, oy, unit, t)
	for i = 1, L.n do
		local e = L[i]
		polyTint(e[1], e[2], e[3], ox, oy, unit, e[4], t, e[5])
	end
end

local alphaT = { 1, 1, 1, 1 }
-- What scrolls has come du, dv sheet px on within its own rectangle (HudSeq.shift): band `strip` in pieces, cut where the picture comes round
local piece, cutU, cutV = { {}, {}, {}, {} }, {}, {}
local function cutsAt(a, b, p, out) -- from a to b past the borders of p: where, 0 to 1 -> how many
	local n, lo, hi = 1, math.min(a, b), math.max(a, b)
	out[1] = 0
	if hi > lo then
		for k = math.floor(lo / p) + 1, math.ceil(hi / p) - 1 do
			local t = (k * p - a) / (b - a)
			local i = n + 1
			while i > 2 and out[i - 1] > t do out[i] = out[i - 1]; i = i - 1 end
			out[i] = t
			n = n + 1
		end
	end
	out[n + 1] = 1
	return n
end
-- the place on the sheet of x (from the rectangle's start, turned back k times): never past the outer half texel, where the neighbour would shine in
local function within(x, k, p, on, edge)
	x = x - k * p
	return on and math.min(p - edge, math.max(edge, x)) or x
end
local function polyRun(mat, sheet, q, s, clock, ox, oy, unit, only)
	local du, dv, pu, pv = HudSeq.shift(sheet, s, clock)
	local tl, tr, bl = strip[1], strip[2], strip[4]
	local fu, fv, edge = math.floor(s[1]), math.floor(s[2]), 0.5 / (sheet.scale or 1)
	du, dv = du - (q.u0 - s[1]), dv - (q.v0 - s[2]) -- (without the hair quads() moved it)
	local ua, ub, va, vb = tl.u - fu + du, tr.u - fu + du, tl.v - fv + dv, bl.v - fv + dv
	local nu, nv, more = cutsAt(ua, ub, pu, cutU), cutsAt(va, vb, pv, cutV), false
	for i = 1, nv do
		local t0, t1 = cutV[i], cutV[i + 1]
		local kv = math.floor((va + (vb - va) * (t0 + t1) / 2) / pv)
		for j = 1, nu do
			local s0, s1 = cutU[j], cutU[j + 1]
			local ku = math.floor((ua + (ub - ua) * (s0 + s1) / 2) / pu)
			for k = 1, 4 do -- TL TR BR BL
				local a, b, p = (k == 2 or k == 3) and s1 or s0, k > 2 and t1 or t0, piece[k]
				p.x, p.y = tl.x + (tr.x - tl.x) * a + (bl.x - tl.x) * b, tl.y + (tr.y - tl.y) * a + (bl.y - tl.y) * b
				p.u, p.v = fu + within(ua + (ub - ua) * a, ku, pu, du ~= 0, edge), fv + within(va + (vb - va) * b, kv, pv, dv ~= 0, edge)
			end
			more = polyTint(mat, sheet, piece, ox, oy, unit, stripCol, alphaT, q.blend, only) or more
		end
	end
	return more
end

-- an animation group as KH2 draws a gauge strip (the enemy HP bar, the MP bar): its parts scaled by sx across the group's
-- origin, then moved dx units (EXE), colours over 1.0 in added passes, a top-to-bottom colour
-- in BANDS strips, a side-to-side one too (surface has one colour per polygon). alpha = the parent's. Returns the group's anchor.
local cutPool = nil
local function quadPolys(mat, sheet, q, ox, oy, unit, sx, dx, flat, clip, s, clock) -- s (its sprite), clock: it scrolls
	local n, to = 1, nil
	if not flat then n, to = bandsOf(q) end
	-- a quad's bands do not overlap: all first passes, then all added ones = the same picture with two blend switches
	for only = 1, 2 do
		local more = false
		for j = 1, n do
			bandOf(q, j, n, to, sx, dx)
			if s then
				more = polyRun(mat, sheet, q, s, clock, ox, oy, unit, only) or more
			elseif not clip then
				more = polyTint(mat, sheet, strip, ox, oy, unit, stripCol, alphaT, q.blend, only) or more
			else
				local cut = clip(strip, cutPool)
				for k = 1, #cut do more = polyTint(mat, sheet, cut[k], ox, oy, unit, stripCol, alphaT, q.blend, only) or more end
			end
		end
		if not more then break end
	end
end
local function shaded(alpha)
	alphaT[1], alphaT[2], alphaT[3], alphaT[4] = HudDraw.shade or 1, HudDraw.shade or 1, HudDraw.shade or 1, alpha or 1
end
-- clock (HudDraw.run): what scrolls has run on for so many frames. first, last: only these of its quads
local function partPolys(ox, oy, unit, seq, ag, f, sx, dx, alpha, clip, clock, first, last)
	local d, mat = KH2Sora.HudBake(seq)
	local sheet = HudData.sheet(d, seq)
	local quads, anchor = HudSeq.quads(d, seq, ag, f)
	if not mat then return anchor end
	sx, dx = sx or 1, dx or 0
	shaded(alpha)
	if clip then
		cutPool = cutPool or HudClip.pool()
		HudClip.reset(cutPool)
	end
	local own, flat = HudDraw.batch(true), clamped()
	for i = first or 1, last or #quads do
		local q = quads[i]
		local s = clock and HudData.sprite(d, seq, q.sprite)
		if s and s[5] == 0 and s[6] == 0 then s = nil end
		quadPolys(q.blend == 1 and Plain.seqs[seq] and Plain.get(seq, mat) or mat, sheet, q, ox, oy, unit, sx, dx, flat, clip, s, clock)
	end
	if own then HudDraw.batch(false) end
	return anchor
end

-- a step's kept meshes, built if need be; nil: no meshes any more
local function stepOf(d, seq, ag, f)
	local o, kind, key = d.seqs[seq], clamped() and 2 or 1, ag * STEPS + f
	local e = HudMesh.find(o, kind, key)
	if e then return e end
	e = build(false, o, kind, key, partPolys, seq, ag, f, 1, 0, 1)
	if e and e.own * HudSeq.length(d, seq, ag) > BIG then
		big[o] = big[o] or {}
		big[o][ag] = true
	end
	return e
end

-- A strip with a moving cut (the FORM fill while a form runs down, the Drive fill at every blow): most of its bands are whole, and they are the
-- same picture as in the uncut strip. That one is kept (one for each step of its colour) and drawn up to a pixel's border inside the last whole
-- band; only what is right of that border is worked out and sent anew. A border between two pixels, not the band's own edge: so no pixel gets
-- both or neither, with antialiasing too. -> true, anchor | false: not such a strip, draw it as before
local function partEdge(d, mat, seq, ag, f, ox, oy, unit, clip, whole)
	if HudMesh.on or not render.SetScissorRect then return false end
	local quads, anchor = HudSeq.quads(d, seq, ag, f)
	local q = quads[1]
	if #quads ~= 1 or q.x[2] <= q.x[1] or q.x[1] ~= q.x[3] or q.x[2] ~= q.x[4] or q.y[1] ~= q.y[2] or q.y[3] ~= q.y[4] then return false end
	local n, to = bandsOf(q)
	if to == 3 then return false end
	local k = 0 -- the whole bands, from the left
	while k < n do
		bandOf(q, k + 1, n, to, 1, 0)
		if not whole(strip) then break end
		k = k + 1
	end
	local ux, from = HudDraw.ux or unit, nil
	if k > 0 then
		local e = stepOf(d, seq, ag, f)
		if not e then return false end
		if k == n then
			HudMesh.paint(ox, oy, ux, unit, setBlend, e)
			return true, anchor
		end
		bandOf(q, k, n, to, 1, 0)
		local px = math.floor(ox + strip[2].x * ux)
		cutting = true
		render.SetScissorRect(0, 0, px, ScrH(), true)
		HudMesh.paint(ox, oy, ux, unit, setBlend, e)
		render.SetScissorRect(0, 0, 0, 0, false)
		cutting = false
		from = (px - ox) / ux
	end
	local sheet, ux0 = HudData.sheet(d, seq), HudDraw.ux
	cutPool = cutPool or HudClip.pool()
	HudClip.reset(cutPool)
	alphaT[1], alphaT[2], alphaT[3], alphaT[4] = 1, 1, 1, 1
	HudDraw.ux = nil
	HudMesh.begin()
	for only = 1, 2 do -- (as partPolys: all first passes, then all added ones)
		local more = false
		for j = math.max(k, 1), n do
			bandOf(q, j, n, to, 1, 0)
			if j == k then -- the rest of the last whole band
				local p = HudClip.half(strip, 1, 0, -from, cutPool)
				if #p >= 3 then more = polyTint(mat, sheet, p, 0, 0, 1, stripCol, alphaT, q.blend, only) or more end
			else
				local cut = clip(strip, cutPool)
				for i = 1, #cut do more = polyTint(mat, sheet, cut[i], 0, 0, 1, stripCol, alphaT, q.blend, only) or more end
			end
		end
		if not more then break end
	end
	HudDraw.ux = ux0
	HudMesh.paint(ox, oy, ux, unit, setBlend)
	return true, anchor
end

-- clip(poly, pool) -> polys (optional): each band cut before it is drawn (the Drive / form fill). o, a (optional): the cut is at rest: kept as
-- meshes for owner table o, key a (a must change whenever clip's result does). whole(strip) -> bool (optional): clip leaves this band as it is,
-- and every band left of it too: then only the bands at the cut are sent anew (partEdge)
function HudDraw.part(seq, ag, f, ox, oy, unit, sx, dx, alpha, clip, o, a, whole)
	local d, mat = KH2Sora.HudBake(seq)
	if building or not mat or HudDraw.shade or not HudMesh.ready() then
		return partPolys(ox, oy, unit, seq, ag, f, sx, dx, alpha, clip)
	end
	local ux = HudDraw.ux or unit
	if (o or whole or not clip) and f ~= 0 then f = HudSeq.still(d, seq, ag) and 0 or HudSeq.first(d, seq, ag, f) end -- one mesh for equal frames
	if clip and o and not clamped() and keepable(d, seq, ag, f, alpha) then
		local e = HudMesh.find(o, a, ag * STEPS + f) or build(false, o, a, ag * STEPS + f, partPolys, seq, ag, f, sx, dx, 1, clip)
		if not e then return partPolys(ox, oy, unit, seq, ag, f, sx, dx, alpha, clip) end
		HudMesh.paint(ox, oy, ux, unit, setBlend, e)
		return e.anchor
	end
	if clip and whole and not clamped() and keepable(d, seq, ag, f, alpha) then
		local ok, an = partEdge(d, mat, seq, ag, f, ox, oy, unit, clip, whole)
		if ok then return an end
	end
	if clip or not keepable(d, seq, ag, f, alpha) then -- another picture every frame: gathered, not kept
		local ux0 = HudDraw.ux
		HudDraw.ux = nil
		HudMesh.begin()
		local an = partPolys(0, 0, 1, seq, ag, f, sx, dx, alpha, clip)
		HudDraw.ux = ux0
		HudMesh.paint(ox, oy, ux, unit, setBlend)
		return an
	end
	local e = stepOf(d, seq, ag, f)
	if not e then return partPolys(ox, oy, unit, seq, ag, f, sx, dx, alpha) end -- no meshes any more
	HudMesh.paint(ox + (dx or 0) * ux, oy, ux * (sx or 1), unit, setBlend, e) -- stretched and moved by the matrix
	return e.anchor
end

-- HudDraw.run(seq, ag, f, clock, ox, oy, unit, alpha): as HudDraw.seq without a clip, and what scrolls runs on (the command menus' smoke, flames and signs, D-BOSS-521):
-- clock = KH2 frames since the animation's start (HudSeq's st.t), which goes on where f comes round. What stands still is kept as ever, piece by piece of KH2's
-- order; the few quads that scroll are sent anew. A group in which nothing scrolls: HudDraw.seq
local function layersPolys(mat, sheet, d, seq, l, clock, ox, oy, unit)
	local flat = clamped()
	shaded(1)
	for i = 1, #l do quadPolys(mat, sheet, l[i], ox, oy, unit, 1, 0, flat, nil, HudData.sprite(d, seq, l[i].sprite), clock) end
end
function HudDraw.run(seq, ag, f, clock, ox, oy, unit, alpha)
	local d, mat = KH2Sora.HudBake(seq)
	if not mat or not HudSeq.runs(d, seq, ag) then return HudDraw.seq(seq, ag, f, ox, oy, unit, alpha) end
	clock = math.floor(clock)
	if building or HudDraw.shade or not HudMesh.ready() then return partPolys(ox, oy, unit, seq, ag, f, 1, 0, alpha, nil, clock) end
	local ux0 = HudDraw.ux
	local ux = ux0 or unit
	if not keepable(d, seq, ag, f, alpha) then
		HudDraw.ux = nil
		HudMesh.begin()
		local an = partPolys(0, 0, 1, seq, ag, f, 1, 0, alpha, nil, clock)
		HudDraw.ux = ux0
		HudMesh.paint(ox, oy, ux, unit, setBlend)
		return an
	end
	local o, kind, sheet = d.seqs[seq], clamped() and 2 or 1, HudData.sheet(d, seq)
	local L, own, made = HudSeq.layers(d, seq, ag, f), 0, false
	for i = 1, #L do
		local l = L[i]
		if type(l[1]) ~= "number" then
			if HudMesh.ready() then
				HudDraw.ux = nil
				HudMesh.begin()
				layersPolys(mat, sheet, d, seq, l, clock, 0, 0, 1)
				HudDraw.ux = ux0
				HudMesh.paint(ox, oy, ux, unit, setBlend)
			else
				layersPolys(mat, sheet, d, seq, l, clock, ox, oy, unit)
			end
		else
			local a, key = 2 * l[1] + kind, ag * STEPS + L.key -- (1 and 2 are the whole steps: stepOf)
			local e = HudMesh.find(o, a, key)
			if not e and HudMesh.ready() then
				e = build(false, o, a, key, partPolys, seq, ag, f, 1, 0, 1, nil, nil, l[1], l[2])
				made = true
			end
			if e then
				own = own + e.own
				HudMesh.paint(ox, oy, ux, unit, setBlend, e)
			else -- no meshes any more
				partPolys(ox, oy, unit, seq, ag, f, 1, 0, 1, nil, nil, l[1], l[2])
			end
		end
	end
	if made and own * HudSeq.length(d, seq, ag) > BIG then
		big[o] = big[o] or {}
		big[o][ag] = true
	end
	return L.an
end

-- one step of a sequence of added light as KH2's PC version shows it (D-BOSS-475, D-BOSS-503), on the screen's own numbers: the strength counts once, of a sprite that
-- scrolls (the white of the room change) twice, along a corner's run too; rows.once: the PS2's sum, once for all (D-BOSS-568). rows = the picture's `light` (builder/hud/scopepic.py light): the sheet holds its colours already, a layer for each pair of them; nil: one layer. A sprite that scrolls
-- comes round within its own rectangle (EXE). For few large pictures: nothing is kept. Without meshes: as part
local CORNER -- a Vector, used again: the engine copies it
local RUN = 16 -- pieces of a quad whose corners differ (ours)
local cuts = {} -- where a quad is cut, 0 to 1
function HudDraw.light(seq, ag, f, ox, oy, unit, rows)
	local d, mat = KH2Sora.HudBake(seq)
	if not mat or not HudMesh.ready() then return HudDraw.part(seq, ag, f, ox, oy, unit) end
	local sh, ux = d.sheets[d.seqs[seq].sheet], HudDraw.ux or unit
	local sc = sh.scale or 1
	local own = Plain.get(seq, mat)
	setBlend(1)
	render.SetMaterial(own)
	for _, q in ipairs((HudSeq.quads(d, seq, ag, f))) do
		local s = HudData.sprite(d, seq, q.sprite)
		local own = rows and rows.at[q.tint % 0x1000000]
		local layer = rows and (own and own[s[7] % 0x1000000]) or 0
		local x, y, l, r = q.x, q.y, HudSeq.strength(s[7]), HudSeq.strength(s[8]) -- TL TR BL BR
		local ta, runs = q.ta, (s[5] or 0) ~= 0
		local twice = runs and not (rows and rows.once)
		local left = runs and math.floor(s[1]) or s[1] -- (the disc's are read half a pixel inside)
		local wide, period, first, edge = (runs and math.ceil(s[3]) or s[3]) - left, nil, 0, 0.5 / sc
		if runs then period = wide + 1; first = s[5] * q.steps * (sh.ps2w or sh.tw / sc) % period end
		local n = 0
		local function cut(t) n = n + 1; cuts[n] = t end
		for i = 0, l == r and 1 or RUN do cut(i / (l == r and 1 or RUN)) end
		if period then
			for k = 0, 2 do
				local t = (k * period + edge - first) / wide
				if t > 0 and t < 1 then cut(t) end
			end
			for i = n + 1, #cuts do cuts[i] = nil end
			table.sort(cuts)
		end
		mesh.Begin(MATERIAL_QUADS, n - 1)
		local back
		local function corner(top, t)
			local i = top and 1 or 3
			local a = l + (r - l) * t
			local u = left + first + wide * t - back
			CORNER = CORNER or Vector(0, 0, 0)
			CORNER.x, CORNER.y = ox + (x[i] + (x[i + 1] - x[i]) * t) * ux, oy + (y[i] + (y[i + 1] - y[i]) * t) * unit
			mesh.Position(CORNER)
			mesh.TexCoord(0, u * sc / sh.tw, ((top and q.v0 or q.v1) + layer * (sh.ps2h or 0)) * sc / sh.th)
			mesh.Color(255, 255, 255, byte(twice and a * a * ta * ta or a * ta))
			mesh.AdvanceVertex()
		end
		for i = 1, n - 1 do
			local t0, t1 = cuts[i], cuts[i + 1]
			back = period and math.floor((first + wide * (t0 + t1) / 2 - edge) / period) * period or 0
			corner(true, t0) corner(true, t1) corner(false, t1) corner(false, t0)
		end
		mesh.End()
	end
	setBlend(0)
end

-- ---------------------------------------------------------------- HP gauge
local AG = Params.hudHpAg.value[1]
local WHITE = { 1, 1, 1, 1 }
local ghost = HpGauge.ghost_new()
local frameSt = HudSeq.new(AG.frame)
local FACE_AG = Params.hudFaceAg.value[1]
local faceSt = HudSeq.new(FACE_AG.normal)
local lastHp, lastMax, lowOn = nil, nil, false
local lastBurnt = 0 -- (floorTook)
local gauge = {} -- HpGauge.layout out table
local mFace, mBack, mBackBar, mCap = {}, {}, {}, {} -- display-list memos (the back's ring and bar have their own colours)
local mGhost, mGhostBar, mFill = {}, {}, {}

local curH, capSprite = 0, nil -- the length (KH2 HP) the part functions cut to
local function ringFn(p, pool, pt)
	if pt[5] == capSprite then return p end -- the back's own little cap below 9 o'clock
	return HudClip.ring_part(p, HpGauge.span(curH), pool)
end
local function barFn(p) -- the bar pieces are one texel column stretched: move their far end (p is a fresh spritePoly)
	local len = HpGauge.bar(curH)
	if len <= 0 then return nil end
	for _, v in ipairs(p) do if v.x < 0 then v.x = -len end end
	return p
end
local function capFn(p) -- drawn for 9 o'clock: turned to the ring's end, then moved along the bar
	local a, len = HpGauge.span(curH), HpGauge.bar(curH)
	local c, s = math.cos(a), math.sin(a)
	for _, v in ipairs(p) do v.x, v.y = v.x * c - v.y * s - len, v.x * s + v.y * c end
	return p
end

-- memo m's list = sprite group sg through fn at length h
local function piece(m, d, sg, fn, h)
	if stale(m, d, sg, h) then
		local L, pool = begin(m)
		curH = h
		if h > 0 then sgAdd(L, sg, fn, pool) end
	end
	return m.L
end

-- Whose portrait: Roxas' own while he plays as Roxas (he has no forms in KH2), in a Drive form that form's (D-HUD-64: KH2 reads the
-- face of the leader's body anew when that is another one, EXE), else Sora's. It changes in the same picture as
-- the plate and its burst (PUBLIC SN 54.6 s, back 81.4 s): FormTotal, as DriveGauge.view. The step's own form (KS_form) can be ahead of that
local faceName, worn = "face", nil -- worn = the last form seen under the form gauge
local faceFrom = nil -- the costume it was from
local function has(name) return Hud.costume and Hud.costume.mats[name] or Hud.mats[name] end
local function faceBake(d, name) return Hud.costume and Hud.costume.mats[name] and Hud.costume.data or d end
local function facePick(d, me)
	if Hud.mats.face_roxas and d.sheets.face_roxas and KH2Sora.CharacterOf and KH2Sora.CharacterOf(me) == "roxas" then return "face_roxas" end
	if not (me.GetFormTotal and me:GetFormTotal() > 0) then
		worn = nil
		return "face"
	end
	local n = me.GetKS_form and FORM_FACE[me:GetKS_form()]
	worn = n or worn
	return worn and has(worn) and worn or "face"
end
local function buildFace(d, name)
	local L = { n = 0 }
	local face, fsh = Hud.mats[name], d.sheets[name]
	if face and fsh then
		local fw, fh = fsh.w / fsh.scale, fsh.h / fsh.scale -- whole image (sheet px / scale: HudDraw.poly multiplies back)
		local h = FACE_SIZE / 2
		listAdd(L, face, fsh, { { x = -h, y = FACE_DY - h, u = 0, v = 0 }, { x = h, y = FACE_DY - h, u = fw, v = 0 },
			{ x = h, y = FACE_DY + h, u = fw, v = fh }, { x = -h, y = FACE_DY + h, u = 0, v = fh } }, WHITE, 0)
	end
	return L
end

-- The frame group (disc + rim, ag 137 / low 132) at its frame (placed in KH2's whole frame: its origin is the screen's), under
-- the HP gauge. KH2's order (player report 2026-12-21; EXE makes the elements in this order, one priority draws
-- in that order, EXE): the frame (+0x1D40), the HP gauge's pieces (EXE), then the face (+0x50, EXE)
-- over all of them; the MP bar and the Drive plate are made after it.
local function drawFrame(d, hpP, ox, oy, unit)
	local quads = HudSeq.quads(d, SEQ, frameSt.ag, HudSeq.frame(d, SEQ, frameSt))
	local sheet = HudData.sheet(d, SEQ)
	local x, y = ox - hpP.x * (HudDraw.ux or unit), oy - hpP.y * unit
	for i = 1, #quads do
		local qi = quadInfo(quads[i])
		polyTint(Hud.mats.gauge, sheet, qi.poly, x, y, unit, qi.col, WHITE, quads[i].blend)
	end
end

local function drawShop(ox, oy, unit, L) listDraw(L, ox, oy, unit) end
-- the player's own picture of him in this state (cl_ownface.lua, D-HUD-67) | nil. Whose: also when this build has no such face
local STATE = { [FACE_AG.normal] = "normal", [FACE_AG.hurt] = "hurt", [FACE_AG.low] = "low", [FACE_AG.ko] = "beaten" }
local function ownFace()
	if not KH2Sora.OwnFace then return nil end
	local roxas = KH2Sora.CharacterOf and KH2Sora.CharacterOf(LocalPlayer()) == "roxas"
	return KH2Sora.OwnFace(roxas and "roxas" or worn and worn:sub(6) or "sora", STATE[faceSt.ag] or "normal")
end
-- the face (Sora's, or Roxas' while he plays as Roxas), over the frame and the HP gauge
local function drawFace(d, ox, oy, unit)
	local name = faceName
	d = faceBake(d, name)
	local own = ownFace()
	if own then -- in the colour KH2 gives the face now (red at low HP and at a hit)
		local q = d.seqs[name] and HudSeq.quads(d, name, faceSt.ag, HudSeq.frame(d, name, faceSt))[1]
		return polyTint(own.mat, own.sheet, own.poly, ox, oy, unit, q and quadInfo(q).col or WHITE, WHITE, 0)
	end
	if d.seqs[name] then -- KH2's own face, its sequence anchored at the orb
		HudDraw.seq(name, faceSt.ag, HudSeq.frame(d, name, faceSt), ox, oy, unit, 1)
		return
	end
	if stale(mFace, d, name, nil) then mFace.L = buildFace(d, name) end
	HudDraw.keep(mFace.L, 1, 1, ox, oy, unit, drawShop)
end

-- the face's group (KH2's own face): a hit plays ag hurt once (EXE: KH2 starts it with the frame's hit flash,
-- EXE - EXE; ours on any HP loss = GUESS-light), then the state's: beaten by a boss (KO), low HP or normal. A change of state sets the
-- state's group at once, also during the hurt face (EXE); in the same frame as a hit the state wins
-- (GUESS: KH2's order of the two calls not traced). No sequence to play (the shop portrait shows) = the hurt face is over.
local faceWant = FACE_AG.normal
local function faceState(d, low, hit, dt, ko)
	local want = ko and FACE_AG.ko or low and FACE_AG.low or FACE_AG.normal
	local name = facePick(d, LocalPlayer())
	d = faceBake(d, name)
	if name ~= faceName or Hud.costume ~= faceFrom then -- another body's face: made in the state's group (EXE), also during the hurt face
		faceName, faceWant, faceFrom = name, want, Hud.costume
		HudSeq.restart(faceSt, want)
	end
	if hit then HudSeq.restart(faceSt, FACE_AG.hurt) end
	HudSeq.advance(faceSt, dt)
	if want ~= faceWant then
		faceWant = want
		HudSeq.restart(faceSt, want)
		return
	end
	if faceSt.ag == FACE_AG.hurt then
		if d.seqs[name] then HudSeq.frame(d, name, faceSt) else faceSt.done = true end -- frame() sets done at its end
		if not faceSt.done then return end
	end
	if faceSt.ag ~= want then HudSeq.restart(faceSt, want) end
end

-- the face's anim group now (tests / debug)
function KH2Sora.HudFaceAg() return faceSt.ag end

local function danger(on)
	local S = KH2Sora.Sound
	if not (S and S.loop_ui) then return end
	if on then S.loop_ui("danger") else S.stop_ui("danger") end
end

local RESTS = 30 -- pictures without a change before the Drive fill's cut is kept as meshes (ours)
local gNow, glNow, gfNow -- this frame's gauge, for the three layers below
local underKept, greenKept = {}, {} -- owner tables of their meshes
local drawBack, drawGhost, drawGreen -- below
local function drawUnder(ox, oy, unit) -- (HudDraw.keep's fn)
	drawFrame(Hud.data, HudData.piece(Hud.data, "hp"), ox, oy, unit)
	drawBack(ox, oy, unit)
end
-- the health a boss's burning floor has taken since the last picture (NetworkVar Burnt, core/netvars.lua): no hit in KH2, so no hurt face (FOOTAGE)
local function floorTook(me)
	local x = me.GetBurnt and me:GetBurnt().x or 0
	local n = (x - lastBurnt) % 4096
	lastBurnt = x
	return n
end
local function drawHp(me, ox, oy, unit, dt)
	local d = Hud.data
	local ko = KH2Sora.DownT0 ~= nil and KH2Sora.DownT0(me) > 0
	local hp, max = ko and 0 or me:Health(), me:GetMaxHealth() -- (beaten by a boss: KH2's 0)
	local g = HpGauge.layout(hp, max, cvHpScale and cvHpScale:GetFloat() or 5, gauge)
	local gl, gf = HpGauge.ghost_step(ghost, g.fill, g.back, dt * 60)
	local took = floorTook(me)
	local hit = lastHp ~= nil and lastHp - hp > took
	if hp ~= lastHp or max ~= lastMax then
		lastHp, lastMax = hp, max
		dbg("HUD hp=%d/%d kh2=%g back=%.1f/%.1f fill=%.1f/%.1f", hp, max, g.kh2max, math.deg(HpGauge.span(g.back)),
			HpGauge.bar(g.back), math.deg(HpGauge.span(g.fill)), HpGauge.bar(g.fill))
	end
	HudSeq.advance(frameSt, dt)
	if g.low ~= lowOn then
		lowOn = g.low
		HudSeq.restart(frameSt, g.low and AG.frame_low or AG.frame)
		if g.low then dbg("HUD low on hp=%d", hp) else dbg("HUD low off") end
		if not g.low then danger(false) end
	end
	if g.low then danger(true) end
	faceState(d, g.low, hit, dt, ko) -- (ko: red, his eyes shut, to the white: PUBLIC DC 91.5, 232.4, 380.7 s; the frame goes calm)
	-- three layers, in KH2's order: the frame with the black back (low HP: its 41 steps, whatever HP is), the red ghost, the green. The first and
	-- the last are kept as meshes; only the ghost is another picture every frame
	gNow, glNow, gfNow = g, gl, gf
	if clamped() then
		local own = HudDraw.batch(true)
		drawUnder(ox, oy, unit); drawGhost(ox, oy, unit); drawGreen(ox, oy, unit)
		if own then HudDraw.batch(false) end
	else
		local f = HudSeq.frame(d, SEQ, frameSt)
		if not g.low and HudSeq.still(d, SEQ, frameSt.ag) then f = 0 end
		HudDraw.keep(underKept, g.back, frameSt.ag * STEPS + f, ox, oy, unit, drawUnder)
		if gl then
			local own = HudDraw.batch(true)
			drawGhost(ox, oy, unit)
			if own then HudDraw.batch(false) end
		end
		if g.fill > 0 then HudDraw.keep(greenKept, 1, g.fill, ox, oy, unit, drawGreen) end
	end
	drawFace(d, ox, oy, unit)
end

-- the black back with its cap, the ghost, the green (black < ghost < green as KH2, EXE; KH2 makes the cap
-- last, over the green: ours under it, not changed here, GUESS which shows)
drawBack = function(ox, oy, unit)
	local d, g = Hud.data, gNow
	if g.back <= 0 then return end
	local hpP = HudData.piece(d, "hp")
	local ringSg = hpP.ring_sg -- {91 black ring, 92 black bar, 93 green ring, 94 green bar}
	capSprite = hpP.cap_sprite
	local tr, tb = WHITE, WHITE
	if g.low then
		local f = HudSeq.frame(d, SEQ, frameSt) -- the three low loops are 41 GFR long and start together
		tr, tb = HudSeq.tint(d, SEQ, AG.back, f) or WHITE, HudSeq.tint(d, SEQ, AG.back_bar, f) or WHITE
	end
	listTint(piece(mBack, d, ringSg[1], ringFn, g.back), ox, oy, unit, tr)
	listTint(piece(mBackBar, d, ringSg[2], barFn, g.back), ox, oy, unit, tb)
	local cap = HudData.anims(d, SEQ, AG.cap)
	if cap and cap[1] then listDraw(piece(mCap, d, cap[1][2], capFn, g.back), ox, oy, unit) end -- [2] = its sprite group
end

drawGhost = function(ox, oy, unit)
	local d, gl = Hud.data, glNow
	if not gl or gNow.back <= 0 then return end
	local hpP = HudData.piece(d, "hp")
	local ghostSg, f = hpP.ghost_sg, math.floor(gfNow) -- {95, 96}
	capSprite = hpP.cap_sprite
	local tr, tb = HudSeq.tint(d, SEQ, AG.ghost, f), HudSeq.tint(d, SEQ, AG.ghost_bar, f)
	if tr then listTint(piece(mGhost, d, ghostSg[1], ringFn, gl), ox, oy, unit, tr) end
	if tb then listTint(piece(mGhostBar, d, ghostSg[2], barFn, gl), ox, oy, unit, tb) end
	if not tr and not tb then HpGauge.ghost_end(ghost) end
end

drawGreen = function(ox, oy, unit)
	local d, g = Hud.data, gNow
	if g.back <= 0 then return end
	local hpP = HudData.piece(d, "hp")
	capSprite = hpP.cap_sprite
	if stale(mFill, d, g.fill, nil) then
		local L, pool = begin(mFill)
		curH = g.fill
		if curH > 0 then
			sgAdd(L, hpP.ring_sg[3], ringFn, pool)
			sgAdd(L, hpP.ring_sg[4], barFn, pool)
		end
	end
	listDraw(mFill.L, ox, oy, unit)
end

-- ---------------------------------------------------------------- Drive plate
local dst = {} -- DriveGauge.track state
local dview, dev = {}, {} -- DriveGauge.view / track out tables
local plate, digit, fill, barup, full = nil, nil, nil, nil, nil
local lastPts, lastBars, lastForm, lastFill = nil, nil, nil, nil
-- KH2's form gauge (D-HUD-6): the plate's other groups while in a form, when the bake has them
local FORM = Params.hudFormAg.value[1]
local FORM_ART = { FORM.intro, FORM.idle, FORM.fill, FORM.enter, FORM.leave }
for i = 0, 9 do FORM_ART[#FORM_ART + 1] = FORM.digit0 + i end
local formArtOf, formArt = nil, false -- the bake the art was looked up in
local enter, leave = nil, nil -- the bursts on entering / leaving a form

local function hasFormArt(d)
	if d ~= formArtOf then
		local why
		formArtOf = d
		formArt, why = HudData.has(d, SEQ, FORM_ART)
		if not formArt then KH2Sora.Log("HUD form gauge: no art in the hud bake (%s), the Drive plate stands in", why) end
	end
	return formArt
end

local function driveReset()
	DriveGauge.reset(dst)
	plate, digit, fill, barup, full, enter, leave = nil, nil, nil, nil, nil, nil, nil
	lastPts, lastBars, lastForm, lastFill = nil, nil, nil, nil
end

local fillP, fillAng = nil, 0
local function fillClip(p, pool)
	return HudClip.outside_rect(p, fillP.mask_dx, fillP.mask_dy, fillAng, -fillP.mask_w, 0, -fillP.mask_h, 0, pool)
end

-- the fill at rest is kept as meshes; while it moves (every blow, a form's countdown) it is gathered: a new mesh each time would cost more
local fillKept, fillLast, fillRest = {}, nil, 0

-- a band of the fill (TL TR BR BL) left of the mask: the cut leaves it whole, and all bands left of it (the mask turns by less than a quarter)
local function fillWhole(p)
	local c, s = math.cos(fillAng), math.sin(fillAng)
	local k = fillP.mask_w - (c * fillP.mask_dx + s * fillP.mask_dy)
	for i = 1, 4 do if c * p[i].x + s * p[i].y + k > 0 then return false end end
	return true
end

-- a burst: once, then nil
local function drawOnce(d, s, x, y, unit, dt, alpha)
	local f = HudSeq.frame(d, SEQ, s)
	if s.done then return nil end
	HudDraw.part(SEQ, s.ag, f, x, y, unit, 1, 0, alpha)
	HudSeq.advance(s, dt)
	return s
end

local function drawDrive(me, ox, oy, unit, dt, cut) -- cut: its coming in ends now (HudAnew)
	if not (cvDrive and cvDrive:GetBool()) or not me.GetDrivePts then
		driveReset()
		return
	end
	local d = Hud.data
	local P = HudData.piece(d, "drive")
	local maxBars = cvDriveMax and cvDriveMax:GetInt() or 9
	local pts, left, total = me:GetDrivePts(), me:GetFormLeft(), me:GetFormTotal()
	local art = hasFormArt(d)
	local v = DriveGauge.view(pts, maxBars, left, total, dview, P.rad_per_point, art)
	local ev = DriveGauge.track(dst, v, dev)
	local fg = art and v.form -- KH2's form gauge shows
	local idle = fg and FORM.idle or KH2Sora.HudMP and KH2Sora.HudMP.plate(v.form) or P.ag_idle -- MP Charge has its own (mpbar work)
	if ev.intro then
		plate = HudSeq.new(fg and FORM.intro or P.ag_intro)
		fill, full = HudSeq.new(fg and FORM.fill or P.ag_fill), HudSeq.new(P.ag_full)
	end
	if ev.mode then
		plate, barup, full = HudSeq.new(idle), nil, HudSeq.new(P.ag_full)
		if art then
			fill = HudSeq.new(fg and FORM.fill or P.ag_fill)
			if fg then enter = HudSeq.new(FORM.enter, true) else leave = HudSeq.new(FORM.leave, true) end
		end
	end
	if ev.intro or ev.digit then digit = HudSeq.new((fg and FORM.digit0 or P.ag_digit0) + v.bars) end
	if ev.barup then
		barup = HudSeq.new(P.ag_barup, true)
	end
	if ev.full_on then full = HudSeq.new(P.ag_full) end
	if (ev.bar_sound or ev.full_sound) and KH2Sora.Sound and KH2Sora.Sound.play_ui then
		KH2Sora.Sound.play_ui(ev.full_sound and "drive_full" or "drive_bar")
	end
	local fp = math.floor(v.fill_pts + 0.5)
	local any = DriveGauge.any(ev)
	if any or pts ~= lastPts or v.bars ~= lastBars or v.form ~= lastForm or fp ~= lastFill then
		lastPts, lastBars, lastForm, lastFill = pts, v.bars, v.form, fp
		if cvDebug and cvDebug:GetBool() then
			dbg("HUD drive pts=%d bars=%d form=%d fill=%.0f ev=%s", pts, v.bars, v.form and 1 or 0, v.fill_pts,
				any and DriveGauge.evstr(ev) or "-")
		end
	end
	HudSeq.advance(plate, dt); HudSeq.advance(digit, dt); HudSeq.advance(fill, dt); HudSeq.advance(full, dt)
	if barup then HudSeq.advance(barup, dt) end
	-- the plate: intro once, then idle
	local pf = HudSeq.frame(d, SEQ, plate)
	if plate.ag ~= idle and (cut or plate.done or (plate.ag ~= P.ag_intro and plate.ag ~= FORM.intro)) then
		HudSeq.restart(plate, idle)
		pf = HudSeq.frame(d, SEQ, plate)
	end
	local part = HudDraw.part -- KH2's orange and cream are over 1.0: in added passes, side to side in bands
	local an = part(SEQ, plate.ag, pf, ox, oy, unit)
	if not an then return end
	local ux = HudDraw.ux or unit
	local ax, ay, alpha = ox + an.x * ux, oy + an.y * unit, math.min(1, an.c[4])
	-- the fill, cut by the SECTOR_MASK around anchor + (mask_dx, mask_dy)
	fillP, fillAng = P, v.angle
	if v.angle ~= fillLast then fillLast, fillRest = v.angle, 0 else fillRest = fillRest + 1 end
	part(SEQ, fill.ag, HudSeq.frame(d, SEQ, fill), ax, ay, unit, 1, 0, alpha, fillClip, fillRest > RESTS and fillKept or nil, v.angle, fillWhole)
	part(SEQ, digit.ag, HudSeq.frame(d, SEQ, digit), ax + P.digit_dx * ux, ay + P.digit_dy * unit, unit, 1, 0, alpha)
	if barup then
		local f = HudSeq.frame(d, SEQ, barup)
		if barup.done then barup = nil else part(SEQ, P.ag_barup, f, ax, ay, unit, 1, 0, alpha) end
	end
	if v.full then part(SEQ, P.ag_full, HudSeq.frame(d, SEQ, full), ax, ay, unit, 1, 0, alpha) end
	if leave then leave = drawOnce(d, leave, ax, ay, unit, dt, alpha) end
	if enter then enter = drawOnce(d, enter, ox, oy, unit, dt, 1) end
end

-- ---------------------------------------------------------------- hooks
local wasOn = false

local function resetAll()
	HpGauge.ghost_reset(ghost)
	lastHp, lastMax, lowOn = nil, nil, false
	HudSeq.restart(frameSt, AG.frame)
	HudSeq.restart(faceSt, FACE_AG.normal)
	faceWant, faceName, worn = FACE_AG.normal, "face", nil
	danger(false)
	HudMesh.drop()
	mFace.ok, mBack.ok, mBackBar.ok, mCap.ok = false, false, false, false -- lists / pools kept
	mGhost.ok, mGhostBar.ok, mFill.ok = false, false, false
	driveReset()
	if KH2Sora.HudMP then KH2Sora.HudMP.reset() end
end

-- Built ahead: a step's meshes are made when it is first drawn, and a step of the burst at a Drive is 3 to 5 ms (live probe 2026-12-22), just when the
-- fight is busiest. So those of the Drive's and the form's gauge, of the form's burning last digits and of the enemy's red ghost are made before, in
-- small pieces: its polygons in one, then each of its meshes. A Think that took c ms with them is followed by c / WARM_MS without any. What is there
-- already costs nothing; after a drop (another screen size ..) it begins again
local WARM_MS, WARM_LOOK = 0.3, 32 -- ms a picture on average / pieces and steps looked at in one Think (ours)
local clock = SysTime or function() return 0 end
local warm, warmAt, warmWait, warmOf = nil, 1, 0, nil
local function warmList(d)
	local out, P, E = {}, HudData.piece(d, "drive"), Params.hudEnemyAg.value[1]
	local function add(ag)
		if type(ag) ~= "number" then return end
		local n = HudSeq.length(d, SEQ, ag)
		if n < 1 or n > LONG then return end
		if HudSeq.still(d, SEQ, ag) then n = 1 end
		for f = 0, n - 1 do if HudSeq.first(d, SEQ, ag, f) == f then out[#out + 1] = ag * STEPS + f end end
	end
	if cvDrive and cvDrive:GetBool() and P then
		local art = hasFormArt(d)
		if art then add(FORM.enter); add(FORM.fill); add(FORM.idle) end
		add(P.ag_barup); add(P.ag_full); add(P.ag_fill)
		if art then add(FORM.leave); add(FORM.digit0); add(FORM.digit0 + 1); add(FORM.digit0 + 2) end
	end
	add(E.ghost); add(E.pip_lost)
	return out
end
local function warmPiece(d) -- -> false: all is there
	local made = HudMesh.made
	if not HudMesh.piece() or HudMesh.made ~= made then return true end -- (its last mesh: the next step's polygons are a piece of their own, after a look at the clock)
	local key = warm[warmAt]
	if not key then return false end
	warmAt = warmAt + 1
	local ag, f = math.floor(key / STEPS), key % STEPS
	local o = d.seqs[SEQ]
	if keepable(d, SEQ, ag, f, 1) and not HudMesh.find(o, 1, key) then
		HudMesh.aside(o, 1, key, gather(false, partPolys, SEQ, ag, f, 1, 0, 1))
	end
	return true
end
local function warmUp()
	if HudMesh.on or not HudMesh.ready() or clamped() then return end
	local d = Hud.data
	local driveOn = cvDrive ~= nil and cvDrive:GetBool()
	if not warm or warmOf ~= HudMesh.drops or warm.of ~= d or warm.drive ~= driveOn then
		warm, warmAt, warmWait, warmOf = warmList(d), 1, 0, HudMesh.drops
		warm.of, warm.drive = d, driveOn
	end
	if warmWait > 0 then warmWait = warmWait - 1 return end
	local t, ms = clock(), 0
	for _ = 1, WARM_LOOK do
		if not warmPiece(d) then break end
		ms = (clock() - t) * 1000
		if ms >= WARM_MS then break end
	end
	warmWait = math.floor(ms / WARM_MS)
end

hook.Add("Think", "kh2sora_hud", function()
	local on = KH2Sora.HudOn()
	if on and wasOn then warmUp() end
	if on == wasOn then return end
	wasOn = on
	resetAll()
	if on then dbg("HUD on hide=%s", HudHide.list()) else dbg("HUD off") end
end)

hook.Add("HUDShouldDraw", "kh2sora_hud", function(name)
	if HudHide.NAMES[name] and KH2Sora.HudOn() then return false end
end)

hook.Add("OnScreenSizeChanged", "kh2sora_hud", HudMesh.drop) -- the screen was made anew: so are the meshes
hook.Add("ShutDown", "kh2sora_hud", HudMesh.drop)

-- KH2Sora.HudAnew()   KH2 makes its HUD anew after a fight's start scene (cl_boss.lua): the HP gauge comes in from the right by its own group (ag 136, EXE; DATA es0field
-- 'gaug': 51 GFR, 200 units out, a little too far, back), the MP bar and the Drive plate hang on it and follow by theirs (116 from GFR 30, 21 from 70), the command menu builds up
-- (cl_cmenu.lua). One rule cuts all of that short, in one picture (EXE, asked by the menu EXE, the gauges EXE): not in the first
-- picture, he has control and a button goes down (its press, not that it is held; the stick is none), or a command is offered, or another page than the top one is open
--   KH2Sora.HudComes() -> bool   it waits for a press (cl_input.lua looks for one only then)
--   KH2Sora.HudPress()           a button went down
--   KH2Sora.HudCut([page]) -> bool   all stands from this picture on; page = the menu's page is not the top one
local COME = 136
local coming = nil -- nil: nothing comes | 0: made, not one picture yet | 1: on its way | 2: cut
local anew = nil -- GFR of the gauge's way | nil: it stands
function KH2Sora.HudAnew()
	coming = 0
	anew = HudData.has(Hud.data, SEQ, { COME, AG.frame }) and 0 or nil -- (a build without it: it stands at once)
	driveReset()
	if KH2Sora.HudMP then KH2Sora.HudMP.reset() end
	if KH2Sora.CMenuAnew then KH2Sora.CMenuAnew() end
end
function KH2Sora.HudComes() return coming == 1 end
function KH2Sora.HudPress()
	if coming ~= 1 or KH2Sora.BossNoControl and KH2Sora.BossNoControl() or KH2Sora.BossIntroHolds and KH2Sora.BossIntroHolds() then return end
	coming = 2
end
function KH2Sora.HudCut(page)
	if coming == 1 and (page or KH2Sora.ShortcutHeld and KH2Sora.ShortcutHeld() or KH2Sora.ReactionSlot and KH2Sora.ReactionSlot.top()) then coming = 2 end
	return coming == nil or coming == 2
end
local function comeAt(f)
	local _, a = HudSeq.quads(Hud.data, SEQ, COME, f)
	return a and a.x or 0
end
-- how far right of its place the gauge is, in units; then dt on
local function comeX(dt)
	local n = HudSeq.length(Hud.data, SEQ, COME) - 1
	if anew >= n then anew = nil return 0 end
	local f = math.floor(anew)
	local x = comeAt(f)
	x = x + (comeAt(math.min(f + 1, n)) - x) * (anew - f) - comeAt(n) -- (between two of KH2's pictures: on the line)
	anew = anew + dt * 60
	return x
end

local layoutW, layoutH, layout = nil, nil, nil -- HudLayout.frame per screen size
hook.Add("HUDPaint", "kh2sora_hud", function()
	HudDraw.shade = nil -- (left over if the reaction slot's drawing broke)
	if not KH2Sora.HudOn() or KH2Sora.AbilMenuOpen and KH2Sora.AbilMenuOpen() then return end -- HUD H4: the page replaces it
	local me = LocalPlayer()
	local w, h = ScrW(), ScrH()
	if w ~= layoutW or h ~= layoutH then layoutW, layoutH, layout = w, h, HudLayout.frame(w, h) end -- the meshes fit any size
	local ax, ay = HudData.anchor(Hud.data, "orb")
	local ox, oy = HudLayout.px(layout, ax, ay, "right")
	local dt = FrameTime()
	local cut = false
	if coming then
		cut = KH2Sora.HudCut()
		if cut then coming, anew = nil, nil elseif coming == 0 then coming = 1 end
		if anew then ox = ox + comeX(dt) * layout.ux end
	end
	local MP = KH2Sora.HudMP -- cl_hudmp.lua: KH2's MP bar
	HudDraw.ux = layout.ux
	drawHp(me, ox, oy, layout.unit, dt)
	if MP then MP.draw(me, ox, oy, layout.unit, dt, cut) end
	drawDrive(me, ox, oy, layout.unit, dt, cut)
	if MP then MP.sparks(me, ox, oy, layout.unit, dt) end
	HudDraw.ux = nil
end)
