-- KH2 sound events, server side (sound plan Task 6). Motion sounds are client-side (cl_sound.lua); the server only says
-- WHEN a hit lands and WHEN Sora is KO'd, because only it knows (sv_combat.lua's hit apply, PlayerDeath).
--   It sends net message kh2sora_snd (core/sndevent.lua): UInt(kind, 3) 1 = hit / 2 = KO / 4 = hit without a spark, Entity (the attacker for a
--   hit, the dead Sora for KO), Vector pos (the hit point / where he died), UInt(n, 16) (the se500 index of a hit,
--   0 for KO), to RecipientFilter():AddPAS(pos). Each client plays it from its own clips (cl_sound.lua's receiver).
--   Why a net message and not a server EmitSound (R§4.2): (a) the hit apply runs inside the attacker's user command
--   (FinishMove), where Source suppresses host events for that player, so he would not hear his own hit; a net
--   message is not a host event. (b) A dedicated server has no KH2 wavs: it only sends the index.
--   Hit SE (DATA 00battle atkp +0x1c: 500000 + n = se500 #n): Keyblade hits only (core/sndevent.lua hit_index; a GMod
--   melee weapon plays its own hit sound in sv_combat.lua). KO voice: vtbl row 2 (pri 4), on PlayerDeath (GUESS point).
--   GMod's own sounds for a Sora while kh2sora_feature_sound is 1: the death beep (sv_death.lua PlayerDeathSound) and
--   the footsteps (PlayerFootstep, here and in cl_sound.lua) are muted.
-- Everything sends nothing while kh2sora_feature_sound is 0, except the hit message while kh2sora_feature_fx is 1 (fx plan
-- task 5: the hit spark, cl_fx.lua).
-- Logs (kh2sora_debug_sound 1): "kh2sora: SNDSRV hit atk=%d n=%s atkp=%s why=%s" (n = - when nothing is sent),
-- "kh2sora: SNDSRV ko ply=%d", "kh2sora: SNDSRV gmod footstep muted ply=%d" (once per player entity: GMod steps
-- DO play for him), "kh2sora: SNDSRV gmod death sound muted ply=%d" (sv_death.lua).
if not SERVER then return end
KH2Sora = KH2Sora or {}
KH2Sora.SoundSrv = KH2Sora.SoundSrv or {}
local SoundSrv = KH2Sora.SoundSrv

local NetEnd = include("kh2sora/core/netend.lua") -- how a net message ends and goes
local SndEvent = include("kh2sora/core/sndevent.lua")
local FxPick = include("kh2sora/core/fxpick.lua") -- whose spark a row's is
assert(SndEvent and FxPick, "kh2sora: core/sndevent.lua / fxpick.lua did not load")

util.AddNetworkString("kh2sora_snd")

local cvFeature = GetConVar("kh2sora_feature_sound")
local cvDebug = GetConVar("kh2sora_debug_sound")

local function on()
	return cvFeature ~= nil and cvFeature:GetBool()
end

local cvFx = GetConVar("kh2sora_feature_fx") -- fx plan task 5 (autorun/kh2sora_init.lua)
local function fxOn()
	return cvFx ~= nil and cvFx:GetBool()
end

local function dbg(fmt, ...)
	if cvDebug and cvDebug:GetBool() then KH2Sora.Log(fmt, ...) end
end

local function send(kind, ent, pos, n, yaw, rel, ball, left, spark)
	local rf = RecipientFilter()
	rf:AddPAS(pos)
	net.Start("kh2sora_snd")
	net.WriteUInt(kind, SndEvent.KIND_BITS)
	net.WriteEntity(ent)
	net.WriteVector(pos)
	net.WriteUInt(n, SndEvent.N_BITS)
	if kind == SndEvent.KIND_HIT or kind == SndEvent.KIND_HIT_BOSS then net.WriteUInt(SndEvent.yaw_out(yaw), SndEvent.YAW_BITS) end
	if kind == SndEvent.KIND_HIT_BOSS then
		net.WriteVector(rel)
		net.WriteUInt(ball or 0, SndEvent.BALL_BITS)
	end
	if kind == SndEvent.KIND_HIT or kind == SndEvent.KIND_HIT_BOSS then
		net.WriteUInt(left and 1 or 0, SndEvent.HAND_BITS)
		net.WriteUInt(spark or 0, SndEvent.SPARK_BITS)
	end
	NetEnd.to(rf)
end

function SoundSrv.on()
	return on()
end

-- a hit landed at pos. row = the window's atkp row (gen/combat.lua, or sv_combat's fallback), keyblade = not a GMod
-- melee weapon, atk = the attacking Sora (logs). The atkp id is for the log only.
-- fx plan task 5: also sent while kh2sora_feature_fx is 1 (the hit spark rides on it; any hit sv_combat applies: NPCs,
-- NextBots, players, props incl. a breakable prop that breaks on this hit), n = SndEvent.N_NONE when the row has no
-- se500 sound (SndEvent.hit_send)
-- at = the spark's contact point (sv_combat): the position only while fx is on (final review I1; fx 0 = main: pos)
-- nospark (iframehit) = a hit refused by i-frames: KH2 plays its SE and draws no spark
-- yaw (finalfx) = the spark's turn, GMod degrees (nil: the client takes his facing)
-- rel = a boss was hit: where the blade was from his place (sv_combat.lua contact), ball = which of his balls (core/bossbody.lua; 0 = not known); only for the spark
-- left (kbhit) = the Keyblade in his left hand hit
-- body (finalair) = a volume of his body hit, form = the form he hit in: with the row's EffectOnHit and Flags the client's spark
function SoundSrv.hit(pos, row, keyblade, atk, atkp, at, nospark, yaw, rel, ball, left, body, form)
	local fx = fxOn() and not nospark
	pos = SndEvent.hit_pos(pos, isvector(at) and at or nil, fx)
	if not (on() or fx) or not isvector(pos) then return end
	local n, why = SndEvent.hit_send(row, keyblade, on(), fx)
	dbg("SNDSRV hit atk=%d n=%s atkp=%s why=%s", IsValid(atk) and atk:EntIndex() or 0, n and tostring(n) or "-",
		tostring(atkp), why or "sent")
	if n then send(nospark and SndEvent.KIND_HIT_SE or fx and isvector(rel) and SndEvent.KIND_HIT_BOSS or SndEvent.KIND_HIT, atk, pos, n, yaw, rel, ball, left,
		row and SndEvent.spark_out(row.effect, FxPick.hit_owner(row.flags, body) == "body", form)) end
end

-- Sora died (sv_death.lua PlayerDeath)
function SoundSrv.ko(ply)
	if not on() or not IsValid(ply) then return end
	dbg("SNDSRV ko ply=%d", ply:EntIndex())
	send(SndEvent.KIND_KO, ply, ply:WorldSpaceCenter(), 0)
end

-- a spell's voice at the cast start (magic task 8, sv_magic.lua): the clients play vtbl row n
function SoundSrv.voice(ply, n)
	if not on() or not IsValid(ply) or not n then return end
	dbg("SNDSRV voice ply=%d row=%d", ply:EntIndex(), n)
	send(SndEvent.KIND_VOICE, ply, ply:WorldSpaceCenter(), n)
end

-- GMod's own sounds muted for a Sora (core/sndevent.lua mute)
function SoundSrv.mute(ply)
	if not on() then return false end -- feature 0: no IsSora call (plan constraint, final review M2)
	return SndEvent.mute(true, IsValid(ply) and KH2Sora.IsSora(ply) or false)
end

-- GMod footsteps: muted for an anim-active Sora (his KH2 steps come from cl_sound.lua's motion triggers). The client
-- half is in cl_sound.lua (PlayerFootstep runs on both). Logged once per player so a live run shows whether GMod's
-- steps play for him at all (plan Task 6 Step 3).
local footLogged = setmetatable({}, { __mode = "k" })
hook.Add("PlayerFootstep", "kh2sora_sound", function(ply)
	if not on() then return end -- feature 0: return at once (M2)
	if not (SoundSrv.mute(ply) and KH2Sora.AnimActive and KH2Sora.AnimActive(ply)) then return end
	if not footLogged[ply] and cvDebug and cvDebug:GetBool() then
		footLogged[ply] = true
		KH2Sora.Log("SNDSRV gmod footstep muted ply=%d", ply:EntIndex())
	end
	return true
end)
