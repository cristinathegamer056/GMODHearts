-- KH2's own form gauge in cl_hud.lua's Drive plate (D-HUD-6) under GMod stubs: which groups show when, the fill's cut,
-- no art = the Drive plate as before, no garbage per frame. KH2SORA_HUD_GEN=<gen/hud.lua>: on a real local build; with
-- SHOT=<dir> it also writes the polygons of a few states for tools/hud_shot.py.
local check = require("lib.check")
local Stub = require("lib.hud_stub")

local FORM = { intro = 50, idle = 51, fill = 49, digit0 = 54, enter = 130, leave = 53 }

-- made-up groups with the real ids, each in a colour of its own (green = the id)
local function groups(skip)
	local out = {}
	local function add(ag, o)
		o.c0 = 0x80000000 + ag * 256
		if ag ~= skip then out[#out + 1] = { ag, o } end
	end
	for _, b in ipairs({ { 21, 23, 25, 28, 22, 20 }, { 50, 51, 49, 54 } }) do -- the base gauge's, the form gauge's
		add(b[1], { flags = 0x7033, rect = { 0, 0, 20, 10 }, noloop = 1, f1 = 29 })
		add(b[2], { flags = 0x7033, rect = { 0, 0, 20, 10 } })
		add(b[3], { rect = { 0, 0, 5, 10 } })
		for i = 0, 9 do add(b[4] + i, { rect = { 0, 0, 3, 3 } }) end
		if b[5] then add(b[5], { noloop = 1, f1 = 20 }); add(b[6], {}) end
	end
	add(26, { flags = 0x7033, rect = { 0, 0, 20, 10 } })
	add(130, { noloop = 1, f1 = 40, rect = { -50, -50, 50, 50 } })
	add(53, { noloop = 1, f1 = 40, rect = { -9, -9, 9, 9 } })
	return out
end

local function rig(o)
	o = o or {}
	local S = Stub.new({ groups = groups(o.skip), w = o.w, h = o.h, cv = { kh2sora_feature_drive = 1, kh2sora_drive_max = 9 },
		edit = not os.getenv("KH2SORA_HUD_GEN") and function(T)
			local d = T.pieces.drive
			d.ag_intro, d.ag_idle, d.ag_fill, d.ag_digit0, d.ag_barup, d.ag_full = 21, 23, 25, 28, 22, 20
		end or (o.skip and function(T) T.seqs.gauge.agroups[o.skip] = nil end) or nil })
	local D = S.K.HudDraw
	local track = true
	local function count(k) -- every group drawn, whichever of the two drew it
		local fn = D[k]
		D[k] = function(seq, ag, ...)
			local n = #S.polys
			local an = fn(seq, ag, ...)
			if track then S.ags[ag] = { n + 1, #S.polys } end -- its polygons
			return an
		end
	end
	S.ags = {}
	count("seq"); count("part")
	function S.draw(n) for _ = 1, n or 1 do S.ags = {}; S.paint() end end
	function S.list() -- the Drive plate's groups
		local t = {}
		for _, ag in ipairs({ 20, 21, 22, 23, 25, 49, 50, 51, 53, 130 }) do if S.ags[ag] then t[#t + 1] = ag end end
		for ag = 28, 37 do if S.ags[ag] then t[#t + 1] = "b" .. ag - 28 end end
		for ag = 54, 63 do if S.ags[ag] then t[#t + 1] = "f" .. ag - 54 end end
		return table.concat(t, " ")
	end
	function S.form(id, left, total) S.me.form, S.me.left, S.me.total = id, left, total end
	local cost = S.cost
	function S.cost() track = false; local c = cost(); track = true; return c end
	S.think()
	return S
end

check.run("test_cl_formgauge_states", function()
	local S = rig()
	S.me.pts = 450
	S.draw(); check.eq(S.list(), "21 25 b4"); S.draw(160); check.eq(S.list(), "23 25 b4", "base: as ever")
	for id = 1, 6 do -- every form: one look (EXE: one gauge state), Anti's six bars too
		local bars = id == 6 and 6 or id + 2
		S.me.pts = 150; S.form(id, bars * 600, bars * 600)
		S.draw(); check.eq(S.list(), "49 51 130 f" .. bars - 1, "form " .. id .. ": the plate at once, a burst at the orb")
		S.draw(200); check.eq(S.list(), "49 51 f" .. bars - 1, "the burst ran once")
		S.form(id, 700, bars * 600); S.draw(); check.eq(S.list(), "49 51 f1", "a bar gone")
		S.form(id, 1300, bars * 600); S.draw(); check.eq(S.list(), "49 51 f2", "an orb: no bar-up burst")
		S.form(id, 0, bars * 600); S.draw(); check.eq(S.list(), "49 51 f0", "empty, waiting for the Revert")
		check.eq(#S.sounds, 0, "no sound in a form")
		S.form(0, 0, 0); S.draw(); check.eq(S.list(), "22 23 25 53 b1", "Revert: the Drive plate, a burst on it, and the orb's bar-up burst now")
		check.eq(table.concat(S.sounds, ","), "drive_bar"); S.sounds = {}; S.K.Sound.play_ui = function(x) S.sounds[#S.sounds + 1] = x end
		S.draw(200); check.eq(S.list(), "23 25 b1")
	end
	S.me.pts = 900; S.draw(); check.eq(S.list(), "20 22 23 25 b9"); check.eq(table.concat(S.sounds, ","), "drive_full")
	S.form(1, 1800, 1800); S.draw(); check.eq(S.list(), "49 51 130 f2", "a full gauge's glow and a bar-up end at once")
	S.draw(200); S.form(0, 0, 0); S.draw(); check.eq(S.list(), "20 22 23 25 53 b9", "full again after the Revert (its digit rose from 0 at the Drive)"); check.eq(#S.sounds, 1)
	S.draw(200); S.form(1, 1800, 1800); S.draw(); S.form(0, 0, 0); S.draw(); S.form(1, 1800, 1800); S.draw()
	check.eq(S.list(), "49 51 53 130 f2", "quick changes")
end)

check.run("test_cl_formgauge_drive_bright", function() -- the Drive plate's orange is over 1.0 too (0xf7 x 0x80 ..)
	local S = rig()
	S.me.pts = 450; S.draw(300)
	for _, ag in ipairs({ 23, 25 }) do
		local r = S.ags[ag]
		local added = 0
		for n = r[1], r[2] do if S.polys[n].blend == 1 then added = added + 1 end end
		check.eq(added > 0, S.real, "ag " .. ag .. ": added passes on the real art, none on plain grey")
	end
end)

check.run("test_cl_formgauge_first", function() -- the HUD comes up in a form: KH2's own intro, no burst
	local S = rig()
	S.form(2, 1800, 1800); S.draw()
	check.eq(S.list(), "49 50 f2"); S.draw(300); check.eq(S.list(), "49 51 f2")
	S.sora = false; S.draw(); S.hooks["Think/kh2sora_hud"](); S.sora = true; S.draw()
	check.eq(S.list():match("^49 5[01] f2$") ~= nil, true, "back as Sora")
end)

check.run("test_cl_formgauge_mpcharge", function() -- MP Charge's plate (mpbar work's hook): never in a form
	local S = rig()
	local charge = false
	S.K.HudMP = S.K.HudMP or {}
	S.K.HudMP.plate = function(form) return charge and not form and 26 or nil end
	S.K.HudMP.draw = S.K.HudMP.draw or function() end; S.K.HudMP.sparks = S.K.HudMP.sparks or function() end
	S.K.HudMP.reset = S.K.HudMP.reset or function() end
	S.me.pts = 450; S.draw(200); charge = true; S.draw()
	check.eq(S.ags[26] ~= nil and S.ags[23] == nil, true, "Charge's plate at once")
	S.form(1, 1800, 1800); S.draw(); check.eq(S.list(), "49 51 130 f2"); check.eq(S.ags[26], nil)
	S.form(0, 0, 0); S.draw(); check.eq(S.ags[26] ~= nil and S.ags[51] == nil, true, "back in Charge")
	charge = false; S.draw(); check.eq(S.ags[23] ~= nil and S.ags[26] == nil, true)
end)

check.run("test_cl_formgauge_no_art", function()
	for _, ag in ipairs({ 49, 50, 51, 53, 60, 130 }) do
		local S = rig({ skip = ag })
		S.form(1, 1500, 1800); S.draw(); S.draw(200)
		check.eq(S.list(), "23 25 b3", "the Drive plate stands in, its old numbers (ag " .. ag .. ")")
		check.eq(S.seen("HUD form gauge: no art in the hud bake (ag " .. ag .. "), the Drive plate stands in"), 1, "said once")
		S.form(0, 0, 0); S.me.pts = 300; S.draw(); check.eq(S.list(), "23 25 b3")
	end
end)

check.run("test_cl_formgauge_off", function()
	local S = rig()
	S.form(1, 1800, 1800)
	S.cv.kh2sora_feature_drive = 0; S.draw(); check.eq(S.list(), "", "Drive off: no plate")
	S.cv.kh2sora_feature_drive = 1; S.cv.kh2sora_feature_hud = 0; S.draw(); check.eq(S.list(), "", "HUD off")
end)

check.run("test_cl_formgauge_fill", function() -- the running bar: the cut turns with the time left
	local S = rig()
	S.form(1, 1800, 1800); S.draw(200)
	local function area(left)
		S.form(1, left, 1800); S.draw()
		local a = 0
		for n = S.ags[FORM.fill][1], S.ags[FORM.fill][2] do
			local p = S.polys[n]
			if p.blend == 0 then
				for i = 1, #p do local q = p[i % #p + 1]; a = a + (p[i][1] * q[2] - q[1] * p[i][2]) / 2 end
			end
		end
		return math.abs(a)
	end
	local last = math.huge
	for _, left in ipairs({ 1800, 1700, 1500, 1300 }) do local a = area(left); check.eq(a <= last, true, "less time, less fill"); last = a end
	check.eq(area(1199) > area(1300), true, "the next bar is whole again")
end)

check.run("test_cl_formgauge_garbage", function()
	local S = rig()
	local o = S.me.GetFormLeft
	S.cv.kh2sora_debug_hud = 0 -- its log lines are new strings
	S.draw(200)
	local base = S.cost() -- the stubs' own
	S.form(1, 3600, 3600); S.draw(200)
	function S.me:GetFormLeft() self.left = self.left - 1; if self.left < 1 then self.left = 3600 end return o(self) end
	for _ = 1, 10 do S.cost() end -- every digit seen once
	local c = math.min(S.cost(), S.cost(), S.cost(), S.cost()) -- LuaJIT's own traces count as memory now and then
	check.eq(c < base + 0.03, true, "draining, KB a frame: " .. c .. " / " .. base)
	local t = 0 -- Drive / Revert over and over: the bursts
	function S.me:GetFormTotal() t = t + 1; return t % 80 < 40 and 3600 or 0 end
	S.cost()
	c = S.cost()
	check.eq(c < base + 1, true, "the bursts too: " .. c)
end)

check.run("test_cl_formgauge_screens", function()
	for _, r in ipairs({ { 1280, 720 }, { 1920, 1080 }, { 2560, 1080 }, { 1024, 768 } }) do
		local S = rig({ w = r[1], h = r[2] })
		S.form(1, 1500, 1800); S.draw(200)
		local x0, y0, x1, y1 = S.box()
		check.eq(x0 > r[1] / 2 and y0 > r[2] / 2 and x1 < r[1] + 80 and y1 < r[2] + 80, true, r[1] .. "x" .. r[2])
	end
end)

if os.getenv("SHOT") then
	check.run("test_cl_formgauge_shots", function()
		local S = rig()
		S.me.pts = 450; S.draw(300); S.shot("00_drive_4")
		S.form(1, 1800, 1800)
		S.draw(1); S.shot("01_enter_f1"); S.draw(11); S.shot("02_enter_f12"); S.draw(30); S.shot("03_enter_f42"); S.draw(48); S.shot("04_enter_f90")
		S.draw(190); S.shot("05_form_full")
		S.form(1, 1500, 1800); S.draw(1); S.shot("06_form_1500"); S.draw(60); S.shot("07_form_1500_pulse")
		S.form(1, 100, 1800); S.draw(1); S.shot("08_form_100")
		S.form(5, 5400, 5400); S.draw(1); S.shot("09_lv7_full"); S.form(6, 3300, 3600); S.draw(1); S.shot("10_anti_3300")
		S.me.pts = 150; S.form(0, 0, 0)
		S.draw(8); S.shot("11_revert_f8"); S.draw(22); S.shot("12_revert_f30"); S.draw(40); S.shot("13_revert_f70"); S.draw(120); S.shot("14_drive_1")
		S = rig(); S.form(1, 1500, 1800); S.draw(90); S.shot("15_first_f90")
		S = rig({ skip = 51 }); S.form(1, 1500, 1800); S.draw(300); S.shot("16_no_art")
	end)
end
