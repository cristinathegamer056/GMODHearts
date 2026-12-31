-- Xaldin, his server half: only what no other boss has (four members plan). The hooks, their arguments and callers: head of sv_boss.lua
return function(M, D)
	return {
		-- the wings of his dragon push whom they hit 60 cm along the bridge (DATA OBJ_ATTACK, row 819; core/xaldin.lua): through the player's own hull, up to a wall and inside the ring
		event = function(f, e)
			if e[1] ~= "push" then return end
			local p = f.ply[e.who]
			if not (IsValid(p) and p:Alive()) then return end
			local q = p:GetPos()
			local x, y, z = M.Ring.from_gmod(f.ring, q.x, q.y, q.z)
			local tx, ty, tz = D.share.heldStep(f, e.who, x, y, z, x + e[2], y + e[3], z + e[4], true)
			p:SetPos(Vector(M.Ring.to_gmod(f.ring, tx, ty, tz)))
		end,
	}
end
