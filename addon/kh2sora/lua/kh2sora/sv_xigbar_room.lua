-- Xigbar's rooms, server (four members plan, G2: lane R's file). function(M, D) -> hooks, as sv_boss.lua's header says; called by sv_boss_xigbar.lua. The interface: head of core/boss_xigbar.lua
-- His script shows another piece of KH2's map (core/bdxcall/xigbar.lua) -> the ring gets that shape's walls (sv_ring.lua RingRoom; its text on his entity brings walls and picture to every client),
-- and everybody still in the fight is carried along onto its floor. Back to the plain floor nobody is moved: it reaches round all the others (DATA map/eh10.map type 6), as in KH2, where Sora stays too.
-- When it changes is his script's: it waits for obj_is_star of "the player" = the one he aims at (L16205), who is that while he changes his form, rolls or has a Reflect up; the others' forms
-- are not asked. One of them who is in the middle of a change gets his gauge back (DriveCut).
-- What the change does to Sora in KH2 is done to all of them: controls off (sv_boss.lua, obj_control), nothing hurts them while his flag 8 is on, placed, turned to him, camera behind them.
-- Log: "BOSS xigbar: shape <n> is not in this build ..", "BOSS xigbar: no free place <id>"; debug: "BOSS xigbar shape=<n> open=<bool> carried=<ids>"
return function(M, D)
	local Room, Link = include("kh2sora/core/xigbar_room.lua"), include("kh2sora/core/xigbar_link.lua")
	local lines -- of his script: where obj_set_pos means a mark of the new shape
	local at = 0 -- the shape that the ring has
	local party, body, missing, held = nil, nil, {}, {} -- the shape's places; the ring for a fighter's body; [n] = said; id -> where a held one goes when he is let go

	-- the ring as the script has the room now -> is it that shape?
	local function change(f)
		local n = Link.state(f.run.fight).shape
		if n == at then return body ~= nil end
		local p = KH2Sora.RingPlan("xigbar", n)
		if not (p and p.line) then
			if not missing[n] then missing[n] = true; D.log("xigbar: shape %d is not in this build (run Setup again): the floor stays", n) end
			return false
		end
		local ring, room = f.ring, nil
		local function dress(open) room = KH2Sora.RingRoom(ring, f.ent, "xigbar", n, open) end
		-- its holes are walls while somebody of the fight sees KH2's room; on the normal map alone it has only its size (spec). RingRoom gives ring.rocky, which knows
		local known = ring.rocky ~= nil
		local open = known and not ring.rocky()
		dress(open)
		if room and not known and not ring.rocky() then open = true; dress(true) end
		if not room then return false end
		at, body, party, f.room = n, room, p.party, room
		if D.debug() then D.log("xigbar shape=%d open=%s", n, tostring(open)) end
		return true
	end

	local function put(f, p, v, t)
		if p.InVehicle and p:InVehicle() then p:ExitVehicle() end
		if KH2Sora.DriveCut then KH2Sora.DriveCut(p) end
		if p.GetMode and p:GetMode() ~= 0 then -- at rest, whatever he was in, his form stays (as sv_boss.lua openingPlaces)
			p.kh2sora_held_form = p.GetKS_form and p:GetKS_form() or nil
			p:SetMode(0)
		end
		p:SetPos(v)
		local bx, by = M.Ring.to_gmod(f.ring, f.run.boss.pos.x, 0, f.run.boss.pos.z)
		local yaw = math.deg(math.atan2(by - v.y, bx - v.x))
		if p.SetYaw then p:SetYaw(yaw) end
		if p.SetEyeAngles then p:SetEyeAngles(Angle(0, yaw, 0)) end
		p:SetNW2Float("kh2sora_camreset", t)
	end
	local function carry(f, t)
		local fight, ids = f.run.fight, {}
		for _, id in ipairs(fight.ids) do if M.BossFight.is_in(fight, id) and IsValid(f.ply[id]) then ids[#ids + 1] = id end end
		ids = Room.order(ids, M.BossFight.pick_target(fight, fight.now))
		local got, lost = Room.carry(body, Room.spots(party, f.dir_of_room), ids, function(id, x, z)
			local gx, gy = M.Ring.to_gmod(f.ring, x, 0, z)
			return KH2Sora.RingStand(f.ring, f.ply[id], gx, gy)
		end, f.run.boss.pos)
		for _, id in ipairs(ids) do
			local g = got[id]
			if g then
				if M.BossRun.let_go(f.run, id) then held[id] = g.at end -- (a hold of his that still ran: its end, at the tick's end, puts him down once more)
				put(f, f.ply[id], g.at, t)
			end
		end
		for _, id in ipairs(lost) do -- everything is full of props: where he is, but not in a hole or a wall
			local p = f.ply[id]
			D.log("xigbar: no free place %d", id)
			local q = p:GetPos()
			local c = M.Ring.clamp(body, q, q)
			p:SetPos(Vector(c.x, c.y, c.z))
		end
		if D.debug() then D.log("xigbar carried=%s", table.concat(ids, ",")) end
	end

	-- func_screen_whiteout has one screen in KH2; sv_boss.lua shows it to those he holds. This one is for all: it covers the floor's change. The whitein then reaches each whose screen is white
	local function white(f, frames, t)
		f.whiteOn, f.whiteOpen = f.whiteOn or {}, f.whiteOpen or {}
		for id, p in pairs(f.ply) do
			if IsValid(p) and M.BossFight.is_in(f.run.fight, id) and not (f.hold and f.hold[id]) then
				p:SetNW2Float("kh2sora_capwi", 0); p:SetNW2Int("kh2sora_capwin", 0)
				p:SetNW2Float("kh2sora_capwo", t); p:SetNW2Int("kh2sora_capwon", frames)
				f.whiteOn[id], f.whiteOpen[id] = true, t
			end
		end
	end

	-- What his script does to Sora as the room changes is done to all who are taken along: so the ring round Sora as he goes, 50, and the ball that breaks round him as he arrives, 51, too
	-- (DATA B_EX140_LV99.bdx L16281, L17502: obj_effect_start_bind_other on "the player", there alone). His own ball, 48 / 49, stays one. Their handles: the upper half of
	-- what the wire carries (core/bossfxnet.lua: 16 bits; his script counts from 1 and needs some thousand a fight)
	local BALLS, UPPER, made = { [50] = true, [51] = true }, 0x8000, 0
	local function balls(f, e, t)
		local fight, more = f.run.fight, {}
		for _, id in ipairs(fight.ids) do
			local h = M.BossFight.handle(fight, id)
			if h ~= e[3] and M.BossFight.is_in(fight, id) and IsValid(f.ply[id]) then
				made = (made + 1) % UPPER
				more[#more + 1] = { e[1], e[2], h, e[4], e[5], handle = (f.run.boss.fx0 or M.BossObj.FX0) + 16 * (UPPER + made), id = e.id }
			end
		end
		if more[1] then D.queueFx(f.ent, f.run, more, t) end
	end

	return {
		start = function(f)
			local ring = f.ring
			KH2Sora.RingPlan("xigbar", 0) -- (his room's file is read now, not in the middle of the fight)
			if ring.edge then body = f.room
			elseif ring.r < M.Units.khcm_to_u(f.def.ring) - 1 then ring.clip = M.Units.u_to_khcm(ring.r) end
			f.dir_of_room = math.pi - math.rad(f.ent:GetRingYaw()) -- (sv_boss.lua spawnBody: the same line, in GMod's axes)
			lines = f.def.places and f.def.places[1]
			local stop = f.def.stop and math.min(f.def.stop, M.Units.u_to_khcm(ring.r)) or nil
			if lines and f.run.ctx.placed then Room.follow(f.run.ctx, lines, ring, stop, function() change(f) end) end
		end,
		event = function(f, e, t)
			if e[1] == "shape" then
				if change(f) and e[2] ~= 0 then carry(f, t) end
			elseif e[1] == "fx_bind_other" and BALLS[e[2]] and e.handle then balls(f, e, t)
			elseif e[1] == "screen" and e[2] == "whiteout" and not e.who then white(f, e[3] or 0, t) end
		end,
		frame = function(f)
			-- KH2 sets flag 8 on him and on Sora and takes it off both together (DATA L16281 / L17451, L17873 / L18154, L19997, L23629). Nothing hits one who has it
			-- (EXE, which Sora's own question EXE asks too): shots of his are still in the air, and all fighters stand there without their controls
			if not M.BossObj.check_flag(f.run.boss, 8) then return end
			local run = f.run
			run.stars = run.stars or {}
			for _, id in ipairs(run.fight.ids) do run.stars[id] = math.max(run.stars[id] or 0, run.frames + 2) end -- (this frame's and the next one's hits)
		end,
		tick = function(f)
			for id, v in pairs(held) do
				held[id] = nil
				if IsValid(f.ply[id]) and M.BossFight.is_in(f.run.fight, id) then put(f, f.ply[id], v, CurTime()) end
			end
		end,
	}
end
