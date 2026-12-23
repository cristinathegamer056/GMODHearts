-- The player's own portraits in the HP gauge (decided, 2026-12-22; D-HUD-67). Pure: no GMod globals (glue: cl_ownface.lua, drawn by cl_hud.lua drawFace).
--   OwnFace.DIR, OwnFace.USED              below garrysmod/data: the player's folder; our copies of what is in use (cl_ownface.lua says why)
--   OwnFace.NAMES = { "sora", "sora_hurt", .. }      every file name the folder may have, without .png
--   OwnFace.pick(who, state) -> { name .. }          the files to look for, best first; none there = the built-in face. who = "sora" | a form's key |
--       "roxas"; state = "normal" | "hurt" | "low" | "beaten". The same one's nearest face, never another one's
--   OwnFace.ALL[name] = { [state] = file name }      name = "sora_all" ..: one picture with all four faces of somebody, and the file each box stands for
--   OwnFace.cells(w, h) -> { [state] = { u0, v0, u1, v1 (half a pixel inside, so that nothing of the next box shows), w, h (a box's size) } }
--   OwnFace.empty(cell, alpha, sw, sh) -> true       nothing to see in that box; alpha(x, y) -> 0..255 | nil of the picture, which GMod holds as sw x sh
--   OwnFace.check(bytes[, all]) -> w, h | nil, why   is this a whole PNG of a size we take? all = one with four boxes
--   OwnFace.hint(file name) -> text | nil            what to do about a file in the folder whose name we do not know; nil = fine, or none of our business
--   OwnFace.odd(w, h) -> true                        a picture with all faces that hardly has four boxes, two by two (a strip of faces)
--   OwnFace.ours(file name) -> true                  a copy in portrait_used that we made: <one of NAMES>_<checksum>.png
--   OwnFace.box(w, h) -> x0, y0, x1, y1              where a picture of w x h goes, HUD units from the gauge's middle: whole, not stretched, in BOX
--   OwnFace.template([all]) -> bytes                 a PNG with guide lines, drawn here (no picture of anybody)
--   OwnFace.README, OwnFace.WHERE                    the text for the folder; how a player gets there
local bit = bit or require("bit") -- luacheck: ignore
local OwnFace = {}

OwnFace.DIR = "kh2sora/portrait"
OwnFace.USED = "kh2sora/portrait_used"
OwnFace.WHERE = "Open your Garry's Mod folder (Steam: right-click Garry's Mod > Manage > Browse local files), then garrysmod > data > kh2sora > portrait."
OwnFace.MAX_BYTES, OwnFace.MAX_SIDE = 8 * 1024 * 1024, 2048 -- (ours)
OwnFace.WHO = { "sora", "valor", "wisdom", "limit", "master", "final", "anti", "roxas" }
OwnFace.STATES = { "normal", "hurt", "low", "beaten" }

local function file(who, state)
	local n = (who == "sora" or who == "roxas") and who or "sora_" .. who
	return state == "normal" and n or n .. "_" .. state
end
OwnFace.NAMES = {}
local PICK = {}
OwnFace.ALL = {}
for _, w in ipairs(OwnFace.WHO) do
	for _, s in ipairs(OwnFace.STATES) do
		OwnFace.NAMES[#OwnFace.NAMES + 1] = file(w, s)
		local o = { file(w, s) }
		if s == "beaten" then o[#o + 1] = file(w, "low") end
		if s ~= "normal" then o[#o + 1] = file(w, "normal") end
		PICK[w .. "/" .. s] = o
	end
	local a = {}
	for _, s in ipairs(OwnFace.STATES) do a[s] = file(w, s) end
	OwnFace.ALL[file(w, "all")] = a
	OwnFace.NAMES[#OwnFace.NAMES + 1] = file(w, "all")
end
function OwnFace.pick(who, state) return PICK[who .. "/" .. state] end

local function be32(s, i)
	local a, b, c, d = s:byte(i, i + 3)
	return ((a * 256 + b) * 256 + c) * 256 + d
end
-- top left normal, top right hurt, bottom left low HP, bottom right beaten
local AT = { normal = { 0, 0 }, hurt = { 1, 0 }, low = { 0, 1 }, beaten = { 1, 1 } }
function OwnFace.cells(w, h)
	local o, a, b = {}, w / 2, h / 2
	for s, p in pairs(AT) do o[s] = { u0 = p[1] * a + 0.5, v0 = p[2] * b + 0.5, u1 = (p[1] + 1) * a - 0.5, v1 = (p[2] + 1) * b - 0.5, w = a, h = b, x = p[1], y = p[2] } end
	return o
end
local LOOKS = 64 -- places looked at each way in a box (ours); a filled one is known at the first few
function OwnFace.empty(c, alpha, sw, sh)
	local a, b = sw / 2, sh / 2
	local nx, ny = math.min(LOOKS, math.floor(a)), math.min(LOOKS, math.floor(b))
	for j = 0, ny - 1 do
		local y = math.floor((c.y + ((j + math.floor(ny / 2)) % ny + 0.5) / ny) * b) -- (from the middle down, then from the top)
		for i = 0, nx - 1 do
			local v = alpha(math.floor((c.x + (i + 0.5) / nx) * a), y)
			if v == nil or v > 8 then return false end
		end
	end
	return true
end
local function whole(s) -- from piece to piece (length, kind, data, checksum) to the last one; what stands behind it does not matter
	local i = 9
	while i + 11 <= #s do
		if s:sub(i + 4, i + 7) == "IEND" then return true end
		i = i + 12 + be32(s, i)
	end
	return false
end
function OwnFace.check(s, all)
	if #s > OwnFace.MAX_BYTES then return nil, ("the file is bigger than %d MB"):format(OwnFace.MAX_BYTES / 1048576) end
	if s:sub(1, 8) ~= "\137PNG\r\n\26\n" then return nil, "it is not a PNG picture" end
	if #s < 45 or s:sub(13, 16) ~= "IHDR" or not whole(s) then return nil, "the picture is damaged or cut off" end
	local w, h = be32(s, 17), be32(s, 21)
	if w < (all and 16 or 8) or h < (all and 16 or 8) then return nil, ("%d x %d is too small"):format(w, h) end
	if w > OwnFace.MAX_SIDE or h > OwnFace.MAX_SIDE then return nil, ("%d x %d is too big, at most %d each way"):format(w, h, OwnFace.MAX_SIDE) end
	return w, h
end

local KNOWN = { ["readme.txt"] = true, ["template.png"] = true, ["template_all.png"] = true }
local IS = {}
for _, n in ipairs(OwnFace.NAMES) do IS[n], KNOWN[n .. ".png"] = true, true end
local PICTURE = { png = true, jpg = true, jpeg = true, webp = true, bmp = true, gif = true, tga = true }
function OwnFace.hint(name)
	local f = name:lower() -- (Windows does not mind)
	if KNOWN[f] then return nil end
	local stem, ext = f:match("^(.*)%.([^.]*)$")
	if not stem then return IS[f] and ("it has no ending, call it %s.png"):format(f) or nil end
	if not PICTURE[ext] then return nil end
	local first, second = stem:match("^(.*)%.([^.]*)$")
	if first and PICTURE[second] then
		return second == "png" and IS[first] and ("it has two endings, and Windows hides the last one. Take one away, so that it is really called %s.png"):format(first)
			or ("it has two endings, and Windows hides the last one. Save it as a PNG and call it %s.png"):format(IS[first] and first or "sora")
	end
	if IS[stem] then return ("save it as a PNG, called %s.png"):format(stem) end
	return "no picture has this name. All names are in readme.txt"
end
function OwnFace.odd(w, h) return math.max(w, h) / math.min(w, h) > 1.5 end
function OwnFace.ours(name) return IS[name:match("^(.-)_%d+%.png$") or ""] == true end

-- KH2's own face stands in 70 x 95 units, -36 .. 34 across and -50 .. 45 down from the gauge's middle (DATA P_EX100.a.us 'face'). A picture gets that
-- height, and as much to the sides: a square, so that 512 x 512 fills it
OwnFace.BOX = { x = -1, y = -2.5, side = 95 }
function OwnFace.box(w, h)
	local B = OwnFace.BOX
	local k = B.side / math.max(w, h)
	local a, b = w * k / 2, h * k / 2
	return B.x - a, B.y - b, B.x + a, B.y + b
end

-- ---------------------------------------------------------------- the template
local T = 512
OwnFace.GUIDES = { hair = 0.03, eyes = 0.47, chin = 0.63, chest = 0.83, pendant = 0.93, left = 0.13, right = 0.87 } -- of the picture's side
local LEVELS = { "hair", "eyes", "chin", "chest", "pendant" }
local MARK, MARK_X, MARK_Y = 14, 14, 30
local function crc32(s)
	local t = {}
	for i = 0, 255 do
		local c = i
		for _ = 1, 8 do c = bit.band(c, 1) == 1 and bit.bxor(bit.rshift(c, 1), 0xEDB88320) or bit.rshift(c, 1) end
		t[i] = c
	end
	local c = -1
	for i = 1, #s do c = bit.bxor(t[bit.band(bit.bxor(c, s:byte(i)), 255)], bit.rshift(c, 8)) end
	return bit.bnot(c)
end
local function u32(n) return string.char(bit.band(bit.rshift(n, 24), 255), bit.band(bit.rshift(n, 16), 255), bit.band(bit.rshift(n, 8), 255), bit.band(n, 255)) end
local function chunk(kind, s) return u32(#s) .. kind .. s .. u32(crc32(kind .. s)) end
local function stored(s) -- a zlib stream without compression
	local o, a, b = { "\120\1" }, 1, 0
	for i = 1, #s do a = (a + s:byte(i)) % 65521; b = (b + a) % 65521 end
	for i = 1, #s, 65535 do
		local p = s:sub(i, i + 65534)
		local n = #p
		o[#o + 1] = string.char(i + 65535 > #s and 1 or 0, n % 256, math.floor(n / 256), 255 - n % 256, 255 - math.floor(n / 256)) .. p
	end
	o[#o + 1] = u32(b * 65536 + a)
	return table.concat(o)
end
local function lineOf(y, marks) -- one line of the picture: 4 dots a byte. marks = how many squares stand in the upper left corner
	local G, B = OwnFace.GUIDES, OwnFace.BOX
	local ox, oy = (0.5 - B.x / B.side) * T, (0.5 - B.y / B.side) * T -- the gauge's middle in the picture
	local function u(units) return units / B.side * T end
	local row = {}
	for x = 0, T - 1, 4 do
		local v = 0
		for i = 0, 3 do
			local px = x + i
			local c = 0 -- 0 nothing, 1 white, 2 yellow, 3 green
			local r = math.sqrt((px + 0.5 - ox) ^ 2 + (y + 0.5 - oy) ^ 2)
			if math.abs(r - u(30)) < 1 or math.abs(r - u(45)) < 1 then c = 3 end -- the HP ring: its inner and outer edge
			if (px + y) % 12 < 7 then
				for _, k in ipairs(LEVELS) do if math.abs(y - G[k] * T) < 1.5 then c = 2 end end
				if math.abs(px - G.left * T) < 1.5 or math.abs(px - G.right * T) < 1.5 or math.abs(px - T / 2 - u(1)) < 1 then c = 2 end
			end
			if px < 3 or y < 3 or px >= T - 3 or y >= T - 3 then c = 1 end
			if y >= MARK_Y and y < MARK_Y + MARK and px >= MARK_X and px < MARK_X + marks * 2 * MARK and (px - MARK_X) % (2 * MARK) < MARK then c = 1 end
			v = v * 4 + c
		end
		row[#row + 1] = string.char(v)
	end
	return table.concat(row)
end
function OwnFace.template(all)
	local plain, rows = {}, {}
	for y = 0, T - 1 do plain[y] = lineOf(y, 0) end
	if not all then
		for y = 0, T - 1 do rows[#rows + 1] = "\0" .. plain[y] end
	else -- the same lines in four boxes; the number of white squares in a box's corner: 1 normal, 2 hurt, 3 low HP, 4 beaten
		for half = 0, 1 do
			for y = 0, T - 1 do
				local mark = y >= MARK_Y and y < MARK_Y + MARK
				rows[#rows + 1] = "\0" .. (mark and lineOf(y, half * 2 + 1) .. lineOf(y, half * 2 + 2) or plain[y] .. plain[y])
			end
		end
	end
	local side = all and 2 * T or T
	return "\137PNG\r\n\26\n" .. chunk("IHDR", u32(side) .. u32(side) .. "\2\3\0\0\0") .. chunk("PLTE", "\0\0\0\255\255\255\255\220\80\90\220\60") .. chunk("tRNS", "\0\255\255\255")
		.. chunk("IDAT", stored(table.concat(rows))) .. chunk("IEND", "")
end

OwnFace.README = table.concat({
	"GMODHearts: your own portraits",
	"==============================",
	"",
	"Put your own pictures into this folder, and GMODHearts shows them at your health bar instead of the built-in portrait.",
	"Only you see them. Nothing is sent to other players. Please use only pictures you may use.",
	"",
	"How to get to this folder again:",
	"  Open your Garry's Mod folder (Steam: right-click Garry's Mod > Manage > Browse local files),",
	"  then garrysmod > data > kh2sora > portrait.",
	"",
	"Every file is optional:",
	"  sora.png           Sora",
	"  sora_hurt.png      when he is hit",
	"  sora_low.png       when his health is low",
	"  sora_beaten.png    when a boss has beaten him",
	"  roxas.png, roxas_hurt.png, roxas_low.png, roxas_beaten.png      when you play as Roxas",
	"  sora_valor.png, sora_wisdom.png, sora_limit.png, sora_master.png, sora_final.png, sora_anti.png      in a Drive Form,",
	"      each also with _hurt, _low and _beaten, for example sora_valor_hurt.png",
	"",
	"One picture with all four faces:",
	"  sora_all.png, roxas_all.png, and for the forms sora_valor_all.png, sora_wisdom_all.png and so on.",
	"  It is cut into four boxes of the same size, two above and two below:",
	"      top left: normal          top right: hurt",
	"      bottom left: low health   bottom right: beaten",
	"  1024 x 1024 is a good size (each box 512 x 512). template_all.png shows the boxes; the white squares in a box's corner count",
	"  them: 1 normal, 2 hurt, 3 low health, 4 beaten.",
	"  A box with nothing in it counts as a missing file. If there is also a file for one face, such as sora_hurt.png, that file is used.",
	"  A picture with another number of faces or another order does not work: rearrange it or cut it apart first, in a program that",
	"  keeps see-through backgrounds, for example paint.net or GIMP.",
	"",
	"What happens when a file is not there:",
	"  - no _beaten: the _low picture, then the plain one",
	"  - no _hurt or no _low: the plain one of the same character or form",
	"  - no plain one either: the built-in portrait. So with only sora.png, Sora has your picture in every state, and the Drive",
	"    Forms and Roxas keep the built-in ones.",
	"The red colour at low health and at a hit is added by the game, your pictures do not need it.",
	"",
	"The pictures:",
	"  - PNG with a see-through background. 512 x 512 is a good size. At most 2048 x 2048 and 8 MB.",
	"  - A picture that is not square is fitted in whole; it is never stretched.",
	"  - template.png shows where things should be. White: the edge of the picture. Green: the ring of the health bar.",
	"    Yellow lines from top to bottom: top of the hair, eyes, chin, chest, lower end of a pendant. The yellow lines at the",
	"    sides: how wide the hair is.",
	"",
	"After you have changed something: GMODHearts settings > Screen and controls > Reload own portraits, or type",
	"kh2sora_portraits_reload into the console. A picture that cannot be used is named in the console, with the reason.",
	"To switch your pictures off: the option \"Use own portraits\" in the same place.",
	"",
}, "\r\n")

return OwnFace
