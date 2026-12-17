KH2Sora = KH2Sora or {}
-- TEST ONLY, all of it only with kh2sora_debug_tools 1: kh2sora_dbg_hudcmp [ag frame ..] draws KH2 gauge groups polygon by polygon and as meshes (cl_hudmesh.lua) into a render
-- target and compares the pixels, in the real engine (the offline pictures cannot see a half pixel there):
--   kh2sora: HUDCMP ag=54 f=150 lit=<pixels not background> off=<pixels that differ> max=<largest channel difference, 0 .. 255> edge=<rows / columns the box moved>
--   kh2sora: HUDCMP done groups=<n> worst=<max>      (a frame or two long: never while playing)
-- kh2sora_dbg_hudonly 1 / 0: the command menu not drawn / drawn again (its hooks taken out), to measure the gauges alone
local SIZE, UNIT = 512, 2.6 -- px; units as at 1080p
local SEQ = "gauge"
local DEFAULT = { 54, 100, 54, 150, 28, 10, 25, 5, 130, 40, 22, 30, 53, 60, 137, 10, 23, 5, 51, 5, 41, 0 }

local function tools(cmd)
	local cv = GetConVar("kh2sora_debug_tools")
	if cv and cv:GetBool() then return true end
	KH2Sora.Log("debug: ERROR %s refused: kh2sora_debug_tools is 0", cmd)
	return false
end

local function shot(rt, out, ag, f, poly)
	local D = KH2Sora.HudDraw
	local cv = D.mesh.cv
	D.mesh.cv = { GetBool = function() return poly end }
	render.PushRenderTarget(rt)
	render.Clear(40, 60, 40, 255)
	cam.Start2D()
	local ok, err = pcall(D.part, SEQ, ag, f, SIZE / 2 + 0.3, SIZE / 2 + 0.7, UNIT)
	cam.End2D()
	render.CapturePixels()
	for y = 0, SIZE - 1 do
		for x = 0, SIZE - 1 do
			local r, g, b = render.ReadPixel(x, y)
			out[y * SIZE + x] = r * 65536 + g * 256 + b
		end
	end
	render.PopRenderTarget()
	D.mesh.cv = cv
	if not ok then KH2Sora.Log("HUDCMP error %s", tostring(err)) end
end

local function box(p, bg)
	local x0, y0, x1, y1, n = SIZE, SIZE, -1, -1, 0
	for i = 0, SIZE * SIZE - 1 do
		if p[i] ~= bg then
			local x, y = i % SIZE, math.floor(i / SIZE)
			x0, y0, x1, y1, n = math.min(x0, x), math.min(y0, y), math.max(x1, x), math.max(y1, y), n + 1
		end
	end
	return x0, y0, x1, y1, n
end

local function compare(ag, f, a, b)
	local off, most = 0, 0
	for i = 0, SIZE * SIZE - 1 do
		local p, q = a[i], b[i]
		if p ~= q then
			off = off + 1
			for _ = 1, 3 do
				most = math.max(most, math.abs(p % 256 - q % 256))
				p, q = math.floor(p / 256), math.floor(q / 256)
			end
		end
	end
	local ax, ay, aX, aY, n = box(a, a[0])
	local bx, by, bX, bY = box(b, a[0])
	local edge = math.max(math.abs(ax - bx), math.abs(ay - by), math.abs(aX - bX), math.abs(aY - bY))
	KH2Sora.Log("HUDCMP ag=%d f=%d lit=%d off=%d max=%d edge=%d", ag, f, n, off, most, edge)
	return most
end

concommand.Add("kh2sora_dbg_hudcmp", function(_, _, args)
	if not tools("kh2sora_dbg_hudcmp") then return end
	if not (KH2Sora.HudOn() and KH2Sora.HudDraw.mesh.ready()) then KH2Sora.Log("HUDCMP no: the HUD is off or meshes are not used") return end
	local list = #args >= 2 and {} or DEFAULT
	for i = 1, #args do list[i] = math.floor(tonumber(args[i]) or 0) end
	hook.Add("HUDPaint", "kh2sora_hudcmp", function()
		hook.Remove("HUDPaint", "kh2sora_hudcmp")
		local rt = GetRenderTarget("kh2sora_hudcmp", SIZE, SIZE)
		local a, b, worst = {}, {}, 0
		for i = 1, #list - 1, 2 do
			shot(rt, a, list[i], list[i + 1], true)
			shot(rt, b, list[i], list[i + 1], false)
			worst = math.max(worst, compare(list[i], list[i + 1], a, b))
		end
		KH2Sora.Log("HUDCMP done groups=%d worst=%d", math.floor(#list / 2), worst)
	end)
end, nil, "TEST ONLY: the HUD's meshes against single polygons, pixel by pixel (kh2sora: HUDCMP ..)")

local taken = {}
concommand.Add("kh2sora_dbg_hudonly", function(_, _, args)
	local on = tonumber(args[1]) == 1
	if on and not tools("kh2sora_dbg_hudonly") then return end -- 0 = the menu comes back: always
	for _, ev in ipairs({ "HUDPaintBackground", "HUDPaint" }) do
		local fn = (hook.GetTable()[ev] or {}).kh2sora_cmenu
		if on and fn then
			taken[ev] = fn
			hook.Remove(ev, "kh2sora_cmenu")
		elseif not on and taken[ev] then
			hook.Add(ev, "kh2sora_cmenu", taken[ev])
			taken[ev] = nil
		end
	end
	KH2Sora.Log("HUDONLY %d", on and 1 or 0)
end, nil, "TEST ONLY: 1 = the command menu is not drawn (measuring the gauges), 0 = back")

-- kh2sora_dbg_hudbench <name> [seconds]: what the HUD costs, taken in turns a few frames long so that a busy PC weighs on every way alike:
--   mesh = as it is, poly = every polygon by itself, none = no HUD drawing. Per round each way STEP frames, the first SKIP not counted
--   (the graphics card is a frame or two behind). The HUD's clocks stand still in "none".
--   kh2sora: HUDBENCH <name> rounds=<n> mesh=<ms> poly=<ms> none=<ms> | mesh-none=<median> (<quartiles>) poly-none=<median> (<quartiles>)
--     | hooks mesh=<median> (<quartiles>) poly=<median> (<quartiles>) frames=<n> made=<meshes made>
--   "hooks" = the time inside the HUD's own hooks per frame, every frame counted: the number to go by on a busy PC (the frame times swing by
--   more than the HUD costs). Without gmod_mcore_test 1 the draw calls run in there too; the card's own time is only in the frame times.
--   kh2sora: HUDPARTS <name> hud=<ms> cmenu=<ms> ehud=<ms> | lua=<ms> gather=<ms> upload=<ms> (mean <ms>) paint=<ms>: the meshes' way, medians
--     per frame, each moment counted once: gather = polygons worked out and put together (new steps and what changes every frame),
--     upload = new meshes filled, paint = the draw calls, lua = the rest
local STEP, SKIP = 12, 4
local HOOKS = { HUDPaint = { "kh2sora_hud", "kh2sora_cmenu", "kh2sora_ehud" }, HUDPaintBackground = { "kh2sora_cmenu" } }
local WAYS = { "mesh", "poly", "none" }
local bench
local function pick(t, p) return t[math.max(1, math.min(#t, math.floor(p * #t + 0.5)))] end
local function stats(t)
	table.sort(t)
	return pick(t, 0.5), pick(t, 0.25), pick(t, 0.75)
end

local ACC = { "kh2sora_hud", "kh2sora_cmenu", "kh2sora_ehud", "lua", "gather", "upload", "paint" }
-- whose time it is: a stack over the mesh module's calls, the top one gets it
local stack, depth, since, acc = {}, 0, 0, {}
local function turn(push)
	local now = SysTime()
	local k = stack[depth]
	if k then acc[k] = acc[k] + now - since end
	since = now
	if push then depth = depth + 1; stack[depth] = push elseif depth > 0 then depth = depth - 1 end
end
local function around(M, saved)
	for _, k in ipairs({ "begin", "store", "finish", "paint" }) do saved[k] = M[k] end
	function M.begin(...) turn("gather"); return saved.begin(...) end
	function M.store(...)
		turn("upload")
		local e = saved.store(...)
		turn(); turn()
		return e
	end
	function M.finish(...)
		turn("paint"); saved.finish(...)
		turn(); turn()
	end
	function M.paint(x, y, sx, sy, setBlend, e)
		turn("paint"); saved.paint(x, y, sx, sy, setBlend, e)
		turn()
		if not e then turn() end
	end
end
local function frameAcc() depth = 0; for _, k in ipairs(ACC) do acc[k] = 0 end end

local function benchEnd()
	local b = bench
	bench = nil
	for k, fn in pairs(b.saved) do KH2Sora.HudDraw.mesh[k] = fn end
	KH2Sora.HudDraw.mesh.cv = b.cv
	for ev, l in pairs(b.fn) do for name, fn in pairs(l) do hook.Add(ev, name, fn) end end
	hook.Remove("PostRender", "kh2sora_hudbench")
	local m, p = {}, {}
	for i = 1, #b.mesh do m[i], p[i] = b.mesh[i] - b.none[i], b.poly[i] - b.none[i] end
	local md, m1, m3 = stats(m)
	local pd, p1, p3 = stats(p)
	local hm, hm1, hm3 = stats(b.hook.mesh)
	local hp, hp1, hp3 = stats(b.hook.poly)
	KH2Sora.Log("HUDBENCH %s rounds=%d mesh=%.2f poly=%.2f none=%.2f | mesh-none=%.2f (%.2f..%.2f) poly-none=%.2f (%.2f..%.2f) | hooks mesh=%.2f (%.2f..%.2f) poly=%.2f (%.2f..%.2f) frames=%d made=%d",
		b.name, #m, (stats(b.mesh)), (stats(b.poly)), (stats(b.none)), md, m1, m3, pd, p1, p3, hm, hm1, hm3, hp, hp1, hp3, #b.hook.mesh,
		KH2Sora.HudDraw.mesh.made - b.made)
	local up, r = 0, {}
	for _, v in ipairs(b.part.upload) do up = up + v / #b.part.upload end
	for i, k in ipairs(ACC) do r[i] = (stats(b.part[k])) end
	KH2Sora.Log("HUDPARTS %s hud=%.2f cmenu=%.2f ehud=%.2f | lua=%.2f gather=%.2f upload=%.2f (mean %.2f) paint=%.2f", b.name, r[1], r[2], r[3], r[4], r[5], r[6], up, r[7])
end

concommand.Add("kh2sora_dbg_hudbench", function(_, _, args)
	if not tools("kh2sora_dbg_hudbench") then return end
	if bench or not KH2Sora.HudOn() then KH2Sora.Log("HUDBENCH no: one is running or the HUD is off") return end
	local D = KH2Sora.HudDraw
	local b = { name = args[1] or "-", till = SysTime() + math.Clamp(tonumber(args[2]) or 5, 0.5, 60), mesh = {}, poly = {}, none = {}, fn = {}, at = 1, i = 0, sum = 0,
		cv = D.mesh.cv, last = SysTime(), hook = { mesh = {}, poly = {} }, own = 0, made = D.mesh.made, saved = {}, part = {} }
	for _, k in ipairs(ACC) do b.part[k] = {} end
	frameAcc(); around(D.mesh, b.saved)
	bench = b
	D.mesh.cv = { GetBool = function() return WAYS[b.at] == "poly" end }
	for ev, names in pairs(HOOKS) do
		b.fn[ev] = {}
		for _, name in ipairs(names) do
			local fn = (hook.GetTable()[ev] or {})[name]
			if fn then
				b.fn[ev][name] = fn
				hook.Add(ev, name, function(...)
					if WAYS[b.at] == "none" then return end
					local t0 = SysTime()
					turn("lua")
					local r = fn(...)
					turn()
					local ms = SysTime() - t0
					b.own, acc[name] = b.own + ms, acc[name] + ms
					return r
				end)
			end
		end
	end
	hook.Add("PostRender", "kh2sora_hudbench", function()
		local now = SysTime()
		local ms = (now - b.last) * 1000
		b.last, b.i = now, b.i + 1
		if b.i > SKIP then
			b.sum = b.sum + ms
			local h = b.hook[WAYS[b.at]]
			if h then h[#h + 1] = b.own * 1000 end
			if WAYS[b.at] == "mesh" then
				for _, k in ipairs(ACC) do local t = b.part[k]; t[#t + 1] = acc[k] * 1000 end
			end
		end
		b.own = 0
		frameAcc()
		if b.i < STEP then return end
		local t = b[WAYS[b.at]]
		t[#t + 1] = b.sum / (STEP - SKIP)
		b.i, b.sum, b.at = 0, 0, b.at % #WAYS + 1
		if b.at == 1 and now >= b.till then benchEnd() end
	end)
end, nil, "TEST ONLY: <name> [seconds] frame time with meshes / polygons / no HUD in turns (kh2sora: HUDBENCH ..)")

-- kh2sora_dbg_hudview <frames>: a second small view with the HUD in it each frame, as a camera does: nothing may be built twice
--   kh2sora: HUDVIEW frames=<n> screen=<w>x<h> made=<meshes made in the second half> freed=<steps thrown away in it: 0> kept=<steps> quads=<n> objects=<IMesh objects>
--   made is not 0 while a long loop (up to 1001 steps) goes round for the first time
local inView = false
concommand.Add("kh2sora_dbg_hudview", function(_, _, args)
	if not tools("kh2sora_dbg_hudview") then return end
	local n, left = math.Clamp(math.floor(tonumber(args[1]) or 60), 2, 600), 0
	left = n
	local rt, made, freed = GetRenderTarget("kh2sora_hudview", 320, 180), 0, 0
	hook.Add("PreRender", "kh2sora_hudview", function()
		if inView then return end
		if left == math.floor(n / 2) then made, freed = KH2Sora.HudDraw.mesh.made, KH2Sora.HudDraw.mesh.freed end
		inView = true
		render.PushRenderTarget(rt)
		local ok, err = pcall(render.RenderView, { origin = EyePos(), angles = EyeAngles(), x = 0, y = 0, w = 320, h = 180, drawhud = true, drawviewmodel = false })
		render.PopRenderTarget()
		inView = false
		left = left - 1
		if ok and left > 0 then return end
		hook.Remove("PreRender", "kh2sora_hudview")
		if not ok then KH2Sora.Log("HUDVIEW error %s", tostring(err)) end
		local M = KH2Sora.HudDraw.mesh
		local kept, quads, objects = M.kept()
		KH2Sora.Log("HUDVIEW frames=%d screen=%dx%d made=%d freed=%d kept=%d quads=%d objects=%d", n - left, ScrW(), ScrH(), M.made - made, M.freed - freed, kept, quads, objects)
	end)
end, nil, "TEST ONLY: <frames> a second view with the HUD (kh2sora: HUDVIEW ..)")
