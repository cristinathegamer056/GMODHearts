-- The map gets darker while a boss's script has its light on (Data Axel plan Task 19, D-BOSS-140): Data Axel's storm, 80 of 128 in 60 GFR, back in 30 (DATA his
-- script L8996, L9506; EXE). Only the map and his room, no figure and no effect: KH2 multiplies the map's colour.
-- The records come from the server (core/bossfxnet.lua `light`; cl_bossfx.lua -> cl_bosssnd.lua hand them on, whatever the effects' and sounds' switches are)
-- and count at the drawn time, as all of him. This file only knows how dark it is; cl_limit.lua multiplies it with a Limit's and a Drive's and paints it, KH2Sora.MapDim gives the product to the glass and the room (cl_arena.lua).
-- On the screens of his fighters only (a watcher builds on the same map): KH2Sora.BossOf. Gone with that at once, however the fight ends.
--   KH2Sora.BossDimEvents(ent, recs)    a message of his; everything but `light` is passed over
--   KH2Sora.BossDim() -> r, g, b of 128 | nil = as it is
--   KH2Sora.BossDimDrop()               the light that is on now is gone; the next one counts again
if not CLIENT then return end
KH2Sora = KH2Sora or {}
local OP = include("kh2sora/core/bossfxnet.lua").OP

local FULL = 128
local his = nil -- { ent, recs = those still to come, on = the light that is on, from, to = { r, g, b }, t, n = GFR }

local function mine(ent)
	local me = LocalPlayer()
	return IsValid(ent) and IsValid(me) and KH2Sora.BossOf(me) == ent
end

function KH2Sora.BossDimEvents(ent, recs)
	for _, rec in ipairs(recs) do
		if rec.op == OP.light then
			if not mine(ent) then return end
			if not his or his.ent ~= ent then his = { ent = ent, recs = {}, from = { FULL, FULL, FULL }, to = { FULL, FULL, FULL }, t = 0, n = 1 } end
			his.recs[#his.recs + 1] = rec
		end
	end
end

function KH2Sora.BossDimDrop() his = nil end -- cl_limit.lua: the paint failed

local function colour(h, t)
	local k = math.max(0, math.min(1, (t - h.t) * 60 / h.n))
	local a, b = h.from, h.to
	return a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k
end

function KH2Sora.BossDim()
	local h = his
	if not h then return nil end
	if not mine(h.ent) then
		his = nil
		return nil
	end
	local t = KH2Sora.BossDrawnTime()
	while h.recs[1] and h.recs[1].t <= t do
		local rec = table.remove(h.recs, 1)
		if not rec.out or rec.handle == h.on then -- (the end of a light another one has replaced: nothing)
			h.from = { colour(h, rec.t) } -- from where it is (EXE)
			h.to, h.t, h.n = { rec.r, rec.g, rec.b }, rec.t, rec.n > 2 and rec.n or 1 -- (EXE)
			h.on = not rec.out and rec.handle or nil
		end
	end
	local r, g, b = colour(h, t)
	if r == FULL and g == FULL and b == FULL then return nil end
	return r, g, b
end

-- GMod's own eye (the exposure) closes before the bright fire of Axel's room, and KH2 has none. After the fight the map stayed dark for 8 s and more until it had opened again
-- (seen live), so the moment the fight has left his screen it is what it was before the fight. While it is there, and after that, it is the engine's
local before, inIt, left = nil, false, -math.huge -- the exposure of the last picture without a fight; when the last one left his screen
local OUT = 0.5 -- s out of it before the map's own light is looked at again (ours: a single picture without a fight is no end)
hook.Add("RenderScreenspaceEffects", "kh2sora_bossdim", function()
	if not (render.GetToneMappingScaleLinear and render.ResetToneMappingScale and render.GetHDREnabled and render.GetHDREnabled()) then
		before, inIt = nil, false
		return
	end
	local me = LocalPlayer()
	local on = IsValid(me) and (KH2Sora.BossOf(me) ~= nil or KH2Sora.BossScene ~= nil and KH2Sora.BossScene(me) ~= nil
		or KH2Sora.DownT0 ~= nil and KH2Sora.DownT0(me) > 0) -- (beaten: he is out, the room stays for KH2's game over; cl_arena.lua inFight)
	if on then inIt = true return end
	local now = UnPredictedCurTime()
	if inIt then
		inIt, left = false, now
		if before then render.ResetToneMappingScale(before) end
	end
	if now - left >= OUT or now < left then before = render.GetToneMappingScaleLinear().x end
end)
