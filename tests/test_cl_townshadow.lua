-- cl_townshadow.lua with the real cl_arenashadow.lua and cl_townsky.lua under GMod stubs (D-TOWN-12): who has a shadow, where and how dark it lies, how often a
-- silhouette is made, and that the engine's state comes back. A made-up square with a bench, nothing of KH2.
local check = require("lib.check")
local hooks, logs, now, frame, clock = {}, {}, 10, 1, 0
local st, did, laid, all, cv = {}, {}, {}, {}, {}
local V = {}
V.__index = V
function V:SetUnpacked(x, y, z) self.x, self.y, self.z = x, y, z end
local function vec(x, y, z) return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, V) end
_G.Vector, _G.Angle, _G.Color, _G.Matrix = vec, function(p, y, r) return { p = p, y = y, r = r } end, function() return {} end, function() return { SetTranslation = function() end } end
_G.CurTime, _G.RealTime, _G.SysTime, _G.FrameNumber = function() return now end, function() return now end, function() return clock end, function() return frame end
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.removed end
_G.hook = { Add = function(ev, id, fn) hooks[ev .. "/" .. id] = fn end, Remove = function(ev, id) hooks[ev .. "/" .. id] = nil end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.CreateClientConVar = function(n, d, save, info) check.eq(d .. tostring(save) .. tostring(info), "1truefalse", n) if cv[n] == nil then cv[n] = true end return { GetBool = function() return cv[n] end } end
_G.GetConVar = function() return nil end
local eye, ahead = vec(0, 0, 64), vec(1, 0, 0)
_G.EyePos, _G.EyeVector, _G.EyeAngles = function() return eye end, function() return ahead end, function() return {} end
for i, k in ipairs({ "STENCIL_ALWAYS", "STENCIL_EQUAL", "STENCIL_KEEP", "STENCIL_REPLACE", "BLEND_ZERO", "BLEND_ONE_MINUS_SRC_COLOR", "BLENDFUNC_ADD", "RT_SIZE_LITERAL",
	"MATERIAL_RT_DEPTH_NONE", "IMAGE_FORMAT_BGRA8888", "MATERIAL_TRIANGLES", "MATERIAL_QUADS", "MATERIAL_FOG_LINEAR", "MATERIAL_FOG_NONE", "STUDIO_TRANSPARENCY", "OBS_MODE_NONE", "RENDERMODE_NORMAL" }) do _G[k] = i * 16 end
local pages = 0
_G.GetRenderTargetEx = function(n) pages = pages + 1 return { GetName = function() return n end } end
_G.CreateMaterial = function(n) return { n = n, SetTexture = function() end } end
_G.Material = _G.CreateMaterial
_G.render = setmetatable({
	GetRenderTarget = function() return st.rt[#st.rt] end, PushRenderTarget = function(r) st.rt[#st.rt + 1] = r end, PopRenderTarget = function() assert(#st.rt > 0) st.rt[#st.rt] = nil end,
	Clear = function(_, _, _, _, d) assert(#st.rt > 0 and not d) did[#did + 1] = "clear " .. st.rt[#st.rt]:GetName():sub(-1) end,
	MaterialOverride = function(m) st.over = m end, SetMaterial = function(m) st.mat = m end, OverrideBlend = function(v) st.blend = v end, OverrideDepthEnable = function(v, w) st.deep = v assert(not (v and w)) end,
	SetColorModulation = function(r, g, b) st.tint = r .. " " .. g .. " " .. b end, SetBlend = function(v) st.seen = v end,
	SuppressEngineLighting = function(v) st.lit = v end, GetFogMode = function() return st.fog end, FogMode = function(v) st.fog = v end }, { __index = function() return function() end end })
local open
local function hazy() if st.fog ~= MATERIAL_FOG_NONE then st.hazy = true end end -- (what is painted then is the haze's colour, not black: 0.017 of it at no distance at all)
_G.mesh = { Begin = function(kind, n) assert(not open) open = { kind = kind, n = n, c = 0, at = {} } end, Position = function(v) open.p = v end, TexCoord = function(_, u, w) open.u, open.w = u, w end,
	Color = function(g) open.g = g end,
	AdvanceVertex = function()
		open.c = open.c + 1
		if open.kind == MATERIAL_TRIANGLES then open.at[open.c] = { x = open.p.x, y = open.p.y, z = open.p.z, u = open.u, v = open.w, g = open.g } end
	end,
	End = function()
		check.eq(open.c, open.n * (open.kind == MATERIAL_TRIANGLES and 3 or 4), "as many corners as were said")
		if open.kind == MATERIAL_TRIANGLES then
			assert(st.blend and st.deep and #st.rt == 0 and st.mat.n == "kh2sora_arenashadow_d", "how a shadow is laid")
			for _, c in ipairs(open.at) do laid[#laid + 1] = c end
		else hazy() did[#did + 1] = "soft" .. open.n / 5 end
		open = nil
	end }
local cams
_G.cam = { Start = function(v) st.cams = st.cams + 1 cams = v did[#did + 1] = ("tile %d,%d %d"):format(v.x, v.y, v.w) end, End = function() st.cams, st.tint, st.seen = st.cams - 1, "0 0 0", 0.5 end, -- (then a black crate, half to be seen)
	Start2D = function() st.cams = st.cams + 1 end, End2D = function() st.cams = st.cams - 1 end, IgnoreZ = function(v) st.noZ = v end }
_G.surface = { SetDrawColor = function(r, g, b, a) assert(r + g + b == 0 and a == 255) end, DrawRect = function(x, y) assert(#st.rt > 0 and st.over == nil) hazy() did[#did + 1] = ("wipe %d,%d"):format(x, y) end }
_G.ents = { GetAll = function() return all end }

local function flat(level, x0, y0, x1, y1, z)
	x0, y0, x1, y1, z = x0 * 32, y0 * 32, x1 * 32, y1 * 32, z * 32
	return { level, x0, y0, z, x1, y0, z, x1, y1, z }, { level, x0, y0, z, x1, y1, z, x0, y1, z }
end
local function table_()
	local a, b = flat(0, -900, -900, 900, 900, 0) local c, d = flat(2, 100, 300, 200, 340, 18)
	local light = {}
	for i = 1, 16 do light[i] = { 128, 128, 128, 64 } end
	light[2] = { 100, 90, 80, 32 }
	return { v = 1, light = light, shade = { after = 1, levels = { 0, 2 }, faces = { a, b, c, d } } }
end
local function light_(c, x0, y0, x1, y1, z) return { c, x0, y0, z, x1, y0, z, x1, y1, z, x0, y1, z } end
local GROUND = { light = { light_(1, -900, -900, 900, -500, 0), light_(0, 100, 300, 200, 340, 18) } } -- the south lies in the shade, the bench in the light
local AT = { 1000, 2000, 50 }

local me
local function thing(class, x, y, z, o)
	o = o or {}
	o.x, o.y, o.z = x, y, z
	local function no() return false end
	for k, f in pairs({ GetPos = function(s) return vec(AT[1] + s.x, AT[2] + s.y, AT[3] + s.z) end, GetClass = function() return class end, IsPlayer = no, IsNPC = no, IsNextBot = no, IsVehicle = no, IsRagdoll = no, IsWeapon = no,
		IsDormant = function(s) return s.dormant == true end, GetNoDraw = function(s) return s.hidden == true end, GetOwner = function(s) return s.owner end, GetParent = function() return nil end,
		LookupBone = function() return nil end, GetRenderMode = function(s) return s.fades and 1 or RENDERMODE_NORMAL end, GetColor = function(s) return { a = s.fades or 255 } end,
		GetAngles = function(s) return Angle(0, s.yaw or 0, 0) end, GetVelocity = function(s) return { Length = function() return s.speed or 0 end } end,
		OBBMins = function(s) return vec(-(s.half or 16), -(s.half or 16), -(s.half or 16)) end, OBBMaxs = function(s) return vec(s.half or 16, s.half or 16, s.half or 16) end,
		WorldSpaceAABB = function(s) local h = s.half or 16 return vec(AT[1] + s.x - h, AT[2] + s.y - h, AT[3] + s.z - h), vec(AT[1] + s.x + h, AT[2] + s.y + h, AT[3] + s.z + h) end,
		DrawModel = function(s)
			assert(#st.rt == 1 and st.over and st.over.n == "kh2sora_arenashadow_w" and st.cams == 1, "his silhouette: white, on the page, from above")
			check.eq(st.tint .. " " .. st.seen, "1 1 1 1", "whole, whatever colour the last thing had")
			check.eq(cams.angles.p, 90) check.eq(cams.origin.z > AT[3] + s.z, true, "from over him")
			if s.bad then error("boom", 0) end
			s.drawn = (s.drawn or 0) + 1 did[#did + 1] = s.name or class
		end }) do if o[k] == nil then o[k] = f end end
	return o
end
local function player_(x, y, z, o)
	o = o or {}
	o.IsPlayer, o.Alive, o.GetObserverMode = function() return true end, function(s) return not s.dead end, function(s) return s.watches and 4 or OBS_MODE_NONE end
	o.ShouldDrawLocalPlayer = function(s) return not s.inside end
	o.GetActiveWeapon = function(s) return s.gun end
	return thing("player", x, y, z, o)
end
local function npc(x, y, z, o) o = o or {} o.IsNPC = function() return true end return thing("npc_citizen", x, y, z, o) end
_G.LocalPlayer = function() return me end

local function balanced() return #st.rt == 0 and st.cams == 0 and st.over == nil and not st.blend and not st.deep and not st.noZ and not open and not st.lit end
local function load(t)
	hooks, logs, did, laid, all, cv, pages, now, frame, eye, ahead = {}, {}, {}, {}, {}, {}, 0, now + 100, 1, vec(AT[1], AT[2], AT[3] + 64), vec(1, 0, 0)
	st = { rt = {}, cams = 0, fog = MATERIAL_FOG_LINEAR, over = nil, blend = false, deep = false, noZ = false, lit = false, tint = "0.2 0 0", seen = 0.3 }
	_G.KH2Sora = { Log = function(f, ...) logs[#logs + 1] = f:format(...) end }
	for _, f in ipairs({ "cl_arenashadow", "cl_townsky", "cl_townshadow" }) do assert(loadfile("addon/kh2sora/lua/kh2sora/" .. f .. ".lua"))() end
	me = player_(100, 0, 0, { name = "me" })
	all = { me }
	if t == false then return end
	t = t or table_()
	KH2Sora.TownSkyTake(t, GROUND, AT, function() end) KH2Sora.TownShadeTake(t, AT, function() end)
	KH2Sora.TownSkyOn() KH2Sora.TownShadeOn()
end
local function run(ev, ...) for k, f in pairs(hooks) do if k:match("^[^/]+") == ev then f(...) end end end
-- (this map has no 3D sky: GMod says sky = true, sky3d = false in the main picture there, live 2026-12-24)
local function picture(dt)
	did, laid, now, frame = {}, {}, now + (dt or 1 / 60), frame + 1
	run("Think") run("PreDrawTranslucentRenderables", false, true, false)
	check.eq(balanced(), true, "after the silhouettes")
	KH2Sora.TownShadeLay()
	check.eq(balanced(), true, "after the shadows")
	return laid
end
local function text() return table.concat(did, " ") end
local function where() -- the box of all that is laid, and how dark
	if #laid == 0 then return "none" end
	local x0, x1, y0, y1, g, z = 1e9, -1e9, 1e9, -1e9, laid[1].g, laid[1].z
	for _, c in ipairs(laid) do x0, x1, y0, y1 = math.min(x0, c.x), math.max(x1, c.x), math.min(y0, c.y), math.max(y1, c.y) end
	return ("%.0f..%.0f %.0f..%.0f z%.1f g%d"):format(x0, x1, y0, y1, z, g)
end
local function said(what) local n = 0 for _, l in ipairs(logs) do if l:find(what, 1, true) then n = n + 1 end end return n end

check.run("no town: no hook, no page, nothing drawn; off again and again does nothing", function()
	load(false)
	check.eq(next(hooks), nil) check.eq(pages, 0) KH2Sora.TownShadeOn() KH2Sora.TownShadeLay() KH2Sora.TownShadeOff() KH2Sora.TownShadeOff() check.eq(next(hooks), nil) check.eq(#logs, 0)
end)
check.run("the empty part of a silhouette's place is black, whatever haze the street has (a faint square lay round him: user, 2026-12-25)", function()
	load() picture() check.eq(#did > 3, true, text()) check.eq(st.hazy, nil) check.eq(st.fog, MATERIAL_FOG_LINEAR, "the street's haze is back")
	st.drawFog = nil me.DrawModel = function() st.drawFog = st.fog end picture(1) check.eq(st.drawFog, MATERIAL_FOG_NONE, "he himself, and what hangs on him: white all over")
	me.DrawModel = function() error("boom") end picture(1) check.eq(st.fog, MATERIAL_FOG_LINEAR, "after an error too")
	st.fog = MATERIAL_FOG_NONE me.DrawModel = function() end picture(1) check.eq(st.fog, MATERIAL_FOG_NONE, "none before, none after")
end)
check.run("once for a view (cl_townorder.lua): asked again for the same one nothing is made", function()
	load() KH2Sora.TownView = 7 picture() check.eq(#did > 0, true) local n = #laid did = {} KH2Sora.TownShadePre(false, true, false) check.eq(#did, 0) KH2Sora.TownView = 8 now = now + 1 KH2Sora.TownShadePre(false, true, false) check.eq(#did > 0, true) KH2Sora.TownView = nil
end)
check.run("one figure: made white from above, made soft, laid on the street round him by the area's own number; his weapon is in it", function()
	load() me.gun = thing("weapon_crowbar", 0, 0, 0, { owner = me, name = "gun", DrawWorldModel = function(s) s:DrawModel() end })
	picture()
	check.eq(text(), "clear w wipe 0,0 tile 8,8 128 me gun clear 2 soft1 wipe 0,0 soft1")
	check.eq(where(), "24..176 -76..76 z0.1 g64", "half of 64 / 128") check.eq(pages, 2)
	picture() check.eq(text(), "wipe 0,0 tile 8,8 128 me gun clear 2 soft1 wipe 0,0 soft1", "only his own place on the page is wiped")
	for _, c in ipairs(laid) do check.eq(c.u >= 8 / 1024 - 1e-9 and c.u <= 136 / 1024 + 1e-9 and c.v >= 8 / 1024 - 1e-9 and c.v <= 136 / 1024 + 1e-9, true, "his own picture") end
end)
check.run("in the shade of the houses it is weaker, and it follows a step at a time as his colour does", function()
	load() me.y = -700 ahead, eye.y = vec(0, -1, 0), AT[2] - 400 picture() check.eq(where(), "24..176 -776..-624 z0.1 g32")
	me.y = -450 picture(1 / 60) check.eq(laid[1].g, 48, "16 of 128 a KH2 frame") picture(1 / 60) check.eq(laid[1].g, 64)
end)
check.run("in the air weaker, none from 3 m; none from 20 m off; the feet of a player without the build 4 u under the street", function()
	load() me.z = 150 / 2.54 picture() check.eq(laid[1].g, 32) check.eq(laid[1].z, 0.1)
	me.z = 120 picture() check.eq(where(), "none") check.eq(me.drawn, 1, "and he is not drawn for it")
	me.z = -4 picture() check.eq(where(), "24..176 -76..76 z0.1 g64")
	me.z, me.x = 0, 790 picture() check.eq(where(), "none") me.x = 708 picture() check.eq(laid[1].g < 64 and laid[1].g > 25, true, "it fades between 16 and 20 m")
end)
check.run("a bench: on it on it alone, beside it on the street alone", function()
	load() me.x, me.y, me.z = 150, 320, 18 ahead = vec(0.4, 0.9, 0) picture() check.eq(where(), "100..200 300..340 z18.1 g64")
	me.y, me.z = 280, 0 picture() check.eq(where(), "74..226 204..356 z0.1 g64") for _, c in ipairs(laid) do check.eq(c.z, 0.1) end
end)
check.run("beside the ground that takes shadows: none", function()
	load() me.x, me.y = 400, 860 eye.y = AT[2] + 800 picture() check.eq(where(), "324..476 784..900 z0.1 g64", "cut at its end") me.y = 1000 picture() check.eq(where(), "none")
end)
check.run("who is not seen has none: first person, dead, hidden, far away on the server, a watcher, a form without one", function()
	for _, k in ipairs({ "inside", "dead", "hidden", "dormant", "watches" }) do load() me[k] = true picture() check.eq(where(), "none", k) check.eq(me.drawn, nil, k) end
	load() KH2Sora.FormDrawn = function() return "anti" end picture() check.eq(where(), "none") check.eq(me.drawn, nil, "Anti Form")
	load() me.fades = 128 picture() check.eq(laid[1].g, 32, "half to be seen")
	load() me.x = -400 picture() check.eq(where(), "none", "behind the eye") check.eq(me.drawn, nil)
end)
check.run("others: NPCs, NextBots, a boss with his weapons, the beaten one, blades in the air, ragdolls, props; not the town's own things", function()
	load()
	local boss = thing("kh2sora_boss", 200, 50, 0, { kh2sora_boss = true, name = "boss", GetBossName = function() return "axel" end, Draw = function(s) s:DrawModel() end })
	local bot = thing("bot", 200, 100, 0, { name = "bot", IsNextBot = function() return true end })
	local ally = thing("kh2sora_bossally", 200, 150, 0, { kh2sora_ally = true, name = "ally", Draw = function(s) s:DrawModel() end })
	local gone = thing("kh2sora_bossally", 200, 150, 0, { kh2sora_ally = true, name = "gone", GetMHide = function() return 1 end })
	local float = thing("kh2sora_float", 200, 200, 0, { name = "float" })
	local rag = thing("class C_ClientRagdoll", 200, -50, 0, { name = "rag", IsRagdoll = function() return true end })
	local crate = thing("prop_physics", 200, -150, 16, { name = "crate" })
	local dropped = thing("weapon_crowbar", 200, -200, 4, { name = "dropped", half = 8, IsWeapon = function() return true end })
	local held = thing("weapon_crowbar", 200, -200, 4, { name = "held", half = 8, owner = me, IsWeapon = function() return true end })
	all = { me, npc(200, 0, 0, { name = "npc" }), boss, bot, ally, gone, float, rag, crate, dropped, held, thing("prop_physics", 200, -300, 0, { half = 900, name = "wall" }), thing("kh2sora_town", 100, 0, 0), thing("env_sprite", 100, 0, 0) }
	KH2Sora.LimitThrown = function() return { { at = vec(AT[1] + 150, AT[2], AT[3] + 40), draw = function() did[#did + 1] = "blade" end } } end
	picture()
	local seen = {} for _, d in ipairs(did) do seen[d] = true end
	for _, n in ipairs({ "me", "npc", "boss", "bot", "ally", "float", "rag", "crate", "dropped", "blade" }) do check.eq(seen[n], true, n) end
	for _, n in ipairs({ "gone", "held", "wall", "kh2sora_town", "env_sprite" }) do check.eq(seen[n], nil, n) end
	local axel = false for _, d in ipairs(did) do axel = axel or d:match("^tile %d+,%d+ 64$") ~= nil end check.eq(axel, true, "his picture is 64 pixels wide")
	KH2Sora.BossAlpha, KH2Sora.BossDraw, KH2Sora.LimitThrown = function() return 0.5 end, function() did[#did + 1] = "fading boss" end, nil
	for _, e in ipairs(all) do e.removed = e ~= boss end all = { boss } picture(1) check.eq(laid[1].g, 32, "a boss that fades") check.eq(text():find("fading boss", 1, true) ~= nil, true)
end)
check.run("Heartless and Nobodies: a Dusk has one, a Shadow and a Neoshadow none (DATA 00objentry); of forty Dusks the nearest have theirs, and I keep mine", function()
	load()
	local function mob(kind, x, y) return thing("kh2sora_mob", x, y, 0, { kh2sora_boss = true, kh2sora_mob = true, name = kind, GetBossName = function() return kind end, Draw = function(s) s:DrawModel() end }) end
	all = { me, mob("shadow", 200, 0), mob("dusk", 200, 100), mob("neoshadow", 200, -100) }
	picture(1) check.eq(text():find("dusk", 1, true) ~= nil, true) check.eq(text():find("shadow", 1, true), nil) check.eq(text():find("me", 1, true) ~= nil, true)
	load() for i = 1, 40 do all[i + 1] = mob("dusk", 110 + 12 * i, 0) end
	for _ = 1, 60 do picture() end
	local n = 0 for i = 2, 41 do if all[i].drawn then n = n + 1 end end
	check.eq(n, 31, "with mine 32") check.eq(all[2].drawn > 0, true) check.eq(all[41].drawn, nil) check.eq(me.drawn > 0, true) check.eq(#logs, 2, table.concat(logs, " | "))
end)

check.run("a prop: its foot counts, its picture is as wide as it is; at rest it is made once a second, pushed at once", function()
	load() local crate = thing("prop_physics", 200, 0, 30, { half = 30 }) all = { crate }
	picture() check.eq(where(), "148..252 -52..52 z0.1 g64") for _ = 1, 30 do picture() end check.eq(crate.drawn, 1) check.eq(#laid > 0, true, "it still has it")
	crate.x = 203 picture() check.eq(crate.drawn, 2) check.eq(where(), "151..255 -52..52 z0.1 g64") for _ = 1, 65 do picture() end check.eq(crate.drawn, 3)
end)
check.run("he is back after a reset of the graphics (cl_rtback.lua): the page is empty, so all on it is made anew at once, resting things too, and only then", function()
	load() KH2Sora.RtBack = { n = 0 } local crate, far = thing("prop_physics", 200, 0, 30, { half = 30 }), npc(600, 0, 0) all = { crate, far }
	picture() picture() check.eq(crate.drawn, 1) check.eq(far.drawn, 1)
	KH2Sora.RtBack.n = 1 picture() check.eq(crate.drawn, 2) check.eq(far.drawn, 2) check.eq(did[1], "clear w", "the whole page, whatever was left on it") check.eq(#laid > 0, true)
	picture() check.eq(crate.drawn, 2) check.eq(far.drawn, 2)
end)
check.run("a far one: made anew less often, and its shadow goes along with him in between", function()
	load() local far = npc(600, 0, 0) all = { far } picture() check.eq(far.drawn, 1) far.x = 610 picture() check.eq(far.drawn, 1) check.eq(text(), "") check.eq(where():match("^%S+"), "534..686")
	for _ = 1, 58 do picture() end check.eq(far.drawn >= 13 and far.drawn <= 16, true, "15 a second: " .. far.drawn)
end)
check.run("a crowd: 32 shadows, 12 silhouettes a picture, each on its own tile", function()
	load() all = {} for i = 1, 40 do all[i] = npc(100 + i * 5, (i % 7 - 3) * 20, 0, { name = "n" .. i }) end
	picture() local n = 0 for _, d in ipairs(did) do if d:sub(1, 1) == "n" then n = n + 1 end end check.eq(n, 12)
	picture() picture() local tiles, k = {}, 0
	for i = 1, #laid, 3 do
		local u, v = (laid[i].u + laid[i + 1].u + laid[i + 2].u) / 3, (laid[i].v + laid[i + 1].v + laid[i + 2].v) / 3
		local t = math.floor(u * 1024 / 144) .. " " .. math.floor(v * 1024 / 144) if not tiles[t] then tiles[t] = true k = k + 1 end
	end
	check.eq(k, 32) check.eq(all[40].drawn, nil, "the farthest ones have none")
	for i = 1, 39 do all[i].removed = true end all = { all[40] } picture(1) check.eq(all[1].drawn, 1, "a place on the page is free again")
end)
check.run("the setting: 0 = nothing is drawn, made or asked; it counts at once", function()
	load() picture() check.eq(#laid > 0, true) cv.kh2sora_town_shadows = false picture() check.eq(where(), "none") check.eq(text(), "") cv.kh2sora_town_shadows = true picture() check.eq(#laid > 0, true)
	load() cv.kh2sora_town_shadows = false picture() check.eq(pages, 0)
	cv.kh2sora_town_shadows, cv.kh2sora_boss_shadows = true, false picture() check.eq(#laid > 0, true, "the arena's setting is another")
end)
check.run("a boss fight on the glass platform: none of ours while it covers the town; afterwards each silhouette is made anew, for the arena used the page", function()
	load() local crate = thing("prop_physics", 200, 0, 16) all = { me, crate } picture() check.eq(crate.drawn, 1)
	KH2Sora.ArenaCovers = function() return true end picture() check.eq(where(), "none") check.eq(text(), "") check.eq(me.drawn, 1)
	local A, o = KH2Sora.ArenaShadow, { place = { x = AT[1], y = AT[2], z = AT[3], yaw = 0, r = 500 }, surf = { z = function() return 0 end } }
	check.eq(A.take(o, { { ent = me, kind = "fighter", draw = function() me:DrawModel() end } }), 1) check.eq(balanced(), true)
	KH2Sora.ArenaCovers = nil picture() check.eq(crate.drawn, 2) check.eq(did[1], "clear w") check.eq(#laid > 0, true)
end)
check.run("a mirror's or a camera's picture, the 3D sky's: nothing is made or laid in it", function()
	load() run("Think") st.rt[1] = { GetName = function() return "mirror" end } run("PreDrawTranslucentRenderables", false, true, false) KH2Sora.TownShadeLay() check.eq(#laid + #did, 0) st.rt[1] = nil
	run("PreDrawTranslucentRenderables", false, true, true) run("PreDrawTranslucentRenderables", true, false, false) KH2Sora.TownShadeLay() check.eq(#laid + #did, 0)
	picture() check.eq(#laid > 0, true) frame = frame + 1 laid = {} KH2Sora.TownShadeLay() check.eq(#laid, 0, "never an older picture's")
end)
check.run("a mistake in somebody's draw leaves out only him: said once for his kind, the others have theirs, the engine's state comes back", function()
	load() local bad, bad2, good = npc(200, 0, 0, { bad = true }), npc(200, 90, 0, { bad = true }), npc(200, -90, 0) all = { me, bad, bad2, good }
	picture() check.eq(me.drawn, 1) check.eq(good.drawn, 1) check.eq(said("TOWN shadows: npc_citizen left out: boom"), 1) check.eq(said("off: error"), 0)
	bad.bad, bad2.bad = nil, nil picture(1) check.eq(bad.drawn, nil, "not tried again") check.eq(me.drawn, 2) check.eq(#laid > 0, true) check.eq(said("left out"), 1)
end)
check.run("mistakes in three different kinds: something is wrong with the drawing itself, so all are off, said once", function()
	load() local a, b, c = npc(200, 0, 0, { bad = true }), thing("prop_physics", 200, 90, 16, { bad = true }), thing("bot", 200, -90, 0, { bad = true, IsNextBot = function() return true end })
	all = { me, a, b } picture() check.eq(#laid > 0, true) check.eq(said("left out"), 2)
	all[4] = c picture(1) check.eq(#laid, 0) check.eq(said("TOWN shadows off: error"), 1) c.bad = nil picture(1) check.eq(#laid, 0) check.eq(said("off"), 1)
end)
check.run("a blade in the air whose draw fails: left out, his master keeps his", function()
	load() KH2Sora.LimitThrown = function() return { { at = vec(AT[1] + 150, AT[2], AT[3] + 40), draw = function() error("no blade", 0) end } } end
	picture() check.eq(#laid > 0, true) check.eq(said("a thrown Keyblade left out: no blade"), 1) picture() check.eq(said("left out"), 1)
end)
check.run("hundreds of props: the far ones and those behind him are not asked in a picture, the near ones are in front", function()
	load()
	local asked, made = 0, 0
	local function crate(x, y)
		local c = thing("prop_physics", x, y, 16, { half = 16 })
		for _, k in ipairs({ "GetPos", "WorldSpaceAABB", "OBBMins", "GetAngles", "IsDormant", "GetNoDraw", "GetRenderMode" }) do local f = c[k] c[k] = function(...) asked = asked + 1 return f(...) end end
		return c
	end
	all = { me } for i = 1, 300 do all[#all + 1] = crate(1500 + i, i) end -- far away
	for i = 1, 100 do all[#all + 1] = crate(-300 - i, i) end -- near, behind him
	picture(1) asked = 0 for _ = 1, 10 do picture(1 / 100) end check.eq(asked, 0, "nobody is asked between two looks") check.eq(me.drawn, 11)
	for i = 1, 100 do all[#all + 1] = crate(200 + i, (i % 9 - 4) * 40) end picture(1)
	for _ = 1, 4 do picture() end asked = 0 picture(1 / 100) check.eq(asked <= 32 * 6, true, "only those that have a shadow: " .. asked)
	local n, last, first = 0, 0, math.huge -- (the farthest that has one, the nearest that has none)
	for i = 402, #all do
		local c = all[i] local d = c.x ^ 2 + c.y ^ 2 + (c.z - 64) ^ 2
		if c.drawn then n, last = n + 1, math.max(last, d) else first = math.min(first, d) end
	end
	check.eq(n, 31) check.eq(last <= first, true, "the nearest have them")
	local moved = all[402] moved.x = 210 picture() check.eq(moved.drawn >= 2, true, "pushed: at once")
end)
check.run("a build made before the shadows: none, and the log says why; broken faces too", function()
	local t = table_() t.shade = nil load(t) picture() check.eq(where(), "none") check.eq(said("TOWN shadows: none in this build"), 1) check.eq(hooks["PreDrawTranslucentRenderables/kh2sora_townshadow"], nil)
	t = table_() t.shade.faces = { "x" } load(t) picture() check.eq(where(), "none")
	t = table_() t.light = nil load(t) picture() check.eq(laid[1].g, 128, "no colours in the build: as dark as KH2 without them")
end)
check.run("the town goes: no hook is left, nothing more is laid; on again", function()
	load() picture() KH2Sora.TownShadeOff() KH2Sora.TownSkyOff() check.eq(next(hooks), nil) laid = {} KH2Sora.TownShadeLay() check.eq(#laid, 0)
	local t = table_() KH2Sora.TownSkyTake(t, GROUND, AT, function() end) KH2Sora.TownShadeTake(t, AT, function() end) KH2Sora.TownSkyOn() KH2Sora.TownShadeOn() picture() check.eq(#laid > 0, true)
end)

check.run("near a passage: who is in the other area has a shadow on its ground; in the middle of the passage one shadow on both, half on each", function()
	load() local near, own = {}, {} local AT2 = { 1000 + 900, 2000, 50 + 30 } -- (30 u higher, so one sees whose ground it is)
	local G = { flat(0, -900, -900, 900, 900, 0) }
	KH2Sora.TownShadeTake({ shade = { faces = G } }, AT2, function() end, near) KH2Sora.TownShadeTake(table_(), AT, function() end, own)
	local MID = AT[1] + 300
	local function other(flip) local s = flip and -1 or 1 return { nx = s, ny = 0, shadow = flip and own.shadow or near.shadow, has = function(x) return (x - MID) * s > 0 end, side = function(x) return math.abs(x - MID) < 200 and (x - MID) * s or nil end } end
	local function levels(at) for _, c in ipairs(laid) do c.x, c.y, c.z = c.x + at[1], c.y + at[2], c.z + at[3] end -- (they come in the axes of the area whose list is drawn)
		local area = { 0, 0 } for i = 1, #laid - 2, 3 do local a, b, c = laid[i], laid[i + 1], laid[i + 2]
		local k = a.z > AT[3] + 15 and 2 or 1 area[k] = area[k] + math.abs((b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)) / 2 end return area end
	me.x = 400 all = { me, npc(500, 0, 30, { name = "far" }), npc(300, 0, 30, { name = "mid" }) } laid = {}
	KH2Sora.TownShadeShow(own.shadow, nil) picture() local alone = levels(AT) check.eq(alone[2], 0)
	for _, flip in ipairs({ false, true }) do
		KH2Sora.TownShadeShow(flip and near.shadow or own.shadow, other(flip)) laid = {} picture(0.05) local a = levels(flip and AT2 or AT)
		check.eq(a[1] > 0 and a[2] > a[1], true, tostring(flip)) local n = 0 for _, c in ipairs(laid) do if c.x < MID - 1e-6 and c.z > AT[3] + 15 or c.x > MID + 1e-6 and c.z < AT[3] + 15 then n = n + 1 end end check.eq(n, 0, "nowhere two")
	end
	local n = pages laid = {} KH2Sora.TownShadeShow(near.shadow, other(true)) picture(0.05) check.eq(pages, n) check.eq(said("TOWN shadows faces"), 2, "the way over the middle starts nothing anew")
	KH2Sora.TownShadeFree(own.shadow) laid = {} picture(0.05) check.eq(levels(AT2)[1], 0) check.eq(balanced(), true) KH2Sora.TownShadeOff()
end)
