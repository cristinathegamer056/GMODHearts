-- entities/kh2sora_driveorb.lua (server half) and cl_orbs.lua under small GMod stubs: KH2's flight in a room with a floor and a wall, one taker who is paid
-- at once, the same for every tick rate; on the client the look, the fallback, the flight into him, the sounds and the glow.
local check = require("lib.check")
local VM = {} VM.__index = VM
local ffi = require("ffi")
local cell = ffi.new("float[1]")
local function f32(v) cell[0] = v; return tonumber(cell[0]) end
local function V(x, y, z) return setmetatable({ x = f32(x or 0), y = f32(y or 0), z = f32(z or 0) }, VM) end -- (GMod's hold 32-bit numbers)
VM.__add = function(a, b) return V(a.x + b.x, a.y + b.y, a.z + b.z) end
VM.__sub = function(a, b) return V(a.x - b.x, a.y - b.y, a.z - b.z) end
VM.__mul = function(a, b) if type(a) == "number" then a, b = b, a end return V(a.x * b, a.y * b, a.z * b) end
function VM:Dot(o) return self.x * o.x + self.y * o.y + self.z * o.z end
function VM:LengthSqr() return self:Dot(self) end
function VM:DistToSqr(o) return (self - o):LengthSqr() end

local now, tick, dt = 100, 0, 1 / 66
local WALL = 40 -- u, a wall at x = 40; the floor is z = 0
local traces = 0
local function trace(t)
	traces = traces + 1
	local a, b = t.start, t.endpos
	local best, n = 1, nil
	if b.z < 0 and a.z > 0 then best, n = a.z / (a.z - b.z), V(0, 0, 1) end
	if b.x > WALL and a.x < WALL then
		local f = (WALL - a.x) / (b.x - a.x)
		if f < best then best, n = f, V(-1, 0, 0) end
	end
	return { Hit = n ~= nil, StartSolid = a.z < 0, Fraction = best, HitPos = a + (b - a) * best, HitNormal = n or V() }
end
local cv = { kh2sora_feature_drive = 1, kh2sora_debug_tools = 0 }
local players, taken, expired = {}, {}, 0
local hooks = {}
_G.Vector, _G.IsValid = V, function(e) return type(e) == "table" and e.valid ~= false end
_G.CurTime = function() return now end
_G.util = { TraceLine = trace }
_G.engine = { TickInterval = function() return dt end, TickCount = function() return tick end }
_G.player = { GetAll = function() return players end }
_G.GetConVar = function(n) return { GetBool = function() return (cv[n] or 0) ~= 0 end } end
_G.AddCSLuaFile = function() end
_G.hook = { Add = function(ev, n, fn) hooks[ev .. "/" .. n] = fn end }
_G.include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end
_G.KH2Sora = {
	Log = function() end, IsSora = function(p) return p.sora end,
	OrbTake = function(p, big) taken[#taken + 1] = { p, big } end, OrbExpired = function(n) expired = expired + n end,
}
local function nw(e) -- NetworkVars as plain values
	for _, k in ipairs({ "Big", "Taker", "TookAt", "Ends", "Landed", "From", "Speed", "Start", "Step", "Lies" }) do
		e["Get" .. k] = function(s) return s["_" .. k] end
		e["Set" .. k] = function(s, v) s["_" .. k] = v end
	end
	e._Big, e._TookAt, e._Ends, e._Landed, e._From, e._Speed, e._Start, e._Step, e._Lies = false, 0, 0, 0, V(), V(), 0, 0, false
	return e
end
local function load(client)
	_G.CLIENT, _G.SERVER, _G.ENT = client, not client, {}
	_G.Material, _G.Color = function() end, function(r) return { r = r } end
	dofile("addon/kh2sora/lua/entities/kh2sora_driveorb.lua")
	return _G.ENT
end
local id, Client = 0, nil
local function spawn(class, pos, big)
	id = id + 1
	local e = nw(setmetatable({ valid = true, kh2sora_drop = true, id = id }, { __index = class }))
	e.GetPos = function(s) return s.pos end
	e.SetPos = function(s, p) s.pos = p end
	e.EntIndex = function(s) return s.id end
	e.IsDormant = function() return false end
	e.Remove = function(s) s.valid = false end
	for _, k in ipairs({ "SetModel", "SetMoveType", "SetSolid", "SetCollisionGroup", "DrawShadow", "NextThink", "SetRenderBounds" }) do e[k] = function() end end
	e.pos, e._Big = pos, big or false
	if class == Client then e._From, e._Start, e._Lies = pos, now, true end
	e:Initialize()
	return e
end
local function sora(x, y, form) return { sora = true, valid = true, form = form or 0, Alive = function(s) return not s.dead end, GetPos = function() return V(x, y, 0) end, GetKS_form = function(s) return s.form end } end
local Server = load(false)
local function dofile_client()
	_G.CLIENT = true
	dofile("addon/kh2sora/lua/kh2sora/cl_orbs.lua")
	_G.CLIENT = false
end
local function run(e, s)
	for _ = 1, math.floor(s / dt + 0.5) do
		if not e.valid then return end
		tick, now = tick + 1, now + dt
		e:Think()
	end
end

check.run("thrown up, down again, at rest on the floor, gone after 15 s", function()
	players = {}
	for _, r in ipairs({ 1 / 66, 1 / 33, 1 / 100 }) do
		dt, expired = r, 0
		math.randomseed(5)
		local e = spawn(Server, V(0, 0, 40))
		local top = 0
		for _ = 1, math.floor(1 / dt) do run(e, dt); top = math.max(top, e.orb.y / 2.54) end
		check.eq(top > 40 + 105 / 2.54 / 2 and top < 40 + 270 / 2.54, true, "thrown up to " .. top)
		run(e, 5)
		check.eq(e.orb.state, "rest"); check.eq(math.abs(e.pos.z) < 0.2, true, "on the floor " .. e.pos.z)
		check.eq(e.pos.x < WALL, true); check.eq(e._Landed, 2)
		run(e, 8.8); check.eq(e.valid, true, "14.8 s")
		run(e, 0.3); check.eq(e.valid, false, "15 s"); check.eq(expired, 1)
	end
	dt = 1 / 66
end)

check.run("its floor is another one now (Twilight Town's other day): lifted, told at a step of its own, and it falls again; one on its way to a Sora flies on", function()
	players = {}
	math.randomseed(5)
	local e = spawn(Server, V(0, 0, 40))
	run(e, 6); check.eq(e.orb.state, "rest")
	local step = e._Step
	e:Shift(V(0, 0, 36)); e:Loose()
	check.eq(e.orb.state, "fall"); check.near(e:Where().z, 36, 0.3)
	run(e, 0.05)
	check.eq(e._Step > step, true, "a client hears of it"); check.eq(e._Lies, false); check.eq(e._From.z > 30, true, e._From.z)
	run(e, 3); check.eq(e.orb.state, "rest"); check.eq(e._Lies, true); check.eq(math.abs(e:Where().z) < 0.3, true)
	local turns = e.orb.turns
	e:Take(sora(0, 0)); e:Loose(); check.eq(e.orb.state, "rest"); check.eq(e.orb.turns, turns)
	taken = {}
end)

check.run("a wall sends it back", function()
	local e = spawn(Server, V(39, 0, 100))
	e.orb.vx, e.orb.vz, e.orb.vy = 20, 0, 0
	run(e, 0.1)
	check.eq(e.orb.vx < 0, true); check.eq(e.orb.x / 2.54 < WALL, true)
end)

-- 256 at once (KH2's own limit): what they ask of the server and the net
check.run("a full list: few traces, little to send, KH2's way all the same", function()
	players = {}
	math.randomseed(3)
	local all, sent, worst, far = {}, 0, 0, 0
	for i = 1, 256 do
		local e = spawn(Server, V(0, 0, 40))
		for _, k in ipairs({ "SetPos", "SetFrom" }) do
			local set = e[k]
			e[k] = function(s, v) if k == "SetPos" then sent = sent + 1 end return set(s, v) end
		end
		local o, twin = e.orb, {}
		for k, v in pairs(o) do twin[k] = v end
		all[i], e.twin = e, twin -- the same orb, asking at every step
	end
	local Orbs, before = require("kh2sora.core.orbs"), traces
	local falling, first = 0, 0
	for _ = 1, 60 * 6 do
		local t0 = traces
		for _, e in ipairs(all) do if e.orb.state == "fall" then falling = falling + 1 end; run(e, dt) end
		if all[1].orb.left >= 899 then first = math.max(first, traces - t0) else worst = math.max(worst, traces - t0) end
		tick = tick + 1
	end
	local asked = traces - before
	for _, e in ipairs(all) do
		check.eq(e.orb.state, "rest")
		local n = 900 - e.orb.left
		for _ = 1, n do Orbs.step(e.twin, function(...) return e:Sweep(...) end) end
		far = math.max(far, math.abs(e.twin.x - e.orb.x), math.abs(e.twin.y - e.orb.y), math.abs(e.twin.z - e.orb.z))
	end
	check.eq(far < 1, true, "cm beside the way with a trace every step: " .. far)
	check.eq(first <= 256, true, "the throw itself: " .. first)
	check.eq(worst <= 160, true, "traces in the worst tick after that: " .. worst)
	check.eq(sent / 256 < 16, true, "places sent an orb: " .. sent / 256 .. " (one every tick would be " .. falling / 256 .. ")")
	print(("INFO 256 orbs: %d traces in the worst tick, %.1f an orb in all, %.1f places sent an orb (%.0f ticks in the air)"):format(worst, asked / 256, sent / 256, falling / 256))
end)

-- a time goes over the net (and comes from CurTime) as a 32-bit number: after 7 days in steps of 1/16 s
check.run("a client flies it from what is sent, a tenth of a second behind: any tick, a server that has run for a week", function()
	players = {}
	local keep, tickrate, clock = now, dt, _G.CurTime
	_G.CurTime = function() return f32(now) end
	KH2Sora.OrbAdd = nil
	Client = load(true); _G.CLIENT, _G.SERVER = false, true
	dofile_client()
	local O = require("kh2sora.core.orbs")
	local step = O.step
	for _, begun in ipairs({ 100, 200000, 600000 }) do
		for _, rate in ipairs({ 16, 33, 66, 100 }) do
			dt = 1 / rate
			dofile_client() -- (it asks for the tick)
			math.randomseed(4)
			local worst, low, told = 0, 0, 0
			for _ = 1, 20 do
				now = begun + math.random()
				local s, c = spawn(Server, V(10, 5, 60)), spawn(Client, V())
				local steps = { [0] = { s.orb.x, s.orb.y, s.orb.z } }
				O.step = function(o, w)
					local r = step(o, w)
					if o == s.orb then steps[#steps + 1] = { o.x, o.y, o.z } end
					return r
				end
				local last
				for i = 0, math.floor(6 * rate) do
					if i > 0 then run(s, dt) end
					for _, k in ipairs({ "From", "Speed", "Start", "Step", "Lies", "Landed", "Ends" }) do
						local v = s["_" .. k]
						c["_" .. k] = type(v) == "number" and f32(v) or v
					end
					if s._Step ~= last then last, told = s._Step, told + 1 end
					c:Think()
					for f = 0, 2 do -- three pictures a tick
						local at = f32(now + f * dt / 3)
						local j = (at - math.max(0.1, 2.5 * dt) - c._Start) * 60 -- KH2's step it should show
						local p, q = steps[math.floor(j)], steps[math.floor(j) + 1]
						if p and q then
							local u, me = j % 1, KH2Sora.OrbPlace(c, at)
							local x, y, z = me.x * 2.54, me.z * 2.54 - 14.4, me.y * 2.54
							worst = math.max(worst, math.abs(x - p[1] - (q[1] - p[1]) * u), math.abs(y - p[2] - (q[2] - p[2]) * u), math.abs(z - p[3] - (q[3] - p[3]) * u))
							low = math.min(low, y)
						end
					end
				end
				check.eq(s.orb.state, "rest")
				check.eq(math.abs(KH2Sora.OrbPlace(c, now).x * 2.54 - s.orb.x) < 0.01, true, "at rest on the very spot")
				s.valid, c.valid = false, false
			end
			local what = (" cm, %d ticks, clock %d s"):format(rate, begun)
			check.eq(worst < 0.1, true, "beside KH2's own steps by " .. worst .. what)
			check.eq(low > -0.2, true, "never in the floor: " .. low .. what)
			check.eq(told / 20 < 16, true, "told " .. told / 20 .. " times")
		end
	end
	O.step, _G.CurTime = step, clock
	KH2Sora.OrbLook, KH2Sora.OrbPlace = nil, nil
	load(false)
	now, dt = keep + 100, tickrate
end)

check.run("in something solid it stays and can be taken", function()
	local e = spawn(Server, V(0, 0, -10))
	run(e, 1); check.eq(e.orb.state, "rest")
end)

check.run("one taker, paid once and at once; it is gone after its flight", function()
	taken = {}
	local a, b = sora(30, 0), sora(-20, 0)
	players = { a, b }
	local e = spawn(Server, V(0, 0, 5), true)
	run(e, 0.2)
	check.eq(#taken, 0, "not on its way up")
	run(e, 3)
	check.eq(#taken, 1); check.eq(taken[1][2], true); check.eq(e._Taker == a or e._Taker == b, true)
	check.eq(e.valid, false)
	local f = spawn(Server, V(0, 0, 5))
	f.orb.vx, f.orb.vz = 0, 0
	local n = #taken
	while #taken == n do run(f, dt) end
	local at = now
	check.eq(taken[2][1], b, "the nearest")
	while f.valid do run(f, dt) end
	check.eq(now - at >= 40 / 60 and now - at < 1.2, true, "gone " .. (now - at) .. " s after")
	check.eq(#taken, 2)
end)

check.run("nobody in reach, a dead one, no Sora: it lies there", function()
	taken = {}
	local dead, far, other = sora(0, 0), sora(200, 0), sora(0, 0)
	dead.dead, other.sora = true, false
	players = { dead, far, other }
	local e = spawn(Server, V(0, 0, 5))
	run(e, 5); check.eq(#taken, 0)
	players = { sora(0, 0) }
	run(e, 0.1); check.eq(#taken, 1)
end)

check.run("feature off: gone, also in its flight", function()
	players = {}
	local e = spawn(Server, V(0, 0, 5))
	cv.kh2sora_feature_drive = 0
	run(e, dt); check.eq(e.valid, false)
	cv.kh2sora_feature_drive = 1
end)

check.run("made by anything else: removed", function()
	local e = setmetatable({ valid = true, Remove = function(s) s.valid = false end }, { __index = Server })
	e:Initialize(); check.eq(e.valid, false)
end)

-- ---------------------------------------------------------------- the client
Client = load(true)
local sounds, glows, drawn, look = {}, {}, nil, nil
KH2Sora.Sound = { play_effect = function(pos, elem) sounds[#sounds + 1] = elem end }
KH2Sora.FX = { elem = function(n) return n == "orb" and look or nil end, body = function(ply, elem, up) glows[#glows + 1] = { ply, elem, up } end, draw = function(l) drawn = l end }
_G.EyePos, _G.EyeAngles = function() return V(-100, 0, 0) end, function() return { Forward = function() return V(1, 0, 0) end } end
dofile("addon/kh2sora/lua/kh2sora/cl_orbs.lua")
local frames = {}
for i = 1, 48 do frames[i] = { batches = {} } end
local LOOK = { frames = frames, small = 0.9, big = 1.7, half = true }
local function draw() drawn = nil; KH2Sora.DrawOrbs(); return drawn end

check.run("client: KH2's look, all in one go, the farthest first", function()
	look = LOOK
	local a, b = spawn(Client, V(10, 0, 0)), spawn(Client, V(50, 0, 0), true)
	local behind, away = spawn(Client, V(-300, 0, 0)), spawn(Client, V(0, 0, 0))
	away.IsDormant = function() return true end
	for _, e in ipairs({ a, b, behind, away }) do e._Ends = now + 10; e:Think() end
	local l = draw()
	check.eq(#l, 2)
	local real, pic = _G.FrameNumber, 5 _G.FrameNumber = function() return pic end
	check.eq(#KH2Sora.FxGives.orbs(), 2, "in a new boss's list (D-BOSS-570)") check.eq(KH2Sora.FxGives.orbs(), nil) check.eq(draw(), nil, "not again in that picture")
	pic = 6 l = draw() check.eq(#l, 2) _G.FrameNumber = real
	check.eq(l[1].pos.x, 50); check.eq(l[1].scale, 1.7); check.eq(l[2].scale, 0.9)
	check.eq(math.abs(l[1].pos.z - 27.2 / 2.54) < 0.01, true, "its middle is over the floor"); check.eq(l[1].inst.e, LOOK)
	check.eq(l[1].frame_data, frames[l[1].frame + 1]); check.eq(l[1].alpha, 1)
	a._Ends = now + 6 / 60; l = draw(); check.eq(math.abs(l[2].alpha - 0.5) < 1e-6, true, "it fades")
	a._Ends = now - 0.01; check.eq(#draw(), 1)
	b.valid = false; a.valid = false; check.eq(draw(), nil)
	behind.valid, away.valid = false, false; draw()
end)

check.run("client: a build without them: the old glow, no error", function()
	look = nil
	local e = spawn(Client, V(10, 0, 0)); e._Ends = now + 10
	check.eq(draw(), nil)
	local sprites = 0
	_G.render = { SetMaterial = function() end, DrawSprite = function() sprites = sprites + 1 end }
	e:Draw(); check.eq(sprites, 2)
	look = LOOK; e:Draw(); check.eq(sprites, 2, "not both")
	e.valid = false
end)

check.run("client: landing sounds, not those from before it was seen", function()
	sounds = {}
	local e = spawn(Client, V()); e._Landed = 1; e._Ends = now + 10
	e:Think(); check.eq(#sounds, 0)
	now = now + 0.05; e._Landed, e._Step = 2, 3; e:Think(); check.eq(#sounds, 0, "not before it is seen there")
	now = now + 0.11; e:Think(); e:Think(); check.eq(table.concat(sounds, ","), "orb_land")
	-- a turn that comes late (it was out of view, or the net stood still): no old sound
	now = now + 2; e._Landed, e._Step = 3, 40; e:Think(); check.eq(#sounds, 1, "1.4 s old")
	e.valid = false
end)

check.run("client: taken: sound, glow, and it flies into him wherever he goes", function()
	sounds, glows = {}, {}
	local x = 0
	local p = sora(0, 0); p.GetPos = function() return V(x, 0, 0) end
	local e = spawn(Client, V(40, 0, 0), true); e._Ends = now + 10; e:Think()
	e._Taker, e._TookAt = p, now
	e:Think(); e:Think()
	check.eq(table.concat(sounds, ","), "orb_get"); check.eq(#glows, 1)
	check.eq(glows[1][2], "orbglow_big"); check.eq(math.abs(glows[1][3] - 85 / 2.54) < 1e-6, true)
	local pos, alpha = KH2Sora.OrbPlace(e, now)
	check.eq(math.abs(pos.x - 40) < 1e-3 and math.abs(pos.z - 27.2 / 2.54) < 1e-3, true, "it starts where it was"); check.eq(alpha, 1)
	x = 500
	pos, alpha = KH2Sora.OrbPlace(e, now + 39.9 / 60)
	check.eq((pos - V(500, 0, 85 / 2.54)):LengthSqr() < 1, true, "in him, 500 u farther"); check.eq(alpha < 0.01, true)
	check.eq(KH2Sora.OrbPlace(e, now + 41 / 60), nil)
	p.dead = true; check.eq(KH2Sora.OrbPlace(e, now), nil, "he fell")
	hooks["Think/kh2sora_orbs"](); check.eq(#glows, 1)
	e.valid = false
	-- one that was taken before it came into view: nothing
	local f = spawn(Client, V()); f._Taker, f._TookAt = sora(0, 0), now - 3
	sounds = {}; f:Think(); check.eq(#sounds, 0); check.eq(KH2Sora.OrbPlace(f, now), nil)
	f.valid = false
end)
