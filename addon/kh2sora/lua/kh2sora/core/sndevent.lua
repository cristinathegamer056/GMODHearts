-- KH2 sound events the server sends (sound plan Task 6): the hit SE on contact and the KO voice. The server decides
-- WHICH sound (the se500 index of a hit); each client plays it from its own build's clips (a dedicated server needs no
-- wavs, R§4.2 option b). Net message kh2sora_snd: UInt(kind, KIND_BITS), Entity, Vector pos, UInt(n, N_BITS); a hit: + UInt(yaw_out, YAW_BITS), then + UInt(1 = his left hand's Keyblade, HAND_BITS), last of all + UInt(spark_out, SPARK_BITS).
-- Pure: no GMod globals. Under GMod: local SndEvent = include("kh2sora/core/sndevent.lua").
-- Under LuaJIT tests: require("kh2sora.core.sndevent").
local SndEvent = {}

SndEvent.KIND_HIT = 1
SndEvent.KIND_KO = 2
SndEvent.KIND_VOICE = 3 -- magic task 8: a spell's voice; n = the vtbl row (DATA 03system magc voice)
SndEvent.KIND_HIT_SE = 4 -- iframehit: a hit's sound without its spark (the target's i-frames refused it)
SndEvent.KIND_HIT_BOSS = 5 -- KIND_HIT on a boss: + Vector, the blade's ball from his place, + UInt(his ball, BALL_BITS), last (cl_boss.lua BossContact: the spark on his drawn body)
SndEvent.KIND_BITS = 3
SndEvent.N_BITS = 16
-- fx plan task 5: n of a Keyblade hit with no se500 sound, sent only for the hit spark (kh2sora_feature_fx 1)
SndEvent.N_NONE = 2 ^ SndEvent.N_BITS - 1
-- finalfx: a KIND_HIT message ends with the spark's turn: 0 = none (the attacker's facing), else 1..256 = a whole turn in 256 steps
SndEvent.BALL_BITS = 4 -- a hit on a boss: the ball he was hit on (its row, 0 = not known)
SndEvent.YAW_BITS = 9
SndEvent.HAND_BITS = 1 -- kbhit: each hand of a two-Keyblade form shows its own Keyblade's spark
-- finalair: which spark a hit makes, as the server's row says: 0 = not said (a server of an older version: the client looks at the swing), else
-- 1 + EffectOnHit (0..7) + 8 (his body's or his form's own, not the Keyblade's) + 16 x form. New words only ever go behind it
SndEvent.SPARK_BITS = 7
function SndEvent.spark_out(eoh, body, form)
	form = form or 0
	if type(eoh) ~= "number" or eoh < 0 or eoh > 7 or form > 6 then return 0 end
	return 1 + eoh + (body and 8 or 0) + 16 * form
end
-- -> eoh, body, form | nil
function SndEvent.spark_in(v)
	if not v or v <= 0 then return nil end
	v = v - 1
	return v % 8, math.floor(v / 8) % 2 == 1, math.floor(v / 16)
end
function SndEvent.yaw_out(yaw) return yaw and math.floor(yaw * 256 / 360 + 0.5) % 256 + 1 or 0 end
function SndEvent.yaw_in(v) return v and v > 0 and (v - 1) * 360 / 256 or nil end
-- KO voice: vtbl row 2 (#8, pri 4). DATA 00battle vtbl (row); the trigger point (death) is GUESS (R§2.2: Kairi and
-- Dusklight play it on death; KH2's game-over flow not read)
SndEvent.KO_ROW = 2

local BANK = 500000 -- atkp +0x1c: bank * 1000 + index; bank 500 = the held Keyblade's (Kingdom Key) SE bank
                    -- (DATA 00battle atkp; EXE)

function SndEvent.valid_kind(k)
	return k == SndEvent.KIND_HIT or k == SndEvent.KIND_KO or k == SndEvent.KIND_VOICE or k == SndEvent.KIND_HIT_SE
		or k == SndEvent.KIND_HIT_BOSS
end

-- anti task 6: Anti Form's own bank 503 (DATA atkp +0x1c 503000..503015): n = 3000 + cue, in his own table (gen/anti_sounds.lua hit)
SndEvent.ANTI_BANK = 3

-- the se500 index of a hit, from the atkp row (gen/combat.lua atkp[id]) of the connecting window.
-- keyblade = the hit came from the Keyblade (false: a GMod melee weapon through the KH2 combo, which plays its own hit
-- sound: sv_combat.lua). Returns n, or nil + why ("weapon" | "none" = atkp sound -1 | "bank" = another bank).
-- No row / no numeric sound field (a build without gen/combat.lua): se500 #0, Kairi's fallback (GUESS-light, R§2.2).
function SndEvent.hit_index(row, keyblade)
	if not keyblade then return nil, "weapon" end
	local s = type(row) == "table" and row.sound or nil
	if type(s) ~= "number" then return 0 end
	if s < 0 then return nil, "none" end
	local n = s - BANK
	local bank = math.floor(n / 1000)
	if n ~= math.floor(n) or (bank ~= 0 and bank ~= SndEvent.ANTI_BANK) then return nil, "bank" end
	return n
end

-- fx plan task 5: is a hit message sent, with which n? It goes out when kh2sora_feature_sound OR kh2sora_feature_fx is
-- on (the client finds the spark from the attacker's swing); a Keyblade hit whose row has no se500 sound is still sent
-- with fx on, as N_NONE (spark, no sound). A GMod melee weapon: never (its own hit sound; the spark is the Keyblade's
-- set, W_EX010). Returns n, or nil + why ("weapon" | "none" | "bank" | "off").
function SndEvent.hit_send(row, keyblade, sound_on, fx_on)
	local n, why = SndEvent.hit_index(row, keyblade)
	if not keyblade then return nil, why end
	if fx_on then return n or SndEvent.N_NONE end
	if not sound_on then return nil, "off" end
	return n, why
end

-- where the hit message plays / is heard (PAS): pos = the touching sphere's centre (main); with kh2sora_feature_fx 1 the
-- spark's contact point `at` when there is one (fx final review I1: feature off = exactly main)
function SndEvent.hit_pos(pos, at, fx_on)
	if fx_on and at ~= nil then return at end
	return pos
end

-- the gen/sounds.lua key of se500 #n (data.hit[n]), nil when the build has none (or n = N_NONE: no sound)
function SndEvent.hit_key(data, n)
	if type(data) ~= "table" or type(data.hit) ~= "table" or n == nil or n == SndEvent.N_NONE then return nil end
	return data.hit[n]
end

-- GMod's own sound for this player (death beep, footsteps) is muted: a Sora while kh2sora_feature_sound is 1
function SndEvent.mute(feature_on, is_sora)
	return feature_on == true and is_sora == true
end

return SndEvent
