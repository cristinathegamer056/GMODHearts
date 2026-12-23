-- core/ownface.lua: the player's own portraits: which file for whom, what is a picture, where it goes, the template (D-HUD-67)
local check = require("lib.check")
local O = require("kh2sora.core.ownface")

check.run("which files, best first: the same one's nearest face, never another one's", function()
	local function p(w, s) return table.concat(O.pick(w, s), " ") end
	check.eq(p("sora", "normal"), "sora"); check.eq(p("sora", "hurt"), "sora_hurt sora"); check.eq(p("sora", "beaten"), "sora_beaten sora_low sora")
	check.eq(p("valor", "low"), "sora_valor_low sora_valor"); check.eq(p("roxas", "hurt"), "roxas_hurt roxas")
	check.eq(#O.NAMES, 40); check.eq(p("sora", "low"), "sora_low sora"); check.eq(O.pick("nobody", "low"), nil)
	local forms = require("kh2sora.core.forms").DEFS
	for _, f in pairs(forms) do check.eq(O.pick(f.key, "normal") ~= nil, true, f.key) end
	for _, n in ipairs(O.NAMES) do local w = n:match("^sora_(%a+)") or n:match("^%a+"); check.eq(O.README:find(w == "hurt" and "sora_hurt" or w, 1, true) ~= nil, true, n) end
end)

local function u32(n) return string.char(math.floor(n / 16777216) % 256, math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256) end
local function png(w, h) return "\137PNG\r\n\26\n" .. u32(13) .. "IHDR" .. u32(w) .. u32(h) .. "\8\6\0\0\0crc!" .. u32(0) .. "IEND\174\66\96\130" end
check.run("what is a picture", function()
	local w, h = O.check(png(300, 512)); check.eq(w, 300); check.eq(h, 512)
	local function why(s) local a, b = O.check(s); check.eq(a, nil); return b end
	check.eq(why("\255\216\255 a jpg"), "it is not a PNG picture"); check.eq(why(""), "it is not a PNG picture"); check.eq(why(png(300, 512):sub(1, 40)), "the picture is damaged or cut off")
	check.eq(why(png(300, 512):sub(1, -9) .. "xxxxxxxx"), "the picture is damaged or cut off")
	check.eq(why(png(4096, 512)):find("too big", 1, true) ~= nil, true); check.eq(why(png(2, 2)):find("too small", 1, true) ~= nil, true)
	check.eq(why(png(9, 9) .. ("x"):rep(O.MAX_BYTES)):find("bigger than 8 MB", 1, true) ~= nil, true)
end)

check.run("a good picture with something behind its end; one that stops in the middle", function()
	local s = png(300, 512); check.eq(O.check(s .. ("junk"):rep(5000)), 300); check.eq(O.check(s .. "IEND"), 300)
	local long = s:sub(1, 33) .. u32(400) .. "IDAT" .. ("IEND"):rep(100) .. "crc!"; check.eq(O.check(long .. s:sub(34)), 300); check.eq(O.check(long), nil, "IEND only inside the picture's data"); check.eq(O.check(long:sub(1, 200)), nil)
end)

check.run("a word for names that do not fit", function()
	local function h(n) return O.hint(n) or "" end
	for _, n in ipairs({ "sora.png", "SORA_All.PNG", "roxas_hurt.png", "readme.txt", "template.png", "template_all.png", "work.psd", "sora.xcf", "desktop.ini" }) do check.eq(O.hint(n), nil, n) end
	check.eq(h("sora.png.png"):find("Windows hides", 1, true) ~= nil, true); check.eq(h("sora.png.png"):find("sora.png", 1, true) ~= nil, true)
	for _, n in ipairs({ "sora.jpg", "sora.JPEG", "sora.webp", "sora.bmp", "sora.jpg.png" }) do check.eq(h(n):find(n == "sora.jpg.png" and "Windows hides" or "save it as a PNG", 1, true) ~= nil, true, n .. ": " .. h(n)) end
	check.eq(h("sora"):find("sora.png", 1, true) ~= nil, true, "no ending"); check.eq(h("sora_happy.png"):find("readme.txt", 1, true) ~= nil, true); check.eq(h("holiday.jpg"):find("readme.txt", 1, true) ~= nil, true)
	check.eq(O.odd(1024, 512), true); check.eq(O.odd(512, 1024), true); check.eq(O.odd(1024, 1024), false); check.eq(O.odd(1000, 760), false)
end)

check.run("fitted in whole, not stretched, in the middle of KH2's place", function()
	local x0, y0, x1, y1 = O.box(512, 512); check.eq(y0, -50); check.eq(y1, 45); check.near(x1 - x0, 95, 1e-9); check.near((x0 + x1) / 2, -1, 1e-9)
	x0, y0, x1, y1 = O.box(300, 600); check.near((x1 - x0) * 2, y1 - y0, 1e-9); check.near(y1 - y0, 95, 1e-9)
	x0, y0, x1, y1 = O.box(600, 300); check.near(x1 - x0, 95, 1e-9); check.near((y0 + y1) / 2, -2.5, 1e-9); check.near(y1 - y0, 47.5, 1e-9)
end)

check.run("one picture with four faces: which box is what, half a pixel inside, any size", function()
	local a = O.ALL.sora_all; check.eq(a.normal, "sora"); check.eq(a.beaten, "sora_beaten"); check.eq(O.ALL.sora_valor_all.hurt, "sora_valor_hurt"); check.eq(O.ALL.roxas_all.low, "roxas_low"); check.eq(O.ALL.sora, nil)
	local c = O.cells(1024, 1024); local function at(s) local b = c[s]; return table.concat({ b.u0, b.v0, b.u1, b.v1 }, " ") end
	check.eq(at("normal"), "0.5 0.5 511.5 511.5"); check.eq(at("hurt"), "512.5 0.5 1023.5 511.5"); check.eq(at("low"), "0.5 512.5 511.5 1023.5"); check.eq(at("beaten"), "512.5 512.5 1023.5 1023.5")
	c = O.cells(301, 500); check.eq(at("hurt"), "151 0.5 300.5 249.5", "an odd width: halved all the same"); check.eq(c.hurt.w, 150.5); check.eq(c.hurt.h, 250)
	check.eq(O.check(png(12, 12), true), nil, "boxes of 6 x 6"); check.eq(O.check(png(12, 12)), 12)
end)

check.run("a box with nothing in it", function()
	local c, asked = O.cells(1024, 1024), 0
	local function dot(px, py, r) return function(x, y) asked = asked + 1; check.eq(x >= 0 and x < 1024 and y >= 0 and y < 1024 and x == math.floor(x), true); return (x - px) ^ 2 + (y - py) ^ 2 < r * r and 255 or 0 end end
	local f = dot(768, 256, 60); check.eq(O.empty(c.normal, f, 1024, 1024), true); check.eq(O.empty(c.hurt, f, 1024, 1024), false); check.eq(O.empty(c.low, f, 1024, 1024), true); check.eq(O.empty(c.beaten, f, 1024, 1024), true)
	check.eq(asked < 4 * 64 * 64, true, "not every dot: " .. asked); asked = 0; O.empty(c.hurt, f, 1024, 1024); check.eq(asked < 64, true, "a filled one is known at once: " .. asked)
	check.eq(O.empty(c.normal, function() return nil end, 1024, 1024), false, "GMod does not tell: taken as filled")
	check.eq(O.empty(O.cells(20, 20).low, function(x, y) return x < 10 and y >= 10 and 200 or 0 end, 20, 20), false, "a tiny one"); check.eq(O.empty(c.low, dot(128, 384, 20), 512, 512), false, "held smaller by GMod")
end)

check.run("the template: a whole PNG of our own, the readme plain text", function()
	local t = O.template(); local w, h = O.check(t); check.eq(w, 512); check.eq(h, 512); check.eq(#t < 100000, true)
	t = O.template(true); w, h = O.check(t, true); check.eq(w, 1024); check.eq(h, 1024); check.eq(#t < 300000, true)
	check.eq(O.README:find("[\128-\255]"), nil)
	if os.getenv("TEMPLATE") then local f = io.open(os.getenv("TEMPLATE"), "wb"); f:write(t); f:close() end -- (the one with four boxes)
end)
