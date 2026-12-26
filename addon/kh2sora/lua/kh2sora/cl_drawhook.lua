-- Our drawing of Sora holds when another addon's hook stops the ones behind it (core/drawhook.lua says how and why).
-- Other addons' hooks are not touched until ours were left out: a Sora's body was drawn (PostPlayerDraw) with one of our PrePlayerDraw hooks missing. Then
-- the others of the two events get the guard, looked at again before each picture (an addon may add its hook anew).
-- Both events can be stopped at once, then nothing of ours runs: so also when the local Sora should be on the screen for LOST seconds and ours do not run.
-- Somebody who hides him on purpose looks the same: the guards are then only a TRIAL, and taken off again if no hook was at fault.
-- kh2sora_draw_guard 0 (own page, Effects) = never, and all hooks as their addons made them.
-- Loaded after the files with those hooks. Logs, once each: "kh2sora: DRAWHOOK ours left out: <names>", "kh2sora: DRAWHOOK <event> <name> (<file>)
-- answer=<value>", ".. error" (each new error once, and in red)
if not CLIENT then return end
local DrawHook = include("kh2sora/core/drawhook.lua")
assert(DrawHook, "kh2sora: core/drawhook.lua did not load")

local cv = CreateClientConVar("kh2sora_draw_guard", "1", true, false, "1 = another addon cannot keep Sora's Drive Forms from being drawn", 0, 1)
local OURS = DrawHook.OURS
local done = setmetatable({}, { __mode = "k" }) -- the guards in place
local memos = {} -- event -> name -> what was said about it
local placed = {} -- event -> name -> { guard, the addon's own, ULib's place }
for _, e in ipairs(DrawHook.EVENTS) do memos[e[1]], placed[e[1]] = {}, {} end
local on, guilty = false, false -- the guards are up; a hook of another addon was at fault
local trial, again, lost = nil, 0, nil

local function skip(name)
	if type(name) == "string" then return name:sub(1, 7) == "kh2sora" end
	return not IsValid(name) -- hook.Call throws it out itself
end
local function source(f)
	local i = debug and debug.getinfo and debug.getinfo(f, "S")
	return i and i.short_src or "?"
end
-- ULib's hooks have a place in line (-2 .. 2), lost with a plain hook.Add
local function place(ev, name)
	local t = hook.GetULibTable and hook.GetULibTable()[ev]
	for p = -2, 2 do if t and t[p] and t[p][name] then return p end end
end

local function wrong() guilty = true end
local makers = {}
for _, e in ipairs(DrawHook.EVENTS) do
	local ev, hides = e[1], e.hides
	makers[ev] = function(name, f)
		local memo = memos[ev][name] or {}
		memos[ev][name] = memo
		local g = DrawHook.guard(f, memo, function(kind, a)
			if kind == "error" then ErrorNoHalt(a .. "\n") end -- as GMod would have shown it
			if kind == "answer" or not memo.logged then
				KH2Sora.Log("DRAWHOOK %s %s (%s) %s", ev, tostring(name), source(f), kind == "error" and "error" or "answer=" .. tostring(a))
			end
			memo.logged = memo.logged or kind == "error"
		end, hides, wrong)
		local p = place(ev, name)
		placed[ev][name] = { g, f, p }
		hook.Add(ev, name, g, p)
		return g
	end
end
local function scan()
	local t = hook.GetTable()
	for _, e in ipairs(DrawHook.EVENTS) do DrawHook.wrap(t[e[1]], skip, done, makers[e[1]]) end
end
local function release()
	on, trial = false, nil
	local t = hook.GetTable()
	for ev, list in pairs(placed) do
		for name, h in pairs(list) do
			if t[ev] and t[ev][name] == h[1] and not skip(name) then hook.Add(ev, name, h[2], h[3]) end
			list[name] = nil
		end
	end
	for f in pairs(done) do done[f] = nil end
end

-- Each draw of the body has a PrePlayerDraw with all of ours before it: so none of ours may have run less often in a picture than the body was drawn.
-- Counted, not paired: what hangs on a player calls both hooks again from inside his PostPlayerDraw (not counted for our own parts: KH2Sora.PartsOf)
local players = setmetatable({}, { __mode = "k" })
local function record(ply)
	local r = players[ply]
	if not r then
		r = { frame = -1, drawn = 0, open = 0, post = 0, was = {}, missed = 0 }
		players[ply] = r
	end
	local fn = FrameNumber()
	if r.frame == fn then return r end
	local w = r.was
	w.frame, w.pre, w.open, w.post, w.took = r.frame, r.kh2sora_parts or 0, r.open, r.post, r.took
	if r.bad then
		r.missed = r.missed + 1
		if r.missed == DrawHook.GIVE_UP then
			KH2Sora.TellOnce("drawhook", guilty and DrawHook.CHAT.stopped or DrawHook.CHAT.unknown)
		end
	elseif r.drawn > 0 then
		r.missed = 0
	end
	r.frame, r.bad, r.drawn, r.open, r.post, r.took = fn, false, 0, 0, 0, false
	for i = 1, #OURS do r[OURS[i]] = 0 end
	return r
end

local have, broke = {}, {}
local function own(name, ok, a)
	if ok then return a end
	local s = tostring(a)
	if not broke[s] then -- a mistake of ours: shown once, and the hooks behind it still run
		broke[s] = true
		ErrorNoHalt("kh2sora: " .. name .. ": " .. s .. "\n")
	end
end
for _, name in ipairs(OURS) do
	local f = (hook.GetTable().PrePlayerDraw or {})[name]
	if f then
		have[#have + 1] = name
		local parts = name == "kh2sora_parts"
		hook.Add("PrePlayerDraw", name, function(ply, flags)
			if KH2Sora.PartsOf == ply then return end -- (cl_parts.lua: the engine asks again for each part that hangs on him)
			local r = record(ply)
			r[name] = r[name] + 1
			local a = own(name, pcall(f, ply, flags))
			if a == true then r.took = true end -- drawn by one of ours (the form, the stand-in) or on the glass later
			if parts and a ~= true then r.open = r.open + 1 end
			return a
		end)
	end
end
local after = (hook.GetTable().PostPlayerDraw or {}).kh2sora_parts
if after then
	hook.Add("PostPlayerDraw", "kh2sora_parts", function(ply, flags)
		if KH2Sora.PartsOf == ply then return end -- (cl_parts.lua: the engine asks again for each part that hangs on him)
		local r = record(ply)
		r.post = r.post + 1
		after(ply, flags)
	end)
end

local saidLeft = false
hook.Add("PostPlayerDraw", "kh2sora_drawhook", function(ply)
	if KH2Sora.PartsOf == ply then return end -- (cl_parts.lua: the engine asks again for each part that hangs on him)
	if not cv:GetBool() or not KH2Sora.IsSora(ply) then return end
	local r = record(ply)
	r.drawn = r.drawn + 1
	local left = nil
	for i = 1, #have do
		if r[have[i]] < r.drawn then left = have[i] break end
	end
	if not left then return end
	r.bad = true
	if not saidLeft then
		saidLeft = true
		KH2Sora.Log("DRAWHOOK ours left out: %s and maybe more", left)
	end
	on, trial = true, nil
	scan()
end)

hook.Add("PreRender", "kh2sora_drawhook", function() if on then scan() end end)

-- the local Sora should be on the screen: third person, no scene's camera, in the picture
local function shown(me)
	return KH2Sora.IsSora(me) and me:Alive() and not me:GetNoDraw() and me:ShouldDrawLocalPlayer()
		and not (KH2Sora.BossIntroHolds and KH2Sora.BossIntroHolds()) and me:WorldSpaceCenter():ToScreen().visible
end
hook.Add("PostDrawTranslucentRenderables", "kh2sora_drawhook", function(depth, sky, sky3d)
	if depth or sky or sky3d or on and not trial or not cv:GetBool() or render.GetRenderTarget() then return end
	local t, me = RealTime(), LocalPlayer()
	if trial then
		if guilty then trial = nil return end -- found: the guards stay
		if t >= trial then
			release()
			again, lost = t + DrawHook.AGAIN, nil
		end
		return
	end
	if t < again then return end
	if not IsValid(me) then return end
	local r = record(me)
	local w = r.was -- the picture before: this one may not be done with him (the glass draws the fighters late)
	local ran = w.frame == r.frame - 1 and (w.took or w.pre > 0 and (w.open == 0 or w.post > 0))
	if ran or not shown(me) then lost = nil return end
	lost = lost or t
	if t - lost < DrawHook.LOST then return end
	guilty, on, trial, lost = false, true, t + DrawHook.TRIAL, nil
	scan()
end)

cvars.AddChangeCallback("kh2sora_draw_guard", function()
	lost, again = nil, 0
	if not cv:GetBool() then release() end
end, "kh2sora_drawhook")
