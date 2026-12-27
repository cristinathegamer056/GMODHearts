-- Many Heartless and Nobodies on one screen (plan 2026-12-26 heartless-nobodies, T5; core/mobview.lua).
--   KH2Sora.MobShows(ent) -> bool     are this enemy's effects drawn now: the nearest, those in front first, as many as this player's kh2sora_enemy_effects says (0: none).
--       One that was hit in the last second, is beaten or holds a player always counts; none of one in an area of Twilight Town that is not drawn. Worked out once a
--       picture. For cl_bossfx.lua, before it draws an enemy's effects; their sounds go on
-- Also here: the name in the kill feed where the server's gamemode has no way to name the kind (sv_mob.lua), and no engine shadow under a kind that KH2 gives none.
-- Their bodies, places and the stand-in without a build: cl_boss.lua. Their colour and shadow in Twilight Town: cl_townsky.lua, cl_townshadow.lua. Hidden with their area:
-- cl_townload.lua
if not CLIENT then return end
KH2Sora = KH2Sora or {}
local MobView = include("kh2sora/core/mobview.lua")
assert(MobView, "kh2sora: core/mobview.lua did not load")

local cv = GetConVar("kh2sora_enemy_effects")
local DEFAULT, HIT, LOOK = 24, 1, 0.25 -- effects of so many (as kh2sora_init.lua) ; s after a hit ; s between two looks at their shadows
if language then language.Add("kh2sora_mob", "Heartless or Nobody") end

local known = setmetatable({}, { __mode = "k" }) -- entity -> its row for MobView.pick, used again: { x, y, z, keep, on, hp, hitAt, frame }
local rows, picked, at = {}, {}, -1

local function work(frame)
	at = frame
	local n, now = 0, CurTime()
	for _, ent in ipairs(KH2Sora.MobEnts or {}) do
		if IsValid(ent) and not (ent.IsDormant and ent:IsDormant()) and not (KH2Sora.TownUnseen and KH2Sora.TownUnseen(ent)) then
			local r = known[ent]
			if not r then r = {}; known[ent] = r end
			local p, hp = KH2Sora.BossPlace(ent), ent:GetBossHp()
			if r.hp and hp < r.hp then r.hitAt = now end
			r.x, r.y, r.z, r.hp, r.frame = p.x, p.y, p.z, hp, frame
			r.keep = hp <= 0 and ent:GetBossHpMax() > 0 or r.hitAt ~= nil and now - r.hitAt < HIT
			n = n + 1
			rows[n] = r
		end
	end
	for i = #rows, n + 1, -1 do rows[i] = nil end
	for _, p in ipairs(player.GetAll()) do
		local b = p:GetNW2Entity("kh2sora_mob")
		local r = IsValid(b) and known[b]
		if r then r.keep = true end
	end
	MobView.pick(rows, EyePos(), EyeVector(), cv and cv:GetInt() or DEFAULT, picked)
end
function KH2Sora.MobShows(ent)
	local frame = FrameNumber()
	if frame ~= at then work(frame) end
	local r = known[ent]
	return r ~= nil and r.frame == frame and r.on == true
end

-- cl_boss.lua gives one its engine shadow back after a fade
local lookAt = 0
hook.Add("Think", "kh2sora_mob", function()
	if RealTime() < lookAt then return end
	lookAt = RealTime() + LOOK
	for _, ent in ipairs(KH2Sora.MobEnts or {}) do
		if IsValid(ent) and not MobView.shadow(ent:GetBossName()) then ent:DrawShadow(false) end
	end
end)
