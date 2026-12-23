-- fx final-review fixes (2026-12-12): I1 hit sound position with fx off, I2 P5 water refresh behind the fx switch, I3 the
-- wall rebound predicted from the server's gen/blade.lua in both realms, I4 what counts as a wall for the BG line, M6.
-- Pure Lua: core units + source scans (no GMod).
local check = require("lib.check")
local SndEvent = require("kh2sora.core.sndevent")
local WallHit = require("kh2sora.core.wallhit")

local function slurp(path)
	local f = assert(io.open(path, "rb"), "cannot open " .. path)
	local s = f:read("*a"):gsub("\r", "") -- CRLF or LF checkout: the same text
	f:close()
	return s
end

local function strip_comments(s)
	return (s:gsub("%-%-[^\n]*", ""))
end

local LUA = "addon/kh2sora/lua/"

-- I1: the hit SE plays at the sphere centre (main) unless fx is on (then at the spark's contact point)
check.run("i1_hit_pos_fx_off_is_main", function()
	local pos, at = { x = 1 }, { x = 2 }
	check.eq(SndEvent.hit_pos(pos, at, false), pos, "fx off: h.pos (main)")
	check.eq(SndEvent.hit_pos(pos, at, true), at, "fx on: the contact point")
	check.eq(SndEvent.hit_pos(pos, nil, true), pos, "fx on, no contact point: h.pos")
end)

check.run("i1_sv_combat_passes_pos_first", function()
	local src = strip_comments(slurp(LUA .. "kh2sora/sv_combat.lua"))
	check.eq(src:find("SoundSrv.hit(h.at", 1, true), nil, "no h.at as the sound position")
	check.eq(src:find("SoundSrv.hit(h.pos, row, not sw.melee, ply, h.win.atkp, h.at, refused, h.atYaw, h.rel, h.ball, h.hand ~= nil and h.hand:sub(-2) == \"_l\", h.bvol ~= nil or h.win.r ~= nil, h.form)", 1, true) ~= nil, true,
		"h.pos first, then the contact point (and iframehit: no spark on a refused hit)")
	local snd = strip_comments(slurp(LUA .. "kh2sora/sv_sound.lua"))
	check.eq(snd:find("SndEvent.hit_pos(", 1, true) ~= nil, true, "sv_sound picks the position with SndEvent.hit_pos")
end)

-- I2: feature off = main: no render-target query, no SetupBones per Sora part draw
check.run("i2_water_refresh_gated_by_fx", function()
	local src = strip_comments(slurp(LUA .. "kh2sora/cl_parts.lua"))
	check.eq(src:find("local rtPass = fxOn() and waterPass()", 1, true) ~= nil, true, "fx gate before waterPass")
	check.eq(src:find("kh2sora_feature_fx", 1, true) ~= nil, true, "reads the fx switch")
end)

-- I3: gen/blade.lua goes to clients like gen/combat.lua; sh_move reads only the LUA path (= the server's file) and the
-- client predicts only when the server says it has the data
check.run("i3_blade_sent_and_shared", function()
	local init = strip_comments(slurp(LUA .. "autorun/kh2sora_init.lua"))
	check.eq(init:find('AddCSLuaFile("kh2sora/gen/blade.lua")', 1, true) ~= nil, true, "blade.lua sent to clients")
	local mv = strip_comments(slurp(LUA .. "kh2sora/sh_move.lua"))
	check.eq(mv:find('"GAME"', 1, true), nil, "sh_move never reads the client's own GAME path")
	check.eq(mv:find('SetGlobalBool("kh2sora_wall_data"', 1, true) ~= nil, true, "server publishes its wall data")
	check.eq(mv:find('GetGlobalBool("kh2sora_wall_data"', 1, true) ~= nil, true, "client predicts only with it")
end)

-- M6: one log line per realm when the rebound is off for missing blade data
check.run("m6_wall_no_data_logged", function()
	local mv = slurp(LUA .. "kh2sora/sh_move.lua")
	check.eq(mv:find("WALL off: no blade data", 1, true) ~= nil, true, "log line")
end)

-- I4: KH2's attack BG line cast (EXE mode 4) only takes BG polygons whose
-- attribute has bit 0x80; GMod maps have no such flag: walls = not floor / ceiling, above step height (GUESS)
local function tr(hit, nz, z, solid)
	return { Hit = hit, StartSolid = solid or false, HitNormal = { z = nz }, HitPos = { z = z } }
end

check.run("i4_wall_vertical_counts", function()
	check.eq(WallHit.is_wall(tr(true, 0, 40), 0, 18), true, "vertical wall at chest height")
	check.eq(WallHit.is_wall(tr(true, 0.5, 40), 0, 18), true, "steep (60 deg) face: a wall")
end)

check.run("i4_floor_ramp_ceiling_not_wall", function()
	local ok, why = WallHit.is_wall(tr(true, 1, 0), 0, 18)
	check.eq(ok, false, "flat floor")
	check.eq(why, "floor", "reason")
	check.eq(WallHit.is_wall(tr(true, 0.87, 30), 0, 18), false, "30 deg ramp ahead (walkable)")
	check.eq(WallHit.is_wall(tr(true, 0.7, 30), 0, 18), false, "walkable limit itself")
	check.eq(WallHit.is_wall(tr(true, -1, 70), 0, 18), false, "ceiling")
end)

check.run("i4_step_riser_not_wall", function()
	local ok, why = WallHit.is_wall(tr(true, 0, 10), 0, 18)
	check.eq(ok, false, "stair riser below step height")
	check.eq(why, "step", "reason")
	check.eq(WallHit.is_wall(tr(true, 0, 118), 100, 18), true, "feet at 100, contact 18 above: a wall")
	check.eq(WallHit.is_wall(tr(true, 0, 117.9), 100, 18), false, "just below step height")
end)

check.run("i4_no_hit_or_start_solid", function()
	check.eq(WallHit.is_wall(tr(false, 0, 40), 0, 18), false, "no hit")
	local ok, why = WallHit.is_wall(tr(true, 0, 40, true), 0, 18)
	check.eq(ok, false, "start solid: the caller retries from the body axis")
	check.eq(why, "start_solid", "reason")
	check.eq(WallHit.is_wall(nil, 0, 18), false, "no trace")
end)

check.run("i4_sh_move_uses_is_wall", function()
	local mv = strip_comments(slurp(LUA .. "kh2sora/sh_move.lua"))
	check.eq(mv:find("tr.Hit or tr.StartSolid", 1, true), nil, "no raw Hit/StartSolid rebound")
	check.eq(mv:find("WallHit.is_wall(", 1, true) ~= nil, true, "uses WallHit.is_wall")
end)

-- found live in this wave (srcds + remote clients): core/wallhit.lua was never AddCSLuaFile'd, so on a dedicated / remote
-- client sh_move.lua failed to load ("kh2sora/core/wallhit.lua did not load"). Every core file a shared or client file
-- includes must be sent.
check.run("every_client_include_is_sent", function()
	local init = strip_comments(slurp(LUA .. "autorun/kh2sora_init.lua"))
	local sent = {}
	for p in init:gmatch('AddCSLuaFile%("([%w_/%.]+)"%)') do sent[p] = true end
	local files = {}
	local ls = io.popen('dir /b "addon\\kh2sora\\lua\\kh2sora"')
	for name in ls:lines() do
		if name:match("^sh_.*%.lua$") or name:match("^cl_.*%.lua$") then files[#files + 1] = name end
	end
	ls:close()
	check.eq(#files > 10, true, "found the shared / client files")
	for _, name in ipairs(files) do
		local src = strip_comments(slurp(LUA .. "kh2sora/" .. name))
		for p in src:gmatch('[%(,]%s*"(kh2sora/core/[%w_]+%.lua)"') do
			check.eq(sent[p], true, name .. " includes " .. p .. ": AddCSLuaFile it")
		end
	end
end)

-- guesses2-ghidra 10: which spark a blocked hit shows: the full deflect (BlockSeq) system.11, the spark-only one (SparkSeq)
-- system.13. A source scan of the glue (the trigger rule itself = FxPick.guard_step, tests/test_fxpick.lua).
check.run("deflect_spark_elements", function()
	local src = strip_comments(slurp(LUA .. "kh2sora/cl_fx.lua"))
	check.eq(src:find('local GUARD_ELEM = "sys11"', 1, true) ~= nil, true)
	check.eq(src:find('local SPARK_ELEM = "sys13"', 1, true) ~= nil, true)
	check.eq(src:find("guardSpark(ply, seq, GUARD_ELEM, ply:GetBlockDir())", 1, true) ~= nil, true, "BlockSeq -> system.11")
	check.eq(src:find("guardSpark(ply, sseq, SPARK_ELEM, ply:GetSparkDir())", 1, true) ~= nil, true, "SparkSeq -> system.13")
	check.eq(src:find("FxPick.guard_step(s.sseq, sseq, dorm)", 1, true) ~= nil, true, "the same first sight / dormant rule")
end)

-- fxfix N1: the "contact at least a step above the feet" rule is for a grounded Sora only (stair risers); an airborne
-- swing touching a real wall low must still rebound, floor / ramp (normal z) still never
check.run("n1_airborne_low_wall_rebounds", function()
	check.eq(WallHit.is_wall(tr(true, 0, 10), 0, 18, false), true, "airborne, low vertical wall: a wall")
	check.eq(WallHit.is_wall(tr(true, 0, 10), 0, 18, true), false, "grounded, same contact: a riser")
	check.eq(WallHit.is_wall(tr(true, 1, 0), 0, 18, false), false, "airborne swing near flat floor")
	check.eq(WallHit.is_wall(tr(true, 0.87, 5), 0, 18, false), false, "airborne swing near a ramp")
end)
