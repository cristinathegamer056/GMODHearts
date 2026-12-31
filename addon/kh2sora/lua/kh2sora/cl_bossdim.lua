-- The map gets darker while a boss's script has its light on (Data Axel plan Task 19, D-BOSS-140): Data Axel's storm, 80 of 128 in 60 GFR, back in 30 (DATA his
-- script L8996, L9506; EXE). Only the map and his room, no figure and no effect: KH2 multiplies the map's colour.
-- The records come from the server (core/bossfxnet.lua `light`; cl_bossfx.lua -> cl_bosssnd.lua hand them on, whatever the effects' and sounds' switches are)
-- and count at the drawn time, as all of him. This file only knows how dark it is; cl_limit.lua multiplies it with a Limit's and a Drive's and paints it, KH2Sora.MapDim gives the product to the glass and the room (cl_arena.lua).
-- Several at once: each comes and goes by itself and all are multiplied (EXE): Sephiroth's Flash (48) or Meteor (64, 48, 80) in his last phase (96).
-- On the screens of his fighters (an enemy's: of the one it holds) only (a watcher builds on the same map): KH2Sora.BossOf. Gone with that at once, however the fight ends; a boss of core/bossgen.lua LIGHT_STAYS keeps
-- his for the end scene and the game over, as KH2 does. A light is sent once: for KEEP s without the fight (a full update) it is only not shown, and here again after that.
--   KH2Sora.BossDimEvents(ent, recs)    a message of his; everything but `light` is passed over
--   KH2Sora.BossDim() -> r, g, b of 128 | nil = as it is
--   KH2Sora.BossDimDrop()               the light that is on now is gone; the next one counts again
if not CLIENT then return end
KH2Sora = KH2Sora or {}
local OP = include("kh2sora/core/bossfxnet.lua").OP
local BossGen, Play = include("kh2sora/core/bossgen.lua"), include("kh2sora/core/bossfxplay.lua")

local FULL = 128
local KEEP = 0.5 -- s (ours)
local his = nil -- { ent, recs = those still to come, on = { [handle] = { c = { r, g, b }, a -> b = how much of it, 0 .. 1, t0, n = GFR } }, gone = since when his fight is not here, scene (Play.age's) }

-- an enemy's light (the Samurai's duel) is for the one it holds alone, and goes out in its own time after that: DUEL s more
local DUEL = 1 -- s (ours: the fade is 30 GFR)
local duel = {} -- ent, t = when it held him last
local function duels(me, ent)
	local now = UnPredictedCurTime()
	if me:GetNW2Entity("kh2sora_mob") == ent and me:GetNW2Int("kh2sora_cap", 0) > 0 then duel.ent, duel.t = ent, now end
	return duel.ent == ent and now >= duel.t and now - duel.t < DUEL
end
local function mine(ent)
	local me = LocalPlayer()
	if not (IsValid(ent) and IsValid(me)) then return false end
	if KH2Sora.BossOf(me) == ent or not ent.kh2sora_mob and KH2Sora.BossBody ~= nil and KH2Sora.BossBody(me, ent) then return true end
	if ent.kh2sora_mob then return duels(me, ent) end
	return his ~= nil and his.ent == ent and ent.GetBossName ~= nil and BossGen.LIGHT_STAYS[ent:GetBossName()] == true
		and (KH2Sora.BossScene ~= nil and KH2Sora.BossScene(me) ~= nil or KH2Sora.DownT0 ~= nil and KH2Sora.DownT0(me) > 0 or KH2Sora.BossFallen ~= nil and KH2Sora.BossFallen(me) ~= nil)
end

function KH2Sora.BossDimEvents(ent, recs)
	for _, rec in ipairs(recs) do
		if rec.op == OP.light then
			if not mine(ent) and not (ent.kh2sora_mob and LocalPlayer():GetNW2Entity("kh2sora_mob") == ent) then return end -- (the light may come before the hold's own values)
			if not his or his.ent ~= ent and not (IsValid(his.ent) and KH2Sora.BossBody and KH2Sora.BossBody(LocalPlayer(), his.ent) and KH2Sora.BossBody(LocalPlayer(), ent)) then his = { ent = ent, recs = {}, on = {} } end
			his.recs[#his.recs + 1] = rec
		end
	end
end

function KH2Sora.BossDimDrop() his = nil end -- cl_limit.lua: the paint failed

local function weight(h, l, t) return l.a + (l.b - l.a) * math.min(1, Play.age(l, t, h.scene) / l.n) end
local function gfr(n) return n > 2 and n or 1 end -- (EXE)

function KH2Sora.BossDim()
	local h = his
	if not h then return nil end
	local t = KH2Sora.BossDrawnTime()
	local b = IsValid(LocalPlayer()) and KH2Sora.BossOf(LocalPlayer()) or nil
	if b and b ~= h.ent and IsValid(h.ent) and KH2Sora.BossBody and KH2Sora.BossBody(LocalPlayer(), h.ent) then h.ent = b end -- (another of his bodies leads now)
	local ok = mine(h.ent)
	if h.gone and t - h.gone >= KEEP then ok = false end
	if not ok then
		h.gone = h.gone or t
		if t - h.gone >= KEEP then his = nil end
		return nil
	end
	h.gone = nil
	local slow = h.ent.GetSlow and h.ent:GetSlow() or 0
	if slow > 0 then Play.slow(h, slow) end
	while h.recs[1] and h.recs[1].t <= t do
		local rec = table.remove(h.recs, 1)
		local l = h.on[rec.handle]
		if not rec.out then h.on[rec.handle] = { c = { rec.r, rec.g, rec.b }, a = 0, b = 1, t0 = rec.t, n = gfr(rec.n) } -- (EXE)
		elseif l then l.a, l.b, l.t0, l.n = weight(h, l, rec.t), 0, rec.t, gfr(rec.n) end -- from where it is (EXE)
	end
	local r, g, b = FULL, FULL, FULL
	for handle, l in pairs(h.on) do
		local w = weight(h, l, t)
		if w <= 0 and l.b == 0 then h.on[handle] = nil else
			r, g, b = r * (1 + (l.c[1] / FULL - 1) * w), g * (1 + (l.c[2] / FULL - 1) * w), b * (1 + (l.c[3] / FULL - 1) * w)
		end
	end
	if r == FULL and g == FULL and b == FULL then return nil end
	return r, g, b
end

-- GMod's own eye (the exposure) closes before the bright fire of Axel's room, and KH2 has none. After the fight the map stayed dark for 8 s and more until it had opened again
-- (seen live), so the moment the fight has left his screen it is what it was before the fight. While it is there, and after that, it is the engine's
local before, inIt, left = nil, false, -math.huge -- the exposure of the last picture without a fight; when the last one left his screen
local still = nil -- the exposure an enemy's light (the Samurai's duel) began with: held until it is out. The eye opened in the dark, half of it was gone 2 s later and the map too
	-- bright after it (seen live 2026-12-28; KH2 stays as dark as it is: FOOTAGE, four duels). A boss's is the engine's as before
local OUT = 0.5 -- s out of it before the map's own light is looked at again (ours: a single picture without a fight is no end)
hook.Add("RenderScreenspaceEffects", "kh2sora_bossdim", function()
	if not (render.GetToneMappingScaleLinear and render.ResetToneMappingScale and render.GetHDREnabled and render.GetHDREnabled()) then
		before, inIt, still = nil, false, nil
		return
	end
	local me = LocalPlayer()
	if his and his.ent.kh2sora_mob and KH2Sora.BossDim() then
		still = still or render.GetToneMappingScaleLinear().x
		render.ResetToneMappingScale(still)
	else still = nil end
	local on = IsValid(me) and (KH2Sora.BossOf(me) ~= nil or KH2Sora.BossScene ~= nil and KH2Sora.BossScene(me) ~= nil
		or KH2Sora.DownT0 ~= nil and KH2Sora.DownT0(me) > 0 or KH2Sora.BossFallen ~= nil and KH2Sora.BossFallen(me) ~= nil) -- (beaten: he is out, the room stays for KH2's game over; cl_arena.lua inFight)
	if on then inIt = true return end
	local now = UnPredictedCurTime()
	if inIt then
		inIt, left = false, now
		if before then render.ResetToneMappingScale(before) end
	end
	if now - left >= OUT or now < left then before = render.GetToneMappingScaleLinear().x end
end)
