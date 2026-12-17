-- cl_fx.lua's Think under small GMod stubs (no game): which Drive form effects stay decoded. Master review round 3 F6 / F7:
-- a form nobody wears is dropped after DRIVE_GRACE (180 s; fxsmooth), and a Sora out of this client's view (dormant: his NetworkVars
-- are old) does not count as wearing one.
local check = require("lib.check")

local function u16(v) v = v % 65536; return string.char(v % 256, math.floor(v / 256)) end
local function u32(v) return u16(v % 65536) .. u16(math.floor(v / 65536)) end
-- one KFX1 pack (stored) of one-frame, one-triangle elements
local function pack(names)
	local body = string.char(0) .. u16(16384) .. u16(1) .. u32(65536) .. u32(65536) .. u32(65536) .. string.char(0)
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
local FILES = { ["fx/limit.dat"] = pack({ "limit.20", "limit.23", "limit.35" }), ["fx/drive.dat"] = pack({ "sora.15" }), ["fx/master.dat"] = pack({ "master.1", "master.2" }),
	["fx/valor.dat"] = pack({ "valor.1" }), ["fx/ground.dat"] = pack({ "sora.30", "sora.31", "sora.42" }),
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
		packs = { limit = { file = "fx/limit.dat" }, drive = { file = "fx/drive.dat" }, master = { file = "fx/master.dat" }, valor = { file = "fx/valor.dat" },
			ground = { file = "fx/ground.dat" }, air = { file = "fx/air.dat" } },
		ground = { a314 = { "sora.30", "sora.31" }, a315 = { "sora.30" } }, air = { a343 = { "sora.35" } }, bodyhit = { [2] = "sora.42" },
		pack_of = { ["limit.20"] = "limit", ["limit.23"] = "limit", ["limit.35"] = "limit", ["sora.15"] = "drive", ["master.1"] = "master", ["master.2"] = "master", ["valor.1"] = "valor",
			["sora.30"] = "ground", ["sora.31"] = "ground", ["sora.42"] = "ground", ["sora.35"] = "air" },
		change = {}, revert = { "sora.15" }, triggers = { a314 = { { 24, "sora.31" }, { 28, "sora.30" } }, a343 = { { 0, "sora.35" } } },
		forms = { anti = { elements = { "sora.42" }, triggers = {}, hit = { [2] = "sora.42" } }, limit = { elements = { "limit.20" }, triggers = {}, code = { charge = "limit.20", shot = "limit.23", arcanum = { "limit.20", "limit.35" } } },
			master = { elements = { "master.1", "master.2" }, triggers = {} }, valor = { elements = { "valor.1" }, triggers = {} } },
	},
}
local anims = 0
local hooks, logs, now, players = {}, {}, 100, {}
local cv = { kh2sora_feature_fx = 1, kh2sora_feature_drive = 1 }
_G.CLIENT, _G.SERVER = true, false
_G.Vector = function(x, y, z) return { x = x, y = y, z = z, SetUnpacked = function() end } end
_G.GetConVar = function(n) return { GetBool = function() return (cv[n] or 0) ~= 0 end } end
_G.CreateClientConVar = _G.GetConVar
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.IsValid = function(e) return e ~= nil and e ~= false end
local frameNo = 1
_G.SysTime, _G.FrameNumber = os.clock, function() return frameNo end
_G.UnPredictedCurTime = function() return now end
_G.CurTime = _G.UnPredictedCurTime
_G.util = { Decompress = function(b) return b end }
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
		[406] = { effect = 0, power = 0 }, [1869] = { effect = 2, power = 125 }, [9] = { effect = 2, power = 5, flags = 4 } } }
	KH2Sora.FormGen = { [VALOR] = { atkp = { [1] = { effect = 2, power = 5 }, [9] = { effect = 2, power = 5, flags = 4 } } } }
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
	run(0.2); check.eq(e.flow, true)
	KH2Sora.FX.draw(FxPlay.frames(p, 0.151)); check.eq(between, 1)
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
