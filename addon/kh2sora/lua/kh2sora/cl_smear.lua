KH2Sora = KH2Sora or {}
-- KH2's smeared picture on the local player's own screen (core/smear.lua; D-FX-17): the trail of the Drive with the map getting dark, and the soft discs /
-- the lens of some effects (gen/fxsmear.lua: Drive, Quick Run, the forms' moves, Sonic Blade, Roxas' clash and Reversal). kh2sora_screen_smear 0 = none of it,
-- for who gets dizzy. A build from before has no gen/fxsmear.lua: only the Drive's trail then.
--   KH2Sora.Smear(name, t0, where)   the effect `name` (its recording's name) has begun at t0; where() -> pos, right-handed axes { x, y, z } | nil, yaw:
--       his place, asked every drawn frame. Does nothing for one without such a pass. A fourth argument on() -> bool: it goes on until that says false, is only
--       hidden while the setting is 0, and no other takes its place (the heat
--       over Axel's burning floor): its last two thirds again and again (ours: KH2 throws new dice for it all the time)
local Smear = include("kh2sora/core/smear.lua")
local Dim = include("kh2sora/core/limitdim.lua")
local FX = include("kh2sora/core/fxplay.lua")
local Units = include("kh2sora/core/units.lua")
local cv = CreateClientConVar("kh2sora_screen_smear", "1", true, false, "1 = the picture smears for a moment as in KH2: at a Drive, a Quick Run, Reversal (this client only)", 0, 1)

local set -- the build's list | false
local live = {}
local MOST = 8 -- effects at once (ours)
local function data()
	if set == nil then
		local t = KH2Sora.GenLoad and KH2Sora.GenLoad:read("kh2sora/gen/fxsmear.lua", { mine = true, once = true }) or nil
		set = type(t) == "table" and type(t.el) == "table" and t.el or false
	end
	return set
end
function KH2Sora.Smear(name, t0, where, on)
	if not (on or cv:GetBool()) then return end
	local d = data()
	local e = d and d[name]
	if not e then return end
	for i = 1, #live >= MOST and #live or 0 do
		if not live[i].on then table.remove(live, i) break end
	end
	live[#live + 1] = { e = e, t0 = t0, where = where, name = name, on = on }
end

-- ---- the Drive
local drive, last, dark = Smear.drive(), nil, Dim.new()
KH2Sora.DriveDark = dark -- cl_limit.lua paints it with the Limits'
hook.Add("Think", "kh2sora_smear", function()
	local now = UnPredictedCurTime()
	local gfr = last and math.max(0, math.min(now - last, 0.25)) * 60 or 0
	last = now
	local me, AP = LocalPlayer(), KH2Sora.AnimPick
	local driving = false
	if IsValid(me) and me:Alive() and AP and me.GetMode and me.GetModeGFR and KH2Sora.IsSora(me) then driving = AP.mode_name(me:GetMode()) == "drive" end
	Smear.step(drive, driving, driving and me:GetModeGFR() or 0, gfr)
	Dim.step(dark, driving and Dim.DRIVE or nil, gfr)
	if not cv:GetBool() then drive.w = 0 end
	for i = #live, 1, -1 do
		local l, over = live[i], nil
		if l.on then over = not l.on() else over = Smear.over(l.e, (now - l.t0) * 60) end
		if over or not l.on and not cv:GetBool() then table.remove(live, i) end
	end
end)
-- The Drive's lens shows the picture of KH2's step before, its own ball and glass in it (FOOTAGE, data_crit 369.14 to 369.4 s: the ball fills with light and
-- stays full in the step that draws only two caps of it; the exe takes a kept frame texture, "setFrameTex" EXE; that it is the last step's = GUESS).
-- So one picture is kept a step while a lens runs, whatever the frame rate, in two textures by turns: this step's and the one that is shown
local keptTex, keptW, keptH, lastMat = {}, nil, nil, nil
local function step(l, now) return math.floor((now - l.t0) * 30 + 1e-4) end
-- An afterimage (the dash of Sephiroth's Flash, D-BOSS-270) shows that picture as well. The two textures are for one at a time: a lens before it, and of
-- several afterimages the last one that began
local function keeper()
	local last
	for _, l in ipairs(live) do
		if l.e.b then return nil end
		if l.e.p then last = l end
	end
	return last
end
local FAR = 2000 -- units, ours: from there an afterimage is a few pixels high, and no picture is kept for it
local function in_sight(l)
	local p = l.where()
	if not p then return false end
	local e, F = EyePos(), EyeAngles():Forward()
	local x, y, z = p.x - e.x, p.y - e.y, p.z - e.z
	return x * F.x + y * F.y + z * F.z > 0 and x * x + y * y + z * z < FAR * FAR
end
local function keep(now)
	local after = keeper()
	if after and not in_sight(after) then after.kept, after.shown, after = nil, nil, nil end
	for _, l in ipairs(live) do
		local i, of = step(l, now), l.e.b or l == after and l.e.p
		if of and l.kept ~= i and of[i + 1] then
			local w, h = ScrW(), ScrH()
			if keptW ~= w or keptH ~= h then
				for k = 0, 1 do keptTex[k] = GetRenderTarget("kh2sora_smear_last" .. k .. "_" .. w .. "x" .. h, w, h) end
				keptW, keptH, l.shown = w, h, nil
			elseif l.kept then l.shown = l.kept end
			l.kept, l.turn = i, 1 - (l.turn or 1)
			render.CopyRenderTargetToTexture(keptTex[l.turn])
			return -- (one lens at a time: the player's own)
		end
	end
end
hook.Add("RenderScreenspaceEffects", "kh2sora_smear", function()
	if live[1] and not render.GetRenderTarget() then
		local ok, err = pcall(keep, UnPredictedCurTime())
		if not ok then
			live = {}
			KH2Sora.Log("SMEAR failed: %s", tostring(err))
		end
	end
	if drive.w > 0 and DrawMotionBlur then DrawMotionBlur(1 - Smear.KEEP, drive.w, Smear.STEP) end
end)

-- ---- the discs and the lens
local mat
local buf, one, V, Q = {}, {}, Vector(0, 0, 0), Vector(0, 0, 0)
local function balls3(n, w, h)
	for o = 0, (n - 1) * 7, 7 do
		V:SetUnpacked(buf[o + 1], buf[o + 2], buf[o + 3])
		Q:SetUnpacked(buf[o + 4], buf[o + 5], buf[o + 6])
		local s = Q:ToScreen()
		mesh.Position(V)
		mesh.TexCoord(0, math.Clamp(s.x / w, 0, 1), math.Clamp(s.y / h, 0, 1))
		mesh.Color(255, 255, 255, math.min(255, buf[o + 7] * 255))
		mesh.AdvanceVertex()
	end
end
-- Asking where a point is on the screen is the dear part (the heat over Axel's floor: 39 discs a picture), so each point is asked for once, not once a corner
local onX, onY = {}, {}
local QUADS, POINTS = Smear.QUADS, Smear.POINTS
local function discs4(n, w, h, wide) -- wide: discs larger than the picture (the heat over the floor), a corner may lie outside of it
	local lo, hi = wide and -8 or 0, wide and 9 or 1
	for i = 1, n do
		local o = i * 7
		Q:SetUnpacked(buf[o - 3], buf[o - 2], buf[o - 1])
		local s = Q:ToScreen()
		onX[i], onY[i] = math.Clamp(s.x / w, lo, hi), math.Clamp(s.y / h, lo, hi)
	end
	for first = 0, n - POINTS, POINTS do
		for k = 1, #QUADS do
			local i = first + QUADS[k]
			local o = i * 7
			V:SetUnpacked(buf[o - 6], buf[o - 5], buf[o - 4])
			mesh.Position(V)
			mesh.TexCoord(0, onX[i], onY[i])
			mesh.Color(255, 255, 255, math.min(255, buf[o] * 255))
			mesh.AdvanceVertex()
		end
	end
end
local function draw(prim, prims, fn, ...)
	mesh.Begin(prim, prims)
	local ok, err = pcall(fn, ...)
	mesh.End()
	if not ok then error(err, 0) end
end
local NEAR = 8 -- units: what is nearer to the eye, or behind it, has no place in the picture (ours)
local batch = { blend = 0, flags = 0, verts = {} }
-- a point of the build's (cm, the owner's frame) in the world, by the rule every effect vertex goes by
local function place(pos, axes, yaw, x, y, z)
	local v = batch.verts
	v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9], v[10], v[11] = x, y, z, 0, 0, 0, 0, 255, 255, 255, 255
	FX.build_batch(one, batch, pos, yaw or 0, V, V, false, 1, 1, axes)
	return { x = one[1], y = one[2], z = one[3] }
end
-- the texture with the newest picture of a step before this one | nil
local function before(l, now, w, h)
	if keptW ~= w or keptH ~= h or not l.kept then return nil end
	if l.kept < step(l, now) then return keptTex[l.turn] end
	return l.shown and keptTex[1 - l.turn] or nil
end
local function use_last(tex)
	lastMat = lastMat or CreateMaterial("kh2sora_smear_last", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$translucent"] = 1,
		["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$nocull"] = 1, ["$nofog"] = 1 })
	lastMat:SetTexture("$basetexture", tex)
	render.SetMaterial(lastMat)
end
local function passes(now, heat) -- heat: only those that go on (Axel's burning floor), else only the others
	local w, h = ScrW(), ScrH()
	local ang = EyeAngles()
	local R, U, F = ang:Right(), ang:Up(), ang:Forward()
	local cm = 1 / Units.KHCM_PER_UNIT
	mat = mat or CreateMaterial("kh2sora_smear", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$translucent"] = 1, ["$vertexcolor"] = 1, ["$vertexalpha"] = 1,
		["$nocull"] = 1, ["$nofog"] = 1 }) -- (the picture it copies has the haze already)
	local eye, set_ = EyePos(), nil
	local function now_() -- the picture as it is now, once a frame
		if not set_ then
			set_ = true
			render.UpdateScreenEffectTexture()
		end
		render.SetMaterial(mat)
	end
	local function ahead(p) return (p.x - eye.x) * F.x + (p.y - eye.y) * F.y + (p.z - eye.z) * F.z end
	local after = not heat and keeper()
	if after and not in_sight(after) then after = nil end
	for _, l in ipairs(live) do
		local discs, balls, old
		if (l.on ~= nil) == heat then discs, balls, old = Smear.at(l.e, l.on and Smear.round(l.e, (now - l.t0) * 60) or (now - l.t0) * 60) end
		old = old and l == after and before(l, now, w, h) and old
		if discs or balls or old then
			local pos, axes, yaw = l.where()
			if pos then
				local n = 0
				for i = 1, discs and #discs or 0, 7 do
					local p = place(pos, axes, yaw, discs[i], discs[i + 1], discs[i + 2])
					if ahead(p) > NEAR then n = Smear.disc(buf, p, R, U, discs[i + 3] * cm, discs[i + 4] * cm, discs[i + 5] * cm, discs[i + 6], n) end
				end
				if n > 0 then now_() draw(MATERIAL_QUADS, n / POINTS * #QUADS / 4, discs4, n, w, h, l.on ~= nil) end
				n = 0
				for i = 1, old and #old or 0, 7 do
					local p = place(pos, axes, yaw, old[i], old[i + 1], old[i + 2])
					if ahead(p) > NEAR then n = Smear.disc(buf, p, R, U, 0, 0, old[i + 5] * cm, old[i + 6], n) end
				end
				if n > 0 then use_last(before(l, now, w, h)) draw(MATERIAL_QUADS, n / POINTS * #QUADS / 4, discs4, n, w, h, true) end -- (wide: he may stand at the screen's edge)
				if balls then
					local p = place(pos, axes, yaw, balls[1], balls[2], balls[3])
					local last = before(l, now, w, h)
					if ahead(p) > balls[4] * cm + NEAR then
						if last then use_last(last) else now_() end
						n = Smear.ball(buf, p, balls[4] * cm, balls[5] * cm, balls[6], R, U, F)
						draw(MATERIAL_TRIANGLES, n / 3, balls3, n, w, h)
					end
				end
			end
		end
	end
end
local function show(heat)
	-- the picture as it is, not once more through the map's exposure
	local was = render.GetToneMappingScaleLinear and render.GetToneMappingScaleLinear()
	if was then render.SetToneMappingScaleLinear(Vector(1, 1, 1)) end
	local ok, err = pcall(passes, UnPredictedCurTime(), heat)
	if was then render.SetToneMappingScaleLinear(was) end
	if not ok then
		live = {}
		KH2Sora.Log("SMEAR failed: %s", tostring(err))
	end
end
hook.Add("PostDrawTranslucentRenderables", "kh2sora_smear", function(depth, sky, sky3d)
	if KH2Sora.TownOrder then KH2Sora.TownOrder.first(depth, sky, sky3d) end -- what Twilight Town still owes (cl_townorder.lua)
	if KH2Sora.ArenaDraw then KH2Sora.ArenaDraw(depth, sky, sky3d) end -- then the glass platform, over all of the map (cl_arena.lua)
	if depth or sky or sky3d or not live[1] or not cv:GetBool() or render.GetRenderTarget() then return end
	show(false)
end)
-- The heat bends the finished picture. Among the effects' own hooks, whose order is nobody's choice, it took the picture before the lava lay on the floor: the
-- turquoise lines of the room's floor came shifted onto Sora's and Axel's edges, where no lava covers them (decided, 2026-12-24: "a blue outline around them")
hook.Add("PreDrawEffects", "kh2sora_smear", function()
	if not live[1] or not cv:GetBool() or render.GetRenderTarget() then return end
	for _, l in ipairs(live) do if l.on then return show(true) end end
end)
