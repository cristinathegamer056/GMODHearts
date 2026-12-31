-- Xigbar's scope and what flies back to him, server (four members plan, G3: lane S's file). function(M, D) -> hooks, as sv_boss.lua's header says; called by sv_boss_xigbar.lua.
-- The interface: head of core/boss_xigbar.lua; what happens in it: core/xigbar_snipe.lua
return function(M, D)
	local Link, Snipe = include("kh2sora/core/xigbar_link.lua"), include("kh2sora/core/xigbar_snipe.lua")
	local told = {} -- [userid] = the text he has
	local function tell(f, id, text)
		if (told[id] or "") == text then return end
		told[id] = text
		local p = f.ply[id]
		if IsValid(p) then p:SetNW2String("kh2sora_xigview", text) end
	end
	return {
		-- his ledge is 19 m out and high up, on many maps inside a wall or outside the map: the engine would not send him from there (such a place has no visibility), his target's client would keep an
		-- old place of him, and the scope's eye and the cuts stand by him. So he goes to every client from anywhere, all the fight: nothing to be late with when the act begins
		start = function(f)
			function f.ent:UpdateTransmitState() return TRANSMIT_ALWAYS end
			f.ent:AddEFlags(EFL_FORCE_CHECK_TRANSMIT) -- (the engine asks again)
		end,
		event = function(f, e, _, h) if h == nil or h == f.run.boss.handle then Snipe.event(f.run, e) end end,
		frame = function(f, t)
			local fight = f.run.fight
			f.run.control_of = Snipe.control -- (sv_boss.lua controls)
			Snipe.frame(f.run)
			local st = Link.state(fight)
			Link.stamp(st, t)
			for id, p in pairs(f.ply) do
				local v = M.BossFight.is_in(fight, id) and Link.view(st, id) or nil
				if v and v.scope and IsValid(p) then -- (before the text: who reads that it began has its aim)
					local at = st.scope.at
					p:SetNW2Vector("kh2sora_xigaim", Vector(M.Ring.to_gmod(f.ring, at.x, at.y, at.z)))
					p:SetNW2Float("kh2sora_xigzoom", st.scope.zoom)
				end
				tell(f, id, Link.text(v))
			end
		end,
		over = function(f)
			Snipe.over(f.run)
			for id in pairs(f.ply) do tell(f, id, "") end
		end,
	}
end
