-- sv_boss.lua with the real sv_ring.lua: Sephiroth's room in the fight (Sephiroth plan Task 6). Made-up edge and script, no KH2 data.
setfenv(1, require("lib.svboss_stub"))
local U = require("kh2sora.core.units").khcm_to_u
local BdxVM = require("kh2sora.core.bdxvm")
local A = require("lib.bdxasm")
-- his script writes KH2's own places into its work memory, as the real one does, then waits
local bytes = A.asm({ "init", { "pop.wp", 4 }, { "push.wp", 0 }, { "push", 1 }, { "push", 0 }, { "syscall", 2, 9 }, { "ret" }, "main", { "halt" }, { "b", "main" } }, { triggers = { [0] = "init", [1] = "main" }, work = 64 })
local hp, lv = {}, {}
for i = 1, 32 do hp[i] = 1000 end
for l = 1, 99 do lv[l] = { 100, 30, 10, 0, 0, 0 } end
local edge = {} for k = 1, 72 do edge[k] = 1300 end
local arena, run
_G.file = { Exists = function(rel) return rel == "kh2sora/gen/boss_sephiroth.lua" end }
_G.include = function(p)
	if p:find("gen/boss_", 1, true) then return { v = 1, name = "sephiroth", ai = bytes, motions = { [0] = { len = 200, loop_top = 0 } }, lv = lv, fx = { el = {} }, start = require("lib.startcam")(),
		sheets = { story = { id = 1, level = 0, hp = hp, w44 = 0, w46 = 0, elem = { 100, 100, 100, 100, 100, 100, 100 } } } } end
	local m = assert(loadfile("addon/kh2sora/lua/" .. p))()
	if p == "kh2sora/core/bossrun.lua" then local new = m.new; m.new = function(o) run = new(o); return run end end
	return m
end
local function spawn(yaw, nobody) -- yaw: the way from p1 to the middle, 100 u before him. nobody: called from the server's own console, p1 stands by
	KH2Sora.GenLoad = { read = function(_, rel) return rel:find("arena", 1, true) and arena or nil end }
	KH2Sora.MapLine = function(t) return util.TraceLine(t) end
	logs, chat = {}, {}
	cv.kh2sora_feature_bosses, cv.kh2sora_feature_sephiroth, cv.kh2sora_debug_tools = "1", "1", "0"
	players = { p1 }
	p1.alive, p1.pos, p1.nw2, p1.yaw, p1.eye = true, Vector(-100 * math.cos(math.rad(yaw)), -100 * math.sin(math.rad(yaw)), 0), {}, yaw, nil
	assert(loadfile("addon/kh2sora/lua/kh2sora/sv_ring.lua"))()
	assert(loadfile("addon/kh2sora/lua/kh2sora/sv_boss.lua"))()
	now = now + 2
	local n = #made
	cmds.kh2sora_boss_spawn(not nobody and p1 or nil, nil, { "sephiroth", "story" })
	return #made > n and made[#made] or nil
end

check.run("he and Sora stand on KH2's places, 750 cm apart, whichever way the fight lies; the edge is on him", function()
	arena = { v = 1, sephiroth = { edge = edge } }
	for _, yaw in ipairs({ 0, 70, -130 }) do
		local e = spawn(yaw)
		check.eq(e ~= nil, true, table.concat(logs, " | ") .. table.concat(chat)); check.eq(count("ERROR"), 0, table.concat(logs, " | "))
		check.eq(count("^BOSS ring edge=1299"), 1, table.concat(logs, " | "))
		check.near(math.cos(math.rad(e:GetRingYaw() - yaw)), 1, 1e-6, "it lies the way he came from")
		local a = math.rad(e:GetRingYaw())
		local function against(v) local x, y = v.x - e:GetRingX(), v.y - e:GetRingY(); return x * math.cos(a) + y * math.sin(a), y * math.cos(a) - x * math.sin(a) end
		local f, l = against(e:GetPos()); check.near(f, U(983), 0.1); check.near(l, U(125), 0.1, "to the left")
		f, l = against(p1.pos); check.near(f, U(233), 0.1); check.near(l, U(125), 0.1)
	end
end)
check.run("without the room in this build: the circle, and no error", function()
	arena = nil
	local e = spawn(0)
	check.eq(e ~= nil, true); check.eq(count("ERROR"), 0, table.concat(logs, " | ")); check.eq(count("^BOSS ring no edge for sephiroth"), 1)
end)
check.run("where he calls the meteors and where he comes down again lie in the fight as in KH2's room, whichever way it lies", function()
	arena = { v = 1, sephiroth = { edge = edge } }
	for _, yaw in ipairs({ 0, 70 }) do
		local e = spawn(yaw)
		local a = math.rad(e:GetRingYaw()) -- KH2's z in the world; its x is to the right of it
		check.near(math.cos(a - math.rad(yaw)), 1, 1e-6)
		for at, want in pairs({ [16] = { -550, -600, 1700 }, [32] = { 50, 0, -200 } }) do
			local v = {}
			for k = 0, 2 do v[k + 1] = BdxVM.b2f(BdxVM.peek(run.vm, BdxVM.WORK + at + 4 * k)) end
			local Ring = require("kh2sora.core.ring")
			local x, y, z = Ring.to_gmod({ x = 0, y = 0, z = 0 }, v[1], v[2], v[3])
			local cm = require("kh2sora.core.units").u_to_khcm
			check.near(cm(x * math.sin(a) - y * math.cos(a)), want[1], 0.05, "right, yaw " .. yaw .. " word " .. at)
			check.near(-cm(z), want[2], 0.05, "down"); check.near(cm(x * math.cos(a) + y * math.sin(a)), want[3], 0.05, "ahead")
		end
	end
end)
check.run("called by nobody (the server's console): the room still lies the way he stands", function()
	arena = { v = 1, sephiroth = { edge = edge } }
	local e = spawn(0, true)
	check.eq(e ~= nil, true, table.concat(logs, " | ") .. table.concat(chat)); check.eq(count("ERROR"), 0, table.concat(logs, " | "))
	local a = math.rad(e:GetRingYaw())
	local p = e:GetPos(); local x, y = p.x - e:GetRingX(), p.y - e:GetRingY()
	check.near(x * math.cos(a) + y * math.sin(a), U(983), 0.1); check.near(y * math.cos(a) - x * math.sin(a), U(125), 0.1)
end)
