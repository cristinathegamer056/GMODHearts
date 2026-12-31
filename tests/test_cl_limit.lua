-- cl_limit.lua (limit task 10) with the real sh_limit.lua under small GMod stubs: what each client draws for three Soras, when the hand is
-- empty, the script's effects and the prompt.
local check = require("lib.check")
local ref = require("fixtures.limit_ref")
local Attack = require("kh2sora.core.attack")

local VM = {}
VM.__index = VM
local function V(x, y, z) return setmetatable({ x = x, y = y, z = z }, VM) end
VM.__add = function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__sub = function(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
function VM:Rotate() end
local now, hooks, logs, sprites, blades, fx, ended, sparks = 100, {}, {}, 0, 0, {}, {}, {}
local cvars = { kh2sora_debug_fx = 1, kh2sora_feature_fx = 1 }
_G.CLIENT, _G.IN_USE = true, 32
_G.Vector = function(x, y, z) return type(x) == "table" and V(x.x, x.y, x.z) or V(x, y, z) end
_G.Angle = function(p, y, r) return { p = p, y = y, r = r } end
_G.Color = function(r, g, b) return { r, g, b } end
_G.GetConVar = function(n) return { GetBool = function() return (cvars[n] or 0) ~= 0 end } end
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.gone end
_G.UnPredictedCurTime = function() return now end
_G.SOLID_BSP, _G.MASK_SOLID_BRUSHONLY, _G.RENDERGROUP_OPAQUE = 1, 1, 1
_G.util = { TraceLine = function(t) -- a floor at 0, a wall at x = 4000
	local w = t.endpos.x >= 4000
	return { Hit = w or t.endpos.z <= 0, HitPos = V(t.start.x, t.start.y, 0) }
end }
local queries = 0
_G.ents = { FindInSphere = function() queries = queries + 1 return {} end }
_G.Material = function() return {} end
_G.render = { SetMaterial = function() end, DrawSprite = function() sprites = sprites + 1 end }
_G.ClientsideModel = function()
	local m = { gone = false, OBBCenter = function() return V(0, 0, 0) end, DrawModel = function() blades = blades + 1 end }
	return setmetatable(m, { __index = function() return function() end end })
end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end

local function sora(i)
	local p = { i = i, mode = "idle", motion = nil, gfr = 0, frame = nil, swing = 1, form = 3, d74 = 0, d75 = 0, pos = V(i * 1000, 0, 0) }
	function p:EntIndex() return self.i end
	function p:GetPos() return self.pos end
	function p:IsDormant() return self.dorm == true end
	function p:Alive() return not self.dead end
	function p:GetMode() return self.mode end
	function p:GetModeGFR() return self.gfr end
	function p:GetKS_form() return self.form end
	function p:GetKS_swing() return self.swing end
	function p:GetKS_atk() return self.motion and Attack.motion_id(self.motion) or 0 end
	function p:GetKS_d74() return self.d74 end
	function p:GetKS_d75() return self.d75 end
	function p:GetLockTarget() return self.lock end
	function p:GetAutoTarget() return nil end
	return p
end
local me, two, three
_G.player = { GetAll = function() return { me, two, three } end }
_G.LocalPlayer = function() return me end
local slot
_G.KH2Sora = {
	Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end,
	IsSora = function(p) return not p.human end, FormGen = { [3] = ref.combat }, DrawYaw = function() return 0 end,
	AnimPick = { mode_name = function(m) return m end },
	Anim = function(p) return { base = p.motion or "idle", frame = p.frame or p.gfr } end,
	ReactionSlot = { set = function(id, e) slot = e; e.id = id end, clear = function() slot = nil end },
}
local S = KH2Sora
local function withFx()
	S.FX = { code = function(p, what, at, tag) fx[#fx + 1] = p.i .. what; return 1 end, code_end = function(p, tag) ended[#ended + 1] = tag end,
		shot_spark = function(p, id, _, missed) sparks[#sparks + 1] = id .. tostring(missed) end }
end
assert(loadfile("addon/kh2sora/lua/kh2sora/sh_mapask.lua"))()
dofile("addon/kh2sora/lua/kh2sora/sh_limit.lua")
local function fresh()
	me, two, three = sora(1), sora(2), sora(3)
	logs, fx, ended, sparks, slot, S.FX = {}, {}, {}, {}, nil, nil
	dofile("addon/kh2sora/lua/kh2sora/cl_limit.lua")
end
local function run(p, mode, motion, swing)
	p.mode, p.motion, p.swing, p.gfr = mode, motion, swing or p.swing + 1, 0
end
local function frames(n)
	for _ = 1, n do
		now = now + 1 / 60
		for _, p in ipairs({ me, two, three }) do p.gfr = p.gfr + 1 end
		hooks["Think/kh2sora_limit"]()
	end
	sprites, blades = 0, 0
	hooks["PostDrawOpaqueRenderables/kh2sora_limit"](false, false, false)
	hooks["PostDrawTranslucentRenderables/kh2sora_limit"](false, false, false)
end
local function seen(t, v) local n = 0 for _, l in ipairs(t) do if l:find(v, 1, true) then n = n + 1 end end return n end

check.run("cl_limit_throw", function()
	local dressed, was = {}, KH2Sora.KbDress
	KH2Sora.KbDress = function(e, p) dressed[#dressed + 1] = p end
	fresh(); withFx()
	run(two, "limit", "k421")
	frames(7); check.eq(S.KbThrown(two), false, "in his hand until GFR 8"); frames(2)
	check.eq(S.KbThrown(two), true); check.eq(S.KbThrown(me), false, "his own only"); check.eq(blades, 1)
	check.eq(dressed[#dressed], two, "in the colours of his costume"); KH2Sora.KbDress = was
	check.eq(S.LimitHitAtkp(two, "k421"), 1866); check.eq(S.LimitHitAtkp(two, "k422"), 1867); check.eq(S.LimitHitAtkp(me, nil), nil)
	frames(30); check.eq(seen(logs, "LSHOTDRAW spawn ply=2 kind=raid n=1"), 1, "once")
	run(two, "limit", "k423"); frames(1)
	check.eq(S.KbThrown(two), false, "the catch"); check.eq(blades, 0); check.eq(table.concat(fx, " "), "2trail 2catch"); check.eq(#ended, 1)
	run(two, "limit", "k421"); frames(10); run(two, "flinch", nil); two.motion = nil; frames(1)
	check.eq(S.KbThrown(two), false, "hit"); check.eq(seen(logs, "why=cut"), 1); check.eq(seen(fx, "catch"), 1, "no catch")
end)

-- a map without a 3D sky (gm_twilight_town) has its sky in the main picture: GMod says sky = true, sky3d = false there (live 2026-12-24)
check.run("cl_limit_no_3d_sky", function()
	fresh(); withFx(); run(two, "limit", "k421"); frames(9)
	local draw = hooks["PostDrawOpaqueRenderables/kh2sora_limit"]
	blades = 0; draw(false, true, true); draw(true, false, false); draw(false, true); check.eq(blades, 0); draw(false, true, false); check.eq(blades, 1)
end)

check.run("cl_limit_ring", function()
	fresh()
	me.d75 = 25; run(me, "airlimit", "k437"); three.d75 = 10; run(three, "airlimit", "k436")
	frames(4); check.eq(sprites, 35, "a glow each without the effects"); check.eq(seen(logs, "kind=shot n=25"), 1); check.eq(seen(logs, "kind=shot n=10"), 1)
	check.eq(seen(logs, "FX no limit effects"), 1, "said once")
	run(three, "jump", nil); three.motion = nil; frames(60); check.eq(sprites, 35, "they outlive the motion"); check.eq(S.LimitHitAtkp(three, nil), 1862)
	check.eq(S.LimitHitAtkp(three, "a300"), nil, "his Keyblade's hit")
	three.form = 0; frames(1); check.eq(sprites, 25, "Revert ends his")
	me.dead = true; frames(1); check.eq(sprites, 0, "death")
end)

check.run("cl_limit_drawn_once", function() -- the fx hookup plays KH2's effects: no glow over them, one code call a shot
	fresh(); withFx()
	me.d75 = 10; run(me, "airlimit", "k436"); frames(30)
	check.eq(seen(fx, "1shot"), 10); check.eq(sprites, 0, "no glow"); check.eq(seen(logs, "FX no limit effects"), 0)
	fresh(); withFx()
	run(two, "limit", "k421"); frames(60); check.eq(table.concat(fx, " "), "2trail 2catch", "one trail, one catch")
end)

check.run("cl_limit_drawn_hit", function()
	fresh(); withFx()
	local at = {}
	S.FX.code = function(_, what, f) if what == "shot" then at[#at + 1] = f end return 1 end
	me.d75 = 10; run(me, "airlimit", "k436"); frames(50)
	S.LimitDrawnHit(me, V(0, 99999, 0)); S.LimitDrawnHit(two, at[4]()); check.eq(seen(logs, "why=hit"), 0, "none near, not his")
	S.LimitDrawnHit(me, at[4]()); check.eq(seen(logs, "why=hit"), 1); check.eq(#ended, 1, "its effect ends too"); check.eq(#at, 10)
end)

check.run("cl_limit_same_as_server", function() -- two machines, one seed
	local LS = S.LimitShot
	fresh(); withFx()
	local at = {}
	S.FX.code = function(_, what, f) if what == "shot" then at[#at + 1] = f end return 1 end
	me.d75 = 10; run(me, "airlimit", "k436", 77); frames(2)
	local list = S.LimitSpawn(me, { ring = 10 }, me.pos, 0, 77) -- (M.cam_yaw(0) -> the yaw below)
	local M = require("kh2sora.core.movemath")
	list = LS.ring(10, list[1].start, M.cam_yaw(0), LS.seed(1, 77))
	for _ = 1, 90 do for _, p in ipairs(list) do LS.step(p, S.LimitCtx(me, "airlimit", 3, "k436", 77)) end end
	frames(91)
	for i, p in ipairs(list) do
		local a, b = at[i](), Vector(M.to_gmod(p.pos))
		check.near(a.x, b.x, 12, "x"); check.near(a.y, b.y, 12, "y"); check.near(a.z, b.z, 12, "z")
	end
end)

check.run("cl_limit_effects", function()
	fresh(); withFx()
	run(me, "limit", "k410"); frames(3); run(me, "limit", "k411"); frames(3); check.eq(table.concat(fx, " "), "1arcanum", "one for the whole Limit")
	run(me, "idle", nil); me.motion = nil; frames(1); check.eq(ended[1], "arcanum")
	run(me, "airlimit", "k435"); frames(27); check.eq(seen(fx, "charge"), 0); frames(1); check.eq(seen(fx, "charge"), 1)
	run(me, "airlimit", "k436"); frames(1); check.eq(ended[2], "charge", "cut with the motion")
	two.form = 0; two.d75 = 3; run(two, "limit", "k421"); frames(20); check.eq(seen(fx, "trail"), 0, "not in Limit Form")
end)

check.run("cl_limit_prompt", function()
	fresh()
	me.d75 = 5; run(me, "limit", "k401"); frames(15); check.eq(slot, nil)
	frames(1); check.eq(slot.text, "E  Rave"); check.eq(slot.glyph, false); check.eq(S.LimitPrompt(), 699)
	S.InputDevice = "pad"; frames(1); check.eq(slot.text, "Rave"); check.eq(slot.glyph, true)
	S.PadName = function() return "Xbox Wireless Controller" end; frames(1); check.eq(slot.text, "Y  Rave")
	S.CMenuActive = function() return true end; frames(1); check.eq(slot.text, "Rave", "KH2's slot has its own button art"); check.eq(slot.glyph, true)
	me.d75 = 0; frames(1); check.eq(slot.text, "Finish")
	frames(40); check.eq(slot, nil, "the window is over"); check.eq(seen(logs, "LPROMPT Rave on"), 1); check.eq(seen(logs, "LPROMPT Finish off"), 1)
	S.CMenuActive, S.PadName, S.InputDevice = nil, nil, nil
end)

-- FOOTAGE (Sonic Blade, 61.4 .. 64.0 s): the row stays from the first window to a second after the last press (core/bosscmd.lua LIT)
check.run("cl_limit_prompt_stays_lit", function()
	fresh()
	me.d75 = 5; run(me, "limit", "k401"); frames(16); check.eq(slot.text, "E  Rave")
	S.LimitPressed(); me.d75 = 4; run(me, "limit", "k401")
	for i = 1, 15 do frames(1); check.eq(slot and slot.text, "E  Rave", "between two windows: " .. i) end
	check.eq(S.LimitPrompt(), nil, "but a press there is none"); frames(3); check.eq(S.LimitPrompt(), 699)
	me.d75 = 0; frames(1); check.eq(slot.text, "E  Finish"); S.LimitPressed(); run(me, "limit", "k402")
	frames(50); check.eq(slot.text, "E  Finish", "the last one"); frames(20); check.eq(slot, nil)
	-- not pressed: gone with its window
	me.d75 = 5; run(me, "limit", "k401"); frames(16); check.eq(slot ~= nil, true); frames(45); check.eq(slot, nil)
	S.LimitPressed(); frames(1); check.eq(slot, nil, "a press without an offer lights nothing")
	me.d75 = 5; run(me, "limit", "k401"); frames(16); S.LimitPressed(); me.dead = true; frames(1); check.eq(slot, nil, "he died"); me.dead = nil
end)

-- DATA P_EX100_KH1F limi L1354 / L1518 / L1436 / L1278 -> L4909 (trap_light_set_color): the map's colour, 128 = as it is, there in 16 frames
check.run("cl_limit_dims_the_map", function()
	fresh()
	local Dim = require("kh2sora.core.limitdim")
	check.eq(S.LimitRuns(), nil)
	for i, x in ipairs({ { "k400", 64, 64, 80 }, { "k410", 80, 64, 64 }, { "k420", 80, 64, 80 }, { "k430", 64, 80, 64 } }) do
		run(me, "limit", x[1]); check.eq(S.LimitRuns(), i)
		local d = Dim.new(); for _ = 1, 8 do Dim.step(d, i, 1) end
		local r, g, b = Dim.colour(d); check.near(r, 128 + (x[2] - 128) / 2, 1e-6); for _ = 1, 20 do Dim.step(d, i, 1) end
		r, g, b = Dim.colour(d); check.eq(r, x[2]); check.eq(g, x[3]); check.eq(b, x[4])
		for _ = 1, 40 do Dim.step(d, nil, 1) end; check.eq(Dim.colour(d), nil, "over: nothing is drawn")
	end
	run(me, "idle", nil); check.eq(S.LimitRuns(), nil)
	-- the Drive (EXE): 0x30 of 0x80 in 12 frames, back in 15; a Limit's way back takes 30 (EXE)
	local d = Dim.new(); for _ = 1, 12 do Dim.step(d, Dim.DRIVE, 1) end; check.eq(Dim.colour(d), 48)
	for _ = 1, 14 do Dim.step(d, nil, 1) end; check.eq(Dim.colour(d) ~= nil, true); Dim.step(d, nil, 1); check.eq(Dim.colour(d), nil)
	for _ = 1, 20 do Dim.step(d, 1, 1) end; for _ = 1, 29 do Dim.step(d, nil, 1) end; check.eq(Dim.colour(d) ~= nil, true); Dim.step(d, nil, 1); check.eq(Dim.colour(d), nil)
end)

check.run("Trinity Limit's light: only on the screen of who does it, there in 30 GFR, away in 30 (DATA trinity_zz.bar)", function()
	fresh()
	_G.CreateClientConVar = function() return { GetBool = function() return true end } end; fresh()
	local on = false; S.TrinityRuns = function() return on end
	local function go(n) for _ = 1, n do now = now + 1 / 60; hooks["Think/kh2sora_limit"]() end return S.MapDim() end
	check.eq(go(5), nil); on = true; local r, g, b = go(15); check.eq(r, 1); check.near(g, 1 - 0.25 / 2, 0.02); r, g, b = go(20); check.eq(g, 0.75); check.eq(b, 0.75)
	on = false; r, g = go(15); check.near(g, 1 - 0.25 / 2, 0.02); check.eq(go(20), nil); S.TrinityRuns = nil
end)
