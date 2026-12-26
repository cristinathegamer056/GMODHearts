-- The name of a place of the Twilight Town map on arriving there, as KH2 shows it (rules, times, words: core/townname.lua; D-TOWN-23). On his own screen only, Sora or not.
--   kh2sora_town_names 1   KH2's own picture of the name: in a build from the PC game the English one, from the PS2 disc the Japanese one with English below
--                      2   our own drawings, Japanese with English below, for everybody and without a new Setup (core/townart.lua, resource/kh2sora/placenames_*.png)
--                      3   the plain English text that KH2 has for a place without a picture; also for a build that has none of them. 0: nothing
--   KH2's pictures: gen/town_names.lua, materials/kh2sora/town/plate_* (builder/town/plate.py). The text: KH2's letters (cl_cmenu.lua HudLine), without them as cl_townexit.lua's
--   KH2Sora.TownNames(on)     true when the town's area is put up on this client, false when it goes: no hook on any other map
-- Where he is: cl_townload.lua KH2Sora.TownNow(). Log: "TOWN name key= how=plate|letters|plain"
if not CLIENT then return end
local TownName = include("kh2sora/core/townname.lua")
local HudLayout = include("kh2sora/core/hudlayout.lua")
local TownArt = include("kh2sora/core/townart.lua")
assert(TownName and HudLayout and TownArt, "kh2sora: a file of the places' names did not load")

local HOOK, FONT, REL = "kh2sora_townname", "kh2sora_townname", "kh2sora/gen/town_names.lua"
local cv = CreateClientConVar("kh2sora_town_names", "1", true, false, "On the map gm_twilight_town the name of a place shows for about 2 seconds when you come into it: 1 = Kingdom Hearts II's own picture, 2 = our own drawings, Japanese and English, 3 = English text, 0 = no names (this client only)", 0, 3)
local cvDraw = GetConVar("cl_drawhud")
local st, o = TownName.new(), {}
local own, mats = nil, {}
local how, plate, pages, key, fontPx

-- ours: Garry's Mod takes a .png only out of materials/ and data/, and Setup makes materials/ anew. So it goes into data/, as a player's own portraits (cl_ownface.lua)
local DIR = "kh2sora/placenames"
local function clear() -- the copies of an older version, once
	local now = {}
	for _, p in ipairs(TownArt.pages) do now[p.sum .. ".png"] = true end
	for _, f in ipairs(file.Find(DIR .. "/*.png", "DATA") or {}) do if f:match("^%x+%.png$") and not now[f] then file.Delete(DIR .. "/" .. f) end end
end
local function ours(page)
	if clear then clear() clear = nil end
	local s = file.Read(page.file, "GAME")
	if not s or #s ~= page.size then return nil end
	local name = DIR .. "/" .. page.sum .. ".png"
	if file.Size(name, "DATA") ~= page.size then
		file.CreateDir(DIR)
		file.Write(name, s)
		if file.Size(name, "DATA") ~= page.size then return nil end -- (a full disk: half a picture)
	end
	return Material("../data/" .. name, "smooth")
end
local function whole(t, p) -- (and are its pages there)
	if type(p) ~= "table" or type(p.quads) ~= "table" or #p.quads == 0 or type(p.times) ~= "table" or #p.times ~= 4 or type(p.most) ~= "number" then return false end
	for _, q in ipairs(p.quads) do
		if type(q) ~= "table" then return false end
		for i = 1, 8 do if type(q[i]) ~= "number" then return false end end
		local page = t.pages[q[10]]
		if type(page) ~= "table" or not (type(page.mat) == "string" or page.file) or not (tonumber(page.w) and tonumber(page.h)) then return false end
		if mats[page] == nil then mats[page] = page.file and ours(page) or page.mat and Material(page.mat) or false end
		if not mats[page] or mats[page]:IsError() then return false end
	end
	return true
end
local function sound(t) return type(t) == "table" and t.v == 2 and type(t.pages) == "table" and type(t.rows) == "table" and t or false end
local function plateOf(k) -- -> its row, its pages
	for _, look in ipairs(TownName.looks(cv:GetInt())) do
		if look == "own" and own == nil then own = sound(KH2Sora.GenLoad:read(REL, { mine = true, once = true })) end
		local t = look == "jp" and TownArt or look == "own" and own
		if t and whole(t, t.rows[k]) then return t.rows[k], t.pages end
	end
end

local function covered()
	return gui.IsGameUIVisible() or IsValid(g_SpawnMenu) and g_SpawnMenu:IsVisible() or KH2Sora.AbilMenuOpen and KH2Sora.AbilMenuOpen()
		or KH2Sora.ItemsMenuOpen and KH2Sora.ItemsMenuOpen() or false
end

local function drawPlate(L, a)
	for _, q in ipairs(plate.quads) do -- (its shadow first, as KH2)
		local page = pages[q[10]]
		surface.SetMaterial(mats[page])
		local x, y = HudLayout.px(L, q[1], q[2], "centre")
		local c = q[9] and 0 or 255
		surface.SetDrawColor(c, c, c, 255 * a)
		surface.DrawTexturedRectUV(x, y, (q[3] - q[1]) * L.ux, (q[4] - q[2]) * L.unit, q[5] / page.w, q[6] / page.h, q[7] / page.w, q[8] / page.h)
	end
end
local function drawText(L)
	local text = TownName.TEXT[key]
	local x, y = HudLayout.px(L, TownName.X, TownName.FOOT - TownName.TALL, "centre")
	if KH2Sora.HudLine and KH2Sora.HudLine(text, TownName.TALL, x, y, L.unit, 2) then return "letters" end
	local px = math.max(16, math.floor(ScrH() * 34 / 1080 + 0.5))
	if fontPx ~= px then
		fontPx = px
		surface.CreateFont(FONT, { font = "Verdana", size = px, weight = 700, extended = true })
	end
	draw.SimpleTextOutlined(text, FONT, x, y + TownName.TALL / 2 * L.unit, Color(255, 255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, math.max(1, math.floor(px / 15)), Color(8, 16, 48, 220))
	return "plain"
end

local function paint()
	local me = LocalPlayer()
	if not IsValid(me) or not KH2Sora.TownNow then return end
	local n, dark, within = KH2Sora.TownNow()
	if n and KH2Sora.TownPlain and KH2Sora.TownPlain(me) then n = nil end -- (he stands on the map's plain floor: no town)
	o.n, o.dark, o.within, o.dead, o.hold = n, dark or 0, within, not me:Alive(), covered()
	o.off = cv:GetInt() <= 0 or cvDraw and not cvDraw:GetBool() or KH2Sora.ArenaDraw ~= nil or KH2Sora.ArenaSkip ~= nil or KH2Sora.InBossFight ~= nil and KH2Sora.InBossFight(me)
		or KH2Sora.DuelOpp ~= nil and KH2Sora.DuelOpp(me) ~= nil
	local r = TownName.step(st, o, FrameTime())
	if not r then return end
	if r.fresh then
		local _, k = KH2Sora.TownArea(r.n)
		key, how = k, nil
		plate, pages = nil, nil
		if k then plate, pages = plateOf(k) end
		o.long = plate and plate.times[4] or nil
	end
	if not key or not TownName.TEXT[key] then return end
	local L, a = HudLayout.frame(ScrW(), ScrH()), TownName.alpha(r.age, plate)
	if not a or a <= 0 then return end
	local now = "plate"
	if plate then drawPlate(L, a) else now = drawText(L) end
	if how ~= now then
		how = now
		KH2Sora.Log("TOWN name key=%s how=%s", key, how)
	end
end

function KH2Sora.TownNames(on)
	if not on then return hook.Remove("HUDPaint", HOOK) end
	hook.Add("HUDPaint", HOOK, paint)
end
