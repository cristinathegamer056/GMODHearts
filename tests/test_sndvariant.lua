local check = require("lib.check")
local SndVariant = require("kh2sora.core.sndvariant")

-- a sounds-table entry (mined/kh2_sounds.kh.json): only PS2 sounds that vary at random list "variants"
local plain = { file = "se/se500/000.wav", rate = 48000, channels = 2, volume = 1.0 }
local varied = { file = "se/se500/001.wav", rate = 48000, channels = 2, volume = 1.0,
	variants = { "se/se500/001_v1.wav", "se/se500/001_v2.wav", "se/se500/001_v3.wav" } }

check.run("no variants: the file itself, the random source is never called", function()
	local called = false
	check.eq(SndVariant.pick(plain, function() called = true; return 1 end), "se/se500/000.wav")
	check.eq(called, false)
	check.eq(SndVariant.count(plain), 1)
end)

check.run("an empty variants list counts as none", function()
	check.eq(SndVariant.pick({ file = "a.wav", variants = {} }, function() error("no draw") end), "a.wav")
end)

check.run("variants: take 1 is the file, take k+1 the k-th variant", function()
	check.eq(SndVariant.count(varied), 4)
	for k, want in ipairs({ "se/se500/001.wav", "se/se500/001_v1.wav", "se/se500/001_v2.wav", "se/se500/001_v3.wav" }) do
		check.eq(SndVariant.pick(varied, function(n) check.eq(n, 4); return k end), want)
	end
end)

check.run("default random source picks every take, uniformly enough", function()
	math.randomseed(4321)
	local seen = {}
	for _ = 1, 4000 do
		local f = SndVariant.pick(varied)
		seen[f] = (seen[f] or 0) + 1
	end
	check.eq(SndVariant.count(varied), 4)
	for _, f in ipairs({ varied.file, varied.variants[1], varied.variants[2], varied.variants[3] }) do
		check.near(seen[f] or 0, 1000, 150)
	end
end)

check.run("a bad random value falls back to the file", function()
	check.eq(SndVariant.pick(varied, function() return 9 end), "se/se500/001.wav")
	check.eq(SndVariant.pick(varied, function() return 0 end), "se/se500/001.wav")
end)

check.run("nil entry gives nil", function()
	check.eq(SndVariant.pick(nil), nil)
	check.eq(SndVariant.count(nil), 0)
end)
