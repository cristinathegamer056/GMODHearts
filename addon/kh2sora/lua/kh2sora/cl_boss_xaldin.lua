-- Xaldin, his client half: only what no other boss has (four members plan). Run at the end of cl_boss.lua on every client
local BossFade, BossCmd = include("kh2sora/core/bossfade.lua"), include("kh2sora/core/bosscmd.lua")
local PARTS = 7 -- DATA B_EX130_LV99.mdlx: 1 his body, 2 to 7 the lances (gen scaleparts.parts)

-- His lances go and come one by one, and he with them (his motions 204, 214 to 219, 221: core/bossfade.lua): what is seen alike is drawn together, all else of the two models switched off
KH2Sora.BossDrawOwn.xaldin = function(ent, st, sp, r, m, frame, c, shapeAt)
	if not (sp and sp.parts and sp.parts[PARTS]) then return false end -- (a build from before)
	local t = KH2Sora.BossDrawnTime()
	if not st.lances then st.lances = BossFade.new(m, PARTS) end
	BossFade.step(st.lances, r, m, frame, t)
	local groups = BossFade.groups(st.lances, t)
	if #groups == 1 and groups[1].a > 0.996 then
		local all = true
		for n = 1, PARTS do all = all and groups[1].parts[n] end
		if all then return false end
	end
	local function show(on)
		local any = {}
		for n = 1, PARTS do
			for _, q in ipairs(sp.parts[n] or {}) do
				local who = q.model == sp.models[1] and ent or c
				if who then
					who:SetBodygroup(q.bodygroup, (not on or on[n]) and 0 or 1)
					if on and on[n] then any[who] = true end
				end
			end
		end
		return any
	end
	for _, g in ipairs(groups) do
		local any = show(g.parts)
		local function as(on) show(on and g.parts or nil) end
		if any[ent] then shapeAt(ent, false, ent, c and any[c] and c or nil, g.a, as)
		elseif c and any[c] then shapeAt(ent, false, c, nil, g.a, as) end
	end
	show(nil)
	return true
end

-- A Sora who jumps with the wind is gone between the leap and the blow (DATA captures 252: frame trigger 23 at 16 over 8, 253: 24 at 0). Ours: he is not drawn from the middle of the fade
-- on (D-BOSS-430)
hook.Add("PrePlayerDraw", "kh2sora_boss_xaldin", function(ply)
	if KH2Sora.PartsOf == ply then return end
	if ply:GetNW2Int("kh2sora_cap", 0) <= 0 then return end
	local h = KH2Sora.BossHold(ply)
	local b = h and h.boss
	if not (b and IsValid(b) and b.GetBossName and b:GetBossName() == "xaldin") then return end
	local _, g = KH2Sora.BossFxTable("xaldin")
	local cap = g and g.captures and g.captures[h.slot]
	if cap and BossFade.gone(cap, (BossCmd.hold_frame(h.len, h.t0, KH2Sora.BossDrawnTime()))) then return true end
end)
