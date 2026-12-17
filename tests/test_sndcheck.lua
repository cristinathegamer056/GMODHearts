-- Tests for core/sndcheck.lua (final review I1): each client keeps the keys its own clips can play. Fixture keys and
-- paths have the shape of gen/sounds.lua files[key] (made-up entries, no KH2 data).
local check = require("lib.check")
local SndCheck = require("kh2sora.core.sndcheck")

local SE7, SE299, VO8 = "se/se000.win32.scd#7", "se/se000.win32.scd#299", "voice/hb0_sora#8"
local function tbl()
	return { se_present = true, files = {
		[SE7] = { file = ")kh2sora/se/se000/007.wav", vol = 1, variants = { ")kh2sora/se/se000/007_v1.wav",
			")kh2sora/se/se000/007_v2.wav" } },
		[SE299] = { file = "kh2sora/se/se000/299.wav", vol = 0.8, dur = 0.7 },
		[VO8] = { file = "kh2sora/voice/hb0_sora/008.wav", vol = 1 },
	}, motions = {} }
end
local function disk(list)
	local set = {}
	for _, p in ipairs(list) do set[p] = true end
	return function(p) return set[p] == true end
end

check.run("strip: Source prefix characters are not part of the file name", function()
	check.eq(SndCheck.strip(")kh2sora/se/a.wav"), "kh2sora/se/a.wav")
	check.eq(SndCheck.strip("^)kh2sora/a.wav"), "kh2sora/a.wav")
	check.eq(SndCheck.strip("kh2sora/a.wav"), "kh2sora/a.wav")
end)

check.run("every clip present: every key kept, unchanged values, se on", function()
	local t = tbl()
	local files, info = SndCheck.filter(t, function() return true end)
	check.eq(info.keys, 3); check.eq(info.dropped, 0); check.eq(info.takes, 0); check.eq(info.se, true)
	check.eq(files[SE299].vol, 0.8); check.eq(files[SE299].dur, 0.7)
	check.eq(#files[SE7].variants, 2)
	check.eq(files[SE7].file, ")kh2sora/se/se000/007.wav")
	check.eq(t.files[SE7].variants[2], ")kh2sora/se/se000/007_v2.wav", "the input table is not changed")
end)

check.run("a -NoPS2Sfx client (voices only) on a server table with SEs: voices kept, se off", function()
	local files, info = SndCheck.filter(tbl(), disk({ "kh2sora/voice/hb0_sora/008.wav" }))
	check.eq(info.keys, 1); check.eq(info.dropped, 2); check.eq(info.se, false)
	check.eq(files[VO8].file, "kh2sora/voice/hb0_sora/008.wav")
	check.eq(files[SE7], nil)
end)

check.run("a PC client on a PS2 table: missing _v takes dropped, take 0 kept", function()
	local files, info = SndCheck.filter(tbl(), disk({ "kh2sora/se/se000/007.wav", "kh2sora/se/se000/299.wav",
		"kh2sora/voice/hb0_sora/008.wav" }))
	check.eq(info.keys, 3); check.eq(info.takes, 2); check.eq(info.se, true)
	check.eq(files[SE7].file, ")kh2sora/se/se000/007.wav")
	check.eq(files[SE7].variants, nil)
end)

check.run("take 0 missing but a variant present: that variant becomes the file", function()
	local files, info = SndCheck.filter(tbl(), disk({ "kh2sora/se/se000/007_v2.wav" }))
	check.eq(info.keys, 1); check.eq(info.takes, 2)
	check.eq(files[SE7].file, ")kh2sora/se/se000/007_v2.wav")
	check.eq(files[SE7].variants, nil)
end)

check.run("no clips at all: nothing kept; a bad table or bad rows give nothing, no error", function()
	local files, info = SndCheck.filter(tbl(), disk({}))
	check.eq(info.keys, 0); check.eq(info.dropped, 3); check.eq(info.se, false); check.eq(next(files), nil)
	local _, i2 = SndCheck.filter(nil, disk({}))
	check.eq(i2.keys, 0)
	local f3, i3 = SndCheck.filter({ files = { a = 5, b = { file = 7 } } }, function() return true end)
	check.eq(i3.keys, 0); check.eq(i3.dropped, 2); check.eq(next(f3), nil)
end)

-- guard task 5: the Guard / Reflect motions' own SE rows (kind "se"; steps and voices are not an SE here)
check.run("motion_se: the se keys of one motion, in trigger order; none / no motion -> empty", function()
	local t = { motions = {
		guard = { len = 60, trig = { { f = 0, kind = "voice", row = 7 }, { f = 1, kind = "se", key = "se/se500.win32.scd#43" },
			{ f = 14, kind = "step", step = 20, cycle = true } } },
		reflect = { len = 70, trig = { { f = 8, kind = "step", step = 16, cycle = true } } },
	} }
	local g = SndCheck.motion_se(t, "guard")
	check.eq(#g, 1); check.eq(g[1], "se/se500.win32.scd#43")
	check.eq(#SndCheck.motion_se(t, "reflect"), 0, "steps only")
	check.eq(#SndCheck.motion_se(t, "nothere"), 0, "an old build without the motion")
	check.eq(#SndCheck.motion_se(nil, "guard"), 0)
	check.eq(#SndCheck.motion_se({ motions = { guard = { trig = { { f = 1, kind = "se", key = false } } } } }, "guard"), 0,
		"a key false (no sound) is no SE")
end)

-- drive task 9 fix 1: the trigger table for a Sora in a form (gen/<form>_sounds.lua), base for the base form
check.run("sndcheck_form_table", function()
	local base = { files = {}, motions = { a300 = { trig = { { f = 10, kind = "se", key = "se/b#1" } } } } }
	local valor = { files = {}, motions = { a300 = { trig = { { f = 4, kind = "se", key = "se/v#2" } } } } }
	local forms = { [1] = valor }
	local t, src = SndCheck.form_table(base, forms, 1, "valor")
	check.eq(t, valor, "Valor motion -> Valor table")
	check.eq(src, "valor")
	check.eq(SndCheck.motion_se(t, "a300")[1], "se/v#2", "Valor's own key")
	t, src = SndCheck.form_table(base, forms, nil, nil)
	check.eq(t, base, "base form -> base"); check.eq(src, "base")
	check.eq(SndCheck.motion_se(t, "a300")[1], "se/b#1", "base stays base")
	t, src = SndCheck.form_table(base, forms, 0, nil)
	check.eq(t, base, "form 0 -> base")
	t, src = SndCheck.form_table(base, {}, 1, "valor")
	check.eq(t, nil, "no Valor table: silent (R18), never the base rows")
	check.eq(src, "nodata")
	t, src = SndCheck.form_table(base, { [1] = false }, 1, "valor")
	check.eq(t, nil, "a table that failed to load"); check.eq(src, "nodata")
	t, src = SndCheck.form_table(base, { [1] = { files = {} } }, 1, "valor")
	check.eq(t, nil, "unusable table (no motions)"); check.eq(src, "nodata")
end)
