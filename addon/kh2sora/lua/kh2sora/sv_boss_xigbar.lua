-- Xigbar, his server half: only what no other boss has (four members plan). The hooks, their arguments and callers: head of sv_boss.lua
-- His arms' portals: his script asks "am I out of the picture?" (obj_is_culling, 1,56) before each salvo, and shoots through a portal beside Sora if so. KH2 asks its one screen; here it is the view
-- of the fighter he aims at now, whatever the others see. The server knows the eye angles, which the KH2 camera sets (cl_camera.lua), not walls between: those do not count in KH2 either
-- His rooms and his scope have files of their own, with the same hooks: sv_xigbar_room.lua, then sv_xigbar_scope.lua, each hook of both called in that order
return function(M, D)
	local parts = { include("kh2sora/sv_xigbar_room.lua")(M, D), include("kh2sora/sv_xigbar_scope.lua")(M, D) }
	local Own = include("kh2sora/core/boss_xigbar.lua")
	local LOOK = M.Units.khcm_to_u(170) -- over his feet: what the camera looks at (core/params.lua camLookUp)
	local hooks = {}
	for _, name in ipairs({ "start", "event", "frame", "tick", "over" }) do
		hooks[name] = function(...)
			for _, p in ipairs(parts) do if p[name] then p[name](...) end end
		end
	end
	parts[#parts + 1] = {
		start = function(f)
			f.run.ctx.culled = function(o)
				local p = f.ply[M.BossFight.pick_target(f.run.fight, f.run.fight.now) or 0]
				if not (o and IsValid(p)) then return false end
				local q, a = p:GetPos(), p:EyeAngles()
				local x, y, z = M.Ring.to_gmod(f.ring, M.BossObj.aim(o))
				local seen = Own.sees(q.x, q.y, q.z + LOOK, a.y, a.p, x, y, z)
				if D.debug() then D.log("xigbar seen=%s by=%d", tostring(seen), p:UserID()) end
				return not seen
			end
		end,
	}
	return hooks
end
