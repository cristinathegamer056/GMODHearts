-- cl_nametag.lua + cl_nametaglooks.lua on a made-up client: who has a tag in the picture, how often walls are asked for, and what the looks draw: only
-- shapes surface.DrawPoly can draw (convex, clockwise), inside what TagSize says, without garbage. KH2SORA_TAGSHOT=<file> writes the drawing for a look at it
local check = require("lib.check")
local nop = function() end
local hooks, cv, players, me, now, calls, font, fontPx, col, tcol, pos, traces, rec, inRT = {}, {}, {}, nil, 10, {}, "", {}, nil, nil, nil, 0, nil, false
local V = {}; V.__index = V
function V:Set(o) self.x, self.y, self.z = o.x, o.y, o.z end
function V:Distance(o) return math.sqrt((self.x - o.x) ^ 2 + (self.y - o.y) ^ 2 + (self.z - o.z) ^ 2) end
function V:ToScreen() return { x = 960 + self.y, y = 540 - self.z, visible = self.x > 0 } end
V.__add, V.__sub, V.__mul = function(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end, function(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end, function(a, k) return Vector(a.x * k, a.y * k, a.z * k) end
_G.Vector = function(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
_G.CLIENT, _G.SERVER, _G.MASK_OPAQUE, _G.OBS_MODE_NONE, _G.CONTENTS_MONSTER = true, false, 16513, 0, 33554432
if not _G.bit then _G.bit = require("bit") end
_G.RT_SIZE_NO_CHANGE, _G.MATERIAL_RT_DEPTH_NONE, _G.IMAGE_FORMAT_BGRA8888 = 0, 0, 0
_G.include = function(p) return dofile("addon/kh2sora/lua/" .. p) end
_G.IsValid = function(e) return e ~= nil end
_G.hook = { Add = function(n, id, f) hooks[n .. "/" .. id] = f end }
local function var(n) return { GetBool = function() return tonumber(cv[n]) ~= 0 end, GetString = function() return tostring(cv[n]) end } end
_G.CreateClientConVar = function(n, d) cv[n] = d; return var(n) end
_G.GetConVar = function(n) if cv[n] == nil then return nil end return var(n) end
cv.kh2sora_feature_nametags = "1"
local single = false
local gm = { IsSandboxDerived = true }; _G.gmod = { GetGamemode = function() return gm end }
_G.game = { SinglePlayer = function() return single end }
_G.player = { GetAll = function() return players end }
_G.LocalPlayer = function() return me end
_G.EyePos = function() return me.at end
_G.RealTime, _G.FrameTime, _G.ScrH, _G.ScrW = function() return now end, function() return 1 / 60 end, function() return 1080 end, function() return 1920 end
math.Approach = function(a, b, d) return a < b and math.min(b, a + d) or math.max(b, a - d) end
local wall -- its top, units
local asked -- the last trace
local solid -- the town's own body ground stands in the way
_G.util = { TraceLine = function(t)
	traces = traces + 1
	local o = t.output
	if t.whitelist then o.Hit, o.Fraction, o.StartSolid = solid == true, solid and .5 or 1, false return end
	asked = { mask = t.mask, filter = t.filter, town = t.town }
	o.Hit = t.endpos.y > 500 or wall ~= nil and wall(t.endpos.z); o.Fraction, o.StartSolid = o.Hit and .4 or 1, false
end }
_G.MASK_SOLID = 33570827
_G.draw = { NoTexture = function() if rec then rec.tex = false end end }
_G.cam = { Start2D = nop, End2D = nop }
_G.render = { PushRenderTarget = function() inRT = true end, PopRenderTarget = function() inRT = false end, Clear = nop }
_G.GetRenderTargetEx = function(n) return { GetName = function() return n end } end
_G.CreateMaterial = function(n) return { n } end
local WIDE = { letters = .55, sub = .5, plate = .45, ring = .52, glass = .72 }
_G.surface = { CreateFont = function(n, t) fontPx[n] = { t.size, WIDE[n:match("tag_(%a+)")], t.font } end, SetFont = function(n) font = n end,
	GetTextSize = function(s) local f = fontPx[font]; return #s * f[1] * f[2], f[1] end,
	SetDrawColor = function(r, g, b, a) col = col or {}; col[1], col[2], col[3], col[4] = r, g, b, a end, SetTextColor = function(r, g, b, a) tcol = tcol or {}; tcol[1], tcol[2], tcol[3], tcol[4] = r, g, b, a end,
	SetTextPos = function(x, y) pos = pos or {}; pos[1], pos[2] = x, y end, SetMaterial = function() if rec then rec.tex = true end end,
	DrawText = function(s) if rec then rec[#rec + 1] = { "t", pos[1], pos[2], s, font, unpack(tcol) } end end,
	DrawRect = function(x, y, w, h) if rec then rec[#rec + 1] = { "p", false, col[1], col[2], col[3], col[4], x, y, x + w, y, x + w, y + h, x, y + h } end end,
	DrawPoly = function(b) if rec then local p = { "p", rec.tex, col[1], col[2], col[3], col[4], glass = inRT }; for _, q in ipairs(b) do p[#p + 1] = q.x; p[#p + 1] = q.y; if rec.tex then rec.uv = rec.uv or {}; rec.uv[#rec.uv + 1] = q.u; rec.uv[#rec.uv + 1] = q.v end end; rec[#rec + 1] = p end end }
local fight = {}
local focus = true; _G.system = { HasFocus = function() return focus end }
_G.KH2Sora = { Log = nop, IsSora = function() return true end, CharacterOf = function(p) return p.char or "sora" end, InBossFight = function(p) return fight[p] == true end,
	BossFriends = function(a, b) return fight[a] and fight[b] and a ~= b end, DownT0 = function(p) return p.down or 0 end, BossScene = function() return me.scene end, DuelCanHit = function(_, b) return b.rival == true end }
dofile("addon/kh2sora/lua/kh2sora/sh_mapask.lua") -- (the real one: on every other map it is that one trace)
dofile("addon/kh2sora/lua/kh2sora/cl_nametaglooks.lua")
dofile("addon/kh2sora/lua/kh2sora/cl_nametag.lua")
local hud, pre = KH2Sora.NameTagsPaint, hooks["PreRender/kh2sora_nametag"] or nop
local function paint() (hooks["Think/kh2sora_rtback"] or nop)(); (hooks["Think/kh2sora_nametag"] or nop)(); pre(); hud() end
local function ply(i, metres, y)
	local p = { i = i, at = Vector(metres / 0.0254, y or i * 200 - 900, 0), form = 0, hp = 100, top = Vector(16, 16, 72), c = { a = 255 } }
	local function f(n, g) p[n] = g end
	f("EntIndex", function() return i end); f("GetPos", function(s) return s.at end); f("OBBMaxs", function(s) return s.top end); f("Alive", function(s) return not s.dead end)
	f("IsDormant", function(s) return s.dorm == true end); f("GetNoDraw", function(s) return s.nodraw == true end); f("GetColor", function(s) return s.c end)
	f("GetObserverMode", function(s) return s.obs or 0 end); f("Nick", function(s) return s.nick or "Mirelo" .. i end); f("GetKS_form", function(s) return s.form end)
	f("Health", function(s) return s.hp end); f("GetMaxHealth", function(s) return s.max or 100 end); f("GetRagdollEntity", function() return nil end); f("GetModelScale", function(s) return s.scale or 1 end)
	return p
end
local function room(n) players = {}; fight = {}; for i = 1, n do players[i] = ply(i, i == 1 and 0 or 5) end; me = players[1]; me.at = Vector(0, 0, 0) end
local function picture(n) for _ = 1, n or 1 do now = now + 1 / 60; paint() end return KH2Sora.TagsShown() end

check.run("1, 4 and 8 players; none in singleplayer, with the host's or his own switch off", function()
	for _, n in ipairs({ 1, 4, 8 }) do room(n); for i = 1, n do players[i].at.y = math.min(400, players[i].at.y) end; check.eq(picture(), n - 1, n) end
	local off = hooks["HUDDrawTargetID/kh2sora_nametag"]
	check.eq(off(), true, "GMod's own name is off meanwhile")
	single = true; check.eq(picture(), 0); check.eq(off(), nil); single = false
	cv.kh2sora_nametags = "0"; check.eq(picture(), 0); check.eq(off(), nil); cv.kh2sora_nametags = "1"
	cv.kh2sora_feature_nametags = "0"; check.eq(picture(), 0); cv.kh2sora_feature_nametags = "1"; check.eq(picture(), 7)
end)
check.run("in my boss fight only the others in it, the beaten one too; not in its end scene", function()
	room(4); fight[me], fight[players[2]], fight[players[3]] = true, true, true
	check.eq(picture(), 2); players[3].dead, players[3].down = true, 5; check.eq(picture(), 2); me.scene = 3; check.eq(picture(), 0); me.scene = nil
	KH2Sora.ArenaHides = function(p) return p == players[2] end; check.eq(picture(), 1); KH2Sora.ArenaHides = nil
end)
check.run("only in Sandbox and what is made from it: in Trouble in Terrorist Town a disguised traitor has no name, and the mode's own words under the crosshair stay", function()
	room(3); check.eq(picture(), 2); local off = hooks["HUDDrawTargetID/kh2sora_nametag"]; check.eq(off(), true)
	gm = { Name = "Trouble in Terrorist Town" }; check.eq(picture(), 0); check.eq(off(), nil); check.eq(KH2Sora.NameTagsOn(), false); check.eq(KH2Sora.NameTagsMode(), false)
	gm = nil; check.eq(picture(), 0, "no mode yet"); check.eq(off(), nil)
	gm = { IsSandboxDerived = true }; check.eq(picture(), 2); check.eq(KH2Sora.NameTagsMode(), true)
end)
check.run("the Spike addon: ours stay off until it asks for them", function()
	room(3); local off = hooks["HUDDrawTargetID/kh2sora_nametag"]
	check.eq(KH2Sora.NameTagsOn(), true); check.eq(KH2Sora.NameTagsSpike(), false)
	_G.SpikeGmod = {}; check.eq(picture(), 2, "no spike_nametags there: ours"); check.eq(KH2Sora.NameTagsSpike(), false)
	cv.spike_nametags = "1"; check.eq(picture(), 0, "a Spike that does not know ours shows everybody's name"); check.eq(KH2Sora.NameTagsOn(), false); check.eq(KH2Sora.NameTagsSpike(), true); check.eq(off(), nil)
	cv.spike_nametags = "0"; check.eq(picture(), 2, "switched off while playing: ours, at once"); check.eq(KH2Sora.NameTagsSpike(), false); check.eq(off(), true)
	cv.spike_nametags = "1"; check.eq(picture(), 0)
	_G.SpikeGmod = { NAMETAGS_ASK = true }; check.eq(picture(), 2, "one that asks first"); check.eq(KH2Sora.NameTagsOn(), true); check.eq(KH2Sora.NameTagsSpike(), false)
	cv.kh2sora_nametags = "0"; check.eq(KH2Sora.NameTagsOn(), false, "his own switch: Spike shows them again"); cv.kh2sora_nametags = "1"; _G.SpikeGmod = nil; check.eq(picture(), 2, "his setting without the addon"); cv.spike_nametags = nil
end)
check.run("a wall hides him, softly; it is asked for at most five times a second a player; after the first picture never for all at once", function()
	room(8); for i = 2, 8 do players[i].at.y = -300 + i * 10 end
	traces = 0; picture(); check.eq(traces, 7)
	local most = 0
	for _ = 1, 60 do local t = traces; picture(); most = math.max(most, traces - t) end
	check.eq(traces <= 7 + 7 * 6, true, traces); check.eq(most <= 3, true, most)
	players[2].at.y = 501; picture(14); check.eq(KH2Sora.TagsShown() >= 6, true); picture(10); check.eq(KH2Sora.TagsShown(), 6)
	players[3].dorm = true; check.eq(picture(), 5); players[4].nodraw = true; check.eq(picture(), 4); players[5].c.a = 0; check.eq(picture(), 3)
end)
check.run("a cloak: no tag from the first picture on, also when he comes cloaked; and back again", function()
	room(2); players[2].c.a = 0; for _ = 1, 40 do check.eq(picture(), 0) end
	players[2].c.a = 255; check.eq(picture(2), 1); picture(30); players[2].c.a = 10; check.eq(picture(), 0); picture(60); players[2].c.a = 255; check.eq(picture(2), 1)
end)
check.run("the wall is asked at his head, not at the tag over it: a wall as high as the tag's foot hides him, a low ceiling does not", function()
	room(2) -- a Sora, 68 high: the tag's foot stands at 75, the wall is asked at 64
	wall = function(z) return z < 80 end; check.eq(picture(30), 0, "behind a wall of 80")
	wall = function(z) return z > 74 end; check.eq(picture(30), 1, "under a ceiling of 74"); wall = nil
end)
check.run("a Sora who holds crouch: KH2's Sora stays up, so his tag does too; any other player's goes down with him", function()
	room(2); local p = players[2]
	local function foot() rec = {}; picture(20); rec = {}; paint(); local lo = -1e9; for _, r in ipairs(rec) do if r[1] == "p" then for i = 8, #r, 2 do lo = math.max(lo, r[i]) end end end; rec = nil; return lo end
	local up = foot(); p.top = Vector(16, 16, 36); check.near(foot(), up, 0.5, "Sora")
	local was = KH2Sora.IsSora; KH2Sora.IsSora = function(q) return q ~= p end
	local low = foot(); p.top = Vector(16, 16, 72); check.near(low - foot(), 36, 1, "a player with GMod's own model"); KH2Sora.IsSora = was
end)
check.run("each form stands as high as he is: Anti behind a wall of 50 is hidden, Final's tag is over his hair; Roxas is smaller, a scaled player taller", function()
	local F = include("kh2sora/core/forms.lua")
	room(2); local p = players[2]
	local function foot() rec = {}; picture(20); rec = {}; paint(); local lo = -1e9; for _, r in ipairs(rec) do if r[1] == "p" then for i = 8, #r, 2 do lo = math.max(lo, r[i]) end end end; rec = nil; return lo end
	cv.kh2sora_nametag_look = "glass" -- (its foot is the same with and without a form)
	local base = foot()
	for key, z in pairs({ valor = 53, wisdom = 64, limit = 56, master = 65, final = 73, anti = 35 }) do p.form = F.id_of(key); check.near(base - foot(), z - 68, 1.5, key) end
	p.char = "roxas"; for key, z in pairs({ valor = 52, final = 68, anti = 31 }) do p.form = F.id_of(key); check.near(base - foot(), z - 68, 1.5, "roxas " .. key) end
	p.form = 0; check.near(base - foot(), 63 - 68, 1.5, "roxas"); p.char = nil
	p.scale = 2; check.near(base - foot(), 68, 1.5, "twice as big"); p.scale = nil
	wall = function(z) return z < 50 end
	p.form = F.id_of("anti"); check.eq(picture(30), 0, "Anti behind a wall of 50"); p.form = 0; check.eq(picture(30), 1, "Sora looks over it"); wall = nil
	cv.kh2sora_nametag_look = nil
end)
check.run("the ring's font has empty letters: a name with one of them is written in the plain letters' font", function()
	local ring, plain = KH2Sora.TagFont("ring", "full", 1), KH2Sora.TagFont("letters", "full", 1)
	for _, n in ipairs({ "Mirelo", "Zo\195\171 [x]_7", "\195\156ber" }) do check.eq(KH2Sora.TagFont("ring", "full", 1, n), ring, n) end
	-- Cyrillic, Polish, Greek, kana, a sign, the Latin-1 letters it lacks
	for _, n in ipairs({ "\208\161\208\190\209\128\208\176", "Micha\197\130", "\206\177", "\227\130\173", "a\226\132\162", "\195\158or", "5\195\1512" }) do
		check.eq((KH2Sora.TagFont("ring", "full", 1, n)):gsub("%d+$", ""), (plain:gsub("%d+$", "")), n)
		check.eq(KH2Sora.TagFont("plate", "full", 1, n), KH2Sora.TagFont("plate", "full", 1), "the others can")
	end
end)
check.run("what is a wall: the map, props, doors, an empty car; nobody's body, no weapon, nothing of KH2's fights, no prop that cannot be seen", function()
	room(2); local p = players[2]
	-- Source leaves out every model unless the mask asks for creatures too (seen live 2026-12-24: names through a pile of crates)
	local function thing(class, is, o) local e = { GetClass = function() return class end, GetNoDraw = function() return false end, GetColor4Part = function() return 255, 255, 255, 255 end, GetParent = function() return nil end }
		for _, n in ipairs({ "IsPlayer", "IsNPC", "IsNextBot", "IsWeapon", "IsRagdoll", "IsVehicle" }) do e[n] = function() return n == is end end
		for k, v in pairs(o or {}) do e[k] = function() return v end end return e end
	local body = thing("prop_physics"); local mine, his, empty = thing("prop_vehicle_prisoner_pod", "IsVehicle"), thing("prop_vehicle_prisoner_pod", "IsVehicle", { GetParent = body }), thing("prop_vehicle_jeep", "IsVehicle")
	me.GetVehicle, p.GetVehicle = function() return mine end, function() return his end
	picture(30); check.eq(asked.mask, bit.bor(MASK_OPAQUE, CONTENTS_MONSTER))
	for _, c in ipairs({ "prop_physics", "prop_dynamic", "func_door", "gmod_button" }) do check.eq(asked.filter(thing(c)), true, c) end
	for c, is in pairs({ player = "IsPlayer", npc_citizen = "IsNPC", some_nextbot = "IsNextBot", weapon_smg1 = "IsWeapon", prop_ragdoll = "IsRagdoll", kh2sora_boss = "" }) do check.eq(asked.filter(thing(c, is)), false, c) end
	check.eq(asked.filter(empty), true, "nobody I look at sits in it"); check.eq(asked.filter(mine), false, "the seat I sit in"); check.eq(asked.filter(his), false, "his seat"); check.eq(asked.filter(body), false, "the car his seat belongs to")
	check.eq(asked.filter(thing("prop_physics", nil, { GetNoDraw = true })), false, "not drawn"); check.eq(asked.filter(thing("prop_physics", nil)), true)
	local glass = thing("prop_physics"); glass.GetColor4Part = function() return 255, 255, 255, 20 end; check.eq(asked.filter(glass), false, "next to invisible")
	me.GetVehicle, p.GetVehicle = nil, nil; picture(30); check.eq(asked.filter(his), true, "he got out"); check.eq(asked.filter(body), true)
end)
check.run("in a boss's arena the map is not drawn, so nothing of it is a wall", function()
	room(2); fight[me], fight[players[2]] = true, true
	wall = function() return true end; check.eq(picture(30), 0)
	KH2Sora.ArenaHides = function() return false end; local n = traces; check.eq(picture(30), 1); check.eq(traces, n, "not even asked"); KH2Sora.ArenaHides = nil; check.eq(picture(30), 0); wall = nil
end)
check.run("Twilight Town: its houses are no map to a trace of the engine's, and hide a name all the same: KH2's attack walls, else the body ground; the map and crates as ever", function()
	local G, set, meets = { GetClass = function() return "kh2sora_town" end }, nil, true
	KH2Sora.MapGround(G)
	KH2Sora.TownWalls = function() return true end
	KH2Sora.TownRay = function(s, a, b) set = s; check.eq(a, me.at); check.eq(b.z, 64, "his head"); if meets then return .5, "w", -1, 0, 0 end end
	room(2); check.eq(picture(30), 0, "behind a house"); check.eq(set, "attack"); check.eq(asked.filter(G), false, "the body ground, which has walls nobody sees, is not asked beside them"); check.eq(asked.town, nil, "our word is not the engine's")
	meets = false; check.eq(picture(30), 1, "nothing between"); traces = 0; picture(60); check.eq(traces <= 6, true, "one trace a look: " .. traces)
	wall = function() return true end; check.eq(picture(30), 0, "a crate, the map"); wall = nil
	meets, me.kh2sora_townplain = true, true; set = nil; check.eq(picture(30), 1, "he has no build and sees no house: the names of all on the plain floor and over it"); check.eq(set, nil)
	me.kh2sora_townplain = nil; players[2].kh2sora_townplain = true; check.eq(picture(30), 0, "the other one has none: my houses still hide him")
	KH2Sora.TownWalls = function() return nil end; solid = true; room(2); check.eq(picture(30), 0, "a build without those walls: the body ground"); solid = nil; check.eq(picture(30), 1)
	KH2Sora.TownWalls, KH2Sora.TownRay, KH2Sora.mapGround[1] = nil, nil, nil
	traces = 0; picture(30); check.eq(traces <= 3 and picture(), 1, "the town is gone: the one trace again")
end)
check.run("several areas: who stands in one that is not drawn here has no name, whatever the server says of his flags; back at once with him", function()
	local far = {}; KH2Sora.TownUnseen = function(e) return far[e] == true end
	room(3); check.eq(picture(5), 2); far[players[2]] = true; check.eq(picture(), 1, "at once"); players[2].dead, players[2].down = true, 5; check.eq(picture(), 1, "beaten there"); players[2].dead, players[2].down = nil, nil
	local n = traces; far[players[3]] = true; check.eq(picture(30), 0); check.eq(traces, n, "no wall is asked for"); far = {}; check.eq(picture(2), 2)
	KH2Sora.TownUnseen = nil; check.eq(picture(), 2, "one area")
end)
check.run("beaten: the tag is over the one who floats, or over his ragdoll", function()
	room(2); fight[me], fight[players[2]] = true, true
	local p, y = players[2], {}
	p.dead, p.down = true, 5
	local function foot() rec = {}; picture(20); rec = {}; paint(); local lo = -1e9; for _, r in ipairs(rec) do if r[1] == "p" then for i = 8, #r, 2 do lo = math.max(lo, r[i]) end end end; rec = nil; return lo end
	local function thingAt(z) return { GetPos = function() return Vector(200, 0, z) end } end
	p.GetRagdollEntity = function() return thingAt(100) end; y[1] = foot()
	KH2Sora.FloatOf = function(q) return q == p and { body = thingAt(300) } or nil end; y[2] = foot(); KH2Sora.FloatOf = nil
	check.near(y[1] - y[2], 200, 1); check.near(y[1], 540 - 147, 4)
end)

local FORMS = { false, "valor", "wisdom", "limit", "master", "final", "anti" }
local N = require("kh2sora.core.nametag")
local function tag(o) local t = { name = "Mirelo", share = 1, tone = "green", kind = "other", size = "full" }; for k, v in pairs(o) do t[k] = v end; t.text, t.field = N.colour(t.kind); if t.form == false then t.form = nil end return t end
check.run("every look, size, form and health: only convex clockwise shapes, inside its size, and nothing breaks", function()
	for _, l in ipairs(N.LOOKS) do for _, size in ipairs({ "full", "small" }) do for _, form in ipairs(FORMS) do
		for _, h in ipairs({ false, 0, .001, .03, .25, .5, .51, .76, .999, 1 }) do
			local t = tag({ size = size, form = form, share = h or nil, tone = "red", name = h == 0 and "M" or "Old Kettle" })
			if not h then t.share = nil end
			local what = l[1] .. " " .. size .. " " .. tostring(form) .. " " .. tostring(h)
			rec = {}
			KH2Sora.TagLooks[l[1]](t, 500, 400, 1, 1)
			local w, tall = KH2Sora.TagSize(l[1], t, 1)
			check.eq(#rec > 0, true, what)
			for _, p in ipairs(rec) do
				if p[1] == "p" and not p.glass then
					local n, area = (#p - 6) / 2, 0
					for i = 0, n - 1 do
						local a, b, c = 7 + i * 2, 7 + (i + 1) % n * 2, 7 + (i + 2) % n * 2
						check.eq((p[b] - p[a]) * (p[c + 1] - p[a + 1]) - (p[b + 1] - p[a + 1]) * (p[c] - p[a]) > -.02, true, what .. ": not convex")
						area = area + p[a] * p[b + 1] - p[b] * p[a + 1]
						check.eq(p[a] >= 500 - w / 2 - 12 and p[a] <= 500 + w / 2 + 12 and p[a + 1] >= 400 - tall - 3 and p[a + 1] <= 403, true, what .. ": outside " .. p[a] .. " " .. p[a + 1])
					end
					check.eq(area > 0, true, what .. ": wrong way round")
				elseif p[1] == "t" then check.eq(p[3] >= 400 - tall - 4 and p[3] + fontPx[p[5]][1] <= 408, true, what .. ": text outside " .. p[3]) end
			end
			for _, u in ipairs(rec.uv or {}) do check.eq(u >= -1e-6 and u <= 1 + 1e-6, true, what .. " uv") end
		end
	end end end
	rec = nil
end)
-- seen live, 2026-12-24: a black glass in the settings: it was painted from inside the list, whose clipping cut the painting off, too
check.run("the glass is never painted while the menu or a tag is being drawn, only before the picture", function()
	hooks["OnScreenSizeChanged/kh2sora_nametag"](); single, cv.kh2sora_nametag_look = true, "glass"
	local painted = 0; local push = render.PushRenderTarget; render.PushRenderTarget = function(...) painted = painted + 1; push(...) end
	KH2Sora.NameTagPreview(472, 278, 1250, 300); check.eq(painted, 0, "not from inside the menu"); pre(); check.eq(painted, 1); pre(); KH2Sora.NameTagPreview(472, 278, 1250, 300); check.eq(painted, 1, "once")
	rec = {}; KH2Sora.NameTagPreview(472, 278, 1250, 300); local n = 0; for _, p in ipairs(rec) do if p[1] == "p" and p[2] then n = n + 1 end end; check.eq(n > 0, true, "there it is")
	rec, single, render.PushRenderTarget = nil, false, push; cv.kh2sora_nametag_look = "plate"
end)
check.run("health is as long as it says: half a ring, half a pane", function()
	for _, h in ipairs({ .25, .5, .75 }) do
		rec = {}; KH2Sora.TagLooks.glass(tag({ share = h, tone = "yellow" }), 500, 400, 1, 1)
		local lo, hi = 1e9, -1e9
		for _, p in ipairs(rec) do if p[1] == "p" and p[2] then for i = 7, #p, 2 do lo = math.min(lo, p[i]); hi = math.max(hi, p[i]) end; break end end
		check.near((hi - lo) / ((KH2Sora.TagSize("glass", tag({ share = h }), 1)) - 11), .06 + .88 * h, .01)
	end
	rec = nil
end)
check.run("32 players, each look: hardly any garbage a picture", function()
	room(32); for i = 2, 32 do players[i].at.y = i * 15 - 300; players[i].form = i % 7 end
	for _, l in ipairs(N.LOOKS) do
		cv.kh2sora_nametag_look = l[1]; picture(20)
		local real = V.ToScreen; local p = { x = 0, y = 0, visible = true }; V.ToScreen = function(s) p.x, p.y = 960 + s.y, 540 - s.z; return p end -- (GMod's own table)
		jit.off(); local kb = require("lib.garbage")(function() now = now + 1 / 60; paint() end, 60); jit.on(); V.ToScreen = real -- (what the compiler itself takes is not ours)
		check.eq(KH2Sora.TagsShown(), 31); check.eq(kb < 2, true, l[1] .. ": " .. kb .. " KB")
	end
	cv.kh2sora_nametag_look = "plate"
end)
-- kept shapes (live, 2026-12-24: 31 names cost 0.7 to 1.9 ms a picture, most of it polygons read corner by corner)
local function withMeshes(f)
	local live, draws, frame, cur, at = 0, {}, 0, nil, nil
	local refuse = false
	_G.MATERIAL_TRIANGLES = 2
	V.SetUnpacked = function(s, x, y, z) s.x, s.y, s.z = x, y, z end
	_G.FrameNumber = function() return frame end
	_G.Mesh = function() if refuse then return nil end live = live + 1; return { v = {}, Destroy = function(s) check.eq(s.gone, nil, "freed twice"); s.gone = true; live = live - 1 end,
		Draw = function(s) check.eq(s.gone, nil, "drawn though freed"); draws[#draws + 1] = { s, at[1], at[2] } end } end
	_G.mesh = { Begin = function(o) cur = { o = o } end, Position = function(p) cur.p = { p.x, p.y } end, TexCoord = function(_, u, v) cur.p[3], cur.p[4] = u, v end, Color = function(r, g, b, a) cur.p[5], cur.p[6], cur.p[7], cur.p[8] = r, g, b, a end,
		AdvanceVertex = function() local v = cur.o.v; v[#v + 1] = cur.p end, End = nop }
	_G.Matrix = function() local m = {}; m.SetField = function(_, r, _, v) m[r] = v end; return m end
	cam.PushModelMatrix, cam.PopModelMatrix = function(m) at = { m[1], m[2] } end, function() at = nil end
	render.SetMaterial = nop
	f({ frame = function() frame = frame + 1 end, live = function() return live end, draws = function() local d = draws; draws = {}; return d end, refuse = function(v) refuse = v end })
	_G.Mesh, _G.mesh = nil, nil
end
local function area(p, i, j, k) return math.abs((p[j] - p[i]) * (p[k + 1] - p[i + 1]) - (p[j + 1] - p[i + 1]) * (p[k] - p[i])) / 2 end
check.run("kept shapes: the same as the polygons, colour by colour, in every look, size, form and health", function()
	withMeshes(function(m)
		for _, l in ipairs(N.LOOKS) do for _, size in ipairs({ "full", "small" }) do for _, form in ipairs(FORMS) do for _, h in ipairs({ 0, .3, .8, 1 }) do
			local t, what = tag({ size = size, form = form, share = h, tone = "yellow" }), l[1] .. " " .. size .. " " .. tostring(form) .. " " .. h
			local pen, was, is = KH2Sora.TagLooks[l[1]], {}, {}
			m.frame(); m.draws(); rec = {}; pen(t, 500, 400, 1, 1); local words = 0
			check.eq(#m.draws(), 0, what .. ": the first picture is polygons")
			for _, p in ipairs(rec) do
				if p[1] == "t" then words = words + 1
				elseif not p.glass then
					local c = table.concat({ math.floor(p[3]), math.floor(p[4]), math.floor(p[5]), math.floor(p[6]) }, " ")
					local s = was[c] or { 0, 1e9, -1e9, 1e9, -1e9 }; was[c] = s
					for i = 9, #p - 3, 2 do s[1] = s[1] + area(p, 7, i, i + 2) end
					for i = 7, #p, 2 do s[2], s[3], s[4], s[5] = math.min(s[2], p[i]), math.max(s[3], p[i]), math.min(s[4], p[i + 1]), math.max(s[5], p[i + 1]) end
				end
			end
			m.frame(); rec = {}; pen(t, 500, 400, 1, 1)
			local w2 = 0; for _, p in ipairs(rec) do if p[1] == "t" then w2 = w2 + 1 else check.eq(p.glass, true, what .. ": a polygon still") end end
			check.eq(w2, words, what)
			for _, d in ipairs(m.draws()) do local v = d[1].v; for i = 1, #v, 3 do
				local c = table.concat({ v[i][5], v[i][6], v[i][7], v[i][8] }, " ")
				local s = is[c] or { 0, 1e9, -1e9, 1e9, -1e9 }; is[c] = s
				local f = { v[i][1] + d[2], v[i][2] + d[3], v[i + 1][1] + d[2], v[i + 1][2] + d[3], v[i + 2][1] + d[2], v[i + 2][2] + d[3] }
				s[1] = s[1] + area(f, 1, 3, 5)
				for k = 1, 5, 2 do s[2], s[3], s[4], s[5] = math.min(s[2], f[k]), math.max(s[3], f[k]), math.min(s[4], f[k + 1]), math.max(s[5], f[k + 1]) end
			end end
			local n = 0
			for c, s in pairs(was) do n = n + 1; check.eq(is[c] ~= nil, true, what .. ": no " .. c); for i = 1, 5 do check.near(is[c][i], s[i], 1e-3, what .. " " .. c .. " " .. i) end end
			for _ in pairs(is) do n = n - 1 end
			check.eq(n, 0, what); KH2Sora.TagDrop(t); check.eq(m.live(), 0)
		end end end end
		rec = nil
	end)
end)
check.run("kept shapes: made anew only when something changes, three a picture at most, gone with him, with the screen, and at a fade", function()
	withMeshes(function(m)
		room(32); for i = 2, 32 do players[i].at.y = i * 15 - 300 end
		local function pic() m.frame(); m.draws(); picture(); return #m.draws() end
		for _ = 1, 30 do pic() end
		check.eq(pic(), 31, "one mesh a tag"); check.eq(m.live(), 31)
		hooks["OnScreenSizeChanged/kh2sora_nametag"](); check.eq(m.live(), 0); check.eq(pic(), 3); check.eq(pic(), 6)
		for _ = 1, 12 do pic() end
		players[5].hp = 40; check.eq(pic(), 30, "his health moves: polygons"); check.eq(m.live(), 30); check.eq(pic(), 31); check.eq(m.live(), 31)
		players[5].hp = 38; check.eq(pic(), 30, "less health, the same colour"); check.eq(pic(), 31); players[5].form = 5; check.eq(pic(), 30, "a Drive"); check.eq(pic(), 31)
		hooks["EntityRemoved/kh2sora_nametag"](players[32], true); check.eq(m.live(), 31, "a full update: he is still there")
		hooks["EntityRemoved/kh2sora_nametag"](players[32]); players[32] = nil; check.eq(m.live(), 30)
		cv.kh2sora_nametag_look = "glass"; for _ = 1, 14 do pic() end; check.eq(m.live(), 90, "white, glass, no form: lenses and panes; none of the plates left") -- (31 -> 30 tags)
		-- a player who is a new object after a full update: the old one's meshes go too (nobody says so: they are no longer drawn)
		local old = players[7]; hooks["EntityRemoved/kh2sora_nametag"](old, true); players[7] = ply(7, 5, 7 * 15 - 300)
		for _ = 1, 25 do pic() end; check.eq(m.live(), 93, "his new ones beside the old")
		for _ = 1, 700 do pic() end; check.eq(m.live(), 90, "only his new ones")
		-- alt-tab in real fullscreen: the painted glass may be lost at the same screen size
		local painted = 0; local push = render.PushRenderTarget; render.PushRenderTarget = function(...) painted = painted + 1; push(...) end
		pic(); pic(); painted = 0; focus = false; pic(); focus = true; pic(); check.eq(painted, 1, "back in the game: painted at once")
		check.eq(m.live(), 90, "what hangs on it stays"); painted = 0; for _ = 1, 60 do pic() end; check.eq(painted >= 2 and painted <= 4, true, "seen: a few times a second, " .. painted)
		cv.kh2sora_nametag_look = "ring"; pic(); pic(); painted = 0; for _ = 1, 60 do pic() end; check.eq(painted, 0, "not seen: never"); cv.kh2sora_nametag_look = "glass"; for _ = 1, 14 do pic() end; render.PushRenderTarget = push
		-- away while no tag is drawn (a boss's scene, switched off), or while the game draws and thinks nothing at all
		push = render.PushRenderTarget; render.PushRenderTarget = function(...) painted = painted + 1; push(...) end; painted = 0
		cv.kh2sora_nametags = "0"; pic(); pic(); painted = 0; focus = false; pic(); focus = true; pic(); check.eq(painted, 0); cv.kh2sora_nametags = "1"; pic(); pic(); check.eq(painted, 1, "away with the tags off")
		render.PushRenderTarget = push
		cv.kh2sora_nametag_look = "plate"; for _ = 1, 14 do pic() end; check.eq(m.live(), 30)
		cv.kh2sora_test_hudpoly = "1"; check.eq(KH2Sora.TagsShown(), 30)
		cv.kh2sora_test_hudpoly = nil
		wall = function() return true end; for _ = 1, 13 do pic() end; check.eq(pic() < 30, true, "behind a wall"); wall = nil
		hooks["ShutDown/kh2sora_nametag"](); check.eq(m.live(), 0)
		-- a GMod that gives no more meshes: polygons, and nothing breaks
		for _ = 1, 30 do pic() end; m.refuse(true); players[3].hp = 10; pic(); pic(); rec = {}; pic(); local n = 0; for _, p in ipairs(rec) do if p[1] == "p" then n = n + 1 end end; rec = nil
		check.eq(n > 30 * 5, true, "all as polygons")
	end)
end)
check.run("the plate stands right over normal Sora's head; when a form begins it slides up to make room for its name, and down again; no other look moves", function()
	room(2); local p = players[2]; cv.kh2sora_nametag_look = "plate"
	local function foot() -- the lowest edge of the plate itself (its dark rim: the first shape)
		rec = {}; paint(); local lo = -1e9
		for _, r in ipairs(rec) do if r[1] == "p" and lo == -1e9 then for i = 8, #r, 2 do lo = math.max(lo, r[i]) end end end
		rec = nil; return lo
	end
	local function head(form) return 540 - (N.top(form) + 7) end
	picture(20); check.near(foot(), head("base"), 1, "no room under it")
	p.form = 5; now = now + 1 / 60; local a = foot(); check.eq(a < head("final") + 1 and a > head("final") - 8, true, "no jump in the first picture: " .. a)
	local last = a; for _ = 1, 20 do now = now + 1 / 60; local f = foot(); check.eq(f <= last + 1e-6 and last - f < 8, true, "it slides"); last = f end
	check.near(last, head("final") - 22, 1, "room for the form's name")
	p.form = 0; for _ = 1, 30 do now = now + 1 / 60; last = foot() end; check.near(last, head("base"), 1, "and back")
	p.form = 5; players = { me }; picture(3); hooks["EntityRemoved/kh2sora_nametag"](p); players = { me, p }; picture(12); check.near(foot(), head("final") - 22, 1, "one who comes in a form")
	for _, l in ipairs(N.LOOKS) do
		local _, base = KH2Sora.TagSize(l[1], tag({ form = "base" }), 1); local _, none = KH2Sora.TagSize(l[1], tag({}), 1)
		check.eq(base, l[1] == "glass" and none + 18 or none, l[1] .. ": normal Sora has no line of a form (the glass its sign)")
	end
end)
check.run("the menu's picture: alone too, at its place, in every look", function()
	single = true
	for _, l in ipairs(N.LOOKS) do
		cv.kh2sora_nametag_look = l[1]; rec = {}; check.eq(KH2Sora.NameTagPreview(472, 278, 1250, 300), true)
		for _, p in ipairs(rec) do if p[1] == "p" and not p.glass then for i = 7, #p, 2 do check.eq(p[i] >= 1250 and p[i] <= 1722 and p[i + 1] >= 300 and p[i + 1] <= 578, true, l[1] .. " " .. p[i] .. " " .. p[i + 1]) end end end
	end
	rec, single = nil, false; cv.kh2sora_nametag_look = "plate"
end)
local shot = os.getenv("KH2SORA_TAGSHOT")
if shot then
	rec = {}
	local x = 0
	for r, l in ipairs(N.LOOKS) do
		local y = r * 230 - 90
		for i, t in ipairs({ tag({ name = "Taxxo", kind = "fight", share = .72, roxas = true }), tag({ kind = "fight", form = "final" }), tag({ name = "Old Kettle", share = .38, tone = "yellow", form = "valor" }),
			tag({ name = "Taxxo", kind = "duel", share = .7, form = "wisdom" }), tag({ name = "Pim", share = .2, tone = "red", form = "master" }), tag({ name = "Limit", form = "limit" }), tag({ name = "Anti", form = "anti" }) }) do KH2Sora.TagLooks[l[1]](t, i * 265 - 130, y, 1, 1) end
		for i, t in ipairs({ tag({ name = "Old Kettle", kind = "fight", share = .8, size = "small" }), tag({ name = "Taxxo", kind = "fight", share = .18, tone = "red", size = "small" }), tag({ name = "Mirelo", size = "small", share = .45, tone = "yellow" }), tag({ kind = "duel", name = "Juniper", size = "small" }) }) do
			KH2Sora.TagLooks[l[1]](t, i * 265 - 130, y + 75, 1, 1) end
	end
	local f = assert(io.open(shot, "wb"))
	for _, p in ipairs(rec) do if not p.glass then
		if p[1] == "t" then f:write("t\t", p[2], "\t", p[3], "\t", p[4], "\t", fontPx[p[5]][3], "\t", fontPx[p[5]][1], "\t", table.concat({ p[6], p[7], p[8], p[9] }, "\t"), "\n")
		else f:write("p\t", tostring(p[2]), "\t", table.concat(p, "\t", 3), "\n") end
	end end
	f:close()
end
check.run("on the skateboard his name goes up with a trick, not in one picture, and comes down again", function()
	room(2); cv.kh2sora_nametags = "1"; picture(20)
	local ride, zs = nil, {}
	local ts = V.ToScreen
	V.ToScreen = function(s) zs[#zs + 1] = s.z return ts(s) end
	KH2Sora.BoardMode = function(p) return p == players[2] and ride or nil end
	picture(1); local low = zs[#zs]
	ride = "board_roll"; picture(30); check.near(zs[#zs], low, 1e-6)
	ride = "board_grab"; picture(1); local first = zs[#zs]; picture(60); check.near(zs[#zs], low + N.board("board_grab"), 1e-6); check.eq(first > low and first < low + 10, true)
	ride = nil; picture(60); check.near(zs[#zs], low, 1e-6)
	V.ToScreen, KH2Sora.BoardMode = ts, nil
end)
