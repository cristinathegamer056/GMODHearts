-- Tests for core/netvars.lua (phase 3 task 8): every NetworkVar the Sora player class declares (fixed vars + Pack.FIELDS
-- + the move glue's own), slots per type unique and within GMod's 32 per type (PUBLIC: wiki Entity:NetworkVar).
local check = require("lib.check")
local NetVars = require("kh2sora.core.netvars")
local Pack = require("kh2sora.core.loco_pack")

check.run("test_netvar_budget", function()
	local list = NetVars.list()
	local used, names, count = {}, {}, {}
	for _, v in ipairs(list) do
		local ty, slot, name = v[1], v[2], v[3]
		check.eq(names[name], nil, "name declared twice: " .. name)
		names[name] = true
		used[ty] = used[ty] or {}
		check.eq(used[ty][slot], nil, ty .. " slot used twice: " .. slot)
		used[ty][slot] = true
		check.eq(slot >= 0 and slot < NetVars.MAX_PER_TYPE, true, name .. " slot " .. slot .. " out of 0..31")
		count[ty] = (count[ty] or 0) + 1
	end
	check.eq(NetVars.MAX_PER_TYPE, 32)
	for ty, n in pairs(count) do
		check.eq(n <= 32, true, ty .. " uses " .. n .. " slots")
		check.eq(NetVars.count()[ty], n)
	end
end)

check.run("test_netvar_fields", function()
	local names = {}
	for _, v in ipairs(NetVars.list()) do names[v[3]] = v[1] end
	-- every packed Loco field has a var (mode / gfr / yaw / vel ride in Mode / ModeGFR / Yaw / Vel)
	for _, f in ipairs(Pack.FIELDS) do
		local n = f[1]
		if not ({ mode = 1, gfr = 1, yaw = 1, vx = 1, vy = 1, vz = 1 })[n] then
			check.eq(names["KS_" .. n], f[2], "KS_" .. n)
		end
	end
	check.eq(names.KS_connected, "Bool") -- the server's hit bit (Task 9 writes it)
	check.eq(names.AutoTarget, "Entity")
	check.eq(names.LockTarget, "Entity")
	check.eq(names.AutoHold, "Int")
	check.eq(names.KS_atk_latch, "Bool")
	check.eq(names.KS_lock_latch, "Bool")
	check.eq(names.KS_sw_latch, "Int")
	check.eq(names.HitDir, "Vector")
	check.eq(names.SparkSeq, "Float") -- a counter in a Float slot: one Int slot is left (guesses2-ghidra 10 deflect spark)
	check.eq(names.SparkDir, "Vector")
	check.eq(names.Burnt, "Vector") -- a counter too: Int and Float have one slot left each
	check.eq(names.Mode, "Int")
end)

-- Phase 3 task 12: on death / respawn / become every Loco and glue var goes back to its fresh value (nothing left in
-- attack mode, the combo counters, the command lock, the swing id and the latches cleared). The hit queue is not in
-- the list (sh_player_class.lua sets HitDone = HitSeq), nor the Vector / Entity vars (set there too).
check.run("test_netvar_reset", function()
	local r = NetVars.reset_values()
	local byName = {}
	for _, v in ipairs(r) do
		check.eq(byName[v[1]], nil, "reset twice: " .. v[1])
		byName[v[1]] = { v[2] }
	end
	local types = {}
	for _, v in ipairs(NetVars.list()) do types[v[3]] = v[1] end
	-- every KS_ var is in it, with a value of its type
	for _, f in ipairs(NetVars.MOVE_VARS) do
		local n = "KS_" .. f[1]
		check.eq(byName[n] ~= nil, true, n .. " not reset")
		local want = (f[2] == "Bool") and "boolean" or "number"
		check.eq(type(byName[n][1]), want, n .. " type")
	end
	for _, n in ipairs({ "KS_atk", "KS_d74", "KS_d75", "KS_cmd_lock", "KS_swing", "KS_sw_latch", "KS_iframes" }) do
		check.eq(byName[n][1], 0, n)
	end
	for _, n in ipairs({ "KS_connected", "KS_atk_latch", "KS_lock_latch", "KS_jump_latch", "KS_roll_latch" }) do
		check.eq(byName[n][1], false, n)
	end
	check.eq(byName.KS_land_age[1], -1, "KS_land_age (Loco.new: -1 = no touchdown)")
	check.eq(byName.Mode[1], 0, "Mode 0 = no Loco state (Move starts a fresh one)")
	check.eq(byName.ModeGFR[1], 0)
	check.eq(byName.ClockFrac[1], 0)
	check.eq(byName.AutoHold[1], 0)
	for _, n in ipairs({ "HitSeq", "HitDone", "HitReact", "HitDir", "Vel", "LockTarget", "AutoTarget", "Yaw" }) do
		check.eq(byName[n], nil, n .. " is set by the caller")
	end
	for n in pairs(byName) do check.eq(types[n] ~= nil, true, n .. " is not a declared var") end
end)

-- weapons task 4: the gun facing's var, and the Float budget still within 32
check.run("test_netvar_gun_face", function()
	local names = {}
	for _, v in ipairs(NetVars.list()) do names[v[3]] = v[1] end
	check.eq(names.KS_gun_face, "Float")
	check.eq(NetVars.count().Float <= 32, true, "Float slots " .. NetVars.count().Float)
end)

-- guard task 3: the block queue (BlockSeq / BlockDir, set by the caller like the hit queue) and the packed guard fields
check.run("test_netvar_guard", function()
	local names = {}
	for _, v in ipairs(NetVars.list()) do names[v[3]] = v[1] end
	check.eq(names.BlockSeq, "Int")
	check.eq(names.BlockDir, "Vector")
	check.eq(names.KS_guard_inv, "Int")
	check.eq(names.KS_block_done, "Int")
	local reset = {}
	for _, v in ipairs(NetVars.reset_values()) do reset[v[1]] = v[2] end
	check.eq(reset.KS_guard_inv, 0)
	check.eq(reset.KS_block_done, 0)
	check.eq(reset.BlockSeq, nil, "BlockSeq is not reset (KS_block_done = BlockSeq drops a queued block)")
	check.eq(reset.BlockDir, nil)
	local c = NetVars.count()
	check.eq(c.Int <= 32 and c.Vector <= 32, true, "Int " .. c.Int .. " Vector " .. c.Vector)
end)

-- s7 combo-smooth: the battle mode's state rides in KS_bmode / KS_btimer / KS_bgrace (reset as an area load: field,
-- timer 0, grace = Params.bstanceGrace), the yaw before the last step in YawPrev
check.run("test_netvar_s7_stance_yawprev", function()
	local Params = require("kh2sora.core.params")
	local types = {}
	for _, v in ipairs(NetVars.list()) do types[v[3]] = v[1] end
	check.eq(types.KS_bmode, "Int")
	check.eq(types.KS_btimer, "Int")
	check.eq(types.KS_bgrace, "Int")
	check.eq(types.YawPrev, "Float")
	local r = {}
	for _, v in ipairs(NetVars.reset_values()) do r[v[1]] = v[2] end
	check.eq(r.KS_bmode, 0)
	check.eq(r.KS_btimer, 0)
	check.eq(r.KS_bgrace, Params.bstanceGrace.value)
end)

-- drive task 6 (R4 / R5): the packed form, the Drive queue's done seq, the High Jump choice, the pending form
check.run("test_netvar_drive", function()
	local types = {}
	for _, v in ipairs(NetVars.list()) do types[v[3]] = v[1] end
	check.eq(types.KS_form, "Int"); check.eq(types.KS_drive_done, "Int"); check.eq(types.KS_hjump, "Bool")
	check.eq(types.KS_drive_to, "Float")
	check.eq(types.DriveDone, nil, "R4: no DriveDone var (KS_drive_done is it)")
	local r = {}
	for _, v in ipairs(NetVars.reset_values()) do r[v[1]] = v[2] end
	check.eq(r.KS_form, 0); check.eq(r.KS_drive_done, 0); check.eq(r.KS_hjump, false); check.eq(r.KS_drive_to, 0)
	local c = NetVars.count()
	-- main: Int 26 / Float 26 / Bool 12; Task 6 packed Int 2 / Float 1 / Bool 1; Task 7 adds Int 3 / Float 2 (below)
	check.eq(c.Int, 31); check.eq(c.Float, 31); check.eq(c.Bool, 24) -- Bool: + Engine, EngineWet (sh_engmove.lua), + KS_hang_off (ledge grab); Float: + SparkSeq, KS_cast_latch (magic task 7); Bool: final task 4: + KS_gbank_l / _r, master task 4: + KS_adodge_ok, items: + ItemL1..4, limit task 7: + KS_rc_latch
end)

-- drive task 7: the server's Drive queue head (DriveSeq / DriveReq), the gauge points (DrivePts) and the form gauge
-- (FormLeft / FormTotal, GFR) for the HUD; none is reset with the Loco state (the caller owns them: R4 the queue is
-- dropped by KS_drive_done = DriveSeq, the gauge is kept across death)
check.run("test_netvar_drive_server", function()
	local types = {}
	for _, v in ipairs(NetVars.list()) do types[v[3]] = v[1] end
	check.eq(types.DriveSeq, "Int"); check.eq(types.DriveReq, "Int"); check.eq(types.DrivePts, "Int")
	check.eq(types.FormLeft, "Float"); check.eq(types.FormTotal, "Float")
	local r = {}
	for _, v in ipairs(NetVars.reset_values()) do r[v[1]] = true end
	for _, n in ipairs({ "DriveSeq", "DriveReq", "DrivePts", "FormLeft", "FormTotal" }) do
		check.eq(r[n], nil, n .. " is set by the caller")
	end
	local c = NetVars.count()
	for ty, n in pairs(c) do check.eq(n <= NetVars.MAX_PER_TYPE, true, ty .. " uses " .. n) end
	check.eq(c.Int, 31, "Int: one slot left (R4)"); check.eq(c.Float, 31)
end)

-- magic task 7: the latched spell shortcut; a Float slot (a small id), so the last Int slot stays free
check.run("test_netvar_cast", function()
	local types, r = {}, {}
	for _, v in ipairs(NetVars.list()) do types[v[3]] = v[1] end
	for _, v in ipairs(NetVars.reset_values()) do r[v[1]] = v[2] end
	check.eq(types.KS_cast_latch, "Float")
	check.eq(r.KS_cast_latch, 0)
end)

-- master task 4: Aerial Dodge's once-per-airtime bit (a Bool: the Int budget keeps its last slot)
check.run("test_netvar_adodge", function()
	local types, r = {}, {}
	for _, v in ipairs(NetVars.list()) do types[v[3]] = v[1] end
	for _, v in ipairs(NetVars.reset_values()) do r[v[1]] = v[2] end
	check.eq(types.KS_adodge_ok, "Bool"); check.eq(r.KS_adodge_ok, false)
	check.eq(NetVars.count().Int, 31, "the last Int slot stays free")
end)

-- limit task 7: the latched follow-up press; the MP pool has no NetworkVar (NW2, HUD only)
check.run("test_netvar_limit", function()
	local types, r = {}, {}
	for _, v in ipairs(NetVars.list()) do types[v[3]] = v[1] end
	for _, v in ipairs(NetVars.reset_values()) do r[v[1]] = v[2] end
	check.eq(types.KS_rc_latch, "Bool"); check.eq(r.KS_rc_latch, false)
	check.eq(types.MP, nil)
end)
