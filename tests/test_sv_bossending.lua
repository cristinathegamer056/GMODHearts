-- sv_boss.lua / sv_bossending.lua under the stubs of tests/lib/svboss_stub.lua (D-BOSS-604): KH2's arrival before the fight and farewell after it, for 1, 4 and 8. The test boss with
-- made-up scenes (tests/lib/endcam.lua, startcam.lua), no KH2 data.
setfenv(1, require("lib.svboss_stub"))
local I, E = require("kh2sora.core.bossintro"), require("kh2sora.core.bossending")
local KH, END = 2.54, 577
cv.kh2sora_feature_bosses, cv.kh2sora_debug_boss, cv.kh2sora_boss_scenes = "1", "1", "1"
do -- sh_move.lua's: the farewell counts as the end scene, time goes on as ever
	local F = require("kh2sora.core.bossfinish")
	KH2Sora.BossScene = function(p)
		local g = F.held(p:GetNW2Float("kh2sora_finish", 0), now)
		if g then return g end
		local t0 = p:GetNW2Float("kh2sora_introt", 0)
		if t0 > 0 and I.read(p:GetNW2String("kh2sora_intro", ""), t0).kind == E.LEAVE then return END, true end
	end
end
local function told(p) return I.read(p.nw2.kh2sora_intro, p.nw2.kh2sora_introt) end
local function press(p) recv.kh2sora_boss_scene(0, p) end
local function there(p) recv.kh2sora_boss_there(0, p) end
local function no_error() check.eq(count("ERROR"), 0, tostring(has("ERROR"))) end
local function finished() for _, e in ipairs(made) do if not e.removed then e:Remove() end end; made = {} end
local function spawn(l, o)
	now, logs, sent = now + 2, {}, {}
	cmds.kh2sora_boss_spawn(l[o and o.caller or 1], nil, { "ending", o and o.mode or "data" })
	local b = made[#made]
	if not (o and o.wait) and has("^BOSS arrive fighters") then for _, p in ipairs(l) do there(p) end; run(b, 1) end -- (everybody has the room: it begins)
	return b
end
local function fight(n, o, fn)
	local def = require("kh2sora.core.bosstest").def()
	def.name, def.label, def.ring = "ending", "Ending test", 700
	def.start, def.start_at, def.lead = require("lib.startcam")(), { 165, 185 }, 8
	def.arrive, def.leave = require("lib.endcam")("arrive"), require("lib.endcam")("leave")
	for _, k in ipairs({ 233, 234 }) do def.motions[k] = { len = 600, loop_top = 0 } end
	for k, v in pairs(o or {}) do if k ~= "wait" then def[k] = v or nil end end
	KH2Sora.BossRegister("ending", def)
	finished()
	local keep, l = players, {}
	players = {}
	for id = 1, n do l[id] = mkply(id, 100 * math.cos(id * 0.7), 100 * math.sin(id * 0.7)) end
	local ok, err = pcall(fn, spawn(l, { wait = o and o.wait }), l, def)
	finished(); players = keep
	if not ok then error(err, 0) end
	no_error()
end
local function beat(b, p) for _ = 1, 400 do if has("^BOSS won") then break end KH2Sora.BossTakeHit(b, p, { power = 50000 }, nil, 0); run(b, 1) end check.eq(has("^BOSS won") ~= nil, true) end
local function opened(b) run(b, 500 + 320) end
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) * KH end

check.run("the arrival: each on Sora's mark before him, his script waits, then all to the start scene; 1, 4 and 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		fight(n, nil, function(b, l)
			for i, p in ipairs(l) do
				local s = told(p)
				check.eq(s.kind, E.ARRIVE); check.near(s.len, 500 / 60, 1e-3); check.near(p.nw2.kh2sora_introt, now, 1e-2)
				check.near(dist(p.pos, b.pos), 350, 0.01, "as far as in KH2's scene"); check.near(s.at[1], p.pos.x, 1e-3)
				check.near(BD_delta(p.yaw, math.deg(math.atan2(b.pos.y - p.pos.y, b.pos.x - p.pos.x))), 0, 0.01, "faces him")
				for j = 1, i - 1 do check.eq(dist(p.pos, l[j].pos) > 71.9, true) end
			end
			local x0, y0 = b.pos.x, b.pos.y
			run(b, 2)
			check.eq(b.nw.MSlot, 233); check.eq(b.nw.Fade % 2, 1, "not there yet"); check.eq(KH2Sora.BossOpening(l[1]), true, "nobody is hurt")
			run(b, 126); check.eq(b.nw.Fade % 2, 0, "he is there"); check.eq(b.nw.MHide, 72)
			run(b, 90); check.eq(b.nw.MSlot, 234); check.eq(b.nw.MBlend, 10); check.near(b.pos.x, x0, 1e-6, "his script has not begun"); check.near(b.pos.y, y0, 1e-6)
			local t0 = l[1].nw2.kh2sora_introt
			run(b, 270); check.eq(l[1].nw2.kh2sora_introt, t0)
			run(b, 14)
			for _, p in ipairs(l) do
				local s = told(p)
				check.eq(s.kind, nil, "the start scene"); check.near(s.len, 5, 1e-6); check.eq(p.nw2.kh2sora_introt > t0 + 8.3, true); check.near(dist(p.pos, b.pos), 350, 20, "(the test boss walks at once)")
			end
			check.eq(has("^BOSS arrive end why=time") ~= nil, true); check.eq(KH2Sora.BossOpening(l[1]), true)
			run(b, 320); check.eq(KH2Sora.BossOpening(l[1]), false); check.eq(math.abs(b.pos.x - x0) + math.abs(b.pos.y - y0) > 1, true, "it runs")
			b:Think()
		end)
	end
	check.eq(nets.kh2sora_boss_scene, true)
	local far = require("lib.endcam")("arrive"); far.apart = 520
	fight(3, { arrive = far }, function(b, l)
		for _, p in ipairs(l) do check.near(dist(p.pos, b.pos), 520, 0.01) end
		run(b, 5); check.eq(b.nw.BodyBits ~= 0, true, "no lock-on, nobody pushes him"); for _, p in ipairs(l) do press(p) end; run(b, 1)
		for _, p in ipairs(l) do
			check.near(dist(p.pos, b.pos), 350, 6, "from the arrival's mark to the start scene's"); check.near(told(p).at[1], p.pos.x, 1e-3); check.near(p.nw2.kh2sora_introt, now + 8 / 60, 0.03)
		end
	end)
end)

check.run("the cubes: once, where the event has them, behind him by 60 and 10 to his left, to every client", function()
	fight(1, nil, function(b, l)
		run(b, 60)
		local OP, r = require("kh2sora.core.bossfxnet").OP, {}
		for _, m in ipairs(sent) do if m.name == "kh2sora_boss_fx" then for i, v in ipairs(m.w) do r[#r + 1] = v end end end
		local n, at = 0, nil
		for i = 1, #r do if r[i] == OP.start_pos and r[i + 1] == 65535 then n, at = n + 1, i end end
		check.eq(n, 1); check.eq(r[at + 3], E.FX); check.near(r[at + 2], l[1].nw2.kh2sora_introt + 40 / 60, 1e-3)
		check.eq(r[at + 7], OP.set_scale); check.eq(r[at + 10], 2)
	end)
end)

check.run("the arrival is left when every human fighter has pressed, not before; a bot is asked nothing; one who goes away is waited for no longer", function()
	fight(4, nil, function(b, l)
		l[4].IsBot = function() return true end
		run(b, 60); press(l[1]); run(b, 1); press(l[1]); run(b, 1); check.eq(told(l[1]).kind, 1); press(l[2]); run(b, 1); check.eq(has("^BOSS arrive end"), nil)
		falls(l[3]); run(b, 1); check.eq(has("^BOSS arrive end why=pressed") ~= nil, true)
		check.eq(b.nw.Fade % 2, 0, "he is seen, however early"); check.eq(told(l[1]).kind, nil); check.eq(told(l[4]).kind, nil); check.eq(l[3].nw2.kh2sora_introt, 0)
		run(b, 330); check.eq(KH2Sora.BossOpening(l[1]), false)
	end)
	fight(1, nil, function(b, l) run(b, 60); falls(l[1]); run(b, 1); check.eq(has("^BOSS lost") ~= nil, true) end)
	fight(2, nil, function(b, l) run(b, 60); b:Remove(); check.eq(l[1].nw2.kh2sora_introt, 0); check.eq(l[2].nw2.kh2sora_introt, 0); press(l[1]) end)
end)

check.run("no arrival: on a retry against him in the same mode, switched off, without room for all, in a build from before", function()
	fight(2, nil, function(b, l)
		opened(b); falls(l[1]); falls(l[2]); run(b, 1); check.eq(has("^BOSS lost") ~= nil, true); finished(); back(l[1]); back(l[2])
		for _, p in ipairs(l) do p.pos = Vector(100 * p.id, 0, 0) end
		b = spawn(l); check.eq(has("^BOSS arrive none: a retry") ~= nil, true); check.eq(told(l[1]).kind, nil); run(b, 330)
		beat(b, l[1]); finished()
		b = spawn(l); check.eq(told(l[1]).kind, 1, "he has won since"); finished()
	end)
	cv.kh2sora_boss_scenes = "0"; fight(1, nil, function(b, l) check.eq(told(l[1]).kind, nil); run(b, 330); beat(b, l[1]); run(b, 580); check.eq(b.removed, true) end); cv.kh2sora_boss_scenes = "1"
	fight(1, { arrive = false, leave = false }, function(b, l) check.eq(told(l[1]).kind, nil); run(b, 330); beat(b, l[1]); run(b, 580); check.eq(b.removed, true) end)
	local s = require("lib.endcam")("arrive"); s.apart = 3000
	fight(1, { arrive = s }, function(b, l) check.eq(has("^BOSS arrive none: no room") ~= nil, true); check.eq(told(l[1]).kind, nil); check.near(dist(l[1].pos, b.pos), 350, 0.01) end)
end)

check.run("the farewell: under the white to the marks, he stays and goes into the cubes, all are free at its end; 1, 4 and 8", function()
	for _, n in ipairs({ 1, 4, 8 }) do
		fight(n, nil, function(b, l)
			opened(b); beat(b, l[1])
			local f0 = l[1].nw2.kh2sora_finish
			check.eq(KH2Sora.BossFarewellDue(l[1]), true)
			run(b, 540); check.eq(l[1].nw2.kh2sora_introt, 0); run(b, 12)
			for _, p in ipairs(l) do
				local s = told(p)
				check.eq(s.kind, E.LEAVE); check.near(p.nw2.kh2sora_introt, f0 + END / 60, 1e-3); check.near(s.len, 440 / 60, 1e-3); check.eq(p.nw2.kh2sora_scene, b); check.near(s.at[1], p.pos.x, 1e-3)
			end
			run(b, 40); check.eq(b.removed, false); check.eq(l[1].nw2.kh2sora_finish, 0); check.eq(b.nw.MSlot, 234); check.near(b.nw.MF0, 40, 1e-6); check.eq(KH2Sora.BossFarewellDue(l[1]), false)
			for _, p in ipairs(l) do check.near(dist(p.pos, b.pos), 350, 0.01); check.eq(hooks["EntityTakeDamage/kh2sora_boss_finish"](p), true) end
			run(b, 310); check.eq(b.nw.Fade % 2, 1, "he has gone"); check.eq(l[1].nw2.kh2sora_introt > 0, true)
			run(b, 130); check.eq(b.removed, true); for _, p in ipairs(l) do check.eq(p.nw2.kh2sora_introt, 0); check.eq(p.nw2.kh2sora_scene, _G.NULL) end
		end)
	end
end)

-- D-BOSS-682: FOOTAGE ps_4320: beaten over the floor with holes, the farewell stands on the whole plain floor
check.run("the farewell: a room that changes its shape has its plain floor again, before anybody is put on his mark; under the white, once", function()
	local Ring = require("kh2sora.core.ring")
	local dress, shape, n = KH2Sora.RingRoom, 2, 0
	local function text(k) return Ring.plan_text(60, { shape = k, line = { 1600, 700, 1600, -700, -1600, -700, -1600, 700 } }) end
	for _, was in ipairs({ 2, 0 }) do
		shape, n = was, 0
		fight(2, nil, function(b, l)
			opened(b); beat(b, l[1])
			b.GetRingEdge = function() return text(shape) end
			KH2Sora.RingRoom = function(_, e, name, k) check.eq(e, b); check.eq(name, "ending"); check.eq(k, 0); check.eq(told(l[1]).kind ~= E.LEAVE, true, "before the marks"); n, shape = n + 1, 0 end
			run(b, 545); check.eq(n, 0, "not before the white"); run(b, 30); check.eq(n, was == 2 and 1 or 0); check.eq(told(l[1]).kind, E.LEAVE)
			KH2Sora.RingRoom = dress
		end)
	end
	KH2Sora.RingRoom = dress
end)

check.run("the farewell: each is free when he has pressed or died, the others watch on; the last one ends it", function()
	fight(3, nil, function(b, l)
		opened(b); beat(b, l[1]); run(b, 620)
		press(l[1]); check.eq(l[1].nw2.kh2sora_introt, 0); check.eq(l[2].nw2.kh2sora_introt > 0, true); run(b, 5); check.eq(b.removed, false)
		l[2].alive = false; hooks["PlayerDeath/kh2sora_boss_scene"](l[2]); check.eq(l[2].nw2.kh2sora_introt, 0); run(b, 5); check.eq(b.removed, false)
		press(l[3]); run(b, 1); check.eq(b.removed, true)
	end)
	fight(3, nil, function(b, l)
		opened(b); beat(b, l[1]); run(b, 560); press(l[1]); check.eq(l[1].nw2.kh2sora_introt, 0, "still under the white"); run(b, 60); check.eq(b.nw.BodyBits ~= 0, true)
		l[2].alive = false; run(b, 1); check.eq(l[2].nw2.kh2sora_introt, 0, "dead, whoever says so"); check.eq(b.removed, false); check.eq(l[3].nw2.kh2sora_introt > 0, true)
	end)
	fight(2, nil, function(b, l) opened(b); beat(b, l[1]); run(b, 560); press(l[1]); press(l[2]); run(b, 30); check.eq(b.removed, true, "nobody left to see it") end)
	fight(2, nil, function(b, l) opened(b); beat(b, l[1]); run(b, 620); b:Remove(); check.eq(l[1].nw2.kh2sora_introt, 0); check.eq(l[2].nw2.kh2sora_introt, 0) end)
	fight(2, nil, function(b, l) opened(b); beat(b, l[1]); run(b, 620); cbs.kh2sora_feature_bosses(nil, nil, "0"); check.eq(b.removed, true); check.eq(l[2].nw2.kh2sora_introt, 0); cbs.kh2sora_feature_bosses(nil, nil, "1") end)
end)

-- his body in both, as the clients are told it
local A = require("kh2sora.core.actor")
local STILL = A.NOLOCK + A.NOAUTO
check.run("his body: no lock-on in either; nobody moves him in the arrival, nobody meets him in the farewell; his place, his turn and when he came are told", function()
	fight(2, nil, function(b, l)
		run(b, 2); check.eq(b.nw.BodyBits, STILL + A.FIXED); check.eq(b.nw.BossHp > 0 and b.nw.BossHp == b.nw.BossHpMax, true, "his HP are there")
		local C = require("kh2sora.core.bossclock")
		local function smooth(m) for i = 0, 9 do local v = b.nw["PA" .. i]; if v then local _, warped, snapped = C.unpack(v); check.eq(warped or snapped, false, m .. ": no jump") end end end
		run(b, 128); local n, came = b.nw.PN, b.nw.FadeT; check.near(came, l[1].nw2.kh2sora_introt + 124 / 60, 0.03, "when he came")
		local said = b.sets.MSlot; run(b, 60); smooth("arrival"); check.eq(b.sets.MSlot, said, "a motion is told once"); check.eq(b.nw.FadeT, came, "once"); check.eq(b.nw.PN ~= n, true, "his place goes on being told")
		run(b, 630); check.eq(b.nw.BodyBits ~= STILL + A.FIXED, true, "the fight: as ever")
		beat(b, l[1]); run(b, 592); check.eq(b.nw.BodyBits, STILL + A.NOBODY)
		b.ang = nil; n = b.nw.PN; run(b, 30); smooth("farewell"); check.eq(b.nw.PN ~= n, true)
		check.near(BD_delta(b.ang.y, math.deg(math.atan2(l[1].pos.y + l[2].pos.y - 2 * b.pos.y, l[1].pos.x + l[2].pos.x - 2 * b.pos.x))), 0, 15, "he faces them")
		for _, p in ipairs(l) do check.near(p.nw2.kh2sora_camreset, p.nw2.kh2sora_introt, 1e-3, "the KH2 camera behind him after it") end
		sent = {}; run(b, 200)
		local OP, m = require("kh2sora.core.bossfxnet").OP, 0
		for _, s in ipairs(sent) do if s.name == "kh2sora_boss_fx" then for i, v in ipairs(s.w) do if v == OP.start_pos and s.w[i + 1] == 65534 then m = m + 1 end end end end
		check.eq(m, 1, "the cubes he goes into")
	end)
end)

check.run("no farewell where there is no room for them: nobody waits for one; an arrival without a start scene is none", function()
	local s = require("lib.endcam")("leave"); s.apart = 3000
	fight(2, { leave = s }, function(b, l)
		opened(b); beat(b, l[1]); run(b, 560); check.eq(KH2Sora.BossFarewellDue(l[1]), false, "the way home need not wait"); run(b, 30)
		check.eq(b.removed, true); check.eq(has("^BOSS farewell"), nil); check.eq(l[1].nw2.kh2sora_introt, 0)
	end)
	fight(1, { start = false, start_at = false }, function(b, l) check.eq(b ~= nil and not b.removed, true); check.eq(l[1].nw2.kh2sora_intro == nil or told(l[1]).kind == nil, true) end)
end)

check.run("the host's switch is there, on, and told to all", function()
	local f = assert(io.open("addon/kh2sora/lua/autorun/kh2sora_init.lua", "rb")); local init = f:read("*a"); f:close()
	check.eq(init:find('\n%s*CreateConVar%("kh2sora_boss_scenes", "1", FCVAR_REPLICATED') ~= nil, true)
end)

check.run("lost in the arrival, then won without one: his press in the farewell is for the farewell", function()
	fight(1, nil, function(b, l)
		run(b, 60); falls(l[1]); run(b, 1); check.eq(has("^BOSS lost") ~= nil, true); finished(); back(l[1])
		b = spawn(l); check.eq(has("^BOSS arrive none: a retry") ~= nil, true)
		run(b, 330); beat(b, l[1]); run(b, 620); check.eq(told(l[1]).kind, E.LEAVE)
		press(l[1]); check.eq(l[1].nw2.kh2sora_introt, 0, "free"); run(b, 1); check.eq(b.removed, true)
	end)
end)

check.run("an arrival left early takes its cubes along, once; before they came and after the whole scene nothing is ended; the farewell's go with his body", function()
	local OP = require("kh2sora.core.bossfxnet").OP
	local function cubes()
		local r, on, off = {}, 0, 0
		for _, m in ipairs(sent) do if m.name == "kh2sora_boss_fx" then for _, v in ipairs(m.w) do r[#r + 1] = v end end end
		for i = 1, #r - 1 do if r[i + 1] == 65535 then if r[i] == OP.start_pos then on = on + 1 elseif r[i] == OP.kill then off = off + 1; check.eq(r[i + 2] >= now - 0.05, true) end end end
		return on .. " " .. off
	end
	for _, n in ipairs({ 1, 4 }) do
		fight(n, nil, function(b, l) run(b, 60); for _, p in ipairs(l) do press(p) end; run(b, 1); check.eq(cubes(), "1 1"); check.eq(has("why=pressed") ~= nil, true); end)
	end
	fight(1, nil, function(b, l) run(b, 33); press(l[1]); run(b, 60); check.eq(cubes(), "0 0") end)
	fight(1, nil, function(b, l) run(b, 520); check.eq(has("why=time") ~= nil, true); check.eq(cubes(), "1 0") end)
	fight(2, nil, function(b, l) run(b, 60); falls(l[1]); falls(l[2]); run(b, 1); check.eq(has("^BOSS lost") ~= nil, true); check.eq(b.removed or cubes() == "1 1", true, "lost in it, and he stays") end)
	fight(1, nil, function(b, l) opened(b); beat(b, l[1]); run(b, 577 + 240); check.eq(b.removed, false); press(l[1]); run(b, 1); check.eq(b.removed, true) end)
end)

check.run("lost to him, then another boss without scenes, won or lost: his arrival is there again (D-BOSS-606)", function()
	local other = require("kh2sora.core.bosstest").def(); other.name, other.label = "other", "Other"
	KH2Sora.BossRegister("other", other)
	for _, won in ipairs({ true, false }) do
		fight(2, nil, function(b, l)
			local function lose(e) falls(l[1]); falls(l[2]); run(e, 1); check.eq(has("^BOSS lost") ~= nil, true); finished(); back(l[1]); back(l[2]); for _, p in ipairs(l) do p.pos = Vector(100 * p.id, 0, 0) end end
			opened(b); lose(b)
			now, logs = now + 2, {}; cmds.kh2sora_boss_spawn(l[1], nil, { "other", "data" })
			local o = made[#made]; run(o, 300)
			if won then beat(o, l[1]); finished() else lose(o) end
			spawn(l); check.eq(told(l[1]).kind, E.ARRIVE)
		end)
	end
end)

check.run("an error in his farewell: one line, he goes, all are free", function()
	fight(2, nil, function(b, l)
		opened(b); beat(b, l[1]); run(b, 620)
		b.SetAngles = function() error("made up") end
		check.eq(pcall(run, b, 1), true); check.eq(count("^BOSS ERROR farewell"), 1); check.eq(b.removed, true)
		for _, p in ipairs(l) do check.eq(p.nw2.kh2sora_introt, 0); check.eq(p.nw2.kh2sora_scene, _G.NULL) end
		logs = {}
	end)
end)

check.run("a new fight begins in his farewell: its scene is told, the old one lets go of him and says nothing any more", function()
	fight(2, nil, function(b, l)
		opened(b); beat(b, l[1]); run(b, 620)
		local c = spawn(l)
		check.eq(c ~= b, true); check.eq(told(l[1]).kind, E.ARRIVE); check.eq(l[1].nw2.kh2sora_scene, _G.NULL)
		local t0 = l[1].nw2.kh2sora_introt
		run(b, 3); check.eq(b.removed, true); check.eq(l[1].nw2.kh2sora_introt, t0)
		run(c, 520); check.eq(told(l[1]).kind, nil)
	end)
end)

check.run("D-BOSS-653: the arrival begins when every human fighter has the room on his screen; until then he is not seen and nobody is hurt; never later than after 8 s", function()
	fight(3, { wait = true }, function(b, l)
		l[3].IsBot = function() return true end
		local t0 = l[1].nw2.kh2sora_introt; check.near(t0, now + 8, 1e-3); check.eq(told(l[1]).kind, E.ARRIVE)
		run(b, 150); check.eq(b.nw.Fade % 2, 1, "not seen"); check.eq(KH2Sora.BossOpening(l[1]), true); check.eq(l[1].nw2.kh2sora_introt, t0)
		there(l[1]); there(l[1]); run(b, 1); check.eq(l[1].nw2.kh2sora_introt, t0, "the other one is waited for")
		there(l[2]); run(b, 1); for _, p in ipairs(l) do check.near(p.nw2.kh2sora_introt, now, 1e-3); check.eq(told(p).kind, E.ARRIVE); check.near(told(p).at[1], p.pos.x, 1e-3) end
		check.near(b.nw.MStart, now, 1e-3, "his motion from the scene's start")
		run(b, 126); check.eq(b.nw.Fade % 2, 0, "he is there"); t0 = l[1].nw2.kh2sora_introt; there(l[1]); run(b, 1); check.eq(l[1].nw2.kh2sora_introt, t0, "once")
		run(b, 360); check.eq(has("^BOSS arrive end"), nil); run(b, 20); check.eq(has("^BOSS arrive end why=time") ~= nil, true)
	end)
	fight(2, { wait = true }, function(b, l) there(l[1]); run(b, 470); check.eq(b.nw.Fade % 2, 1); run(b, 140); check.eq(b.nw.Fade % 2, 0, "one who says nothing"); run(b, 380); check.eq(has("^BOSS arrive end why=time") ~= nil, true) end)
	fight(2, { wait = true }, function(b, l) there(l[1]); run(b, 5); falls(l[2]); run(b, 1); check.near(l[1].nw2.kh2sora_introt, now, 1e-3, "who is out is waited for no longer") end)
	fight(1, { wait = true }, function(b, l) run(b, 5); b:Remove(); check.eq(l[1].nw2.kh2sora_introt, 0); there(l[1]) end)
	check.eq(nets.kh2sora_boss_there, true)
end)
