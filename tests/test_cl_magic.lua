-- cl_magic.lua (magic task 9) under small GMod stubs, with the real cl_sound.lua-free cores: what a press may do, the shortcut list,
-- and what three clients' worth of Soras' rings start, move, sound and stop. Made-up elements; magi rows from tests/fixtures.
local check = require("lib.check")
local ref = require("fixtures.magic_ref")
local Spells = require("kh2sora.core.spells")
Spells.Magic.set_data(ref) -- (require shares the instance with cl_magic.lua)
local FxPack = require("kh2sora.core.fxpack")

local VM = {}
VM.__index = VM
local function V(x, y, z) return setmetatable({ x = x, y = y, z = z }, VM) end
VM.__add = function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
local now, first = 100, true
local cvars = {}
local function cv(n)
	return { GetBool = function() return (tonumber(cvars[n]) or 0) ~= 0 end, GetInt = function() return tonumber(cvars[n]) or 0 end,
		GetString = function() return tostring(cvars[n] or "") end }
end
local hooks, cmds, logs, sounds, ui, drawn, sprites, texts = {}, {}, {}, {}, {}, {}, 0, {}
_G.CLIENT, _G.Vector, _G.GetConVar, _G.CreateClientConVar = true, V, cv, cv
local recv, msg = {}, nil
_G.net = { Receive = function(n, fn) recv[n] = fn end, ReadFloat = function() return table.remove(msg, 1) end }
_G.net.ReadUInt, _G.net.ReadEntity = _G.net.ReadFloat, function() return table.remove(msg, 1) or nil end
_G.Color = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
_G.hook = { Add = function(ev, name, fn) hooks[ev .. "/" .. name] = fn end }
_G.concommand = { Add = function(n, fn) cmds[n] = fn end }
_G.IsValid = function(e) return e ~= nil and e ~= false and not e.gone end
_G.UnPredictedCurTime, _G.CurTime, _G.SysTime = function() return now end, function() return now end, function() return 0 end
_G.IsFirstTimePredicted = function() return first end
_G.ScrW, _G.ScrH = function() return 1920 end, function() return 1080 end
_G.TEXT_ALIGN_LEFT, _G.TEXT_ALIGN_CENTER = 0, 1
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.surface = { SetDrawColor = function() end, DrawRect = function() end, DrawOutlinedRect = function() end }
_G.draw = { SimpleText = function(t) texts[#texts + 1] = t end }
_G.render = { SetMaterial = function() end, DrawSprite = function() sprites = sprites + 1 end }
_G.Material = function() return {} end
_G.util = { Decompress = function(s) return s end }
local packFile = "pack"
_G.file = { Read = function(p) return p == "magic.dat" and packFile or nil end, Exists = function(p) return p == "magic.dat" and packFile ~= nil end }

-- the elements: 60 frames each, one vertex batch; the real pack format is core/fxpack.lua's own test's
local elems = {}
local function elem(n, frames)
	elems[n] = { frames = {} }
	for i = 1, frames do elems[n].frames[i] = { batches = { { verts = { 0, 0, 0 } } } } end
end
local IDX = { magic = {}, packs = { magic = { file = "magic.dat" } } }
for kind, n in pairs({ fire = 5, blizzard = 2, thunder = 3, cure = 3 }) do
	IDX.magic[kind] = { [1] = { elements = {}, glow = {} } }
	for i = 1, n do IDX.magic[kind][1].elements[i] = kind .. "_1." .. i; elem(kind .. "_1." .. i, 60) end
end
IDX.magic.fire[1].glow[56] = "fire_1.0~22"; elem("fire_1.0~22", 60)
FxPack.index = function(s) return s == "pack" and {} or nil end
FxPack.element = function(_, n) return elems[n], elems[n] == nil and "none" or nil end
local FXP = require("kh2sora.core.fxplay")

local function player(i, mode)
	local p = { i = i, nw = {}, pos = V(i * 100, 0, 0), mode = mode or "idle", form = 0, kb = true, sora = true }
	function p:EntIndex() return self.i end
	function p:GetPos() return self.pos end
	function p:GetAngles() return { y = 0 } end
	function p:IsDormant() return self.dorm == true end
	function p:Alive() return not self.dead end
	function p:GetMode() return self.mode end
	function p:GetKS_form() return self.form end
	function p:GetNW2Int(k, d) return self.nw[k] or d end
	p.GetNW2Float, p.GetNW2String = p.GetNW2Int, p.GetNW2Int
	return p
end
local me, two, three = player(1), player(2), player(3)
_G.player = { GetAll = function() return { me, two, three } end }
_G.LocalPlayer = function() return me end
local idxOn = IDX
_G.FLOWS = setmetatable({}, { __mode = "k" })
_G.KH2Sora = {
	Log = function(f, ...) logs[#logs + 1] = string.format(f, ...) end,
	IsSora = function(p) return p.sora end, HasKeyblade = function(p) return p.kb end, EngineMoves = function(p) return p.engine == true end,
	GenLoad = { when = function(_, _, _, fn) fn(ref) end, read = function() return idxOn, idxOn == nil and "missing" or nil end },
	Sound = { play_ui = function(n) ui[#ui + 1] = n end, spell_sound = function(e) return e:find("blizzard_1.2") and nil or 6 end,
		play_spell = function(at, e) sounds[#sounds + 1] = e .. "@" .. (at.i or "point") end },
	AnimPick = { mode_name = function(m) return m end }, Anim = function(p) return p.pick end,
	FX = { draw = function(l) drawn = {}; for _, f in ipairs(l) do drawn[#drawn + 1] = f end end,
		-- merge with fxsmooth: one decode budget per frame with cl_fx.lua, its pack reader, its flows
		budget = function(ms) return math.min(ms, _G.FXLEFT or 2.2) end, spent = function() end,
		flow_ahead = function(e) _G.FLOWS[e] = true end, origin = function(p) return p.org or p:GetPos() end, place = function(p) return p:GetPos() end,
		pack_file = function(p) return p == "magic.dat" and packFile and { size = 4, read = function() return packFile end,
			close = function() _G.CLOSED = true end } or nil end },
}
local S = KH2Sora
local function load()
	dofile("addon/kh2sora/lua/kh2sora/cl_magic.lua")
end
local pictures = 0
_G.FrameNumber = function() return pictures end
local function frame(dt)
	pictures = pictures + 1
	now = now + (dt or 1 / 60)
	hooks["Think/kh2sora_magic"]()
	drawn, sprites = {}, 0
	hooks["PostDrawTranslucentRenderables/kh2sora_magic"](false, false, false)
end
local function fresh()
	cvars = { kh2sora_feature_magic = 1, kh2sora_magic_level = 1, kh2sora_feature_fx = 1, kh2sora_debug_fx = 1, kh2sora_debug_move = 1,
		kh2sora_magic_shortcuts = "fire,blizzard,none,cure" }
	for i, p in ipairs({ me, two, three }) do
		p.nw, p.mode, p.form, p.kb, p.sora, p.engine, p.dead, p.dorm, p.gone, p.pick, p.pos =
			{ kh2sora_mp = 100, kh2sora_mpmax = 100 }, "idle", 0, true, true, false, false, false, nil, nil, V(i * 100, 0, 0)
	end
	idxOn, packFile = IDX, "pack"
	load()
	frame()
	logs, sounds, ui, texts = {}, {}, {}, {}
end
local function seen(s)
	local n = 0
	for _, l in ipairs(logs) do if l:find(s, 1, true) then n = n + 1 end end
	return n
end
local serial = 0
local function cast(p, kind, o)
	o = o or {}
	serial = serial + 1
	local str = Spells.pack({ serial = serial, kind = kind, lv = 1, fin = false, air = o.air, start = o.pos or { x = 0, y = 70, z = 0 }, yaw = 0 }, o.t or now)
	p.nw["kh2sora_spell" .. (o.slot or 1)] = str
	return serial, str
end
local function names()
	local t = {}
	for _, f in ipairs(drawn) do t[#t + 1] = f.elem end
	table.sort(t)
	return table.concat(t, " ")
end

check.run("cl_magic_gives: his spells in a boss's list are not drawn again in that picture, in the next one they are (D-BOSS-570)", function()
	fresh() local seen_ = 0 S.FX.sight = function() seen_ = seen_ + 1 end
	check.eq(S.FxGives.magic(), nil, "none runs")
	cast(me, "fire") for _ = 1, 6 do frame() end
	local n = #drawn check.eq(n > 0, true)
	local first = 0 S.BossFxFirst = function() first = first + 1 end
	pictures, drawn = pictures + 1, {} check.eq(#S.FxGives.magic(), n) check.eq(seen_, 1) check.eq(S.FxGives.magic(), nil, "once")
	hooks["PostDrawTranslucentRenderables/kh2sora_magic"](false, false, false) check.eq(#drawn, 0) check.eq(first, 1)
	frame() check.eq(#drawn, n) S.BossFxFirst, S.FX.sight = nil, nil
end)

check.run("cl_magic_press", function()
	fresh()
	local taps = 0
	S.BossIntroPress = function() taps = taps + 1 end -- D-BOSS-32: a spell ends the boss fight's intro camera
	check.eq(S.MagicCast(1, "pad"), true); check.eq(S.TakeCast(), 1)
	check.eq(taps, 1, "told the intro camera"); S.BossIntroPress = nil
	check.eq(S.TakeCast(), 0, "once (cl_input.lua's sender repeats it)")
	check.eq(seen("SCUT 1 spell=fire state=0 src=pad"), 1)
	check.eq(S.MagicCast(3, "pad"), false, "an empty slot"); check.eq(ui[1], "error"); check.eq(S.TakeCast(), 0)
	me.nw.kh2sora_mp = 1; check.eq(S.MagicCast(1, "pad"), true, "below the cost: KH2 casts"); check.eq(seen("state=2"), 1); S.TakeCast()
	me.nw.kh2sora_mpcharge = 0.5; local ok, why = S.MagicCast(1, "pad"); check.eq(ok, false); check.eq(why, "charge")
	me.nw.kh2sora_mpcharge = 0; me.form = 1; ok, why = S.MagicCast(1, "pad"); check.eq(why, "form"); me.form = 0
	check.eq(S.MagicPick("thunder", "pad"), true); check.eq(S.TakeCast(), 7, "a spell that is in no shortcut"); check.eq(S.MagicImpulse(7), 247)
	for _, k in ipairs({ "dead", "engine" }) do me[k] = true; check.eq(S.MagicCast(1, "pad"), false, k); me[k] = false end
	me.kb = false; check.eq(S.MagicCast(1, "pad"), false, "a gun"); me.kb = true
	S.MagicCast(1, "pad"); me.engine = true; check.eq(S.TakeCast(), 0, "noclip in between"); me.engine = false; check.eq(S.TakeCast(), 0)
	for _, k in ipairs({ "ItemsMenuOpen", "AbilMenuOpen" }) do -- a full screen opened and closed within the 12 commands
		check.eq(S.MagicCast(1, "pad"), true); check.eq(S.TakeCast(), 1)
		S[k] = function() return true end; check.eq(S.TakeCast(), 0, k); check.eq(S.MagicCast(1, "pad"), false, "no spell behind it")
		S[k] = nil; check.eq(S.TakeCast(), 0, "nothing is left of it")
	end
	cvars.kh2sora_feature_magic = 0
	check.eq(S.MagicCast(1, "pad"), false); check.eq(S.MagicRows(), nil); check.eq(S.ShortcutHeld(), false)
end)

-- D-LIM-23: in Limit Form the shortcut page holds the form's four commands (EXE), asked of the server as its menu page does
local function limitForm(f)
	fresh()
	local asked, why, rows = {}, nil, nil
	local function set(o)
		rows = {}
		for i, k in ipairs({ "sonic_rave", "ars_arcanum", "strike_raid", "ragnarok" }) do rows[i] = { id = k, mp = 60 + i, grey = o ~= nil and o.grey == true, below = o and o.below } end
		rows[5] = { id = "revert", grey = false }
	end
	set()
	S.DriveRows = function() return rows end
	S.DriveMenuPick = function(id) asked[#asked + 1] = id; return why == nil, why end
	me.form = 3
	f(asked, set, function(w) why = w end)
	S.DriveRows, S.DriveMenuPick = nil, nil
end
check.run("cl_magic_limit_press", function()
	limitForm(function(asked, _, refuse)
		for slot = 1, 4 do check.eq(S.MagicCast(slot, "pad"), true) end
		check.eq(table.concat(asked, " "), "ars_arcanum strike_raid ragnarok sonic_rave", "Triangle, Square, Cross, Circle"); check.eq(S.TakeCast(), 0, "no spell")
		check.eq(#ui, 0, "silent, as a spell's shortcut"); check.eq(seen("SCUT 4 limit=sonic_rave ok=1 why=- src=pad"), 1)
		refuse("air"); local ok, w = S.MagicCast(4, "live"); check.eq(ok, false); check.eq(w, "air"); check.eq(ui[1], "error")
		refuse(nil)
		for _, k in ipairs({ "dead", "engine" }) do me[k] = true; check.eq(S.MagicCast(1, "pad"), false, k); me[k] = false end
		me.kb = false; check.eq(S.MagicCast(1, "pad"), false, "a gun"); me.kb = true
		S.AbilMenuOpen = function() return true end; check.eq(S.MagicCast(1, "pad"), false, "behind a full screen"); S.AbilMenuOpen = nil
		check.eq(#asked, 5, "nothing asked")
		check.eq(select(2, S.MagicPick("fire", "pad")), "form", "a spell itself stays refused")
		me.form = 1; check.eq(select(2, S.MagicCast(1, "pad")), "form", "Valor: as before"); me.form = 0
		check.eq(S.MagicCast(1, "pad"), true); check.eq(S.TakeCast(), 1, "base Sora: his spell"); check.eq(#asked, 5)
	end)
end)
check.run("cl_magic_limit_keys_and_rows", function()
	limitForm(function(asked, set)
		local bind = hooks["PlayerBindPress/kh2sora_magic"]
		cmds["+kh2sora_shortcut"]()
		for i = 1, 4 do check.eq(bind(me, "slot" .. i, true), true) end
		cmds["-kh2sora_shortcut"]()
		check.eq(table.concat(asked, " "), "sonic_rave ars_arcanum strike_raid ragnarok", "key n = row n of the page")
		cmds.kh2sora_cast(me, "", { "2" }); check.eq(asked[5], "ars_arcanum")
		local r = S.ShortcutRows()
		check.eq(#r, 4); check.eq(r[1].name, "Sonic Blade"); check.eq(r[1].slot, 4); check.eq(r[1].cost, 60); check.eq(r[1].state, 0)
		set({ below = true }); check.eq(S.ShortcutRows()[2].state, 2); set({ grey = true }); check.eq(S.ShortcutRows()[2].state, 5)
		check.eq(S.ShortcutRows({ { id = "sonic_rave", mp = 60, grey = false } })[1].state, 0, "the menu's own rows")
		local paint = hooks["HUDPaint/kh2sora_magic"]
		S.ShortcutL1(true); paint(); local t = table.concat(texts, "|")
		check.eq(t:find("B / Circle|Sonic Blade|60 MP", 1, true) ~= nil, true, "the plain box: " .. t)
		S.ShortcutL1(false); me.form = 0; r = S.ShortcutRows(); check.eq(r[1].name, "Fire"); check.eq(r[1].slot, nil, "his spells are untouched")
	end)
end)
check.run("cl_magic_limit_without_magic", function()
	limitForm(function(asked)
		cvars.kh2sora_feature_magic = 0
		check.eq(S.LimitShort(me), true); S.ShortcutL1(true); check.eq(S.ShortcutHeld(), true); check.eq(S.ShortcutPad(), true)
		local paint = hooks["HUDPaint/kh2sora_magic"]; paint(); check.eq(#texts > 0, true, "the page"); check.eq(ui[1], "page")
		check.eq(S.MagicCast(4, "pad"), true); check.eq(asked[1], "sonic_rave"); check.eq(S.TakeCast(), 0); check.eq(S.MagicRows(), nil)
		cmds.kh2sora_cast(me, "", { "1" }); check.eq(asked[2], "sonic_rave")
		me.form = 0; check.eq(S.LimitShort(me), false); check.eq(S.ShortcutHeld(), false); check.eq(S.MagicCast(4, "pad"), false); check.eq(#asked, 2)
		texts = {}; paint(); check.eq(#texts, 0); me.form = 3; S.ShortcutL1(false); ui = {}; paint(); check.eq(#ui, 0, "no page sound for a page long gone")
	end)
end)

check.run("cl_magic_keys", function()
	fresh()
	local bind = hooks["PlayerBindPress/kh2sora_magic"]
	check.eq(bind(me, "slot1", true), nil, "GMod's weapon key"); cmds["+kh2sora_shortcut"](); check.eq(S.ShortcutHeld(), true)
	check.eq(S.ShortcutPad(), false, "a key, no pad button"); S.ShortcutL1(true); check.eq(S.ShortcutPad(), true); S.ShortcutL1(false)
	check.eq(bind(me, "slot2", true), true); check.eq(S.TakeCast(), 2); check.eq(bind(me, "slot5", true), nil); check.eq(bind(me, "+attack", true), nil)
	me.kb = false; check.eq(bind(me, "slot1", true), nil, "another weapon"); me.kb = true
	cmds["-kh2sora_shortcut"](); check.eq(bind(me, "slot1", true), nil); check.eq(S.ShortcutHeld(), false)
	cmds.kh2sora_cast(me, "", { "4" }); check.eq(S.TakeCast(), 4); cmds.kh2sora_cast(me, "", { "9" }); check.eq(seen("ERROR usage"), 1); check.eq(S.TakeCast(), 0)
end)

check.run("cl_magic_list", function()
	fresh()
	local paint = hooks["HUDPaint/kh2sora_magic"]
	paint(); check.eq(#texts, 0); S.ShortcutL1(true); paint()
	check.eq(table.concat(texts, "|"):find("Fire|", 1, true) ~= nil, true); check.eq(table.concat(texts, "|"):find("all MP", 1, true) ~= nil, true, "Cure")
	check.eq(ui[1], "page"); paint(); check.eq(#ui, 1, "once"); texts = {}
	S.CMenuActive = function() return true end; paint(); check.eq(#texts, 0, "the command menu draws it"); S.CMenuActive = nil
	S.ShortcutL1(false); paint(); check.eq(#ui, 2, "and back")
	cvars.kh2sora_magic_level = 3; check.eq(S.ShortcutRows()[1].name, "Firaga"); check.eq(S.ShortcutRows()[3].name, nil)
end)

check.run("cl_magic_spells: three Soras at once, each its own", function()
	fresh()
	cast(me, "fire"); cast(two, "blizzard"); cast(three, "thunder", { pos = { x = 300, y = 0, z = 0 }, air = true })
	frame(); frame()
	check.eq(names(), "blizzard_1.1 blizzard_1.2 fire_1.0~22 fire_1.1 fire_1.2 thunder_1.1 thunder_1.3")
	check.eq(seen("SPELLDRAW spawn"), 3); frame(); check.eq(seen("SPELLDRAW spawn"), 3, "once each"); check.eq(sprites, 0)
	local shard, ring, bolt
	for _, f in ipairs(drawn) do
		if f.elem == "blizzard_1.2" then shard = f elseif f.elem == "fire_1.2" then ring = f elseif f.elem == "thunder_1.3" then bolt = f end
	end
	local p0, b0, r0 = shard.pos, bolt.pos, ring.pos.x -- (FX.frames uses its rows again)
	me.pos = V(500, 7, 0); frame(1 / 6)
	for _, f in ipairs(drawn) do
		if f.elem == "fire_1.2" then check.eq(f.pos.x, 500, "the ring goes with him") end
		if f.elem == "thunder_1.3" then check.eq(f.pos.x, b0.x); check.eq(f.pos.y, b0.y, "the bolt stays") end
		if f.elem == "blizzard_1.2" then check.eq(math.abs(f.pos.x - p0.x) + math.abs(f.pos.y - p0.y) > 50, true, "the shard flies") end
	end
	check.eq(r0, 100)
end)

check.run("cl_magic_shard: fades at its end, gone at a wall", function()
	fresh()
	cast(me, "blizzard"); frame(); frame()
	local function shard() for _, f in ipairs(drawn) do if f.elem == "blizzard_1.2" then return f end end end
	check.eq(shard().alpha, 1)
	local row = Spells.Magic.row("blizzard", 1, false)
	local t0 = now - 2 / 60
	now = t0 + (row[5] - 6) / 60 - 1 / 60; frame(); check.near(shard().alpha, 0.5, 0.02, "half of its last 12 GFR")
	now = t0 + row[5] / 60; frame(); check.eq(shard(), nil, "over")
	fresh()
	local n, str = cast(me, "blizzard"); frame(); frame(); check.eq(shard() ~= nil, true)
	me.nw.kh2sora_spell1 = str:gsub("%-1$", "3"); frame(); frame(); check.eq(shard(), nil, "the server says it ended at GFR 3")
	check.eq(seen("SPELLDRAW stop ply=1 serial=" .. n), 1); check.eq(seen("SPELLDRAW spawn"), 1, "the changed slot is no new spell")
end)

check.run("cl_magic_late", function()
	fresh()
	cast(two, "fire", { t = now - 30 }); frame(); frame(); check.eq(seen("SPELLDRAW spawn"), 0, "joined long after it"); check.eq(#drawn, 0)
	cast(two, "thunder", { t = now - 10 / 60, slot = 2 }); frame(); frame()
	for _, f in ipairs(drawn) do check.eq(f.frame >= 10, true, "a late packet joins at the server's frame") end
	check.eq(#drawn > 0, true)
	two.dorm = true; cast(two, "fire", { slot = 3 }); frame(); check.eq(seen("SPELLDRAW spawn"), 1, "out of view")
	now = now + 20; two.dorm = false; frame(); check.eq(seen("SPELLDRAW spawn"), 1, "seen again: too old")
end)

check.run("cl_magic_sounds", function()
	fresh()
	me.mode, me.pick = "cast", { base = "m056", mseq = 4, frame = 1 }
	for _ = 1, 10 do frame() end
	check.eq(table.concat(sounds, " "), "fire_1.0@1", "the glow's, once, with the cast"); sounds = {}
	cast(me, "fire"); cast(three, "thunder", { pos = { x = 0, y = 0, z = 0 } })
	for _ = 1, 12 do frame() end
	table.sort(sounds); check.eq(table.concat(sounds, " "), "fire_1.1@1 fire_1.2@1 thunder_1.1@3 thunder_1.2@point")
	me.pick = { base = "m059", mseq = 5, frame = 0 }; sounds = {}
	for _ = 1, 10 do frame() end
	check.eq(table.concat(sounds, " "), "blizzard_1.0@1", "a chained cast")
end)

check.run("cl_magic_plain: no pack or effects off = glows, one line", function()
	for _, case in ipairs({ "index", "file", "fx" }) do
		fresh()
		if case == "index" then idxOn = nil elseif case == "file" then packFile = nil else cvars.kh2sora_feature_fx = 0 end
		load()
		cast(me, "fire")
		frame(); frame()
		check.eq(sprites > 0, true, case); check.eq(#drawn, 0)
		cast(two, "blizzard"); frame(); frame(); check.eq(sprites >= 2, true)
		check.eq(seen("MAGIC no fx (run Setup)"), case == "fx" and 0 or 1, case)
		for _ = 1, 100 do frame() end
		check.eq(sprites, 0, "over")
		cast(three, "cure"); frame(); check.eq(sprites, 1); for _ = 1, 70 do frame() end; check.eq(sprites, 0)
	end
end)

check.run("cl_magic_off", function()
	fresh()
	cast(me, "fire"); frame(); frame(); check.eq(#drawn > 0, true)
	cvars.kh2sora_feature_magic = 0; logs, sounds = {}, {}
	for _ = 1, 30 do cast(two, "fire"); frame() end
	check.eq(#drawn + #sounds + #logs + sprites, 0, "feature 0: nothing")
	fresh(); cast(two, "fire"); frame(); frame(); two.sora = false; frame(); frame(1); frame(); check.eq(#drawn, 0)
	fresh(); cast(two, "fire"); frame(); frame(); two.gone = true; frame(); check.eq(#drawn, 0, "he left"); two.gone = nil
end)

check.run("cl_magic_pred_log", function()
	fresh()
	local s = { ev = { cast_start = { spell = "fire", motion = "m056" } } }
	S.MagicStep(me, s); first = false; S.MagicStep(me, s); first = true; S.MagicStep(me, { ev = {} })
	check.eq(seen("CAST pred start spell=fire motion=m056"), 1, "not again in a replay")
end)

-- review I-1: this client's gen/magic.lua is missing or another build's: no row, but the spell can hurt him
check.run("cl_magic_nodata", function()
	fresh()
	Spells.Magic.set_data(nil)
	for _, kind in ipairs({ "fire", "blizzard", "thunder", "cure" }) do
		logs = {}
		cast(three, kind, { pos = { x = 300, y = 10, z = 0 } }); frame(); frame()
		check.eq(sprites, 1, kind .. ": a glow"); check.eq(#drawn, 0); check.eq(seen("SPELLDRAW spawn"), 1)
		check.eq(seen("MAGIC no fx (run Setup)"), kind == "fire" and 1 or 0, "said once")
		for _ = 1, 70 do frame() end
		check.eq(sprites, 0, "over")
	end
	local n, str = cast(two, "blizzard", { slot = 2 }); frame(); frame(); check.eq(sprites, 1)
	two.nw.kh2sora_spell2 = str:gsub("%-1$", "3"); frame(); frame(); check.eq(sprites, 0, "ended early")
	cast(two, "fire", { slot = 3, t = now - 20 }); frame(); check.eq(sprites, 0, "long over (late joiner)")
	Spells.Magic.set_data(ref)
	cast(two, "fire", { slot = 4 }); frame(); frame(); check.eq(#drawn > 0, true, "the data is back")
end)

check.run("cl_magic_heights: Cure's ring 85 cm up, its light 105 (EXE bone words 0x4001 / 0x4009)", function()
	fresh()
	local CM = 1 / require("kh2sora.core.units").u_to_khcm(1)
	cast(me, "cure"); frame(); frame()
	local z = {}
	for _, f in ipairs(drawn) do z[f.elem] = f.pos.z end
	check.near(z["cure_1.2"], 6.52 * CM, 1e-6, "the recording has 78.48 of them in it"); check.near(z["cure_1.3"], 105 * CM, 1e-6)
	cast(two, "thunder", { pos = { x = 0, y = 50, z = 0 } }); frame(); frame()
	for _, f in ipairs(drawn) do z[f.elem] = f.pos.z end
	check.near(z["thunder_1.2"], (50 - 8.93) * CM, 1e-6)
end)

-- ---------------------------------------------------------------- who else a Cure healed (net kh2sora_curefx, sv_magic.lua)
IDX.magic.cure[1].elements[4] = "cure_1.4"; elem("cure_1.4", 60)
local function healed(lv, ...)
	msg = { now, lv, select("#", ...), ... }
	recv.kh2sora_curefx()
end
local function guest(i, h) -- a Garry's Mod player or an NPC
	local g = player(i)
	g.sora, g.OBBMaxs = false, function() return V(16, 16, h) end
	return g
end
check.run("cl_magic_friends: KH2's element 4 and its sound on each healed one, nothing of the caster's", function()
	fresh()
	local CM = 1 / require("kh2sora.core.units").u_to_khcm(1)
	local g = guest(7, 72)
	healed(1, two, g, false) -- (false: one this client does not know)
	frame(); frame()
	check.eq(names(), "cure_1.4 cure_1.4")
	local x = {}
	for _, f in ipairs(drawn) do x[f.pos.x] = f.pos.z end
	check.near(x[200], 105 * CM, 1e-6, "Sora: 105 cm"); check.near(x[700], 48, 0.01, "another one: two thirds of his height")
	for _ = 1, 10 do frame() end
	table.sort(sounds); check.eq(table.concat(sounds, " "), "cure_1.4@2 cure_1.4@7")
	g.pos = V(900, 0, 0); frame()
	x = {}; for _, f in ipairs(drawn) do x[f.pos.x] = true end; check.eq(x[900], true, "it goes with him")
	g.gone = true; frame(); check.eq(names(), "cure_1.4", "he left")
	for _ = 1, 80 do frame() end
	check.eq(#drawn, 0, "over")
	fresh(); g = guest(7, 72); healed(1, g); g.gone = true
	for _ = 1, 20 do frame() end
	check.eq(#sounds + #drawn, 0, "an NPC removed before its sound is due")
end)
check.run("cl_magic_friends: two Cures at once on one friend are drawn once; a later one again", function()
	fresh()
	healed(1, two); healed(1, two); frame(); frame(); check.eq(names(), "cure_1.4")
	for _ = 1, 90 do frame() end
	healed(1, two); frame(); frame(); check.eq(names(), "cure_1.4")
end)
check.run("cl_magic_friends: far away, magic off: nothing; no effects here: a glow", function()
	fresh()
	two.dorm = true; healed(1, two); frame(); frame(); check.eq(#drawn + #sounds, 0)
	fresh(); cvars.kh2sora_feature_magic = 0; healed(1, two); frame(); check.eq(#drawn + sprites + #sounds, 0)
	fresh(); idxOn = nil; load(); healed(1, two); frame(); check.eq(sprites, 1); check.eq(#drawn, 0)
	for _ = 1, 80 do frame() end
	check.eq(sprites, 0)
	fresh(); cvars.kh2sora_feature_fx = 0; healed(1, two); frame(); check.eq(sprites, 1)
end)
check.run("cl_magic_friends: with others here their part is decoded from the cast motion on", function()
	fresh()
	local want = {}
	local D = require("kh2sora.core.fxdrive")
	local real = D.want
	D.want = function(c, l, u) for _, n in ipairs(l) do want[n] = true end return real(c, l, u) end
	two.mode, two.pick = "cast", { base = "m065", mseq = 3, frame = 0 }
	frame(); check.eq(want["cure_1.4"], true)
	local all = _G.player.GetAll
	_G.player.GetAll = function() return { two } end
	want = {}; fresh(); two.mode, two.pick = "cast", { base = "m065", mseq = 4, frame = 0 }
	frame(); check.eq(want["cure_1.3"], true); check.eq(want["cure_1.4"], nil, "alone: not needed")
	_G.player.GetAll, D.want = all, real
end)

-- ---------------------------------------------------------------- magic 2: Magnet and Reflect
local ref2 = require("fixtures.magic2_ref")
for kind, l in pairs({ magnet = { 1, 2, 3, 4 }, reflect = { 0, 1, 2, 3, 4, 5, 6 } }) do
	IDX.magic[kind] = { [1] = { elements = {}, glow = {} } }
	for i, n in ipairs(l) do IDX.magic[kind][1].elements[i] = kind .. "_1." .. n; elem(kind .. "_1." .. n, n == 3 and kind == "magnet" and 167 or 60) end
end
local function fresh2(no)
	Spells.Magic.set_data(ref2)
	fresh()
	cvars.kh2sora_feature_magic2, cvars.kh2sora_magic_shortcuts = no and 0 or 1, "magnet,reflect,none,cure"
	load()
	Spells.Magic.set_data(ref2)
	frame()
	logs, sounds = {}, {}
end
local function reflect(p, sn, o)
	local s = { serial = sn, kind = "reflect", lv = 1, fin = false, start = { x = 0, y = 0, z = 0 }, yaw = 0, count = o.count or 0, burst = o.burst,
		done = o.stop ~= nil, why = "recast", gfr = o.stop }
	p.nw["kh2sora_spell" .. (o.slot or 1)] = Spells.pack(s, o.t)
end
check.run("cl_magic2_rows: six spells only with the feature", function()
	fresh2(); check.eq(#S.MagicRows(), 6); check.eq(S.ShortcutRows()[1].name, "Magnet"); check.eq(S.MagicPick("reflect", "t"), true); check.eq(S.TakeCast(), 10)
	cvars.kh2sora_feature_magic2 = 0; check.eq(#S.MagicRows(), 4); check.eq(S.ShortcutRows()[1].name, nil); check.eq(S.MagicPick("reflect", "t"), false)
end)

check.run("cl_magic2_magnet: the sphere 16 GFR later, growing; its end; gone when cut", function()
	fresh2()
	local _, str = cast(two, "magnet", { pos = { x = 0, y = 180, z = 0 } })
	frame(); frame(); check.eq(names(), "magnet_1.1 magnet_1.2")
	for _ = 1, 20 do frame() end
	local function get(n) for _, f in ipairs(drawn) do if f.elem == n then return f end end end
	local a = get("magnet_1.3"); check.eq(a ~= nil, true); check.eq(a.scale > 0 and a.scale < 0.6, true, "growing " .. a.scale)
	for _ = 1, 30 do frame() end
	check.near(get("magnet_1.3").scale, 1, 1e-6); check.eq(get("magnet_1.4"), nil)
	for _ = 1, 120 do frame() end
	check.eq(get("magnet_1.4") ~= nil, true); check.eq(get("magnet_1.3").scale < 1, true)
	fresh2()
	_, str = cast(two, "magnet"); for _ = 1, 30 do frame() end; check.eq(get("magnet_1.3") ~= nil, true)
	two.nw.kh2sora_spell1 = str:gsub("%-1$", "30"); frame(); frame(); check.eq(#drawn, 0, "its caster left: all of it goes"); for _ = 1, 160 do frame() end; check.eq(#drawn, 0)
end)

check.run("cl_magic2_reflect: one flash at a time, the burst of the server's tier, late joiners", function()
	fresh2()
	local t = now
	local function has(n) local c = 0 for _, f in ipairs(drawn) do if f.elem == n then c = c + 1 end end return c end
	reflect(me, 900, { t = t }); frame(); frame(); check.eq(names(), "reflect_1.0")
	reflect(me, 900, { t = t, count = 1 }); frame(); frame(); check.eq(has("reflect_1.1"), 1)
	reflect(me, 900, { t = t, count = 2 }); frame(); frame(); check.eq(has("reflect_1.1"), 1, "still one")
	for _ = 1, 20 do frame() end
	reflect(me, 900, { t = t, count = 5 }); frame(); frame(); check.eq(has("reflect_1.1"), 2)
	now = t + 56 / 60; reflect(me, 900, { t = t, count = 5, burst = 2 }); frame(); frame(); check.eq(has("reflect_1.5"), 1)
	for _ = 1, 10 do frame() end
	table.sort(sounds); check.eq(table.concat(sounds, " "), "reflect_1.0@1 reflect_1.1@1 reflect_1.1@1 reflect_1.5@1"); check.eq(seen("SPELLDRAW spawn"), 1)
	fresh2(); t = now - 60 / 60
	reflect(three, 901, { t = t, count = 12, burst = 3 }); frame(); frame(); check.eq(has("reflect_1.6"), 1, "joined in the burst"); check.eq(has("reflect_1.1"), 0)
	fresh2(); t = now
	reflect(two, 902, { t = t }); frame(); frame(); reflect(two, 902, { t = t, stop = 2 }); reflect(two, 903, { t = now, count = 3, slot = 2 }); frame(); frame(); check.eq(names(), "reflect_1.0", "the second one only")
end)

check.run("cl_magic2_stays: a burst stays where it began, the barrier goes with him (user s9)", function()
	fresh2()
	local t, home = now, me.pos
	local function at(n) for _, f in ipairs(drawn) do if f.elem == n then return f.pos.x end end end
	reflect(me, 905, { t = t }); frame(); frame()
	me.pos = V(150, 0, 0); frame(); check.eq(at("reflect_1.0"), 150, "the barrier")
	now = t + 56 / 60; reflect(me, 905, { t = t, count = 5, burst = 2 }); frame(); frame(); check.eq(at("reflect_1.5"), 150)
	me.pos = V(400, 0, 0); frame(); frame(); check.eq(at("reflect_1.5"), 150, "the burst")
	me.pos = home
end)

check.run("cl_magic2_plain: without the effects both are seen", function()
	fresh2(); cvars.kh2sora_feature_fx = 0
	cast(two, "magnet"); for _ = 1, 60 do frame() end; check.eq(sprites, 1); for _ = 1, 150 do frame() end; check.eq(sprites, 0)
	local t = now
	reflect(me, 910, { t = t }); frame(); frame(); check.eq(sprites, 1); now = t + 60 / 60; frame(); check.eq(sprites, 0, "no burst")
	reflect(me, 910, { t = t, count = 1, burst = 1 }); frame(); check.eq(sprites, 1)
end)

check.run("cl_magic_smooth: decoded with what cl_fx left of the frame, flows asked for, the pack closed, at his drawn place", function()
	fresh()
	_G.FXLEFT, _G.CLOSED = 0, nil
	cast(two, "fire")
	for _ = 1, 5 do frame() end
	check.eq(#drawn, 0, "nothing left this frame: no decode")
	_G.FXLEFT = nil
	two.org = V(200, 0, 7)
	for _ = 1, 3 do frame() end
	check.eq(#drawn > 0, true, "drawn"); check.eq(_G.CLOSED, true)
	check.eq(_G.FLOWS[elems["fire_1.1"]], true, "its flow is made ahead")
	local at = {}
	for _, f in ipairs(drawn) do at[#at + 1] = f.pos.z end
	check.eq(math.max(unpack(at)) >= 7, true, "where he is drawn")
	two.org = nil
end)

check.run("cl_magic_forms: the switch greys or opens the spells; shards of the client's own, one ends alone", function()
	local F = require("lib.formmagic_fix")
	fresh()
	Spells.Magic.set_data(F)
	me.form = 2
	local _, why = S.MagicCast(1, "pad"); check.eq(why, "form"); check.eq(select(3, S.MagicRows()), false)
	cvars.kh2sora_feature_formmagic = 1
	check.eq(S.MagicCast(1, "pad"), true); check.eq(select(3, S.MagicRows()), true)
	me.form = 1; _, why = S.MagicCast(1, "pad"); check.eq(why, "form", "Valor")
	_G.ents = { GetByIndex = function() return { WorldSpaceCenter = function() return V(0, 0, 0) end } end }
	local function shardsDrawn()
		local n = 0
		for _, f in ipairs(drawn) do if f.elem == elems["blizzard_1.2"] or f.e == elems["blizzard_1.2"] or f.name == "blizzard_1.2" then n = n + 1 end end
		return n
	end
	local o = Spells.spawn("blizzard", 1, true, { pos = { x = 0, y = 70, z = 0 }, yaw = 0, form = 2, target = 9 })
	o.serial = 900
	two.nw.kh2sora_spell1 = Spells.pack(o, now)
	for _ = 1, 4 do frame() end
	local five = #drawn
	check.eq(five >= 5, true, "five shards: " .. five)
	o.parts[2].stop = 1
	two.nw.kh2sora_spell1 = Spells.pack(o, now - 4 / 60)
	frame(); frame()
	check.eq(#drawn, five - 1, "one less"); check.eq(shardsDrawn() == 0 or shardsDrawn() == 4, true)
	cvars.kh2sora_feature_fx = 0 -- the plain look
	o.serial, o.parts[2].stop = 901, nil
	two.nw.kh2sora_spell1 = Spells.pack(o, now)
	frame(); check.eq(sprites >= 5, true, "plain: " .. sprites)
	Spells.Magic.set_data(ref)
end)

check.run("cl_magic_ready: in his boss fight what he can cast is decoded before; what he casts goes first; it stays", function()
	fresh2()
	local elem0, order, held, small = FxPack.element, {}, true, 1
	FxPack.element = function(r, n, ...) order[#order + 1] = n; return elem0(r, n, ...) end
	S.FX.small = function() return small end
	S.FxReady = { lean = false, held = function() return held end, forms = function() return {} end }
	check.eq(S.MagicDecoded().n, 0)
	small = 0; frame(); check.eq(#order, 0, "no time left in this frame"); check.eq(S.MagicDecoded().busy, true)
	cast(me, "magnet"); frame(); check.eq(order[1], "magnet_1.1", "a cast has its own time and goes before the rest")
	small = 1
	for _ = 1, 30 do frame() end
	local has = {}
	for _, n in ipairs(order) do has[n] = (has[n] or 0) + 1 end
	for _, n in ipairs({ "reflect_1.0", "reflect_1.2", "reflect_1.6", "cure_1.2", "cure_1.3", "magnet_1.3" }) do check.eq(has[n], 1, n) end
	check.eq(has["fire_1.1"], nil, "in no shortcut")
	check.eq(S.MagicDecoded().busy, false)
	local n = #order
	for _ = 1, 100 do frame(1) end
	check.eq(#order, n, "kept, nothing twice"); check.eq(S.MagicDecoded().n > 8, true)
	held = false; for _ = 1, 70 do frame(1) end
	check.eq(S.MagicDecoded().n, 0, "60 s after the fight they go, as ever")
	S.FxReady, S.FX.small, FxPack.element = nil, nil, elem0
end)

check.run("D-BOSS-651: a boss's farewell: the spells of those in it are gone from the picture, not begun again", function()
	fresh(); cast(me, "fire"); for _ = 1, 6 do frame() end
	check.eq(#drawn > 0, true); S.FxAnew.magic(function(p) return p ~= me end); frame(); check.eq(#drawn > 0, true, "another's")
	S.FxAnew.magic(function(p) return p == me end); frame(); check.eq(#drawn, 0); frame(); check.eq(#drawn, 0)
end)

check.run("D-BOSS-656: in a scene that shows one Sora the others' spells are not drawn, and are there again after it", function()
	fresh(); cast(me, "fire"); for _ = 1, 6 do frame() end
	check.eq(#drawn > 0, true); S.BossAlone = function(p) return p == me end; frame(); check.eq(#drawn, 0); S.BossAlone = nil; frame(); check.eq(#drawn > 0, true, "it went on meanwhile")
end)
