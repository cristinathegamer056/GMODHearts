-- core/fxgrey.lua: corner colours of a grey effect (Timeless River), by KH2's weights 0.299, 0.596, 0.211 (EXE)
local check = require("lib.check")
local G = require("kh2sora.core.fxgrey")
local function buf(...) local t = {}; for i, c in ipairs({ ... }) do for k = 1, 5 do t[#t + 1] = i * 10 + k end; for k = 1, 4 do t[#t + 1] = c[k] end end return t end
check.run("a corner without a picture: KH2's weights", function()
	local b = buf({ 100, 0, 0, 7 }, { 0, 100, 0, 8 }, { 0, 0, 100, 9 }, { 200, 200, 200, 255 }, { 255, 255, 255, 1 })
	G.colours(b, 5, G.PLAIN)
	local want = { 30, 60, 21, 221, 255 }
	for i, w in ipairs(want) do
		local o = (i - 1) * 9
		for k = 6, 8 do check.eq(b[o + k], w, i) end
		check.eq(b[o + 1], i * 10 + 1, "its place stays")
	end
	check.eq(b[9], 7, "alpha stays")
end)
check.run("only the first n corners; nothing kept, no garbage", function()
	local b = buf({ 100, 0, 0, 7 }, { 100, 0, 0, 7 }); G.colours(b, 1, G.PLAIN); check.eq(b[15], 100)
	check.near(require("lib.garbage")(function() G.colours(b, 2, G.PLAIN) end), 0, 0.01)
end)
check.run("the table of this build: a damaged one is none", function()
	check.eq(G.check(nil), nil); check.eq(G.check({ v = 2, tex = {} }), nil); check.eq(G.check({ v = 1 }), nil)
	local t = G.check({ v = 1, tex = { fx1 = { .3, .6, .2 }, fx2 = { .3 }, fx3 = 5 } }); check.eq(t.fx1[2], .6); check.eq(t.fx2, nil); check.eq(t.fx3, nil)
end)
