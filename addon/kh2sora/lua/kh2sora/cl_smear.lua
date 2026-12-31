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
	local old -- the oldest that goes; before a large one a shot that only moves a little of the picture (s)
	for i = 1, #live >= MOST and #live or 0 do
		local l = live[i]
		if not l.on and (not old or l.e.s and not live[old].e.s) then old = i end
	end
	if old then table.remove(live, old) end
	local l = { e = e, t0 = t0, where = where, name = name, on = on }
	live[#live + 1] = l
	return l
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
-- Pieces of glass (Xaldin's Jump) show the frame before as well ("setPrevFrameTex", EXE, key byte 0x14), a little lighter: each finds itself in it
-- and so gets lighter from step to step. (60 a second: the ball went white, in the FOOTAGE it stays blue)
-- An afterimage (the dash of Sephiroth's Flash, D-BOSS-270) shows that picture as well. The two textures are for one at a time: a lens before it, and of
-- several afterimages the last one in sight that began. All pieces of glass show the picture that is kept for that one (KH2 has one frame before: D-BOSS-502)
-- His place is asked for once a picture, however often it is needed: with many pieces of glass at once every ask for all of them grew with the square (draw1 of the
-- review). All asks are in the picture's own pass (none in the water's), where nobody moves any more
local function stands(l)
	local f = FrameNumber()
	if l.asked ~= f then
		l.asked = f
		l.pos, l.axes, l.yaw = l.where()
	end
	return l.pos, l.axes, l.yaw
end
local FAR = 2000 -- units, ours: from there an afterimage is a few pixels high, and no picture is kept for it
local function in_sight(l, e, F)
	local p = stands(l)
	if not p then return false end
	local x, y, z = p.x - e.x, p.y - e.y, p.z - e.z
	local d = x * x + y * y + z * z
	return d < 1 or x * F.x + y * F.y + z * F.z > 0 and d < FAR * FAR -- (d < 1: it stands at the eye, its pieces lie in front: the lines of Break, D-BOSS-524)
end
-- (A shot's moved piece, e.s, comes after them; what shows the picture as it is now, e.s 2, keeps none.)
local function keeper(forget, e, F)
	local last
	for _, l in ipairs(live) do
		if l.e.b then return nil end
		if l.e.p or l.e.m and l.e.s ~= 2 then
			if not e then e, F = EyePos(), EyeAngles():Forward() end
			if in_sight(l, e, F) then if not (last and l.e.s and not last.e.s) then last = l end elseif forget then l.kept, l.shown = nil, nil end
		end
	end
	return last
end
-- A copy brings the screen's alpha along, and it counts in the blending: a piece of glass was as faint as the last thing drawn there had been (D-BOSS-523). Before a
-- copy that glass shows the alpha is made whole, the colours stay (as cl_arena.lua pillars). The older lenses' copies stay as they were seen and accepted
local function whole()
	render.OverrideAlphaWriteEnable(true, true)
	render.OverrideBlend(true, BLEND_ZERO, BLEND_ONE, BLENDFUNC_ADD, BLEND_ONE, BLEND_ZERO, BLENDFUNC_ADD)
	cam.Start2D()
	surface.SetDrawColor(255, 255, 255, 255)
	surface.DrawRect(0, 0, ScrW(), ScrH())
	cam.End2D()
	render.OverrideBlend(false)
	render.OverrideAlphaWriteEnable(false)
end
local glass_ -- the texture of this frame that is for glass | nil
local fresh, clear, freshAt -- the texture that got this frame's picture | nil ; it is for glass ; that frame
-- glass: only what glass shows, else only the older lens and the afterimage. Between PreDrawEffects and RenderScreenspaceEffects the engine lays its own bright glow
-- over the picture (measured in the game: every point lighter, up to 40 of 255, nothing else between the two). In the kept picture it came back at each step, and once
-- more on top of that: the ball filled up to a solid white one (D-BOSS-565). KH2 has no such glow, so glass keeps the picture from before it, whatever the map's
-- exposure and the player's settings are. The older ones keep theirs as they were seen and accepted
local function keep(now, glass)
	local after = keeper(true)
	for _, l in ipairs(live) do
		local i, of = step(l, now), nil
		if glass then of = l == after and l.e.m or nil else of = l.e.b or l == after and l.e.p end
		if of and l.kept ~= i and of[i + 1] then
			local w, h = ScrW(), ScrH()
			if keptW ~= w or keptH ~= h then
				for k = 0, 1 do keptTex[k] = GetRenderTarget("kh2sora_smear_last" .. k .. "_" .. w .. "x" .. h, w, h) end
				keptW, keptH, l.shown = w, h, nil
			elseif l.kept then l.shown = l.kept end
			l.kept, l.turn = i, 1 - (l.turn or 1)
			fresh, clear, freshAt = keptTex[l.turn], l.e.m ~= nil, FrameNumber()
			glass_ = clear and fresh or nil
			if clear then whole() end
			render.CopyRenderTargetToTexture(fresh)
			return -- (one lens at a time: the player's own)
		end
	end
end
-- KH2's frame before has the script's own picture in it: the white of Xigbar's room change (FOOTAGE ps 4099.57 to .73: his ball and Sora's stay white when the white has gone).
-- Ours is laid over the finished picture later in the frame (cl_boss_xigbar.lua), which says so here. The scope's picture too: the lines of Break are bright where it is
-- (FOOTAGE ps 3951.30). paint() draws that picture once more: glass gets it alone, not the screen, which has the engine's glow by now
local function into(to, paint)
	render.PushRenderTarget(to)
	local ok, err = pcall(paint)
	if ok then whole() end
	render.PopRenderTarget()
	if not ok then error(err, 0) end
end
function KH2Sora.SmearAgain(paint)
	local to = freshAt == FrameNumber() and fresh
	fresh = nil
	if not to then return end
	if not clear then return render.CopyRenderTargetToTexture(to) end
	into(to, paint)
end
-- The white of a new boss's hold lies over that frame too (D-BOSS-665; cl_boss.lua): after Xigbar's storm the ball he comes back in is made of it, and stays solid white as the
-- white goes (FOOTAGE ps 4149.30 to .64). For glass alone; the script's own picture may have been laid in before
function KH2Sora.SmearWhite(paint)
	if glass_ and freshAt == FrameNumber() then into(glass_, paint) end
end
-- Who draws into the picture in PreDrawEffects as well says so when he has (cl_arena.lua, cl_townfx.lua): the hooks there come in no order, so he may be the later one
function KH2Sora.SmearMore()
	if not (fresh and clear and freshAt == FrameNumber()) then return end
	whole()
	render.CopyRenderTargetToTexture(fresh)
end
local function kept(glass)
	if not live[1] or render.GetRenderTarget() then return end
	local ok, err = pcall(keep, UnPredictedCurTime(), glass)
	if ok then return end
	live = {}
	KH2Sora.Log("SMEAR failed: %s", tostring(err))
end
hook.Add("RenderScreenspaceEffects", "kh2sora_smear", function()
	if KH2Sora.ArenaBack then KH2Sora.ArenaBack() end -- (first: cl_arenaclean.lua)
	kept(false)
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
local function moved3(n, w, h, f) -- a moved piece: its points once, then its corners
	for i = 1, n do
		local o = i * 7
		Q:SetUnpacked(buf[o - 3], buf[o - 2], buf[o - 1])
		local s = Q:ToScreen()
		onX[i], onY[i] = math.Clamp(s.x / w, 0, 1), math.Clamp(s.y / h, 0, 1)
	end
	for k = 1, #f.i do
		local i = f.i[k]
		local o = i * 7
		V:SetUnpacked(buf[o - 6], buf[o - 5], buf[o - 4])
		mesh.Position(V)
		mesh.TexCoord(0, onX[i], onY[i])
		mesh.Color(255, 255, 255, math.min(255, buf[o] * 255))
		mesh.AdvanceVertex()
	end
end
local ASKED = 1000 -- points of moved pieces a picture, ours: more of them than that at once are not seen one by one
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
local onTop = false -- a piece that nothing hides waits for the end of the picture's effects
local asked = 0 -- (of a picture)
-- Pieces of glass that belong to a boss's effect (l.hosted) are drawn by KH2Sora.GlassAt below, not by this file's own hook.
-- only: this one alone, seen as view says (GlassRows) ; heat: only those that go on (Axel's burning floor), else only the others ; top: only the pieces that nothing hides ; own: only the hosted ones' glass, own(l, corners of
-- its element that lie under the piece) says which
local alone, view, COLOUR = {}, {}, Vector(1, 1, 1)
local function see()
	local ang = EyeAngles()
	view.w, view.h, view.R, view.U, view.F, view.eye = ScrW(), ScrH(), ang:Right(), ang:Up(), ang:Forward(), EyePos()
end
local function passes(now, heat, top, own, only)
	if not only then see() end
	local w, h, R, U, F = view.w, view.h, view.R, view.U, view.F
	alone[1] = only
	local cm = 1 / Units.KHCM_PER_UNIT
	mat = mat or CreateMaterial("kh2sora_smear", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$translucent"] = 1, ["$vertexcolor"] = 1, ["$vertexalpha"] = 1,
		["$nocull"] = 1, ["$nofog"] = 1 }) -- (the picture it copies has the haze already)
	local eye, set_ = view.eye, nil
	local function now_(glass) -- the picture as it is now, once a frame (glass: a whole one)
		if not set_ or glass and set_ ~= "whole" then
			set_ = glass and "whole" or "plain"
			if glass then whole() end
			render.UpdateScreenEffectTexture()
		end
		render.SetMaterial(mat)
	end
	local function ahead(p) return (p.x - eye.x) * F.x + (p.y - eye.y) * F.y + (p.z - eye.z) * F.z end
	local after = nil
	if only then after = view.after elseif not heat then after = keeper(nil, eye, F) end
	if not own then asked = 0 end
	for _, l in ipairs(only and alone or live) do
		local discs, balls, old, glass
		if (l.on ~= nil) == heat then discs, balls, old, glass = Smear.at(l.e, l.on and Smear.round(l.e, (now - l.t0) * 60) or (now - l.t0) * 60) end
		old = old and l == after and before(l, now, w, h) and old
		if top or own then discs, balls, old = nil, nil, nil end
		if not top and (own ~= nil) ~= (l.hosted == true) then glass = nil end
		local under = own and glass and l.e.u and l.e.u[step(l, now) + 1]
		if discs or balls or old or glass then
			local pos, axes, yaw = stands(l)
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
				local last = glass and after and before(after, now, w, h)
				for i = 1, glass and #glass or 0 do
					local m = glass[i]
					local p, f = place(pos, axes, yaw, m[2], m[3], m[4]), l.e.f[m[1]]
					local moved, before_ = m[11] ~= nil, last and not Smear.has(m, Smear.NOW)
					local over = Smear.has(m, Smear.OVER)
					if over and not top then onTop = true end
					local mine = over == (top == true) and (not own or own(l, under and under[i] or 0))
					if moved and mine then asked = asked + #f.a end
					if mine and ahead(p) > NEAR and (not moved or asked <= ASKED) then
						if before_ then use_last(last) else now_(true) end
						local c, by = m[5], before_ and lastMat or mat -- (over 1 = lighter than the picture: a corner's own colour cannot say that)
						COLOUR:SetUnpacked(c, c, c)
						by:SetVector("$color2", COLOUR)
						if moved then
							local X, Y, Z
							if Smear.has(m, Smear.LIES) then
								local o = place(pos, axes, yaw, 0, 0, 0)
								local function way(x, y, z) local q = place(pos, axes, yaw, x * 100, y * 100, z * 100) return { x = (q.x - o.x) / 100, y = (q.y - o.y) / 100, z = (q.z - o.z) / 100 } end
								X, Y, Z = way(1, 0, 0), way(0, 1, 0), way(0, 0, 1)
							end
							n = Smear.piece(buf, p, m, f, cm, R, U, F, X, Y, Z)
							if over then cam.IgnoreZ(true) end
							local ok, err = pcall(draw, MATERIAL_TRIANGLES, #f.i / 3, moved3, n, w, h, f)
							if over then cam.IgnoreZ(false) end
							if not ok then error(err, 0) end
						else
							n = Smear.piece(buf, p, m, f, cm, R, U, F)
							draw(MATERIAL_TRIANGLES, n / 3, balls3, n, w, h)
						end
						COLOUR:SetUnpacked(1, 1, 1)
						by:SetVector("$color2", COLOUR)
					end
				end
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
local function show(heat, top)
	-- the picture as it is, not once more through the map's exposure
	local was = render.GetToneMappingScaleLinear and render.GetToneMappingScaleLinear()
	if was then render.SetToneMappingScaleLinear(Vector(1, 1, 1)) end
	local ok, err = pcall(passes, UnPredictedCurTime(), heat, top)
	-- (top: it stays 1. That late the engine draws without the map's, but its Get still names that: cl_townglow.lua, D-BOSS-504)
	if was and not top then render.SetToneMappingScaleLinear(was) end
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
-- KH2 draws effects one after the other (core/bossfxplay.lua draw_key) and each one's parts in its file's order (gen/fxsmear.lua u): the flash as Xigbar comes back lies under
-- his ball of glass, which hides it. With all glass before all effects the flash, and all other light in the ball, went whole into the kept picture, every step once more:
-- a solid white ball at each warp, the same at Xaldin's (D-BOSS-528; FOOTAGE ps 3926.5, cr 4317.9)
--   KH2Sora.GlassRows(rows)    before a boss's effects are drawn: rows (core/fxplay.lua frames, farthest first) gets one more for each glass whose element draws no picture now
--   KH2Sora.GlassAt(l, to)     l's pieces with at most `to` corners under them that were not drawn yet (cl_fx.lua, among the element's pictures)
local function glassKey(l)
	local p, e, F = stands(l), view.eye, view.F
	return p and (p.x - e.x) * F.x + (p.y - e.y) * F.y + (p.z - e.z) * F.z
end
function KH2Sora.GlassRows(rows)
	asked = 0
	local shows, any = cv:GetBool() and not render.GetRenderTarget(), false
	for _, l in ipairs(live) do
		l.done = l.hosted and shows and -1 or nil
		any = any or l.done ~= nil
	end
	if not any then return end
	see()
	view.after = keeper(nil, view.eye, view.F) -- (for all of this list's glass: GlassAt)
	local has = {}
	for _, f in ipairs(rows) do if f.inst.glass then has[f.inst.glass] = true end end
	for _, l in ipairs(live) do
		local key = l.done and not has[l] and glassKey(l)
		if key then
			local i, born = 1, l.born or 0
			while rows[i] and ((rows[i].inst.key or 0) > key or rows[i].inst.key == key and (rows[i].inst.born or 0) <= born) do i = i + 1 end
			l.row = l.row or { elem = l.name, frame_data = { batches = {} }, inst = { glass = l } }
			l.row.inst.key, l.row.inst.born = key, born
			table.insert(rows, i, l.row)
		end
	end
end
local from_, to_ = 0, 0
local function due(_, c) return c > from_ and c <= to_ end
function KH2Sora.GlassAt(l, to) -- (the exposure is 1 already, cl_fx.lua unexposed)
	local from = l.done
	if not from or to <= from then return end
	l.done = to
	local now = UnPredictedCurTime()
	local i = step(l, now) + 1
	local pieces, u = l.e.m and l.e.m[i], l.e.u and l.e.u[i]
	for k = 1, pieces and #pieces or 0 do
		local n = u and u[k] or 0
		if n > from and n <= to then
			from_, to_ = from, to
			local ok, err = pcall(passes, now, false, false, due, l)
			if not ok then
				live = {}
				KH2Sora.Log("SMEAR failed: %s", tostring(err))
			end
			return
		end
	end
end
-- The heat bends the finished picture. Among the effects' own hooks, whose order is nobody's choice, it took the picture before the lava lay on the floor: the
-- turquoise lines of the room's floor came shifted onto Sora's and Axel's edges, where no lava covers them (decided, 2026-12-24: "a blue outline around them")
-- So do the lines of Xigbar's Break, which nothing hides: his grain is one of those effects, and KH2's lines lie over it (FOOTAGE ps 3951.30; D-BOSS-524)
hook.Add("PreDrawEffects", "kh2sora_smear", function()
	local top = onTop
	onTop = false
	if not live[1] or not cv:GetBool() or render.GetRenderTarget() then return end
	if top then show(false, true) end
	for _, l in ipairs(live) do if l.on then show(true) break end end
	kept(true) -- (last: with all of these in it)
	if KH2Sora.ArenaMore then KH2Sora.ArenaMore() end
end)
