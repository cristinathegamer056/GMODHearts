-- The feeling extras of Sephiroth's fight on this player's own screen (Sephiroth plan Task 19; the user's wishes, 2026-12-26). Ours, each off until he chooses it; without them the fight
-- is KH2's. The rules and numbers: core/bossmood.lua; which boss: core/bossgen.lua FEELING. This file only answers; the others ask in every picture, so a change counts at once:
--   KH2Sora.BossMoodSong() -> x                      his song's volume, 0.87 .. 1 of the player's own (cl_music.lua); 1 = as it is
--   KH2Sora.BossMoodRoom() -> x                      the map's colour, 1 .. 0.85, over KH2's own lights (cl_limit.lua paints it)
--   KH2Sora.BossMoodDrop()                           cl_limit.lua: the paint failed; no darker room until the next fight
--   KH2Sora.BossMoodFeathers(ent, t, scene) -> element, t0 | nil      his feathers start now, as old as since t0 (cl_bossfx.lua; no sound of theirs)
--   KH2Sora.BossEntrance(ent, g, len) -> view | nil  the entrance camera instead of KH2's at GFR g of its start scene, as core/evcam.lua's view (cl_boss.lua). All else is that scene's:
--                                                    its length, its black, no HUD, no control, the skip. nil: KH2's own shot (also while his sword or head is not drawn)
-- For his fighters only; what is on at the end stays for his end scene and the game over, as his last phase's dark does (cl_bossdim.lua).
if not CLIENT then return end
KH2Sora = KH2Sora or {}
local Mood, BossGen = include("kh2sora/core/bossmood.lua"), include("kh2sora/core/bossgen.lua")
local BossRibbon, BossIntro = include("kh2sora/core/bossribbon.lua"), include("kh2sora/core/bossintro.lua")

local cvFeathers = CreateClientConVar("kh2sora_boss_feathers", "0", true, false, "1 = black feathers fall when Sephiroth appears and when he is beaten (ours; this client only)", 0, 1)
local cvEntrance = CreateClientConVar("kh2sora_boss_entrance", "kh2", true, false, "Sephiroth's start scene: kh2 = KH2's own camera, own = ours, along his sword (this client only)")
local cvMood = CreateClientConVar("kh2sora_boss_mood", "0", true, false, "near Sephiroth's end: 1 = his song gets a little louder and the room a little darker, 2 = only the song, 3 = only the room, 0 = neither (ours; this client only)", 0, 3)

local function rowOf(ent) return IsValid(ent) and ent.GetBossName and BossGen.FEELING[ent:GetBossName()] or nil end

local last -- the one he fought last
local function mine(me)
	if not IsValid(me) then return nil end
	local ent = KH2Sora.BossOf(me)
	if ent then last = ent return ent end
	if IsValid(last) and (KH2Sora.BossScene ~= nil and KH2Sora.BossScene(me) ~= nil or KH2Sora.DownT0 ~= nil and KH2Sora.DownT0(me) > 0) then return last end
	last = nil
	return nil
end

local st, failed = Mood.new(), nil
local function level() -- | nil: not in such a fight
	local ent = mine(LocalPlayer())
	if not rowOf(ent) then
		st.key, failed = nil, nil
		return nil
	end
	return Mood.step(st, ent, Mood.level(KH2Sora.BossHpDrawn(ent), ent:GetBossHpMax()), UnPredictedCurTime())
end

function KH2Sora.BossMoodSong()
	if not Mood.choice(cvMood:GetString()) then return 1 end
	local l = level()
	return l and Mood.song(l) or 1
end
function KH2Sora.BossMoodRoom()
	local _, room = Mood.choice(cvMood:GetString())
	local l = room and level()
	return l and not failed and Mood.room(l) or 1
end
function KH2Sora.BossMoodDrop() failed = true end

local fallen = setmetatable({}, { __mode = "k" }) -- boss -> which of his feathers were there (Mood.feathers)
function KH2Sora.BossMoodFeathers(ent, t, scene)
	local row = cvFeathers:GetBool() and rowOf(ent)
	local me = row and LocalPlayer()
	if not row or mine(me) ~= ent then return nil end
	fallen[ent] = fallen[ent] or {}
	local t0 = Mood.feathers(fallen[ent], t, me:GetNW2Float("kh2sora_introt", 0), scene)
	if t0 then return row.feathers, t0 end
end

function KH2Sora.BossEntrance(ent, g, len)
	local row = cvEntrance:GetString() == "own" and rowOf(ent)
	if not (row and KH2Sora.FX and KH2Sora.FX.bone_basis) then return nil end
	local sword, head = KH2Sora.BossBone(ent, row.sword), KH2Sora.BossBone(ent, row.face)
	if not (sword and head) then return nil end
	local _, yaw = KH2Sora.BossPlace(ent)
	local hilt, r = sword:GetTranslation(), math.rad(yaw)
	local eye, look = Mood.entrance(g / len, { hilt = hilt, tip = BossRibbon.point({ x = row.reach, y = 0, z = 0 }, hilt, KH2Sora.FX.bone_basis(sword, false)), face = head:GetTranslation(),
		front = { x = math.cos(r), y = math.sin(r) } })
	return { eye = eye, look = look, roll = 0, fov = BossIntro.FOV }
end
