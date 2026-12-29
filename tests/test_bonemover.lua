-- cl_bonemover.lua: GMod's own client object "manipulate_bone" (it carries what ManipulateBone* set) goes with the player or boss our code moved the
-- bones of. The engine leaves it behind, one each time such an entity goes (seen in the game: 16 when 16 Soras left, 17 at each full update)
local check = require("lib.check")
local function ok(v, msg) check.eq(v and true or false, true, msg) end
local removedHook, timers, all = nil, {}, {}
_G.IsValid = function(e) return e ~= nil and e.gone ~= true end
_G.NULL = { gone = true }
_G.hook = { Add = function(n, _, f) if n == "EntityRemoved" then removedHook = f end end }
_G.timer = { Simple = function(d, f) check.eq(d, 0, "looked at again in the next tick") timers[#timers + 1] = f end }
local scans = 0
_G.ents = { FindByClass = function(c) scans = scans + 1 local t = {} for _, e in ipairs(all) do if e.class == c and IsValid(e) then t[#t + 1] = e end end return t end }
_G.KH2Sora = {}
local function ent(class, parent, index) -- index: the server's; -1 = only this client's
	local e = { class = class, parent = parent }
	e.EntIndex = function() return index or -1 end
	e.GetParent = function() return e.parent or NULL end
	e.Remove = function() assert(not e.gone, "removed twice") e.gone = true end
	all[#all + 1] = e
	return e
end
local function tick() local t = timers timers = {} for _, f in ipairs(t) do f() end end
-- the engine: the entity goes, its bone object stays without a parent
local function go(e, full) removedHook(e, full) e.gone = true for _, c in ipairs(all) do if c.parent == e then c.parent = nil end end end
dofile("addon/kh2sora/lua/kh2sora/cl_bonemover.lua")

check.run("the bone object goes with its player", function()
local a, b, other = ent("player"), ent("player"), ent("player")
local ma, mb, mo = ent("manipulate_bone", a), ent("manipulate_bone", b), ent("manipulate_bone", other)
local stray = ent("manipulate_bone") -- another addon's, without a parent before
local hat = ent("class C_BaseFlex", a)
KH2Sora.BoneMoved(a) KH2Sora.BoneMoved(a) KH2Sora.BoneMoved(b)

go(a) ok(not ma.gone, "nothing is removed while the engine is at it") tick()
ok(ma.gone, "his bone object goes with him")
ok(not mb.gone and not mo.gone and not stray.gone and not hat.gone, "nobody else's, and only bone objects")

scans = 0 go(other) tick()
ok(not mo.gone, "a player whose bones only another addon moved: not ours, left alone")
check.eq(scans, 0, "and nothing searched for him")

-- a full update names him as removed too. The entity still stands afterwards: his object stays; made anew: the old one goes
removedHook(b, true) tick()
ok(not mb.gone, "he still stands: kept")
go(b, true)
local b2 = ent("player") local mb2 = ent("manipulate_bone", b2) KH2Sora.BoneMoved(b2)
tick()
ok(mb.gone and not mb2.gone, "made anew in a full update: the old object goes, the new one stays")

-- the Inflator and "Edit Bones" set bones on the server: that object has the same class and hangs on the same player, but the server sends it. Taken away
-- on this client alone, the next word about it can cost the connection (review a69e)
local i = ent("player", nil, 7) local mine, theirs = ent("manipulate_bone", i), ent("manipulate_bone", i, 812) KH2Sora.BoneMoved(i)
go(i, true) tick()
ok(mine.gone and not theirs.gone, "the server's object is left alone, ours goes")
local j = ent("player", nil, 8) local late = ent("manipulate_bone", j) KH2Sora.BoneMoved(j)
go(j) late.EntIndex = function() return 812 end tick()
ok(not late.gone, "asked again in the timer")

-- taken away by someone else, or given another parent, before the next tick
removedHook(b2) mb2.gone = true tick()
local c, d = ent("player"), ent("player") local mc = ent("manipulate_bone", c) KH2Sora.BoneMoved(c)
removedHook(c) c.gone = true mc.parent = d tick()
ok(not mc.gone, "it hangs on another entity now: kept")
end)

-- every place that moves bones of an entity the server knows says so; ours that are ClientsideModels the engine clears itself (measured)
local function text(p) local f = assert(io.open("addon/kh2sora/lua/" .. p, "rb")) local s = f:read("*a") f:close() return s end
check.run("every place says so", function()
for _, p in ipairs({ "cl_parts", "cl_boss", "cl_gunpose", "cl_weapons" }) do
	local s = text("kh2sora/" .. p .. ".lua")
	-- in every function (from one unindented line to the next "end") with a ManipulateBone* that sets something, boneMoved stands too
	local n = 0
	for body in s:gmatch("\n([^\n\t][^\n]*%b()[^\n]*\n.-)\nend") do
		for line in body:gmatch("[^\n]+") do
			local set = line:match(":ManipulateBone%a+%((.+)%)")
			if set and not line:find("angle_zero", 1, true) and not line:find("vector_origin", 1, true) and not line:find(", ONE)", 1, true) then
				n = n + 1
				ok(body:find("[bB]oneMoved%("), p .. ": " .. line:match("^%s*(.-)%s*$") .. " without boneMoved")
			end
		end
	end
	ok(n > 0, p .. ": its places are found")
	ok(s:find("local boneMoved = KH2Sora.BoneMoved", 1, true), p .. ": boneMoved")
end
-- (cl_bodyshadow.lua: on a ClientsideModel of its own alone)
for f in io.popen('dir /b "addon\\kh2sora\\lua\\kh2sora\\*.lua"'):lines() do
	if f ~= "cl_bodyshadow.lua" and text("kh2sora/" .. f):find(":ManipulateBone%a+%(") then ok(({ ["cl_parts.lua"] = 1, ["cl_boss.lua"] = 1, ["cl_gunpose.lua"] = 1, ["cl_weapons.lua"] = 1 })[f], f .. " moves bones: into this list") end
end
-- setting a bone back to 1 makes the object as well (seen in the game: 7 of 15 Soras this client never drew): only where one was set
ok(text("kh2sora/cl_parts.lua"):find("if t[1] == ply and t.on ~= nil then ply:ManipulateBoneScale(t[2], ONE) end", 1, true), "cl_parts: only a bone that was set goes back")
local init = text("autorun/kh2sora_init.lua")
ok(init:find('AddCSLuaFile("kh2sora/cl_bonemover.lua")', 1, true), "sent to the clients")
local at = assert(init:find('include("kh2sora/cl_bonemover.lua")', 1, true), "loaded")
for _, p in ipairs({ "cl_parts", "cl_boss", "cl_gunpose", "cl_weapons" }) do ok(at < init:find('include("kh2sora/' .. p .. '.lua")', 1, true), "before " .. p) end
end)
