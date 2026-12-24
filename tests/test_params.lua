local check = require("lib.check")
local Params = require("kh2sora.core.params")

local want = {
	rollFrames = 52, rollKeepEnd = 34, rollFreeFrom = 36, rollRcFrom = 8, landNoActionEnd = 11,
	hitBackSmall = 200, pushFactor = 0.1, pushDecay = 0.9, pushStop = 1.0, airFlinchUp = 50,
	hitBackToJump = 0.048, blowUp = 24, blowSpeed = 40, blowMinXZ = 0.1, blowBrakeXZ = 0.8, blowBrakeUp = 0.8,
	blowFFrames = 28, blowBFrames = 26, blowFLandFrames = 50, blowBLandFrames = 52, blowFLoop = 8, blowBLoop = 6,
	flinchFrames = 70, flinchFreeFrom = 50, airFlinchFrames = 36, blowLandFreeFrom = 40, ksDefault = 32767,
}

check.run("test_params_phase2", function()
	for name, v in pairs(want) do
		local row = Params[name]
		check.eq(type(row), "table", name .. " exists")
		check.eq(row.value, v, name)
		check.eq(type(row.src) == "string" and row.src:match("^(EXE|DATA|PUBLIC|GUESS)") ~= nil
			or row.src:match("^EXE") ~= nil or row.src:match("^DATA") ~= nil
			or row.src:match("^PUBLIC") ~= nil or row.src:match("^GUESS") ~= nil, true, name .. " src tag")
	end
	local r = Params.rollIframes
	check.eq(type(r), "table", "rollIframes exists")
	local t = { 10, 16, 24, 32 }
	for i = 1, 4 do check.eq(r.value[i], t[i], "rollIframes[" .. i .. "]") end
	check.eq(#r.value, 4, "rollIframes length")
	check.eq(r.src:match("^DATA") ~= nil, true, "rollIframes src")
end)

-- Phase 3 combat rows (Task 2). edgeProbe (18 cm, phase 2 push probe) is NOT here: it is unchanged.
-- (Lua patterns have no alternation, so the tag check tests each prefix in turn.)
local function tagged(s)
	return type(s) == "string" and (s:match("^EXE") or s:match("^DATA") or s:match("^PUBLIC") or s:match("^GUESS")) ~= nil
end

local want3 = {
	comboGround = 3, comboAir = 3, finisherCount = 1, cmdLockAfterSwing = 8, turnNear = 50, turnStepMul = 2,
	soraPartUp = 70, soraMiddleUp = 105, soraPartR = 55, edgeDrop = 24, atkEdgeProbe = 85, sweepK = 1.5, soraStr = 2, soraDef = 2, keyAttack = 3,
	bladeG1R = 40, bladeG2R = 60,
	soraHp = 20, lockRange = 1200, lockRelease = 1500, autoRange = 300, autoUp = 435, autoDown = 50,
	autoHAdj = 0.4, autoInner = 0.25, autoTime = 60, tgtUp = 80, tgtR = 50, flickOn = 0.6, flickOff = 0.3,
}

check.run("test_params_phase3", function()
	for name, v in pairs(want3) do
		local row = Params[name]
		check.eq(type(row), "table", name .. " exists")
		check.eq(row.value, v, name .. " value")
		check.eq(tagged(row.src), true, name .. " src tag")
	end
	-- Blade offsets: flat number lists.
	local blades = {
		bladeG1D = { 0, -34, -40, -68 },
		bladeG2D = { 0, -34, -68 },
	}
	for name, list in pairs(blades) do
		local row = Params[name]
		check.eq(type(row), "table", name .. " exists")
		check.eq(#row.value, #list, name .. " length")
		for i = 1, #list do check.eq(row.value[i], list[i], name .. "[" .. i .. "]") end
		check.eq(row.unit, "cm", name .. " unit")
		check.eq(tagged(row.src), true, name .. " src tag")
	end
	-- Lock camera (kh2lockcam.hpp). Units are part of the contract: fraction, cm, cm, deg, cm, cm.
	local lockcam = {
		lockcamFraction = { 0.3, "fraction" }, lockcamChest = { 170, "cm" }, lockcamBody = { 100, "cm" },
		watchcamFraction = { 1, "fraction" },
		lockcamYawNudge = { 20, "deg" }, lockcamNear = { 300, "cm" }, lockcamDistStep = { 2, "cm" },
	}
	for name, vu in pairs(lockcam) do
		local row = Params[name]
		check.eq(type(row), "table", name .. " exists")
		check.eq(row.value, vu[1], name .. " value")
		check.eq(row.unit, vu[2], name .. " unit")
		check.eq(tagged(row.src), true, name .. " src tag")
	end
end)

-- Sound task 5: one EmitSound level row per class, all 75 dB (GUESS: the user's "like GMod's player sounds")
check.run("test_params_sound_levels", function()
	for _, name in ipairs({ "snd_level_step", "snd_level_swing", "snd_level_voice", "snd_level_hit" }) do
		local row = Params[name]
		check.eq(type(row), "table", name .. " exists")
		check.eq(row.value, 75, name .. " value")
		check.eq(row.unit, "dB", name .. " unit")
		check.eq(row.src:match("^GUESS") ~= nil, true, name .. " src tag")
	end
end)

-- Aerial Recovery plan task 1: the A212 / plyr rows (Hurt section)
check.run("test_params_aerialrec", function()
	local rows = {
		aerialRecH = { 100, "cm" }, aerialRecV = { 10, "cm/GFR" }, aerialRecAfter = { 16, "GFR" },
		aerialRecFrames = { 30, "GFR" }, aerialRecNoHitEnd = { 16, "GFR" }, aerialRecAirFrom = { 24, "GFR" },
		aerialRecParryEnd = { 16, "GFR" }, aerialRecParryR = { 80, "cm" }, aerialRecParryY = { 102.62, "cm" },
	}
	for name, vu in pairs(rows) do
		local row = Params[name]
		check.eq(type(row), "table", name .. " exists")
		check.eq(row.value, vu[1], name .. " value")
		check.eq(row.unit, vu[2], name .. " unit")
		check.eq(row.src:sub(1, 4), "DATA", name .. " src starts with DATA")
	end
	check.eq(Params.aerialRecParryY.src:find("GUESS-light", 1, true) ~= nil, true, "parry Y is GUESS-light")
end)

check.run("test_params_abil", function()
	local want = { abilAirPlusAir = 1, abilFinishPlusFin = 1, abilNegGround = -1, abilNegAir = -1, abilPlusMaxCopies = 3 }
	for name, v in pairs(want) do
		local row = Params[name]
		check.eq(type(row), "table", name .. " exists")
		check.eq(row.value, v, name)
		check.eq(row.src:match("^EXE") ~= nil or row.src:match("^GUESS") ~= nil, true, name .. " src")
	end
end)

-- support_a task 3
check.run("test_params_support", function()
	local want = { comboDamageUp = { 10, "DATA 03system sstm" }, airComboDamageUp = { 10, "EXE" },
		defenseMaster = { 0.25, "DATA 03system sstm" }, defenseMasterRatio = { 50, "DATA 03system sstm" },
		defenderUp = { 3, "DATA 03system sstm" }, onceMoreLo = { 10, "EXE" },
		onceMoreHi = { 39, "EXE" }, onceMoreStall = { 50, "GUESS" } }
	for name, w in pairs(want) do
		local row = Params[name]
		check.eq(type(row), "table", name .. " exists")
		check.eq(row.value, w[1], name)
		check.eq(row.src:sub(1, #w[2]), w[2], name .. " src")
	end
end)

-- aircombo2 task 4: Keyblade group 6 and KH2's hit-timer slots
check.run("test_params_rehit_g6", function()
	check.eq(Params.bladeG6R.value, 120, "bladeG6R")
	check.eq(Params.bladeG6R.unit, "cm", "bladeG6R unit")
	check.eq(#Params.bladeG6D.value, 1, "bladeG6D length")
	check.eq(Params.bladeG6D.value[1], -80, "bladeG6D[1]")
	check.eq(Params.bladeG6D.unit, "cm", "bladeG6D unit")
	for _, n in ipairs({ "bladeG6R", "bladeG6D" }) do
		check.eq(Params[n].src, "DATA W_EX010.mdlx collision type-6 row 15", n .. " src")
	end
	check.eq(Params.rehitSlots.value, 4, "rehitSlots")
	check.eq(Params.rehitSlots.src,
		"EXE (4 hit-timer slots per target; Dusklight abilair 8.1)", "rehitSlots src")
end)

-- drive task 4
check.run("test_params_drive", function()
	local want = { driveBarPoints = 100, driveMaxCap = 9, driveMaxMin = 3, driveEnemy = 0.75, mpDriveRate = 2.0,
		driveTime = 600, driveTimeRelax = 0.5, formBaseBars = 3, driveStart = 0 }
	for name, v in pairs(want) do
		check.eq(Params[name].value, v, name)
		check.eq(type(Params[name].src), "string", name .. " src")
	end
end)

-- master task 4: Aerial Dodge (growth 2), DATA 03system pref fmab rows 0..4 and the A160 slot
check.run("test_params_airdodge", function()
	local function row(n, want, unit)
		local r = Params[n]
		check.eq(type(r), "table", n)
		if type(want) == "table" then
			check.eq(table.concat(r.value, ","), table.concat(want, ","), n)
		else
			check.eq(r.value, want, n)
		end
		check.eq(r.unit, unit, n .. " unit"); check.eq(r.src:sub(1, 4), "DATA", n .. " src")
	end
	row("airDodgeHeight", { 145, 155, 200, 300, 1700 }, "cm"); row("airDodgeSpeed", { 18, 24, 30, 36, 36 }, "cm/GFR")
	check.eq(Params.drawReach.value, 125); check.eq(Params.drawReach.src:sub(1, 3), "EXE")
	row("airDodgeFree", 4, "GFR"); row("airDodgeFrames", 12, "GFR"); row("airDodgeLoop", 4, "GFR")
end)

-- magic task 1 = limit task 6
check.run("test_params_mp", function()
	local want = { mpStart = { 100, "DATA 00battle plrp Character 1 Id 0" }, mpChargeTime = { 3000, "DATA 03system prty" },
		mpChargeRate = { 1.0, "EXE" } }
	for name, w in pairs(want) do
		check.eq(Params[name] ~= nil, true, name)
		check.eq(Params[name].value, w[1], name)
		check.eq(Params[name].src:sub(1, #w[2]), w[2], name .. " src")
	end
end)

-- limit task 5
check.run("test_params_limit", function()
	check.eq(Params.limitRaves.value, 5); check.eq(Params.limitRaids.value, 3)
	local rows = { raidSpeed = 30, raidTurn = 0.087266, raidStraight = 120, raidRadius = 160, raidHeight = 120, judgmentRadius = 190,
		judgmentHeight = 150, judgmentWobble = 30, judgmentWobbleGfr = 20, lshotSpeed = 16, lshotTurn = 0.087266, lshotRadius = 80,
		lshotRange = 1000, lshotLetGo = 64, lshotWait = 6, lshotLife = 150, lshotLifeRand = 30, raidAtkp = 1866,
		judgmentAtkp = 1867, lshotAtkp = 1862 }
	for k, v in pairs(rows) do
		check.eq(Params[k].value, v, k); check.eq(Params[k].src:sub(1, 4), "DATA", k .. " src")
	end
	check.eq(Params.raidOut, nil); check.eq(Params.limitCatch, nil)
end)

-- wisdom task 4: momentum, Quick Run, the bullets, the Magic stat
check.run("test_params_wisdom", function()
	local rows = {
		prtyAccel = { 0, "DATA" }, prtyBrake = { 0, "DATA" }, qrunStopBrake = { 0.93, "DATA" }, qrunEndFrames = { 36, "DATA" },
		qrunFrames = { 60, "DATA" }, qrunHoldEnd = { 28, "DATA" }, qrunFromRoll = { 10, "DATA" },
		shotSpeed0 = { 20, "DATA" }, shotAccel = { 2, "DATA" }, shotSpeedMax = { 80, "DATA" }, shotTurn = { 0.031416, "DATA" },
		shotNear = { 100, "DATA" }, shotLife = { 24, "DATA" }, shotFade = { 8, "DATA" }, shotRadius = { 50, "DATA" },
		shotMaxLive = { 256, "GUESS" }, soraMag = { 6, "DATA" }, keyMag = { 1, "DATA" },
	}
	for name, vs in pairs(rows) do
		local row = Params[name]
		check.eq(type(row), "table", name .. " exists")
		check.eq(row.value, vs[1], name); check.eq(row.src:sub(1, #vs[2]), vs[2], name .. " src"); check.eq(type(row.unit), "string")
	end
	for name, list in pairs({ qrunTime = { 14, 18, 40, 40 }, qrunSpeed = { 30, 34, 38, 38 }, qrunBrake = { 0.94, 0.95, 0.96, 0.98 },
		qrunIframes = { 0, 8, 12, 16 } }) do
		for i = 1, 4 do check.eq(Params[name].value[i], list[i], name .. i) end
		check.eq(Params[name].src:sub(1, 4), "DATA", name)
	end
end)

-- Lua keeps the last of two equal keys without a word: a merge may leave a row twice (soraMag, keyMag, soraMiddleUp did)
check.run("test_params_no_key_twice", function()
	local seen, n, twice = {}, 0, {}
	for l in io.lines("addon/kh2sora/lua/kh2sora/core/params.lua") do
		for k in l:gsub("%-%-.*", ""):gmatch("([%a_][%w_]*)%s*=%s*{%s*value%s*=") do
			if seen[k] then twice[#twice + 1] = k end
			seen[k], n = true, n + 1
		end
	end
	local rows = 0
	for _, v in pairs(Params) do if type(v) == "table" and v.value ~= nil then rows = rows + 1 end end
	check.eq(table.concat(twice, " "), ""); check.eq(n, rows, "every row was read")
end)
