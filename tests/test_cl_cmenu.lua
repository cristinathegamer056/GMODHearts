-- cl_hud.lua (its menu part, the HP gauge) + cl_cmenu.lua under small GMod stubs (no game), on the made-up fixture bake:
-- when the command menu is on, what a press does (stage 1 pick path), what closes the Drive page, the low HP sound, and
-- that still gauges / menus draw without making tables. KH2SORA_HUD_GEN=<gen/hud.lua>: on a real local build.
local check = require("lib.check")
local garbage = require("lib.garbage")
local FAKE = os.getenv("KH2SORA_HUD_GEN") or "tests/fixtures/hud_fake.lua" -- a real local build: its own ids and frames

local now, frame = 100, 1 / 60
local cvars = { kh2sora_feature_hud = 1, kh2sora_debug_hud = 1, kh2sora_feature_drive = 1, kh2sora_layout = "jp", kh2sora_test_hudbright = 1 }
local function cv(n)
	return { GetBool = function() return (tonumber(cvars[n]) or 0) ~= 0 end, GetFloat = function() return tonumber(cvars[n]) or 0 end,
		GetInt = function() return tonumber(cvars[n]) or 0 end, GetString = function() return tostring(cvars[n] or "") end }
end
local hooks, cmds, logs, sounds, picks = {}, {}, {}, {}, {}
local polys, texts, rects = 0, {}, 0
local badMat = nil
_G.CLIENT = true
_G.IN_ATTACK, _G.IN_JUMP = 1, 2
_G.GetConVar = cv
_G.CreateClientConVar = cv
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.concommand = { Add = function(n, fn) cmds[n] = fn end }
_G.IsValid = function(e) return e ~= nil and e ~= false end
_G.SysTime = os.clock
_G.CurTime, _G.RealTime, _G.FrameTime = function() return now end, function() return now end, function() return frame end
_G.ScrW, _G.ScrH = function() return 1920 end, function() return 1080 end
-- a look file as Convert writes it: the real build's beside KH2SORA_HUD_GEN, else the fixture's own command sequence
local looks, reads = { zz0 = true, bb0 = true }, {}
local function lookSrc(key)
	if not looks[key] then return nil end
	if type(looks[key]) == "string" then return looks[key] end
	local dir = os.getenv("KH2SORA_HUD_GEN") and FAKE:match("^(.*)[/\\]")
	if dir then local f = assert(io.open(dir .. "/looks/" .. key .. ".lua", "rb")); local s = f:read("*a"); f:close(); return s end
	return 'local t = dofile("tests/fixtures/hud_fake.lua"); local s = t.sheets.command; '
		.. 'for _, id in ipairs({ 19, 37, 39, 40, 41, 44, 48, 49, 50, 51, 52, 53, 54, 55, 57, 58, 59, 60, 65, 66, 67, 68, 69, 74, 75, 76, 77 }) do t.seqs.command.agroups[id] = t.seqs.command.agroups[0] end s.mat = "kh2sora/hud/look_' .. key
		.. '" return { v = 1, key = "' .. key .. '", seqs = { command = t.seqs.command }, sheets = { command = s } }'
end
_G.file = { Read = function(p)
	local look = p:match("^lua/kh2sora/gen/looks/(%w+)%.lua$")
	if look then reads[#reads + 1] = look; return lookSrc(look) end
	if p ~= "lua/kh2sora/gen/hud.lua" then return nil end
	local f = assert(io.open(FAKE, "rb")); local s = f:read("*a"); f:close()
	if FAKE:find("hud_fake", 1, true) then s = s:gsub("return T%s*$", "local g = T.seqs.command.agroups g[19] = g[1] g[7] = { 0, 1, 1, 0, 4, 0, 52, -2, 0, 0, 0 } g[17] = g[7] return T") end -- the title of a turning page; the menu's opening
	return s
end, Exists = function() return true end }
-- the gen file runs with an empty environment in game; the fixture needs pairs
_G.CompileString = function(s) return loadstring("local pairs = ...\n" .. s) end
local setfenv0 = setfenv
_G.setfenv = function(f) return f end
local pcall0 = pcall
_G.pcall = function(f, ...) if select("#", ...) == 0 then return pcall0(f, pairs) end return pcall0(f, ...) end
_G.Material = function(n)
	local bad = badMat ~= nil and n:find(badMat, 1, true) ~= nil
	return { name = n, IsError = function() return bad end, GetTexture = function() return { IsError = function() return false end } end }
end
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.render = { OverrideBlend = function() end }
_G.surface = { SetMaterial = function() end, SetDrawColor = function() end, DrawPoly = function() polys = polys + 1 end,
	DrawRect = function() rects = rects + 1 end, CreateFont = function() end, SetFont = function() end, GetTextSize = function() return 1, 30 end, SetTextColor = function() end,
	SetTextPos = function() end, DrawText = function(t) texts[#texts + 1] = t end }
_G.input = { LookupBinding = function() return "e" end }
local me = { form = 0, alive = true, mode = "idle", kb = true, engine = false }
function me:Alive() return self.alive end
function me:GetKS_form() return self.form end
function me:GetDrivePts() return 300 end
function me:GetMode() return self.mode end
_G.LocalPlayer = function() return me end
package.loaded["kh2sora.core.loco_pack"] = { mode_name = function(m) return m end }
_G.KH2Sora = {
	Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end,
	IsSora = function() return true end,
	HasKeyblade = function(p) return p.kb end,
	EngineMoves = function(p) return p.engine end,
	Sound = { play_ui = function(n) sounds[#sounds + 1] = n end },
	ReactionSlot = { top = function() return _G.SLOT end, drawn = function(id) _G.DRAWN = id end },
	DriveRows = function() return _G.ROWS end,
	DriveMenuPick = function(id) picks[#picks + 1] = id; return _G.PICK_OK ~= false, _G.PICK_OK == false and "bars" or nil end,
}
_G.ROWS = { { id = "valor", grey = false } }
KH2Sora.GenLoad = require("lib.genload_stub")() -- release task 1: cl_hud reads through GenLoad

dofile("addon/kh2sora/lua/kh2sora/cl_hud.lua")
dofile("addon/kh2sora/lua/kh2sora/cl_cmenu.lua")
local S, m = KH2Sora, KH2Sora.CMenu
local function think() hooks["Think/kh2sora_hud_load"](); hooks["Think/kh2sora_cmenu"]() end
local function seen(s)
	for _, l in ipairs(logs) do if l:find(s, 1, true) then return true end end
	return false
end
local function fresh()
	m.page, m.cur, m.sub, m.second, m.key = "top", 1, 1, false, nil
	logs, sounds, picks, texts = {}, {}, {}, {}
	me.form, me.alive, me.mode, me.kb, me.engine = 0, true, "idle", true, false
	_G.SLOT, _G.PICK_OK = nil, nil
	cvars.kh2sora_feature_hud = 1
	think()
end

check.run("test_cl_cmenu_active", function()
	cvars.kh2sora_feature_hud = 0
	think()
	check.eq(S.CMenuActive(), false, "feature 0"); check.eq(#logs, 0, "no line at all with the feature off")
	fresh()
	check.eq(S.HudOn(), true, "hud"); check.eq(S.CMenuActive(), true, "on"); check.eq(S.CMenuTakes(), true, "takes input")
	me.kb = false; check.eq(S.CMenuActive(), false, "another weapon")
	me.kb, me.engine = true, true; check.eq(S.CMenuActive(), true, "noclip: still drawn"); check.eq(S.CMenuTakes(), false, "no input")
end)

check.run("test_cl_cmenu_wheel", function()
	fresh()
	local bind = hooks["PlayerBindPress/kh2sora_cmenu"]
	check.eq(bind(me, "invnext", true), true, "swallowed"); check.eq(m.cur, 2, "down")
	check.eq(bind(me, "invprev", true), true, "swallowed"); check.eq(m.cur, 1, "up")
	check.eq(bind(me, "+attack", true), nil, "others pass"); check.eq(seen("CMENU move row=magic page=top src=wheel"), true, "log")
	me.kb = false
	check.eq(bind(me, "invnext", true), nil, "another weapon: GMod's switch")
end)

check.run("test_cl_cmenu_pick", function()
	fresh()
	m.cur = 4
	local taps = 0
	S.BossIntroPress = function() taps = taps + 1 end -- D-BOSS-32: a menu press ends the boss fight's intro camera
	check.eq(S.CMenuPress({ confirm = true }, "pad").attack, false, "opens"); check.eq(m.page, "drive", "page")
	check.eq(taps, 1, "told the intro camera"); S.BossIntroPress = nil
	S.CMenuPress({ confirm = true }, "pad")
	check.eq(picks[1], "valor", "stage 1's path"); check.eq(seen("CMENU pick valor ok=1 why=- src=pad"), true, "log")
	check.eq(table.concat(sounds, ","), "submenu,decide", "sounds")
	fresh(); me.form = 1; m.cur = 4
	S.CMenuPress({ attack_key = true }, "key"); check.eq(picks[1], "revert", "revert")
	fresh(); _G.PICK_OK = false; m.cur, m.page = 4, "drive"
	S.CMenuPress({ confirm = true }, "pad")
	check.eq(seen("CMENU pick valor ok=0 why=bars src=pad"), true, "stage 1 refused"); check.eq(sounds[1], "error", "error sound")
	check.eq(m.page, "drive", "M5: the page stays open"); _G.PICK_OK = nil
	S.CMenuPress({ confirm = true }, "pad"); check.eq(m.page .. m.cur, "top1", "a pick that went through closes it")
end)

check.run("test_cl_cmenu_commands", function()
	fresh()
	cmds.kh2sora_cmenu_confirm(); check.eq(S.CMenuTakeAttack(), true, "Attack by command"); check.eq(S.CMenuTakeAttack(), false, "once")
	fresh()
	cmds.kh2sora_cmenu_up(); check.eq(m.cur, 4, "up"); cmds.kh2sora_cmenu_confirm(); check.eq(m.page, "drive", "open")
	cmds.kh2sora_cmenu_back(); check.eq(m.page, "top", "back"); check.eq(S.CMenuTakeAttack(), false, "no attack")
	me.kb = false; cmds.kh2sora_cmenu_down(); check.eq(m.cur, 1, "nothing with another weapon out")
end)

check.run("test_cl_cmenu_reset", function()
	local function closes(why, edit)
		fresh(); m.cur, m.page = 4, "drive"; think(); check.eq(m.page, "drive", why .. ": open first")
		edit(); think()
		check.eq(m.page, "top", why); check.eq(seen("CMENU reset why=" .. why), true, why .. " log"); check.eq(m.cur, 1, "the cursor on Attack")
	end
	closes("hit", function() me.mode = "flinch" end)
	-- opened again in the same reaction it stays (KH2 takes a Drive from the reaction's GFR 8 on: D-DF-4); the next hit closes it
	m.cur, m.page = 4, "drive"; think(); think(); check.eq(m.page, "drive", "the same hit does not close it twice")
	me.GetHitSeq = function() return 1 end; think(); check.eq(m.page, "top", "another hit"); me.GetHitSeq = nil
	closes("dead", function() me.alive = false end)
	closes("weapon", function() me.kb = false end)
	closes("off", function() cvars.kh2sora_feature_hud = 0 end)
	closes("form", function() me.form = 1 end)
	closes("engine", function() me.engine = true end)
end)

check.run("test_cl_cmenu_drive_command", function() -- M4: kh2sora_drive_menu (cl_drive.lua) while the menu is on
	fresh()
	check.eq(S.CMenuDrive("key"), true, "taken"); check.eq(m.page, "drive", "page"); check.eq(seen("CMENU open drive src=key"), true, "log")
	fresh(); me.engine = true
	_G.MOVETYPE_NOCLIP, _G.MOVETYPE_WALK = 8, 2
	function me:GetMoveType() return self.mt end
	function me:InVehicle() return false end
	function me:WaterLevel() return 3 end
	me.mt = 8; check.eq(S.CMenuDrive("cmd"), true, "taken"); check.eq(m.page, "top", "closed")
	check.eq(seen("CMENU drive menu refused src=cmd why=noclip"), true, "noclip")
	me.mt = 2; S.CMenuDrive("cmd"); check.eq(seen("why=water"), true, "water")
	fresh(); me.kb = false; check.eq(S.CMenuDrive("key"), false, "menu off: stage 1's picker")
end)

check.run("test_cl_cmenu_text_anchor", function() -- KH2 text start = piece + its running animation's anchor + label_dx
	fresh()
	local L = require("kh2sora.core.hudlayout"); local f = L.frame(1920, 1080)
	local HS = require("kh2sora.core.hudseq")
	local mat, xs = nil, {}
	local sm, dp = surface.SetMaterial, surface.DrawPoly
	surface.SetMaterial = function(x) mat = x end
	surface.DrawPoly = function(v) if mat == S.Hud.mats.font then xs[#xs + 1] = v[1].x end end
	hooks["HUDPaint/kh2sora_cmenu"]()
	surface.SetMaterial, surface.DrawPoly = sm, dp
	local P = S.Hud.data.pieces.cmenu
	local _, an = HS.quads(S.Hud.data, "command", P.ag_row_sel, 1)
	local want = L.px(f, P.x + P.sel_dx + an.x + P.label_dx, 0, "left")
	check.near(xs[1], want + 2 * f.unit, 0.02, "its shadow first (D-HUD-70)")
	local at = false
	for _, x in ipairs(xs) do at = at or math.abs(x - want) < 0.01 end
	check.eq(at, true, "the selected row's first letter")
end)

check.run("test_cl_cmenu_draw", function()
	fresh()
	local paint = hooks["HUDPaint/kh2sora_cmenu"]; check.eq(hooks["HUDPaintBackground/kh2sora_cmenu"], nil, "nothing darkens the world")
	polys, rects = 0, 0
	paint(); check.eq(polys > 0, true, "draws"); check.eq(rects, 0, "nothing over the world on the top page")
	m.cur, m.page = 4, "drive"; paint(); check.eq(rects, 0, "nor on the others, as KH2 (user s9)")
	fresh(); _G.SLOT = { id = "duel_prompt", text = "Duel! \227\129\130", glyph = true, action = "req" }
	paint(); check.eq(texts[1], "\227\129\130", "a glyph KH2 lacks comes from another font")
	_G.SLOT = { id = "duel_invite", text = "Accept", sub = "R", glyph = true, action = "accept" }
	_G.DRAWN = nil; me.kb = false; paint(); check.eq(_G.DRAWN, nil, "no menu: the slot is not drawn"); me.kb = true
	paint(); check.eq(_G.DRAWN, "duel_invite", "tells the slot what it drew (the invite's chat line)")
	S.CMenuRcUsed(); _G.SLOT = nil; paint()
	me.kb = false; polys = 0; paint(); check.eq(polys, 0, "another weapon: nothing")
end)

check.run("what the menu covers: a page of more rows than the top one's reaches as much higher, and only while it is open (cl_ownlines.lua)", function()
	local paint, unit = hooks["HUDPaint/kh2sora_cmenu"], require("kh2sora.core.hudlayout").frame(ScrW(), ScrH()).unit
	fresh(); paint(); local low = S.CMenuTop(); check.near(low, 212 * unit, 1)
	local was = S.MagicRows
	S.MagicRows = function() local r = {}; for i = 1, 6 do r[i] = { id = "fire", label = "Fire", state = 0 } end return r end
	m.cur, m.page = 2, "magic"; paint(); check.near(low - S.CMenuTop(), 2 * S.Hud.data.pieces.cmenu.row_step * unit, 0.01, "six rows")
	me.kb = false; paint(); check.near(S.CMenuTop(), low, 0.01, "put away"); me.kb = true
	paint(); m.cur, m.page = 1, "top"; paint(); check.near(S.CMenuTop(), low, 0.01, "closed"); S.MagicRows = was
end)

-- EXE: a command with Flags bit 3 (Clear Light) runs group 3 in the slot, the one with "COMBO!" over it; a bake without it: as the others
check.run("the Reaction slot: a combo command has its own group, from its first frame, again when the next one comes", function()
	local HS, R = require("kh2sora.core.hudseq"), S.Hud.data.pieces.rcslot
	local quads0, seen = HS.quads, {}
	HS.quads = function(d, seq, ag, f) seen[ag] = seen[ag] or f; return quads0(d, seq, ag, f) end
	local function drawn() seen = {}; hooks["HUDPaint/kh2sora_cmenu"](); return seen end
	local own, ags = R.ag_flag or 7, S.Hud.data.seqs.command.agroups
	ags[own] = ags[own] or ags[R.ag_offered] -- (the made-up bake has two groups)
	local was = R.ag_flag
	fresh(); _G.SLOT = nil; drawn()
	R.ag_flag = own
	_G.SLOT = { id = "boss_rc", text = "Overtaker", glyph = true }
	local a = drawn(); check.eq(a[R.ag_offered] ~= nil, true)
	for _ = 1, 20 do drawn() end
	_G.SLOT = { id = "boss_rc", text = "Clear Light", glyph = true, combo = true }
	a = drawn(); check.eq(a[own] ~= nil and a[own] <= 1, true, "its own group, from the start")
	R.ag_flag = 9999; a = drawn(); check.eq(a[R.ag_offered] ~= nil, true, "a bake without it")
	R.ag_flag = was; _G.SLOT = nil; HS.quads = quads0
end)

check.run("the Reaction slot: a command he cannot use now is drawn darker, nothing after it is (D-HUD-68)", function()
	local HD = S.HudDraw
	local lit0, poly0, most = HD.lit, HD.poly, nil
	HD.lit = function(mat, sheet, p, ox, oy, unit, c, ...) most = math.max(most or 0, HD.shade and c[1] or 0); return lit0(mat, sheet, p, ox, oy, unit, c, ...) end
	fresh(); _G.SLOT = { id = "boss_rc", text = "Burst Frontier", glyph = true }
	hooks["HUDPaint/kh2sora_cmenu"](); check.eq(most, 0, "usable: no shade")
	_G.SLOT = { id = "boss_rc", text = "Burst Frontier", glyph = true, dim = true }
	hooks["HUDPaint/kh2sora_cmenu"](); check.eq(most > 0 and most <= 0.6001, true, "its frame: " .. most)
	check.eq(HD.shade, nil, "nobody else's")
	-- while L1 holds the shortcut page its Triangle is a spell's: dark too (FOOTAGE Samurai P4 12581.2 to 582.7); the keyboard's E still takes it
	S.ShortcutHeld, S.ShortcutRows, most = function() return true end, function() return { {}, {}, {}, {} } end, nil
	_G.SLOT = { id = "boss_rc", text = "Duel Stance", glyph = true }
	S.ShortcutPad = function() return false end; hooks["HUDPaint/kh2sora_cmenu"](); check.eq(most or 0, 0, "the key's page")
	S.ShortcutPad = function() return true end; hooks["HUDPaint/kh2sora_cmenu"](); check.eq((most or 0) > 0 and most <= 0.6001, true, "the pad's: " .. tostring(most))
	S.ShortcutHeld, S.ShortcutRows, S.ShortcutPad = nil, nil, nil
	HD.lit, HD.poly, _G.SLOT = lit0, poly0, nil
end)

check.run("test_cl_cmenu_bright", function() -- user 2026-12-15: the menu's art over 1.0 as KH2 has it, in every page; the test ConVar 0 = clamped
	local HD, HS = S.HudDraw, require("kh2sora.core.hudseq")
	local over, added, lit0, quads0 = 0, 0, HD.lit, HS.quads
	HS.quads = function(...) -- the fixture has no colour over 1.0
		local qs, an = quads0(...)
		local out = {}
		for i, q in ipairs(qs) do
			out[i] = setmetatable({ c = { { 1.9, 1.5, 1, 1 }, { 1.9, 1.5, 1, 1 }, { 1.9, 1.5, 1, 1 }, { 1.9, 1.5, 1, 1 } } }, { __index = q })
		end
		return out, an
	end
	HD.lit = function(mat, sheet, p, x, y, u, c, blend, a)
		if blend ~= 2 and math.max(c[1], c[2], c[3]) > 1 then over = over + 1 end
		local n0 = polys; lit0(mat, sheet, p, x, y, u, c, blend, a); added = added + math.max(0, polys - n0 - 1)
	end
	fresh(); m.cur, m.page = 4, "drive"; _G.SLOT = { id = "duel_prompt", text = "Duel! Bob", glyph = true, action = "req" }
	for _ = 1, 60 do hooks["HUDPaint/kh2sora_cmenu"]() end
	check.eq(over > 0, true, "the art has colours over 1.0"); check.eq(added >= over, true, "each with added passes")
	cvars.kh2sora_test_hudbright, added = 0, 0
	for _ = 1, 60 do hooks["HUDPaint/kh2sora_cmenu"]() end
	check.eq(added, 0, "0 = one pass each"); cvars.kh2sora_test_hudbright = 1; HD.lit, HS.quads = lit0, quads0
end)

check.run("test_cl_hud_bands", function() -- a colour that runs across a quad: bands, not the average (28 looks sheet: hard blocks of smoke and shine)
	local HD, HS, quads0 = S.HudDraw, require("kh2sora.core.hudseq"), require("kh2sora.core.hudseq").quads
	local T, B = { 1, 1, 1, 0 }, { 1, 1, 1, 1 }
	local q = { x = { 0, 10, 0, 10 }, y = { 0, 0, 24, 24 }, u0 = 0, v0 = 0, u1 = 10, v1 = 24, blend = 0 }
	HS.quads = function() return { q }, nil end
	local got, lit0 = {}, HD.lit
	HD.lit = function(_, _, p, _, _, _, c, _, _, only) if only ~= 2 then got[#got + 1] = { p[1].x, p[1].y, p[3].x, p[3].y, c[4], p[3].v } end return false end
	local function run(c) got, q.c = {}, c; HD.seq("command", 0, 0, 0, 0, 1, 1); return #got end
	check.eq(run({ T, T, B, B }), 6, "top to bottom"); check.near(got[1][5], 1 / 12, 1e-6, "the first band"); check.near(got[6][5], 11 / 12, 1e-6, "the last")
	check.near(got[1][4], 4, 1e-6, "its height"); check.near(got[6][4], 24, 1e-6, "to the end"); check.near(got[3][6], 12, 1e-6, "texture too")
	check.eq(run({ T, B, T, B }), 6, "side to side"); check.near(got[6][3], 10, 1e-6, "to the right end")
	q.y = { 0, 0, 170, 170 }; check.eq(run({ T, T, B, B }), 16, "a long one: more"); q.y = { 0, 0, 24, 24 }
	check.eq(run({ B, B, B, B }), 1, "one colour: one polygon"); check.eq(run({ T, T, { 1, 1, 1, 0.1 }, { 1, 1, 1, 0.1 } }), 2, "hardly changing: two")
	HD.lit, HS.quads = lit0, quads0
end)

check.run("test_cl_cmenu_no_garbage", function()
	fresh(); _G.SLOT = { id = "duel_prompt", text = "Duel! Bob", glyph = true, action = "req" }
	m.cur, m.page = 4, "drive"
	local paint = hooks["HUDPaint/kh2sora_cmenu"]
	for _ = 1, 1500 do paint() end -- every animation frame memoised (the real title loop has 501)
	local low = garbage(paint)
	check.eq(low < 0.25, true, string.format("%.3f KB a frame", low))
end)

-- ---------------------------------------------------------------- the menu's look (menu looks task 5)
local paintMenu = function() hooks["HUDPaint/kh2sora_cmenu"]() end
local function drawn(fn) -- the materials fn draws with -> { name = polygons }, every polygon { mat, verts, black = a word's shadow }
	local out, list, mat, sm, dp, sc, black = {}, {}, nil, surface.SetMaterial, surface.DrawPoly, surface.SetDrawColor, false
	surface.SetDrawColor = function(r, g, b, a) black = type(r) == "number" and r + g + b == 0; return sc(r, g, b, a) end
	surface.SetMaterial = function(x) mat = x.name end
	surface.DrawPoly = function(v)
		out[mat] = (out[mat] or 0) + 1
		local c = {}
		for i = 1, #v do c[i] = { x = v[i].x, y = v[i].y } end
		list[#list + 1] = { mat, c, black = black }
	end
	fn()
	surface.SetMaterial, surface.DrawPoly, surface.SetDrawColor = sm, dp, sc
	return out, list
end
local function count(s)
	local n = 0
	for _, l in ipairs(logs) do if l:find(s, 1, true) then n = n + 1 end end
	return n
end
local TT, ZZ, BB = "kh2sora/hud/command", "kh2sora/hud/look_zz0", "kh2sora/hud/look_bb0"
local function look(key) cvars.kh2sora_cmd_style = key; think() end

check.run("test_cl_cmenu_look_default", function()
	check.eq(S.CMenuLook(), "tt0", "before anything"); fresh()
	for _, n in ipairs({ "", "tt0" }) do
		look(n)
		local d = drawn(paintMenu)
		check.eq((d[TT] or 0) > 0, true, "Twilight Town"); check.eq(S.CMenuLook(), "tt0"); check.eq(#reads, 0, "no look file read")
	end
	check.eq(count("CMENU look"), 0, "no line")
end)

check.run("test_cl_cmenu_look_live", function()
	fresh(); look("tt0"); m.cur, m.page, m.sub = 4, "drive", 1
	_G.SLOT = { id = "duel_invite", text = "Accept", glyph = true, action = "accept" }; paintMenu()
	reads = {}
	look("zz0")
	local d
	for _ = 1, 5 do think(); d = drawn(paintMenu) end
	check.eq((d[ZZ] or 0) > 0, true, "the KH1 style"); check.eq(d[TT], nil, "nothing of Twilight Town"); check.eq(S.CMenuLook(), "zz0")
	check.eq(m.page .. m.cur .. m.sub, "drive41", "page and cursor stay"); check.eq(count("CMENU look zz0"), 1, "one line")
	check.eq(table.concat(reads, ","), "zz0", "only its file, once")
	look("tt0"); d = drawn(paintMenu)
	check.eq((d[TT] or 0) > 0, true, "back"); check.eq(d[ZZ], nil, "nothing of the KH1 style"); check.eq(#reads, 1, "nothing read")
	me.form = 1; m.page = "top"; look("bb0"); d = drawn(paintMenu); check.eq((d[BB] or 0) > 0, true, "in a form too")
	look("tt0")
end)

check.run("test_cl_cmenu_look_cost", function() -- kh2sora_debug_hud 1: what a change costs, one line a second later
	fresh(); look("tt0"); for _ = 1, 100 do now = now + frame; think() end
	logs = {}; look("zz0")
	for _ = 1, 100 do now = now + frame; think(); paintMenu() end
	check.eq(count("CMENU look cost zz0 read="), 1, "one line"); check.eq(seen("longest frame=16.7ms"), true, "the longest frame after it")
	cvars.kh2sora_debug_hud = 0; logs = {}; look("tt0"); for _ = 1, 100 do now = now + frame; think() end
	check.eq(count("cost"), 0, "debug only"); cvars.kh2sora_debug_hud = 1
end)

check.run("test_cl_cmenu_look_missing", function()
	local function falls(key, why)
		logs, reads = {}, {}
		look(key)
		for _ = 1, 5 do
			think()
			local d = drawn(paintMenu)
			check.eq((d[TT] or 0) > 0, true, key .. ": Twilight Town"); check.eq(d[ZZ], nil, key)
		end
		check.eq(count("CMENU look " .. key .. ": not in this build (" .. why .. "), Twilight Town drawn: run Setup again"), 1, key .. " " .. why)
		check.eq(count("CMENU look"), 1, "nothing else"); check.eq(#reads, 1, key .. ": asked once")
		local key2, want, why2 = S.CMenuLook()
		check.eq(key2, "tt0"); check.eq(want, key, "what he chose"); check.eq(why2, why, "why, for the spawn menu")
	end
	fresh(); falls("nm0", "missing")
	badMat = "look_zz0"; falls("zz0", "material look_zz0"); badMat = nil
	look("tt0"); looks.zz0 = "return { v = 9 }"; falls("zz0", "version 9")
	local whole = { agroups = "{}", anims = "{}", sprites = "{ 0, 0, 4, 4 }" }
	for part, row in pairs(os.getenv("KH2SORA_HUD_GEN") and {} or whole) do -- rows cut short (a damaged file): not an error every frame
		look("tt0"); looks.zz0 = true
		looks.zz0 = lookSrc("zz0"):gsub(" return { v = 1", " t.seqs.command." .. part .. " = setmetatable({ [0] = " .. row .. " }, { __index = function() return " .. row
			.. " end }) return { v = 1", 1)
		logs = {}; look("zz0"); paintMenu()
		check.eq(S.CMenuLook(), "tt0", part); check.eq(count("CMENU look zz0: not in this build (damaged"), 1, part .. " said")
	end
	looks.zz0 = true; look("tt0"); look("zz0"); check.eq(S.CMenuLook(), "zz0", "chosen again: tried again")
	falls("nm0", "missing"); look("tt0") -- from a good look to a missing one: not the old look
end)

check.run("test_cl_cmenu_look_unknown", function()
	fresh(); logs, reads = {}, {}; look("foo"); think()
	check.eq(S.CMenuLook(), "tt0"); check.eq(count("CMENU look foo: unknown, Twilight Town drawn"), 1, "one line"); check.eq(#reads, 0, "no path from it")
	look("../../x"); check.eq(#reads, 0, "nor from this"); look("tt0")
end)

check.run("test_cl_cmenu_look_off", function()
	fresh(); cvars.kh2sora_feature_hud = 0; logs, reads = {}, {}
	look("zz0"); check.eq(#reads, 0, "feature 0: nothing read"); check.eq(#logs, 0, "no line")
	cvars.kh2sora_feature_hud = 1; think(); check.eq(S.CMenuLook(), "zz0", "feature 1"); look("tt0")
end)

check.run("test_cl_cmenu_look_release", function() -- one look in memory at a time
	fresh(); look("zz0"); for _ = 1, 30 do paintMenu() end
	local weak = setmetatable({ S.Hud.look.data }, { __mode = "v" })
	look("bb0"); collectgarbage(); collectgarbage()
	check.eq(weak[1], nil, "the old look is gone"); look("tt0"); check.eq(S.Hud.look, nil, "none beside Twilight Town")
end)

check.run("test_cl_cmenu_rows_move", function() -- DATA lm0: its plain rows are a 50-frame loop
	if os.getenv("KH2SORA_HUD_GEN") then return end
	fresh(); look("zz0")
	local d, P = S.Hud.look.data, S.Hud.data.pieces.cmenu
	local HS = require("kh2sora.core.hudseq")
	local seen2, seq0 = {}, S.HudDraw.seq
	S.HudDraw.seq = function(s, ag, f, ...) if ag == P.ag_row then seen2[f] = true end; return seq0(s, ag, f, ...) end
	local n = HS.length(d, "command", P.ag_row)
	for _ = 1, 40 do paintMenu() end
	S.HudDraw.seq = seq0
	local k = 0
	for _ in pairs(seen2) do k = k + 1 end
	check.eq(k >= math.min(n, 6), true, "the plain rows run: " .. k .. " of " .. n .. " frames"); look("tt0")
end)

check.run("the menu's words have KH2's shadow: the same letters 2 right, 1 down, black, under them (D-HUD-70)", function()
	fresh(); _G.SLOT = nil
	local mat, col, list, sm, sc, dp = nil, nil, {}, surface.SetMaterial, surface.SetDrawColor, surface.DrawPoly
	surface.SetMaterial = function(x) mat = x.name end
	surface.SetDrawColor = function(r, g, b, a) col = { r, g, b, a } end
	surface.DrawPoly = function(v) if mat == "kh2sora/hud/font" then list[#list + 1] = { v[1].x, v[1].y, col[1] + col[2] + col[3], col[4] } end end
	paintMenu()
	surface.SetMaterial, surface.SetDrawColor, surface.DrawPoly = sm, sc, dp
	local dark = {}
	for i, e in ipairs(list) do if e[3] == 0 then dark[#dark + 1] = i end end
	check.eq(#dark > 0, true, "there is one")
	local a, n = list[dark[1]], 0
	while list[dark[1] + n][3] == 0 do n = n + 1 end
	local b, unit = list[dark[1] + n], 1080 / 416
	check.eq(a[1] > b[1] and a[2] > b[2], true, "to the lower right, drawn before the word")
	check.near((a[2] - b[2]) / unit, 1, 0.02, "down"); check.near((a[1] - b[1]) / (a[2] - b[2]), 2, 0.3, "right")
	check.eq(a[4] > 120 and a[4] < 160, true, "half see-through: " .. a[4])
end)

check.run("test_cl_cmenu_rc_place", function() -- EXE: text_x of the slot's group set = the text starts at -25, not +10
	fresh(); _G.SLOT = { id = "duel_prompt", text = "Duel", glyph = true, action = "req" }
	look("zz0")
	local L = require("kh2sora.core.hudlayout"); local u = L.frame(1920, 1080).ux
	local d, R = S.Hud.look.data, S.Hud.data.pieces.rcslot
	local row = d.seqs.command.agroups[R.ag_offered]
	local real = row[11]
	local function xs()
		local _, list = drawn(paintMenu)
		local icon, text = nil, nil
		for i, e in ipairs(list) do
			if e[1] == "kh2sora/hud/icon" then icon = e[2][1].x; text = list[i + 1][2][1].x end -- the text follows the button
		end
		return icon, text
	end
	for _ = 1, 10 do paintMenu() end -- its opening is over
	row[11] = 0; local i0, t0 = xs()
	row[11] = 1; local i1, t1 = xs()
	-- a long name (the word: its shadow, D-HUD-70, sticks out 2 more) ends inside the look's own slot (MenuStyle.rcWidth; + the last cell's empty margin), in both builds' art, also right after a change of look
	local function wide()
		local _, list = drawn(paintMenu)
		local a, z, on = 1e9, -1e9, false
		for _, e in ipairs(list) do
			if e[1] == "kh2sora/hud/icon" then on = true
			elseif on and e[1] == "kh2sora/hud/font" and not e.black then for _, v in ipairs(e[2]) do a, z = math.min(a, v.x), math.max(z, v.x) end end
		end
		return (z - a) / u
	end
	_G.SLOT.text = ("Duel "):rep(12)
	row[11] = real
	local MS = require("kh2sora.core.menustyle")
	local function fits(key)
		local sh = key == "tt0" and S.Hud.data.sheets.command or S.Hud.look.data.sheets.command
		local was = sh.scale
		for _, scale in ipairs({ 2, 1 }) do
			sh.scale = scale
			local w, room = wide(), MS.rcWidth(key, scale)
			check.eq(w > room * 0.75 and w <= room + 7, true, string.format("%s, scale %d: %.1f in %d", key, scale, w, room))
		end
		sh.scale = was
	end
	for _, key in ipairs({ "zz0", "lm0", "hb1", "tt0", "zz0" }) do
		if key ~= "tt0" then looks[key] = true end
		look(key); check.eq(S.CMenuLook(), key, "the look"); fits(key)
	end
	d = S.Hud.look.data; row = d.seqs.command.agroups[R.ag_offered] -- (loaded anew)
	_G.SLOT.text = "Duel"
	check.near(t0 - t1, 35 * u, 0.01, "text"); check.near(i0 - i1, 35 * u, 0.01, "the button follows")
	look("tt0"); for _ = 1, 10 do paintMenu() end
	local i2 = xs()
	if not os.getenv("KH2SORA_HUD_GEN") then check.near(i0 - i2, -1 * u, 0.01, "its own rc_dx") end
end)

-- FOOTAGE (PS4 Story Roxas 211.9 .. 212.3, 215.2 .. 217.2, 276.5 .. 277.2 s; another player's stream): with Sora in the air no item can be used, KH2's row
-- state 1 (EXE), and "Items" is grey: 105 of 255, the white rows 186
check.run("test_cl_cmenu_items_grey_in_air", function()
	fresh(); look("tt0"); _G.SLOT = nil
	local rows0 = S.ItemRows
	local function colours() -- the greys of the letters drawn, darkest pass first per row
		local mat, col, t, sm, sc, dp = nil, nil, {}, surface.SetMaterial, surface.SetDrawColor, surface.DrawPoly
		surface.SetMaterial = function(x) mat = x end
		surface.SetDrawColor = function(r) col = r end
		surface.DrawPoly = function(v)
			if mat == S.Hud.mats.font then local y = math.floor(v[1].y / 20); t[y] = math.max(t[y] or 0, col) end
		end
		paintMenu()
		surface.SetMaterial, surface.SetDrawColor, surface.DrawPoly = sm, sc, dp
		local l, out = {}, {}
		for y in pairs(t) do l[#l + 1] = y end
		table.sort(l)
		for i, y in ipairs(l) do out[i] = t[y] end
		return out
	end
	local function set(dim) S.ItemRows = function() return { { id = 1, item = 1, label = "Potion", count = 1, state = dim and 5 or 0 } }, nil, dim end end
	set(false); local on = colours()
	set(true); local air = colours()
	check.eq(#air, #on); local n = 0
	for i = 1, #on do if math.abs(air[i] - 0x64 / 0x80 * 255) < 0.01 and on[i] == 255 then n = n + 1 end end -- (the white rows: 255 and more on top)
	check.eq(n, 1, "the Items row alone is grey: " .. table.concat(on, ",") .. " | " .. table.concat(air, ","))
	set(false); check.eq(table.concat(colours(), ","), table.concat(on, ","), "white again on landing")
	S.ItemRows = rows0
end)

check.run("test_cl_cmenu_look_no_garbage", function()
	fresh(); look("zz0"); m.cur, m.page = 4, "drive"
	for _ = 1, 1500 do paintMenu() end
	local low = garbage(paintMenu)
	look("tt0"); check.eq(low < 0.25, true, string.format("%.3f KB a frame", low))
end)

check.run("test_cl_cmenu_page_text", function() -- see-through rows (DATA lm0, mu0): no top row's words under the Drive page's
	fresh(); look("tt0"); m.cur, m.page = 4, "drive"
	for _ = 1, 10 do paintMenu() end
	local got = drawn(paintMenu)["kh2sora/hud/font"]
	local D, KT = S.Hud.data, require("kh2sora.core.kh2text")
	local function n(k) -- letters of a label
		local c = 0
		for _, g in ipairs(KT.layout(D.font, D.labels[k].codes).glyphs) do if not g.missing then c = c + 1 end end
		return c
	end
	-- (each word: one pass more, its shadow) white words take three passes, the selected one four, grey ones one; the Drive row is under the page's only row
	local white, sel = 1 + #KT.passes(0xb4, 0xb4, 0xb4), 1 + #KT.passes(0xe6, 0xe6, 0xe6)
	check.eq(got, white * n("cmd_attack") + 2 * n("cmd_magic") + 2 * n("cmd_items") + sel * n("form_valor"), "letters")
end)

check.run("test_cl_cmenu_preview", function() -- the spawn menu's picture (menu looks task 6)
	fresh(); look("tt0"); paintMenu()
	m.cur, m.page = 4, "drive"; paintMenu()
	local function hud() local _, l = drawn(function() local f = frame; frame = 0; paintMenu(); frame = f end); return l end
	local before = hud()
	local ok, d
	local _, list = drawn(function() ok = S.CMenuPreview(300, 200) end)
	check.eq(ok, true, "drawn"); check.eq(#list > 8, true, "its parts")
	local x0, x1, y0, y1 = 1e9, -1e9, 1e9, -1e9
	for _, e in ipairs(list) do for _, v in ipairs(e[2]) do x0, x1, y0, y1 = math.min(x0, v.x), math.max(x1, v.x), math.min(y0, v.y), math.max(y1, v.y) end end
	if not os.getenv("KH2SORA_HUD_GEN") then
		check.eq(x0 >= 0 and x1 <= 300 and y0 >= 0 and y1 <= 200, true, string.format("inside 300 x 200: %.0f..%.0f %.0f..%.0f", x0, x1, y0, y1))
	end
	check.eq(m.page .. m.cur, "drive4", "the menu's state stays")
	local after = hud()
	check.eq(#after, #before, "the HUD goes on as it was")
	for i, e in ipairs(before) do check.near(after[i][2][1].x, e[2][1].x, 0.001, "place"); check.near(after[i][2][1].y, e[2][1].y, 0.001, "place") end
	me.kb = false; cvars.kh2sora_cmd_style = "zz0"; think(); check.eq(S.CMenuLook(), "tt0", "no Keyblade: the HUD loads nothing")
	d = drawn(function() S.CMenuPreview(300, 200) end); check.eq((d[ZZ] or 0) > 0, true, "the preview shows the choice all the same")
	me.kb = true; look("tt0")
	cvars.kh2sora_feature_hud = 0; d = drawn(function() ok = S.CMenuPreview(300, 200) end); check.eq(ok, false, "HUD off: no picture")
	cvars.kh2sora_feature_hud = 1
	local was = S.Hud.ok2; S.Hud.ok2 = false
	d = drawn(function() ok = S.CMenuPreview(300, 200) end); check.eq(ok, false, "no bake"); check.eq(next(d), nil, "nothing drawn"); S.Hud.ok2 = was
end)

check.run("test_cl_cmenu_look_all", function() -- a real local build: all 27 looks one after the other, 20 s of menu each
	if not os.getenv("KH2SORA_HUD_GEN") then return end
	fresh(); _G.SLOT = { id = "duel_prompt", text = "Duel! Bob", glyph = true, action = "req" }
	look("tt0"); m.cur, m.page = 4, "drive"
	for _ = 1, 1200 do paintMenu() end
	collectgarbage(); collectgarbage()
	local base = collectgarbage("count"); local function left() look("tt0"); collectgarbage(); collectgarbage(); return (collectgarbage("count") - base) / 1024 end
	for _, d in ipairs(require("kh2sora.core.menustyle").DEFS) do
		looks[d.key] = true; look(d.key); check.eq(S.CMenuLook(), d.key, d.label)
		local want = d.key == "tt0" and TT or "kh2sora/hud/look_" .. d.key
		local got = drawn(paintMenu)
		if d.key == "wm0" and not got[want] then want = "kh2sora/hud/look_tt6" end -- the PC's two share a picture, the PS2 disc's do not
		check.eq((got[want] or 0) > 0, true, d.label .. " drawn")
		m.page = "top"; for _ = 1, 60 do paintMenu() end
		m.page = "drive"; for _ = 1, 1200 do paintMenu() end
		collectgarbage(); collectgarbage()
		local kept = collectgarbage("count") - base
		local made = garbage(paintMenu)
		print(string.format("  %-26s %5.1f MB beside Twilight Town, %.2f KB a frame, left %.2f", d.label, kept / 1024, made, left()))
		check.eq(kept < 9 * 1024, true, string.format("%s keeps %.1f MB", d.label, kept / 1024))
		check.eq(made < 1, true, string.format("%s: %.2f KB a frame", d.label, made))
	end
	look("tt0"); for _ = 1, 10 do paintMenu() end
	collectgarbage(); collectgarbage()
	check.eq(collectgarbage("count") - base < 1024, true, string.format("%.0f KB left after all 28", collectgarbage("count") - base))
	looks.nm0 = nil
end)

check.run("test_cl_hud_hp", function() -- the HP gauge: the danger sound's start / stop, no tables per frame once warm
	fresh()
	local hp, max, danger = 100, 100, false
	function me:Health() return hp end
	function me:GetMaxHealth() return max end
	KH2Sora.Sound.loop_ui = function() danger = true end
	KH2Sora.Sound.stop_ui = function() danger = false end
	cvars.kh2sora_hp_scale, cvars.kh2sora_feature_drive = 5, 0
	local paint, watch = hooks["HUDPaint/kh2sora_hud"], hooks["Think/kh2sora_hud"]
	watch()
	local costs = {}
	local function cost(tag)
		for _ = 1, 150 do paint() end
		costs[#costs + 1] = { tag, garbage(paint) }
	end
	cost("full"); check.eq(danger, false, "full")
	hp = 25; cost("low"); check.eq(danger, true, "low")
	hp = 26; paint(); check.eq(danger, false, "healed")
	hp, max = 350, 600; cost("long bar")
	hp, max = 10, 100; paint(); check.eq(danger, true, "low again")
	me.alive = false; watch()
	me.alive, cvars.kh2sora_feature_drive = true, 1 -- (before the checks: what comes after needs it)
	check.eq(danger, false, "dead")
	for _, c in ipairs(costs) do check.eq(c[2] < 0.25, true, string.format("%s: %.3f KB a frame", c[1], c[2])) end
end)

check.run("test_cl_cmenu_missing_letters", function() -- HM9: letters KH2's font lacks stay inside their squeezed advance
	local at, mats = {}, 0
	local setPos, drawT = surface.SetTextPos, surface.DrawText
	local x, off, scale = 0, 0, 1
	surface.SetTextPos = function(px) x = px end
	surface.DrawText = function() at[#at + 1] = { x = off + x * scale, scale = scale } end
	surface.GetTextSize = function() return 100, 30 end -- far wider than any advance
	_G.Matrix = function() return { SetField = function(m0, r, c, v) m0[r .. c] = v end } end
	_G.cam = { PushModelMatrix = function(m0) mats, scale, off = mats + 1, m0["11"], m0["14"] end,
		PopModelMatrix = function() mats, scale, off = mats - 1, 1, 0 end }
	local function draw(name)
		fresh(); at = {}
		_G.SLOT = { id = "duel_invite", text = name, duel = true }
		for _ = 1, 30 do now = now + frame; at = {}; think(); hooks["HUDPaint/kh2sora_cmenu"]() end
		return at
	end
	local both, long = draw(("\208\150"):rep(12)), {}
	check.eq(#both > 2 and #both % 2 == 0, true, "letters drawn, their shadow before them")
	for i = #both / 2 + 1, #both do long[#long + 1] = both[i] end
	for i = 2, #long do
		check.eq(long[i - 1].x + 100 * long[i - 1].scale <= long[i].x + 0.01, true, "letter " .. i .. " starts after the one before")
	end
	check.eq(mats, 0, "every matrix popped")
	surface.GetTextSize = function() return 1, 30 end -- narrow letters are not stretched
	for _, l in ipairs(draw("\208\150\208\150")) do check.eq(l.scale, 1, "as wide as they are") end
	surface.SetTextPos, surface.DrawText, _G.SLOT = setPos, drawT, nil
end)

check.run("test_cl_cmenu_items", function() -- items plan task 5
	fresh()
	local slots, ok = {}, true
	S.ItemRows = function() return { { id = 1, label = "Potion", state = 0 }, { id = 4, label = "Ether", state = 5, why = "nomp" } }, nil end
	S.ItemPick = function(slot) slots[#slots + 1] = slot; return ok, not ok and "full" or nil end
	m.cur = 3
	S.CMenuPress({ confirm = true }, "pad"); check.eq(m.page, "items"); check.eq(seen("CMENU open items src=pad"), true)
	local paint = hooks["HUDPaint/kh2sora_cmenu"]
	local n = polys; paint(); check.eq(polys > n, true, "drawn"); paint()
	local rowsWas = S.ItemRows
	S.ItemRows = function() return { { id = 1, label = "Potion", state = 6, why = "empty" } }, nil, true end
	n = polys; paint(); check.eq(polys > n, true, "states 1 and 6 are drawn"); S.ItemRows = rowsWas
	ok = false; S.CMenuPress({ confirm = true }, "pad"); check.eq(m.page, "items", "refused: stays open"); check.eq(sounds[#sounds], "error")
	check.eq(seen("CMENU pick slot1 ok=0 why=full src=pad"), true)
	ok = true; S.CMenuPress({ confirm = true }, "pad"); check.eq(slots[2], 1); check.eq(m.page, "top"); check.eq(m.cur, 1); check.eq(sounds[#sounds], "decide")
	m.cur = 3; S.CMenuPress({ confirm = true }, "key"); me.mode = "flinch"; think(); check.eq(m.page, "top", "a hit closes it")
	S.ItemRows, S.ItemPick = nil, nil
end)

check.run("test_cl_cmenu_items_bright", function() -- hud4 + items: the Items page has KH2's brighter art as the Drive page, and only once
	local HD, HS = S.HudDraw, require("kh2sora.core.hudseq")
	local T = require("kh2sora.core.kh2text")
	local C, want = { 1.9, 1.5, 1, 1 }, #T.lit(1.9, 1.5, 1)
	local seq0, lit0, poly0, quads0 = HD.seq, HD.lit, HD.poly, HS.quads
	local depth, lits, passes, bare, seen0, mat = 0, 0, 0, 0, {}, nil
	HS.quads = function(...)
		local qs, an = quads0(...)
		local out = {}
		for i, q in ipairs(qs) do out[i] = setmetatable({ c = { C, C, C, C }, blend = 0 }, { __index = q }) end
		return out, an
	end
	HD.seq = function(s, ag, ...) seen0[ag] = true; return seq0(s, ag, ...) end
	HD.lit = function(m0, sheet, p, x, y, u, c, blend, a, only) -- only 2 = the added passes of a part whose first pass came before
		check.eq(depth, 0, "no lit inside lit"); depth = 1; mat, lits = m0, lits + (only == 2 and 0 or 1)
		local r = lit0(m0, sheet, p, x, y, u, c, blend, a, only); depth = 0; return r
	end
	HD.poly = function(m0, ...) if depth > 0 then passes = passes + 1 elseif m0 == mat then bare = bare + 1 end return poly0(m0, ...) end
	local rows = { { id = 1, label = "Potion", state = 0 }, { id = 4, label = "Ether", state = 5, why = "nomp" } }
	local function page(name)
		fresh(); S.ItemRows = function() return rows end; m.cur, m.page, m.sub = name == "items" and 3 or 4, name, 1
		hooks["HUDPaint/kh2sora_cmenu"](); lits, passes, bare, seen0 = 0, 0, 0, {}; hooks["HUDPaint/kh2sora_cmenu"]()
		return lits, passes, bare
	end
	local ok, err = pcall(function()
		local l, p, b = page("items")
		check.eq(m.page, "items"); check.eq(l > 0, true, "its art goes through HudDraw.lit"); check.eq(want > 1, true)
		check.eq(p, l * want, "each part: KH2's passes, once"); check.eq(b, 0, "none past it")
		local own = 0
		for _, id in pairs(require("kh2sora.core.params").cmenuItems.value[1]) do own = own + (seen0[id] and 1 or 0) end
		check.eq(own >= 3, true, "the page's own groups: title, selected row, last row")
		l, p, b = page("drive"); check.eq(p, l * want, "the Drive page: the same rule"); check.eq(b, 0)
		cvars.kh2sora_test_hudbright = 0; l, p = page("items"); check.eq(p, l, "the test ConVar 0: one pass each")
	end)
	cvars.kh2sora_test_hudbright = 1; HD.seq, HD.lit, HD.poly, HS.quads, S.ItemRows = seq0, lit0, poly0, quads0, nil
	if not ok then error(err, 0) end
end)

check.run("test_cl_cmenu_fallback", function() -- a bake without the menu's parts: H1 stays, the menu and its input do not
	badMat = "hud/font"
	local K = KH2Sora; K.Hud = nil
	dofile("addon/kh2sora/lua/kh2sora/cl_hud.lua"); dofile("addon/kh2sora/lua/kh2sora/cl_cmenu.lua")
	logs = {}; me.kb, me.alive, me.mode = true, true, "idle"
	think(); think()
	check.eq(K.HudOn(), true, "gauges"); check.eq(K.CMenuActive(), false, "no menu")
	local n = 0
	for _, l in ipairs(logs) do if l == "CMENU fallback: material font" then n = n + 1 end end
	check.eq(n, 1, "one line")
end)

check.run("test_cl_cmenu_ownbuild", function() -- feature.ownbuild 1: the menu comes as soon as the server's hash does
	badMat = nil
	local K, HUD = KH2Sora, "kh2sora/gen/hud.lua"
	local function load(gen)
		K.Hud, K.GenLoad = nil, require("lib.genload_stub")(gen)
		logs = {}; me.kb, me.alive, me.mode, me.engine = true, true, "idle", false
		dofile("addon/kh2sora/lua/kh2sora/cl_hud.lua"); dofile("addon/kh2sora/lua/kh2sora/cl_cmenu.lua")
	end
	local gen = { ownbuild = true, mode = "own", hashes = {} }
	load(gen)
	for _ = 1, 5 do think(); hooks["HUDPaint/kh2sora_cmenu"]() end
	check.eq(K.CMenuActive(), false, "pending: no menu yet"); check.eq(seen("fallback"), false, "and no fallback line")
	K.CMenuPress({ confirm = true }, "pad") -- harmless meanwhile
	gen.hashes[HUD] = "00000000" -- another build than the server's: a drawn table is used all the same
	think(); polys = 0; hooks["HUDPaint/kh2sora_cmenu"]()
	check.eq(K.CMenuActive(), true, "late table: the menu"); check.eq(polys > 0, true, "drawn")
	check.eq(seen("GEN differ rel=" .. HUD), true, "GEN line"); check.eq(seen("HUD bake loaded"), true, "loaded")
	check.eq(K.CMenuPress({ confirm = true }, "pad").attack, true, "takes a press")
	load({ ownbuild = true, mode = "own", hashes = { [HUD] = "-" } }); think()
	check.eq(K.CMenuActive(), true, "the server has no HUD bake, this PC has")
	local read = file.Read
	file.Read = function() return nil end
	load({ ownbuild = true, mode = "own", hashes = { [HUD] = "00000000" } }); think(); think()
	file.Read = read
	check.eq(K.CMenuActive(), false, "no bake here: the server's is not used")
	check.eq(seen("HUD fallback: no hud bake (missing)"), true, "fallback line")
end)

-- magic task 9: the Magic page and the shortcut page
check.run("test_cl_cmenu_magic", function()
	KH2Sora.Hud, KH2Sora.GenLoad = nil, require("lib.genload_stub")() -- (the tests above loaded the files again)
	dofile("addon/kh2sora/lua/kh2sora/cl_hud.lua"); dofile("addon/kh2sora/lua/kh2sora/cl_cmenu.lua")
	m = KH2Sora.CMenu
	fresh()
	local rows, charge, picked, no = { { id = "fire", state = 0 }, { id = "cure", state = 2 } }, false, {}, nil
	S.MagicRows = function() return rows, charge end
	S.MagicPick = function(spell, src) picked[#picked + 1] = spell .. src; return no == nil, no end
	S.SpellName = function(s) return s == "fire" and "Firaga" or "Curaga" end
	local held, draw = false, function() hooks["HUDPaint/kh2sora_cmenu"]() end
	S.ShortcutHeld = function() return held end
	S.ShortcutRows = function() return { { name = "Firaga", state = 0 }, { state = 5 }, { name = "Curaga", state = 5 }, { name = "Thundaga", state = 2 } } end
	m.cur = 2
	S.CMenuPress({ right = true }, "pad"); check.eq(m.page, "magic", "open"); check.eq(seen("CMENU open magic src=pad"), true, "log")
	draw(); local p = polys; draw(); check.eq(polys > p, true, "drawn")
	S.SpellName = function() return "" end
	for _ = 1, 10 do draw() end
	local KT, D = require("kh2sora.core.kh2text"), S.Hud.data
	local function n(k)
		local c = 0
		for _, g in ipairs(KT.layout(D.font, D.labels[k].codes).glyphs) do if not g.missing then c = c + 1 end end
		return c
	end
	check.eq(drawn(draw)["kh2sora/hud/font"], (1 + #KT.passes(0xb4, 0xb4, 0xb4)) * n("cmd_attack") + (1 + #KT.passes(0xe6, 0xe6, 0xe6)) * n("cmd_magic"), "no words of the two rows under the page")
	S.SpellName = function(s) return s == "fire" and "Firaga" or "Curaga" end
	S.CMenuPress({ down = true }, "pad"); S.CMenuPress({ confirm = true }, "pad")
	check.eq(picked[1], "curepad", "the spell itself"); check.eq(m.page .. m.cur, "top1", "closed, on Attack"); check.eq(seen("CMENU pick cure ok=1 why=- src=pad"), true, "log")
	no = "charge"; m.cur, m.page, m.sub = 2, "magic", 1
	S.CMenuPress({ confirm = true }, "pad"); check.eq(m.page, "magic", "refused: stays open"); check.eq(sounds[#sounds], "error", "error")
	held = true; p = polys; draw(); check.eq(polys > p, true, "the shortcut page")
	local function icons(pad) -- how many of the shortcut rows' buttons come from KH2's icon sheet
		local mat, n, sm, dp = nil, 0, surface.SetMaterial, surface.DrawPoly
		surface.SetMaterial = function(x) mat = x end; surface.DrawPoly = function() if mat == S.Hud.mats.icon then n = n + 1 end end
		S.InputDevice = pad; draw(); surface.SetMaterial, surface.DrawPoly, S.InputDevice = sm, dp, nil
		return n
	end
	check.eq(icons("pad"), 4, "a pad's buttons"); check.eq(icons("keyboard"), 0, "keys: numbers")
	m.cur, m.page = 1, "top"
	local wheel = hooks["PlayerBindPress/kh2sora_cmenu"]
	check.eq(wheel(me, "invnext", true), true, "no weapon switch under the key"); check.eq(m.cur, 1, "and the hidden cursor stays")
	cmds.kh2sora_cmenu_down(); check.eq(m.cur, 1)
	held = false; draw(); wheel(me, "invnext", true); check.eq(m.cur, 2, "the wheel again")
	charge = true; m.page, m.cur = "top", 2
	S.CMenuPress({ confirm = true }, "pad"); check.eq(seen("CMENU pick magic ok=0 why=charge"), true, "MP Charge greys the row")
	S.MagicRows, S.MagicPick, S.SpellName, S.ShortcutHeld, S.ShortcutRows = nil, nil, nil, nil, nil
	fresh(); m.cur = 2; S.CMenuPress({ confirm = true }, "pad"); check.eq(seen("CMENU pick magic ok=0 why=grey"), true, "feature off")
end)

check.run("test_cl_cmenu_limit", function() -- limit task 11
	fresh()
	local charge = 0
	me.GetNW2Float = function(_, k) return k == "kh2sora_mpcharge" and charge or 0 end
	local was = _G.ROWS
	_G.ROWS = { { id = "sonic_rave", mp = 60 }, { id = "ragnarok", mp = 80, below = true }, { id = "revert", grey = false } }
	me.form = 3; think()
	local KT = require("kh2sora.core.kh2text"); S.Hud.data.labels.form_limit = { msg = 7, codes = { 0x2e }, text = "A" }; local said, lay = {}, KT.layout -- the second row says KH2's "Limit", not the form's longer name (its icon covered the end)
	KT.layout = function(f, t, ...) said[tostring(t)] = true; return lay(f, t, ...) end
	hooks["HUDPaint/kh2sora_cmenu"](); KT.layout = lay; check.eq(said.Limit, true, "the Limit row's text")
	S.CMenuDrive("key"); check.eq(m.page, "limit", "the Drive key opens the list"); check.eq(seen("CMENU open limit src=key"), true, "log")
	local p = polys; local ags, seq0 = {}, S.HudDraw.seq
	S.HudDraw.seq = function(s, ag, ...) ags[ag] = true; return seq0(s, ag, ...) end
	hooks["HUDPaint/kh2sora_cmenu"](); check.eq(polys > p, true, "drawn"); S.HudDraw.seq = seq0
	check.eq(ags[52] and ags[53] and ags[54] or false, true, "KH2's LIMIT title and rows (page 12)"); check.eq(ags[60] or ags[57] or false, false, "not Magic's")
	S.CMenuPress({ down = true }, "pad"); S.CMenuPress({ confirm = true }, "pad")
	check.eq(picks[1], "ragnarok", "stage 1's pick path"); check.eq(m.page .. m.cur, "top1"); check.eq(sounds[#sounds], "decide")
	m.cur = 4; S.CMenuPress({ confirm = true }, "pad"); check.eq(picks[2], "revert")
	charge = 0.5; m.cur = 2; S.CMenuPress({ confirm = true }, "pad"); check.eq(seen("CMENU pick limit ok=0 why=charge"), true)
	charge = 0; S.CMenuPress({ right = true }, "pad"); check.eq(m.page, "limit"); me.form = 0; think(); check.eq(m.page, "top", "Revert closes it")
	_G.ROWS, me.GetNW2Float = was, nil
end)

check.run("test_cl_cmenu_limit_shortcuts", function() -- D-LIM-23: L1 in Limit Form: a row brings its own button, in KH2's order
	fresh()
	local Gl, given, slots = require("kh2sora.core.glyph"), nil, {}
	local cell0, was = Gl.slot_cell, _G.ROWS
	_G.ROWS = { { id = "sonic_rave", mp = 60 }, { id = "revert", grey = false } }
	me.form, me.GetNW2Float = 3, function() return 0 end
	S.ShortcutHeld = function() return true end
	S.ShortcutRows = function(rows)
		given = rows
		return { { name = "a", state = 0, slot = 4 }, { name = "b", state = 2, slot = 1 }, { name = "c", state = 5, slot = 2 }, { name = "d", state = 0, slot = 3 } }
	end
	Gl.slot_cell = function(b, dev, i) slots[#slots + 1] = i; return cell0(b, dev, i) end
	S.InputDevice = "pad"
	now = now + 1; hooks["HUDPaint/kh2sora_cmenu"]()
	check.eq(table.concat(slots, " "), "4 1 2 3", "Circle, Triangle, Square, Cross"); check.eq(given, _G.ROWS, "the rows the menu has read already")
	S.ShortcutRows = function() return { { name = "a", state = 0 }, { state = 5 }, { name = "c", state = 0 }, { name = "d", state = 0 } } end
	slots = {}; me.form = 0; hooks["HUDPaint/kh2sora_cmenu"](); check.eq(table.concat(slots, " "), "1 2 3 4", "his spells: as before")
	Gl.slot_cell, _G.ROWS, me.GetNW2Float = cell0, was, nil
	S.ShortcutHeld, S.ShortcutRows, S.InputDevice = nil, nil, nil
end)

check.run("test_cl_cmenu_boss_rows_plain", function() -- PUBLIC DP 294 s: while the boss has the menu: no icon, no cursor
	fresh()
	local P = S.Hud.data.pieces.cmenu
	local was = { P.ag_cursor, P.ag_icon_frame }
	P.ag_cursor, P.ag_icon_frame = "cursor", "frame" -- (the fixture has one number for all)
	local function ags()
		local t, seq0 = {}, S.HudDraw.seq
		S.HudDraw.seq = function(s, ag, ...) t[ag] = true; return seq0(s, ag, ...) end
		hooks["HUDPaint/kh2sora_cmenu"](); S.HudDraw.seq = seq0
		return t
	end
	local a = ags(); check.eq(a[P.ag_cursor] and a[P.ag_icon_frame] and a[P.ag_row_sel], true, "Attack: both")
	S.BossTop = function() return { 104, 104, 672, 104 }, { "?", "?", "The End", "?" } end
	a = ags(); check.eq(a[P.ag_row_sel], true); check.eq(a[P.ag_cursor], nil, "cursor"); check.eq(a[P.ag_icon_frame], nil, "icon")
	S.BossTop = nil
	a = ags(); check.eq(a[P.ag_cursor] and a[P.ag_icon_frame], true, "Attack again")
	P.ag_cursor, P.ag_icon_frame = was[1], was[2]
end)

check.run("test_cl_cmenu_drive_dim_live", function() -- D-HUD-65: at once with the gauge and with the last blow
	fresh()
	local CM, was, over, waits, pts0 = require("kh2sora.core.cmenu"), _G.ROWS, false, false, me.GetDrivePts
	local pts, seen = 300, nil
	me.GetDrivePts = function() return pts end
	S.DriveRows = function() return { { id = "valor", grey = pts < 300, why = pts < 300 and "bars" or nil } } end
	S.FightOver = function() return over and not waits end -- (sh_soradown.lua)
	local rows0 = CM.rows
	CM.rows = function(...) local r = rows0(...) seen = r[4].state return r end
	local function paint() hooks["HUDPaint/kh2sora_cmenu"]() return seen end
	local a = paint(); pts = 100; local b = paint(); pts = 300; local c = paint()
	over, waits = true, true; local d = paint(); waits = false; local e = paint(); over = false; local f = paint()
	CM.rows, S.FightOver, me.GetDrivePts = rows0, nil, pts0
	S.DriveRows = function() return _G.ROWS end
	check.eq(("%d%d%d%d%d%d"):format(a, b, c, d, e, f), "010010", "full, low, full, beaten but not drawn yet, drawn, over")
end)

check.run("test_cl_cmenu_anew", function() -- after a boss's start scene (cl_boss.lua, cl_hud.lua HudAnew): its groups begin again, the page and the cursor stay
	fresh()
	local HS, n = require("kh2sora.core.hudseq"), 0
	local restart0 = HS.restart
	local function frame() n = 0; hooks["HUDPaint/kh2sora_cmenu"](); return n end
	HS.restart = function(...) n = n + 1; return restart0(...) end
	frame(); m.cur = 3; frame(); check.eq(frame(), 0, "it runs on")
	S.HudCut = function() return true end
	S.CMenuAnew(); frame(); local n1 = n; check.eq(n1 + frame() >= 3, true, "back, title, cursor: " .. n); check.eq(m.cur, 3); check.eq(frame(), 0, "once")
	HS.restart = restart0
end)

-- EXE, table EXE: made anew, the menu's frame builds itself up (DATA comw ag 7, once) and nothing else of the menu is there, until that is over, or all that comes
-- is cut short (cl_hud.lua HudCut: tests/test_cl_hudmesh.lua); then the frame's own group and the title's coming (ag 17), then the title as always
check.run("test_cl_cmenu_opening", function()
	fresh()
	local D, bake = S.HudDraw, S.HudBake("command")
	local P = S.Hud.data.pieces.cmenu
	local run, slot0 = D.run, _G.SLOT
	local HS = require("kh2sora.core.hudseq")
	local n7, n17 = HS.length(bake, "command", 7), HS.length(bake, "command", 17)
	local seen, cut, asked = {}, false, nil
	D.run = function(seq, ag, ...) if seq == "command" then seen[#seen + 1] = ag end return run(seq, ag, ...) end
	S.HudCut = function(page) asked = page return cut or page end
	local function frame() seen = {}; now = now + 1 / 60; hooks["HUDPaint/kh2sora_cmenu"](); return table.concat(seen, " ") end
	local function has(ag) for _, a in ipairs(seen) do if a == ag then return true end end return false end
	local function menu(why) frame(); check.eq(has(7), false, why); check.eq(has(P.ag_back) and has(17), true, why .. ": the title comes"); if P.ag_title ~= P.ag_back then check.eq(has(P.ag_title), false, why) end end
	_G.SLOT = nil
	for _ = 1, n17 + 2 do frame() end
	frame(); check.eq(has(P.ag_back) and has(P.ag_title), true, "as always")
	S.CMenuAnew(); local n = 0
	repeat n = n + 1; local s = frame() until s ~= "7" or n > 400
	check.eq(math.abs(n - n7) <= 2, true, "to its end: " .. n .. " of " .. n7); check.eq(has(P.ag_back) and has(17), true, table.concat(seen, " "))
	for _ = 1, n17 + 2 do frame() end
	check.eq(has(17), false); check.eq(has(P.ag_title), true, "then the title as always")
	S.CMenuAnew(); cut = true; check.eq(frame(), "7", "its first picture is always there"); menu("cut short"); cut = false
	S.CMenuAnew(); frame(); if n7 > 3 then check.eq(frame(), "7"); check.eq(asked, false) end
	m.page = "drive"; frame(); check.eq(has(7), false, "a page is open"); check.eq(asked, true); m.page = "top"
	if not os.getenv("KH2SORA_HUD_GEN") then -- (the fixture's looks have no such groups)
		cvars.kh2sora_cmd_style = "zz0"; think(); S.CMenuAnew(); frame(); check.eq(has(P.ag_back) and has(P.ag_title) and not has(7), true, "a build without it: as before")
		cvars.kh2sora_cmd_style = nil; think()
	end
	D.run, S.HudCut, _G.SLOT = run, nil, slot0
end)

check.run("test_cl_cmenu_drive_rows_fresh", function() -- the rows as cl_drive.lua makes them (core/drivemenu.lua): what they hang on changes, and the menu shows it
	fresh()
	local CM, DM, pts0 = require("kh2sora.core.cmenu"), require("kh2sora.core.drivemenu"), me.GetDrivePts
	local pts, scene, waits, battle, valor, has, seen = 900, nil, false, false, true, true, nil
	me.GetDrivePts = function() return pts end
	-- (sh_soradown.lua's own rule)
	S.BossScene, S.BossFinishWaits = function() return scene end, function() return waits end
	dofile("addon/kh2sora/lua/kh2sora/sh_soradown.lua")
	S.DriveRows = function()
		local off = { valor = valor, wisdom = false, limit = false, master = false, final = false }
		return DM.rows({ form = me.form, bars = math.floor(pts / 100), built = { valor = has }, enabled = off, battle = battle, over = S.FightOver(me) })
	end
	local rows0 = CM.rows
	CM.rows = function(...) local r = rows0(...) seen = r[4].state return r end
	local out = {}
	local function paint(dt) now = now + (dt or 0.007) hooks["HUDPaint/kh2sora_cmenu"]() out[#out + 1] = seen end
	paint() -- 1: a full gauge
	scene, waits, pts = 0, true, 850; paint() -- 2: beaten on the server, its points are here, the blow is not drawn yet
	waits = false; paint() -- 3: drawn
	pts = 900; paint() -- 4: more points in the scene
	scene = nil; paint() -- 5: the fight is won and over: white at once
	valor = false; has = true; paint(0.2); valor = true; paint(0.2) -- 6, 7: a setting (no row at all: nothing to dim), and back
	has = false; paint(0.2); has = true; paint(0.2) -- 8, 9: its models are not there yet
	me.form, battle = 6, true; paint(); battle = false; paint(0.2) -- 10, 11: Anti Form: Revert is grey while the battle lasts
	CM.rows, S.FightOver, S.DownT0, S.BossScene, S.BossFinishWaits, me.GetDrivePts, me.form = rows0, nil, nil, nil, nil, pts0, 0
	S.DriveRows = function() return _G.ROWS end
	check.eq(table.concat(out, " "), "0 0 1 1 0 0 0 1 0 5 0")
end)

check.run("on the skateboard: KH2's three commands with the buttons, no input to the menu, the wheel changes no weapon; an open page closes; off: his four", function()
	fresh()
	local ride, real = "board_roll", S.BoardMode
	local CM, rows0, got = require("kh2sora.core.cmenu"), nil, nil
	m.cur, m.page = 4, "drive"
	S.BoardMode = function() return ride end
	hooks["Think/kh2sora_cmenu"](); check.eq(m.page, "top"); check.eq(seen("CMENU reset why=board"), true)
	check.eq(S.CMenuActive(), true, "drawn"); check.eq(S.CMenuTakes(), false)
	rows0 = CM.rows
	CM.rows = function(...) got = rows0(...) return got end
	for _, dev in ipairs({ "pad", "keyboard" }) do
		S.InputDevice = dev
		for mode, first in pairs({ board_roll = "Heelflip", board_jump = "360° Spin", board_grind = "360° Spin", board_flip = "Heelflip" }) do
			ride, polys = mode, 0; now = now + 0.02; hooks["HUDPaint/kh2sora_cmenu"](); check.eq(#got, 3, mode); check.eq(got[1].label, first); check.eq(polys > 0, true)
		end
	end
	S.ShortcutHeld, S.ShortcutRows = function() return true end, function() error("no shortcuts on the board") end
	hooks["HUDPaint/kh2sora_cmenu"](); S.ShortcutHeld, S.ShortcutRows = nil, nil
	check.eq(hooks["PlayerBindPress/kh2sora_cmenu"](me, "invnext", true), true, "swallowed"); check.eq(m.cur, 1)
	cmds.kh2sora_cmenu_confirm(); check.eq(S.CMenuTakeAttack(), false)
	check.eq(S.CMenuDrive("cmd"), true); check.eq(m.page, "top"); check.eq(seen("refused src=cmd why=board"), true)
	ride = nil; now = now + 0.02; hooks["HUDPaint/kh2sora_cmenu"](); check.eq(#got, 4); check.eq(S.CMenuTakes(), true)
	CM.rows, S.BoardMode, S.InputDevice = rows0, real, nil
end)

check.run("the gestures' page: D-pad Left, drawn with KH2's own rows, a pick, a refusal with its reason, a hit closes it whole; off: as before", function()
	fresh()
	local CM, GM = require("kh2sora.core.cmenu"), require("kh2sora.core.gesturemenu")
	local LIST, v = require("kh2sora.core.gesture").LIST, GM.new()
	local built, picked, told, no = { wave = true, hi = true, sit = true }, {}, {}, nil
	S.CMenuPress({ left = true }, "pad"); check.eq(m.page, "top"); check.eq(#sounds, 0, "without gestures: nothing")
	S.GestureRows = function() return GM.fill(v, LIST, built, no, nil) end
	S.GestureChoose = function(id, src) picked[#picked + 1] = id .. " " .. src return no == nil, no end
	S.GestureTell = function(w) told[#told + 1] = w end
	local n, seq0, P = 0, S.HudDraw.seq, S.Hud.data.pieces.cmenu
	local title0 = P.ag_title
	local function paint() polys = 0; now = now + 0.02; hooks["HUDPaint/kh2sora_cmenu"](); check.eq(polys > 0, true) end
	S.CMenuPress({ left = true }, "pad"); check.eq(m.second, true); paint(); check.eq(sounds[1], "page"); m.cur = 3
	S.CMenuPress({ confirm = true }, "pad"); check.eq(m.page, "gestures"); paint(); check.eq(sounds[2], "submenu")
	P.ag_title = "title" -- (the fixture has one number for all; the top page's own runs already)
	S.HudDraw.seq = function(s, ag, ...) if ag == "title" then n = n + 1 return nil end return seq0(s, ag, ...) end
	S.CMenuPress({ confirm = true }, "pad"); check.eq(m.page, "gestgroup"); paint()
	S.HudDraw.seq, P.ag_title = seq0, title0
	check.eq(n, 1, "the menu's own title over the page: KH2 has none for it")
	S.CMenuPress({ down = true }, "pad"); S.CMenuPress({ attack_key = true }, "key"); check.eq(picked[1], "hi key"); check.eq(m.page, "top"); check.eq(#picks, 0, "not the Drive menu's")
	check.eq(seen("CMENU pick hi ok=1 why=- src=key"), true); paint()
	no = "air"; check.eq(m.second, true, "it stays"); m.cur = 3; S.CMenuPress({ confirm = true }, "pad"); S.CMenuPress({ confirm = true }, "pad"); S.CMenuPress({ confirm = true }, "pad")
	check.eq(told[1], "air", "the reason once"); check.eq(#told, 1); check.eq(#picked, 1); check.eq(m.page, "gestgroup"); check.eq(sounds[#sounds], "error"); paint()
	me.mode = "flinch"; hooks["Think/kh2sora_cmenu"](); check.eq(m.page, "top"); check.eq(seen("CMENU reset why=hit"), true); me.mode = "idle"; hooks["Think/kh2sora_cmenu"]()
	CM.first(m); check.eq(S.CMenuGestures("cmd"), true); check.eq(m.page, "gestures"); check.eq(S.CMenuGestures("cmd"), true); check.eq(m.page, "top")
	built = {}; S.CMenuGestures("cmd"); check.eq(told[#told], "nobuild"); check.eq(m.page, "top")
	me.engine, no = true, "water"; S.GestureWhy = function() return no end
	check.eq(S.CMenuGestures("cmd"), true); check.eq(told[#told], "water", "in the water: why"); check.eq(m.page, "top"); me.engine = false
	me.kb = false; check.eq(S.CMenuGestures("cmd"), false, "the menu is off")
	S.GestureRows, S.GestureChoose, S.GestureTell, S.GestureWhy = nil, nil, nil, nil
	fresh()
end)

check.run("the gestures' rows are asked for at a press and while their page is open, not on every picture", function()
	fresh()
	local n = 0
	S.GestureRows = function() n = n + 1 return { { id = "Greetings", label = "Greetings", state = 0, rows = { { id = "wave", label = "Wave", state = 0 } } } } end
	for _ = 1, 5 do now = now + 0.02; hooks["HUDPaint/kh2sora_cmenu"]() end
	check.eq(n, 0); S.CMenuPress({ left = true }, "pad"); check.eq(n, 1); hooks["HUDPaint/kh2sora_cmenu"](); check.eq(n, 2)
	S.GestureRows = nil
	fresh()
end)

check.run("Limit on the second page: its list, a pick calls Trinity once, a grey row says why, without the glue one log line; no key press leaks", function()
	fresh()
	local TM, HD = require("kh2sora.core.trinmenu"), S.HudDraw
	local v, no, picked, told, drawn, seq0 = TM.new(), nil, 0, {}, {}, HD.seq
	S.TrinityRows = function() return TM.fill(v, no, false) end
	S.TrinityChoose = function() picked = picked + 1 return true end
	S.TrinityTell = function(w) told[#told + 1] = w end
	HD.seq = function(s, ag, ...) drawn[ag] = (drawn[ag] or 0) + 1 return seq0(s, ag, ...) end
	local function paint(dt) drawn = {}; frame = dt or 1 / 60; now = now + frame; hooks["HUDPaint/kh2sora_cmenu"](); frame = 1 / 60 end
	S.CMenuPress({ left = true }, "pad"); m.cur = 2; paint(); check.eq(drawn[38], nil); check.eq(drawn[40], nil, "the empty row: no picture")
	m.cur = 4; paint(); check.eq(drawn[40], 1, "Limit's own")
	S.CMenuPress({ confirm = true }, "pad"); check.eq(m.page, "limits"); paint(); check.eq(drawn[56], 1); check.eq(drawn[53], 1)
	S.CMenuPress({ attack_key = true }, "key"); check.eq(picked, 1); check.eq(m.page .. m.cur, "top1"); check.eq(m.second, true); check.eq(seen("CMENU pick trinity ok=1 why=- src=key"), true); check.eq(#picks, 0); paint()
	no = "duel"; m.cur = 4; S.CMenuPress({ right = true }, "pad"); S.CMenuPress({ confirm = true }, "pad"); check.eq(told[1], "duel"); check.eq(picked, 1); check.eq(sounds[#sounds], "error")
	check.eq(S.CMenuLimits("cmd"), true); check.eq(m.page, "top")
	no = "ability"; S.CMenuLimits("cmd"); check.eq(told[2], "ability"); check.eq(m.page, "top")
	no, logs = nil, {}; S.TrinityChoose = function() return false, "noask" end; S.CMenuLimits("cmd"); logs = {}; S.CMenuPress({ confirm = true }, "pad")
	check.eq(#logs, 1); check.eq(logs[1], "CMENU pick trinity ok=0 why=noask src=pad")
	me.engine = true; hooks["Think/kh2sora_cmenu"](); S.TrinityWhy = function() return "battle" end; S.CMenuLimits("cmd"); check.eq(told[#told], "battle"); me.engine = false
	me.kb = false; check.eq(S.CMenuLimits("cmd"), false)
	HD.seq = seq0; S.TrinityRows, S.TrinityChoose, S.TrinityTell, S.TrinityWhy = nil, nil, nil, nil
	fresh()
end)

check.run("Trinity Limit runs: the wide Stop in Limit's place, chosen once, the cursor then on Attack; at time 0 the usual row", function()
	fresh()
	local HD, stops, n, drawn, seq0 = S.HudDraw, true, 0, {}, S.HudDraw.seq
	S.TrinityRows = function() return {}, "limit" end
	S.TrinityStops, S.TrinityStop = function() return stops end, function() n = n + 1 return true end
	HD.seq = function(s, ag, ...) drawn[ag] = (drawn[ag] or 0) + 1 return seq0(s, ag, ...) end
	local function paint() drawn = {}; now = now + frame; hooks["HUDPaint/kh2sora_cmenu"]() end
	S.CMenuPress({ left = true }, "pad"); paint(); check.eq(drawn[54], 1, "the long row"); check.eq(drawn[53], nil)
	m.cur = 4; paint(); check.eq(drawn[53], 1); check.eq(drawn[54], nil); check.eq(drawn[40], nil, "no picture of Limit's")
	S.CMenuPress({ confirm = true }, "pad"); check.eq(n, 1); check.eq(m.cur, 1); check.eq(m.second, true); check.eq(sounds[#sounds], "decide"); check.eq(seen("CMENU pick trinstop ok=1"), true)
	stops = false; paint(); check.eq(drawn[54], nil); m.cur = 4; S.CMenuPress({ confirm = true }, "pad"); check.eq(n, 1); check.eq(sounds[#sounds], "error")
	HD.seq = seq0; S.TrinityRows, S.TrinityStops, S.TrinityStop = nil, nil, nil
	fresh()
end)

check.run("the title runs once when the page turns, then the usual one; a look without that group keeps the usual one", function()
	fresh()
	local HD, P, D = S.HudDraw, S.Hud.data.pieces.cmenu, require("kh2sora.core.huddata")
	local seq0, title0, has0, ags = HD.seq, P.ag_title, D.has, {}
	P.ag_title = 1
	S.TrinityRows = function() return { { id = "trinity", label = "Trinity", state = 0 } } end
	local run0 = HD.run -- (in the real data the title scrolls: HudDraw.run)
	local function saw(s, ag) if s == "command" and (ag == 1 or ag == 19) then ags[#ags + 1] = ag end end
	HD.seq = function(s, ag, ...) saw(s, ag) return seq0(s, ag, ...) end
	HD.run = function(s, ag, ...) saw(s, ag) return run0(s, ag, ...) end
	local function paint(dt) ags = {}; frame = dt; now = now + dt; hooks["HUDPaint/kh2sora_cmenu"](); frame = 1 / 60; return ags[1] end
	local function long() for _ = 1, 160 do paint(1 / 60) end end
	me.kb = false; paint(1 / 60); me.kb = true
	check.eq(paint(1 / 60), 1); S.CMenuPress({ left = true }, "pad"); check.eq(paint(1 / 60), 19); check.eq(paint(1 / 60), 19, "it runs"); long(); check.eq(paint(1 / 60), 1)
	S.CMenuPress({ left = true }, "pad"); check.eq(paint(1 / 60), 19, "and back")
	long(); D.has = function() return false end; S.CMenuPress({ left = true }, "pad"); check.eq(paint(1 / 60), 1)
	HD.seq, HD.run, P.ag_title, D.has, S.TrinityRows = seq0, run0, title0, has0, nil
	me.kb = false; hooks["HUDPaint/kh2sora_cmenu"](); fresh()
end)

check.run("the host switches them off while the page is open: it closes with KH2's sound; the second page goes; he dies: the first page", function()
	fresh()
	local on = true
	S.GestureRows = function() if on then return { { id = "Greetings", label = "Greetings", state = 0, rows = { { id = "wave", label = "Wave", state = 0 } } } } end end
	S.CMenuPress({ left = true }, "pad"); m.cur = 3; S.CMenuPress({ confirm = true }, "pad"); hooks["Think/kh2sora_cmenu"](); check.eq(m.page, "gestures")
	on = false; hooks["Think/kh2sora_cmenu"](); check.eq(m.page .. m.cur, "top1"); check.eq(sounds[#sounds], "cancel"); check.eq(seen("CMENU reset why=empty"), true)
	hooks["HUDPaint/kh2sora_cmenu"](); check.eq(m.second, false)
	on = true; S.CMenuPress({ left = true }, "pad"); me.alive = false; hooks["Think/kh2sora_cmenu"](); check.eq(m.second, false)
	S.GestureRows = nil; fresh()
end)

check.run("test_cl_cmenu_attack_row_taken", function() -- org4 B3, FOOTAGE (Xaldin): "Jump" and its number in Attack's row, the cursor before it, no icon; one: no number
	fresh()
	local P = S.Hud.data.pieces.cmenu
	local was = { P.ag_cursor, P.ag_icon_frame }
	P.ag_cursor, P.ag_icon_frame = "cursor", "frame"
	local function look()
		local t, seq0, rows0, CM, rows = {}, S.HudDraw.seq, nil, require("kh2sora.core.cmenu"), nil
		rows0 = CM.rows; CM.rows = function(...) rows = rows0(...) return rows end
		S.HudDraw.seq = function(s, ag, ...) t[ag] = true; return seq0(s, ag, ...) end
		texts = {}; hooks["HUDPaint/kh2sora_cmenu"](); S.HudDraw.seq, CM.rows = seq0, rows0
		return t, rows[1]
	end
	S.BossAttack = function() return { 647, 3, "Jump" } end
	local t, r = look(); check.eq(t.cursor, true); check.eq(t.frame, nil); check.eq(r.label .. r.count, "Jump3")
	S.BossAttack = nil
	t, r = look(); check.eq(t.cursor and t.frame, true); check.eq(r.id, "attack")
	P.ag_cursor, P.ag_icon_frame = was[1], was[2]
end)

check.run("each group of the menu, its rows and the settings' preview tell what scrolls how long they have been there, past their loops (D-BOSS-521)", function()
	fresh()
	local D, seen0, run = S.HudDraw, {}, S.HudDraw.run
	local data = S.HudBake("command")
	local HudSeq = require("kh2sora.core.hudseq")
	D.run = function(seq, ag, f, clock, ...) -- the clock of a group with a loop, at its latest
		check.eq(f <= math.floor(clock), true, "its picture's frame is never ahead of it")
		if HudSeq.length(data, seq, ag) > 0 then seen0[ag] = math.max(seen0[ag] or 0, clock) end
		return run(seq, ag, f, clock, ...)
	end
	for _ = 1, 1100 do now = now + frame; hooks["HUDPaint/kh2sora_cmenu"]() end -- (the real title turns once first, 97 frames)
	local P = S.Hud.data.pieces.cmenu
	for _, k in ipairs({ "ag_back", "ag_title", "ag_row_sel", "ag_row" }) do check.eq((seen0[P[k]] or 0) > 850, true, k .. " " .. tostring(seen0[P[k]])) end
	seen0 = {}
	check.eq(S.CMenuPreview(300, 300), true) check.eq((seen0[P.ag_back] or 0) > 850, true, "the preview")
	D.run = run
end)
