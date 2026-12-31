-- KH2 sound playback, client (sound plan Task 5). Every client plays the motion sounds of every Sora it draws, from
-- its own build's clips (spec: client-side triggers; no net traffic, the server plays nothing for motion triggers).
--   - One Think loop over the players that are Sora, drawn (not dormant) and anim-active: KH2Sora.Anim(ply) gives the
--     motion (pick.base) and frame (pick.frame, GFR from the motion start); core/sndtrig.lua says which trigger rows of
--     gen/sounds.lua that frame crossed. Instance key: KS_swing in the swing modes (+1 per swing start, also a chained
--     one), else KS_mseq (core/loco.lua Loco.next_seq: +1 per mode start, a restart of the same mode included; fix
--     wave M5). Anim nil (dead, respawn, the anim toggled) pauses the triggers: the next pick is a resume, no burst (M4).
--   - Steps: SndTrig.step_index (KH2's shared per-actor step counter, EXE). Voices: core/sndvoice.lua
--     (weighted pick + priority override, EXE), played on CHAN_VOICE: a new bark on the same
--     entity and channel cuts the old one (Source channel rule, R§4.3), so a priority win replaces the playing bark.
--     kh2sora_snd_voice 0 = no voices. The final file of a key: core/sndvariant.lua (PS2 takes).
--   - Stop step: Loco mode walk / run -> idle plays se705 #24 (EXE: the IDLE tick at speed <= 0; core/loco.lua
--     loco_mode() goes to idle only at speed <= 0, so the mode change is that condition).
--   - Lock-on (local player only, 2D surface.PlaySound): LockTarget nil -> ent plays lock.on (se000 #7), ent -> nil
--     plays lock.off (#8, every release: toggle, lost, death), ent -> other ent nothing (Kairi's split, GUESS-light).
--   - Channels (spec): steps / cloth / motion SEs CHAN_AUTO, the swings' whooshes CHAN_WEAPON, voices CHAN_VOICE.
--     EmitSound(file, level, 100, vol * kh2sora_snd_gain, chan); level = Params snd_level_* (GUESS 75).
--   - The table (fix wave I1): this client's own build's lua/kh2sora/gen/sounds.lua (GAME path, compiled with no
--     globals), else the one the server sent (LUA path). core/sndcheck.lua then keeps each key whose clips this client
--     has: a missing key plays nothing, the rest still plays; SEs are on when any se/ key is left (a -NoPS2Sfx build:
--     voices only, one log line). No table, or no clip at all: one log line, then silent.
--     The server sends only keys / indexes (hit se500 #n, KO voice row), never file paths.
-- Everything returns at once while kh2sora_feature_sound is 0.
-- Logs (kh2sora_debug_sound 1): "kh2sora: SND fire ply=%d motion=%s f=%d key=%s" per fired trigger (key = the played
-- key, "silent" for a silent / lower-priority voice, "off" for a voice with kh2sora_snd_voice 0),
-- "kh2sora: SND stop ply=%d key=%s", "kh2sora: SND lock on|off key=%s", "kh2sora: SND resume ply=%d gap=%.2f" (a Sora
-- back in view after more than SndTrig.RESUME_GAP: it fires nothing for the skipped frames).
-- API (HUD H1 task 6): KH2Sora.Sound.play_ui(name) -> key | nil (2D, the gen/sounds.lua ui table: see below);
--   KH2Sora.Sound.loop_ui(name) every frame / stop_ui(name) (the low HP danger sound).
-- API (Task 6): KH2Sora.Sound.play_voice(ply, row) -> key | nil; KH2Sora.Sound.play_key(ent_or_pos, key, class) -> bool;
-- KH2Sora.Sound.play_effect(pos, elem) -> key | nil (fx plan task 5: the Guard spark's own sound, recipe "effects" rows)
--   class = "step" | "swing" | "voice" | "hit" (level row + channel); a Vector plays at that position (sound.Play).
--   The Guard clang fallback (sndfix2, kh2sora_feature_guardclang): see the block at the end of this file.
-- Task 6 receiver: net kh2sora_snd from sv_sound.lua (core/sndevent.lua). Hit: sound.Play(files[hit[n]], pos,
-- snd_level_hit) (the attacker hears it too: a net message is not a suppressed host event). KO: the voice row 2 on the
-- dead Sora (at pos when his entity is dormant here). Logs (kh2sora_debug_sound 1): "kh2sora: SND hit ply=%d n=%d
-- key=%s" (ply = the attacker, key = none when the build has no se500 #n or no SEs) and "kh2sora: SND ko ply=%d key=%s".
-- PlayerFootstep (client half; the server half is in sv_sound.lua): GMod footsteps muted for an anim-active Sora.
-- Drive Forms (drive task 9, kh2sora_feature_drive 1 only): se000 #114 on a Sora at his drive start (mode drive, a new
-- KS_mseq) and #115 at his revert (KS_form -> 0), core/fxpick.lua wall_step / revert_step (no sound for a Sora first
-- seen or back from dormancy), when the build has those keys; else silent and one line "SOUND no drive sounds" (R18:
-- today's builds have neither). Debug: "kh2sora: SND drive start|revert ply=%d key=%s".
-- Fix 1: a Sora drawn in a form fires the form's own motion triggers (gen/<form>_sounds.lua, see formTable below).
KH2Sora = KH2Sora or {}
KH2Sora.Sound = KH2Sora.Sound or {}
local Sound = KH2Sora.Sound

local SndTrig = include("kh2sora/core/sndtrig.lua")
local SndVoice = include("kh2sora/core/sndvoice.lua")
local SndVariant = include("kh2sora/core/sndvariant.lua")
local SndEvent = include("kh2sora/core/sndevent.lua")
local SndCheck = include("kh2sora/core/sndcheck.lua")
local Params = include("kh2sora/core/params.lua")
local Character = include("kh2sora/core/character.lua")
local FxPick = include("kh2sora/core/fxpick.lua") -- drive task 9: the drive start / revert triggers

local cvFeature = GetConVar("kh2sora_feature_sound")
local cvDebug = GetConVar("kh2sora_debug_sound")
local cvVoice = CreateClientConVar("kh2sora_snd_voice", "1", true, false, "1 = Sora's KH2 voices play (0 = none)", 0, 1)
-- 0..1: Source clamps a sound's volume to 1, so a factor above 1 could not raise a clip (final review M1)
local cvGain = CreateClientConVar("kh2sora_snd_gain", "1", true, false, "volume factor of Sora's KH2 sounds (0..1)", 0, 1)

-- Without KS_mseq (a server running an older addon): a ModeGFR that goes back by more than this within one Mode is a
-- restart of that mode; a smaller step back is a prediction correction. GUESS.
local RESTART_DROP = 2

local CLASS = {
	step = { level = "snd_level_step", chan = CHAN_AUTO },
	swing = { level = "snd_level_swing", chan = CHAN_WEAPON },
	effect = { level = "snd_level_swing", chan = CHAN_AUTO },
	voice = { level = "snd_level_voice", chan = CHAN_VOICE },
	hit = { level = "snd_level_hit", chan = CHAN_AUTO },
}

-- ---- data: gen/sounds.lua (KH2-derived build output, git-ignored) ----
local data = nil      -- the table, once loaded and checked
local state = "unchecked" -- "unchecked" | "on" | "off"
local seOn = true
local rowsBy = setmetatable({}, { __mode = "k" }) -- table -> vtbl row n -> { pri, choices } (core/sndvoice.lua's shape)

local function usable(t)
	return type(t) == "table" and type(t.files) == "table" and type(t.motions) == "table"
end

-- this client's own build (the addon file on its GAME path, a table literal compiled with an empty environment), else
-- the server's: KH2Sora.GenLoad (sh_gen.lua, release task 1; with kh2sora_feature_ownbuild 1 only this PC's own build).
-- -> tbl | nil, src ("own" | "server"), pending
local function genTable(rel)
	local t, why, src = KH2Sora.GenLoad:read(rel or "kh2sora/gen/sounds.lua", { ownfirst = true, once = true, usable = usable })
	if why == "pending" then return nil, nil, true end
	if usable(t) then return t, src end
	return nil
end

local function check()
	if state ~= "unchecked" then return state == "on" end
	local tbl, from, pending = genTable()
	if pending then return false end -- the server's mode not known yet (a remote client's first ticks): ask again
	state = "off"
	if not tbl then
		KH2Sora.Log("SOUND off (no gen/sounds.lua; run Build-KH2 + Convert-Sora)")
		return false
	end
	local files, info = SndCheck.filter(tbl, function(p) return file.Exists("sound/" .. p, "GAME") end)
	if info.keys == 0 then
		KH2Sora.Log("SOUND off (files missing in sound/kh2sora)")
		return false
	end
	tbl.files = files
	data, state = tbl, "on"
	seOn = info.se
	if not seOn then
		KH2Sora.Log(tbl.se_present == false and "SOUND se off (PS2 build -NoPS2Sfx): voices only"
			or "SOUND se off (no se clips in sound/kh2sora): voices only")
	end
	KH2Sora.Log("SOUND on keys=%d se=%d dropped=%d takes_dropped=%d src=%s", info.keys, seOn and 1 or 0, info.dropped,
		info.takes, from)
	-- guard task 5: the Guard / Reflect play their recipe rows like every motion (slots.json guard 692 / reflect 168);
	-- the Guard without an SE row says so once per table load. The Reflect has steps only BY KH2's data: its sound is the
	-- Guard spark row sys11 (our notes), so it reports that key instead (sndfix2)
	-- (final fix M1: only with kh2sora_feature_guard 1; with 0 the Guard does not exist, so nothing is logged)
	local cvG = GetConVar("kh2sora_feature_guard")
	if cvG and cvG:GetBool() then
		if #SndCheck.motion_se(tbl, "guard") == 0 then
			KH2Sora.Log("SOUND guard: no KH2 SE in the recipe (motion=guard%s)",
				tbl.motions.guard and "" or ", not in this build: rebuild with Convert-Sora")
		end
		KH2Sora.Log("%s", include("kh2sora/core/guardclang.lua").reflect_line(tbl))
	end
	return true
end

-- gen vtbl rows hold choices as { key = , w = }; core/sndvoice.lua reads { key, w }: converted once per row
local function voiceRow(n, tbl)
	tbl = tbl or data
	local rows = rowsBy[tbl]
	if not rows then
		rows = {}
		rowsBy[tbl] = rows
	end
	local r = rows[n]
	if r ~= nil then return r or nil end
	local src = tbl.vtbl and tbl.vtbl[n]
	if type(src) ~= "table" or type(src.choices) ~= "table" then
		rows[n] = false
		return nil
	end
	r = { pri = src.pri or 0, choices = {} }
	for i, c in ipairs(src.choices) do r.choices[i] = { c.key or false, c.w or 0 } end
	rows[n] = r
	return r
end

local function dbg(fmt, ...)
	if cvDebug and cvDebug:GetBool() then KH2Sora.Log(fmt, ...) end
end

-- keyblades task 8 (kh2sora_feature_keyblades 1): the held Keyblade's own hit / whoosh / wall sounds. KH2 re-banks every bank-500
-- sound of a weapon to the weapon's bank (EXE via Kairi): key se500 #n -> this PC's gen/kbsounds.lua [bank][n]
-- { file, vol, dur, variants } (bank = HeldRow(owner).bank), clips checked as for sounds.lua, one bank at a time. nil = the
-- Kingdom Key's clip: bank 500, a cue the bank lacks (GUESS), no table / clips (one "KB fallback why=nosounds").
local Keyblades = include("kh2sora/core/keyblades.lua")
local kbRaw, kbBanks = nil, {} -- gen/kbsounds.lua | false; bank -> { [bank] = checked rows } | false
local function kbEntry(owner, key)
	if not (KH2Sora.KbOn and KH2Sora.KbOn()) or not IsValid(owner) or not KH2Sora.IsSora(owner) then return nil end
	local row = KH2Sora.HeldRow(owner)
	local bank = row and tostring(row.bank) or "500"
	if bank == tostring(Keyblades.KK.bank) then return nil end
	if kbRaw == nil then
		local t, why = KH2Sora.GenLoad:read("kh2sora/gen/kbsounds.lua", { ownfirst = true, once = true })
		if why == "pending" then return nil end
		kbRaw = type(t) == "table" and t or false
	end
	local b = kbBanks[bank]
	if b == nil then
		local rows = kbRaw and kbRaw[bank]
		local files, info = SndCheck.filter({ files = rows or {} }, function(p) return file.Exists("sound/" .. p, "GAME") end)
		b = info.keys > 0 and { [bank] = files } or false
		kbBanks[bank] = b
		if b then
			KH2Sora.Log("SOUND kb set=%s bank=%s cues=%d dropped=%d", row.set, bank, info.keys, info.dropped)
		else
			KH2Sora.KbFallback("nosounds", row.set)
		end
	end
	return b and Keyblades.snd_key(key, bank, b) or nil
end

-- plays one key on an entity (EmitSound) or at a position (sound.Play); false when not playable. owner = the Sora whose Keyblade
-- makes it (nil = never re-banked) -> true, the clip's path when it is his own Keyblade's
local function emit(target, key, class, tbl, owner)
	local kb = owner and key and kbEntry(owner, key) or nil
	local f = kb or key and (tbl or data).files[key]
	if not f then return false end
	local path = SndVariant.pick(f)
	if not path then return false end
	local c = CLASS[class] or CLASS.step
	local level = Params[c.level].value
	local vol = (f.vol or 1) * cvGain:GetFloat()
	if isvector(target) then
		sound.Play(path, target, level, 100, vol)
	elseif IsValid(target) then
		target:EmitSound(path, level, 100, vol, c.chan)
	else
		return false
	end
	return true, kb and path or nil
end

-- ---- per-Sora state ----
local per = setmetatable({}, { __mode = "k" }) -- ply -> { trig, voice, mode, gfr, inst }

local function stOf(ply)
	local s = per[ply]
	if not s then
		s = { trig = SndTrig.new(), voice = SndVoice.new(), inst = 0 }
		SndTrig.pause(s.trig) -- a Sora first seen mid-motion (joined, came into view) resumes: no burst (M4)
		per[ply] = s
	end
	return s
end

-- the voice row on ply (KH2 rule: pick, priority); key or nil. at = a Vector to play at instead of on the entity
-- (Task 6 KO on a Sora dormant here); there no CHAN_VOICE cut applies
local roxas -- his rows with this PC's clips, as a table of sounds.lua's shape (the Roxas skin)
local muffled = {} -- costume -> sounds table -> the same one with that costume's own clips over it (gen/sounds.lua costume)
local function spoken(ply, tbl)
	local look = data.costume and KH2Sora.CostumeOf and KH2Sora.CostumeOf(ply) or "none"
	local c = look ~= "none" and data.costume[look]
	if type(c) ~= "table" then return tbl end
	local by = muffled[look]
	if not by then
		by = { files = SndCheck.filter({ files = c.files or {} }, function(p) return file.Exists("sound/" .. p, "GAME") end) }
		muffled[look] = by
	end
	if not by[tbl] then
		local files = {}
		for k, f in pairs(by.files) do files[k] = f end
		by[tbl] = { vtbl = tbl.vtbl, files = setmetatable(files, { __index = tbl.files }) }
	end
	return by[tbl]
end
local function voice(ply, n, at, tbl)
	if not cvVoice:GetBool() then return nil, "off" end
	tbl = tbl or data
	local pri -- another row speaks for this one: with this one's priority (Quick Run's 0 under the roll's shout, DATA vtbl 36 / 7)
	if data.roxas_vtbl and KH2Sora.CharacterOf and KH2Sora.CharacterOf(ply) == "roxas" then
		roxas = roxas or { vtbl = data.roxas_vtbl, files = data.files }
		local own = tbl.vtbl and tbl.vtbl[n]
		local his = Character.voice_row(n, own, data.roxas_vtbl)
		if not his then return nil, "silent" end
		if his ~= n then pri = own.pri or 0 end
		n = his
		tbl = roxas
	else
		tbl = spoken(ply, tbl)
	end
	local row = voiceRow(n, tbl)
	if not row then return nil, "silent" end
	if pri then row = { pri = pri, choices = row.choices } end
	local key = SndVoice.play(stOf(ply).voice, row, tbl, CurTime())
	if not key then return nil, "silent" end
	-- CHAN_VOICE: cuts this Sora's previous bark (priority override); a key this client has no clip for plays nothing
	if not emit(at or ply, key, "voice", tbl) then return nil, "none" end
	return key
end

function Sound.play_voice(ply, row)
	if not (cvFeature and cvFeature:GetBool()) or not check() or not IsValid(ply) then return nil end
	return (voice(ply, row))
end

-- fx plan task 5: an effect's own sound (gen/sounds.lua effects[elem], the recipe "effects" rows: sys11 -> se000 #108,
-- sys12 / sys13 -> #107, DATA sounds_recipe.json) at a position, played when cl_fx.lua spawns that effect. key or nil.
-- Log (kh2sora_debug_sound 1): "kh2sora: SND effect elem=%s key=%s" (key none: the build has no such row / clip).
-- form (wisdom task 9; nil = base) = the form whose own table has the row (gen/<form>_sounds.lua effects: shot21.., qrun);
-- who (keyblades task 8) = the Sora whose Keyblade makes it (the wall clank), nil = an effect of its own
local formTable
function Sound.play_effect(pos, elem, form, who)
	if not (cvFeature and cvFeature:GetBool()) or not check() then return nil end
	local tbl = form and form ~= 0 and formTable(form) or data
	local key = seOn and type(tbl.effects) == "table" and tbl.effects[elem] or nil
	local ok, own = false, nil
	if key ~= nil then ok, own = emit(pos, key, "hit", tbl, who) end
	dbg("SND effect elem=%s key=%s", tostring(elem), ok and tostring(own or key) or "none")
	return ok and key or nil
end

-- magic task 9 (cl_magic.lua): a spell element's own sound (gen/sounds.lua `magic`, DATA the .mag PAX). spell_sound -> the GFR it waits
-- after the element starts | nil (none in this build); play_spell(entity or place, elem) -> key | nil
local function spellRow(elem)
	if not (cvFeature and cvFeature:GetBool()) or not check() or not seOn then return nil end
	return type(data.magic) == "table" and data.magic[elem] or nil
end
function Sound.spell_sound(elem)
	local r = spellRow(elem)
	return r and (r.wait or 0) or nil
end
function Sound.play_spell(target, elem)
	local r = spellRow(elem)
	local ok = r ~= nil and emit(target, r.key, "hit")
	dbg("SND spell elem=%s key=%s", tostring(elem), ok and tostring(r.key) or "none")
	return ok and r.key or nil
end

function Sound.play_key(target, key, class, owner) -- owner: the Sora whose Keyblade makes it (its own bank)
	if not (cvFeature and cvFeature:GetBool()) or not check() then return false end
	if not seOn and class ~= "voice" then return false end
	return emit(target, key, class, nil, owner)
end

-- plan 5 Task 7 (cl_bosssnd.lua). boss(name) -> this build's section gen/sounds.lua boss.<name> { se, voice, trig, len } | nil, why ("wait" =
-- the table is not read yet, "off" = no sounds at all here, "none" = a build older than his); clip(key) -> path, volume (with
-- kh2sora_snd_gain), seconds, loops | nil (no clip); weapon_key(id) -> the se500 clip of a KH2 id 500xxx whose weapon has no bank
-- (EXE: the id stays) | nil; play_step(ply, step) -> key | nil: a footstep trigger (se705 #step) at a Sora
function Sound.boss(name)
	if not (cvFeature and cvFeature:GetBool()) then return nil, "wait" end
	if not check() then return nil, state == "off" and "off" or "wait" end
	local b = type(data.boss) == "table" and data.boss[name]
	if type(b) ~= "table" or type(b.se) ~= "table" or type(b.voice) ~= "table" or type(b.trig) ~= "table" then return nil, "none" end
	return b
end
function Sound.clip(key, dice) -- dice(n) -> 1..n: which of its takes (none: any)
	if not (cvFeature and cvFeature:GetBool()) or not check() then return nil end
	local f = data.files[key]
	local path = f and f.dur ~= 0 and SndVariant.pick(f, dice) -- (0: an empty sound of the disc, one sample long: DATA se262.seb cues 0 to 3)
	if not path then return nil end
	return path, (f.vol or 1) * cvGain:GetFloat(), f.dur or 0, f.loop == true
end
function Sound.weapon_key(id)
	return data ~= nil and data.hit ~= nil and id >= 500000 and id < 501000 and data.hit[id - 500000] or nil
end
function Sound.play_step(ply, step)
	if not (cvFeature and cvFeature:GetBool()) or not check() or not seOn or not data.step then return nil end
	local key = data.step[SndTrig.step_index(stOf(ply).trig, step)]
	return key and emit(ply, key, "step") and key or nil
end

local function fire(ply, s, motion, t, tbl)
	local key, why, ok, own
	if t.kind == "voice" then
		key, why = voice(ply, t.row, nil, tbl)
	elseif not seOn then
		return
	elseif t.kind == "step" then
		key = tbl.step and tbl.step[SndTrig.step_index(s.trig, t.step, t.cycle)]
		if not emit(ply, key, "step", tbl) then why = "none" end
	elseif t.kind == "se" then
		key = t.key
		-- the swings' whooshes (se500 #35..#46 in a300..a333) on CHAN_WEAPON, every other motion SE as a step / cloth
		-- an effect's own sound (t.fx: Explosion's blast) on a free channel: KH2 plays it beside the whooshes, CHAN_WEAPON would cut one of them
		local class = t.fx and "effect" or string.match(motion, "^a%d%d%d$") and "swing" or "step"
		ok, own = emit(ply, key, class, tbl, ply)
		if not ok then why = "none" end
	else
		return
	end
	dbg("SND fire ply=%d motion=%s f=%d key=%s%s", ply:EntIndex(), motion, t.f, why and why or tostring(own or key),
		tbl ~= data and " src=form" or "")
end

-- drive task 9 fix 1: a Sora drawn in a form (pick.form, only with kh2sora_feature_drive 1) fires the form's own trigger
-- table gen/<form>_sounds.lua (same shape: Convert-Sora, recipe actor 10 for Valor; this client's own build, else the
-- server's, clips checked as for sounds.lua), read on the first form seen. Log once per form: "kh2sora: SOUND form valor
-- keys=%d se=%d dropped=%d src=own|server", or "kh2sora: SOUND form valor: no gen/valor_sounds.lua: no motion sounds in
-- the form" (then the form's motions are silent: R18, never the base rows at the form's frames; core/sndcheck.lua
-- SndCheck.form_table). Base form / feature 0: gen/sounds.lua exactly as before.
local Forms = include("kh2sora/core/forms.lua")
local formTbls = {} -- form id -> filtered table | false
function formTable(form)
	if not form or form == 0 then return data end
	if formTbls[form] == nil then
		local key = Forms.name(form) or tostring(form)
		local rel = "kh2sora/gen/" .. key .. "_sounds.lua"
		local tbl, from, pending = genTable(rel)
		if pending then return nil end
		if tbl then
			local files, info = SndCheck.filter(tbl, function(p) return file.Exists("sound/" .. p, "GAME") end)
			tbl.files = files
			formTbls[form] = tbl
			KH2Sora.Log("SOUND form %s keys=%d se=%d dropped=%d src=%s", key, info.keys, info.se and 1 or 0, info.dropped, from)
		else
			formTbls[form] = false
			KH2Sora.Log("SOUND form %s: no %s: no motion sounds in the form (run Convert-Sora)", key, rel)
		end
	end
	return (SndCheck.form_table(data, formTbls, form, Forms.name(form)))
end
function KH2Sora.Sound.form_ready(form) if cvFeature:GetBool() then formTable(form) end end -- before a boss fight (cl_fxready.lua)

local function tickPly(ply, now)
	local s = stOf(ply)
	local pick = KH2Sora.Anim(ply)
	if not pick or pick.engine then
		-- pause, not reset (final review M4): back mid-motion (respawn, anim toggle) is a resume, not a burst of every
		-- trigger so far; a motion that has just started still fires its start (core/sndtrig.lua RESUME_START)
		SndTrig.pause(s.trig)
		s.mode, s.gfr = nil, nil
		return
	end
	local mode = pick.mode
	local gfr = ply:GetModeGFR()
	-- instance: KS_swing in a swing, else KS_mseq (every mode start, restarts of the same mode included: M5); a server
	-- without it: Mode changes and ModeGFR drops
	-- aerialrec task 5: the mode start counter of the values DRAWN (pick.mseq), not the live NetworkVar: the local Sora
	-- draws one tick behind (kh2sora_feature_drawclock), so at a mode change the live KS_mseq was already new while
	-- pick.mode was still the old motion: a false restart that fired its frame-0 triggers again (a second airrecover /
	-- airflinch voice at the Fall)
	local seq = pick.mseq
	if seq == nil then seq = ply.GetKS_mseq and ply:GetKS_mseq() or nil end
	if mode ~= s.mode or (seq ~= nil and seq ~= s.seq) or (seq == nil and s.gfr and gfr < s.gfr - RESTART_DROP) then
		s.inst = s.inst + 1
	end
	s.seq = seq
	local inst = s.inst
	-- our notes: a swing's instance is s.inst from the drawn mseq above (every swing start moves KS_mseq: core/attack.lua
	-- begin), not the live KS_swing, which is one tick ahead with drawclock and refired the old swing's frame-0 triggers
	-- at a chained swing; the live KS_swing only for a server without KS_mseq
	if seq == nil and (mode == "attack" or mode == "airattack") and ply.GetKS_swing then inst = "s" .. ply:GetKS_swing() end
	-- stop step (EXE): walk / run -> idle (not across a gap: a Sora back in view was not seen stopping)
	local fresh = s.t ~= nil and now - s.t <= SndTrig.RESUME_GAP
	if s.t ~= nil and not fresh then dbg("SND resume ply=%d gap=%.2f", ply:EntIndex(), now - s.t) end
	s.t = now
	local tbl = formTable(pick.form) -- drive task 9 fix 1 (nil = the form has no table: silent)
	if seOn and fresh and (s.mode == "walk" or s.mode == "run") and mode == "idle" and tbl and tbl.step then
		local key = tbl.step[SndTrig.step_index(s.trig, 24, false)]
		local ok = emit(ply, key, "step", tbl)
		dbg("SND stop ply=%d key=%s", ply:EntIndex(), ok and tostring(key) or "none")
	end
	s.mode, s.gfr = mode, gfr
	local motion = pick.base
	local fired = SndTrig.advance(s.trig, motion, inst, pick.frame, tbl and tbl.motions[motion] or nil, now)
	for _, t in ipairs(fired) do fire(ply, s, motion, t, tbl) end
end

-- drive task 9: the drive start / revert sounds (header)
local cvDrive = GetConVar("kh2sora_feature_drive")
-- ids: Kairi sora_form.h:269-271 (research: VERIFIED there; which effect fires them GUESS)
local DRIVE_KEY = { start = "se/se000.win32.scd#114", revert = "se/se000.win32.scd#115" }
local driveMissing = false
local function driveSound(ply, what)
	local key = DRIVE_KEY[what]
	if not (seOn and data.files[key]) then
		if not driveMissing then
			driveMissing = true
			KH2Sora.Log("SOUND no drive sounds (se000 #114 / #115 not in this build): silent")
		end
		return
	end
	local ok = emit(ply, key, "step")
	dbg("SND drive %s ply=%d key=%s", what, ply:EntIndex(), ok and key or "none")
end
local function driveWatch(ply, dorm)
	local s = stOf(ply)
	local mid = ply.GetMode and ply:GetMode() or 0
	local mname = KH2Sora.AnimPick and KH2Sora.AnimPick.mode_name(mid)
	local fire, keep = FxPick.wall_step(s.dseq, ply.GetKS_mseq and ply:GetKS_mseq() or 0, mname == "drive", dorm)
	s.dseq = keep
	if fire then driveSound(ply, "start") end
	fire, keep = FxPick.revert_step(s.fseq, ply.GetKS_form and ply:GetKS_form() or 0, dorm)
	s.fseq = keep
	if fire then driveSound(ply, "revert") end
end

-- lock-on watch (local player)
local lastLock = nil

local function lockWatch()
	local me = LocalPlayer()
	if not IsValid(me) or not KH2Sora.IsSora(me) or not me.GetLockTarget then
		lastLock = nil
		return
	end
	local cur = me:GetLockTarget()
	if not IsValid(cur) then cur = nil end
	if cur == lastLock then return end
	local which = (lastLock == nil and "on") or (cur == nil and "off") or nil
	lastLock = cur
	if not which or not seOn then return end
	local key = data.lock and data.lock[which]
	local f = key and data.files[key]
	local path = f and SndVariant.pick(f)
	if path then surface.PlaySound(path) end
	dbg("SND lock %s key=%s", which, path and tostring(key) or "none")
end

-- HUD H1 task 6: a HUD sound (a recipe "system" name: cursor decide submenu cancel error danger page drive_bar
-- drive_full; gen/sounds.lua ui table), 2D on this client. Nothing when the feature is off, the build has no ui row /
-- clip or no SE clips. Log (kh2sora_debug_sound 1): "SND ui %s key=%s". Returns the key played or nil.
local function uiClip(name) -- key, path | nil
	if not (cvFeature and cvFeature:GetBool()) or not check() or not seOn then return nil end
	local key = type(data.ui) == "table" and data.ui[name] or nil
	local f = key and data.files[key]
	local path = f and SndVariant.pick(f)
	if path then return key, path end
	return nil
end

function Sound.play_ui(name)
	local key, path = uiClip(name)
	if path then surface.PlaySound(path) end
	if cvFeature and cvFeature:GetBool() then dbg("SND ui %s key=%s", tostring(name), key or "none") end
	return key
end

-- hud2: a ui sound that goes on until stopped (danger: DATA se000 #9 is flagged looping, mine_sounds.py LOOP_ONLY_SYSTEM;
-- KH2 stops it at EXE). Call loop_ui every frame while it should sound: the clip starts again when it is over.
-- Logs (kh2sora_debug_sound 1): "SND ui loop %s key=%s", "SND ui stop %s why=%s playing=%s left=%d"
-- (is that sound still on after the stop, how many ui loops still run). A loop that logged its start logs its stop too: on a
-- disconnect GMod puts the replicated debug ConVar back to 0 before the entities go.
local uiLoops = {}
function Sound.stop_ui(name, why)
	local e = uiLoops[name]
	if not e then return end
	uiLoops[name] = nil
	e.patch:Stop()
	if not e.log then return end
	KH2Sora.Log("SND ui stop %s why=%s playing=%s left=%d", name, why or "-", tostring(e.patch:IsPlaying()), table.Count(uiLoops))
end

function Sound.loop_ui(name)
	local e = uiLoops[name]
	if e then
		if not (cvFeature and cvFeature:GetBool()) then return Sound.stop_ui(name) end
		if CurTime() < e.ends and CurTime() >= e.ends - e.dur then return end
		e.patch:Stop()
	else
		local key, path = uiClip(name)
		local me = key and LocalPlayer()
		if not IsValid(me) then return end
		e = { ply = me, patch = CreateSound(me, path), dur = tonumber(data.files[key].dur) or 1,
			log = cvDebug and cvDebug:GetBool() }
		e.patch:SetSoundLevel(0) -- no distance falloff: 2D
		uiLoops[name] = e
		dbg("SND ui loop %s key=%s", name, key)
	end
	e.patch:PlayEx(1, 100)
	e.ends = CurTime() + e.dur
end

-- disconnect, retry, map change, quit: the Lua state goes, a running loop must not stay behind in the engine (live: this hook
-- does run on a retry, before the entities go)
hook.Add("ShutDown", "kh2sora_sound", function()
	for name in pairs(uiLoops) do Sound.stop_ui(name, "shutdown") end
end)
-- the player the sound was made on goes while the Lua state stays (or without a ShutDown): a safety net, not seen live.
-- A full update removes him as well: the HUD's next loop_ui starts the sound on the new entity.
hook.Add("EntityRemoved", "kh2sora_sound", function(ent)
	for name, e in pairs(uiLoops) do
		if e.ply == ent then Sound.stop_ui(name, "removed") end
	end
end)

hook.Add("Think", "kh2sora_sound", function()
	if not (cvFeature and cvFeature:GetBool()) then
		lastLock = nil
		return
	end
	if not check() then return end
	local now = CurTime()
	local drive = cvDrive ~= nil and cvDrive:GetBool()
	for _, ply in ipairs(player.GetAll()) do
		-- release task 2: no motion sounds for a Sora drawn as the stand-in model (no build here)
		if IsValid(ply) and not ply:IsDormant() and KH2Sora.IsSora(ply) and not (KH2Sora.StandIn and KH2Sora.StandIn(ply))
			then tickPly(ply, now) end
		if drive and IsValid(ply) and KH2Sora.IsSora(ply) then
			driveWatch(ply, ply:IsDormant())
		elseif per[ply] then
			per[ply].dseq, per[ply].fseq = nil, nil -- drive final fix (T9-M2): no stale revert sound on re-enable
		end
	end
	lockWatch()
end)

-- ---- Task 6: server events (sv_sound.lua) ----
net.Receive("kh2sora_snd", function()
	local kind = net.ReadUInt(SndEvent.KIND_BITS)
	local ent = net.ReadEntity()
	local pos = net.ReadVector()
	local n = net.ReadUInt(SndEvent.N_BITS)
	local yaw = (kind == SndEvent.KIND_HIT or kind == SndEvent.KIND_HIT_BOSS) and SndEvent.yaw_in(net.ReadUInt(SndEvent.YAW_BITS)) or nil
	if kind == SndEvent.KIND_HIT_BOSS then -- a hit on a boss: its place is on his body as this client draws it, else the server's
		local rel, ball = net.ReadVector(), net.ReadUInt(SndEvent.BALL_BITS)
		local boss = IsValid(ent) and KH2Sora.BossOf and KH2Sora.BossOf(ent) or nil
		if boss and KH2Sora.BossContact then
			local ok, p = pcall(KH2Sora.BossContact, KH2Sora.BossStruck and KH2Sora.BossStruck(boss, rel, pos) or boss, rel, ball)
			pos = ok and p or pos
		end
		kind = SndEvent.KIND_HIT
	end
	local left = kind == SndEvent.KIND_HIT and net.ReadUInt(SndEvent.HAND_BITS) == 1
	local eoh, body, form -- finalair: which spark, as the server says; nil from a server of an older version
	if kind == SndEvent.KIND_HIT then
		local bits = net.BytesLeft and select(2, net.BytesLeft())
		if not bits or bits >= SndEvent.SPARK_BITS then eoh, body, form = SndEvent.spark_in(net.ReadUInt(SndEvent.SPARK_BITS)) end
	end
	-- fx plan task 5: the hit spark (cl_fx.lua) rides on the same message, whatever kh2sora_feature_sound is
	-- (pcall: an effect error never costs the hit sound)
	if kind == SndEvent.KIND_HIT and KH2Sora.FX and KH2Sora.FX.on_hit then
		local ok, e = pcall(KH2Sora.FX.on_hit, ent, pos, n, yaw, left, eoh, body, form)
		if not ok then ErrorNoHalt("kh2sora: FX hit error: " .. tostring(e) .. "\n") end
	end
	if (kind == SndEvent.KIND_HIT or kind == SndEvent.KIND_HIT_SE) and KH2Sora.LimitDrawnHit and IsValid(ent) then KH2Sora.LimitDrawnHit(ent, pos) end -- limit task 10
	if not (cvFeature and cvFeature:GetBool()) or not check() then return end
	local who = IsValid(ent) and ent:EntIndex() or 0
	if not SndEvent.valid_kind(kind) then
		dbg("SND event kind=%d ply=%d ignored (unknown kind)", kind, who)
		return
	end
	if kind == SndEvent.KIND_HIT or kind == SndEvent.KIND_HIT_SE then
		-- anti task 6: a cue of a form's own bank (n >= 1000) is in that form's table
		local tbl = n >= 1000 and n ~= SndEvent.N_NONE and formTable(Forms.id_of("anti")) or data
		local key = seOn and SndEvent.hit_key(tbl, n) or nil
		local ok, own = false, nil
		if key ~= nil then ok, own = emit(pos, key, "hit", tbl, IsValid(ent) and ent:IsPlayer() and ent or nil) end
		dbg("SND hit ply=%d n=%d key=%s", who, n, ok and tostring(own or key) or "none")
	elseif kind == SndEvent.KIND_KO then
		if not (IsValid(ent) and ent:IsPlayer()) then
			dbg("SND ko ply=%d key=none (no entity)", who)
			return
		end
		local key, why = voice(ent, SndEvent.KO_ROW, ent:IsDormant() and pos or nil)
		dbg("SND ko ply=%d key=%s", who, key and tostring(key) or why)
	elseif kind == SndEvent.KIND_VOICE then -- magic task 8 / 9: a spell's voice; n = the vtbl row
		if not (IsValid(ent) and ent:IsPlayer()) then return end
		local key, why = voice(ent, n, ent:IsDormant() and pos or nil)
		dbg("SND voice ply=%d row=%d key=%s", who, n, key and tostring(key) or tostring(why))
	end
end)

-- GMod footsteps muted for an anim-active Sora (client half; sv_sound.lua has the server half and the log)
hook.Add("PlayerFootstep", "kh2sora_sound", function(ply)
	if not (cvFeature and cvFeature:GetBool()) then return end -- feature 0: return at once (plan constraint, M2)
	if not SndEvent.mute(true, IsValid(ply) and KH2Sora.IsSora(ply) or false) then return end
	if KH2Sora.AnimActive and KH2Sora.AnimActive(ply) then return true end
end)

-- ---- sndfix2: the Guard clang fallback (kh2sora_feature_guardclang; 0 = exactly main) ----
-- KH2's Reflect / block sound is the Guard spark's own row sys11 (se000 #108). cl_fx.lua plays it with the spark, but
-- only with kh2sora_feature_fx 1 and a usable gen/fx.lua. When cl_fx.lua will not (KH2Sora.FX.guard_plays false or
-- cl_fx.lua not loaded), this BlockSeq watch plays the same row at the same spot (core/fxpick.lua guard_spot) with the
-- same dormancy rule (guard_step: no clang for a block made out of view); when cl_fx.lua plays it, this stays silent,
-- so never twice (core/guardclang.lua). The spark-only deflect (SparkSeq, system.13 = sys13, se000 #107) the same. Log (kh2sora_debug_sound 1): "kh2sora: SND guardclang ply=%d seq=%d key=%s".
local GuardClang = include("kh2sora/core/guardclang.lua")
local FxPickG = include("kh2sora/core/fxpick.lua")
local cvClang = GetConVar("kh2sora_feature_guardclang")
local clang = setmetatable({}, { __mode = "k" }) -- ply -> { [elem] = last BlockSeq / SparkSeq seen }

hook.Add("Think", "kh2sora_guardclang", function()
	if not (cvClang and cvClang:GetBool()) or not (cvFeature and cvFeature:GetBool()) then
		clang = setmetatable({}, { __mode = "k" }) -- back on later: every Sora is a first sight
		return
	end
	if not check() then return end
	local fxPlays = nil -- asked once per tick, and only when a Sora's BlockSeq rose
	for _, ply in ipairs(player.GetAll()) do
		if IsValid(ply) and ply.GetBlockSeq and KH2Sora.IsSora(ply) then
			local seen = clang[ply] or {}
			clang[ply] = seen
			local function watch(elem, seq, dirOf) -- dirOf: its getter, asked only when one is heard
				local rose = seen[elem] ~= nil and seq > seen[elem] and not ply:IsDormant()
				if rose and fxPlays == nil then
					fxPlays = (KH2Sora.FX and KH2Sora.FX.guard_plays and KH2Sora.FX.guard_plays()) and true or false
				end
				local fire, keep = GuardClang.step(seen[elem], seq, ply:IsDormant(), true, fxPlays or false)
				seen[elem] = keep
				if fire then
					local yaw = KH2Sora.DrawYaw and KH2Sora.DrawYaw(ply) or ply:GetAngles().y
					local p = FxPickG.guard_spot(ply:GetPos(), dirOf(ply), yaw)
					local key = Sound.play_effect(Vector(p.x, p.y, p.z), elem)
					dbg("SND guardclang ply=%d seq=%d key=%s", ply:EntIndex(), seq, key and tostring(key) or "none")
				end
			end
			watch(GuardClang.ELEM, ply:GetBlockSeq(), ply.GetBlockDir)
			if ply.GetSparkSeq then watch(GuardClang.SPARK_ELEM, ply:GetSparkSeq(), ply.GetSparkDir) end
		elseif IsValid(ply) then
			clang[ply] = nil -- not Sora now: a later Sora is a first sight
		end
	end
end)
