-- Twilight Town of many areas on this screen (doors draft 2026-12-24; rules: core/townload.lua). Asleep, without a hook, while only the Sandlot stands: then cl_town.lua
-- goes on alone, as before. Which areas stand: the pieces of their ground (entities/kh2sora_town.lua) and the server's boxes (sv_townload.lua).
-- One area is drawn: the camera's, with its sky, haze, light and shadows; near a passage one can walk through also the one behind it (beside), without a sky and shadows of its own. Its picture and its neighbours' are built a few ms a frame (cl_town.lua TownPicture), one at a time. While the camera's
-- is not ready: flying, the old one stays; after a jump the screen is dark (never while a boss's arena is on it); Load.MOST s at most, then the ground in plain colours.
-- The same dark, with one area too, over a picture that is built anew in front of him: another day of the Sandlot (the server says it Load.LEAD s before its ground changes, so
-- the old picture goes in the dark), the first one after joining, another screen size. Load.MOST s at most, then plain colours. Nobody is stopped. For that this file wakes, and
-- sleeps again when it is light. Not for who has not that ground: his plain floor and the sign stay as they are.
-- Players, NPCs, NextBots, props and what hangs on them in an area that is not drawn: SetNoDraw on this PC alone, so their shadows go too and they cost nothing. One that is hidden
-- already is left alone. A word of the server about a thing's flags (EF_*, one number for all) replaces what we have added: each is looked at again and again. So we add
-- a second flag that shows nothing on what is not drawn: when it is gone, the server has spoken since, and "not drawn" is his own word (a weapon put away), which stays.
--   KH2Sora.TownMany          nil, or { shown = the area that is drawn, beside = the one behind a passage that is drawn too | nil, picture([n]) -> o | nil (n: false = not drawn),
--                             the other one's key | nil, true: n is the one beside, true: he is in the passage } (cl_town.lua TownDraw)
--   KH2Sora.TownChanged()     a piece came or went
--   KH2Sora.TownDusk()        cl_town.lua, while it draws: there is no picture yet. Dark in this frame already
--   KH2Sora.TownUnseen(ent) -> bool   nil while one area stands. Hidden here: his name must not show either
--   KH2Sora.TownHeld(n) -> o | nil    an area's picture (cl_town.lua), when it is ready: for a window onto a neighbour
--   KH2Sora.TownMusic() -> KH2's world | nil    the row's own `music` in Town.AREAS: "mt" in the rooms of the Mysterious Tower, none elsewhere (the town's pair)
--   KH2Sora.TownVeil() -> 0 .. 1      how dark this screen is now (cl_arena.lua)
-- A boss fight in the hidden arena (cl_townarena.lua): while he is up there the area he came from stays the one that counts (its sky, its music, its picture kept), nothing of it is drawn, and
-- one sees only who is up there too. Coming there, it stays dark until the boss's own arena is on the screen (MOST at most).
--   KH2Sora.TownNow() -> n | nil, dark, within     the area on his screen, how dark it is, is he in a passage without a fade (cl_townname.lua). nil: none, or not known yet
--   KH2Sora.TownLink(w, link)         as on the server: the passages one can walk through (sh_town.lua)
-- Log: "TOWN many on|off n= own=", "TOWN shown area= after= dark= plain=", "TOWN dropped area=", "TOWN here area= wait=", "TOWN fade over key= dark= plain=" (the picture is there after so long | plain=1: not yet)
-- Debug: kh2sora_dbg_town_load logs what is held, hidden and what a frame of this file costs
if not CLIENT then return end
local NetEnd = include("kh2sora/core/netend.lua")
assert(NetEnd, "kh2sora: core/netend.lua did not load")
local Town, Load = KH2Sora.Town, KH2Sora.TownLoad
local HOOK, NET, BOX = "kh2sora_townload", "kh2sora_town_go", "kh2sora_town_box_"
local AWAY = 1 -- s: "Clean up everything" takes the ground away for a moment (as cl_town.lua)
local BESIDE = 3 -- ms a frame for a neighbour's picture: one plays meanwhile (ours). The camera's own: cl_town.lua's
local AGAIN, EACH = 0.25, 48 -- s between two lists of all things, and two looks at the server's boxes ; so many things of it a frame
local ARENA, HERE = KH2Sora.TownArena.AREA, Load.HERE
local MARKS = { EF_ITEM_BLINK, EF_NORECEIVESHADOW } -- the second flag: the first of them that the thing has not itself
local SLACK = 100 -- u farther off than NEAR before a second area goes: no flicker at the border (ours)
local HOME = 5000 -- u from the Sandlot's middle: the next area begins farther away (Town.AREAS)
local LONG = Load.OUT + Load.MOST + 2 -- s without a word from the server in the dark: light again

local M, W = nil, nil -- the pictures ; Load.world
local changed, less = false, nil
local go, veil = nil, 0 -- { stage, area, t } of the server's fade ; how dark it is
local anew, since, painted = {}, nil, false -- Load.fade's ; since when it has been dark for it ; has any dark been on the screen
local think

local function log(...) KH2Sora.Log(...) end

-- ---------------------------------------------------------------- which areas stand
local function standing() -- -> rows by number, how many others than the Sandlot
	local rows, others = {}, 0
	for e in pairs(KH2Sora.TownEnts) do
		if IsValid(e) and not e:IsMarkedForDeletion() and e:GetPiece() > 0 and e:GetKey() ~= "" and not rows[e:GetArea()] then
			local n = e:GetArea()
			rows[n] = { n = n, key = e:GetKey(), hash = e:GetHash(), base = e:GetOrigin() }
			if n ~= Town.HOME then others = others + 1 end
		end
	end
	return rows, others
end

local function numbers(n)
	local out = {}
	for i, key in ipairs(Town.AREAS[n] and Town.AREAS[n].days or {}) do out[i] = tonumber(key:match("%d+$")) end
	return out
end

-- -> the world, what it is made of | nil: something is not here yet
local function world(rows)
	local list, words = {}, {}
	for n, r in pairs(rows) do
		local lo, hi = Load.box(GetGlobal2String(BOX .. n, ""))
		local t, hash = KH2Sora.TownTable(r.key)
		if not lo or not t and hash == "pending" then return nil end
		if hash ~= r.hash then t = nil end
		list[#list + 1] = { n = n, key = r.key, nums = numbers(n), part = Town.AREAS[n] and Town.AREAS[n].part, at = { r.base.x, r.base.y, r.base.z }, base = r.base, lo = lo, hi = hi, t = t, box = GetGlobal2String(BOX .. n, "") }
		words[#words + 1] = table.concat({ n, r.key, r.hash, t and 1 or 0, GetGlobal2String(BOX .. n, "") }, " ")
	end
	table.sort(words)
	return list, table.concat(words, ";")
end

-- ---------------------------------------------------------------- hidden things
local function rootOf(e)
	for _ = 1, 4 do
		local p = e:GetParent()
		if not IsValid(p) then break end
		e = p
	end
	return e
end
local function mark(e) -- -> the flag we added | true: it did not hold, so nothing can be told from it
	for _, f in ipairs(MARKS) do
		if not e:IsEffectActive(f) then
			e:AddEffects(f)
			return e:IsEffectActive(f) and f or true
		end
	end
	return true
end
local function spoken(e) -- has the server said since how it is drawn
	local f = M.hidden[e]
	return f ~= true and not e:IsEffectActive(f)
end
local function show(e) -- (a dead player too: what is taken back is only our own word)
	if IsValid(e) and not spoken(e) then
		if M.hidden[e] ~= true then e:RemoveEffects(M.hidden[e]) end
		e:SetNoDraw(false)
	end
	M.hidden[e] = nil
end
local function judge(e)
	if not IsValid(e) then return end
	if M.hidden[e] and spoken(e) then M.hidden[e] = nil end
	local ours = M.hidden[e]
	if not ours and e:GetNoDraw() then return end
	if M.skip[e] == nil then
		local model, ground = e:GetModel(), KH2Sora.IsTownGround(e)
		if not ground and (not model or model == "") then return end -- (not yet)
		M.skip[e] = ground or model:sub(1, 1) == "*" or model:sub(-4) == ".bsp" -- (brush models, the map itself)
	end
	if M.skip[e] then return end
	local r = rootOf(e)
	if r == LocalPlayer() then return ours and show(e) end
	local p = r:GetPos()
	local off = KH2Sora.TownArenaApart(LocalPlayer(), r)
	if off == nil then off = Load.unseen(W, M.shown, p.x, p.y, p.z) and not (M.beside and not Load.unseen(W, M.beside, p.x, p.y, p.z)) end
	if off then
		if not ours then M.hidden[e] = mark(e) end
		if not e:GetNoDraw() then e:SetNoDraw(true) end
	elseif ours then
		show(e)
	end
end
local function sweep(all)
	if all then
		for _, e in ipairs(ents.GetAll()) do judge(e) end
		M.list = nil
		return
	end
	for _, p in ipairs(player.GetAll()) do judge(p) end
	if not M.list and RealTime() >= M.listAt then M.list, M.listAt, M.i = ents.GetAll(), RealTime() + AGAIN, 1 end
	if not M.list then return end
	for i = M.i, math.min(M.i + EACH - 1, #M.list) do judge(M.list[i]) end
	M.i = M.i + EACH
	if M.i > #M.list then M.list = nil end
end
local function nameOff() -- GMod's name under the crosshair: true = not drawn
	local e = LocalPlayer():GetEyeTrace().Entity
	if IsValid(e) and M.hidden[e] then return true end
end

-- ---------------------------------------------------------------- the dark
local function seen() painted = true end
local function dim() return veil, true end -- (cl_white.lua paints it: over the whole HUD, also under a boss's start scene, where no HUDPaint comes, and under the end scene's white)
local function darken(a)
	if a > 0 and veil <= 0 then
		hook.Add("HUDPaint", HOOK, seen)
		KH2Sora.WhiteAdd(HOOK, dim)
	elseif a <= 0 and veil > 0 then
		hook.Remove("HUDPaint", HOOK)
		KH2Sora.WhiteAdd(HOOK, nil)
	end
	veil, painted = a, painted and a > 0
end

-- ---------------------------------------------------------------- the pictures
local function freeAll()
	for n, o in pairs(M.pics) do
		KH2Sora.TownPicture.free(o)
		M.pics[n] = nil
	end
	M.sky, M.next, M.beside, M.within = nil, nil, nil, nil
end
-- nothing more will come of it
local function done(n)
	local p, o = W[n], M.pics[n]
	return not p or not p.t or KH2Sora.TownPicture.given(p.key) or o ~= nil and o.ready == true
end
local function build(order)
	for _, n in ipairs(order) do
		local p, o = W[n], M.pics[n]
		if o and (o.key ~= p.key or o.bad or o.flat and o.flat.bad) then -- (another day; it failed: once more, in plain colours)
			KH2Sora.TownPicture.free(o)
			M.pics[n], o = nil, nil
		end
		if not done(n) then
			if not o then
				M.pics[n] = KH2Sora.TownPicture.new(p.base, p.key)
				return
			end
			return KH2Sora.TownPicture.step(o, n ~= M.cam and n ~= (go and go.area) and BESIDE or nil)
		end
	end
end

local function stop(why)
	if not M then return end
	local home = W[Town.HOME] and W[Town.HOME].key
	for e in pairs(M.hidden) do show(e) end
	freeAll()
	KH2Sora.TownPicture.floor(false)
	if KH2Sora.TownSkyOff then KH2Sora.TownSkyOff() end
	if KH2Sora.TownShadeOff then KH2Sora.TownShadeOff() end
	if KH2Sora.TownGlowOff then KH2Sora.TownGlowOff() end
	if KH2Sora.TownFxOff then KH2Sora.TownFxOff() end
	if KH2Sora.TownOrder then KH2Sora.TownOrder.off() end
	for _, ev in ipairs({ "OnScreenSizeChanged", "ShutDown", "HUDDrawTargetID" }) do hook.Remove(ev, HOOK) end
	if KH2Sora.TownDoors then KH2Sora.TownDoors(false) end
	M, W, less = nil, nil, nil
	KH2Sora.TownWorld, KH2Sora.TownMany, KH2Sora.TownUnseen, KH2Sora.TownHeld, KH2Sora.TownMusic, KH2Sora.TownSkyOf = nil, nil, nil, nil, nil, nil
	KH2Sora.TownOnly(select(2, KH2Sora.TownArea()) or home) -- (the other areas' tables go)
	log("TOWN many off why=%s", why)
end

local function start()
	KH2Sora.TownPicture.drop("several areas") -- (the Sandlot's own, begun a moment ago)
	M = { pics = {}, st = Load.new(), hidden = setmetatable({}, { __mode = "k" }), skip = setmetatable({}, { __mode = "k" }), listAt = 0, boxAt = 0, cost = 0, frames = 0 }
	local m = M
	function m.picture(n) -- of that area ; nothing: of the one he is in
		if n and n == m.beside then return m.pics[n], m.pics[m.shown].key, true, m.within end
		if n and n ~= m.shown then return false end
		local o = m.pics[m.shown]
		return o and (o.ready and o or o.flat) or nil, m.beside and m.pics[m.beside].key or nil, false, m.within
	end
	KH2Sora.TownMany = m
	if KH2Sora.TownDoors then KH2Sora.TownDoors(true) end
	KH2Sora.TownUnseen = function(e) return m.hidden[e] ~= nil end
	KH2Sora.TownHeld = function(n) local o = m.pics[n] return o and o.ready and o or nil end
	KH2Sora.TownMusic = function() local a = Town.AREAS[m.shown or 0] return a and a.music end
	KH2Sora.TownSkyOf = function(e)
		local p = e:GetPos()
		local n, way = Load.where(W, p.x, p.y, p.z, m.shown), m.beside and m.pass
		local o = m.pics[n]
		if not (o and o.ready) then return nil end
		local two = way and (way.a == n and way.b or way.b == n and way.a)
		two = two and m.pics[two]
		if not (two and two.ready) then return o.sky end
		return o.sky, two.sky, KH2Sora.TownPass.share(way.door, p.x, p.y, way.b == n) -- (in a passage: also the other one's, and how much of it)
	end
	hook.Add("OnScreenSizeChanged", HOOK, freeAll) -- (the meshes are gone: built again)
	hook.Add("ShutDown", HOOK, function() stop("shutdown") end)
	hook.Add("HUDDrawTargetID", HOOK, nameOff)
end

-- a piece came or went
local function look()
	local rows, others = standing()
	local n = others + (rows[Town.HOME] and 1 or 0)
	if M and n < #W.list then -- (for a moment, or for good)
		less = less or RealTime()
		if RealTime() - less < AWAY then return end
	end
	less = nil
	if others == 0 or not rows[Town.HOME] then
		changed = false
		return stop("the other areas are gone")
	end
	local list, words = world(rows)
	if not list then return end
	changed = false
	if M and M.words == words then return end
	local first, own = M == nil, 0
	if first then start() end
	M.words, W = words, Load.world(list, Town.DOORS)
	KH2Sora.TownWorld = W
	for n, o in pairs(M.pics) do
		if not W[n] then
			KH2Sora.TownPicture.free(o)
			M.pics[n] = nil
		end
	end
	KH2Sora.TownLink(W, Load.link)
	KH2Sora.TownOnly(rows[Town.HOME].key)
	for _, p in ipairs(W.list) do if p.t then own = own + 1 end end
	log("TOWN many on n=%d own=%d", #W.list, own)
end

local function boxes() -- another text of the server's for one that stands: no piece need come or go with it
	if RealTime() < M.boxAt then return end
	M.boxAt = RealTime() + AGAIN
	for _, p in ipairs(W.list) do if GetGlobal2String(BOX .. p.n, "") ~= p.box then changed = true end end
end

local function answer(n, since) -- the picture is there: the server may let him see
	net.Start(NET)
	net.WriteUInt(n, 8)
	NetEnd.server()
	log("TOWN here area=%d wait=%.2f", n, RealTime() - since)
end

-- the area behind a passage near him: drawn too, when both pictures are there and the builder has marked in both what stands in for the other (builder/town/seam.py)
local function beside(x, y, z)
	local o, best, near, within = M.pics[M.shown], nil, math.huge, false
	if not o or not o.ready or not o.with then return nil end
	for _, p in ipairs(W.passes) do
		local n = p.a == M.shown and p.b or p.b == M.shown and p.a
		local q = n and M.pics[n]
		if q and q.ready and q.with and o.with[q.key] and q.with[o.key] then
			local r = KH2Sora.TownPass.far(p.door, x, y, z)
			if r < near and r <= Load.NEAR + (n == M.beside and SLACK or 0) then best, near, within, M.pass = n, r, KH2Sora.TownPass.inside(p.door, x, y, z), p end
		end
	end
	return best, within
end
-- what belongs to an area and is no list of its picture: the sky, the sun and the figures' colours are the camera's area's ; lamps, smoke and shadow ground are of both near a passage,
-- and so is the haze, by the way through it: else all of it would jump in the middle
local function around(o, sky, x, y)
	local two = sky and M.beside and M.pics[M.beside] or nil
	local p, Pass = M.pass, KH2Sora.TownPass
	if M.sky ~= sky or M.next ~= two then
		if KH2Sora.TownSkyShow and M.sky ~= sky then KH2Sora.TownSkyShow(sky) end
		M.sky, M.next = sky, two
		local shade = nil
		if two and two.shadow then
			local n, d, s = M.beside, p.door, p.b == M.beside and 1 or -1
			shade = { shadow = two.shadow, nx = d.nx * s, ny = d.ny * s, has = function(a, b, c) return W ~= nil and Load.where(W, a, b, c, M.shown) == n end,
				side = function(a, b, c) return Pass.inside(d, a, b, c) and Pass.along(d, a, b) * s or nil end }
		end
		if KH2Sora.TownShadeShow then KH2Sora.TownShadeShow(sky and o.shadow, shade) end
		if KH2Sora.TownGlowShow then KH2Sora.TownGlowShow(sky and o.glow, two and two.glow) end
		if KH2Sora.TownFxShow then KH2Sora.TownFxShow(sky and o.fx, two and two.fx) end
	end
	if KH2Sora.TownSkyMix then KH2Sora.TownSkyMix(two and two.sky or nil, two and Pass.share(p.door, x, y, p.b == M.shown) or 0) end
end

-- up to the hidden arena or home from it: he is there at once, Sora's camera too
local ARRIVE, NEAR_HIM, STEP = 1, 1000, 200 -- s so long is it looked after ; u: the eye farther from him than that is still on its way ; u in one picture: he has been moved on (ours)
local arrive, wasUp = nil, false -- { till, x, y, z }
local function eyeNow() return MainEyePos and MainEyePos() or EyePos() end
local function far(e) -- is his eye still on the way
	if not arrive then return false end
	local p = LocalPlayer():GetPos()
	return (p.x - e.x) ^ 2 + (p.y - e.y) ^ 2 + (p.z - e.z) ^ 2 > NEAR_HIM ^ 2
end
local function arrives()
	local me, now = LocalPlayer(), RealTime()
	if not IsValid(me) then return end
	local p = me:GetPos()
	local up = KH2Sora.TownArenaUp(me) or go ~= nil and go.area == ARENA and KH2Sora.TownArenaIn(p)
	if up ~= wasUp then wasUp, arrive = up, { till = now + ARRIVE, x = p.x, y = p.y, z = p.z, new = true } end
	if not arrive then return end
	if now > arrive.till then arrive = nil return end
	if (arrive.new or far(eyeNow()) or (p.x - arrive.x) ^ 2 + (p.y - arrive.y) ^ 2 + (p.z - arrive.z) ^ 2 > STEP ^ 2) and KH2Sora.CameraAnew then KH2Sora.CameraAnew() end
	arrive.new, arrive.x, arrive.y, arrive.z = nil, p.x, p.y, p.z
end
-- beaten up there, and the arena is gone before his new life (the town was switched off): nothing but dark
local function nowhere()
	local me = LocalPlayer()
	if not IsValid(me) or me:Alive() or not me:GetNW2Bool("kh2sora_townup", false) then return false end
	local p = me:GetPos()
	return KH2Sora.TownArena.inside(p.x, p.y, p.z) and not KH2Sora.TownArenaIn(p)
end

local function frame()
	local now, e, st = RealTime(), eyeNow(), M.st
	local x, y, z = e.x, e.y, e.z
	local jumped = M.x ~= nil and (x - M.x) ^ 2 + (y - M.y) ^ 2 + (z - M.z) ^ 2 > Load.JUMP ^ 2
	M.x, M.y, M.z = x, y, z
	local me, away = LocalPlayer(), M.away
	-- (his place, the server's word that he is up there and his eye may each come later than the other, and Sora's camera flies after him: the area that counts must not be one on its way)
	M.away = IsValid(me) and (KH2Sora.TownArenaUp(me) or go ~= nil and go.area == ARENA and KH2Sora.TownArenaIn(me:GetPos())) or false
	if not (M.away and M.cam) then
		local p = far(e) and me:GetPos() or e
		M.cam = Load.where(W, p.x, p.y, p.z, M.cam)
	end
	local order, gone = Load.hold(st, W, M.cam, x, y, z, now, go and go.area)
	for _, n in ipairs(gone) do
		if M.pics[n] then
			KH2Sora.TownPicture.free(M.pics[n])
			M.pics[n] = nil
			log("TOWN dropped area=%d", n)
		end
	end
	build(order)
	local was = M.shown
	local shown, dark, late = Load.view(st, M.cam, done(M.cam), jumped, now)
	M.shown = shown
	local o = M.pics[shown]
	if late and o and not o.ready and not o.flat then KH2Sora.TownPicture.flat(o) end
	if o and o.ready and o.flat then -- (the real one is there now)
		for _, m in ipairs(o.flat.meshes) do if m:IsValid() then m:Destroy() end end
		o.flat = nil
	end
	local two = M.beside
	if M.away then M.beside, M.within = nil, nil else M.beside, M.within = beside(x, y, z) end
	around(o, o and o.ready and o.sky or nil, x, y)
	KH2Sora.TownPicture.floor(M.picture() ~= nil)
	if was ~= shown and was then log("TOWN shown area=%d after=%.2f dark=%.2f plain=%d", shown, st.wait and now - st.since or 0, veil, late and 1 or 0) end
	sweep(was ~= shown or two ~= M.beside or away ~= M.away)
	return dark, jumped
end

-- the picture in front of him: whose ground stands there, and is it there, does it come, or neither
local function stands(n)
	local _, key = KH2Sora.TownArea(n)
	if not key then return nil end
	local P, o = KH2Sora.TownPicture, nil
	if M then o = M.picture() else o = P.single() end
	if o and o.key == key and (o.ready or o.flat) then return key, "there" end
	if P.given(key) or M and W[n] and W[n].key == key and done(n) then return key, nil end
	local t, why = KH2Sora.TownTable(key)
	return key, (t or why == "pending") and "comes" or nil
end
local function dusk() -- -> dark, at once, is there anything to wait for
	local n = M and M.shown or Town.HOME
	local key, how = stands(n)
	-- (the 3 s begin with the first dark picture: not behind the loading screen, nor behind an arena)
	if how == "comes" and not painted and not anew.late then anew.t = RealTime() end
	local dark, once, late = Load.fade(anew, RealTime(), key, how, n == Town.HOME)
	if late then
		local o
		if M then o = M.pics[n] else o = KH2Sora.TownPicture.single() end
		if o and o.key == key and not o.ready and not o.flat then KH2Sora.TownPicture.flat(o) end
	end
	if dark then
		since = since or RealTime()
	elseif since then
		log("TOWN fade over key=%s dark=%.2f plain=%d", key or "-", RealTime() - since, late and 1 or 0)
		since = nil
	end
	return dark, once, anew.to ~= nil or how == "comes"
end
function KH2Sora.TownDusk()
	local _, once = dusk()
	if once and not KH2Sora.ArenaDraw then darken(1) end
	hook.Add("Think", HOOK, think)
end

think = function()
	local t0 = SysTime()
	if M then boxes() end
	if changed then look() end
	local dark, jumped = false, false
	arrives()
	if M then dark, jumped = frame() end
	if go then
		local up, here = go.area == ARENA, go.area == HERE
		if go.stage == 2 and not go.said and not far(eyeNow()) and (up and KH2Sora.TownArenaHere() or here and not KH2Sora.ArenaDraw or not up and not here and (not M or done(go.area) and M.cam == go.area)) then
			go.said = true
			answer(go.area, go.t)
		end
		if RealTime() - go.t > (go.stage == 3 and Load.MOST or LONG) or go.stage == 3 and (KH2Sora.ArenaDraw or not (KH2Sora.ArenaLoads and KH2Sora.ArenaLoads())) then go = nil end
	end
	local new, once, wait = dusk()
	-- a boss's arena is this screen's picture now (ArenaDraw is there as long; ArenaCovers is true only while the map is drawn): nothing to hide
	-- (but the way home from the hidden arena: that arena stays till he is there. Not in its end scene, which is white by then. And who leaves a boss fight, wherever it is)
	local none = nowhere()
	local home = go ~= nil and go.area == HERE or go ~= nil and go.area ~= ARENA and wasUp and not (KH2Sora.BossScene and KH2Sora.BossScene(LocalPlayer()))
	darken(KH2Sora.ArenaDraw and not home and 0 or Load.veil(veil, dark or new or none or go ~= nil, jumped and dark or once or none or go ~= nil and go.stage >= 2, math.min(RealFrameTime(), 0.1)))
	if M then M.cost, M.frames = M.cost + SysTime() - t0, M.frames + 1 end
	if not M and not changed and not go and not wait and veil <= 0 and not wasUp and not arrive then hook.Remove("Think", HOOK) end
end

function KH2Sora.TownVeil() return veil end
function KH2Sora.TownGoesUp() return go ~= nil and go.area == ARENA end -- (on his way to the hidden arena: a fight of his begins)
function KH2Sora.TownNow()
	if M then
		if not (M.shown and W[M.shown] and W[M.shown].t) then return nil, veil, false end -- (a place his build has not)
		if M.x then
			for _, p in ipairs(W.passes) do
				if (p.a == M.shown or p.b == M.shown) and KH2Sora.TownPass.inside(p.door, M.x, M.y, M.z) then return M.shown, veil, true end
			end
		end
		return M.shown, veil, false
	end
	if changed then return nil, veil, false end -- (more areas are on their way)
	local _, key, base = KH2Sora.TownArea()
	if not key or not KH2Sora.TownTable(key) then return nil, veil, false end
	local e = EyePos()
	return (e.x - base.x) ^ 2 + (e.y - base.y) ^ 2 < HOME ^ 2 and Town.HOME or nil, veil, false
end

function KH2Sora.TownChanged()
	if changed then return end
	hook.Add("Think", HOOK, think) -- (perhaps his picture is built anew)
	if not M then
		local _, others = standing()
		if others == 0 then return end
	end
	changed = true
end

net.Receive(NET, function()
	local stage, n = net.ReadUInt(2), net.ReadUInt(8)
	if n == 0 and stage ~= 0 then -- (no way through a door: the Sandlot's day)
		Load.call(anew, stage == 1 and Town.AREAS[Town.HOME].days[net.ReadUInt(8) + 1] or nil, RealTime())
	elseif stage == 0 or stage == 3 and n ~= ARENA then go = nil else go = { stage = stage, area = n, t = RealTime() } end
	hook.Add("Think", HOOK, think)
end)

concommand.Add("kh2sora_dbg_town_load", function()
	if not M then return log("TOWN one area") end
	local held, hidden = {}, 0
	for _, p in ipairs(W.list) do if M.pics[p.n] then held[#held + 1] = p.n .. (M.pics[p.n].ready and "" or "..") end end
	for _ in pairs(M.hidden) do hidden = hidden + 1 end
	log("TOWN load cam=%d shown=%d held=%s hidden=%d ms=%.3f a frame", M.cam, M.shown, table.concat(held, ","), hidden, M.cost * 1000 / math.max(M.frames, 1))
	M.cost, M.frames = 0, 0
end)
