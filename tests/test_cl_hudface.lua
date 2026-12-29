-- cl_hud.lua's portrait vs the HP gauge (player report, 2026-12-21: Sora's picture was drawn UNDER the HP bar). KH2 draws
-- the frame group (disc + rim) first, then the HP gauge (black back, ghost, green, cap), then the face over all of them
-- (EXE: the frame element at +0x1D40 is made first, EXE the gauge pieces, then the face element at
-- +0x50, EXE; elements of one priority draw in the order they were made, EXE). The face is a plain sprite,
-- not cut to a circle: Sora's hair lies over the ring (PUBLIC khwiki HP_Gauge_KHII.png). Made-up groups, real ids.
local check = require("lib.check")
local Stub = require("lib.hud_stub")

local FACE, ROXAS, GAUGE = "kh2sora/hud/face", "kh2sora/hud/face_roxas", "kh2sora/hud/gauge"

-- the frame groups with 8 parts each, as DATA sg 117 (disc x 4, rim x 4)
local function frame8(T, ag)
	Stub.add_ag(T, ag, { rect = { -37, -37, 0, 0 } })
	local q = T.seqs.gauge
	local sg = q.sgroups[q.anims[q.agroups[ag][1]][2]]
	for i = 1, 7 do q.parts[#q.parts + 1] = { -37 + i, -37, i, 0, q.parts[sg[1]][5] } end
	sg[2] = 8
end

local function rig(o)
	o = o or {}
	local S = Stub.new({ nomesh = true, made = o.made, groups = { { 122, {} }, { 125, {} }, { 126, {} }, { 127, {} } }, edit = function(T)
		frame8(T, 137); frame8(T, 132)
		if o.roxas then T.sheets.face_roxas = { mat = ROXAS, w = 8, h = 8, tw = 8, th = 8, scale = 1, src = "GUESS made-up fixture" } end
	end })
	if o.roxas then S.K.CharacterOf = function() return "roxas" end end
	S.think()
	-- the paint's polygons as a string of letters: g = gauge sheet, f = a face
	function S.order()
		local t = {}
		for _, p in ipairs(S.polys) do t[#t + 1] = (p.mat == FACE or p.mat == ROXAS) and "f" or p.mat == GAUGE and "g" or "?" end
		return table.concat(t)
	end
	return S
end

-- every gauge polygon before the face, the face last (and some gauge before it: frame + bar)
local function faceOnTop(S, mat, what)
	S.paint()
	local s = S.order()
	check.eq(s:find("^g+f+$") ~= nil, true, what .. ": frame + gauge, then the face on top: " .. s)
	local n = 0
	for _, p in ipairs(S.polys) do if p.mat == mat then n = n + 1 end end
	check.eq(n > 0, true, what .. ": the face is " .. mat)
end

check.run("test_hudface_over_gauge", function()
	local S = rig()
	S.me.hp, S.me.max = 100, 100
	for _ = 1, 5 do S.paint() end
	faceOnTop(S, FACE, "full HP")
	S.me.hp = 60; S.paint(); faceOnTop(S, FACE, "a hit (the ghost)")
end)

check.run("test_hudface_low_hp", function()
	local S = rig()
	S.me.hp, S.me.max = 20, 100
	for _ = 1, 5 do S.paint() end
	check.eq(S.seen("HUD low on"), 1, "low HP"); faceOnTop(S, FACE, "low HP (frame ag 132)")
end)

check.run("test_hudface_roxas", function()
	local S = rig({ roxas = true })
	for _ = 1, 3 do S.paint() end
	faceOnTop(S, ROXAS, "Roxas")
end)

check.run("test_hudface_zero_hp", function() -- no gauge at all: the frame and the face still draw
	local S = rig()
	S.me.hp, S.me.max = 0, 0
	S.paint()
	check.eq(S.order():find("^g+f+$") ~= nil, true, S.order())
end)

-- size and place fitted to the user's vanilla screenshot (2026-12-21): 62 units, centre 16.5 units above the orb; the hair
-- reaches over the ring's inner edge (37) at the top, the picture stays inside the ring (45) at the sides
check.run("test_hudface_not_cut", function() -- (the shop portrait: a build without KH2's own face)
	local S = rig({ made = true })
	S.paint()
	local HudData, HudLayout = require("kh2sora.core.huddata"), require("kh2sora.core.hudlayout")
	local L = HudLayout.frame(1920, 1080)
	local ax, ay = HudData.anchor(S.bake, "orb")
	local ox, oy = HudLayout.px(L, ax, ay, "right")
	local u = L.unit
	local x0, y0, x1, y1 = S.box(function(p) return p.mat == FACE end)
	check.near((y1 - y0) / u, 62, 1e-6, "tall"); check.near((x1 - x0) / L.ux, 62, 1e-6, "wide")
	check.near(((y0 + y1) / 2 - oy) / u, -16.5, 1e-6, "centre above the orb")
	check.near(((x0 + x1) / 2 - ox) / L.ux, 0, 1e-6, "centred across")
	check.eq((oy - y0) / u > 37, true, "the hair over the ring's inner edge"); check.eq((x1 - ox) / L.ux < 45, true, "inside the ring at the sides")
end)

-- KH2's own HP-gauge face (the actor's 'face' SEQD + picture, builder pieces.ACTOR_FACE): drawn from its sequence at the orb, by
-- state (EXE): ag 3 normal, ag 0 low HP, ag 1 once on a hit then back. Made-up rows, one part each
-- with its own rect so the box tells which group drew.
local FACE_RECT = { [0] = { -10, -12, 10, 8 }, [1] = { -11, -13, 11, 9 }, [2] = { -12, -14, 12, 10 }, [3] = { -36, -50, 39, 44 } }
local function addFaceSeq(T, name)
	local C = 0x80808080
	local q = { sheet = name, sprites = {}, parts = {}, sgroups = {}, anims = {}, agroups = {} }
	for g = 0, 3 do
		local r = FACE_RECT[g]
		q.sprites[g] = { 0, 0, 8, 8, 0, 0, C, C, C, C }
		q.parts[g] = { r[1], r[2], r[3], r[4], g }
		q.sgroups[g] = { g, 1 }
		q.anims[g] = { 0x31, g, 0, g == 1 and 10 or 59, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1,
			0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, C, C }
		q.agroups[g] = { g, 1, g == 1 and 1 or 0, 0, 0, 0, 0, 0, 0, 0, 0 }
	end
	T.seqs[name] = q
	T.sheets[name] = { mat = "kh2sora/hud/" .. name, w = 32, h = 32, tw = 32, th = 32, ps2w = 8, ps2h = 8, scale = 4, src = "GUESS made-up fixture" }
end

local function actorRig(o)
	o = o or {}
	local S = Stub.new({ nomesh = true, groups = { { 122, {} }, { 125, {} }, { 126, {} }, { 127, {} } }, edit = function(T)
		frame8(T, 137); frame8(T, 132)
		addFaceSeq(T, "face")
		if o.roxas then addFaceSeq(T, "face_roxas") end
	end })
	if o.roxas then S.K.CharacterOf = function() return "roxas" end end
	S.me.hp, S.me.max = 100, 100
	S.think()
	local HudData, HudLayout = require("kh2sora.core.huddata"), require("kh2sora.core.hudlayout")
	local L = HudLayout.frame(1920, 1080)
	local ax, ay = HudData.anchor(S.bake, "orb")
	S.ox, S.oy = HudLayout.px(L, ax, ay, "right")
	S.u, S.ux = L.unit, L.ux
	function S.order()
		local t = {}
		for _, p in ipairs(S.polys) do t[#t + 1] = (p.mat == FACE or p.mat == ROXAS) and "f" or p.mat == GAUGE and "g" or "?" end
		return table.concat(t)
	end
	-- which face group drew (by its box), nil = none / unknown
	function S.faceAg(mat)
		local x0, y0, x1, y1 = S.box(function(p) return p.mat == (mat or FACE) end)
		if x0 == math.huge then return nil end
		for g, r in pairs(FACE_RECT) do
			if math.abs((x0 - S.ox) / S.ux - r[1]) < 1e-6 and math.abs((y0 - S.oy) / S.u - r[2]) < 1e-6
				and math.abs((x1 - S.ox) / S.ux - r[3]) < 1e-6 and math.abs((y1 - S.oy) / S.u - r[4]) < 1e-6 then return g end
		end
		return "box " .. (x0 - S.ox) / S.ux .. " " .. (y0 - S.oy) / S.u .. " " .. (x1 - S.ox) / S.ux .. " " .. (y1 - S.oy) / S.u
	end
	return S
end

check.run("test_hudface_actor_normal", function()
	local S = actorRig()
	for _ = 1, 5 do S.paint() end
	check.eq(S.faceAg(), 3, "ag 3 at the orb, its part rect in units (DATA: the anchor is the orb)")
	check.eq(S.order():find("^g+f+$") ~= nil, true, "over the gauge: " .. S.order())
end)

check.run("test_hudface_actor_low", function()
	local S = actorRig()
	S.me.hp = 20
	for _ = 1, 30 do S.paint() end -- the hit's group first, then low
	check.eq(S.faceAg(), 0, "low HP: ag 0")
	S.me.hp = 100; for _ = 1, 3 do S.paint() end
	check.eq(S.faceAg(), 3, "healed: ag 3")
end)

check.run("test_hudface_actor_hit", function()
	local S = actorRig()
	for _ = 1, 3 do S.paint() end
	S.me.hp = 80; S.paint()
	check.eq(S.faceAg(), 1, "a hit: ag 1")
	for _ = 1, 5 do S.paint() end
	check.eq(S.faceAg(), 1, "still the hit (11 frames)")
	for _ = 1, 10 do S.paint() end
	check.eq(S.faceAg(), 3, "then back to normal")
	S.me.hp = 90; S.paint(); check.eq(S.faceAg(), 3, "a heal is no hit")
end)

check.run("test_hudface_actor_roxas", function()
	local S = actorRig({ roxas = true })
	for _ = 1, 3 do S.paint() end
	check.eq(S.faceAg(ROXAS), 3, "his own face sequence"); check.eq(S.faceAg(FACE), nil, "not Sora's")
end)

-- review fix round 1, minor 3: a state change during the hurt face cuts it short (EXE sets the
-- state's group at once)
check.run("test_hudface_actor_state_cuts_hurt", function()
	local S = actorRig()
	S.me.hp = 20; for _ = 1, 30 do S.paint() end
	check.eq(S.faceAg(), 0, "low")
	S.me.hp = 18; S.paint(); check.eq(S.faceAg(), 1, "a hit while low: ag 1")
	S.me.hp = 100; S.paint(); check.eq(S.faceAg(), 3, "healed during the hurt face: normal at once")
end)

-- minor 5: Sora's own face sequence, Roxas only a shop portrait: the hurt state must still end while his shop picture shows
check.run("test_hudface_hurt_ends_without_a_sequence", function()
	local S = Stub.new({ nomesh = true, made = true, groups = { { 122, {} }, { 125, {} }, { 126, {} }, { 127, {} } }, edit = function(T)
		frame8(T, 137); frame8(T, 132)
		addFaceSeq(T, "face")
		T.sheets.face_roxas = { mat = ROXAS, w = 8, h = 8, tw = 8, th = 8, scale = 1, src = "GUESS made-up fixture" }
	end })
	local who = "roxas"
	S.K.CharacterOf = function() return who end
	S.me.hp, S.me.max = 100, 100
	S.think()
	for _ = 1, 3 do S.paint() end
	S.me.hp = 80; S.paint()
	check.eq(S.K.HudFaceAg(), 3, "no sequence to play: the hurt state ends at once (not stuck)")
	for _ = 1, 70 do S.paint() end
	check.eq(S.K.HudFaceAg(), 3)
	who = "sora"; S.paint(); check.eq(S.K.HudFaceAg(), 3, "back to Sora: his normal face")
end)

-- live look 2026-12-22: beaten by a boss, his face looked calm (KH2: PUBLIC DC 91.5, 232.4, 380.7 s: red, his eyes shut, to the white)
check.run("test_hudface_beaten", function()
	local S = actorRig()
	for _ = 1, 3 do S.paint() end
	local down = 0
	S.K.DownT0 = function() return down end
	S.me.hp, down = 1, 100
	S.paint(); check.eq(S.faceAg(), 2, "at once: ag 2 (KO), not the hit's")
	for _ = 1, 200 do S.paint() end
	check.eq(S.faceAg(), 2, "all through")
	down, S.me.hp = 0, 100; S.paint(); S.paint(); check.eq(S.faceAg(), 3)
end)

-- D-HUD-64: in a Drive form his portrait wears that form's clothes (EXE: the leader's body is another one, its own
-- 'face' is read), in the same picture as the plate's burst, into the form and back (PUBLIC SN 54.6 s, 81.4 s)
local VALOR_ID, LIMIT_ID, FINAL_ID = 1, 3, 5
local function formRig(o)
	o = o or {}
	local S = Stub.new({ nomesh = true, made = o.made, groups = { { 122, {} }, { 125, {} }, { 126, {} }, { 127, {} } }, edit = function(T)
		frame8(T, 137); frame8(T, 132)
		addFaceSeq(T, "face")
		for _, n in ipairs({ "valor", "limit" }) do addFaceSeq(T, "face_" .. n) end
		if o.roxas then addFaceSeq(T, "face_roxas") end
	end, badmat = o.badmat })
	if o.roxas then S.K.CharacterOf = function() return "roxas" end end
	S.me.hp, S.me.max, S.me.left, S.me.total, S.me.form = 100, 100, 0, 0, 0
	function S.me:GetKS_form() return self.form end
	S.think()
	-- the face drawn now, and how many of them
	function S.who()
		local t = {}
		for _, p in ipairs(S.polys) do
			local n = p.mat:match("hud/face(.*)$")
			if n then t[#t + 1] = n == "" and "sora" or n:sub(2) end
		end
		return table.concat(t, ",")
	end
	return S
end

check.run("test_hudface_form", function()
	local S = formRig()
	for _ = 1, 3 do S.paint() end
	check.eq(S.who(), "sora")
	S.me.form = VALOR_ID; S.paint(); check.eq(S.who(), "sora", "the step is ahead of the gauge: not before the plate changes")
	S.me.left, S.me.total = 1800, 1800; S.paint(); check.eq(S.who(), "valor", "with the plate, in the same picture")
	S.me.hp = 80; S.paint(); check.eq(S.who(), "valor"); check.eq(S.K.HudFaceAg(), 1, "hurt, in its clothes")
	for _ = 1, 20 do S.paint() end
	S.me.hp = 20; for _ = 1, 30 do S.paint() end
	check.eq(S.who(), "valor"); check.eq(S.K.HudFaceAg(), 0, "low HP")
	S.me.form = 0; S.paint(); check.eq(S.who(), "valor", "the Revert: until the plate changes back")
	S.me.left, S.me.total = 0, 0; S.paint(); check.eq(S.who(), "sora"); check.eq(S.K.HudFaceAg(), 0, "the state stays")
	S.me.form, S.me.left, S.me.total = LIMIT_ID, 900, 900; S.paint(); check.eq(S.who(), "limit")
end)

check.run("test_hudface_form_cuts_the_hurt_face", function() -- EXE makes the new face in the state's group
	local S = formRig()
	for _ = 1, 3 do S.paint() end
	S.me.hp = 80; S.paint(); check.eq(S.K.HudFaceAg(), 1)
	S.me.form, S.me.left, S.me.total = VALOR_ID, 1800, 1800; S.paint(); check.eq(S.K.HudFaceAg(), 3)
end)

check.run("test_hudface_form_without_a_picture", function() -- an older bake, or that form's file is missing: Sora's stays
	local S = formRig({ made = true })
	S.me.form, S.me.left, S.me.total = FINAL_ID, 1800, 1800
	for _ = 1, 3 do S.paint() end
	check.eq(S.who(), "sora")
end)

check.run("test_hudface_form_roxas", function() -- he has no forms in KH2: his own face, whatever he wears
	local S = formRig({ roxas = true })
	S.me.form, S.me.left, S.me.total = VALOR_ID, 1800, 1800
	for _ = 1, 3 do S.paint() end
	check.eq(S.who(), "roxas")
end)

-- Data Axel plan Task 10, fix round 1: the burning floor takes HP without a hit (FOOTAGE: no red portrait). NetworkVar Burnt.x on the player = the health it has
-- taken, 0 .. 4095 and round again (sv_boss.lua), in the same snapshot as his health
check.run("the burning floor's losses are no hit for the face, at any frame rate; a real hit on it is; low HP has its own face", function()
	for _, per in ipairs({ 1, 3, 20 }) do -- HP points of the floor between two pictures
		local S = actorRig()
		local x = 4090 -- (over the end in between)
		function S.me:GetBurnt() return { x = x, y = 0, z = 0 } end
		S.me.hp, S.me.max = 600, 600
		for _ = 1, 3 do S.paint() end
		local function burn() S.me.hp, x = S.me.hp - 5 * per, (x + 5 * per) % 4096; S.paint() end
		for _ = 1, 3 do burn(); check.eq(S.faceAg(), 3, per .. " at once") end
		S.me.hp = S.me.hp - 1; S.paint(); check.eq(S.faceAg(), 1, "the smallest hit")
		for _ = 1, 15 do S.paint() end
		check.eq(S.faceAg(), 3); S.me.hp = S.me.hp - 1; burn(); check.eq(S.faceAg(), 1, "a hit and the floor in one picture")
		for _ = 1, 15 do S.paint() end
		S.me.hp = 100; for _ = 1, 30 do S.paint() end
		check.eq(S.faceAg(), 0, "low HP"); S.me.hp, x = 95, (x + 5) % 4096; S.paint(); check.eq(S.faceAg(), 0, "and it stays so on the floor")
		S.me.hp = 90; S.paint(); check.eq(S.faceAg(), 1, "a hit at low HP")
	end
end)
-- the world costumes' own portraits (costumes plan Task 7): gen/costume/<key>.lua, read when the costume changes
local function costumeRig(o)
	o = o or {}
	local S = formRig()
	local reads, base, files = {}, S.K.GenLoad.read, {}
	local function file(key, names)
		local t = { v = 1, key = key, sheets = {}, seqs = {} }
		for _, n in ipairs(names) do addFaceSeq(t, n); t.sheets[n].mat = "kh2sora/hud/face_" .. key .. (n == "face" and "" or n:sub(5)) end
		files["kh2sora/gen/costume/" .. key .. ".lua"] = t
		return t
	end
	file("wi", { "face", "face_valor" }); file("nm", { "face" })
	S.K.GenLoad.read = function(g, rel, op) if not rel:find("/costume/") then return base(g, rel, op) end; reads[#reads + 1] = rel; check.eq(op.mine, true, "this PC's own"); return files[rel] end
	S.wear = "none"
	S.K.CostumeOf = function() return S.wear end
	S.file, S.reads = file, reads
	function S.go(n) for _ = 1, n or 1 do S.think(); S.paint() end end
	return S
end
check.run("test_hudface_costume", function()
	local S = costumeRig()
	S.go(3); check.eq(S.who(), "sora"); check.eq(#S.reads, 0)
	S.wear = "wi"; S.go(); check.eq(S.who(), "wi"); S.go(5); check.eq(#S.reads, 1, "read once")
	S.me.hp = 80; S.go(); check.eq(S.who(), "wi"); check.eq(S.K.HudFaceAg(), 1, "hurt"); S.go(20); S.me.hp = 20; S.go(30); check.eq(S.who(), "wi"); check.eq(S.K.HudFaceAg(), 0, "low")
	S.me.form, S.me.left, S.me.total = VALOR_ID, 900, 900; S.go(); check.eq(S.who(), "wi_valor"); check.eq(S.K.HudFaceAg(), 0, "the state stays")
	S.me.form = LIMIT_ID; S.go(); check.eq(S.who(), "limit", "a form his costume has no picture of: today's")
	S.me.form, S.me.left, S.me.total = 0, 0, 0; S.wear = "nm"; S.go(); check.eq(S.who(), "nm"); check.eq(S.K.HudFaceAg(), 0)
	S.wear = "none"; S.go(); check.eq(S.who(), "sora"); check.eq(#S.reads, 2)
	S.wear = "wi"; S.go(); S.K.DownT0 = function() return 100 end; S.go(3); check.eq(S.who(), "wi"); check.eq(S.K.HudFaceAg(), 2, "beaten")
end)
check.run("test_hudface_costume_one_picture_a_frame", function()
	local S = costumeRig()
	S.file("tr", { "face", "face_valor", "face_wisdom", "face_limit", "face_master", "face_final", "face_anti" })
	local was, got = Material, {}
	_G.Material = function(n, ...) if n:find("face_tr") then got[#got + 1] = n:match("face_tr(.*)$") end return was(n, ...) end
	S.me.form, S.me.left, S.me.total = VALOR_ID, 900, 900; S.go(3)
	S.wear = "tr"; S.think(); check.eq(#got, 1, "a picture takes some ms to read"); check.eq(got[1], "_valor", "the one on the screen first")
	S.paint(); check.eq(S.who(), "tr_valor")
	for n = 2, 7 do S.go(); check.eq(#got, n) end
	S.go(5); check.eq(#got, 7, "each once")
	S.wear = "nm"; S.go(); S.wear = "tr"; S.go(); S.wear = "none"; local n = #got; S.go(9); check.eq(#got, n, "taken off meanwhile: no more"); check.eq(S.who(), "valor")
	_G.Material = was
end)
check.run("test_hudface_costume_missing_or_damaged", function()
	local S = costumeRig()
	S.wear = "tr"; S.go(5); check.eq(S.who(), "sora", "a build without them"); check.eq(#S.reads, 1); check.eq(S.seen("portraits"), 1, "said once")
	local t = S.file("xm", { "face", "face_valor" }); t.seqs.face.agroups = {}
	S.wear = "xm"; S.go(3); check.eq(S.who(), "sora", "damaged: only that one"); S.me.form, S.me.left, S.me.total = VALOR_ID, 900, 900; S.go(); check.eq(S.who(), "xm_valor")
	t = S.file("nm", { "face" }); t.v = 2; S.wear = "nm"; S.go(2); check.eq(S.who(), "valor")
end)
check.run("test_hudface_costume_roxas_and_own_pictures", function()
	local S = costumeRig(); S.wear = "wi"; S.go(2)
	local asked; S.K.OwnFace = function(who, state) asked = who .. " " .. state; return { mat = { n = "own" }, sheet = { scale = 1, tw = 8, th = 8 }, poly = { { x = 0, y = 0, u = 0, v = 0 }, { x = 8, y = 0, u = 8, v = 0 }, { x = 8, y = 8, u = 8, v = 8 } } } end
	S.go(); check.eq(S.who(), "", "the player's own picture wins"); check.eq(asked, "sora normal"); S.K.OwnFace = nil
	S.go(); check.eq(S.who(), "wi")
end)
