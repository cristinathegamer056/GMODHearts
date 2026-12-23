KH2Sora = KH2Sora or {}
-- The player's own portraits: garrysmod/data/kh2sora/portrait/*.png, on their own screen only (core/ownface.lua: names, sizes, the readme and the template
-- put there at the first start). cl_hud.lua's drawFace asks KH2Sora.OwnFace(who, state) -> { mat, sheet, poly } | nil (the built-in face).
-- Read once, one file a Think, when Sora's HUD is first shown, and again by "Reload own portraits" / kh2sora_portraits_reload; nothing per frame.
-- GMod keeps a picture by its file name until it is closed, so a changed sora.png would stay the old one: what is used is a copy in portrait_used/ whose
-- name has the content's checksum. Copies no longer used are deleted. sora_all.png and the like: four faces in one picture; a file of its own wins.
-- kh2sora_own_portraits 0 = the built-in faces. kh2sora_portraits_folder: says how to get to the folder (GMod cannot open one,
-- and does not tell its whole path: util.RelativePathToFull gives a data file's name back as it was, seen live 2026-12-22).
local OwnFace = include("kh2sora/core/ownface.lua")
local cv = CreateClientConVar("kh2sora_own_portraits", "1", true, false, "1 = your own pictures from data/kh2sora/portrait at the health bar, if there are any (this client only)", 0, 1)

local have, boxes = {}, {} -- file name -> entry: a file of its own | a box of a picture with all faces
local todo, nTodo, good, bad, keep, tell = nil, 0, 0, 0, {}, false
local made = 0
local words = {} -- what the player should know about their files: { console, chat }
local SAY = 4 -- of them in the chat at most (ours), the rest is in the console

local function put(name, text)
	local p = OwnFace.DIR .. "/" .. name
	if not file.Exists(p, "DATA") then file.Write(p, text()) end
end
local FOLDER = { -- a step a Think
	function() file.CreateDir(OwnFace.DIR); put("readme.txt", function() return OwnFace.README end) end,
	function() put("template.png", function() return OwnFace.template() end) end,
	function() put("template_all.png", function() return OwnFace.template(true) end) end,
}

local function entry(m, w, h, bw, bh, u0, v0, u1, v1) -- the part u0 .. v1 of a w x h picture, as big as a picture of bw x bh
	local x0, y0, x1, y1 = OwnFace.box(bw, bh)
	return { mat = m, sheet = { scale = 1, tw = w, th = h },
		poly = { { x = x0, y = y0, u = u0, v = v0 }, { x = x1, y = y0, u = u1, v = v0 }, { x = x1, y = y1, u = u1, v = v1 }, { x = x0, y = y1, u = u0, v = v1 } } }
end
local function read(name) -- -> true (used) | nil, why | nil (no such file)
	local p = OwnFace.DIR .. "/" .. name .. ".png"
	if not file.Exists(p, "DATA") then return nil end
	if (file.Size(p, "DATA") or 0) > OwnFace.MAX_BYTES then return nil, ("the file is bigger than %d MB"):format(OwnFace.MAX_BYTES / 1048576) end
	local s = file.Read(p, "DATA")
	if not s then return nil, "it cannot be read" end
	local all = OwnFace.ALL[name]
	local w, h = OwnFace.check(s, all ~= nil)
	if not w then return nil, h end
	local used = ("%s/%s_%s.png"):format(OwnFace.USED, name, util.CRC(s))
	if not file.Exists(used, "DATA") then
		file.CreateDir(OwnFace.USED)
		file.Write(used, s)
	end
	local m = Material("../data/" .. used, all and "smooth" or "smooth mips") -- (the smaller copies would mix the boxes at their edges)
	if not m or m:IsError() then return nil, "Garry's Mod cannot show it" end
	if all then
		if OwnFace.odd(w, h) then words[#words + 1] = { ("PORTRAIT %s.png is %d x %d"):format(name, w, h), name .. ".png needs four boxes, two by two. See template_all.png. It is used as it is." } end
		local sw, sh = m.Width and m:Width() or w, m.Height and m:Height() or h
		local function alpha(x, y) local c = m.GetColor and m:GetColor(x, y); return c and c.a end
		local n = 0
		for state, c in pairs(OwnFace.cells(w, h)) do
			if not OwnFace.empty(c, alpha, sw, sh) then
				n = n + 1
				boxes[all[state]] = entry(m, w, h, c.w, c.h, c.u0, c.v0, c.u1, c.v1)
			end
		end
		if n == 0 then return nil, "there is nothing in its four boxes" end
	else
		have[name] = entry(m, w, h, w, h, 0, 0, w, h)
	end
	keep[used:match("[^/]*$")] = true
	return true
end

local function start(say)
	words = {}
	have, boxes, todo, nTodo, good, bad, keep, tell = {}, {}, OwnFace.NAMES, 0, 0, 0, {}, say
end
local function finish()
	todo = nil
	local n = good
	for _, f in ipairs(file.Find(OwnFace.USED .. "/*.png", "DATA") or {}) do if OwnFace.ours(f) and not keep[f] then file.Delete(OwnFace.USED .. "/" .. f) end end
	for _, f in ipairs(file.Find(OwnFace.DIR .. "/*", "DATA") or {}) do
		local w = OwnFace.hint(f)
		if w then words[#words + 1] = { "PORTRAIT " .. f .. " is not used", f .. ": " .. w .. "." } end
	end
	for _, w in ipairs(words) do KH2Sora.Log("%s: %s", w[1], w[2]) end
	if n > 0 or bad > 0 then KH2Sora.Log("PORTRAIT own pictures: %d used, %d not", n, bad) end
	if tell then
		chat.AddText(Color(255, 200, 80), "[GMODHearts] ", color_white, n == 0 and bad == 0 and #words == 0 and "No own portraits found. Put them into garrysmod/data/" .. OwnFace.DIR .. "."
			or ("%d own portrait%s loaded%s."):format(n, n == 1 and "" or "s", bad > 0 and (", %d cannot be used (see the console)"):format(bad) or ""))
		for i = 1, math.min(#words, SAY) do chat.AddText(Color(255, 200, 80), "[GMODHearts] ", color_white, words[i][2]) end
		if #words > SAY then chat.AddText(Color(255, 200, 80), "[GMODHearts] ", color_white, ("%d more are in the console."):format(#words - SAY)) end
	end
end
hook.Add("Think", "kh2sora_ownface", function()
	if made < #FOLDER then
		made = made + 1
		local ok, err = pcall(FOLDER[made])
		if not ok then KH2Sora.Log("PORTRAIT no folder: %s", tostring(err)) end
		return
	end
	if not KH2Sora.OwnFaceRead and KH2Sora.HudOn and KH2Sora.HudOn() then
		KH2Sora.OwnFaceRead = true
		start(false)
	end
	if not todo then return end
	nTodo = nTodo + 1
	local name = todo[nTodo]
	if not name then return finish() end
	local ok, e, why = pcall(read, name)
	if not ok then e, why = nil, tostring(e) end
	if e then good = good + 1 elseif why then
		bad = bad + 1
		KH2Sora.Log("PORTRAIT %s.png is not used: %s", name, why)
	end
end)
KH2Sora.OwnFaceRead = nil -- (a Lua refresh reads them again)

function KH2Sora.OwnFace(who, state)
	if next(have) == nil and next(boxes) == nil or not cv:GetBool() then return nil end
	for _, n in ipairs(OwnFace.pick(who, state) or {}) do
		local e = have[n] or boxes[n]
		if e then return e end
	end
end

concommand.Add("kh2sora_portraits_reload", function()
	KH2Sora.OwnFaceRead = true
	start(true)
end, nil, "Reads your own portraits in data/kh2sora/portrait again")
concommand.Add("kh2sora_portraits_folder", function()
	pcall(FOLDER[1])
	chat.AddText(Color(255, 200, 80), "[GMODHearts] ", color_white, "Your portraits: " .. OwnFace.WHERE)
end, nil, "Says where the folder for your own portraits is")
