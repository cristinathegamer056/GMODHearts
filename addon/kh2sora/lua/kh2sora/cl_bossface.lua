-- A boss's moving face on this client (Data Axel plan Task 18, D-BOSS-150; rules: core/bossface.lua, core/face.lua; data: gen/face.lua boss_<name>). As
-- cl_face.lua does it for Sora: a copy of his skin texture (a 256 x 256 render target) with KH2's eye and mouth picture of this moment, painted when a
-- picture changes and a few times a second (it may be lost: cl_rtback.lua), worn in the skin's place on his body. All at the drawn time, as the rest of him (cl_boss.lua), and on the game's time: in his end scene
-- and when he has beaten the last fighter KH2 slows everything, his blink too (core/bossfxplay.lua age, as his effects: D-BOSS-23, D-BOSS-83).
--   His motion's ranges count by the motion he is drawn in; what his script starts and stops (Data Axel's line at the start of the fight) comes as `face`
--   records with his effects (core/bossfxnet.lua): this file reads them on their way to cl_bossfx.lua, which it leaves as they are.
--   Farther than FAR, not drawn as himself, kh2sora_face 0, no data (a boss without a moving face, an old build): the model's own skin.
-- Log, kh2sora_debug_face 1: "kh2sora: FACE boss=%s slot=%d gfr=%d eyes=%s mouth=%s" on each change. kh2sora_debug_face_pic holds two pictures on him too
if not CLIENT then return end
KH2Sora = KH2Sora or {}
local Face = include("kh2sora/core/face.lua")
local BossFace = include("kh2sora/core/bossface.lua")
local BossDraw = include("kh2sora/core/bossdraw.lua")
local Clock = include("kh2sora/core/actorclock.lua")
local Play = include("kh2sora/core/bossfxplay.lua")
local OP = include("kh2sora/core/bossfxnet.lua").OP
local Rt = include("kh2sora/cl_rtback.lua")

local cvOn, cvDebug, cvPic = GetConVar("kh2sora_face"), GetConVar("kh2sora_debug_face"), GetConVar("kh2sora_debug_face_pic") -- cl_face.lua's
local FAR = 500 -- units, as Sora's: the copy has no smaller versions, it would flicker
local SIZE = 256 -- the skin (body.sw x body.sh when it is another, on the picture body.tex: Sephiroth 512 x 256, picture 0; else 1)
local ATLAS = 512 -- builder/gmod/face.py SIZE
local RECS = 8 -- motion records kept (cl_boss.lua's number)

local data -- nil: not read yet | false: none
KH2Sora.GenLoad:when("kh2sora/gen/face.lua", { mine = true, once = true }, function(t) data = t or false end) -- (cl_face.lua says when there is none)

-- boss -> { due = `face` and `death` records to come, held, scene (Play.age's), recs = motion records, eyes, mouth = their scripts' states, t, f = his copy,
--   idx, key }
local per = {}
local free, made = {}, 0 -- width x height -> the free copies
local function copy(body, size) -- size: 1 = the small skin's; more: the PC version's sharper face, core/face.lua Face.size
	local w, h = (body.sw or SIZE) * size, (body.sh or SIZE) * size
	local q = free[w .. "x" .. h]
	local c = q and table.remove(q)
	if c then
		c.size = size
		return c
	end
	made = made + 1
	local n = "kh2sora_bossface_" .. made
	local rt = GetRenderTargetEx(n, w, h, RT_SIZE_NO_CHANGE, MATERIAL_RT_DEPTH_NONE, 4 + 8 + 256, 0, IMAGE_FORMAT_BGRA8888) -- clamp s / t, no mips
	local mat = CreateMaterial(n .. "_m", "VertexLitGeneric", { ["$basetexture"] = rt:GetName() })
	mat:SetTexture("$basetexture", rt)
	return { rt = rt, name = "!" .. n .. "_m", size = size, w = w, h = h }
end

local mats = {} -- key, size -> his skin, his pictures
local function matsOf(key, body, size)
	local k = size > 1 and key .. "_" .. size or key
	local own = body.hd and size < body.hd and "kh2sora/face/" .. body.sk .. "_skin" .. size
	mats[k] = mats[k] or { CreateMaterial("kh2sora_bossface_skin_" .. k, "UnlitGeneric", { ["$basetexture"] = own or "models/kh2sora/" .. key .. "_t" .. (body.tex or 1), ["$ignorez"] = "1" }),
		Material("kh2sora/face/" .. (body.pic or key) .. (size > 1 and "_" .. size or "")) }
	return mats[k][1], mats[k][2]
end

local P = { {}, {}, {}, {} } -- the corners, used again and again
local function corner(i, x, y, u, v) local p = P[i]; p.x, p.y, p.u, p.v = x, y, u, v end
-- four corners on whole texels (cl_face.lua)
local function quad(x, y, w, h, u, v, tw, th)
	local u1, v1 = (u + w) / tw, (v + h) / th
	u, v = u / tw, v / th
	corner(1, x, y, u, v); corner(2, x + w, y, u1, v); corner(3, x + w, y + h, u1, v1); corner(4, x, y + h, u, v1)
	surface.DrawPoly(P)
end
local function part(b, pic, s) if pic then quad(b.u * s, b.v * s, b.w * s, b.h * s, pic % b.cols * b.w * s, (b.y + math.floor(pic / b.cols) * b.h) * s, ATLAS * s, ATLAS * s) end end
local function paint(f, key, body, e, m)
	local skin, pics = matsOf(key, body, f.size)
	render.PushRenderTarget(f.rt, 0, 0, f.w, f.h)
	cam.Start2D()
	render.PushFilterMag(TEXFILTER.POINT)
	render.PushFilterMin(TEXFILTER.POINT)
	surface.SetDrawColor(255, 255, 255, 255)
	surface.SetMaterial(skin)
	quad(0, 0, f.w, f.h, 0, 0, f.w, f.h)
	surface.SetMaterial(pics)
	part(body.eyes, e, f.size)
	part(body.mouth, m, f.size)
	render.PopFilterMin()
	render.PopFilterMag()
	cam.End2D()
	render.PopRenderTarget()
end

local function off(ent, S) -- his own skin again
	if not S.f then return end
	if IsValid(ent) then ent:SetSubMaterial(S.idx, nil) end
	local k = S.f.w .. "x" .. S.f.h
	free[k] = free[k] or {}
	table.insert(free[k], S.f)
	S.f, S.key = nil, nil
end

local function faceSlot(ent, key, tex) -- the index of his skin's material (the see-through twin of it, .._t1_a, has no face)
	for i, m in ipairs(ent:GetMaterials()) do
		if m:match("[/\\]([%w_]+)$") == key .. "_t" .. (tex or 1) then return i - 1 end
	end
end

local function stateOf(ent)
	local S = per[ent]
	if not S then
		S = { due = {}, held = {}, recs = {}, eyes = {}, mouth = {} }
		per[ent] = S
	end
	return S
end

local function faceless(ent) -- known by now to have no face of his own: nothing is kept for him
	if data == nil then return false end
	local name = ent:GetBossName()
	return not data or name ~= "" and not data["boss_" .. name]
end

local tap = KH2Sora.BossFaceTap -- { what this file put there, what was there before it }: this file loaded again reads the messages once
local was = KH2Sora.BossFxEvents
if tap and was == tap[1] then was = tap[2] end
function KH2Sora.BossFxEvents(ent, recs, late)
	if IsValid(ent) and not faceless(ent) then
		for _, r in ipairs(recs) do
			if r.op == OP.face or r.op == OP.death then table.insert(stateOf(ent).due, r) end
		end
	end
	if was then return was(ent, recs, late) end
end
KH2Sora.BossFaceTap = { KH2Sora.BossFxEvents, was }

-- the motion he is drawn in at t: slot (nil: of another set, which has no face rows), GFR
local function motion(ent, S, name, t)
	local q, start = S.recs, ent:GetMStart()
	local rec = { slot = ent:GetMSlot(), set = ent:GetMSet(), start = start, f0 = ent:GetMF0(), speed = ent:GetMSpeed() }
	local l = q[#q]
	if start > 0 and not (l and l.slot == rec.slot and l.set == rec.set and l.start == start and l.f0 == rec.f0 and l.speed == rec.speed) then
		q[#q + 1] = rec
		if #q > RECS then table.remove(q, 1) end
	end
	local _, g = KH2Sora.BossFxTable(name)
	local r = Clock.pick_list(q, t)
	local gfr = g and BossDraw.frame(g, r, t)
	if not gfr then return nil, 0 end
	return r.set == 1 and r.slot or nil, gfr
end

local function draw(ent, S, key, body, t)
	local slot, gfr = motion(ent, S, ent:GetBossName(), t)
	local dt = math.min(Play.age({ t0 = S.t or t }, t, S.scene), 60) -- GFR of the game's time
	S.t = t
	local es, ms = BossFace.pick(body, slot, gfr, S.held)
	local e, m = Face.step(S.eyes, body.eyes, es, dt, math.random), Face.step(S.mouth, body.mouth, ms, dt, math.random)
	if cvPic and cvPic:GetString() ~= "" then
		e, m = cvPic:GetString():match("(%d+)_(%d+)")
		e, m = tonumber(e), tonumber(m)
	end
	local size = body.hd and Face.size(body.hd, KH2Sora.FacePixels and KH2Sora.FacePixels(ent), S.f and S.f.size) or 1
	if S.f and S.f.size ~= size then off(ent, S) end
	if not S.f then
		S.idx = faceSlot(ent, key, body.tex)
		if not S.idx then return end
		S.f = copy(body, size)
	end
	local now = tostring(e) .. "/" .. tostring(m)
	local new = now ~= S.key
	if new or Rt.due(S) then
		S.key = now
		paint(S.f, key, body, e, m)
		Rt.done(S)
		if new and cvDebug and cvDebug:GetBool() then KH2Sora.Log("FACE boss=%s slot=%d gfr=%d eyes=%s mouth=%s", ent:GetBossName(), slot or -1, math.floor(gfr), tostring(e), tostring(m)) end
	end
	if ent:GetSubMaterial(S.idx) ~= S.f.name then ent:SetSubMaterial(S.idx, S.f.name) end
end

hook.Add("PreRender", "kh2sora_bossface", function() -- before the world, as cl_face.lua
	for ent, S in pairs(per) do
		if not IsValid(ent) or faceless(ent) then
			off(nil, S)
			per[ent] = nil
		end
	end
	local me = LocalPlayer()
	if not data or not IsValid(me) then return end
	for _, ent in ipairs(KH2Sora.BossList()) do
		local key = "boss_" .. ent:GetBossName()
		local body = data[key]
		if body then
			local S, t = stateOf(ent), KH2Sora.BossDrawnTime()
			while S.due[1] and S.due[1].t <= t do
				local r = table.remove(S.due, 1)
				if r.op == OP.death then S.scene = S.scene or r.t else BossFace.hold(S.held, body, r.id, r.on) end
			end
			local slow = ent.GetSlow and ent:GetSlow() or 0
			if slow > 0 then Play.slow(S, slow) end
			if cvOn:GetBool() and not ent:IsDormant() and KH2Sora.BossDrawn(ent) and (KH2Sora.BossPlace(ent)):DistToSqr(me:GetPos()) < FAR * FAR then
				draw(ent, S, key, body, t)
			else
				off(ent, S)
			end
		end
	end
end)
