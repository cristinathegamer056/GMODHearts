-- cl_fx.lua's Think under small GMod stubs (no game): which Drive form effects stay decoded. Master review round 3 F6 / F7:
-- a form nobody wears is dropped after DRIVE_GRACE (180 s; fxsmooth), and a Sora out of this client's view (dormant: his NetworkVars
-- are old) does not count as wearing one.
local check = require("lib.check")

local function u16(v) v = v % 65536; return string.char(v % 256, math.floor(v / 256)) end
local function u32(v) return u16(v % 65536) .. u16(math.floor(v / 65536)) end
-- one KFX1 pack (stored) of one-frame, one-triangle elements
local function pack(names, flags)
	local body = string.char(flags or 0) .. u16(16384) .. u16(1) .. u32(65536) .. u32(65536) .. u32(65536) .. string.char(0)
		.. u16(1) .. string.char(255, 0, 0) .. u32(3) .. string.char(0) .. string.rep("\1", 54)
	local at = 8
	for _, n in ipairs(names) do at = at + 14 + #n end
	local head, data = "KFX1" .. u16(1) .. u16(#names), ""
	for _, n in ipairs(names) do
		head = head .. string.char(#n) .. n .. u32(at + #data) .. u32(#body) .. string.char(0) .. u32(#body)
		data = data .. body
	end
	return head .. data
end
local FILES = { ["fx/limit.dat"] = pack({ "limit.20", "limit.23", "limit.35", "limit.58" }), ["fx/drive.dat"] = pack({ "sora.15" }), ["fx/master.dat"] = pack({ "master.1", "master.2" }),
	["fx/vlight.dat"] = pack({ "valor.5" }, 2), ["fx/valor.dat"] = pack({ "valor.1" }), ["fx/ground.dat"] = pack({ "sora.30", "sora.31", "sora.42" }),
	["fx/air.dat"] = pack({ "sora.35" }) }
local GEN = {
	["kh2sora/gen/fx.lua"] = { frameHz = 60, elements = {} },
	["kh2sora/gen/blade.lua"] = { a300 = { win = { { 10, 14, 1, 1, 5 } } },
		a315 = { win = { { 32, 57, 911, 19, 25 } } }, a319 = { win = { { 14, 32, 162, 2, 0 } } } }, -- as the real file: its own body windows too
	["kh2sora/gen/valor_blade.lua"] = { r = { a304 = { win = { { 10, 14, 9, 1, 5 } } } }, l = { a300 = { win = { { 10, 14, 1, 1, 5 } } } } },
	["kh2sora/gen/bodyvol.lua"] = { motion = { a315 = { slot = 664, win = { { 32, 57, 911, 19 } } },
		a319 = { slot = 680, win = { { 20, 30, 1869, 21 }, { 14, 32, 406, 6 } } } } },
	["kh2sora/gen/anti_bodyvol.lua"] = { motion = { a300 = { slot = 604, win = { { 10, 14, 1, 6 } } } } },
	["kh2sora/gen/fxdrive.lua"] = {
		packs = { limit = { file = "fx/limit.dat" }, drive = { file = "fx/drive.dat" }, master = { file = "fx/master.dat" }, valor = { file = "fx/valor.dat" }, vlight = { file = "fx/vlight.dat" },
			ground = { file = "fx/ground.dat" }, air = { file = "fx/air.dat" } },
		ground = { a314 = { "sora.30", "sora.31" }, a315 = { "sora.30" } }, air = { a343 = { "sora.35" } }, bodyhit = { [2] = "sora.42" },
		pack_of = { ["limit.20"] = "limit", ["limit.23"] = "limit", ["limit.35"] = "limit", ["limit.58"] = "limit", ["sora.15"] = "drive", ["master.1"] = "master", ["master.2"] = "master", ["valor.1"] = "valor", ["valor.5"] = "vlight",
			["sora.30"] = "ground", ["sora.31"] = "ground", ["sora.42"] = "ground", ["sora.35"] = "air" },
		change = {}, revert = { "sora.15" }, triggers = { a314 = { { 24, "sora.31" }, { 28, "sora.30" } }, a343 = { { 0, "sora.35" } } },
		forms = { anti = { elements = { "sora.42" }, triggers = {}, hit = { [2] = "sora.42" } }, limit = { elements = { "limit.20" }, triggers = {}, code = { charge = "limit.20", shot = "limit.23", arcanum = { "limit.20", "limit.35" } } },
			master = { elements = { "master.1", "master.2" }, triggers = {} }, valor = { elements = { "valor.1" }, triggers = { entry = { { 0, "valor.5" } } } } },
	},
}
local anims = 0
local hooks, logs, now, players = {}, {}, 100, {}
local cv = { kh2sora_feature_fx = 1, kh2sora_feature_drive = 1, kh2sora_test_fxplain = 1 } -- (every corner by itself, but for lean_draw)
_G.CLIENT, _G.SERVER = true, false
_G.Vector = function(x, y, z)
	return { x = x, y = y, z = z, SetUnpacked = function(s, a, b, c) s.x, s.y, s.z = a, b, c end,
		ToScreen = function(s) return { x = 500 - s.y / s.x * 500, y = 500 - s.z / s.x * 500 } end } -- an eye at 0 that looks along x, 1000 x 1000, as far to the side as ahead
end
_G.GetConVar = function(n) return { GetBool = function() return (cv[n] or 0) ~= 0 end, GetFloat = function() return cv[n] or 0 end } end
local changed = {} -- ConVar -> its change callback
_G.CreateClientConVar = function(n, d) local c = _G.GetConVar(n) c.GetFloat = function() return tonumber(cv[n] or d) or 0 end return c end
_G.cvars = { AddChangeCallback = function(n, fn) changed[n] = fn end }
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.IsValid = function(e) return e ~= nil and e ~= false end
local frameNo = 1
_G.SysTime, _G.FrameNumber = os.clock, function() return frameNo end
_G.UnPredictedCurTime = function() return now end
_G.CurTime = _G.UnPredictedCurTime
_G.util = { Decompress = function(b) return b end, TraceLine = function() return { Hit = false } end }
_G.file = {
	Read = function(p) return FILES[p] end,
	Exists = function(p) return GEN[p] ~= nil end,
}
_G.include = function(p)
	if GEN[p] then return GEN[p] end
	return require((p:gsub("%.lua$", ""):gsub("/", ".")))
end
_G.player = { GetAll = function() return players end }
_G.KH2Sora = {
	Log = function(fmt, ...) logs[#logs + 1] = string.format(fmt, ...) end,
	IsSora = function() return true end,
	AnimPick = { mode_name = function(m) return m == 12 and "attack" or m == 13 and "airattack" or "idle" end },
	Anim = function(p)
		anims = anims + 1
		return { base = p.base or "idle", mode = "idle", frame = p.frame or 0, mseq = p.mseq or 1, form = p.form }
	end,
	DrawYaw = function() return 0 end,
}
local okStub, stub = pcall(require, "lib.genload_stub")
if okStub then KH2Sora.GenLoad = stub() end
assert(loadfile("addon/kh2sora/lua/kh2sora/sh_mapask.lua"))()
dofile("addon/kh2sora/lua/kh2sora/cl_fx.lua")

local function sora(id, form)
	return {
		form = form, dorm = false,
		EntIndex = function() return id end, IsDormant = function(s) return s.dorm end,
		GetBlockSeq = function() return 0 end, GetMode = function(s) return s.mode or 0 end,
		GetKS_mseq = function(s) return s.mseq or 1 end, GetKS_atk = function(s) return s.atk or 0 end,
		GetKS_form = function(s) return s.form end, GetPos = function() return Vector(0, 0, 0) end,
	}
end
-- the draw hook comes first: a one-frame effect of the last step is over and freed
local function run(s)
	for _ = 1, math.floor(s * 20 + 0.5) do
		now = now + 0.05
		hooks["PostDrawTranslucentRenderables/kh2sora_fx"](false, false, false)
		frameNo = frameNo + 1 -- the decode budget is per frame
		hooks["Think/kh2sora_fx"]()
	end
end
local function count(pat)
	local n = 0
	for _, l in ipairs(logs) do if l:find(pat) then n = n + 1 end end
	return n
end
local MASTER, VALOR = 4, 1
local DROP = "FX drive drop n=2 why=unworn form=master"

check.run("unworn_drop_after_revert", function()
	local a, b = sora(1, MASTER), sora(2, VALOR)
	players = { a, b }
	run(2)
	check.eq(count("FX drive pack master"), 1)
	a.form = 0
	run(175); check.eq(count(DROP), 0, "inside the grace time")
	run(10); check.eq(count(DROP), 1); check.eq(count("why=idle"), 0)
	a.form = MASTER; logs = {}
	run(1); check.eq(count("FX drive pack master"), 1, "worn again: decoded again")
end)

check.run("dormant_wearer_does_not_count", function()
	local a, b = sora(1, MASTER), sora(2, VALOR)
	players = { a, b }; logs = {}
	run(2)
	a.dorm = true
	run(3); a.dorm = false; run(1); a.dorm = true
	run(175); check.eq(count(DROP), 0, "a short time out of view keeps them")
	run(10); check.eq(count(DROP), 1, "out of view for DRIVE_GRACE: dropped, though his old form value says Master")
	run(190); check.eq(count(DROP), 1, "once")
	logs = {}; a.dorm = false
	run(1); check.eq(count("FX drive pack master"), 1, "back in view: decoded again")
	-- he reverts out of view: nothing of his comes back
	a.dorm = true; run(186); a.form = 0; a.dorm = false; logs = {}
	run(2); check.eq(count("FX drive pack master"), 0)
end)

check.run("only_a_dormant_wearer_everything_goes", function()
	local a = sora(1, MASTER)
	players = { a }; run(2); logs = {}
	a.dorm = true
	run(192); check.eq(count("FX drive drop n=%d+ why=idle"), 1)
	logs = {}; a.dorm = false
	run(1); check.eq(count("FX drive pack master"), 1)
end)

check.run("decode_time_is_shared", function() -- the forms' pump tells the one budget per frame what it used (the spells' pump comes second)
	local real, t = _G.SysTime, 0
	_G.SysTime = function() t = t + 0.0002 return t end
	players = {}; run(192); logs = {}
	players = { sora(1, MASTER) }
	local least = 99
	for _ = 1, 20 do
		run(0.05)
		least = math.min(least, KH2Sora.FX.budget(2.2))
	end
	_G.SysTime = real
	check.eq(count("FX drive pack master"), 1)
	check.eq(least < 2.1, true, "left " .. least)
	players = {}; run(192)
end)

-- fx hookup task 2: a314 (Guard Break) / a343 (Aerial Finish) of any Sora this client sees, with kh2sora_feature_drive 0
local Attack = require("kh2sora.core.attack")
local function atkOf(name)
	for i = 151, 250 do if Attack.motion_name(i) == name then return i end end
	error("no " .. name)
end
local function swing(p, name, mode) p.mode, p.atk, p.base, p.mseq, p.frame = mode or 12, atkOf(name), name, (p.mseq or 1) + 1, 0 end
local function stop(p) p.mode, p.atk, p.base, p.mseq, p.frame = 0, 0, "idle", p.mseq + 1, 0 end
local function play(p, frames)
	for _ = 1, frames / 3 do p.frame = p.frame + 3 run(0.05) end
end

check.run("ability_drive_off", function()
	players = {}; run(192); logs, anims = {}, 0
	cv.kh2sora_feature_drive, cv.kh2sora_debug_fx = 0, 1
	local a, b, c = sora(1, 0), sora(2, 0), sora(3, 0)
	players = { a, b, c }
	run(1)
	b.mode, b.atk, b.base = 12, atkOf("a300"), "a300"
	run(1)
	check.eq(anims, 0, "no ability: no pick asked for, as before"); check.eq(count("FX drive"), 0, "nothing read")
	swing(a, "a314"); play(a, 60)
	check.eq(count("FX drive pack ground"), 1); check.eq(count("FX drive pack "), 1, "only the ground pack")
	check.eq(count("FX drive fire ply=1 motion=a314 f=24.0 elem=sora.31"), 1); check.eq(count("FX drive fire"), 2)
	check.eq(count("FX drive spawn ply=1"), 2, "each element once")
	stop(a); run(175); check.eq(count("FX drive drop"), 0)
	run(10); check.eq(count("FX drive drop n=2 why=idle"), 0); check.eq(count("FX drive drop n=2 why=unworn form=ground"), 1)
	local n = anims
	run(1); check.eq(anims, n, "watched no more")
	logs = {}; swing(c, "a343", 13); play(c, 30)
	check.eq(count("FX drive pack air"), 1); check.eq(count("FX drive pack ground"), 0)
	check.eq(count("FX drive spawn ply=3 elem=sora.35"), 1, "a frame-0 trigger of a move seen from its start")
	stop(c); run(186)
end)

check.run("ability_first_sight_in_the_middle", function()
	logs = {}
	local a = sora(1, 0)
	swing(a, "a314"); a.frame = 30
	players = { a }
	play(a, 12); check.eq(count("FX drive fire"), 0, "joined / back in view in mid move: no late burst")
	a.dorm = true; run(1); a.dorm = false; a.frame = 40
	play(a, 6); check.eq(count("FX drive fire"), 0)
	stop(a); run(1); swing(a, "a314"); play(a, 30); check.eq(count("FX drive fire"), 2)
	stop(a); run(186)
end)

check.run("drive_0_keeps_an_ability_in_use", function()
	cv.kh2sora_feature_drive = 1
	local a, b = sora(1, MASTER), sora(2, 0)
	players = { a, b }; run(1); swing(b, "a314"); play(b, 12); logs = {}
	cv.kh2sora_feature_drive = 0
	play(b, 18)
	check.eq(count("FX drive drop n=3 why=off"), 1, "master.1, master.2, sora.15"); check.eq(count("FX drive fire ply=2"), 2)
	check.eq(count("FX drive pack ground"), 0, "the ground pack stayed")
	stop(b); run(186); check.eq(count("FX drive drop n=2 "), 1)
end)

check.run("ability_with_drive_on_next_to_a_form", function()
	cv.kh2sora_feature_drive = 1; logs = {}
	local a, b = sora(1, VALOR), sora(2, 0)
	players = { a, b }; run(1); swing(b, "a314"); play(b, 36); stop(b)
	check.eq(count("FX drive fire ply=2"), 2); run(186)
	check.eq(count("FX drive drop n=2 why=unworn form=ground"), 1, "dropped alone"); check.eq(count("why=idle"), 0)
	players = {}; run(186)
end)

check.run("ability_fx_off", function()
	cv.kh2sora_feature_drive, cv.kh2sora_feature_fx = 0, 0; logs, anims = {}, 0
	local a = sora(1, 0)
	players = { a }; swing(a, "a314"); play(a, 36)
	check.eq(#logs, 0); check.eq(anims, 0)
	cv.kh2sora_feature_fx = 1; stop(a); run(1)
end)

check.run("ability_old_index_or_no_pack", function()
	local g = FILES["fx/ground.dat"]; FILES["fx/ground.dat"] = nil; logs = {}
	local a = sora(1, 0)
	players = { a }; run(1); swing(a, "a314"); play(a, 36); stop(a); run(1); swing(a, "a314"); play(a, 36)
	check.eq(count("FX no drive pack"), 1, "one line"); check.eq(count("FX drive spawn"), 0)
	stop(a); run(186); FILES["fx/ground.dat"] = g
	logs = {} -- a318 (Flash Step): not in this index (an older Convert)
	swing(a, "a318"); play(a, 36); stop(a); run(1); swing(a, "a318"); play(a, 36)
	check.eq(count("FX no ability effects"), 1, "one line"); check.eq(count("FX drive spawn"), 0)
	stop(a); run(186)
end)

-- fx hookup task 3: KH2Sora.FX.on_hit reads the windows of the form he wears and draws the owner's spark at the hit point
check.run("on_hit_by_owner", function()
	cv.kh2sora_feature_drive = 1; logs = {}
	local I = GEN["kh2sora/gen/fxdrive.lua"]
	KH2Sora.CombatGen = { atkp = { [1] = { effect = 1, power = 5 }, [911] = { effect = 2, power = 25 }, [162] = { effect = 0, power = 0 },
		[406] = { effect = 0, power = 0 }, [1869] = { effect = 2, power = 125 }, [9] = { effect = 2, power = 5, flags = 2 } } }
	KH2Sora.FormGen = { [VALOR] = { atkp = { [1] = { effect = 2, power = 5 }, [9] = { effect = 2, power = 5, flags = 2 } } } }
	local a = sora(1, 0)
	a.EyeAngles, a.IsPlayer, a.GetAngles = nil, function() return true end, function() return { y = 0 } end
	a.GetModeGFR, a.GetClockFrac = function(s) return s.frame or 0 end, function() return 0 end
	players = { a }; run(1)
	swing(a, "a300"); a.frame = 12; KH2Sora.FX.on_hit(a, Vector(1, 2, 3))
	check.eq(count("FX hit atk=1 motion=a300 f=12.0 atkp=1 elem=hit owner=key form=%-"), 1)
	a.form = VALOR; KH2Sora.FX.on_hit(a, Vector(1, 2, 3))
	check.eq(count("FX hit atk=1 motion=a300 f=12.0 atkp=1 elem=hit_finish owner=key form=valor"), 1, "Valor's own left-hand window and row")
	swing(a, "a304"); a.frame = 12; KH2Sora.FX.on_hit(a, Vector(1, 2, 3))
	check.eq(count("motion=a304 f=12.0 atkp=9 elem=none owner=body form=valor"), 1, "Flags bit 2: the body's; Valor has no spark of its own")
	-- anti task 6: his body windows and his own rows; no Keyblade spark, also for a swing he has no window for
	a.form, KH2Sora.FormGen[6] = 6, { atkp = { [1] = { effect = 2, power = 5 } } }; logs = {}
	swing(a, "a300"); a.frame = 12; KH2Sora.FX.on_hit(a, Vector(1, 2, 3))
	check.eq(count("motion=a300 f=12.0 atkp=1 elem=sora.42 owner=body form=anti"), 1)
	swing(a, "a304"); KH2Sora.FX.on_hit(a, Vector(1, 2, 3)); check.eq(count("motion=a304 .* elem=none"), 1)
	a.form = 0; cv.kh2sora_feature_drive = 0; run(1)
	swing(a, "a315"); a.frame = 40; run(0.2); logs = {}; KH2Sora.FX.on_hit(a, Vector(7, 8, 9)); run(0.2)
	check.eq(count("motion=a315 f=40.0 atkp=911 elem=sora.42 owner=body form=%-"), 1, "Explosion's body window, Drive off")
	check.eq(count("FX drive spawn ply=1 elem=sora.42 bone=point"), 1)
	swing(a, "a319"); a.frame = 20; run(0.2); logs = {}; KH2Sora.FX.on_hit(a, Vector(7, 8, 9)); run(0.2)
	check.eq(count("motion=a319 f=20.0 atkp=1869 elem=sora.42 owner=body form=%-"), 1, "Vicinity Break: its hit, not the deflect window 162")
	check.eq(count("FX drive spawn ply=1 elem=sora.42 bone=point"), 1, "one spark")
	stop(a); run(186); players = {}; run(186)
end)

-- finalair (wish: "In final form, when you jump and hit the enemy, the keyblade's hit effects doesn't appear"): the server says which spark, so
-- it does not matter what he is doing by then: a jump, a glide, a landing, a cast ..
check.run("on_hit_as_the_server_says", function()
	cv.kh2sora_feature_drive = 1; logs = {}
	KH2Sora.CombatGen, KH2Sora.FormGen = nil, nil
	local a = sora(1, 5)
	a.IsPlayer, a.GetAngles = function() return true end, function() return { y = 0 } end
	a.GetModeGFR, a.GetClockFrac = function() return 5 end, function() return 0 end
	players = { a }; run(1); a.mseq = 1; stop(a) -- (the stub's "idle" = every mode that is no swing)
	local function hit(eoh, body, form) logs = {}; KH2Sora.FX.on_hit(a, Vector(1, 2, 3), 5, 90, false, eoh, body, form) end
	hit(2, false, 5); check.eq(count("FX hit atk=1 .*elem=hit_finish owner=key form=final"), 1, "his jump, GFR 2 to 12")
	hit(1, false, 5); check.eq(count("elem=hit owner=key form=final"), 1, "from 12 on")
	hit(0, false, 5); check.eq(count("elem=none"), 1, "a row without a spark")
	hit(2, true, 6); check.eq(count("elem=sora.42 owner=body form=anti"), 1, "the form of the hit, not the one he wears by now")
	hit(2, true, 0); check.eq(count("elem=sora.42 owner=body form=%-"), 1); run(0.2); check.eq(count("FX drive spawn ply=1 elem=sora.42 bone=point") >= 1, true)
	hit(1, true, 1); check.eq(count("elem=none owner=body form=valor"), 1, "Valor has none of his own")
	hit(nil); check.eq(count("elem=none"), 1, "an older server: as before")
	-- a thrown Keyblade: the server knows that too
	local asked = 0
	KH2Sora.LimitHitAtkp = function() asked = asked + 1 return 1866 end
	hit(2, false, 3); check.eq(asked, 0); check.eq(count("elem=hit_finish owner=key form=limit"), 1)
	KH2Sora.LimitHitAtkp = nil
	stop(a); run(186); players = {}; run(186)
end)

-- fx hookup task 4: KH2Sora.FX.code / code_end (the Limit plan will call them); each test element lasts one frame, so the
-- live list is read right after the Think that starts it
check.run("code_started", function()
	cv.kh2sora_feature_drive = 1; logs = {}
	local FXC, FxPlay = KH2Sora.FX, require("kh2sora.core.fxplay")
	local Forms, LIMIT = require("kh2sora.core.forms"), 3
	local def = Forms.DEFS[LIMIT]
	Forms.DEFS[LIMIT] = def or { key = "limit", hands = 1 } -- the Limit plan adds the real row
	local a, b = sora(1, LIMIT), sora(2, 0)
	players = { a, b }; run(1)
	check.eq(FXC.code(b, "charge", nil, "c"), 0, "not in that form"); check.eq(FXC.code(a, "nothing", nil, "c"), 0)
	check.eq(FXC.code(a, "charge", nil, "c"), 1); run(0.1)
	check.eq(count("FX drive spawn ply=1 elem=limit.20 bone=origin"), 1)
	check.eq(FXC.code(a, "arcanum", nil, "c"), 2); run(0.1); check.eq(count("spawn ply=1 elem=limit.35"), 1)
	local asked, spot = 0, Vector(5, 5, 5)
	check.eq(FXC.code(a, "shot", function() asked = asked + 1 return spot end, "s1"), 1); run(0.1)
	check.eq(asked >= 1, true, "its point is asked for"); check.eq(count("elem=limit.23 bone=point"), 1)
	check.eq(FXC.code(a, "shot", function() return nil end, "s2"), 1, "a point that is gone already"); run(0.1)
	check.eq(count("elem=limit.23 bone=point"), 1, "nothing to draw at")
	cv.kh2sora_feature_drive = 0; check.eq(FXC.code(a, "charge", nil, "c"), 0, "Drive off"); cv.kh2sora_feature_drive = 1
	-- the end: a waiting one never starts, others stay
	players = { a }; run(0.1); cv.kh2sora_feature_drive = 0; run(0.1); cv.kh2sora_feature_drive = 1; logs = {}
	FXC.code(a, "charge", nil, "x"); FXC.code(a, "shot", spot, "y"); check.eq(FXC.code_end(a, "x"), 1)
	run(0.5); check.eq(count("elem=limit.20"), 0); check.eq(count("elem=limit.23 bone=point"), 1)
	a.form = 0; players = {}; run(187); Forms.DEFS[LIMIT] = def
	local p = FxPlay.new({ frameHz = 60, elements = {} })
	local e = { frames = { {}, {}, {} }, loop = true }
	FxPlay.spawn(p, "l", {}, 0, 0, nil, { e = e, owner = a, tag = "x", cap = 4 }); FxPlay.spawn(p, "n", {}, 0, 0, nil, { e = { frames = { {} } }, owner = a, tag = "x", cap = 4 })
	FxPlay.spawn(p, "o", {}, 0, 0, nil, { e = e, owner = a, tag = "y", cap = 4 })
	check.eq(FxPlay.cut(p, a, "x", 0, 0.25, true), 2, "every element of the tag, not the loops only"); check.eq(FxPlay.cut(p, a, "y", 0, 0), 1)
end)

check.run("on_the_screen_of_who_does_it", function() -- limit.58 hangs on the camera: nobody else's
	cv.kh2sora_feature_drive = 1; logs = {}
	local Forms, LIMIT, gen = require("kh2sora.core.forms"), 3, GEN["kh2sora/gen/fxdrive.lua"]
	local def, code, was = Forms.DEFS[LIMIT], gen.forms.limit.code, _G.LocalPlayer
	Forms.DEFS[LIMIT] = def or { key = "limit", hands = 1 }
	code.over = { "limit.58", "limit.35" }
	local a, b = sora(1, LIMIT), sora(2, LIMIT)
	local old = { _G.EyePos, _G.EyeAngles, _G.render }
	_G.LocalPlayer, _G.EyePos = function() return a end, function() return Vector(1, 2, 3) end
	_G.EyeAngles = function() return { Right = function() return Vector(0, -1, 0) end, Up = function() return Vector(0, 0, 1) end, Forward = function() return Vector(1, 0, 0) end } end
	_G.render = _G.render or {}
	players = { a, b }; run(1)
	KH2Sora.FX.code(a, "over", nil, "v"); KH2Sora.FX.code(b, "over", nil, "v"); run(0.1)
	check.eq(count("spawn ply=1 elem=limit.58 bone=camera"), 1); check.eq(count("spawn ply=2 elem=limit.58"), 0); check.eq(count("spawn ply=[12] elem=limit.35"), 2)
	_G.LocalPlayer, code.over = was, nil
	_G.EyePos, _G.EyeAngles, _G.render = old[1], old[2], old[3]
	a.form, b.form = 0, 0; players = {}; run(187); Forms.DEFS[LIMIT] = def
end)

-- fxsmooth: decoded ahead of the Drive, read piece by piece, drawn between KH2's steps when the player wants it
check.run("decoded_ahead_of_the_drive", function()
	players = {}; run(190); logs = {}
	cv.kh2sora_feature_drive = 1
	local opened, closed, biggest = 0, 0, 0
	file.Open = function(p, mode, where)
		check.eq(mode, "rb"); check.eq(where, "GAME")
		local s, at = FILES[p], 0
		if not s then return nil end
		opened = opened + 1
		return { Seek = function(_, o) at = o end, Size = function() return #s end, Close = function() closed = closed + 1 end,
			Read = function(_, n) local b = s:sub(at + 1, at + n) at = at + #b if at > 4096 then biggest = math.max(biggest, n) end return b end }
	end
	local a = sora(1, 0)
	a.pts = 240
	a.GetDrivePts = function(s) return s.pts end
	players = { a }
	run(3); check.eq(count("FX drive pack"), 0, "the gauge pays nothing yet")
	a.pts = 250 -- Valor costs 3 bars: half a bar before
	run(3); check.eq(count("FX drive pack valor"), 1); check.eq(count("FX drive pack drive"), 1, "the drive-in and Revert set with it")
	check.eq(count("FX drive pack master"), 0, "Master costs more")
	check.eq(opened, 2); check.eq(closed, 2, "no file stays open")
	run(400); check.eq(count("FX drive drop"), 0, "as long as his gauge pays it")
	a.pts = 0; run(190); check.eq(count("FX drive drop"), 1 + 1, "valor, then the rest")
	a.pts = 900; logs = {}; a.dorm = true; run(3); check.eq(count("FX drive pack"), 0, "out of view: nothing")
	cv.kh2sora_feature_drive = 0; a.dorm = false; run(3); check.eq(count("FX drive pack"), 0)
	cv.kh2sora_feature_drive = 1; file.Open = nil; players = {}; run(190)
end)

check.run("smooth_switch", function()
	local FxPlay = require("kh2sora.core.fxplay")
	local Flow = require("kh2sora.core.fxflow")
	local function u(v) v = v % 65536 return string.char(v % 256, math.floor(v / 256)) end
	local e = { bound = true, frames = {} }
	for f = 0, 40 do
		local x, p = 20 * math.floor((f + 1) / 2), {}
		for i = 1, 3 do p[i] = u(x + i) .. u(i * 5) .. u(0) .. u(0) .. u(0) end
		e.frames[f + 1] = { batches = { { blend = 0, flags = 0, n = 3, p = table.concat(p), c = string.rep("\1", 24), q = { 1, 1, 1 / 1024 } } } }
	end
	local between, batch = 0, 0
	local B, N = FxPlay.build_between, FxPlay.build_batch
	FxPlay.build_between = function(...) between = between + 1 return B(...) end
	FxPlay.build_batch = function(...) batch = batch + 1 return N(...) end
	local V = setmetatable({}, { __index = function() return function() end end })
	local old = { _G.EyeAngles, _G.Vector }
	_G.EyeAngles = function() return { Right = function() return { x = 0, y = -1, z = 0 } end, Up = function() return { x = 0, y = 0, z = 1 } end } end
	_G.CreateMaterial = function() return {} end
	_G.render, _G.mesh = { SetMaterial = function() end }, V
	_G.MATERIAL_TRIANGLES = 2
	local p = FxPlay.new({ frameHz = 60, elements = {} })
	FxPlay.spawn(p, "t", { x = 0, y = 0, z = 0 }, 0, 0, nil, { e = e })
	players = {}; cv.kh2sora_fx_smooth = 0
	-- the stub's drawVerts needs a Vector with SetUnpacked: the one cl_fx.lua made at load
	local ok = pcall(function() KH2Sora.FX.draw(FxPlay.frames(p, 0.101)) end)
	check.eq(ok, true); check.eq(between, 0); check.eq(batch, 1, "0: the recording as it is")
	check.eq(e.flow, nil, "0: nothing is computed")
	cv.kh2sora_fx_smooth = 1
	KH2Sora.FX.draw(FxPlay.frames(p, 0.101)); check.eq(batch, 2, "not worked out yet: KH2's step")
	-- the work has a share of ms in each picture: by a clock of our own, for with this PC's (os.clock) four pictures were sometimes not enough under load
	local real, t = _G.SysTime, 0
	_G.SysTime = function() t = t + 0.00001 return t end
	local fine, err = pcall(run, 0.2)
	_G.SysTime = real
	check.eq(fine, true, tostring(err)) check.eq(e.flow, true, "worked out in four pictures")
	KH2Sora.FX.draw(FxPlay.frames(p, 0.151)); check.eq(between, 1)
	do -- an element the boss's loader cut meanwhile (core/fxflow.lua "cut"): no failure line
		local real, e2 = Flow.build, { frames = e.frames }
		Flow.build = function() return false, "cut" end
		logs = {}; KH2Sora.FX.flow_ahead(e2); run(0.2)
		Flow.build = real
		check.eq(count("FX smooth failed"), 0)
	end
	cv.kh2sora_fx_smooth = 0
	KH2Sora.FX.draw(FxPlay.frames(p, 0.151)); check.eq(between, 1); check.eq(batch, 3, "switched off: at once")
	-- no garbage per frame (after the first ones): 4 Soras with 30 effects each
	local q = FxPlay.new({ frameHz = 60, elements = {} })
	for i = 1, 120 do FxPlay.spawn(q, "t", { x = i, y = 0, z = 0 }, 0, 0, nil, { e = e, owner = i % 4, cap = 48 }) end
	local right, up, buf = { x = 0, y = -1, z = 0 }, { x = 0, y = 0, z = 1 }, {}
	local function frame(t)
		for _, f in ipairs(FxPlay.frames(q, t)) do for _, b in ipairs(f.frame_data.batches) do B(buf, b, f.pos, f.yaw, right, up, f.bound, 1, f.u) end end
	end
	for i = 1, 20 do frame(i * 0.005) end
	collectgarbage(); collectgarbage("stop")
	local k = collectgarbage("count")
	for i = 21, 60 do frame(i * 0.005) end
	k = collectgarbage("count") - k
	collectgarbage("restart")
	if not jit or not jit.status() then check.eq(k < 40, true, "KB in 40 frames: " .. k) else check.eq(k < 400, true, "KB in 40 frames: " .. k) end
	FxPlay.build_between, FxPlay.build_batch = B, N
	_G.EyeAngles, _G.Vector = old[1], old[2]
end)

-- plan 5 Task 3: KH2's picture - source x alpha (pack blend 2; EXE GS 0x41 / 0x42): the engine's own reverse subtract, for
-- those batches only
check.run("takes_away", function()
	local FxPlay = require("kh2sora.core.fxplay")
	local function u(v) v = v % 65536; return string.char(v % 256, math.floor(v / 256)) end
	local function b(blend) return { tex = "fx9", blend = blend, flags = 0, n = 3, p = string.rep(u(5), 15), c = string.rep("\9", 24), q = { 1, 1, 1 / 1024 } } end
	local V = setmetatable({}, { __index = function() return function() end end })
	local old = { _G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh }
	_G.EyeAngles = function() return { Right = function() return { x = 0, y = -1, z = 0 } end, Up = function() return { x = 0, y = 0, z = 1 } end } end
	_G.CreateMaterial = function(n) return n end
	local said, now_on = {}, "-"
	_G.BLEND_SRC_ALPHA, _G.BLEND_ONE, _G.BLENDFUNC_REVERSE_SUBTRACT = 4, 1, 2
	_G.render = { SetMaterial = function(m) said[#said + 1] = m .. " " .. now_on end,
		OverrideBlend = function(on, s, d, f) now_on = on and s .. "," .. d .. "," .. f or "-" end }
	_G.mesh, _G.MATERIAL_TRIANGLES = V, 2
	cv.kh2sora_fx_smooth = 0
	local p = FxPlay.new({ frameHz = 60, elements = {} })
	FxPlay.spawn(p, "t", { x = 0, y = 0, z = 0 }, 0, 0, nil, { e = { frames = { { batches = { b(0), b(2), b(1), b(2) } } } } })
	KH2Sora.FX.draw(FxPlay.frames(p, 0))
	check.eq(table.concat(said, " | "), "kh2sora_fx_fx9_0 - | kh2sora_fx_fx9_2 4,1,2 | kh2sora_fx_fx9_1 - | kh2sora_fx_fx9_2 4,1,2")
	check.eq(now_on, "-", "switched off behind the last one")
	-- an error while it draws: the override does not stay on for everything drawn after it, and the error is said
	_G.mesh = setmetatable({ Begin = function() if now_on ~= "-" then error("no mesh") end end }, getmetatable(V))
	KH2Sora.FX.draw(FxPlay.frames(p, 0))
	check.eq(count("FX draw failed t: .*no mesh"), 1); check.eq(now_on, "-", "off after the error")
	_G.CreateMaterial = function() error("no material") end
	local q = FxPlay.new({ frameHz = 60, elements = {} })
	local lone = b(2); lone.tex = "fx10"
	FxPlay.spawn(q, "t2", { x = 0, y = 0, z = 0 }, 0, 0, nil, { e = { frames = { { batches = { lone } } } } })
	KH2Sora.FX.draw(FxPlay.frames(q, 0)); check.eq(count("FX draw failed t2: .*no material"), 1); check.eq(now_on, "-", "the material is asked for first")
	_G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh = old[1], old[2], old[3], old[4]
end)

-- D-BOSS-528: pieces of glass lie between the pictures of their element (cl_smear.lua draws them)
check.run("glass_between", function()
	local FxPlay = require("kh2sora.core.fxplay")
	local function u(v) v = v % 65536; return string.char(v % 256, math.floor(v / 256)) end
	local function b(tex, n) return { tex = tex, blend = 0, flags = 0, n = n, p = string.rep(u(5), 5 * n), c = string.rep("\9", 8 * n), q = { 1, 1, 1 / 1024 } } end
	local V = setmetatable({}, { __index = function() return function() end end })
	local old = { _G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh, KH2Sora.GlassAt }
	_G.EyeAngles = function() return { Right = function() return { x = 0, y = -1, z = 0 } end, Up = function() return { x = 0, y = 0, z = 1 } end } end
	_G.CreateMaterial = function(n) return n end
	local said = {}
	_G.render = { SetMaterial = function(m) said[#said + 1] = m:match("fx%d+") end }
	_G.mesh, _G.MATERIAL_TRIANGLES = V, 2
	KH2Sora.GlassAt = function(l, to) said[#said + 1] = l .. to end
	cv.kh2sora_fx_smooth = 0
	local p = FxPlay.new({ frameHz = 60, elements = {} })
	FxPlay.spawn(p, "t", { x = 0, y = 0, z = 0 }, 0, 0, nil, { e = { frames = { { batches = { b("fx71", 6), b("fx72", 12) } } } } })
	KH2Sora.FX.draw(FxPlay.frames(p, 0)); check.eq(table.concat(said, " "), "fx71 fx72", "none"); said = {}
	p.live[1].glass = "g"
	KH2Sora.FX.draw(FxPlay.frames(p, 0)); check.eq(table.concat(said, " "), "g3 fx71 g12 fx72 g" .. tostring(math.huge))
	_G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh, KH2Sora.GlassAt = old[1], old[2], old[3], old[4], old[5]
end)

-- a part KH2 only writes into the depth (pack blend 4: the tubes in the holes of Data Xigbar's rain): no colour of it, its depth yes, and nothing stays switched
check.run("depth_alone", function()
	local FxPlay = require("kh2sora.core.fxplay")
	local function u(v) v = v % 65536; return string.char(v % 256, math.floor(v / 256)) end
	local function b(blend, tex) return { tex = tex, blend = blend, flags = 0, n = 3, p = string.rep(u(5), 15), c = string.rep("\9", 24), q = { 1, 1, 1 / 1024 } } end
	local V = setmetatable({}, { __index = function() return function() end end })
	local old = { _G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh }
	_G.EyeAngles = function() return { Right = function() return { x = 0, y = -1, z = 0 } end, Up = function() return { x = 0, y = 0, z = 1 } end } end
	local kinds = {}
	_G.CreateMaterial = function(n, _, kv) kinds[n] = kv return n end
	local said, colour, depth = {}, true, false
	_G.render = { SetMaterial = function(m) said[#said + 1] = tostring(colour) .. " " .. tostring(depth); if not colour then check.eq(kinds[m]["$additive"], nil, "a solid one") end end,
		OverrideColorWriteEnable = function(on, w) colour = not on or w end, OverrideDepthEnable = function(on, w) depth = on and w or false end }
	_G.mesh, _G.MATERIAL_TRIANGLES = V, 2
	cv.kh2sora_fx_smooth = 0
	local p = FxPlay.new({ frameHz = 60, elements = {} })
	FxPlay.spawn(p, "t", { x = 0, y = 0, z = 0 }, 0, 0, nil, { e = { frames = { { batches = { b(0, "fx9"), b(4), b(1, "fx9") } } } } })
	KH2Sora.FX.draw(FxPlay.frames(p, 0))
	check.eq(table.concat(said, " | "), "true false | false true | true false"); check.eq(colour, true); check.eq(depth, false)
	_G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh = old[1], old[2], old[3], old[4]
end)

-- one effect that fails takes nothing with it: the others are drawn, it is dropped and said once
check.run("a_bad_one_alone", function()
	local FxPlay = require("kh2sora.core.fxplay")
	local old = { _G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh }
	_G.MATERIAL_TRIANGLES, _G.MATERIAL_QUADS = 2, 7
	_G.EyeAngles = function() return { Right = function() return { x = 0, y = -1, z = 0 } end, Up = function() return { x = 0, y = 0, z = 1 } end } end
	_G.CreateMaterial = function(n) return n end
	local said, open, v = {}, 0, 0
	_G.render = { SetMaterial = function(m) said[#said + 1] = m end }
	_G.mesh = { Begin = function() check.eq(open, 0, "a mesh was left open"); open = 1 end, End = function() open = 0 end, Position = function() end,
		TexCoord = function(_, a) if type(a) ~= "number" then error("bad argument") end end, Color = function() end, AdvanceVertex = function() v = v + 1 end }
	local function plain(tex, hole) -- as gen/fx.lua has them
		local t = {}
		for i = 1, 3 do for k = 1, 11 do t[#t + 1] = i * k end end
		if hole then t[17] = false end -- no number: the u of the second corner
		return { frames = { { batches = { { tex = tex, blend = 0, flags = 0, verts = t } } } } }
	end
	cv.kh2sora_fx_smooth = 0
	local p = FxPlay.new({ frameHz = 60, elements = {} })
	for _, e in ipairs({ { "good1", plain("a") }, { "bad", plain("b", true) }, { "worse", { frames = { { batches = { { tex = "c", blend = 0 } } } } } }, { "good2", plain("d") } }) do
		FxPlay.spawn(p, e[1], { x = 0, y = 0, z = 0 }, 0, 0, nil, { e = e[2] })
	end
	said, v = {}, 0
	KH2Sora.FX.draw(FxPlay.frames(p, 0))
	check.eq(table.concat(said, " "):find("fx_d_0", 1, true) ~= nil, true, "the last one is drawn: " .. table.concat(said, " ")); check.eq(open, 0)
	for _ = 1, 5 do KH2Sora.FX.draw(FxPlay.frames(p, 0)) end
	check.eq(count("FX draw failed bad:"), 1, "said once"); check.eq(count("FX draw failed worse:"), 1)
	said = {}
	KH2Sora.FX.draw(FxPlay.frames(p, 0)); check.eq(#said, 2, "dropped: " .. table.concat(said, " ")); check.eq(#p.live, 2)
	_G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh = old[1], old[2], old[3], old[4]
end)

-- core/fxlean.lua: quads, nothing outside the view, what stays the same as a kept mesh; kh2sora_test_fxplain 1 = every triangle as it is
check.run("lean_draw", function()
	local FxPlay = require("kh2sora.core.fxplay")
	local Lean = require("kh2sora.core.fxlean")
	local function u(v) v = v % 65536; return string.char(v % 256, math.floor(v / 256)) end
	local function corner(x, y, z) return u(x) .. u(y) .. u(z) .. u(0) .. u(0) end
	-- n quads on a wall, each two triangles; c = their colour
	local function wall(n, c, at)
		local p = {}
		for i = 0, n - 1 do
			local A, B, C, D = corner(at + i, 0, 100), corner(at + i, 1, 100), corner(at + i + 1, 0, 100), corner(at + i + 1, 1, 100)
			p[#p + 1] = A .. B .. C .. C .. B .. D
		end
		local col = {}
		for _ = 1, n do for _, k in ipairs({ 0, 1, 2, 2, 1, 3 }) do col[#col + 1] = u(k) .. u(0) .. string.char(c, c, c, 255) end end
		return { tex = "fx77", blend = 0, flags = 0, n = n * 6, p = table.concat(p), c = table.concat(col), q = { 1, 1, 1 / 1024 } }
	end
	local old = { _G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh, _G.Vector, _G.EyePos }
	-- what is drawn, as triangles: place, uv and colour of each corner, the corners in order
	local calls, into, began, obj, tris, freed = 0, nil, 0, 0, {}, 0
	local function put(list, prim)
		local step = prim == 7 and 4 or 3
		for i = 1, #list, step do
			local function t(a, b, c) if list[i + a] ~= list[i + b] and list[i + b] ~= list[i + c] then local s = { list[i + a], list[i + b], list[i + c] } table.sort(s) tris[#tris + 1] = table.concat(s, " ") end end
			t(0, 1, 2)
			if step == 4 then t(0, 2, 3) end
		end
	end
	local cur

	_G.MATERIAL_TRIANGLES, _G.MATERIAL_QUADS = 2, 7
	_G.mesh = { Begin = function(a, b, c) began = began + 1; if type(a) == "table" then into, cur = a, { prim = b, n = c } else into, cur = nil, { prim = a, n = b } end end,
		Position = function(v) calls = calls + 1; cur.p = ("%.3f,%.3f,%.3f"):format(v.x, v.y, v.z) end, TexCoord = function(_, a, b) cur.p = cur.p .. ("/%.4f,%.4f"):format(a, b) end,
		Color = function(r, g, b, a) cur.p = cur.p .. "/" .. r .. "," .. g .. "," .. b .. "," .. a end, AdvanceVertex = function() cur[#cur + 1] = cur.p end,
		End = function() check.eq(#cur, cur.n * (cur.prim == 7 and 4 or 3), "as many corners as Begin was told"); if into then into.v = cur else put(cur, cur.prim) end end }
	_G.Mesh = function() obj = obj + 1; return { Draw = function(s) put(s.v, s.v.prim) end, Destroy = function() freed = freed + 1 end } end
	_G.CreateMaterial = function(n) return n end
	local target, oldW = nil, _G.ScrW
	_G.string.SetVector = function() end -- (the materials are their names here)
	cv.kh2sora_test_fxlook = 1
	_G.ScrW = function() return 1000 end
	_G.render = { SetMaterial = function() end, GetRenderTarget = function() return target end }
	_G.EyePos = function() return { x = 0, y = 0, z = 0 } end
	local dir = { x = 1, y = 0, z = 0 }
	_G.EyeAngles = function() return { Forward = function() return dir end, Right = function() return { x = 0, y = -1, z = 0 } end, Up = function() return { x = 0, y = 0, z = 1 } end } end
	cv.kh2sora_fx_smooth = 0
	local frames = {}
	local sky = wall(20, 77, -10)
	for i = 1, 60 do frames[i] = { batches = { sky, wall(12, i, -900), wall(12, i, -6) } } end -- the same all the time; one that changes, far to the side; one that changes
	local p = FxPlay.new({ frameHz = 60, elements = {} })
	FxPlay.spawn(p, "t", { x = 0, y = 0, z = 0 }, 0, 0, nil, { e = { frames = frames } })
	local function draw(f, plain)
		cv.kh2sora_test_fxplain = plain and 1 or 0
		frameNo = frameNo + 1
		tris, calls, began = {}, 0, 0
		KH2Sora.FX.draw(FxPlay.frames(p, f / 60 + 1e-4))
		return table.concat(tris, " | "), calls, began, #tris
	end
	local all, c0, _, n0 = draw(3, true)
	check.eq(c0, (20 + 12 + 12) * 6); check.eq(n0, 88)
	target = {} -- another picture (the water's)
	local t, c1 = draw(3)
	check.eq(t, all, "no view known: every triangle, with the same numbers in the same order"); check.eq(c1, (20 + 12 + 12) * 4, "4 corners a quad")
	target = nil
	local side = {}
	for s in (draw(3, true) .. " | "):gmatch("(.-) | ") do side[#side + 1] = s end
	local want = {}
	for i, s in ipairs(side) do if i <= 40 or i > 64 then want[#want + 1] = s end end
	local got, c2 = draw(3)
	check.eq(got, table.concat(want, " | "), "without what lies outside the view"); check.eq(c2, (20 + 12) * 4)
	-- the sky becomes a mesh, once
	for f = 4, 12 do draw(f) end
	check.eq(obj, 1)
	got, c2 = draw(12)
	check.eq(c2, 12 * 4, "handed over: only what changes"); check.eq(got, (function() local a, w = draw(12, true), {} local i = 0 for s in (a .. " | "):gmatch("(.-) | ") do i = i + 1 if i <= 40 or i > 64 then w[#w + 1] = s end end return table.concat(w, " | ") end)())
	do -- a lost loop: said in the log; done something about only with the switch
		local Jit = require("kh2sora.core.fxjit")
		local note, repair, slow, many, keep, kinds, fixed, kept = Jit.note, Jit.repair, Jit.slow, Jit.MANY, Jit.keep, {}, 0, 0
		Jit.MANY, Jit.keep = 100, function(_, _, l) kept = kept + 1 check.eq(#l, 2, "not the one that calls the engine") end
		Jit.slow = function() return true end
		cv.kh2sora_test_fxrepair = 0
		Jit.note = function(_, _, kind, s, n) kinds[kind] = n check.eq(s >= 0, true) if kind == "build" then return "slow", 301.4, 55 end end
		Jit.repair = function() fixed = fixed + 1 return true end
		logs = {}; draw(3)
		check.eq(count("FX loops slow kind=build ns=301 best=55"), 1); check.eq(fixed, 0)
		check.eq(kinds.build, 144, "his sky is a mesh by now"); check.eq(kinds.hand, 144)
		cv.kh2sora_test_fxrepair = 1; KH2Sora.FastCode = { on = false }; draw(3); check.eq(fixed, 0, "as LuaJIT has it: left alone"); check.eq(kept, 0)
		KH2Sora.FastCode = { on = true }; Jit.repair = function() fixed = fixed + 1 return fixed == 1 end; draw(3); check.eq(fixed > 0, true); check.eq(kept > 0, true); check.eq(count("FX loops anew"), 1)
		local had = kept Jit.MANY = 1000; draw(3); check.eq(kept, had, "little is drawn: nothing to do")
		KH2Sora.FastCode = nil
		for _ = 1, 60 do draw(3) end
		check.eq(count("FX loops slow") <= 20, true, "never a flood")
		Jit.note, Jit.repair, Jit.slow, Jit.MANY, Jit.keep, cv.kh2sora_test_fxrepair, logs = note, repair, slow, many, keep, nil, {}
	end
	do -- a ribbon: quads already
		local v = {}
		for _, at in ipairs({ { 100, 0 }, { 100, 900 }, { -100, 0 }, { 100, 3 } }) do
			for _, c in ipairs({ { 0, 0 }, { 0, 1 }, { 1, 1 }, { 1, 0 } }) do
				for _, x in ipairs({ at[1], at[2] + c[1], c[2], c[1], c[2], 9, 9, 9, 255 }) do v[#v + 1] = x end
			end
		end
		local function band(plain) cv.kh2sora_test_fxplain = plain and 1 or 0; tris, calls = {}, 0; KH2Sora.FX.draw_quads({ tex = "fx77", blend = 0 }, v); return calls, tris end
		local n, every = band(true); check.eq(n, 16)
		local m, seen = band(); check.eq(m, 8, "two of four are in the view"); check.eq(seen[1], every[1]); check.eq(seen[4], every[8])
		target = {}; check.eq(band(), 16, "in another picture: all"); target = nil
	end
	-- elsewhere: not that mesh
	p.live[1].pos = { x = 1, y = 0, z = 0 }; got, c2 = draw(13); check.eq(c2, (20 + 12) * 4); p.live[1].pos = { x = 0, y = 0, z = 0 }
	check.eq(select(2, draw(13)), 12 * 4)
	-- the angle of view changes: nothing is left out for two frames (the sky is a mesh by now)
	local fov = 90
	render.GetViewSetup = function() return { fov = fov } end
	draw(13); draw(13); check.eq(select(2, draw(13)), 12 * 4)
	fov = 110; check.eq(select(2, draw(13)), 24 * 4); draw(13); check.eq(select(2, draw(13)), 12 * 4)
	render.GetViewSetup = nil
	-- over: freed by the Think after a while; with the effects off at once
	now = now + 2; hooks["Think/kh2sora_fx"](); check.eq(freed, 0)
	now = now + 2; hooks["Think/kh2sora_fx"](); check.eq(freed, 1)
	for f = 20, 30 do draw(f) end
	check.eq(obj, 2)
	cv.kh2sora_feature_fx = 0; hooks["Think/kh2sora_fx"](); check.eq(freed, 2); cv.kh2sora_feature_fx = 1
	-- the screen is made anew, the map ends: the meshes go at once; drawn again, they are made again
	for i, ev in ipairs({ "OnScreenSizeChanged", "ShutDown" }) do
		for f = 20, 30 do draw(f) end
		check.eq(obj, 2 + i, ev); hooks[ev .. "/kh2sora_fx"](1920, 1080); check.eq(freed, 2 + i, ev)
	end
	-- a mesh that cannot be filled is given back, and its effect alone falls
	do
		local put0, gone, was = mesh.AdvanceVertex, freed, obj
		mesh.AdvanceVertex = function() if into then error("full") end put0() end
		p.live[1].pos = { x = 0, y = 0, z = 1 }
		for f = 31, 45 do draw(f) end
		check.eq(obj - was, 1, "one try"); check.eq(freed - gone, 1, "given back"); check.eq(#p.live, 0)
		mesh.AdvanceVertex = put0
		FxPlay.spawn(p, "t", { x = 0, y = 0, z = 0 }, 0, 0, nil, { e = { frames = frames } })
	end
	-- the engine has no more meshes: drawn as before, not asked again every frame
	local asked = 0
	_G.Mesh = function() asked = asked + 1 end
	for f = 31, 50 do draw(f) end
	check.eq(asked, 1); check.eq(select(2, draw(50)), (20 + 12) * 4)
	cv.kh2sora_test_fxplain, cv.kh2sora_test_fxlook = 1, nil
	_G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh, _G.Vector, _G.EyePos = old[1], old[2], old[3], old[4], old[5], old[6]
	_G.Mesh, _G.ScrW = nil, oldW
end)

-- a boss's draw with KH2's depth test off (batch flag 16, builder/gmod/fxdata.py OVER): a material without one, where its owner allows it
check.run("over_everything", function()
	local FxPlay = require("kh2sora.core.fxplay")
	local function u(v) v = v % 65536; return string.char(v % 256, math.floor(v / 256)) end
	local function b(flags) return { tex = "fx8", blend = 0, flags = flags, n = 3, p = string.rep(u(5), 15), c = string.rep("\9", 24), q = { 1, 1, 1 / 1024 } } end
	local V = setmetatable({}, { __index = function() return function() end end })
	local old = { _G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh }
	_G.EyeAngles = function() return { Right = function() return { x = 0, y = -1, z = 0 } end, Up = function() return { x = 0, y = 0, z = 1 } end } end
	local said = {}
	_G.CreateMaterial = function(n, _, kv) return n .. ":" .. tostring(kv["$ignorez"]) end
	_G.render = { SetMaterial = function(m) said[#said + 1] = m end }
	_G.mesh, _G.MATERIAL_TRIANGLES = V, 2
	cv.kh2sora_fx_smooth = 0
	local p = FxPlay.new({ frameHz = 60, elements = {} })
	FxPlay.spawn(p, "t", { x = 0, y = 0, z = 0 }, 0, 0, nil, { e = { frames = { { batches = { b(1), b(17) } } } } })
	KH2Sora.FX.draw(FxPlay.frames(p, 0))
	p.live[1].over = true
	KH2Sora.FX.draw(FxPlay.frames(p, 0))
	check.eq(table.concat(said, " "), "kh2sora_fx_fx8_0:nil kh2sora_fx_fx8_0:nil kh2sora_fx_fx8_0:nil kh2sora_fx_fx8_0_over:1")
	_G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh = old[1], old[2], old[3], old[4]
end)

-- D-FX-19: KH2's look: no linear light, KH2's own colours with their factor, no exposure while they are drawn; an older pack: full is 255, its
-- second draws (flag 64) stay out. kh2sora_test_fxlook 0 = the look before
check.run("kh2_look", function()
	local FxPlay = require("kh2sora.core.fxplay")
	local function u(v) v = v % 65536; return string.char(v % 256, math.floor(v / 256)) end
	local function b(blend, flags) return { tex = "fx7", blend = blend, flags = flags, n = 3, p = string.rep(u(5), 15), c = string.rep("\200", 24), q = { 1, 1, 1 / 1024 } } end
	local V = setmetatable({}, { __index = function() return function() end end })
	local old = { _G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh }
	_G.EyeAngles = function() return { Right = function() return { x = 0, y = -1, z = 0 } end, Up = function() return { x = 0, y = 0, z = 1 } end } end
	local kvs, said, reds, light, during = {}, {}, {}, { x = 0.5, y = 0.5, z = 0.5 }, {}
	local map = light
	_G.string.SetVector = function() end -- (the materials are their names here)
	_G.CreateMaterial = function(n, _, kv) kvs[n] = kv return n end
	_G.render = { SetMaterial = function(m) said[#said + 1] = m; during[#during + 1] = light.x or 1 end, GetToneMappingScaleLinear = function() return light end,
		SetToneMappingScaleLinear = function(v) light = v == map and map or { x = 1, y = 1, z = 1 } end, OverrideBlend = function() end }
	_G.mesh, _G.MATERIAL_TRIANGLES = setmetatable({ Color = function(r) reds[#reds + 1] = r end }, getmetatable(V)), 2
	cv.kh2sora_fx_smooth = 0
	local function draw(half, ...)
		said, reds, during = {}, {}, {}
		local p = FxPlay.new({ frameHz = 60, elements = {} })
		FxPlay.spawn(p, "t", { x = 0, y = 0, z = 0 }, 0, 0, nil, { e = { half = half, frames = { { batches = { ... } } } } })
		KH2Sora.FX.draw(FxPlay.frames(p, 0))
		return table.concat(said, " ")
	end
	cv.kh2sora_test_fxlook = 1
	check.eq(draw(true, b(0, 1), b(1, 0), b(2, 0), b(0, 65)), "kh2sora_fx_fx7_0_h kh2sora_fx_fx7_1_h kh2sora_fx_fx7_2_h")
	check.eq(reds[1], 200); check.eq(during[1], 1, "no exposure on them"); check.eq(light, map, "and it is given back")
	local kv = kvs.kh2sora_fx_fx7_0_h
	check.eq(kv["$gammacolorread"] .. kv["$linearwrite"] .. kv["$color2"], "11[1.992188 1.992188 1.992188]")
	-- D-FX-25: without a picture there is nothing to multiply: the colour's byte is the light, 255 = full (his white sky has 255, not 128)
	local plain = b(0, 1)
	plain.tex = nil
	local name = draw(true, plain)
	check.eq(kvs[name]["$color2"], nil, name); check.eq(kvs[name]["$linearwrite"], 1); check.eq(reds[1], 200)
	check.eq(draw(nil, b(0, 1)), "kh2sora_fx_fx7_0_k"); check.eq(kvs.kh2sora_fx_fx7_0_k["$color2"], nil); check.eq(kvs.kh2sora_fx_fx7_0_k["$linearwrite"], 1)
	cv.kh2sora_test_fxlook = 0
	check.eq(draw(true, b(0, 1)), "kh2sora_fx_fx7_0"); check.eq(reds[1], 255); check.eq(during[1], 0.5); check.eq(kvs.kh2sora_fx_fx7_0["$linearwrite"], nil)
	check.eq(draw(nil, b(0, 1)), "kh2sora_fx_fx7_0"); check.eq(reds[1], 200)
	cv.kh2sora_test_fxlook = nil
	_G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh = old[1], old[2], old[3], old[4]
end)

-- D-BOSS-663: a ribbon in the middle of a boss's list. In the game Get goes on naming the map's exposure after our Set (measured), so the ribbon's own look at it put the map's
-- back, and all that was nearer was drawn with it: 2 times too bright in Saix's room, 3 to 6 in Xigbar's and Larxene's
check.run("no_exposure_after_a_ribbon", function()
	local FxPlay = require("kh2sora.core.fxplay")
	local function u(v) v = v % 65536; return string.char(v % 256, math.floor(v / 256)) end
	local b = { tex = "fx7", blend = 0, flags = 1, n = 3, p = string.rep(u(5), 15), c = string.rep("\200", 24), q = { 1, 1, 1 / 1024 } }
	local V = setmetatable({}, { __index = function() return function() end end })
	local old = { _G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh }
	_G.EyeAngles = function() return { Right = function() return { x = 0, y = -1, z = 0 } end, Up = function() return { x = 0, y = 0, z = 1 } end } end
	_G.string.SetVector = function() end
	_G.CreateMaterial = function(n) return n end
	local MAP, real, during = { x = 5.9, y = 5.9, z = 5.9 }, 5.9, {}
	_G.render = { SetMaterial = function() during[#during + 1] = real end, GetToneMappingScaleLinear = function() return MAP end, SetToneMappingScaleLinear = function(v) real = v.x or 1 end,
		OverrideBlend = function() end }
	_G.mesh, _G.MATERIAL_TRIANGLES, _G.MATERIAL_QUADS = V, 2, 7
	cv.kh2sora_fx_smooth, cv.kh2sora_test_fxlook = 0, 1
	local p = FxPlay.new({ frameHz = 60, elements = {} })
	for _ = 1, 2 do FxPlay.spawn(p, "t", { x = 0, y = 0, z = 0 }, 0, 0, nil, { e = { half = true, frames = { { batches = { b } } } } }) end
	local rows, v = FxPlay.frames(p, 0), {}
	for i = 1, 36 do v[i] = i end
	table.insert(rows, 2, { elem = "ribbon", inst = {}, pos = { x = 0, y = 0, z = 0 }, band = { row = { tex = "fx7", blend = 0, half = true }, v = v } })
	local ok, err = pcall(KH2Sora.FX.draw, rows)
	_G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh = old[1], old[2], old[3], old[4]
	cv.kh2sora_test_fxlook = nil
	check.eq(ok, true, tostring(err)) check.eq(table.concat(during, " "), "1 1 1", "effect, ribbon, the nearer effect") check.eq(real, 5.9, "the map's at the end")
end)

-- D-FX-21: the player's slider: added light only, its factor in the materials; 100 = KH2, exactly
check.run("light_slider", function()
	local FxPlay = require("kh2sora.core.fxplay")
	local function u(v) v = v % 65536; return string.char(v % 256, math.floor(v / 256)) end
	local function b(blend) return { tex = "fx6", blend = blend, flags = 1, n = 3, p = string.rep(u(5), 15), c = string.rep("\200", 24), q = { 1, 1, 1 / 1024 } } end
	local V = setmetatable({}, { __index = function() return function() end end })
	local old = { _G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh }
	_G.EyeAngles = function() return { Right = function() return { x = 0, y = -1, z = 0 } end, Up = function() return { x = 0, y = 0, z = 1 } end } end
	local mats, made, sets = {}, 0, 0
	_G.CreateMaterial = function(n, _, kv)
		made = made + 1
		mats[n] = { kv = kv, SetVector = function(s, k, v) sets = sets + 1 s[k] = v.x end }
		return mats[n]
	end
	_G.render = { SetMaterial = function() end, OverrideBlend = function() end }
	_G.mesh, _G.MATERIAL_TRIANGLES = V, 2
	cv.kh2sora_fx_smooth, cv.kh2sora_test_fxlook = 0, 1
	local function draw(half, scene)
		local p = FxPlay.new({ frameHz = 60, elements = {} })
		FxPlay.spawn(p, "t", { x = 0, y = 0, z = 0 }, 0, 0, nil, { e = { half = half, frames = { { batches = { b(0), b(1), b(2), b(3) } } } } })
		p.live[1].scene = scene
		KH2Sora.FX.draw(FxPlay.frames(p, 0))
	end
	local function gain(n) return mats["kh2sora_fx_fx6_" .. n]["$color2"] end
	draw(true); draw(true, true); draw(nil)
	check.eq(gain("0_h"), 1.992188, "100: KH2's own factor"); check.eq(gain("0_k"), 1)
	check.eq(made, 9 + 0, "add h / h scene / k, the others h and k")
	local was = sets
	draw(true); check.eq(sets, was, "nothing to do per frame")
	local function near(got, want) check.near(got, want, 1e-4) end
	local function slide(v) cv.kh2sora_fx_bright = v changed.kh2sora_fx_bright() end
	slide(70); near(gain("0_h"), 1.992188 * 0.7 ^ 1.5) -- over 1: the engine takes it as it is
	near(gain("0_k"), (0.7 ^ 1.5) ^ (1 / 2.2)) -- up to 1 it makes ^2.2 of it (SDK 2013): so the root
	slide(50); near(gain("0_h") ^ 2.2, 1.992188 * 0.5 ^ 1.5)
	slide(5); near(gain("0_h") ^ 2.2, 1.992188 * 0.4 ^ 1.5)
	for _, n in ipairs({ "1_h", "2_h", "3_h", "0_hs", "1_k" }) do check.eq(gain(n), nil, n .. " stays") end
	check.eq(mats.kh2sora_fx_fx6_0_hs.kv["$color2"], "[1.992188 1.992188 1.992188]")
	slide(100); check.eq(gain("0_h"), 1.992188); check.eq(gain("0_k"), 1)
	cv.kh2sora_test_fxlook, cv.kh2sora_fx_bright = nil, nil
	_G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh = old[1], old[2], old[3], old[4]
end)

-- D-FX-19: a solid draw (blend 3): no see-through material, only its front; Sora's draws over everything only while no wall is before them
check.run("solid_and_sight", function()
	local FxPlay = require("kh2sora.core.fxplay")
	local function u(v) v = v % 65536; return string.char(v % 256, math.floor(v / 256)) end
	local function p3(...) local s = "" for _, x in ipairs({ ... }) do s = s .. u(x) end return s .. u(0) .. u(0) end
	local a, b, c = p3(9, 0, 0), p3(9, 0, 9), p3(9, 9, 0)
	local V = setmetatable({}, { __index = function() return function() end end })
	local old = { _G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh, _G.EyePos, _G.util }
	_G.EyeAngles = function() return { Right = function() return { x = 0, y = -1, z = 0 } end, Up = function() return { x = 0, y = 0, z = 1 } end } end
	_G.EyePos = function() return { x = 0, y = 0, z = 0 } end
	local kvs, tris, hit = {}, 0, false
	_G.CreateMaterial = function(n, _, kv) kvs[n] = kv return n end
	_G.render = { SetMaterial = function() end }
	_G.mesh, _G.MATERIAL_TRIANGLES = setmetatable({ Begin = function(_, n) tris = tris + n end }, getmetatable(V)), 2
	_G.util = setmetatable({ TraceLine = function() return { Hit = hit } end }, { __index = old[6] })
	cv.kh2sora_fx_smooth = 0
	local E = { over = true, frames = { { batches = { { tex = "fx9", blend = 3, flags = 32, n = 6, p = a .. b .. c .. a .. c .. b, c = string.rep("\9", 48), q = { 1, 1, 1 / 1024 } } } } } }
	local p = FxPlay.new({ frameHz = 60, elements = {} })
	FxPlay.spawn(p, "t", { x = 0, y = 0, z = 0 }, 0, 0, nil, { e = E })
	KH2Sora.FX.draw(FxPlay.frames(p, 0), true)
	local kv = kvs.kh2sora_fx_fx9_3
	check.eq(kv ~= nil, true)
	check.eq(tostring(kv["$translucent"]) .. tostring(kv["$additive"]) .. tostring(kv["$vertexalpha"]) .. kv["$vertexcolor"], "nilnilnil1")
	check.eq(tris, 1, "the front only")
	check.eq(p.live[1].over, true)
	hit = true
	KH2Sora.FX.draw(FxPlay.frames(p, 0), true)
	check.eq(p.live[1].over, nil, "a wall before it")
	p.live[1].view = true; KH2Sora.FX.draw(FxPlay.frames(p, 0), true); check.eq(p.live[1].over, true, "what hangs on the camera: nothing is before it, also under a low ceiling"); p.live[1].view = nil
	E.over = nil; p.live[1].over = true
	KH2Sora.FX.draw(FxPlay.frames(p, 0), true)
	check.eq(p.live[1].over, true, "not asked: left alone")
	_G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh, _G.EyePos, _G.util = old[1], old[2], old[3], old[4], old[5], old[6]
end)

-- review I1: the message's number reaches the pick
check.run("on_hit_left_hand", function()
	cv.kh2sora_feature_drive = 1; logs = {}
	GEN["kh2sora/gen/valor_blade.lua"].l.a304 = { win = { { 10, 14, 5, 1, 5 } } }
	KH2Sora.FormGen = { [VALOR] = { atkp = { [5] = { effect = 1, power = 5, sound = 500005 }, [9] = { effect = 2, power = 5, sound = 500003 } } } }
	local a = sora(1, VALOR)
	a.EyeAngles, a.IsPlayer, a.GetAngles = nil, function() return true end, function() return { y = 0 } end
	a.GetModeGFR, a.GetClockFrac = function(s) return s.frame or 0 end, function() return 0 end
	players = { a }; run(1); swing(a, "a304"); a.frame = 12
	KH2Sora.FX.on_hit(a, Vector(1, 2, 3), 5); check.eq(count("atkp=5 elem=hit owner=key form=valor"), 1)
	KH2Sora.FX.on_hit(a, Vector(1, 2, 3), 3); check.eq(count("atkp=9 elem=hit_finish owner=key form=valor"), 1)
	stop(a); run(186); players = {}; run(186)
end)

-- kbhit: every Keyblade's own hit sparks (gen/fxdrive.lua kb). p.kb / p.kbl = the Keyblade drawn in his right / left hand
local function kbBuild(on)
	local I = GEN["kh2sora/gen/fxdrive.lua"]
	I.kb = on and {} or nil
	for _, st in ipairs({ "n0", "10" }) do
		local names, el = {}, {}
		for i = 0, 3 do
			names[i + 1], el[i] = "w_ex010_" .. st .. "." .. i, "w_ex010_" .. st .. "." .. i
			I.pack_of[el[i]] = on and "kb_" .. st or nil
		end
		FILES["fx/kb_" .. st .. ".dat"], I.packs["kb_" .. st] = pack(names), on and { file = "fx/kb_" .. st .. ".dat" } or nil
		if on then I.kb[st] = { el = el, trail = { tex = "fx" .. st, blend = 1, color = { 1, 2, 3 }, segs = 4 } } end
	end
end
local function hitter(id, form)
	local a = sora(id, form)
	a.IsPlayer, a.GetAngles = function() return true end, function() return { y = 0 } end
	a.GetModeGFR, a.GetClockFrac = function(s) return s.frame or 0 end, function() return 0 end
	return a
end
local function live(elem)
	local n = 0
	local real = KH2Sora.FX.draw
	KH2Sora.FX.draw = function(l) for _, f in ipairs(l) do if f.elem == elem then n = n + 1 end end end
	hooks["PostDrawTranslucentRenderables/kh2sora_fx"](false, false, false)
	KH2Sora.FX.draw = real
	return n
end
local function kbStart(on)
	players = {}; run(186); kbBuild(on)
	cv.kh2sora_feature_drive, cv.kh2sora_debug_fx = 0, 1
	KH2Sora.KbOn = function() return true end
	KH2Sora.DrawnKb = function(p, left) return left and p.kbl or p.kb or "00" end
	KH2Sora.HeldKeyblade = function(p) return p.held or "00" end
	KH2Sora.HeldSlot = function() return nil end
	KH2Sora.CombatGen = { atkp = { [1] = { effect = 1, power = 5 }, [2] = { effect = 2, power = 5 } } }
	GEN["kh2sora/gen/blade.lua"].a301 = { win = { { 10, 14, 2, 1, 5 } } }
	logs = {}
end
local P = function() return Vector(1, 2, 3) end

check.run("kb_own_hit_and_finisher", function()
	kbStart(true)
	local a, b, c = hitter(1, 0), hitter(2, 0), hitter(3, 0)
	a.kb, b.kb = "n0", "10"
	players = { a, b, c }; run(1)
	check.eq(count("FX drive pack kb_n0"), 1, "decoded when he is first seen with it, before a hit"); check.eq(count("FX drive pack kb_10"), 1)
	swing(a, "a300"); a.frame = 12; swing(b, "a301"); b.frame = 12; swing(c, "a300"); c.frame = 12
	KH2Sora.FX.on_hit(a, P(), 5, 90); KH2Sora.FX.on_hit(b, P(), 5, 90); KH2Sora.FX.on_hit(c, P(), 5, 90)
	check.eq(count("FX drive spawn ply=1 elem=w_ex010_n0.1 bone=point"), 1, "a hit"); check.eq(count("FX drive spawn ply=2 elem=w_ex010_10.2 bone=point"), 1, "a finisher")
	check.eq(count("FX drive spawn"), 2, "the Kingdom Key: gen/fx.lua's, as before")
	-- another Keyblade in the middle of a fight
	a.kb = "10"; KH2Sora.FX.on_hit(a, P(), 5, 90); check.eq(count("FX drive spawn ply=1 elem=w_ex010_10.1"), 1)
	a.kb = "00"; KH2Sora.FX.on_hit(a, P(), 5, 90); check.eq(count("FX drive spawn"), 3)
end)

check.run("kb_spark_out_of_a_swing", function() -- finalair: each hand its own Keyblade's, in a jump
	kbStart(true); cv.kh2sora_feature_drive = 1
	local a = hitter(1, 5)
	KH2Sora.FormDrawn = function(p) return p.form ~= 0 and "final" or nil end
	a.kb, a.kbl = "n0", "10"; players = { a }; run(1); a.mseq = 1; stop(a); logs = {}
	KH2Sora.FX.on_hit(a, P(), 5, 90, false, 2, false, 5); check.eq(count("FX drive spawn ply=1 elem=w_ex010_n0.2 bone=point"), 1)
	KH2Sora.FX.on_hit(a, P(), 5, 90, true, 1, false, 5); check.eq(count("FX drive spawn ply=1 elem=w_ex010_10.1 bone=point"), 1)
	KH2Sora.FormDrawn = nil
end)

check.run("kb_place_and_turn", function()
	kbStart(true)
	local a = hitter(1, 0)
	a.kb = "n0"; players = { a }; run(1); swing(a, "a300"); a.frame = 12
	KH2Sora.FX.on_hit(a, P(), 5, 90)
	local got
	local real = KH2Sora.FX.draw
	KH2Sora.FX.draw = function(l) for _, f in ipairs(l) do if f.elem == "w_ex010_n0.1" then got = { f.pos.x, f.pos.y, f.pos.z, f.yaw, f.bound } end end end
	hooks["PostDrawTranslucentRenderables/kh2sora_fx"](false, false, false)
	KH2Sora.FX.draw = real
	check.eq(got and table.concat({ got[1], got[2], got[3], got[4] }, " "), "1 2 3 90")
end)

check.run("kb_left_hand", function()
	kbStart(true)
	cv.kh2sora_feature_drive = 1
	KH2Sora.FormGen = { [VALOR] = { atkp = { [1] = { effect = 1, power = 5, sound = 500005 } } } }
	local a = hitter(1, VALOR)
	a.kb, a.kbl = "n0", "10"
	KH2Sora.FormDrawn = function(p) return p.form ~= 0 and "valor" or nil end
	players = { a }; run(1); check.eq(count("FX drive pack kb_"), 2, "both hands' are decoded")
	swing(a, "a300"); a.frame = 12
	KH2Sora.FX.on_hit(a, P(), 5, 90, true); check.eq(count("FX drive spawn ply=1 elem=w_ex010_10.1"), 1, "the left blade's")
	KH2Sora.FX.on_hit(a, P(), 5, 90, false); check.eq(count("FX drive spawn ply=1 elem=w_ex010_n0.1"), 1, "the right one's")
	a.kbl = "00"; local n = count("FX drive spawn ply=1 elem=w_ex010"); KH2Sora.FX.on_hit(a, P(), 5, 90, true)
	check.eq(count("FX drive spawn ply=1 elem=w_ex010"), n, "the Kingdom Key in the left hand: the plain spark")
	KH2Sora.FormDrawn = nil
end)

check.run("kb_out_of_view", function()
	kbStart(true)
	local a = hitter(1, 0)
	a.kb, a.held = "00", "n0"; players = { a }; run(1); a.dorm = true; run(1)
	swing(a, "a300"); a.frame = 12; KH2Sora.FX.on_hit(a, P(), 5, 90); run(0.5)
	check.eq(count("FX drive spawn ply=1 elem=w_ex010_n0.1"), 1, "nobody draws him here: the one he holds")
end)

check.run("kb_old_build_or_missing_pack", function()
	kbStart(false)
	local a = hitter(1, 0)
	a.kb = "n0"; players = { a }; run(1); swing(a, "a300"); a.frame = 12
	KH2Sora.FX.on_hit(a, P(), 5, 90); check.eq(count("FX drive spawn"), 0); check.eq(count("FX drive pack"), 0)
	check.eq(count("elem=hit owner=key"), 1, "today's spark")
	kbStart(true); FILES["fx/kb_n0.dat"] = nil
	local real, spawned = KH2Sora.FX.spawn, 0
	KH2Sora.FX.spawn = function(e) if e == "hit" then spawned = spawned + 1 end return true end
	players = { a }; run(1); KH2Sora.FX.on_hit(a, P(), 5, 90)
	KH2Sora.FX.spawn = real
	check.eq(spawned, 1, "no pack: the Kingdom Key's")
	KH2Sora.KbOn = function() return false end; kbBuild(true); logs = {}
	run(186); KH2Sora.FX.on_hit(a, P(), 5, 90); check.eq(count("FX drive spawn"), 0, "kh2sora_feature_keyblades 0")
end)

check.run("kb_what_is_kept", function()
	kbStart(true)
	local a, b = hitter(1, 0), hitter(2, 0)
	a.kb = "n0"; players = { a, b }; run(1); logs = {}
	run(200); check.eq(count("FX drive drop"), 0, "in his hand: it stays")
	-- a Drive and back beside him: the drive packs go when nothing of theirs is in use, his Keyblade's stays
	cv.kh2sora_feature_drive = 1; b.form = VALOR; run(1); check.eq(count("FX drive pack drive"), 1); b.form = 0; run(200)
	check.eq(count("FX drive drop n=1 why=unworn form=valor"), 1); check.eq(count("FX drive drop n=1 why=idle"), 1, "sora.15, the Revert's")
	check.eq(count("FX drive pack kb_"), 0, "never read again")
	logs = {}; b.form = VALOR; run(1); check.eq(count("FX drive pack drive"), 1, "and it all comes back"); b.form = 0
	cv.kh2sora_feature_drive = 0; run(1); check.eq(count("FX drive pack kb_"), 0, "Drive off: kept too")
	a.kb = "10"; run(186); check.eq(count("FX drive drop n=3 "), 1, "put away for the grace time"); check.eq(count("FX drive pack kb_10"), 1)
end)

-- on a slow PC the decoding takes more than one Think: that counted as "something is in use", and 180 s later as an idle drop of nothing
check.run("kb_slow_decode_is_no_drop", function()
	kbStart(true)
	local real, t = _G.SysTime, 0
	_G.SysTime = function() t = t + 0.0011 return t end
	local a = hitter(1, 0)
	a.kb = "n0"; players = { a }; run(1)
	_G.SysTime = real
	check.eq(count("FX drive pack kb_n0"), 1); logs = {}
	run(200); check.eq(count("FX drive drop"), 0, "nothing was put away")
	swing(a, "a300"); a.frame = 12; KH2Sora.FX.on_hit(a, P(), 5, 90)
	check.eq(count("FX drive spawn ply=1 elem=w_ex010_n0.1"), 1, "its spark is there at once"); check.eq(count("FX drive pack"), 0)
end)

check.run("kb_no_garbage_while_it_rests", function()
	kbStart(true)
	local a = hitter(1, 0)
	a.kb, a.kbl = "n0", "n0"; players = { a }; run(2)
	local think = hooks["Think/kh2sora_fx"]
	local function grown(kb)
		a.kb, a.kbl = kb, kb
		for _ = 1, 50 do now = now + 0.001 think() end
		collectgarbage() collectgarbage("stop")
		local k = collectgarbage("count")
		for _ = 1, 200 do think() end
		k = collectgarbage("count") - k
		collectgarbage("restart")
		return k * 1024 / 200
	end
	local with, without = grown("n0"), grown("00")
	check.eq(with - without < 200, true, ("%.0f bytes a Think, %.0f without"):format(with, without))
end)

check.run("kb_trail_look", function() -- the ribbon: his own Keyblade's picture, colour and blend; the Kingdom Key's from gen/fx.lua
	kbStart(true)
	local a = hitter(1, 0)
	a.kb, a.kbl = "n0", "00"
	local look = KH2Sora.FX.kb_look(a, false)
	check.eq(look and look.tex, "fxn0"); check.eq(KH2Sora.FX.kb_look(a, true), nil)
	a.kb = "10"; check.eq(KH2Sora.FX.kb_look(a, false).tex, "fx10", "changed: at once")
	kbBuild(false); a.kb = "zz"; check.eq(KH2Sora.FX.kb_look(a, false), nil)
end)
players = {}; run(186); kbBuild(false); KH2Sora.KbOn, KH2Sora.DrawnKb = nil, nil

-- kbhit: a part KH2 draws nearer in depth: moved towards the eye, unless a wall of the map stands between the eye and the effect (ours)
check.run("nearer_but_not_through_a_wall", function()
	local FXP = require("kh2sora.core.fxplay")
	local old = { EyePos, EyeAngles, util.TraceLine, MASK_SOLID_BRUSHONLY, FXP.nearer }
	local wall, traces, seen = nil, 0, {}
	_G.EyePos = function() return Vector(0, 0, 0) end
	_G.EyeAngles = function() return { Right = function() return Vector(0, -1, 0) end, Up = function() return Vector(0, 0, 1) end, Forward = function() return Vector(1, 0, 0) end } end
	_G.MASK_SOLID_BRUSHONLY = 1
	util.TraceLine = function(t) traces = traces + 1 return { Hit = wall ~= nil, HitPos = Vector(wall or 200, 0, 0) } end
	FXP.nearer = function(_, n, eye, fwd, cm) seen[#seen + 1] = cm check.eq(fwd.x, 1) check.eq(eye.x, 0) end
	local tri = { 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1 }
	local v = {}
	for _ = 1, 3 do for _, x in ipairs(tri) do v[#v + 1] = x end end
	local function draw(at)
		seen, traces = {}, 0
		KH2Sora.FX.draw({ { elem = "x", frame = 0, u = 0, pos = Vector(at or 200, 0, 0), yaw = 0, alpha = 1, inst = { e = { frames = {} } },
			frame_data = { batches = { { blend = 0, flags = 1, verts = v }, { blend = 0, flags = 1, verts = v, push = -80 }, { blend = 0, flags = 1, verts = v, push = -30 } } } } })
		return table.concat(seen, " ")
	end
	check.eq(draw(), "-80 -30"); check.eq(traces, 1, "one look for the whole effect")
	wall = 120; check.eq(draw(), "", "a wall before it")
	wall = 196; check.eq(draw(), "-80 -30", "the wall or floor it sits on is none")
	-- D-BOSS-88: grass and slopes rise a little in front of an effect at his feet: seen from a low camera that is no wall
	util.TraceLine = function(t) traces = traces + 1 return { Hit = t.endpos.z < 10, HitPos = Vector(120, 0, 0) } end
	check.eq(draw(), "-80 -30", "a bump of the ground"); check.eq(traces, 2)
	_G.EyePos, _G.EyeAngles, util.TraceLine, _G.MASK_SOLID_BRUSHONLY, FXP.nearer = unpack(old, 1, 5)
end)

-- D-BOSS-85: the ground under a light that lies on it is looked for once where it stands, again when it went on; not for anything else
check.run("light_on_the_ground", function()
	local FxPlay = require("kh2sora.core.fxplay")
	local old, now = { _G.EyeAngles, _G.util.TraceLine, _G.UnPredictedCurTime }, 100
	_G.EyeAngles = function() return { Right = function() return { x = 0, y = -1, z = 0 } end, Up = function() return { x = 0, y = 0, z = 1 } end } end
	_G.UnPredictedCurTime = function() return now end
	local looks = 0
	_G.util.TraceLine = function(t)
		looks = looks + 1
		return { Hit = true, HitPos = { x = t.start.x, y = t.start.y, z = t.start.x * 0.5 } }
	end
	cv.kh2sora_fx_smooth = 0
	local function elem(flags, oy, y) return { up = flags == 5 and { x = 0, y = 1, z = 0 } or nil, frames = { { batches = { { tex = "g", blend = 0, flags = flags, verts = { 0, y, 0, 9, oy, 0, 0, 1, 1, 1, 1, 0, y, 0, -9, oy, 0, 0, 1, 1, 1, 1, 0, y, 0, 9, -oy, 0, 0, 1, 1, 1, 1 } } } } } } end
	local p = FxPlay.new({ frameHz = 60, elements = {} })
	local function spawn(e) p.live = {} FxPlay.spawn(p, "g", { x = 0, y = 0, z = 0 }, 0, now, nil, { e = e }) return p.live[1] end
	local function draw() pcall(KH2Sora.FX.draw, FxPlay.frames(p, now)) end
	local inst = spawn(elem(5, 9, 1))
	draw(); check.eq(looks, 5); check.near(inst.ground.x / inst.ground.z, -0.5, 1e-9)
	draw(); draw(); check.eq(looks, 5, "it stands")
	inst.pos = { x = 40, y = 0, z = 20 }
	draw(); check.eq(looks, 5, "not every frame"); now = now + 0.06; inst.t0 = now
	draw(); check.eq(looks, 10, "it went on")
	inst.pos = { x = 40, y = 0, z = 90 }; now = now + 0.06; inst.t0 = now
	draw(); check.eq(inst.ground, nil, "in the air")
	looks = 0
	spawn(elem(1, 9, 1)); draw(); spawn(elem(0, 0, 80)); draw(); check.eq(looks, 0, "sparks and what stands do not ask")
	spawn(elem(0, 0, 1)); draw(); check.eq(looks, 5, "a landing ring does")
	_G.EyeAngles, _G.util.TraceLine, _G.UnPredictedCurTime = old[1], old[2], old[3]
end)

check.run("ready_for_a_boss_fight", function() -- D-FX-26
	players = {}; run(400); logs = {}
	cv.kh2sora_feature_drive, cv.kh2sora_feature_magic = 1, 1
	for _, n in ipairs({ "valor", "wisdom", "limit", "master", "final", "anti" }) do cv["kh2sora_feature_" .. n] = 1 end
	local held, waits, me, fight = true, true, nil, true
	local oldLocal = rawget(_G, "LocalPlayer")
	_G.LocalPlayer = function() return me end
	KH2Sora.FxReady = { lean = false, intro = function() return INTRO == true end, held = function() return held end, fight = function() return fight end, all = function() return fight end, waits = function() return waits end, forms = function() return { 1, 4 } end }
	local a, b = sora(1, 0), sora(2, 0)
	for _, p in ipairs({ a, b }) do p.pts = 0; p.GetDrivePts = function(s) return s.pts end end
	me = a; players = { a, b }
	run(3); check.eq(count("FX drive pack"), 0, "the spells come first")
	waits = false
	run(3); check.eq(count("FX drive pack valor"), 1); check.eq(count("FX drive pack master"), 1); check.eq(count("FX drive pack limit"), 1, "an empty gauge does not matter")
	check.eq(count("FX drive pack ground"), 0, "Anti Form (its spark is in that pack) is in no list"); cv.kh2sora_feature_anti = nil
	check.eq(KH2Sora.FX.decoded().busy, false); check.eq(KH2Sora.FX.decoded().n > 3, true)
	run(400); check.eq(count("FX drive drop"), 0, "they stay as long as a boss is there")
	a.form = MASTER; run(200); a.form = 0; run(200); check.eq(count("FX drive drop"), 0, "also while he is in one of them")
	held = false; run(190); check.eq(count("FX drive drop") > 0, true, "after it: as ever")
	-- before any fight: what his gauge pays, kept as long as he is Sora
	run(200); logs = {}; held, fight = true, false
	run(3); check.eq(count("FX drive pack"), 0); a.pts = 250; run(3); check.eq(count("FX drive pack valor"), 1); check.eq(count("FX drive pack master"), 0)
	run(400); check.eq(count("FX drive drop"), 0); held, fight, a.pts = false, true, 0; run(190)
	-- 32 bits: only what his gauge pays
	logs = {}; run(200); logs = {}; held = true; KH2Sora.FxReady.lean = true
	run(3); check.eq(count("FX drive pack"), 0); a.pts = 250; run(3); check.eq(count("FX drive pack valor"), 1); check.eq(count("FX drive pack master"), 0)
	KH2Sora.FxReady, _G.LocalPlayer = nil, oldLocal
	players = {}; run(400)
end)

-- D-BOSS-570: in a new boss's fight cl_bossfx.lua draws them among his
check.run("given_to_a_boss's_list", function()
	local pass, drew, hook_ = KH2Sora.FX.draw, 0, hooks["PostDrawTranslucentRenderables/kh2sora_fx"]
	KH2Sora.FX.draw = function() drew = drew + 1 end
	local first = 0 KH2Sora.BossFxFirst = function() first = first + 1 end
	frameNo = frameNo + 1 check.eq(type(KH2Sora.FxGives.fx()), "table") check.eq(drew, 0) check.eq(KH2Sora.FxGives.fx(), nil, "once")
	hook_(false, false, false) check.eq(drew, 0, "drawn there") check.eq(first, 1)
	frameNo = frameNo + 1 hook_(false, false, false) check.eq(drew, 1, "the next picture: by itself")
	-- D-BOSS-651: a boss's farewell begins: those of who is in it go
	local FxPlay, seen_ = require("kh2sora.core.fxplay"), nil
	local drop = FxPlay.drop FxPlay.drop = function(_, gone) seen_ = gone return 0 end
	KH2Sora.FxAnew.fx(function(p) return p == 1 end) FxPlay.drop = drop
	check.eq(seen_({ owner = 1 }), true) check.eq(seen_({ follow = 1 }), true) check.eq(seen_({ owner = 2 }), false) check.eq(seen_({}), false)
	KH2Sora.FX.draw, KH2Sora.BossFxFirst = pass, nil
end)

check.run("not_in_the_water_in_a_boss_fight", function()
	local asked, dry = {}, true
	KH2Sora.BossDry = function(who, live) asked[#asked + 1] = who; check.eq(type(live), "table"); return dry end
	local pass, drew = KH2Sora.FX.draw, 0
	KH2Sora.FX.draw = function() drew = drew + 1 end
	hooks["PostDrawTranslucentRenderables/kh2sora_fx"](false, false, false); check.eq(drew, 0); check.eq(asked[1], "fx")
	dry = false
	hooks["PostDrawTranslucentRenderables/kh2sora_fx"](false, false, false); check.eq(drew, 1)
	KH2Sora.FX.draw, KH2Sora.BossDry = pass, nil
end)

check.run("ready_has_only_the_small_share", function() -- what is needed now has its own; over the limit the forms his gauge does not pay go
	local FxDrive, Flow = require("kh2sora.core.fxdrive"), require("kh2sora.core.fxflow")
	local a, oldLocal = sora(1, 0), rawget(_G, "LocalPlayer")
	a.pts = 0; a.GetDrivePts = function(s) return s.pts end
	a.GetAngles = function() return { y = 0 } end
	_G.LocalPlayer = function() return a end
	KH2Sora.FxReady = { lean = false, intro = function() return INTRO == true end, held = function() return true end, fight = function() return FIGHT ~= false end, all = function() return FIGHT ~= false end, waits = function() return false end, forms = function() return { VALOR, MASTER } end }
	kbBuild(true); KH2Sora.KbOn, KH2Sora.DrawnKb = function() return true end, function() return "00" end
	KH2Sora.HeldSlot = function(_, id) return id == MASTER and "n0" or nil end
	cv.kh2sora_feature_drive = 1; logs = {}; players = { a }
	local function busy(n) -- n Thinks in which others have used 1.5 ms before
		for _ = 1, n do
			now, frameNo = now + 0.05, frameNo + 1
			KH2Sora.FX.budget(1); KH2Sora.FX.spent(1.5); hooks["Think/kh2sora_fx"]()
		end
	end
	busy(60); check.eq(count("FX drive pack"), 0, "only made ready: it waits for a frame with time")
	KH2Sora.FX.code(a, "shot"); a.form = 3; KH2Sora.FX.code(a, "shot"); busy(3); check.eq(count("FX drive pack limit"), 1, "used: at once"); a.form = 0
	run(3); check.eq(count("FX drive pack master"), 1); check.eq(count("FX drive pack kb_n0"), 1, "Master's left Keyblade")
	KH2Sora.DrawnKb = function() return "n0" end; run(1); KH2Sora.DrawnKb = function() return "00" end -- held for a moment
	a.base, a.mseq = "a314", 5; run(1); a.base, a.mseq = "idle", 6; check.eq(count("FX drive pack ground"), 1, "a move of his")
	run(400); check.eq(count("FX drive drop"), 0, "it stays")
	-- time that is left: at the player's cap up to 1 ms a frame, else next to nothing in a fight
	local ft
	_G.RealFrameTime = function() return ft end
	local function share(f, n) -- the mean of the last 100 of n frames that long
		ft = f
		local sum = 0
		for i = 1, n do
			frameNo = frameNo + 1
			local ms = KH2Sora.FX.small()
			if ms > 0 then KH2Sora.FX.spent(ms) end
			if i > n - 100 then sum = sum + ms end
		end
		return sum / 100
	end
	cv.fps_max = 144
	check.eq(share(1 / 144, 400) > 0.95, true, "at the cap")
	_G.RealFrameTime = function() return ft end
	FIGHT = false; check.eq(share(1 / 144, 500) > 2.8, true, "nobody fights: more"); FIGHT = nil
	check.eq(share(1 / 144, 100) <= 1.05, true, "at once less when one begins")
	local uneven = 0
	local slow = function() uneven = uneven + 1 return uneven % 2 == 0 and 1 / 110 or 1 / 135 end
	_G.RealFrameTime = slow
	local low = share(0, 400); check.eq(low, 0, "below it, in a fight: it rests")
	FIGHT = false; low = share(0, 400); check.eq(low > 0.25 and low < 0.35, true, "outside one it must be done some day: " .. low); FIGHT = nil
	_G.RealFrameTime, cv.fps_max = nil, nil
	-- the smoothing
	local real, order = Flow.build, {}
	Flow.build = function(e) order[#order + 1] = e.id; e.flow = true; return { paired = 0, tris = 0, blended = 0, moved = 0 } end
	cv.kh2sora_fx_smooth = 1; run(2); order = {}
	local FxPlay = require("kh2sora.core.fxplay")
	local e = {}
	for i = 1, 3 do e[i] = { id = i, frames = { { batches = {} } } }; KH2Sora.FX.flow_ahead(e[i]) end
	busy(5); check.eq(#order, 0, "nothing on the screen waits for them")
	local p = FxPlay.new({ frameHz = 60, elements = {} })
	FxPlay.spawn(p, "t", { x = 0, y = 0, z = 0 }, 0, 0, nil, { e = e[3] })
	local oldAng = _G.EyeAngles
	_G.EyeAngles = function() return { Right = function() return { x = 0, y = -1, z = 0 } end, Up = function() return { x = 0, y = 0, z = 1 } end } end
	now, frameNo = now + 0.05, frameNo + 1
	KH2Sora.FX.draw(FxPlay.frames(p, 0.001)); hooks["Think/kh2sora_fx"]()
	check.eq(order[1], 3, "the drawn one first")
	busy(3); order = {}; KH2Sora.FX.flow_ahead({ id = 4, frames = { { batches = {} } } }); busy(3); check.eq(#order, 0, "in the fight: no time left")
	INTRO = true; busy(3); INTRO = nil; check.eq(#order > 0, true, "while nobody fights yet: 2 ms, so 0.5 are left")
	-- the boss's own that is not on the screen goes last, and nobody waits for it
	local function el(id) return { id = id, frames = { { batches = {} } } } end
	local boss, his = el(10), el(11)
	run(1); order = {}
	KH2Sora.FX.flow_ahead(boss, true); KH2Sora.FX.flow_ahead(his)
	check.eq(KH2Sora.FX.unsmoothed({ his }), true); check.eq(KH2Sora.FX.decoded().busy, false, "the forms are done")
	run(0.2); check.eq(table.concat(order, " "), "11 10"); check.eq(KH2Sora.FX.unsmoothed({ his, false }), false)
	Flow.build, _G.EyeAngles, cv.kh2sora_fx_smooth = real, oldAng, 0
	-- the limit
	local bytes = FxDrive.bytes
	FxDrive.bytes = function() return 97 * 1048576 end
	a.pts = 250; a.form = 3; KH2Sora.FX.code(a, "arcanum"); run(1); a.form = 0; run(10)
	FxDrive.bytes = bytes
	check.eq(count("why=unworn form=master"), 1, "his gauge does not pay it"); check.eq(count("why=unworn form=valor"), 0, "this one it does")
	KH2Sora.FxReady, _G.LocalPlayer = nil, oldLocal
	kbBuild(false); players = {}; run(400)
end)

-- the light a form keeps on (EXE): the loops his entry starts belong to his body, not to that motion
check.run("what_a_form_starts_stays_until_its_body_goes", function()
	cv.kh2sora_debug_fx = 1
	local V = GEN["kh2sora/gen/fxdrive.lua"].forms.valor
	V.entry, V.elements[2] = { "valor.5" }, "valor.5"
	local function run(t) for _ = 1, math.floor(t * 20 + 0.5) do now, frameNo = now + 0.05, frameNo + 1; hooks["Think/kh2sora_fx"]() end end -- (nothing is drawn here)
	local on, off = "FX form light ply=1 form=valor on", "FX form light ply=1 form=valor off"
	local function lit() local n = 0 for _, i in ipairs(KH2Sora.FX.live()) do if i.elem == "valor.5" then n = n + 1 end end return n end
	players = {}; run(192)
	local a = sora(1, 0); a.base = "idle"; players = { a }; run(1); logs = {}
	a.form, a.base, a.mseq = VALOR, "entry", 2; run(0.5)
	check.eq(lit(), 1); check.eq(count(on), 1)
	-- his entry begins again in the same form (another motion instance): the light starts anew with it, one and not two (review, minor 2)
	local was = KH2Sora.FX.live()[1].t0
	a.mseq = 7; run(0.2); check.eq(lit(), 1, "one light"); check.eq(count(on), 2); check.eq(KH2Sora.FX.live()[1].t0 > was, true, "the new one"); run(0.5); check.eq(count(on), 2, "once for the instance")
	-- a build that can close the round says so in its index (builder/gmod/fxround.py): that goes before the client's own
	check.eq(KH2Sora.FX.live()[1].turn, 20); V.round = { ["valor.5"] = 240 }; a.mseq = 8; run(0.2)
	check.eq(KH2Sora.FX.live()[1].turn, 240); check.eq(KH2Sora.FX.live()[1].mix, nil); V.round = nil; logs = { on }
	a.base, a.mseq = "run", 3; run(30)
	check.eq(lit(), 1, "half a minute on: his entry is long over"); check.eq(count("FX drive cut"), 0); check.eq(count(on), 1, "started once")
	a.form, a.base, a.mseq = 0, "idle", 4; run(0.05)
	check.eq(lit(), 0, "Revert: gone at once"); check.eq(count(off), 1)
	-- somebody who is in his form already when this player sees him: the light is on, without the flash of the change
	a.form, a.base, a.mseq = VALOR, "idle", 5; a.dorm = true; run(1); check.eq(lit(), 0)
	a.dorm = false; run(1); check.eq(lit(), 1)
	for _, i in ipairs(KH2Sora.FX.live()) do if i.elem == "valor.5" then check.eq(now - i.t0 >= 1, true, "past the flash") end end
	a.dorm = true; run(0.1); check.eq(lit(), 0, "out of view"); a.dorm = false; run(0.1); check.eq(lit(), 1, "and back")
	cv.kh2sora_feature_drive = 0; run(0.1); check.eq(lit(), 0, "Drive off"); cv.kh2sora_feature_drive = 1
	run(1); check.eq(lit(), 1)
	local real = _G.IsValid; _G.IsValid = function(e) return e ~= a and real(e) end
	players = {}; run(0.1); _G.IsValid = real; check.eq(lit(), 0, "he left the server")
	cv.kh2sora_debug_fx, V.entry, V.elements[2] = nil, nil, nil
end)
check.run("a_forms_light_is_seen_only_on_a_sora_that_is_drawn", function()
	local V = GEN["kh2sora/gen/fxdrive.lua"].forms.valor
	V.entry, V.elements[2] = { "valor.5" }, "valor.5"
	local rt
	local realRender, realDraw = _G.render, KH2Sora.FX.draw
	_G.render = setmetatable({ GetRenderTarget = function() return rt end }, { __index = realRender })
	local shown
	KH2Sora.FX.draw = function(live) shown = 0 for _, f in ipairs(live) do if f.elem == "valor.5" and f.alpha > 0 then shown = shown + 1 end end end
	local function think(t) for _ = 1, math.floor(t * 20 + 0.5) do now, frameNo = now + 0.05, frameNo + 1; hooks["Think/kh2sora_fx"]() end end
	local function pic(who, target) rt = target; if who then hooks["PostPlayerDraw/kh2sora_fx"](who) end hooks["PostDrawTranslucentRenderables/kh2sora_fx"](false, false, false) rt = nil return shown end
	players = {}; think(192)
	local a = sora(1, VALOR); a.base = "idle"; a.Alive = function() return true end; a.LookupBone = function() return nil end; players = { a }; think(2)
	check.eq(pic(a), 1); think(0.05); check.eq(pic(nil), 0, "he ran out of the picture, or is hidden: no hands of light in the air")
	think(0.05); check.eq(pic(a), 1, "and back")
	think(0.05); check.eq(pic(nil, {}), 1, "the water's picture is made before him: the last picture counts"); check.eq(pic(nil), 0)
	think(0.05); check.eq(pic(a, {}), 1, "first person: he is in the mirror"); check.eq(pic(nil), 0, "but not before his own eyes")
	-- effects off and on, in the form: the light comes back
	cv.kh2sora_feature_fx = 0; think(0.1); cv.kh2sora_feature_fx = 1; think(1); check.eq(pic(a), 1, "off and on")
	-- one that is decoded too late for its trigger
	local real = KH2Sora.FX.budget
	players = {}; think(192); a.form, a.base = 0, "idle"; players = { a }; think(0.5)
	KH2Sora.FX.budget = function() return 0 end; a.form, a.base, a.mseq = VALOR, "entry", 9; think(0.3); a.base, a.mseq = "idle", 10; think(3)
	KH2Sora.FX.budget = real; think(1); check.eq(pic(a), 1, "after a slow decode"); check.eq(shown, 1, "one, not two")
	_G.render, KH2Sora.FX.draw, V.entry, V.elements[2] = realRender, realDraw, nil, nil
end)
-- costumes plan Task 8: what belongs to a Sora in Timeless River's clothes is grey: his picture's grey copy, his corners' colours by KH2's weights
check.run("grey_for_timeless_river", function()
	local FxPlay = require("kh2sora.core.fxplay")
	FILES["lua/kh2sora/gen/fxgrey.lua"] = "return { v = 1, tex = { fx9 = { 0.5, 0.25, 0 }, fx7 = { 0.5, 0.25, 0 } } }"
	local asked = 0; KH2Sora.HasFile = function(f) asked = asked + 1; return f ~= "materials/kh2sora/fx/fx7_g.vtf" end
	dofile("addon/kh2sora/lua/kh2sora/cl_fx.lua")
	local old = { _G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh }
	_G.EyeAngles = function() return { Right = function() return { x = 0, y = -1, z = 0 } end, Up = function() return { x = 0, y = 0, z = 1 } end } end
	_G.CreateMaterial = function(n, _, kv) return kv["$basetexture"] end
	_G.MATERIAL_TRIANGLES, _G.MATERIAL_QUADS = 2, 7
	local said = {}
	_G.render = { SetMaterial = function(m) said[#said + 1] = m:gsub("kh2sora/fx/", "") end }
	local nop = function() end
	_G.mesh = { Begin = nop, End = nop, Position = nop, TexCoord = nop, AdvanceVertex = nop, Color = function(r, g, b) said[#said] = said[#said]:gsub(" .*", "") .. " " .. r .. "," .. g .. "," .. b end }
	cv.kh2sora_fx_smooth = 0
	local a, b, boss = sora(1, 0), sora(2, 0), { npc = true }
	a.IsPlayer, b.IsPlayer, boss.IsPlayer = function() return true end, function() return true end, function() return false end
	KH2Sora.CostumeOf = function(p) return p.wears or "none" end
	local function plain(tex) local t = {}; for _ = 1, 3 do for _, v in ipairs({ 0, 0, 0, 0, 0, 0, 0, 100, 60, 20, 255 }) do t[#t + 1] = v end end; return { frames = { { batches = { { tex = tex, blend = 0, flags = 0, verts = t } } } } } end
	local function pic(list)
		local p = FxPlay.new({ frameHz = 60, elements = {} })
		for i, o in ipairs(list) do FxPlay.spawn(p, "t" .. i, { x = 0, y = 0, z = 0 }, 0, 0, o.follow, { e = plain(o.tex), owner = o.owner, by = o.by }) end
		said = {}
		KH2Sora.FX.draw(FxPlay.frames(p, 0))
		return table.concat(said, " | ")
	end
	local COLOUR = "fx9 100,60,20"
	check.eq(pic({ { tex = "fx9", owner = a }, { tex = "fx9", owner = b } }), COLOUR .. " | " .. COLOUR)
	a.wears = "wi"; b.wears = "nm"
	check.eq(pic({ { tex = "fx9", owner = a }, { tex = "fx9", owner = b } }), "fx9_g 65,65,65 | " .. COLOUR, "two side by side")
	check.eq(pic({ { tex = "fx9", by = a }, { tex = "fx9", follow = a }, { tex = "fx9", owner = boss }, { tex = "fx9" } }), "fx9_g 65,65,65 | fx9_g 65,65,65 | " .. COLOUR .. " | " .. COLOUR, "his hit spark, what hangs on him; not a boss's, not nobody's")
	check.eq(pic({ { tex = nil, owner = a } }), "vgui/white 70,70,70", "no picture: KH2's own weights"); check.eq(pic({ { tex = "fx8", owner = a } }), "fx8 100,60,20", "a picture without a copy keeps its colours, its corners too")
	for _ = 1, 3 do check.eq(pic({ { tex = "fx7", owner = a } }), "fx7 100,60,20", "its copy is not on this PC") end
	check.eq(asked, 2, "asked once a picture")
	a.wears = nil; check.eq(pic({ { tex = "fx9", owner = a } }), COLOUR, "changed while it runs")
	FILES["lua/kh2sora/gen/fxgrey.lua"] = nil; dofile("addon/kh2sora/lua/kh2sora/cl_fx.lua"); a.wears = "wi"
	check.eq(pic({ { tex = "fx9", owner = a } }), COLOUR, "a build without them: as before")
	KH2Sora.CostumeOf, KH2Sora.HasFile = nil, nil
	_G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh = old[1], old[2], old[3], old[4]
end)

-- .. and every way there knows whose it is
check.run("grey_knows_whose", function()
	FILES["lua/kh2sora/gen/fxgrey.lua"] = "return { v = 1, tex = { fx9 = { 0.5, 0.25, 0 } } }"
	dofile("addon/kh2sora/lua/kh2sora/cl_fx.lua")
	KH2Sora.CostumeOf = function(p) return p.wears or "none" end
	local El = GEN["kh2sora/gen/fx.lua"].elements
	local one = { frames = { { batches = {} } } }; for _ = 1, 600 do one.frames[#one.frames + 1] = one.frames[1] end
	for _, n in ipairs({ "hit", "hit_finish", "hit_guard", "sys11", "sys12", "sys13", "kbappear" }) do El[n] = one end
	local function by(elem)
		local w, real = nil, KH2Sora.FX.draw
		KH2Sora.FX.draw = function(l) for _, f in ipairs(l) do if f.elem == elem then w = f.inst.owner or f.inst.by or f.inst.kb or f.inst.follow or "nobody" end end end
		hooks["PostDrawTranslucentRenderables/kh2sora_fx"](false, false, false); KH2Sora.FX.draw = real
		return w
	end
	local function think() now, frameNo = now + 0.05, frameNo + 1; hooks["Think/kh2sora_fx"]() end
	-- the Guard's and the deflect's spark
	local a = hitter(1, 0)
	local n, m = 1, 1
	a.GetBlockSeq, a.GetBlockDir, a.GetSparkSeq, a.GetSparkDir = function() return n end, function() return Vector(1, 0, 0) end, function() return m end, function() return Vector(1, 0, 0) end
	players = { a }; think(); think(); n = 2; think(); check.eq(by("sys11"), a, "Guard"); m = 2; think(); check.eq(by("sys13"), a, "deflect")
	-- Sephiroth's Block: a blow every 4 GFR on his Keyblade: a spark each, in a pool of their own, the sound at most every 10 GFR (FOOTAGE)
	local snds, was = 0, KH2Sora.Sound
	KH2Sora.Sound = { play_effect = function(_, el) check.eq(el, "sys13"); snds = snds + 1; return el end }
	local function own() local k = 0 for _, i in ipairs(KH2Sora.FX.live()) do if i.owner == a and i.pool == "parry" then k = k + 1 end end return k end
	for i = 1, 13 do KH2Sora.FX.deflect(a, Vector(i, 0, 40)); check.eq(own(), i); now = now + 4 / 60 end
	check.eq(snds, 5); KH2Sora.Sound = was
	-- his hit's
	KH2Sora.CombatGen = { atkp = { [1] = { effect = 1, power = 5 } } }
	a.mode, a.base, a.atk, a.frame = 12, "a300", 0, 12; KH2Sora.FX.on_hit(a, Vector(1, 2, 3), nil, 0, false, 1, false, 0)
	check.eq(by("hit"), a, "hit")
	-- the ribbon of his Keyblade, and a mesh that is kept (what stays the same is drawn from it)
	local Trail, Pick = require("kh2sora.core.trail"), require("kh2sora.core.fxpick")
	local old = { _G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh, _G.Mesh, _G.EyePos, _G.ScrW, Trail.new, Trail.strip, Pick.trail_quads }
	_G.CreateMaterial = function(_, _, kv) return kv["$basetexture"] end
	_G.EyeAngles = function() return { Forward = function() return Vector(1, 0, 0) end, Right = function() return Vector(0, -1, 0) end, Up = function() return Vector(0, 0, 1) end } end
	_G.MATERIAL_TRIANGLES, _G.MATERIAL_QUADS = 2, 7
	local nop, said, kept, into = function() end, {}, 0, nil
	_G.render = { SetMaterial = function(x) said[#said + 1] = x:gsub("kh2sora/fx/", "") end }
	_G.mesh = { Begin = function(x) into = type(x) == "table" and x or nil end, End = nop, Position = nop, TexCoord = nop, AdvanceVertex = nop,
		Color = function(r, g, b) local c = " " .. r .. "," .. g .. "," .. b; if into then into.c = c else said[#said] = said[#said]:gsub(" .*", "") .. c end end }
	Trail.new = function() return setmetatable({}, { __index = function(_, k) return k == "active" or nil end, __newindex = nop }) end
	Trail.strip = function() return { { inner = { x = 1, y = 2, z = 3 }, outer = { x = 4, y = 5, z = 6 }, alpha = 1, u = 0 } } end -- (as the real one: core/trail.lua)
	Pick.trail_quads = function() local v = {}; for i = 1, 4 do for _, x in ipairs({ i, i, i, 0, 0, 100, 60, 20, 255 }) do v[#v + 1] = x end end return v end
	El.kiseki = { tex = "fx9", blend = 0, segs = 4 }
	dofile("addon/kh2sora/lua/kh2sora/cl_fx.lua")
	KH2Sora.BladeDrawn = function() return false end
	a.Alive, a.LookupBone = function() return true end, function() return nil end
	local function ribbon() said = {}; frameNo = frameNo + 1; hooks["PostPlayerDraw/kh2sora_fx"](a); hooks["PostDrawTranslucentRenderables/kh2sora_fx"](false, false, false); return table.concat(said, " | ") end
	think(); a.wears = "none"; check.eq(ribbon(), "fx9 100,60,20"); a.wears = "wi"; check.eq(ribbon(), "fx9_g 65,65,65", "his ribbon")
	-- D-BOSS-570: his ribbon is an effect as the others: in a new boss's list it is drawn at its turn, by the one hook, and not again
	said, frameNo = {}, frameNo + 1; hooks["PostPlayerDraw/kh2sora_fx"](a); local r = KH2Sora.FxGives.fx(); check.eq(#said, 0); check.eq(r[#r].elem, "kiseki"); check.eq(r[#r].pos.x, 1, "D-BOSS-650: its place is the inner point of the newest edge")
	KH2Sora.FX.draw({ r[#r] }); check.eq(table.concat(said, " | "), "fx9_g 65,65,65"); hooks["PostDrawTranslucentRenderables/kh2sora_fx"](false, false, false); check.eq(#said, 1, "once"); check.eq(ribbon(), "fx9_g 65,65,65")
	-- kept
	local function u(v) v = v % 65536; return string.char(v % 256, math.floor(v / 256)) end
	local q = {}; for i = 1, 60 do q[i] = u(i) .. u(i % 7) .. u(i % 5) .. u(0) .. u(0) end
	local sky = { tex = "fx9", blend = 0, flags = 0, n = 60, p = table.concat(q), c = (u(0) .. u(0) .. string.char(100, 60, 20, 255)):rep(60), q = { 1, 1, 1 / 1024 } }
	local FxPlay, frames = require("kh2sora.core.fxplay"), {}
	for i = 1, 90 do frames[i] = { batches = { sky } } end
	_G.Mesh = function() kept = kept + 1; return { Draw = function(s) said[#said] = said[#said] .. s.c .. " kept" end, Destroy = nop } end
	_G.EyePos = function() return Vector(0, 0, 0) end
	_G.ScrW = function() return 1000 end
	_G.string.SetVector = nop
	cv.kh2sora_test_fxplain, cv.kh2sora_test_fxlook, cv.kh2sora_fx_smooth = 0, 1, 0
	local p = FxPlay.new({ frameHz = 60, elements = {} })
	FxPlay.spawn(p, "t", { x = 0, y = 0, z = 0 }, 0, 0, nil, { e = { frames = frames }, owner = a })
	local function draw(f) frameNo, said = frameNo + 1, {}; KH2Sora.FX.draw(FxPlay.frames(p, f / 60 + 1e-4)); return table.concat(said, " | ") end
	a.wears = "none"; local s; for f = 1, 12 do s = draw(f) end
	check.eq(s:find("^fx9 .*kept$") ~= nil and s:find("_g", 1, true) == nil, true, s)
	local coloured = s
	a.wears = "wi"; for f = 13, 24 do s = draw(f); check.eq(s:find("^fx9_g ") ~= nil, true, "at once, not the kept one: " .. s) end
	check.eq(s:find("kept", 1, true) ~= nil and kept == 2, true, "a mesh of its own")
	local r, g, b = s:match(" (%d+),(%d+),(%d+)"); check.eq(r == g and g == b, true, s)
	a.wears = "none"; check.eq(draw(25), coloured)
	_G.string.SetVector, cv.kh2sora_test_fxplain, cv.kh2sora_test_fxlook = nil, 1, nil
	KH2Sora.CostumeOf, KH2Sora.BladeDrawn, El.kiseki = nil, nil, nil
	for _, k in ipairs({ "hit", "hit_finish", "hit_guard", "sys11", "sys12", "sys13", "kbappear" }) do El[k] = nil end
	_G.EyeAngles, _G.CreateMaterial, _G.render, _G.mesh, _G.Mesh, _G.EyePos, _G.ScrW, Trail.new, Trail.strip, Pick.trail_quads = unpack(old, 1, 10)
	FILES["lua/kh2sora/gen/fxgrey.lua"] = nil
end)

-- the Drive orbs (cl_orbs.lua): their element as it is, KH2's glow on the Sora who took one
check.run("orb_element_and_glow", function()
	local E = GEN["kh2sora/gen/fx.lua"].elements
	local one = { batches = { { blend = 0, flags = 1, verts = { 0, 0, 0, -1, 1, 0, 0, 255, 255, 255, 255, 0, 0, 0, 1, 1, 0, 0, 255, 255, 255, 255, 0, 0, 0, -1, -1, 0, 0, 255, 255, 255, 255 } } } }
	E.orb = { frames = { one, one }, small = 0.9, big = 1.7, half = true }
	E.orbglow = { frames = { one, one, one, one }, bound = true, half = true }
	local p = sora(9, 0)
	players = { p }
	check.eq(KH2Sora.FX.elem("orb"), E.orb); check.eq(KH2Sora.FX.elem("no"), nil)
	check.eq(KH2Sora.FX.body(p, "orbglow", 33), true); check.eq(KH2Sora.FX.body(p, "orbglow_big", 33), false, "a build without it")
	local inst
	for _, i in ipairs(KH2Sora.FX.live()) do if i.owner == p then inst = i end end
	check.eq(inst.up, 33); check.eq(inst.follow, p); check.eq(inst.pos.z, 33); now = now + 5 -- (over: nothing to draw)
	local n = 0
	KH2Sora.DrawOrbs = function() n = n + 1 end
	local draw = hooks["PostDrawTranslucentRenderables/kh2sora_fx"]
	draw(false, false, false); draw(true, false, false); draw(false, true, false); check.eq(n, 1)
	cv.kh2sora_feature_fx = 0
	draw(false, false, false); check.eq(n, 2, "an orb is seen with the effects off too"); check.eq(KH2Sora.FX.body(p, "orbglow", 33), false)
	check.eq(KH2Sora.FX.elem("orb"), E.orb)
	cv.kh2sora_feature_fx = 1
	logs = {}
	KH2Sora.DrawOrbs = function() error("broken") end
	KH2Sora.FX.body(p, "orbglow", 33); now = now + 5
	draw(false, false, false); draw(false, false, false)
	check.eq(count("FX the Drive orbs could not be drawn: .*broken"), 1, "said once")
	n = 0
	for _, i in ipairs(KH2Sora.FX.live()) do if i.owner == p then n = n + 1 end end
	check.eq(n, 0, "the rest of the picture goes on")
	KH2Sora.DrawOrbs = nil; E.orb, E.orbglow = nil, nil
end)

check.run("one_sora_scene", function() -- D-BOSS-656
	local FxPlay, frames, pass, got = require("kh2sora.core.fxplay"), nil, KH2Sora.FX.draw, nil
	frames = FxPlay.frames
	local a, b = {}, {}
	FxPlay.frames = function() return { { inst = { owner = a } }, { inst = { by = a } }, { inst = { follow = a } }, { inst = { owner = b, follow = a } }, { inst = {} } } end
	KH2Sora.FX.draw = function(live) got = #live end
	local asked = KH2Sora.BossAlone
	KH2Sora.BossAlone = function(p) return p == a end
	hooks["PostDrawTranslucentRenderables/kh2sora_fx"](false, false, false); check.eq(got, 2, "his own and nobody's")
	KH2Sora.BossAlone = asked
	hooks["PostDrawTranslucentRenderables/kh2sora_fx"](false, false, false); check.eq(got, 5)
	FxPlay.frames, KH2Sora.FX.draw = frames, pass
end)
