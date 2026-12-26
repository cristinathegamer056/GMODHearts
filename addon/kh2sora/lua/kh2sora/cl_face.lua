-- Sora's moving face on this client (user 2026-12-16; rules and data: core/face.lua). Every Sora near enough gets his own copy of the skin texture (a
-- render target as big as the skin), with KH2's eye and mouth picture of this moment painted in, and his body model gets it in the skin's place. It is painted
-- when a picture changes, and a few times a second (it may be lost: cl_rtback.lua). Farther away (the copy has no smaller versions: it would flicker), dead, in Anti Form or without data: the model's own skin.
-- A world costume has pictures and a skin of its own (gen/face.lua cos_<key>_<body>); which one shows says the move of the body he plays, as for Roxas.
--   kh2sora_face 1 (client, kept): on. No gen/face.lua (a build from before it, or no KH2 extract): one line, the face stays still
-- Logs: "kh2sora: FACE no gen/face.lua ..", with kh2sora_debug_face 1 "kh2sora: FACE ply=%d body=%s motion=%s gfr=%d eyes=%s mouth=%s" on each change
if not CLIENT then return end
KH2Sora = KH2Sora or {}
local Face = include("kh2sora/core/face.lua")
local Forms = include("kh2sora/core/forms.lua")
local Rt = include("kh2sora/cl_rtback.lua")
local Costume = include("kh2sora/core/costume.lua")
assert(Face and Forms and Rt and Costume, "kh2sora: cl_face.lua: a core file did not load")

local cvOn = CreateClientConVar("kh2sora_face", "1", true, false, "1 = Sora blinks and makes KH2's faces, 0 = his face stays still", 0, 1)
local cvDebug = CreateClientConVar("kh2sora_debug_face", "0", false, false, "1 = log each change of Sora's face", 0, 1)
local cvPic = CreateClientConVar("kh2sora_debug_face_pic", "", false, false, "test: \"<eyes>_<mouth>\" = hold these two pictures (from 0), \"\" = KH2's")
local FAR = 500  -- units (ours)
local MAX = Face.MOST
local SIZE = 256 -- the skin (a world costume's own: sw x sh, up to 512 x 256)

local data
KH2Sora.GenLoad:when("kh2sora/gen/face.lua", { mine = true, once = true }, function(t)
	data = t or false
	if not t then KH2Sora.Log("FACE no gen/face.lua: his face stays still (run Setup again)") end
end)

-- a build with the PC version's sharper faces: skin and pictures in sizes 1, 2 .. body.hd (gen/face.lua), the copy as big as the screen needs (Face.size, cl_facesize.lua)
local pool, users = {}, {} -- "<w>x<h>" -> { n = how many made, free { rt, mat, name, w, h } .. } ; player -> { f = .., ent, idx, eyes = {}, mouth = {}, key, t }
local worn, made = 0, 0
local function make(p, w, h)
	p.n, made = p.n + 1, made + 1
	local n = "kh2sora_face_" .. made
	local rt = GetRenderTargetEx(n, w, h, RT_SIZE_NO_CHANGE, MATERIAL_RT_DEPTH_NONE, 4 + 8 + 256, 0, IMAGE_FORMAT_BGRA8888) -- clamp s / t, no mips
	local mat = CreateMaterial(n .. "_m", "VertexLitGeneric", { ["$basetexture"] = rt:GetName() })
	mat:SetTexture("$basetexture", rt)
	return { rt = rt, mat = mat, name = "!" .. n .. "_m", w = w, h = h }
end
local function poolOf(w, h)
	local size = w .. "x" .. h
	pool[size] = pool[size] or { n = 0 }
	return pool[size]
end
local function take(w, h) -- at most MAX in use; places of a size are kept for the next one
	if worn >= MAX then return nil end
	local p = poolOf(w, h)
	if #p == 0 and p.n >= MAX then return nil end
	worn = worn + 1
	return table.remove(p) or make(p, w, h)
end

local skins, atlas = {}, {}
local function skinOf(name, body, size)
	local key = size > 1 and name .. "_" .. size or name
	if not skins[key] then
		local own = body.hd and size < body.hd and "kh2sora/face/" .. body.sk .. "_skin" .. size
		skins[key] = CreateMaterial("kh2sora_face_skin_" .. key, "UnlitGeneric", { ["$basetexture"] = own or "models/kh2sora/" .. (body.skin or name .. "_t1"), ["$ignorez"] = "1" })
		atlas[key] = Material("kh2sora/face/" .. (body.pic or name) .. (size > 1 and "_" .. size or ""))
	end
	return skins[key], atlas[key]
end

local skinNames = {} -- the costumes' materials with a face on them
local slots = {} -- model -> the skin's material index | false
local function slot(ent)
	local mdl = ent:GetModel() or ""
	if slots[mdl] == nil then
		slots[mdl] = false
		for i, m in ipairs(ent:GetMaterials()) do
			local t = string.match(m, "kh2sora/([%w_]+)$")
			if t and (string.match(t, "^%a+_t1$") or skinNames[t]) then slots[mdl] = i - 1 end
		end
	end
	return slots[mdl]
end

local function wear(u, ent, name) -- his skin on this model, nil = none
	if u.ent == ent and u.name == name and (not name or IsValid(ent) and ent:GetSubMaterial(u.idx) == name) then return end
	if IsValid(u.ent) and u.idx and (u.ent ~= ent or not name) then u.ent:SetSubMaterial(u.idx, KH2Sora.PlainMaterial and KH2Sora.PlainMaterial(u.ent, u.idx)) end
	u.ent, u.name, u.idx = ent, name, IsValid(ent) and slot(ent) or nil
	if name and u.idx then ent:SetSubMaterial(u.idx, name) end
end

local P = { {}, {}, {}, {} } -- the corners, used again and again
local function corner(i, x, y, u, v) local p = P[i]; p.x, p.y, p.u, p.v = x, y, u, v end
-- one picture of the atlas at its place. Four corners on whole texels: DrawTexturedRectUV moves its own by half a texel
local function quad(b, pic, s)
	local u0, v0 = pic % b.cols * b.w, b.y + math.floor(pic / b.cols) * b.h
	local A = 512 -- builder/gmod/face.py SIZE
	local x, y, w, h = b.u * s, b.v * s, b.w * s, b.h * s -- (its place in the atlas is the same share of it in every size)
	corner(1, x, y, u0 / A, v0 / A); corner(2, x + w, y, (u0 + b.w) / A, v0 / A)
	corner(3, x + w, y + h, (u0 + b.w) / A, (v0 + b.h) / A); corner(4, x, y + h, u0 / A, (v0 + b.h) / A)
	surface.DrawPoly(P)
end
local function paint(f, name, body, e, m)
	local skin, pics = skinOf(name, body, f.size)
	local w, h = f.w, f.h
	render.PushRenderTarget(f.rt, 0, 0, w, h)
	cam.Start2D()
	render.PushFilterMag(TEXFILTER.POINT)
	render.PushFilterMin(TEXFILTER.POINT)
	surface.SetDrawColor(255, 255, 255, 255)
	surface.SetMaterial(skin)
	corner(1, 0, 0, 0, 0); corner(2, w, 0, 1, 0); corner(3, w, h, 1, 1); corner(4, 0, h, 0, 1)
	surface.DrawPoly(P)
	surface.SetMaterial(pics)
	if e then quad(body.eyes, e, f.size) end
	if m then quad(body.mouth, m, f.size) end
	render.PopFilterMin()
	render.PopFilterMag()
	cam.End2D()
	render.PopRenderTarget()
end

local function drop(ply)
	local u = users[ply]
	users[ply] = nil
	if not u then return end
	wear(u, nil, nil)
	worn = worn - 1
	local p = pool[u.f.w .. "x" .. u.f.h]
	p[#p + 1] = u.f
end

local function face(ply, u, name, body, ent, p)
	local now = RealTime()
	local dt = math.min(now - (u.t or now), 1) * 60
	u.t = now
	local gfr = p.frame or 0
	local es, ms = Face.slots(body, p.base, gfr)
	local e, m = Face.step(u.eyes, body.eyes, es, dt, math.random), Face.step(u.mouth, body.mouth, ms, dt, math.random)
	if cvPic:GetString() ~= "" then e, m = string.match(cvPic:GetString(), "(%d+)_(%d+)"); e, m = tonumber(e), tonumber(m) end
	local key = name .. "/" .. u.f.size .. "/" .. tostring(e) .. "/" .. tostring(m)
	local new = key ~= u.key
	if new or Rt.due(u) then
		u.key = key
		paint(u.f, name, body, e, m)
		Rt.done(u)
		if new and cvDebug:GetBool() then
			KH2Sora.Log("FACE ply=%d body=%s motion=%s gfr=%d eyes=%s mouth=%s", ply:EntIndex(), name, tostring(p.base), gfr, tostring(e), tostring(m))
		end
	end
	wear(u, ent, u.f.name)
end

-- The first look from near would wait for a picture of 4 MB and the big copy: they are made ready before, one thing at a time (AHEAD seconds between two), once he has
-- stood there for a while: the next size of my own face, of another's when he is about to need it. What is painted then is seen by nobody
local AHEAD, STEADY = 0.25, 3
local ready, nextAhead = {}, 0 -- name / size -> how many of the three things are done
local function ahead(me, now)
	if now < nextAhead then return end
	for ply, u in pairs(users) do
		local body, size = u.body, u.f.size * 2
		while body.hd and size <= body.hd and (ply == me or (u.px or 0) > size / 2 * Face.PER_UNIT * 0.5) and now - u.since > STEADY do
			local key = u.who .. "/" .. size
			local n = (ready[key] or 0) + 1
			if n <= 3 then
				ready[key], nextAhead = n, now + AHEAD
				local w, h = u.w * size, u.h * size
				local p = poolOf(w, h)
				if n == 1 and #p == 0 and p.n < Face.PLACES[size] then p[1] = make(p, w, h) end
				local f = p[#p]
				if n > 1 and f then
					f.size = size
					paint(f, u.who, body, n == 3 and 0 or nil, n == 3 and 0 or nil) -- (the skin, then eyes and mouths)
				end
				return
			end
			size = size * 2
		end
	end
end

-- which body is drawn: a form's own model, else his player model with the base skin
-- Roxas: the model with his face, his own pictures (gen/face.lua roxas) and the moves' expressions of the body he plays, the looks to the side turned
-- round (Face.turned; user, 2026-12-24: his eyes went the other way than his head)
local asRoxas = {}
-- In Anti Form's own clothes (sh_formclothes.lua) he has a dark head with yellow eyes, which stands still as Sora's does there; in them in his normal state (sh_costume.lua OutfitOf), too
local function roxas(form, ent, ply)
	if not form and ply and KH2Sora.OutfitOf and KH2Sora.OutfitOf(ply) == "anti" then return "roxas", ent, false end
	if form == "anti" and ply and KH2Sora.FormClothes and KH2Sora.FormClothes(ply, form) ~= 0 then return "roxas", ent, false end
	local key = form or "sora"
	local his, moves = data.roxas, data[key]
	if asRoxas[key] == nil then asRoxas[key] = his and { eyes = Face.turned(his.eyes), mouth = his.mouth, motion = moves and moves.motion or {}, hd = his.hd, sk = his.sk, pic = his.pic } or false end
	return "roxas", ent, asRoxas[key]
end
-- a costume: the model with his face, its own pictures and skin, the expressions of the body he plays
local dressed = {}
local function costume(look, form, ent)
	local body = form or "sora"
	local key = "cos_" .. look .. "_" .. body
	if dressed[key] == nil then
		local t, moves = data[key], data[body]
		local b = t and (t.as and data[t.as] or t)
		dressed[key] = b and b.eyes and { eyes = b.eyes, mouth = b.mouth, motion = moves and moves.motion or {}, skin = t.skin, pic = t.pic, sw = t.sw, sh = t.sh, hd = t.hd, sk = t.sk } or false
		if dressed[key] then skinNames[t.skin] = true; slots[ent:GetModel() or ""] = nil end
	end
	return key, ent, dressed[key]
end
-- a Drive Form's clothes on normal Sora: that form's skin, normal Sora's expressions (Anti Form has no face that moves: still)
local outfits = {}
local function outfit(key, ent)
	if outfits[key] == nil then
		local t = data[key]
		outfits[key] = t and { eyes = t.eyes, mouth = t.mouth, motion = data.sora and data.sora.motion or {}, hd = t.hd, sk = t.sk, pic = t.pic } or false
	end
	return key, ent, outfits[key]
end
local function hung(look, form, skin, ply) -- whose model hangs on his hidden body
	if look == "roxas" then return roxas(form, skin, ply) end
	if Costume.outfit(look) then return outfit(look, skin) end
	return costume(look, form, skin)
end
local function bodyOf(ply)
	local form = KH2Sora.FormDrawn and KH2Sora.FormDrawn(ply) or nil
	local skin = KH2Sora.PartEnt and KH2Sora.PartEnt(ply, "skin")
	if skin then return hung(KH2Sora.LookOf(ply), form, skin, ply) end
	if form then return form, KH2Sora.PartEnt(ply, "body") end
	return "sora", ply
end

local list, spare = {}, {} -- who shows a moving face in this picture: { ply, name, ent, p, body, top, px, now, size }
hook.Add("PreRender", "kh2sora_face", function() -- before the world: a render target may be painted here
	for i = #list, 1, -1 do spare[#spare + 1], list[i] = list[i], nil end
	for ply in pairs(users) do
		if not IsValid(ply) then drop(ply) end
	end
	local me = LocalPlayer()
	if not data or not IsValid(me) then return end
	local on, eye = cvOn:GetBool(), nil
	local function near(p) -- (EyePos is not set yet here)
		eye = eye or me:GetPos()
		return p:DistToSqr(eye) < FAR * FAR
	end
	for _, ply in ipairs(player.GetAll()) do
		local fl = on and not ply:Alive() and KH2Sora.FloatOf and KH2Sora.FloatOf(ply) or nil -- D-BOSS-89: dead and floating, his face goes on
		local ok = fl and fl.pick and near(fl.body:GetPos())
			or on and KH2Sora.IsSora(ply) and ply:Alive() and not ply:IsDormant() and KH2Sora.AnimActive(ply)
			and not (KH2Sora.StandIn and KH2Sora.StandIn(ply)) and (ply == me or near(ply:GetPos()))
		local name, ent, p, own
		if ok and fl then
			if fl.skin then name, ent, own = hung(fl.look.char, nil, fl.skin, ply) else name, ent = "sora", fl.body end
			p = fl.pick
		elseif ok then
			name, ent, own = bodyOf(ply)
			p = ply.kh2sora_anim and ply.kh2sora_anim.pick -- what was drawn last (KH2Sora.Anim itself waits for the draw)
		end
		local body = own or own == nil and name and data[name]
		if body and IsValid(ent) and p and slot(ent) then
			local f, u = table.remove(spare) or {}, users[ply]
			f.ply, f.name, f.ent, f.p, f.body, f.top = ply, name, ent, p, body, body.hd or 1
			f.px, f.now = KH2Sora.FacePixels and KH2Sora.FacePixels(fl and fl.body or ply) or nil, u and u.f.size or nil
			list[#list + 1] = f
		elseif users[ply] then
			drop(ply)
		end
	end
	Face.share(list)
	for _, f in ipairs(list) do -- first all that give a place back
		local u = users[f.ply]
		f.u = u
		if u and (u.f.size ~= f.size or u.w ~= (f.body.sw or SIZE) or u.h ~= (f.body.sh or SIZE)) then
			drop(f.ply)
		end
	end
	for _, f in ipairs(list) do
		local u, was = users[f.ply], f.u
		if not u and f.size then
			local w, h = f.body.sw or SIZE, f.body.sh or SIZE
			local c = take(w * f.size, h * f.size)
			if c then -- (the same face in another size blinks on)
				c.size = f.size
				u = { f = c, eyes = was and was.eyes or {}, mouth = was and was.mouth or {}, t = was and was.t, since = was and was.since or RealTime(), w = w, h = h }
				users[f.ply] = u
			end
		end
		if u then
			u.who, u.body, u.px = f.name, f.body, f.px
			face(f.ply, u, f.name, f.body, f.ent, f.p)
		end
		f.ply, f.ent, f.p, f.u = nil, nil, nil, nil
	end
	ahead(me, RealTime())
end)
