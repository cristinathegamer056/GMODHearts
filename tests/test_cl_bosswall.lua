-- cl_bosswall.lua (Data Axel plan Task 16) under small GMod stubs: who sees the wall of fire, how it turns, and that every end takes it away. Made-up shapes.
-- With this PC's own build (never in git): KH2SORA_WALL_ADDON = <addon folder with gen/bosswall.lua and the pack> plays that one too.
local check = require("lib.check")
local FxPack = require("kh2sora.core.fxpack")
local K = require("kh2sora.core.units").KHCM_PER_UNIT
local hooks, logs, now, rt, tone, made, dead, drawn, sets, opened, override = {}, {}, 100, nil, 7, 0, 0, {}, {}, 0, false
_G.CLIENT = true
local V = {} V.__index = V
function V:SetUnpacked(x, y, z) self.x, self.y, self.z = x, y, z end
_G.Vector = function(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
_G.Angle = function(p, y, r) return { p = p, y = y, r = r } end
_G.Color = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
_G.Matrix = function()
	return { SetTranslation = function(s, v) s.t = { v.x, v.y, v.z } end, SetAngles = function(s, a) s.yaw = a.y end, Identity = function() end }
end
local clock = 0
_G.SysTime = function() clock = clock + 0.0005 return clock end
_G.CurTime, _G.UnPredictedCurTime = function() return now end, function() return now end
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end, Remove = function(ev, id) hooks[ev .. "/" .. id] = nil end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
local cv = {}
_G.GetConVar = function(n) return { GetBool = function() return (cv[n] or 0) ~= 0 end, GetFloat = function() return cv[n] or 0 end } end
local noPicture
_G.file = { Exists = function(p) return p ~= noPicture end }
_G.BLEND_SRC_ALPHA, _G.BLEND_ONE, _G.BLENDFUNC_REVERSE_SUBTRACT = 4, 1, 3
_G.CreateMaterial = function(n, sh, kv)
	local m = { n = n, kv = kv, set = {} }
	check.eq(sh, "UnlitGeneric")
	for _, k in ipairs({ "SetVector", "SetFloat", "SetMatrix" }) do m[k] = function(s, name, v) s.set[name] = k == "SetVector" and { v.x, v.y, v.z } or k == "SetMatrix" and v.t or v end end
	return m
end
local plane, clipping, eye = nil, false, nil -- render's clip plane: what has normal * point < distance is not drawn
local matrix, noMesh, failDraw
_G.Mesh = function(m)
	if noMesh then return nil end
	made = made + 1
	local o = {}
	function o:BuildFromTriangles(t) assert(#t > 0 and #t % 3 == 0) self.t = t end
	function o:IsValid() return true end
	function o:Destroy() dead = dead + 1 end
	function o:Draw()
		if failDraw then error("boom") end
		check.eq(tone, 1, "KH2's colours without the map's exposure")
		drawn[#drawn + 1] = { clip = plane, m = m, t = self.t, at = matrix.t, yaw = matrix.yaw, uv = m.set["$basetexturetransform"], alpha = m.set["$alpha"], light = m.set["$color2"][1], minus = override }
	end
	return o
end
local pushed = 0
_G.EyePos = function() return Vector(eye[1], eye[2], eye[3]) end
_G.cam = { PushModelMatrix = function(m) matrix, pushed = m, pushed + 1 end, PopModelMatrix = function() matrix, pushed = nil, pushed - 1 end }
_G.render = { EnableClipping = function(v) local was = clipping clipping = v return was end,
	PushCustomClipPlane = function(n, d) check.eq(clipping, true) check.eq(plane, nil) plane = { n.x, n.y, n.z, d } end, PopCustomClipPlane = function() check.eq(plane ~= nil, true) plane = nil end,
	GetRenderTarget = function() return rt end, SetMaterial = function() end,
	GetToneMappingScaleLinear = function() return tone end, SetToneMappingScaleLinear = function(v) tone = type(v) == "table" and v.x or v end,
	OverrideBlend = function(on, s, d, f) override = on if on then check.eq(s .. " " .. d .. " " .. f, "4 1 3") end end }
_G.util = { Decompress = function(b) return b end }

-- a pack of fxpack.py's making, stored: element .0 = three still shapes of one triangle, .1 = a loop of four frames
local function le(v, n) v = v % 256 ^ n local s = "" for _ = 1, n do s = s .. string.char(v % 256) v = math.floor(v / 256) end return s end
local function batch(tex, blend, flags, vs, delta)
	local p = string.char(tex, blend, flags) .. le(#vs, 4) .. string.char(delta or 0)
	for c = 1, 7 do for _, v in ipairs(vs) do p = p .. le(v[c], 2) end end
	for c = 8, 11 do for _, v in ipairs(vs) do p = p .. string.char(v[c]) end end
	return p
end
local function element(loop, texs, frames)
	local p = string.char(32 + (loop and 2 or 0)) .. le(0, 2) .. le(#frames, 2) .. le(65536, 4) .. le(65536, 4) .. le(65536 / 256, 4) .. string.char(#texs)
	for _, t in ipairs(texs) do p = p .. string.char(#t) .. t end
	for _, f in ipairs(frames) do p = p .. le(#f, 2) .. table.concat(f) end
	return p
end
local function pack(els)
	local head, blocks = "KFX1" .. le(1, 2) .. le(#els, 2), ""
	local off = #head
	for _, e in ipairs(els) do off = off + 1 + #e[1] + 13 end
	for _, e in ipairs(els) do head = head .. string.char(#e[1]) .. e[1] .. le(off + #blocks, 4) .. le(#e[2], 4) .. "\0" .. le(#e[2], 4) blocks = blocks .. e[2] end
	return head .. blocks
end
-- x left, y up, z forward, cm
local TRI = { { 0, 0, 748, 0, 0, 0, 0, 156, 128, 62, 255 }, { 748, 0, 0, 0, 0, 256, 0, 156, 128, 62, 255 }, { 0, 1000, 748, 0, 0, 0, 256, 156, 128, 62, 0 } }
local PUFF = { { 0, 100, 785, 50, 50, 0, 0, 128, 128, 64, 255 }, { 0, 100, 785, -50, 50, 0, 0, 128, 128, 64, 255 }, { 0, 100, 785, 50, -50, 0, 0, 128, 128, 64, 255 } }
local F = batch(0, 0, 1, PUFF)
local good = pack({ { "w.0", element(false, { "pic0", "pic1" }, { { batch(0, 1, 0, TRI), batch(1, 0, 0, TRI), batch(1, 2, 0, TRI) } }) }, { "w.1", element(true, { "pic2" }, { { F }, { F }, { F }, { F } }) } })
local bytes, tbl, reads = good, nil, 0
local function gen() return { v = 1, axel = { pack = "w", r = 748, len = 4, layers = { { turn = -512, u = 0.25, v = -0.125 }, { turn = 0, u = 0, v = 0 }, { turn = 256, u = 0, v = 0.5 } } } } end

local me = { nw = {}, GetNW2Float = function(s, k, d) return s.nw[k] or d end, GetPos = function() return Vector(1000, 0, 0) end }
_G.LocalPlayer = function() return me end
local bosses, fire = {}, {}
local function boss(name, x)
	local b = { GetBossName = function() return name end, GetRingYaw = function(s) return s.yaw or 0 end }
	for k, v in pairs({ RingX = x or 1000, RingY = 0, RingZ = 50, RingR = 700 / K }) do b["Get" .. k] = function() return v end end
	bosses[#bosses + 1] = b
	return b
end
local function load()
	hooks, logs, made, dead, drawn, opened, reads, bosses, rt, tone, failDraw, noMesh, noPicture, me.nw, now = {}, {}, 0, 0, {}, 0, 0, {}, nil, 7, nil, nil, nil, {}, 100
	bytes, tbl, override, pushed, fire = good, gen(), false, 0, {}
	eye, plane, clipping = { 1000, 0, 60 }, nil, false
	cv = { kh2sora_feature_bosses = 1, kh2sora_feature_fx = 1, kh2sora_feature_axel = 1, kh2sora_fx_bright = 100 }
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end,
		BossList = function() for i = #bosses, 1, -1 do if not IsValid(bosses[i]) then table.remove(bosses, i) end end return bosses end,
		GenLoad = { read = function(_, rel, o) reads = reads + 1 check.eq(rel, "kh2sora/gen/bosswall.lua") check.eq(o.mine, true) return tbl or nil end },
		FX = { draw = function(live) for _, f in ipairs(live) do fire[#fire + 1] = f; f.clip = plane end end,
			pack_file = function(p) opened = opened + 1 check.eq(p:match("^data_static/kh2sora/fx/%w+%.dat$") ~= nil, true) return bytes and { size = #bytes, read = function(o, n) return bytes:sub(o + 1, o + n) end, close = function() end } or nil end } }
	assert(loadfile("addon/kh2sora/lua/kh2sora/cl_bosswall.lua"))()
end
local DRAW = "PostDrawOpaqueRenderables/kh2sora_bosswall"
local function think(n) for _ = 1, n or 60 do hooks["Think/kh2sora_bosswall"]() end end
local function frame(d, s, s3)
	drawn, fire = {}, {}
	if hooks[DRAW] then hooks[DRAW](d or false, s or false, s3 or false) end
	check.eq(pushed, 0) check.eq(tone, 7, "the map's exposure is back") check.eq(override, false) check.eq(plane, nil) check.eq(clipping, false)
	return #drawn
end
local function up() load() local b = boss("axel") think() frame() now = now + 5 return b end
local function gone(why)
	think(1)
	check.eq(hooks[DRAW], nil) check.eq(frame(), 0) check.eq(made, dead, "meshes freed") check.eq(logs[#logs]:find(why, 1, true) ~= nil, true, logs[#logs])
end

check.run("nobody fights, or Roxas: nothing is loaded", function()
	load() think()
	check.eq(reads + opened + made, 0) check.eq(hooks[DRAW], nil)
	boss("roxas") think()
	check.eq(opened + made, 0) check.eq(reads, 1) check.eq(hooks[DRAW], nil) check.eq(#logs, 0)
end)
check.run("Axel: three shapes and the flames, for a watcher too, kept and not made again", function()
	up()
	for _ = 1, 20 do now = now + 0.01 think(1) check.eq(frame(), 3) check.eq(#fire, 1) end
	check.eq(made, 3) check.eq(opened, 1) check.eq(reads, 1) check.eq(dead, 0)
	check.eq(#logs, 1, logs[2])
	local a, b, c = drawn[1], drawn[2], drawn[3]
	check.eq(a.m.kv["$translucent"], 1) check.eq(b.m.kv["$additive"], 1) check.eq(c.m.kv["$additive"], 1)
	check.eq(a.minus, false) check.eq(b.minus, false) check.eq(c.minus, true)
	check.eq(a.m.kv["$basetexture"], "kh2sora/fx/pic0") check.eq(a.m.kv["$gammacolorread"], 1) check.eq(a.m.kv["$linearwrite"], 1)
	check.near(a.light, 1.992188, 1e-4) check.eq(a.alpha, 1)
	local v = a.t[1] -- 748 cm ahead: KH2's z is GMod's x
	check.near(v.pos.x, 748 / K, 0.01) check.near(v.pos.y, 0, 0.01) check.eq(v.color.r, 156) check.eq(v.color.a, 255)
	check.near(a.t[2].pos.y, 748 / K, 0.01, "his left") check.near(a.t[3].pos.z, 1000 / K, 0.01) check.near(a.t[2].u, 1, 1e-6)
	check.eq(a.at[1], 1000) check.eq(a.at[3], 50)
end)
check.run("in KH2's steps of 1/30 s; between them only with the smoothing on", function()
	local b = up() b.yaw = 90
	local function look(gfr) now = gfr / 60 + 1e-6 think(1) frame() return drawn[1], drawn[3] end
	local a, c = look(6000)
	check.near(a.yaw, (90 - 512 * 3000 * 360 / 65536) % 360, 1e-6) check.near(c.yaw, (90 + 256 * 3000 * 360 / 65536) % 360, 1e-6)
	check.near(a.uv[1], 0.25 * 3000 % 1, 1e-6) check.near(a.uv[2], -0.125 * 3000 % 1, 1e-6)
	local a1 = look(6001).yaw
	check.near(a1, a.yaw, 1e-9)
	local a2 = look(6002)
	check.near((a2.yaw - a.yaw + 180) % 360 - 180, -512 * 360 / 65536, 1e-6) check.near(a2.uv[1], 0.25, 1e-6)
	check.eq(fire[1].frame, 6002 % 4) check.eq(fire[1].yaw, 90)
	cv.kh2sora_fx_smooth = 1
	check.near((look(6003).yaw - a2.yaw + 180) % 360 - 180, -256 * 360 / 65536, 1e-3)
end)
check.run("the arena's setting: on the glass it waits for the glass, both show it", function()
	up()
	check.eq(frame(), 3, "the normal map")
	local late
	KH2Sora.ArenaSkip = function(key, fn, a, b) check.eq(key, "bosswall") late = function() fn(a, b) end return true end
	check.eq(frame(), 0, "not under the glass's wiped picture")
	drawn = {} late() check.eq(#drawn, 3) check.eq(drawn[1].alpha, 1, "changed in the fight: no fade")
	local other = boss("axel", 9000) -- a second fight, far away: the glass is this one's place
	think(1) frame() drawn = {} late() check.eq(#drawn, 3)
	KH2Sora.ArenaSkip = function() end -- a picture into another target, or the glass drew already
	frame() now = now + 5 check.eq(frame(), 6)
	KH2Sora.ArenaSkip = nil
	other.removed = true think(1) check.eq(frame(), 3) check.eq(made, 3)
end)
check.run("a half seen boss is drawn after his wall, on the map and on the glass; only one who stands inside of it, never in a mirror", function()
	up()
	local e, at = nil, nil
	KH2Sora.BossFaded = function() at = #drawn end
	check.eq(frame(), 3) check.eq(at, 3, "the map: the walls first")
	local late
	KH2Sora.ArenaSkip = function(_, fn, a, b) late = function() fn(a, b) end return true end
	at = nil frame() check.eq(at, nil) drawn = {} late() check.eq(at, 3, "the glass")
	KH2Sora.ArenaSkip = nil
	e = KH2Sora.BossList()[1]
	local x, y = require("kh2sora.core.ring").of(e)
	check.eq(KH2Sora.BossWallBehind(e, Vector(x + 600 / K, y, 0)), true) check.eq(KH2Sora.BossWallBehind(e, Vector(x + 5000 / K, y, 0)), false)
	check.eq(KH2Sora.BossWallBehind({}, Vector(x, y, 0)), nil, "somebody without one")
	rt = {} check.eq(KH2Sora.BossWallBehind(e, Vector(x, y, 0)), nil) rt = nil
	KH2Sora.BossFaded = nil
end)
check.run("in Twilight Town the wall comes after the town's own see-through things, and he with it (flags showed through the flames)", function()
	up()
	local late, seen = nil, nil
	KH2Sora.TownOrder = { late = function(f) late = f return true end } KH2Sora.BossFaded = function() seen = #drawn end
	check.eq(frame(), 0) check.eq(seen, nil) late() check.eq(#drawn, 3) check.eq(seen, 3) check.eq(tone, 7) check.eq(pushed, 0)
	-- a watcher outside of the ring: the far side then, the near side after his effects
	eye = { 1000 + 2000 / K, 0, 60 } frame() drawn = {} late() check.eq(#drawn, 3) drawn = {} KH2Sora.BossWallNear() check.eq(#drawn, 3, "its near side is not lost") eye = { 1000, 0, 60 }
	KH2Sora.TownOrder.late = function() return nil end check.eq(frame(), 3, "no town in this picture")
	KH2Sora.ArenaSkip = function() return true end KH2Sora.TownOrder.late = function() error("the glass comes first") end check.eq(frame(), 0) KH2Sora.ArenaSkip, KH2Sora.TownOrder, KH2Sora.BossFaded = nil, nil, nil
end)

check.run("the dark behind the wall: for its fighters, before the fire, as much as there is of it; not for a watcher, not on the glass", function()
	local b, asked, ended = up(), nil, 0
	KH2Sora.BossDark = { draw = function(x, y, z, r, k) asked = { x, y, r, k, #drawn } end, over = function() ended = ended + 1 end }
	KH2Sora.BossOf = function() return nil end frame() check.eq(asked[4], 0, "a watcher")
	KH2Sora.BossOf = function() return b end frame() check.eq(asked[1], 1000) check.near(asked[3], 748 / K, 1e-9) check.eq(asked[4], 1) check.eq(asked[5], 0, "before the first shape")
	KH2Sora.BossOf = function() return nil end KH2Sora.InBossFight = function(p) return p == me end frame() check.eq(asked[4], 1, "beaten, or his finish scene") me.GetPos = function() return Vector(9000, 0, 0) end frame() check.eq(asked[4], 0, "of another fight") me.GetPos = function() return Vector(1000, 0, 0) end
	KH2Sora.ArenaSkip = function(_, fn) fn(true) return true end asked = nil frame() check.eq(asked[4], 0, "his own room") KH2Sora.ArenaSkip = nil
	-- as it comes up
	load() b = boss("axel") KH2Sora.BossDark, KH2Sora.BossOf = { draw = function(_, _, _, _, k) asked = k end, over = function() ended = ended + 1 end }, function() return b end think() frame() now = now + 0.375 frame() check.near(asked, 0.5, 0.01)
	ended = 0 b.removed = true think(1) check.eq(ended, 1) KH2Sora.BossDark, KH2Sora.BossOf, KH2Sora.InBossFight = nil, nil, nil
end)

check.run("at the fight's start it comes up; with the glass out of the black", function()
	load() boss("axel") me.nw.kh2sora_introt = now think()
	frame() check.eq(#drawn, 0, "not there yet")
	now = now + 0.375 frame() check.near(drawn[1].alpha, 0.5, 0.01) check.near(fire[1].alpha, 0.5, 0.01)
	local late
	KH2Sora.ArenaBegan = now -- the glass's own start: cl_arena.lua
	KH2Sora.ArenaSkip = function(_, fn, a, b) late = function() fn(a, b) end return true end
	local function glass(t) now = now + t frame() drawn = {} late() return drawn[1] and drawn[1].alpha or 0 end
	check.near(glass(0), 0.5, 0.01) check.near(glass(0.375), 0.25, 0.01) check.near(glass(0.375), 0, 0.01) check.near(glass(0.375), 0.5, 0.01) check.near(glass(0.5), 1, 1e-6)
	KH2Sora.ArenaSkip, KH2Sora.ArenaBegan = nil, nil
	frame() check.eq(drawn[1].alpha, 1)
	-- the glass says that it is there at once (0), however soon after the start: so is the wall
	load() boss("axel") me.nw.kh2sora_introt = now think() frame() now = now + 5
	KH2Sora.ArenaBegan = 0
	KH2Sora.ArenaSkip = function(_, fn, a, b) late = function() fn(a, b) end return true end
	check.near(glass(0), 1, 1e-6) check.near(glass(0.75), 1, 1e-6)
end)
check.run("under KH2's start scene: it is waited for (BossWallLoads), and then all of it is there at once", function()
	load() check.eq(KH2Sora.BossWallLoads(), false, "nobody fights")
	KH2Sora.BossIntroHolds = function() return true end
	boss("axel") check.eq(KH2Sora.BossWallLoads(), true, "asked before the first look")
	think(1) think() check.eq(KH2Sora.BossWallLoads(), false) frame() check.eq(drawn[1].alpha, 1)
	load() boss("roxas") think(1) check.eq(KH2Sora.BossWallLoads(), false, "Roxas has none")
	load() boss("axel") bytes = nil think() check.eq(KH2Sora.BossWallLoads(), false, "it failed")
	load() boss("axel") cv.kh2sora_feature_fx = 0 think(1) check.eq(KH2Sora.BossWallLoads(), false, "effects off")
end)
check.run("not in the depth, sky and water passes", function()
	up()
	check.eq(frame(true), 0) check.eq(frame(false, true, true), 0) check.eq(frame(false, false, true), 0) check.eq(frame(false, true), 3, "no 3D sky")
	rt = {} check.eq(frame(), 0) rt = nil check.eq(frame(), 3)
end)
check.run("the player's brightness: what is added, not what covers or takes away", function()
	up() cv.kh2sora_fx_bright = 50
	frame()
	check.near(drawn[1].light, 1.992188, 1e-4) check.near(drawn[3].light, 1.992188, 1e-4)
	check.near(drawn[2].light, (1.992188 * 0.5 ^ 1.5) ^ (1 / 2.2), 1e-4)
	cv.kh2sora_fx_bright = 100 frame() check.near(drawn[2].light, 1.992188, 1e-4)
end)
check.run("gone with the boss, a map cleanup, each switch", function()
	local b = up() check.eq(frame(), 3)
	b.removed = true
	check.eq(frame(), 0, "at once, before the next Think") gone("why=boss gone")
	for _, s in ipairs({ "kh2sora_feature_bosses", "kh2sora_feature_fx", "kh2sora_feature_axel" }) do
		up() check.eq(frame(), 3) cv[s] = 0 gone("why=switch")
		cv[s] = 1 think() frame() now = now + 5 check.eq(frame(), 3, "and back")
	end
	up() hooks["ShutDown/kh2sora_bosswall"]() check.eq(made, dead)
end)
check.run("a new screen size: made again", function()
	up() hooks["OnScreenSizeChanged/kh2sora_bosswall"]()
	check.eq(made, dead) think() check.eq(frame(), 3, "at once") check.eq(made, 6) check.eq(drawn[1].alpha, 1)
end)
check.run("a part is missing: one line, no wall, no error", function()
	local function bad(set)
		load() set() boss("axel") think(200)
		check.eq(#logs, 1, tostring(logs[2])) check.eq(frame(), 0) check.eq(hooks[DRAW], nil) check.eq(made, dead)
	end
	bad(function() tbl = nil end) bad(function() tbl.v = 2 end) bad(function() tbl.axel.layers[2] = nil end) bad(function() tbl.axel.layers[1].turn = "x" end)
	bad(function() tbl.axel.pack = "../x" end) bad(function() bytes = nil end) bad(function() bytes = "KFX1" end) bad(function() bytes = good:sub(1, -40) end)
	bad(function() noPicture = "materials/kh2sora/fx/pic1.vtf" end) bad(function() noMesh = true end)
	up() failDraw = true check.eq(frame(), 0) check.eq(#logs, 2) think(100) check.eq(frame(), 0) check.eq(#logs, 2, "not tried again in this fight") check.eq(made, dead)
end)
check.run("a wall that failed: the next Axel is tried anew, also while another boss is there", function()
	load() bytes = nil boss("roxas") local a = boss("axel") think(200)
	check.eq(#logs, 1) check.eq(frame(), 0)
	a.removed = true think() check.eq(#logs, 1)
	bytes = good boss("axel") think() frame() now = now + 5
	check.eq(frame(), 3) check.eq(#logs, 2)
end)
check.run("nothing of it stays in memory after the fight", function()
	local b = up() frame()
	local kept = setmetatable({}, { __mode = "k" })
	kept[fire[1].inst.e] = true
	fire, drawn = {}, {}
	b.removed = true think(1) collectgarbage() collectgarbage()
	check.eq(next(kept), nil)
end)
local own = os.getenv("KH2SORA_WALL_ADDON")
local raw = own and io.open(own .. "/wall_raw.dat", "rb") -- (LZMA is GMod's: the same pack stored, made for this test; no build has it by itself)
if own and not raw then print("SKIP this PC's own wall: no " .. own .. "/wall_raw.dat (gen/bosswall.lua's pack with its blocks stored, not LZMA; a normal build has none)") end
if raw then
	check.run("this PC's own wall: closed all round, KH2's size", function()
		load()
		tbl = assert(loadfile(own .. "/lua/kh2sora/gen/bosswall.lua"))()
		bytes = raw:read("*a") raw:close()
		boss("axel") think(2000) frame() now = now + 5 frame()
		check.eq(#drawn, 6, logs[1]) check.eq(#fire, 1) check.eq(#logs, 1)
		local far, high = 0, 0
		for _, v in ipairs(drawn[1].t) do far, high = math.max(far, math.sqrt(v.pos.x ^ 2 + v.pos.y ^ 2) * K), math.max(high, v.pos.z * K) end
		check.near(far, 748, 1) check.near(high, 1078, 2)
		print(logs[1])
	end)
end

-- Task 15, fix round 1: a watcher outside: the wall's near side is before the bodies, the lava and all his effects, so it is drawn after them (cl_bossfx.lua asks for it)
local function sees(clip, x, y) return clip == nil or clip[1] * x + clip[2] * y + clip[3] * 0 >= clip[4] end
check.run("from inside the ring: the whole wall before his effects, nothing after them", function()
	up()
	for _, e in ipairs({ { 1000, 0 }, { 1000 + 700 / K, 0 }, { 1000, -747 / K } }) do
		eye = { e[1], e[2], 60 }
		check.eq(frame(), 3) for _, d in ipairs(drawn) do check.eq(d.clip, nil) end check.eq(fire[1].clip, nil)
		drawn, fire = {}, {} KH2Sora.BossWallNear() check.eq(#drawn + #fire, 0)
	end
end)
check.run("from outside: the far side before his effects, the near side after them; each piece of the wall once, whoever looks from where", function()
	up()
	for _, far in ipairs({ 760, 900, 3000 }) do
		for a = 0, 330, 30 do
			local c, s = math.cos(math.rad(a)), math.sin(math.rad(a))
			eye = { 1000 + far / K * c, far / K * s, 400 }
			check.eq(frame(), 3) check.eq(#fire, 1)
			local one, two = drawn[1].clip, nil
			for _, d in ipairs(drawn) do check.eq(table.concat(d.clip, " "), table.concat(one, " ")) end
			check.eq(fire[1].clip, one)
			local yaw, alpha = drawn[1].yaw, drawn[1].alpha
			drawn, fire = {}, {} KH2Sora.BossWallNear()
			check.eq(#drawn, 3) check.eq(#fire, 1) check.eq(pushed, 0) check.eq(tone, 7) check.eq(plane, nil) check.eq(clipping, false)
			two = drawn[1].clip check.eq(fire[1].clip, two) check.eq(drawn[1].yaw, yaw) check.eq(drawn[1].alpha, alpha)
			for b = 0, 355, 5 do
				local x, y = 1000 + 748 / K * math.cos(math.rad(b)), 748 / K * math.sin(math.rad(b))
				local before = (x - eye[1]) ^ 2 + (y - eye[2]) ^ 2 < (far ^ 2 - 748 ^ 2) / K ^ 2 -- nearer than where a line from the eye just touches it
				check.eq(sees(two, x, y), before, far .. " " .. a .. " " .. b) check.eq(sees(one, x, y), not before)
			end
			drawn = {} KH2Sora.BossWallNear() check.eq(#drawn, 0, "once a picture")
		end
	end
end)
check.run("the near side: not in the water's picture, not when the wall was not drawn, gone with him; an error there takes the wall and leaves no plane", function()
	local b = up() eye = { 3000, 0, 60 }
	frame() rt = {} drawn = {} KH2Sora.BossWallNear() check.eq(#drawn, 0) rt = nil KH2Sora.BossWallNear() check.eq(#drawn, 3)
	KH2Sora.ArenaSkip = function() return true end frame() KH2Sora.BossWallNear() check.eq(#drawn, 0, "put off and not drawn yet") KH2Sora.ArenaSkip = nil
	frame() failDraw = true KH2Sora.BossWallNear() check.eq(plane, nil) check.eq(clipping, false) check.eq(tone, 7) check.eq(pushed, 0) check.eq(#logs, 2) failDraw = nil
	b = up() eye = { 3000, 0, 60 } frame() b.removed = true drawn = {} KH2Sora.BossWallNear() check.eq(#drawn, 0)
	load() KH2Sora.BossWallNear() check.eq(#drawn, 0)
end)
check.run("the cost line: one picture is one picture, from inside and from outside, and its time is that of both passes", function()
	for _, e in ipairs({ { 1000, 0 }, { 3000, 0 } }) do
		up() eye = { e[1], e[2], 60 }
		cv.kh2sora_debug_fx_cost = 1
		local n = #logs
		for _ = 1, 70 do frame() KH2Sora.BossWallNear() now = now + 1 / 64 end
		local all, sum = 0, nil
		for i = n + 1, #logs do local k = tonumber(logs[i]:match("^BOSSWALL cost .* n=(%d+)$")) check.eq(k ~= nil, true, logs[i]) all = all + k sum = tonumber(logs[i]:match("mean=([%d.]+)")) end
		check.eq(#logs - n, 2, "at once, then a second later") check.eq(all, 65, "pictures (a picture is counted when the next one begins)")
		check.near(sum, e[1] == 1000 and 0.5 or 1, 1e-6, "ms a picture") -- (the stub's clock: 0.5 ms from one look to the next)
	end
end)

-- FOOTAGE ax_ps4, three storms (171, 194, 225 s): the wall is part of the room and gets as dark as the room does while his script has its light on
check.run("the map's darkness counts for the wall: every layer's colour, the flames' too; back to what it was", function()
	up() local G = 1.992188
	KH2Sora.MapDim = function() return 80 / 128, 80 / 128, 80 / 128 end
	frame() for i = 1, 3 do check.near(drawn[i].light, G * 0.625, 1e-4, "layer " .. i) end check.near(fire[1].alpha, 0.625, 0.01) check.eq(drawn[1].alpha, 1)
	KH2Sora.MapDim = function() return 0.375, 0.375, 0.375 end cv.kh2sora_fx_bright = 50
	frame() check.near(drawn[1].light, (G * 0.375) ^ (1 / 2.2), 1e-4) check.near(drawn[2].light, (G * 0.375 * 0.5 ^ 1.5) ^ (1 / 2.2), 1e-4)
	eye = { 3000, 0, 60 } frame() drawn, fire = {}, {} KH2Sora.BossWallNear() check.near(drawn[1].light, (G * 0.375) ^ (1 / 2.2), 1e-4) check.near(fire[1].alpha, 0.375, 0.01)
	KH2Sora.MapDim, cv.kh2sora_fx_bright = function() end, 100
	frame() for i = 1, 3 do check.near(drawn[i].light, G, 1e-4) end check.eq(fire[1].alpha, 1)
end)

check.run("a boss of several bodies has one wall, of the one who leads; another leads: it stays", function()
	up() check.eq(frame(), 3)
	local a = KH2Sora.BossList()[1]
	local b = setmetatable({ GetBodyNo = function() return 1 end }, { __index = a })
	table.insert(bosses, b) think(1) frame() now = now + 5 check.eq(frame(), 3)
	a.GetBodyNo, b.GetBodyNo = function() return 1 end, function() return 0 end
	think(1) check.eq(frame(), 3) check.eq(drawn[1].alpha, 1, "it does not come up again") check.eq(made, 3)
	a.GetBodyNo = nil
end)
