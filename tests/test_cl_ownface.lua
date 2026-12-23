-- cl_ownface.lua with cl_hud.lua: the player's own portraits at the health bar (D-HUD-67): the folder, loading, whose face in which state, broken
-- files, reload, the switch. The disk is a table; pictures are made-up bytes with a PNG's head.
local check = require("lib.check")
local Stub = require("lib.hud_stub")
local function u32(n) return string.char(math.floor(n / 16777216) % 256, math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256) end
local function png(w, h, salt) return "\137PNG\r\n\26\n" .. u32(13) .. "IHDR" .. u32(w) .. u32(h) .. "\8\6\0\0\0crc!" .. (salt and u32(#salt) .. "tEXt" .. salt .. "crc!" or "") .. u32(0) .. "IEND\174\66\96\130" end
local DIR = "kh2sora/portrait/"
local C = 0x80808080
local function faceSeq(T, name)
	local q = { sheet = name, sprites = {}, parts = {}, sgroups = {}, anims = {}, agroups = {} }
	for g = 0, 3 do
		q.sprites[g] = { 0, 0, 8, 8, 0, 0, C, C, C, C }; q.parts[g] = { -36, -50, 34, 45, g }; q.sgroups[g] = { g, 1 }
		local c = g == 3 and C or 0x80202080 -- red but for the normal one
		q.anims[g] = { 0x31, g, 0, g == 1 and 10 or 59, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, c, c }
		q.agroups[g] = { g, 1, g == 1 and 1 or 0, 0, 0, 0, 0, 0, 0, 0, 0 }
	end
	T.seqs[name] = q
	T.sheets[name] = { mat = "kh2sora/hud/" .. name, w = 32, h = 32, tw = 32, th = 32, ps2w = 8, ps2h = 8, scale = 4, src = "GUESS made-up fixture" }
end
local function rig(files, o)
	o = o or {}
	local disk, reads, cmds, said, who = {}, 0, {}, {}, "sora"
	for n, s in pairs(files) do disk[DIR .. n] = s end
	_G.file = { Exists = function(p) return disk[p] ~= nil end, Size = function(p) return disk[p] and #disk[p] end, Read = function(p) reads = reads + 1; return disk[p] end,
		Write = function(p, s) disk[p] = s end, Delete = function(p) disk[p] = nil end, CreateDir = function() end,
		Find = function(pat) local out, d = {}, pat:gsub("%*[%.png]*$", ""); for p in pairs(disk) do if p:sub(1, #d) == d then out[#out + 1] = p:sub(#d + 1) end end return out, {} end }
	_G.util = { CRC = function(s) local n = 0; for i = 1, #s do n = (n * 31 + s:byte(i)) % 2147483647 end return tostring(n) end }
	_G.concommand = { Add = function(n, f) cmds[n] = f end }
	_G.chat = { AddText = function(...) local t = {}; for _, v in ipairs({ ... }) do if type(v) == "string" then t[#t + 1] = v end end said[#said + 1] = table.concat(t) end }
	_G.color_white = {}
	local S = Stub.new({ nomesh = true, files = { "cl_hud.lua", "cl_ownface.lua" }, groups = { { 122, {} }, { 125, {} }, { 126, {} }, { 127, {} }, { 137, {} }, { 132, {} } }, edit = function(T)
		faceSeq(T, "face"); faceSeq(T, "face_valor"); if o.roxas then faceSeq(T, "face_roxas") end
	end })
	S.disk, S.cmds, S.said = disk, cmds, said
	local M = _G.Material
	S.opts = {}
	_G.Material = function(n, how) -- o.filled[file name] = { [box 1 .. 4] = true }: what can be seen in a picture with four faces of 64 x 64
		local m, f = M(n), n:match("portrait_used/(.-)_%d+%.png$"); if f then S.opts[f] = how end
		local b = o.filled and o.filled[f]
		if b then
			m.Width, m.Height = function() return 64 end, function() return 64 end
			m.GetColor = function(_, x, y) return { r = 0, g = 0, b = 0, a = b[(x >= 32 and 2 or 1) + (y >= 32 and 2 or 0)] and 255 or 0 } end
		end
		return m
	end
	S.K.CharacterOf = function() return who end
	S.me.hp, S.me.max, S.me.left, S.me.total, S.me.form = 100, 100, 0, 0, 0
	function S.me:GetKS_form() return self.form end
	function S.char(w) who = w end
	function S.reads() return reads end
	function S.ticks(n) for _ = 1, n or 60 do S.hooks["Think/kh2sora_ownface"]() end end
	-- what is drawn as his face: own:<file> | the built-in sheet; its polygon
	function S.face()
		S.paint()
		local t, poly = {}, nil
		for _, p in ipairs(S.polys) do
			local a = p.mat:match("portrait_used/(.-)_%d+%.png"); local b = p.mat:match("hud/(face.*)$")
			if a or b then t[#t + 1] = a and "own:" .. a or b; poly = p end
		end
		return table.concat(t, ","), poly
	end
	S.think(); S.ticks()
	return S
end

check.run("no files: the built-in face, and the folder has its readme and template", function()
	local S = rig({}); check.eq(S.face(), "face"); check.eq(S.disk[DIR .. "readme.txt"]:find("sora_hurt.png", 1, true) ~= nil, true); check.eq(S.disk[DIR .. "template.png"]:sub(2, 4), "PNG"); check.eq(S.disk[DIR .. "template_all.png"]:sub(2, 4), "PNG")
	check.eq(S.seen("PORTRAIT"), 0, "nothing to say"); S.disk[DIR .. "readme.txt"] = "mine"; S.ticks(); check.eq(S.disk[DIR .. "readme.txt"], "mine", "a file that is there stays")
end)

check.run("only sora.png: every state of Sora, not the forms, not Roxas; KH2's colour on it", function()
	local S = rig({ ["sora.png"] = png(512, 512) }, { roxas = true }); local s, p = S.face(); check.eq(s, "own:sora"); check.eq(p.r, 255)
	local w, h = p[3][1] - p[1][1], p[3][2] - p[1][2]; check.near(w, h, 1e-6, "square stays square"); check.eq(p[3][3], 1); check.eq(p[3][4], 1)
	S.me.hp = 80; s, p = S.face(); check.eq(s, "own:sora"); check.eq(p.g < 100 and p.r > 200, true, "a hit: red " .. p.r .. " " .. p.g)
	S.me.form, S.me.left, S.me.total = 1, 900, 900; check.eq(S.face(), "face_valor"); S.me.form, S.me.left, S.me.total = 0, 0, 0
	S.char("roxas"); check.eq(S.face(), "face_roxas")
end)

check.run("all four states, a form's own, Roxas' own also in a build without his face", function()
	local S = rig({ ["sora.png"] = png(300, 512), ["sora_hurt.png"] = png(300, 512, "h"), ["sora_low.png"] = png(300, 512, "l"), ["sora_beaten.png"] = png(300, 512, "b"),
		["sora_valor.png"] = png(300, 512, "v"), ["roxas.png"] = png(300, 512, "r") })
	check.eq(S.face(), "own:sora"); S.me.hp = 80; check.eq(S.face(), "own:sora_hurt"); for _ = 1, 20 do S.paint() end; check.eq(S.face(), "own:sora")
	S.me.hp = 15; for _ = 1, 30 do S.paint() end; check.eq(S.face(), "own:sora_low"); S.K.DownT0 = function() return 5 end; check.eq(S.face(), "own:sora_beaten"); S.K.DownT0 = nil
	S.me.form, S.me.left, S.me.total = 1, 900, 900; check.eq(S.face(), "own:sora_valor", "low HP, no picture for it: the form's plain one"); S.me.form, S.me.left, S.me.total = 0, 0, 0
	S.me.hp = 100; S.char("roxas"); check.eq(S.face(), "own:roxas")
end)

check.run("one picture with four faces: every state its box, a file of its own wins, an empty box is a missing file", function()
	local function part(S) local s, p = S.face(); return s .. (" %.4f %.4f %.4f %.4f"):format(p[1][3], p[1][4], p[3][3], p[3][4]), p end
	local A, a, b, c, d = "own:sora_all ", "0.0078 0.0078 0.4922 0.4922", "0.5078 0.0078 0.9922 0.4922", "0.0078 0.5078 0.4922 0.9922", "0.5078 0.5078 0.9922 0.9922"
	local four = { sora_all = { true, true, true, true } }
	local S = rig({ ["sora_all.png"] = png(64, 64) }, { filled = four }); local s, p = part(S); check.eq(s, A .. a); check.near(p[3][1] - p[1][1], p[3][2] - p[1][2], 1e-6); check.eq(S.opts.sora_all, "smooth", "no smaller copies: they mix the boxes")
	S.me.hp = 80; check.eq((part(S)), A .. b); S.me.hp = 15; for _ = 1, 30 do S.paint() end; check.eq((part(S)), A .. c); S.K.DownT0 = function() return 5 end; check.eq((part(S)), A .. d)
	S = rig({ ["sora_all.png"] = png(64, 64), ["sora_hurt.png"] = png(64, 64, "h") }, { filled = four }); check.eq((part(S)), A .. a); S.me.hp = 80; check.eq(S.face(), "own:sora_hurt", "its own file"); check.eq(S.seen("2 used, 0 not"), 1)
	S = rig({ ["sora_all.png"] = png(64, 64) }, { filled = { sora_all = { true, false, true, false } } }); S.me.hp = 80; check.eq((part(S)), A .. a, "nothing in the hurt box: the normal one"); S.K.DownT0 = function() return 5 end; check.eq((part(S)), A .. c, "beaten: low HP's")
	S = rig({ ["sora_all.png"] = png(64, 64) }, { filled = { sora_all = {} } }); check.eq(S.face(), "face"); check.eq(S.seen("PORTRAIT sora_all.png is not used: there is nothing in its four boxes"), 1)
	S = rig({ ["sora_valor_all.png"] = png(64, 32) }, { filled = { sora_valor_all = { true, true, true, true } } }); check.eq(S.face(), "face"); S.me.form, S.me.left, S.me.total = 1, 900, 900; s, p = S.face(); check.eq(s, "own:sora_valor_all"); check.near((p[3][1] - p[1][1]) / 2, p[3][2] - p[1][2], 1e-6, "a box twice as wide as high stays so")
end)

check.run("names that do not fit: said on reload, in the chat and the console; nothing of the player's is deleted", function()
	local S = rig({ ["sora.png.png"] = png(64, 64), ["roxas.jpg"] = "x", ["sora_angry.png"] = png(64, 64), ["notes.txt"] = "x", ["Sora_Low.PNG"] = png(64, 64) })
	S.disk["kh2sora/portrait_used/holiday.png"] = "mine"; S.disk["kh2sora/portrait_used/holiday_2024.png"] = "mine"; S.disk["kh2sora/portrait_used/sora_12345.png"] = "an old copy"
	check.eq(S.seen("PORTRAIT sora.png.png is not used"), 1, "in the console also at the start"); check.eq(#S.said, 0)
	S.cmds.kh2sora_portraits_reload(); S.ticks()
	local all = table.concat(S.said, "\n"); for _, w in ipairs({ "sora.png.png", "roxas.jpg", "sora_angry.png" }) do check.eq(all:find(w, 1, true) ~= nil, true, w .. ": " .. all) end
	check.eq(all:find("notes", 1, true), nil); check.eq(all:lower():find("sora_low", 1, true), nil, "Windows does not mind big letters"); check.eq(all:find("template", 1, true), nil); check.eq(all:find("No own portraits found", 1, true), nil)
	check.eq(S.disk["kh2sora/portrait_used/holiday.png"], "mine"); check.eq(S.disk["kh2sora/portrait_used/holiday_2024.png"], "mine"); check.eq(S.disk["kh2sora/portrait_used/sora_12345.png"], nil)
	local many = {}; for i = 1, 9 do many["pic" .. i .. ".png"] = png(9, 9) end; S = rig(many); S.cmds.kh2sora_portraits_reload(); S.ticks(); check.eq(#S.said <= 6, true, "not a wall of text: " .. #S.said)
end)

check.run("a strip of faces as sora_all.png: used as it is, with a word about the four boxes", function()
	local full = { sora_all = { true, true, true, true } }
	local S = rig({ ["sora_all.png"] = png(1024, 512) }, { filled = full }); S.cmds.kh2sora_portraits_reload(); S.ticks()
	check.eq(S.face(), "own:sora_all"); local all = table.concat(S.said, "\n"); check.eq(all:find("template_all.png", 1, true) ~= nil, true, all)
	S = rig({ ["sora_all.png"] = png(1000, 900) }, { filled = full }); S.cmds.kh2sora_portraits_reload(); S.ticks(); check.eq(table.concat(S.said, "\n"):find("template_all", 1, true), nil)
end)

check.run("broken, huge and wrong files: one line each, the built-in face", function()
	local S = rig({ ["sora.png"] = "GIF89a", ["sora_hurt.png"] = png(5000, 5000), ["roxas.png"] = png(64, 64) })
	check.eq(S.face(), "face"); check.eq(S.seen("PORTRAIT sora.png is not used"), 1); check.eq(S.seen("PORTRAIT sora_hurt.png is not used: 5000 x 5000 is too big"), 1); check.eq(S.seen("1 used, 2 not"), 1)
	S.ticks(200); check.eq(S.seen("is not used"), 2, "said once")
end)

check.run("read once; reload takes the changed picture and drops the old copy; the switch", function()
	local S = rig({ ["sora.png"] = png(64, 64, "one") }); S.face(); local n = S.reads(); for _ = 1, 50 do S.paint() S.ticks(1) end; check.eq(S.reads(), n)
	local _, a = S.face(); S.disk[DIR .. "sora.png"] = png(64, 64, "two"); S.ticks(); local _, b = S.face(); check.eq(a.mat, b.mat, "not by itself")
	S.cmds.kh2sora_portraits_reload(); S.ticks(); _, b = S.face(); check.eq(a.mat ~= b.mat, true, "another name, so GMod reads it anew")
	local left = 0; for p in pairs(S.disk) do if p:find("portrait_used", 1, true) then left = left + 1 end end; check.eq(left, 1); check.eq(S.said[1], "[GMODHearts] 1 own portrait loaded.")
	S.cv.kh2sora_own_portraits = 0; check.eq(S.face(), "face"); S.cv.kh2sora_own_portraits = 1; check.eq(S.face(), "own:sora")
	S.disk[DIR .. "sora.png"] = nil; S.cmds.kh2sora_portraits_reload(); S.ticks(); check.eq(S.face(), "face"); check.eq(S.said[2]:find("No own portraits found", 1, true) ~= nil, true)
	S.cmds.kh2sora_portraits_folder(); local where = S.said[#S.said]; check.eq(where:find("Browse local files", 1, true) ~= nil and where:find("garrysmod > data > kh2sora > portrait", 1, true) ~= nil, true, where)
end)
