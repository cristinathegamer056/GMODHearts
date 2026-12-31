-- plan 4 Task 7 fix round 1: the held fighter (sv_boss.lua NW2Int "kh2sora_cap") through the real Move glue (tests/lib/move_stub.lua).
-- I1: a Drive form survives the hold (no fresh state that drops it), his movement starts as a fresh idle when let go, and
-- sh_move.lua leaves sh_keyblade.lua's KH2Sora.HeldSlot (the form-slot Keyblade) alone.
local check = require("lib.check")
local fixture = require("fixtures.combat_ref")
local file = dofile
function dofile(p) -- a tree without sv_shots.lua
	local f = io.open(p, "r")
	if not f then return nil end
	f:close()
	return file(p)
end
local Stub = require("lib.move_stub")
local V = Stub.V

local function gen()
	return { ["kh2sora/gen/combat.lua"] = { atkp = {}, ptya = fixture.ptya, motion = fixture.motion },
		["kh2sora/gen/forms.lua"] = { valor = { seq = { entry = { 6, 0 } } }, master = { seq = { entry = { 6, 0 } } } },
		["kh2sora/gen/valor_combat.lua"] = { atkp = {}, ptya = fixture.valor.ptya, motion = fixture.valor.motion, root = {} },
		["kh2sora/gen/master_combat.lua"] = { atkp = {}, ptya = fixture.master.ptya, motion = fixture.master.motion, root = {} } }
end
local function world(server)
	return Stub.new({ server = server ~= false, cv = { kh2sora_debug_move = 1, kh2sora_feature_master = 1 }, gen = gen() })
end
local function nw2(p)
	p.nw2 = {}
	p.GetNW2Int = function(s, k, d) local v = s.nw2[k] if v == nil then return d end return v end
	p.GetNW2Float, p.GetNW2String, p.GetNW2Bool = p.GetNW2Int, p.GetNW2Int, p.GetNW2Int
	p.SetNW2Int = function(s, k, v) s.nw2[k] = v end
	p.SetNW2Float, p.SetNW2String = p.SetNW2Int, p.SetNW2Int
end
local function drive(W, p, form)
	W.tick({ [p] = {} })
	p:SetDriveReq(form); p:SetDriveSeq(p:GetDriveSeq() + 1)
	for _ = 1, 80 do W.tick({ [p] = {} }) end
end

check.run("T7 fix I1: a Valor Sora held and let go is still in Valor (server and client)", function()
	for _, server in ipairs({ true, false }) do
		local W = world(server)
		local fresh = 0
		W.KH.BossHolding = function(q) return q.nw2.kh2sora_cap ~= nil and q.nw2.kh2sora_cap > 0 end -- sv_boss.lua's
		W.KH.DriveFresh = function() fresh = fresh + 1 end -- sv_drive.lua's: a fresh state drops the form
		local p = W.player({ id = 1 })
		nw2(p)
		drive(W, p, 1)
		p.kh2sora_drive = { form = 1 } -- sv_drive.lua's gauge (not loaded here): still in Valor
		check.eq(p:GetKS_form(), 1, "in Valor before the capture")
		fresh = 0 -- (his first state, before the Drive, was a fresh one)
		p.nw2.kh2sora_cap = 253
		local x0 = p.pos.x
		for _ = 1, 30 do W.tick({ [p] = { y = 1, down = { [IN_ATTACK] = true, [IN_JUMP] = true } } }) end
		check.eq(p.pos.x, x0, "held: the stick does not move him")
		check.eq(p:GetKS_form(), 1, "held: still Valor (cl_parts.lua draws the form body)")
		p.nw2.kh2sora_cap = 0
		for _ = 1, 10 do W.tick({ [p] = {} }) end
		check.eq(p:GetKS_form(), 1, "let go: still Valor")
		check.eq(fresh, 0, "no DriveFresh: the form and its gauge are kept")
		check.eq(p:GetKS_atk_latch(), false, "the attack pressed while held is not taken")
		check.eq(Stub and require("kh2sora.core.loco_pack").mode_name(p:GetMode()), "idle", "let go: a fresh idle")
		if server then check.eq(W.count("MOVE held slot=253"), 1, "said once") end
		local x1 = p.pos.x
		for _ = 1, 20 do W.tick({ [p] = { y = 1 } }) end
		check.eq(p.pos.x ~= x1 or p.pos.y ~= 0, true, "let go: the stick moves him again")
	end
end)

check.run("T7 fix I1: base Sora held and let go: a fresh idle, no form", function()
	local W = world(true)
	W.KH.BossHolding = function() return true end
	local p = W.player({ id = 1 })
	nw2(p)
	for _ = 1, 5 do W.tick({ [p] = {} }) end
	p.nw2.kh2sora_cap = 252
	for _ = 1, 10 do W.tick({ [p] = {} }) end
	p.nw2.kh2sora_cap = 0
	for _ = 1, 5 do W.tick({ [p] = {} }) end
	check.eq(p:GetKS_form(), 0)
	check.eq(require("kh2sora.core.loco_pack").mode_name(p:GetMode()), "idle")
end)

check.run("D-BOSS-80: Sora is down: no step, no press, he hangs where he was, also in the air and with no fight holding him; both realms", function()
	for _, server in ipairs({ true, false }) do
		local W = world(server)
		local p = W.player({ id = 1 })
		nw2(p)
		W.KH.DownT0 = function(q) return q.nw2.kh2sora_down or 0 end -- sh_soradown.lua's
		for _ = 1, 10 do W.tick({ [p] = { down = { [IN_JUMP] = true } } }) end
		local x, z = p.pos.x, p.pos.z
		check.eq(z > 1, true, "in the air")
		p.nw2.kh2sora_down = 100
		for _ = 1, 60 do W.tick({ [p] = { y = 1, down = { [IN_ATTACK] = true } } }) end
		check.eq(p.pos.z, z); check.eq(p.pos.x, x); check.eq(p:GetMode(), 0); check.eq(p:GetKS_atk_latch(), false)
		check.eq(p.kh2sora_held_form, nil, "his form is gone (KH2 reverts)")
	end
end)

check.run("D-BOSS-80, review: he hangs in deep water, on a ladder and in noclip too, where the engine moves a living one", function()
	for _, server in ipairs({ true, false }) do
		for _, how in ipairs({ "water", "noclip" }) do
			local W = world(server)
			local p = W.player({ id = 1 })
			nw2(p)
			W.KH.DownT0 = function(q) return q.nw2.kh2sora_down or 0 end
			for _ = 1, 5 do W.tick({ [p] = {} }) end
			if how == "water" then W.water = function() return true end else p.GetMoveType = function() return 8 end end
			local mv = { SetVelocity = function(s, v) s.v = v end, KeyDown = function() return false end, GetUpSpeed = function() return 0 end, GetOrigin = function() return p.pos or p:GetPos() end, GetVelocity = function(s) return s.v or Vector(0, 0, 0) end, GetForwardSpeed = function() return 0 end, GetSideSpeed = function() return 0 end, KeyPressed = function() return false end }
			local hook_ = W.hooks["Move/kh2sora_move"]
			check.eq(hook_(p, mv), nil, "the engine's")
			p.nw2.kh2sora_down = 100
			check.eq(hook_(p, mv), true, how); check.eq(mv.v.z, 0); check.eq(p:GetMode(), 0)
			p.Alive = function() return false end
			check.eq(hook_(p, mv), nil, "dead: GMod's")
		end
	end
end)

check.run("Data Axel plan Task 7b, fix 1: one who is held in deep water, noclip or on a ladder is held there too; free, the engine moves him", function()
	for _, server in ipairs({ true, false }) do
		for _, how in ipairs({ "water", "noclip", "ladder" }) do
			local W = world(server)
			local p = W.player({ id = 1 })
			nw2(p)
			W.KH.BossHolding = function(q) return (q.nw2.kh2sora_cap or 0) > 0 end
			for _ = 1, 5 do W.tick({ [p] = {} }) end
			if how == "water" then W.water = function() return true end else p.GetMoveType = function() return how == "noclip" and 8 or 9 end end
			local mv = { SetVelocity = function(s, v) s.v = v end, KeyDown = function() return false end, GetUpSpeed = function() return 0 end, GetOrigin = function() return p.pos or p:GetPos() end, GetVelocity = function(s) return s.v or Vector(0, 0, 0) end, GetForwardSpeed = function() return 0 end, GetSideSpeed = function() return 0 end, KeyPressed = function() return false end }
			local hook_ = W.hooks["Move/kh2sora_move"]
			check.eq(hook_(p, mv), nil, how .. ": the engine's")
			p.nw2.kh2sora_cap = 252
			check.eq(hook_(p, mv), true, how .. ": held"); check.eq(mv.v.z, 0)
			p.nw2.kh2sora_cap = 0
			check.eq(hook_(p, mv), nil, how .. ": free again")
			p.nw2.kh2sora_cap = 252
			p.Alive = function() return false end
			check.eq(hook_(p, mv), nil, "dead: GMod's")
		end
	end
end)

check.run("T7 fix: sh_move.lua leaves sh_keyblade.lua's KH2Sora.HeldSlot alone", function()
	local W = world(true)
	check.eq(W.KH.HeldSlot, nil, "KH2Sora.HeldSlot is the form-slot Keyblade (sh_keyblade.lua), not the boss hold")
	check.eq(type(W.KH.BossHeld), "function", "the boss hold reader has its own name")
end)

-- fix round 1 (M1): the server lets a held player go when no live fight holds him (sv_boss.lua refreshed mid-hold); the
-- client (predicted) follows the NW2 value and does not ask
check.run("T7 fix M1: held with no fight holding him: let go on the server", function()
	for _, how in ipairs({ "nofight", "nofile" }) do
		local W = world(true)
		local freed = {}
		if how == "nofight" then
			W.KH.BossHolding = function() return false end
			W.KH.BossUnhold = function(q, why) freed[#freed + 1] = why; q.nw2.kh2sora_cap = 0 end
		end
		local p = W.player({ id = 1 })
		nw2(p)
		for _ = 1, 5 do W.tick({ [p] = {} }) end
		p.nw2.kh2sora_cap = 253
		local x0 = p.pos.x
		for _ = 1, 20 do W.tick({ [p] = { y = 1 } }) end
		check.eq(p.nw2.kh2sora_cap, 0, how .. ": let go")
		check.eq(p.pos.x ~= x0 or p.pos.y ~= 0, true, how .. ": he walks")
		if how == "nofight" then check.eq(table.concat(freed, ","), "nofight", "BossUnhold once, why=nofight") end
		check.eq(W.count("MOVE held"), 0, how .. ": never held")
	end
	local C = world(false) -- the client: holds while the NW2 value says so
	local q = C.player({ id = 1 })
	nw2(q)
	for _ = 1, 5 do C.tick({ [q] = {} }) end
	q.nw2.kh2sora_cap = 253
	for _ = 1, 5 do C.tick({ [q] = { y = 1 } }) end
	check.eq(q.nw2.kh2sora_cap, 253, "client: no let go of its own")
end)

-- fix round 2 (N1): the saved form comes back only while the form is still his: held in Valor -> he leaves Sora (become 0:
-- the gauge cleared, KS_form 0) -> become 1 -> base Sora. The server asks the gauge (ply.kh2sora_drive), the client KS_form
check.run("T7 fix N1: held in Valor, become 0, become 1: base form", function()
	for _, server in ipairs({ true, false }) do
		local W = world(server)
		W.KH.BossHolding = function(q) return q.nw2.kh2sora_cap ~= nil and q.nw2.kh2sora_cap > 0 end
		local p = W.player({ id = 1 })
		nw2(p)
		drive(W, p, 1)
		p.kh2sora_drive = { form = 1 } -- sv_drive.lua's gauge
		check.eq(p:GetKS_form(), 1)
		p.nw2.kh2sora_cap = 253
		for _ = 1, 5 do W.tick({ [p] = {} }) end
		-- become 0 (sh_player_class.lua): the Sora vars zeroed, DriveReset("off") clears the gauge; outOne lets go
		p.kh2sora_drive = nil
		p:SetKS_form(0); p:SetMode(0)
		p.nw2.kh2sora_cap = 0
		-- become 1: the next step is a fresh state
		for _ = 1, 5 do W.tick({ [p] = {} }) end
		check.eq(p:GetKS_form(), 0, (server and "server" or "client") .. ": no form without a gauge")
		check.eq(p.kh2sora_held_form, nil, "the saved form is used up")
	end
	-- the gauge has another form (reverted, then a new Drive while held is not possible: any mismatch) -> base, no stale form
	local W = world(true)
	W.KH.BossHolding = function(q) return q.nw2.kh2sora_cap ~= nil and q.nw2.kh2sora_cap > 0 end
	local p = W.player({ id = 1 })
	nw2(p)
	drive(W, p, 1)
	p.kh2sora_drive = { form = 0 }
	p.nw2.kh2sora_cap = 253
	for _ = 1, 5 do W.tick({ [p] = {} }) end
	p.nw2.kh2sora_cap = 0
	for _ = 1, 5 do W.tick({ [p] = {} }) end
	check.eq(p:GetKS_form(), 0, "the gauge's form ended while held: base")
end)

-- lock-on and the hold (live 2026-12-21 r4 / r6: kept after some holds, gone after others). EXE runs through the clash (its camera's
-- evtp row 0xB leaves the player controllable, DATA 03system) and drops the lock at once: the boss is attached to him (EXE). Nothing
-- gives it back; he presses again. A fighter who is not held keeps his.
check.run("a hold drops the held fighter's lock, whatever the boss's switches say when he is let go; a new press locks again", function()
	for _, server in ipairs({ true, false }) do
		for _, n in ipairs({ 1, 4, 8 }) do
			local W = world(server)
			W.KH.BossHolding = function(q) return (q.nw2.kh2sora_cap or 0) > 0 end
			local b = W.box({ pos = V(80, 0, 0) })
			b.kh2sora_boss = true
			local bits = 0
			b.GetBodyBits = function() return bits end
			local ps, press, none = {}, {}, {}
			for i = 1, n do
				local p = W.player({ id = i, pos = V(0, (i - 1) * 20, 0) })
				nw2(p); ps[i] = p
			end
			for i, p in ipairs(ps) do press[p], none[p] = { down = { [IN_ALT1] = true } }, {} end
			local cands = W.KH.TargetCands
			W.KH.TargetCands = function(...) -- (the other players are friends)
				local c, by = cands(...)
				for i = #c, 1, -1 do if c[i].ent ~= b then by[c[i].id] = nil; table.remove(c, i) end end
				return c, by
			end
			for _ = 1, 5 do W.tick(none) end
			for _ = 1, 2 do W.tick(press) end
			for _ = 1, 4 do W.tick(none) end
			local tag = (server and "server" or "client") .. " n=" .. n
			for _, p in ipairs(ps) do check.eq(p:GetLockTarget(), b, tag .. ": locked") end
			-- FOOTAGE (Data Axel, 55.0 .. 55.6 s): Burst Frontier holds him with Axel far away: the lock stays (EXE asks for the attach)
			ps[1].nw2.kh2sora_cap = 252
			for _ = 1, 10 do W.tick(none) end
			check.eq(ps[1]:GetLockTarget(), b, tag .. ": held from afar: locked")
			-- FOUND Xal1: held by his command's Jump while he takes off (flag 5): no lock any more
			bits = 7; W.tick(none); check.eq(ps[1]:GetLockTarget(), NULL, tag .. ": he is away: no lock"); check.eq(ps[1]:GetAutoTarget(), NULL)
			bits, ps[1].nw2.kh2sora_cap = 0, 0
			for _ = 1, 20 do W.tick(none) end
			W.tick(press); for _ = 1, 4 do W.tick(none) end
			for _, p in ipairs(ps) do if p:GetLockTarget() ~= b then W.tick({ [p] = press[p] }); for _ = 1, 4 do W.tick(none) end end end
			check.eq(ps[1]:GetLockTarget(), b, tag .. ": pressed: locked"); for _, p in ipairs(ps) do check.eq(p:GetLockTarget(), b) end
			ps[1].nw2.kh2sora_cap, bits = 253, 32
			W.tick(none)
			check.eq(ps[1]:GetLockTarget(), NULL, tag .. ": he hangs on him: no lock"); check.eq(ps[1]:GetAutoTarget(), NULL)
			for _ = 1, 20 do W.tick(none) end
			ps[1].nw2.kh2sora_cap, bits = 0, 0
			for _ = 1, 20 do W.tick(none) end
			check.eq(ps[1]:GetLockTarget(), NULL, tag .. ": let go: not given back")
			for i = 2, n do check.eq(ps[i]:GetLockTarget(), b, tag .. ": another fighter keeps his") end
			W.tick({ [ps[1]] = press[ps[1]] }); for _ = 1, 4 do W.tick(none) end
			check.eq(ps[1]:GetLockTarget(), b, tag .. ": pressed again")
			if server then check.eq(W.count("LOCK off reason=held"), 2, "said once each") end
		end
	end
end)

check.run("D-BOSS-547: held by one of the four new bosses who is not attached to him: KH2 goes on aiming (EXE): the auto target follows, the lock-on press counts once; attached to him: none; an older boss: as before", function()
	for _, server in ipairs({ true, false }) do
		for _, name in ipairs({ "xaldin", "axel" }) do
			local new, tag = name == "xaldin", name .. (server and " server" or " client")
			local W = world(server)
			W.KH.BossHolding = function(q) return (q.nw2.kh2sora_cap or 0) > 0 end
			local b = W.box({ pos = V(4000, 0, 0) })
			local bits = 0
			b.kh2sora_boss = true; b.GetBossName = function() return name end; b.GetBodyBits = function() return bits end
			local p = W.player({ id = 1, pos = V(0, 0, 0) }); nw2(p)
			W.KH.BossOf = function() return b end
			local cands = W.KH.TargetCands -- (attached: no candidate, sh_target.lua kindOf)
			W.KH.TargetCands = function(...) if bits == 32 then return {}, {} end return cands(...) end
			local press, none = { [p] = { down = { [IN_ALT1] = true } } }, { [p] = {} }
			for _ = 1, 5 do W.tick(none) end
			check.eq(p:GetAutoTarget(), NULL, tag .. ": too far off")
			p.nw2.kh2sora_cap = 252
			W.tick(none); b.pos = V(60, 0, 0)
			for _ = 1, 3 do W.tick(none) end
			check.eq(p:GetAutoTarget(), new and b or NULL, tag .. ": he comes near while Sora is held")
			for _ = 1, 6 do W.tick(press) end
			check.eq(p:GetLockTarget(), new and b or NULL, tag .. ": the press, held for six commands, once")
			for _ = 1, 4 do W.tick(none) end
			for _ = 1, 3 do W.tick(press) end
			check.eq(p:GetLockTarget(), NULL, tag .. ": a second press lets go")
			for _ = 1, 4 do W.tick(none) end
			for _ = 1, 3 do W.tick(press) end
			bits = 32; for _ = 1, 3 do W.tick(none) end
			check.eq(p:GetLockTarget(), NULL, tag .. ": attached: no lock"); check.eq(p:GetAutoTarget(), NULL, tag)
		end
	end
end)

-- after his own Jump there is no lock (flag 5; EXE: nothing takes it anew but the button), and Sora's Jumps have carried him far up (seen: 1196 units over him)
check.run("D-BOSS-672: the lock-on press works at once while a Jump holds him, from 3000 units over Xaldin too, and the lock lasts; Axel: as before", function()
	for _, server in ipairs({ true, false }) do
		for _, name in ipairs({ "xaldin", "axel" }) do
			local W = world(server)
			W.KH.BossHolding = function(q) return (q.nw2.kh2sora_cap or 0) > 0 end
			local b = W.box({ pos = V(0, 0, -3000) })
			b.kh2sora_boss = true; b.GetBossName = function() return name end; b.GetBodyBits = function() return 0 end
			local p = W.player({ id = 1, pos = V(0, 0, 0) }); nw2(p); p.nw2.kh2sora_cap = 253
			W.KH.BossOf = function() return b end
			local cands = W.KH.TargetCands -- (.afar as sh_target.lua says it: tests/test_bosstarget.lua)
			W.KH.TargetCands = function(...) local c, by = cands(...); for _, r in ipairs(c) do r.afar = name == "xaldin" or nil end return c, by end
			local press, none = { [p] = { down = { [IN_ALT1] = true } } }, { [p] = {} }
			for _ = 1, 20 do W.tick(none) end
			check.eq(p:GetLockTarget(), NULL, "not by itself")
			for _ = 1, 2 do W.tick(press) end
			for _ = 1, 30 do W.tick(none) end
			check.eq(p:GetLockTarget(), name == "xaldin" and b or NULL, name .. (server and " server" or " client"))
		end
	end
end)

-- Xigbar's room change: he stands beside Sora in the white, his flag 5 is off, the controls are not back (seen: the mark and the bar in the white)
check.run("D-BOSS-673: while the script has the controls no new target is taken, one he has stays; free and in a hold; Axel: as before", function()
	for _, server in ipairs({ true, false }) do
		for _, name in ipairs({ "xigbar", "axel" }) do
			for _, cap in ipairs({ 0, 253 }) do
				local W = world(server)
				local tag = name .. " " .. cap .. (server and " server" or " client")
				W.KH.BossHolding = function(q) return (q.nw2.kh2sora_cap or 0) > 0 end
				local b = W.box({ pos = V(60, 0, 0) })
				b.kh2sora_boss = true; b.GetBossName = function() return name end; b.GetBodyBits = function() return 0 end
				local p = W.player({ id = 1, pos = V(0, 0, 0) }); nw2(p); p.nw2.kh2sora_cap = cap
				W.KH.BossOf = function() return b end
				local new = name == "xigbar"
				p.nw2.kh2sora_nocontrol = true
				for _ = 1, 20 do W.tick({ [p] = {} }) end
				if new then check.eq(p:GetAutoTarget(), NULL, tag .. ": the script has the controls") end
				p.nw2.kh2sora_nocontrol = false
				for _ = 1, 4 do W.tick({ [p] = {} }) end
				local want = (new or cap == 0) and b or NULL
				check.eq(p:GetAutoTarget(), want, tag .. ": his own again")
				p.nw2.kh2sora_nocontrol = true
				for _ = 1, 4 do W.tick({ [p] = {} }) end
				check.eq(p:GetAutoTarget(), want, tag .. ": what he has stays")
			end
		end
	end
end)

check.run("a clash that is refused holds nobody: the lock stays", function()
	local W = world(true)
	W.KH.BossHolding = function() return false end
	local b, p = W.box({ pos = V(80, 0, 0) }), W.player({ id = 1 })
	nw2(p)
	for _ = 1, 5 do W.tick({ [p] = {} }) end
	for _ = 1, 2 do W.tick({ [p] = { down = { [IN_ALT1] = true } } }) end
	for _ = 1, 40 do W.tick({ [p] = {} }) end
	check.eq(p:GetLockTarget(), b)
end)

check.run("a hold leaves a lock on somebody else alone (an NPC, a duel's opponent): KH2 drops it for the attached boss only", function()
	for _, server in ipairs({ true, false }) do
		for _, kind in ipairs({ "npc", "player" }) do
			local W = world(server)
			W.KH.BossHolding = function(q) return (q.nw2.kh2sora_cap or 0) > 0 end
			local p, o = W.player({ id = 1 }), nil
			nw2(p)
			if kind == "npc" then o = W.box({ pos = V(80, 0, 0) }) else o = W.player({ id = 2, pos = V(80, 0, 0) }); nw2(o) end
			for _ = 1, 5 do W.tick({ [p] = {} }) end
			for _ = 1, 2 do W.tick({ [p] = { down = { [IN_ALT1] = true } } }) end
			for _ = 1, 4 do W.tick({ [p] = {} }) end
			check.eq(p:GetLockTarget(), o, kind .. ": locked")
			p.nw2.kh2sora_cap = 253; for _ = 1, 20 do W.tick({ [p] = {} }) end
			check.eq(p:GetLockTarget(), o, kind .. ": held")
			p.nw2.kh2sora_cap = 0; for _ = 1, 10 do W.tick({ [p] = {} }) end
			check.eq(p:GetLockTarget(), o, kind .. ": let go")
			check.eq(W.count("reason=held"), 0)
		end
	end
end)

check.run("the blow that ends a hold (D-BOSS-21): let go and struck in one tick = he is thrown, in his form; both realms", function()
	local Pack = require("kh2sora.core.loco_pack")
	for _, server in ipairs({ true, false }) do
		for _, form in ipairs({ 0, 1 }) do
			local W = world(server)
			W.KH.BossHolding = function(q) return (q.nw2.kh2sora_cap or 0) > 0 end
			local p = W.player({ id = 1 })
			nw2(p)
			if form > 0 then drive(W, p, form); p.kh2sora_drive = { form = form } else for _ = 1, 5 do W.tick({ [p] = {} }) end end
			p:SetKS_iframes(9); p:SetKS_guard_inv(40) -- from before the hold
			p.nw2.kh2sora_cap = 253
			for _ = 1, 30 do W.tick({ [p] = {} }) end
			check.eq(p:GetKS_iframes(), 0, "no invulnerable frame stands still through it"); check.eq(p:GetKS_guard_inv(), 0)
			p:SetHitReact(4); p:SetHitKs1(50); p:SetHitKs2(10); p:SetHitDir(V(1, 0, 0)); p:SetHitSeq(p:GetHitSeq() + 1)
			p.nw2.kh2sora_cap = 0
			local top, blow = 0, false
			for _ = 1, 20 do W.tick({ [p] = {} }); top = math.max(top, p.pos.z); blow = blow or Pack.mode_name(p:GetMode()) == "blow" end
			check.eq(blow, true, "thrown"); check.eq(top > 5, true, "up: " .. top); check.eq(p:GetKS_form(), form)
		end
	end
end)

check.run("KH2Sora.InAir: from the jump's first frame in the air to the landing; not standing, walking, nor with the engine moving him", function()
	for _, server in ipairs({ true, false }) do
		local W = world(server)
		local p = W.player({ id = 1 })
		nw2(p)
		check.eq(W.KH.InAir(p), false, "no state yet")
		for _ = 1, 10 do W.tick({ [p] = { y = 1 } }) end
		check.eq(W.KH.InAir(p), false, "he walks")
		local up, down = false, false
		for i = 1, 200 do
			W.tick({ [p] = { down = i < 4 and { [IN_JUMP] = true } or {} } })
			if p.pos.z > 1 then up = true; check.eq(W.KH.InAir(p), true, "at " .. p.pos.z) elseif up then down = true end
		end
		check.eq(up and down, true); check.eq(W.KH.InAir(p), false, "he stands again")
	end
	local Pack = require("kh2sora.core.loco_pack")
	local W = world(true)
	local p = W.player({ id = 1 })
	nw2(p)
	W.tick({ [p] = {} })
	for m, air in pairs({ fall = true, blow = true, airattack = true, airflinch = true, glide = true, idle = false, attack = false, flinch = false, blowland = false, land = false, guard = false, roll = false }) do
		p:SetMode(Pack.mode_id(m)); p:SetKS_atk(0)
		check.eq(W.KH.InAir(p), air, m)
	end
	p:SetMode(Pack.mode_id("roll")); p:SetKS_roll_air(true); check.eq(W.KH.InAir(p), true, "a roll over an edge")
	check.eq(world(true).KH.InAir({ GetMode = function() return 1 end }), false, "no Sora")
end)

check.run("held: E is dropped too, so he climbs into no vehicle; free: every key is his", function()
	IN_USE, IN_RELOAD = IN_USE or 32, IN_RELOAD or 8192 -- (GMod's numbers: move_stub.lua has none)
	local W = world(true)
	local p = W.player({ id = 1 })
	nw2(p)
	local fn = W.hooks["StartCommand/kh2sora_held"]
	local all = bit.bor(IN_ATTACK, IN_ATTACK2, IN_RELOAD, IN_USE, IN_JUMP)
	local function cmd()
		local c = { b = all }
		c.GetButtons, c.SetButtons = function() return c.b end, function(_, v) c.b = v end
		fn(p, c); return c.b
	end
	check.eq(cmd(), all, "free"); p.nw2.kh2sora_cap = 252; check.eq(cmd(), IN_JUMP, "held")
end)
