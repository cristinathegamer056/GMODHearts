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
assert(Face and Forms and Rt, "kh2sora: cl_face.lua: a core file did not load")

local cvOn = CreateClientConVar("kh2sora_face", "1", true, false, "1 = Sora blinks and makes KH2's faces, 0 = his face stays still", 0, 1)
local cvDebug = CreateClientConVar("kh2sora_debug_face", "0", false, false, "1 = log each change of Sora's face", 0, 1)
local cvPic = CreateClientConVar("kh2sora_debug_face_pic", "", false, false, "test: \"<eyes>_<mouth>\" = hold these two pictures (from 0), \"\" = KH2's")
local FAR = 500  -- units (ours)
local MAX = 8    -- moving faces at once (ours)
local SIZE = 256 -- the skin (a world costume's own: sw x sh, up to 512 x 256)

local data
KH2Sora.GenLoad:when("kh2sora/gen/face.lua", { mine = true, once = true }, function(t)
	data = t or false
	if not t then KH2Sora.Log("FACE no gen/face.lua: his face stays still (run Setup again)") end
end)

local pool, users = {}, {} -- "<w>x<h>" -> { n = how many made, free { rt, mat, name, w, h } .. } ; player -> { f = .., ent, idx, eyes = {}, mouth = {}, key, t }
local worn, made = 0, 0
local function take(w, h) -- at most MAX in use; places of a size are kept for the next one
	if worn >= MAX then return nil end
	local size = w .. "x" .. h
	local p = pool[size]
	if not p then p = { n = 0 }; pool[size] = p end
	if #p == 0 and p.n >= MAX then return nil end
	worn = worn + 1
	if #p > 0 then return table.remove(p) end
	p.n, made = p.n + 1, made + 1
	local n = "kh2sora_face_" .. made
	local rt = GetRenderTargetEx(n, w, h, RT_SIZE_NO_CHANGE, MATERIAL_RT_DEPTH_NONE, 4 + 8 + 256, 0, IMAGE_FORMAT_BGRA8888) -- clamp s / t, no mips
	local mat = CreateMaterial(n .. "_m", "VertexLitGeneric", { ["$basetexture"] = rt:GetName() })
	mat:SetTexture("$basetexture", rt)
	return { rt = rt, mat = mat, name = "!" .. n .. "_m", w = w, h = h }
end

local skins, atlas = {}, {}
local function skinOf(name, body)
	if not skins[name] then
		skins[name] = CreateMaterial("kh2sora_face_skin_" .. name, "UnlitGeneric", { ["$basetexture"] = "models/kh2sora/" .. (body.skin or name .. "_t1"), ["$ignorez"] = "1" })
		atlas[name] = Material("kh2sora/face/" .. (body.pic or name))
	end
	return skins[name], atlas[name]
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
	if IsValid(u.ent) and u.idx and (u.ent ~= ent or not name) then u.ent:SetSubMaterial(u.idx, KH2Sora.PlainMaterial and KH2Sora.PlainMaterial(u.ent)) end
	u.ent, u.name, u.idx = ent, name, IsValid(ent) and slot(ent) or nil
	if name and u.idx then ent:SetSubMaterial(u.idx, name) end
end

local P = { {}, {}, {}, {} } -- the corners, used again and again
local function corner(i, x, y, u, v) local p = P[i]; p.x, p.y, p.u, p.v = x, y, u, v end
-- one picture of the atlas at its place. Four corners on whole texels: DrawTexturedRectUV moves its own by half a texel
local function quad(b, pic)
	local u0, v0 = pic % b.cols * b.w, b.y + math.floor(pic / b.cols) * b.h
	local A = 512 -- builder/gmod/face.py SIZE
	corner(1, b.u, b.v, u0 / A, v0 / A); corner(2, b.u + b.w, b.v, (u0 + b.w) / A, v0 / A)
	corner(3, b.u + b.w, b.v + b.h, (u0 + b.w) / A, (v0 + b.h) / A); corner(4, b.u, b.v + b.h, u0 / A, (v0 + b.h) / A)
	surface.DrawPoly(P)
end
local function paint(f, name, body, e, m)
	local skin, pics = skinOf(name, body)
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
	if e then quad(body.eyes, e) end
	if m then quad(body.mouth, m) end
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
	local key = name .. "/" .. tostring(e) .. "/" .. tostring(m)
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

-- which body is drawn: a form's own model, else his player model with the base skin
-- Roxas: the model with his face, his own pictures (gen/face.lua roxas) and the moves' expressions of the body he plays, the looks to the side turned
-- round (Face.turned; user, 2026-12-24: his eyes went the other way than his head)
local asRoxas = {}
local function roxas(form, ent)
	local key = form or "sora"
	local his, moves = data.roxas, data[key]
	if asRoxas[key] == nil then asRoxas[key] = his and { eyes = Face.turned(his.eyes), mouth = his.mouth, motion = moves and moves.motion or {} } or false end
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
		dressed[key] = b and b.eyes and { eyes = b.eyes, mouth = b.mouth, motion = moves and moves.motion or {}, skin = t.skin, pic = t.pic, sw = t.sw, sh = t.sh } or false
		if dressed[key] then skinNames[t.skin] = true; slots[ent:GetModel() or ""] = nil end
	end
	return key, ent, dressed[key]
end
local function hung(look, form, skin) -- whose model hangs on his hidden body
	if look == "roxas" then return roxas(form, skin) end
	return costume(look, form, skin)
end
local function bodyOf(ply)
	local form = KH2Sora.FormDrawn and KH2Sora.FormDrawn(ply) or nil
	local skin = KH2Sora.PartEnt and KH2Sora.PartEnt(ply, "skin")
	if skin then return hung(KH2Sora.LookOf(ply), form, skin) end
	if form then return form, KH2Sora.PartEnt(ply, "body") end
	return "sora", ply
end

hook.Add("PreRender", "kh2sora_face", function() -- before the world: a render target may be painted here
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
			if fl.skin then name, ent, own = hung(fl.look.char, nil, fl.skin) else name, ent = "sora", fl.body end
			p = fl.pick
		elseif ok then
			name, ent, own = bodyOf(ply)
			p = ply.kh2sora_anim and ply.kh2sora_anim.pick -- what was drawn last (KH2Sora.Anim itself waits for the draw)
		end
		local body = own or own == nil and name and data[name]
		if body and IsValid(ent) and p and slot(ent) then
			local u, w, h = users[ply], body.sw or SIZE, body.sh or SIZE
			if u and (u.f.w ~= w or u.f.h ~= h) then drop(ply); u = nil end
			if not u then
				local f = take(w, h)
				u = f and { f = f, eyes = {}, mouth = {} } or nil
				users[ply] = u
			end
			if u then face(ply, u, name, body, ent, p) end
		elseif users[ply] then
			drop(ply)
		end
	end
end)
