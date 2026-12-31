-- Data Xigbar's three later lanes, each alone (four members plan, stage 3): what the other two would give it. Numbers of our own, no KH2 data. The interface: head of core/boss_xigbar.lua
--   X.fight(n) -> f, st         a fight's record as his server hooks get it (f.ent, f.run.fight, f.ring, f.ply[1 .. n] with nw2 = what they were told), st = Link.state
--   X.hooks(path, f[, include]) -> hooks      one of the server halves under it: X.hooks("sv_xigbar_room", f). GMod's globals are there only while it runs (X.with)
--   X.frame(hooks, f, events)   one KH2 frame: its events, then the frame hook; f.t = its server time
--   X.room() -> gen table       gen/arena_xigbar.lua in small: shapes 0 (plain) and 1 (a hole in the middle), with walls and places for eight
--   X.scope(st, who, g) -> bool     for the view: the scope as the script leads it, g = KH2 frames since it began: aim, Break from 180 to 225, a hit; after 400 it is
--       over (false) and its last picture begins, as in his script (L10733), which the server half takes away
local Link = require("kh2sora.core.xigbar_link")
local Ring, BossFight = require("kh2sora.core.ring"), require("kh2sora.core.bossfight")
local X = {}

local G = { hook = { Add = function() end, Remove = function() end }, Vector = function(x, y, z) return { x = x, y = y, z = z } end, IsValid = function(p) return p ~= nil and not p.gone end,
	include = function(p) return require((p:gsub("%.lua$", ""):gsub("/", "."))) end }
function X.with(fn, ...)
	local was = {}
	for k, v in pairs(G) do was[k] = rawget(_G, k) or false; rawset(_G, k, v) end
	local r = { pcall(fn, ...) }
	for k in pairs(G) do rawset(_G, k, was[k] or nil) end
	assert(r[1], r[2])
	return r[2]
end

function X.fight(n)
	local ids, ply = {}, {}
	for i = 1, n do
		ids[i] = i
		ply[i] = { nw2 = {}, sent = 0 }
		for _, k in ipairs({ "String", "Vector", "Float", "Bool", "Int", "Entity" }) do ply[i]["SetNW2" .. k] = function(p, a, v) p.nw2[a] = v; p.sent = p.sent + (k == "String" and 1 or 0) end end
	end
	local fight = { ids = ids, now = 0, out = {}, open = true }
	fight.f = setmetatable({}, { __index = function(_, id) return ids[id] and { in_fight = not fight.out[id], handle = 0 } or nil end })
	fight.pos = function(id) return id, 0, 0 end
	local f = { t = 100, name = "xigbar", ent = {}, ring = { x = 0, y = 0, z = 0, r = 700 }, ply = ply, run = { fight = fight, boss = { act = "scope_start", handle = 0, acts = {} }, log = function() end } }
	return f, Link.state(fight)
end
function X.hooks(path, f)
	local M = { Ring = Ring, BossFight = setmetatable({ is_in = function(fight, id) return BossFight.is_in(fight, id) == true end }, { __index = BossFight }) }
	local D = { debug = function() return true end, log = function(...) f.log = (f.log or "") .. string.format(...) .. "\n" end }
	return X.with(function() return assert(loadfile("addon/kh2sora/lua/kh2sora/" .. path .. ".lua"))()(M, D) end)
end
function X.frame(hooks, f, events)
	local fight = f.run.fight
	fight.now, f.t = fight.now + 1, f.t + 1 / 60
	X.with(function()
		for _, e in ipairs(events or {}) do if hooks.event then hooks.event(f, e, f.t) end end
		if hooks.frame then hooks.frame(f, f.t) end
	end)
end

function X.room()
	local function box(x, z) return { x, z, -x, z, -x, -z, x, -z } end
	local function party(z) local t = {}; for i = 1, 8 do t[i] = { math.floor(i / 2) * (i % 2 == 0 and -120 or 120), 0, z } end return t end -- (Sora's own place first, as the builder has it)
	local function shape(n, line, holes, z) return { n = n, line = line, holes = holes, high = 1000, rock = {}, layers = {}, sora = { 0, 0, z }, boss = { 0, 200, -z }, party = party(z) } end
	return { v = 1, xigbar = { r = 1500, back = { 0, 0, 0 }, source = "pc", layers = {}, rock = {}, scope = { rifle = { 0, 0, 550 }, ledge = { 0, 800, 1900 } },
		shapes = { shape(0, box(1400, 700), {}, -150), shape(1, box(800, 800), { box(200, 200) }, 500) } } }
end

function X.scope(st, who, g)
	if g > 400 then
		local p = st.pics[1]
		if st.scope and p then p.seq, p.t = 3, g end
		st.scope = nil
		return false
	end
	if not st.scope then
		st.scope = { who = who, t0 = g, height = 200, closeup = 150, zoom = 0, at = { x = 0, y = -100, z = 0 } }
		st.pics = { { seq = 0, t = g, x = 0, y = 0, who = who } }
	end
	local s, p = st.scope, st.pics[1]
	s.at.x, s.at.z = 60 * math.sin(g / 40), 40 * math.cos(g / 40)
	s.zoom = g < 180 and 0.4 or g < 240 and 1 or 0.2
	local seq = g < 180 and 0 or g < 225 and 2 or 1
	if p.seq ~= seq then p.seq, p.t = seq, g end
	p.x = math.floor(g / 60)
	return true
end
return X
