-- cl_bosshud.lua (+ cl_ehud.lua) under GMod stubs (plan 3 Task 5): the boss's HP bar for his fighters only, his reaction
-- command in the Reaction slot, the menu override, a press -> net "kh2sora_boss_cmd". 3-4 players: what each one sees
-- depends only on his own NW2 boss and his own offer messages (the server sends each fighter his own).
local check = require("lib.check")
local Stub = require("lib.hud_stub")

local function groups()
	return { { 38, { flags = 0x7033, tx = 400, ty = 50, rect = { 0, 0, 5, 5 } } }, { 39, { rect = { 0, -5, 100, 5 } } },
		{ 40, { rect = { -1, -5, 1, 5 } } }, { 41, { rect = { 0, -3, 99, 3 }, f1 = 90, loop0 = 100 } },
		{ 42, { rect = { -200, -5, 0, 5 } } }, { 43, { rect = { 0, -3, 100, 3 } } },
		{ 44, { rect = { -30, 4, -20, 14 }, text_x = 11 } }, { 45, { rect = { -30, 4, -20, 14 }, text_x = 11 } },
		{ 46, { rect = { -30, 4, -20, 14 }, text_x = 11, f1 = 90, loop0 = 100 } } }
end

local function rig(cv)
	local sent = {}
	local S
	-- what the stub has not: NW2 entities, net sends, the Reaction slot (cl_reaction.lua's API, its priority order)
	local base = _G.net
	S = Stub.new({ groups = groups(), files = { "cl_ehud.lua" }, paint = { "kh2sora_ehud" },
		cv = cv or { kh2sora_pvp = 0, kh2sora_feature_bosses = 1, kh2sora_debug_boss = 1 } })
	local K = S.K
	local entries = {}
	K.ReactionSlot = { set = function(id, e) e.id = id; entries[id] = e; return e end, clear = function(id) entries[id] = nil end,
		top = function() return entries.boss_rc end }
	S.entries = entries
	K.CMenuActive = function() return S.menu end
	K.CMenuRcUsed = function() S.flash = (S.flash or 0) + 1 end
	net.Start = function(n) sent[#sent + 1] = { n } end
	net.WriteUInt = function(v, bits) local m = sent[#sent]; m[#m + 1] = v; m[#m + 1] = bits end
	net.SendToServer = function() end
	require("lib.netend_stub")(net)
	S.sent = sent
	S.me.nw = {}
	function S.me:GetNW2Entity(k, d) local v = self.nw[k]; if v == nil then return d end return v end
	dofile("addon/kh2sora/lua/kh2sora/cl_bosshud.lua")
	S.think()
	function S.offer(rc, t1, t2, t3, t4, dim) S.msg = { rc, t1, t2, t3, t4, dim or false }; S.nets.kh2sora_boss_offer() end
	function S.command(n) S.hooks["CreateMove/kh2sora_bosshud"]({ CommandNumber = function() return n or 1 end }) end
	function S.tick() S.command(); S.hooks["Think/kh2sora_bosshud"]() end -- a picture with a command before it
	function S.picture() S.hooks["Think/kh2sora_bosshud"]() end -- one without (more pictures than ticks)
	return S
end

local function bossEnt(hp, max)
	return { hp = hp, max = max, EntIndex = function() return 90 end, IsPlayer = function() return false end,
		IsNPC = function() return false end, GetBossHp = function(self) return self.hp end, GetBossHpMax = function(self) return self.max end }
end

check.run("the boss's HP bar for a fighter (whatever he locked); none for a watcher or an out fighter", function()
	local S = rig()
	local b = bossEnt(1300, 1750)
	check.eq(S.paint(), 0, "a watcher: no NW2 boss")
	S.me.nw.kh2sora_boss = b
	check.eq(S.paint() > 0, true, "a fighter, nothing locked: his bar")
	check.eq(S.seen("hp=1300 max=1750"), 1)
	S.K.BossHpDrawn = function() return 1400 end
	S.paint(); check.eq(S.seen("hp=1400 max=1750") >= 1, true, "as of the frame he is drawn in")
	S.K.BossHpDrawn = nil
	S.me.nw.kh2sora_boss = _G.NULL
	check.eq(S.paint(), 0, "out (the server cleared it): a watcher again")
	S.me.nw.kh2sora_boss = b; b.gone = true
	check.eq(S.paint(), 0, "the boss is gone")
	b.gone = nil; S.cv.kh2sora_feature_bosses = 0
	check.eq(S.paint(), 0, "feature off")
end)

-- KH2: nobody is a target while he is attached to the player (EXE), so his gauge is not there: from the clash's start to its end, in the
-- take-back until the press (PUBLIC DP 293.8 to 299.6, 316.7 to 317.5)
check.run("held with him attached: no bar for that fighter, not even another target's; back with the attach's end", function()
	local S = rig()
	local b, bits, cap = bossEnt(1300, 1750), 0, 0
	b.GetBodyBits = function() return bits end
	S.me.nw.kh2sora_boss = b
	S.me.GetNW2Int = function(_, k, d) return k == "kh2sora_cap" and cap or d end
	check.eq(S.paint() > 0, true)
	bits = 32 + 8; check.eq(S.paint() > 0, true, "he holds another fighter: this one's bar stays")
	cap = 253; check.eq(S.paint(), 0); check.eq(S.K.BossGrip(), true)
	S.me.GetLockTarget = function() return b end; check.eq(S.paint(), 0)
	bits, cap = 0, 255; check.eq(S.paint() > 0, true, "Reversal pressed: the attach is over"); check.eq(S.K.BossGrip(), false)
	bits, cap = 40, 253; S.me.nw.kh2sora_boss = nil; check.eq(S.K.BossGrip(), false, "out")
end)

check.run("his reaction command goes into the Reaction slot; a press sends it", function()
	local S = rig()
	S.me.nw.kh2sora_boss = bossEnt(100, 100)
	S.offer(675, 0, 0, 0, 0); S.tick()
	local e = S.entries.boss_rc
	check.eq(e and e.text, "Reversal"); check.eq(e.action, "boss"); check.eq(e.glyph, true, "the button on it, as on our other reaction commands"); check.eq(e.cmd .. ":" .. e.slot, "675:0")
	check.eq(S.K.BossCmdPress(e.cmd, e.slot, "triangle"), true)
	check.eq(table.concat(S.sent[1], ","), "kh2sora_boss_cmd,675,16,0,3")
	check.eq(S.flash, 1, "KH2's slot flashes")
	check.eq(S.K.BossCmdPress(675, 0, "triangle"), false, "not twice within RESEND")
	check.eq(S.K.BossCmdPress(672, 3, "triangle"), true, "another command is no repeat: '?' pressed just before The End came does not eat it")
	S.offer(0, 0, 0, 0, 0); S.tick()
	-- KH2 leaves a used command lit for 1.03 s (PUBLIC: DP 317.39 to 318.44, DC 360.05 to 361.08), as a picture only
	local l = S.entries.boss_rc
	check.eq(l and l.text, "Reversal", "used: still lit"); check.eq(l.action, nil, "nothing to press"); check.eq(l.glyph, true)
	S.now = S.now + 1.0; S.tick(); check.eq(S.entries.boss_rc ~= nil, true)
	S.now = S.now + 0.05; S.tick(); check.eq(S.entries.boss_rc, nil, "withdrawn")
	S.offer(675, 0, 0, 0, 0); S.tick(); check.eq(S.entries.boss_rc.action, "boss", "offered anew"); S.offer(0, 0, 0, 0, 0); S.tick()
	check.eq(S.entries.boss_rc, nil, "not pressed: gone at once")
	S.offer(675, 0, 0, 0, 0); S.me.nw.kh2sora_boss = nil; S.tick()
	check.eq(S.entries.boss_rc, nil, "out: nothing stays")
	S.now = S.now + 1
	check.eq(S.K.BossCmdPress(675, 0, "E"), false, "a watcher cannot send")
end)

-- FOOTAGE: Burst Frontier while Sora is in the air is there, dark; it is bright from the moment he can use it (D-HUD-68)
check.run("a command he cannot use now is there, dark; a press of it goes out but leaves no light; back on the floor it is bright", function()
	local S = rig()
	S.me.nw.kh2sora_boss = bossEnt(100, 100)
	S.offer(444, 0, 0, 0, 0, true); S.picture()
	local e = S.entries.boss_rc
	check.eq(e.cmd, 444); check.eq(e.dim, true); check.eq(e.action, "boss")
	check.eq(S.K.BossCmdPress(444, 0, "triangle"), true); check.eq(S.flash, nil, "no flash")
	S.offer(444, 0, 0, 0, 0, false); S.picture(); check.eq(S.entries.boss_rc.dim, nil, "at once, no command needed")
	S.offer(444, 0, 0, 0, 0, true); S.picture(); check.eq(S.entries.boss_rc.dim, true)
	S.offer(0, 0, 0, 0, 0); S.tick(); S.tick(); check.eq(S.entries.boss_rc, nil, "gone, not lit as a used one")
end)

-- a press is read when a command is made, at most a tick after the picture the player answered: what that picture showed must still be there
check.run("a command that goes stays until a command has been made since its last picture; a new one is there at once; 144 pictures a second, 66 ticks", function()
	local S = rig()
	S.me.nw.kh2sora_boss = bossEnt(100, 100)
	local function shows() local e = S.entries.boss_rc; return e and e.action == "boss" and e.cmd or 0 end
	S.picture(); S.offer(675, 0, 0, 0, 0); S.picture(); check.eq(shows(), 675, "at once, no command needed")
	S.offer(0, 0, 0, 0, 0); S.picture(); check.eq(shows(), 675, "gone on the server, but nobody could answer the last picture yet")
	S.command(0); S.picture(); check.eq(shows(), 675, "a scratch command does not count")
	S.command(); check.eq(shows(), 675, "the command reads his press"); S.picture(); check.eq(shows(), 0, "then it is gone")
	S.offer(675, 0, 0, 0, 0); S.picture(); S.command(); S.offer(0, 0, 0, 0, 0); S.picture(); check.eq(shows(), 0, "a command was made after the last picture: at once")
	-- another in its place: the same; two changes while it waits: the newest
	S.offer(444, 0, 0, 0, 0); S.picture(); S.offer(490, 0, 0, 0, 0); S.picture(); check.eq(shows(), 444); S.offer(443, 0, 0, 0, 0); S.picture(); check.eq(shows(), 444)
	S.tick(); check.eq(shows(), 443)
	-- the menu's rows
	S.offer(0, 104, 104, 672, 104); S.tick(); check.eq(S.K.BossTop()[3], 672)
	S.offer(0, 104, 104, 104, 104); S.picture(); check.eq(S.K.BossTop()[3], 672, "The End, one tick more"); S.tick(); check.eq(S.K.BossTop()[3], 104)
	-- no command for a while (the connection hangs), and out of the fight: gone
	S.offer(675, 0, 0, 0, 0); S.tick(); S.offer(0, 0, 0, 0, 0); S.picture(); S.now = S.now + 0.2; S.picture(); check.eq(shows(), 0)
	S.offer(675, 0, 0, 0, 0); S.tick(); S.offer(490, 0, 0, 0, 0); S.me.nw.kh2sora_boss = nil; S.picture(); check.eq(shows(), 0)
	S.me.nw.kh2sora_boss = bossEnt(100, 100); S.tick(); check.eq(shows(), 0, "nothing of the last fight comes back")
end)

check.run("an override: the menu's rows (menu on), else its usable row in the Reaction slot", function()
	local S = rig()
	S.me.nw.kh2sora_boss = bossEnt(100, 100)
	S.menu = true
	S.offer(0, 104, 104, 672, 104); S.tick()
	local ids, txt = S.K.BossTop()
	check.eq(table.concat(ids, ","), "104,104,672,104"); check.eq(table.concat(txt, ","), "?,?,The End,?")
	check.eq(S.entries.boss_rc, nil, "the menu shows it")
	S.menu = false; S.tick()
	local e = S.entries.boss_rc
	check.eq(e and (e.text .. ":" .. e.cmd .. ":" .. e.slot), "The End:672:3", "no menu: the slot, with its row")
	S.offer(0, 104, 104, 104, 104); S.tick()
	check.eq(S.entries.boss_rc, nil, "only '?' rows: nothing to press there")
	S.offer(0, 0, 0, 0, 0)
	check.eq(S.K.BossTop(), nil, "over")
end)

-- KH2's own prompt in the picture: DATA 03system cmd 675 Mark 5 -> EXE table EXE -> tt0field 'fiel' group 58, with the button (EXE:
-- 30 high) and "PUSH!" (77) on it; its going 57 (id - 1); on his lock-on part (EXE)
check.run("Reversal's green triangle on him: comes with the offer, goes with the press; only with the HUD's marks", function()
	local S = rig()
	local b = bossEnt(100, 100)
	S.me.nw.kh2sora_boss = b
	local HudSeq = require("kh2sora.core.hudseq")
	local frame, len = HudSeq.frame, { [57] = 10 }
	HudSeq.frame = function(_, seq, st) check.eq(seq, "mark"); if len[st.ag] and st.t >= len[st.ag] - 1 then st.done = true end return math.floor(st.t) end
	local got, vis = {}, true
	local sizes, ux = {}, {}
	S.K.Hud.mark = true
	S.K.HudDraw.part = function(seq, ag, _, x, y, u) got[#got + 1] = ag; sizes[ag] = u; ux[ag] = S.K.HudDraw.ux; check.eq(seq, "mark"); check.eq(x, 640); check.eq(y, 300) end
	S.K.CMenuRcGlyph = function(x, y, h) got[#got + 1] = "button" .. h; check.eq(x, 640) end
	S.K.BossMarkPos = function(e) check.eq(e, b); return { ToScreen = function() return { x = 640, y = 300, visible = vis } end } end
	local U = require("kh2sora.core.hudlayout").frame(ScrW(), ScrH())
	local function paint() got = {}; S.now = S.now + S.dt; S.hooks["HUDPaint/kh2sora_boss_rcmark"](); return table.concat(got, " ") end
	check.eq(paint(), "")
	S.offer(675, 0, 0, 0, 0); S.tick()
	check.eq(paint(), "58 button30 77"); vis = false; check.eq(paint(), "", "off the screen"); vis = true
	-- FOOTAGE (Data Roxas, 317.0 .. 317.4 s): the burst and the lights in the lock-on marks' size, "PUSH!" and the button in the HUD's
	check.near(sizes[58], U.unit / 2, 1e-9); check.near(ux[58], U.ux / 2, 1e-9); check.near(sizes[77], U.unit, 1e-9); check.near(ux[77], U.ux, 1e-9)
	S.offer(0, 0, 0, 0, 0); S.tick()
	check.eq(paint(), "57"); check.near(sizes[57], U.unit / 2, 1e-9); for _ = 1, 12 do paint() end; check.eq(paint(), "", "gone")
	S.offer(0, 104, 104, 672, 104); S.tick(); check.eq(paint(), "", "The End is a menu row: no mark")
	S.offer(675, 0, 0, 0, 0); S.tick(); check.eq(paint(), "58 button30 77"); S.K.Hud.mark = nil; check.eq(paint(), "", "a HUD without the marks")
	S.K.Hud.mark = true
	S.offer(0, 0, 0, 0, 0); for _ = 1, 14 do S.tick(); paint() end
	local HudData, split = require("kh2sora.core.huddata"), {}
	local real = HudData.split_prompt
	HudData.split_prompt = function(_, _, M) split[#split + 1] = M.on end
	S.offer(444, 0, 0, 0, 0); S.tick(); check.eq(paint(), "54", "Burst Frontier: no PUSH! and no button of its own (EXE)")
	-- DATA B_EX110_LV99.mdlx row 38 (type 3, group 21): Clear Light's sign has a place of its own, up at the wall where Sora is by then
	local asked
	local mt = { __add = function(p, q) asked = { p.x + q.x, p.y + q.y, p.z + q.z }; return { ToScreen = function() return { x = 640, y = 300, visible = true } end } end }
	_G.Vector = function(x, y, z) return setmetatable({ x = x, y = y, z = z }, mt) end
	S.K.BossPlace = function() return Vector(10, 20, 30), 90 end
	S.K.BossMarkPos = function() error("not on him") end
	S.offer(443, 0, 0, 0, 0); S.tick(); check.eq(paint():find("button30 80", 1, true) ~= nil, true, "Clear Light has both")
	local cm = require("kh2sora.core.units").khcm_to_u
	check.near(asked[1], 10 - cm(666), 1e-6, "his left, he looks along +y"); check.near(asked[2], 20 + cm(150), 1e-6); check.near(asked[3], 30 + cm(550), 1e-6)
	S.K.BossMarkPos = function() return { ToScreen = function() return { x = 640, y = 300, visible = true } end } end
	S.offer(675, 0, 0, 0, 0); S.tick(); paint(); paint(); check.eq(table.concat(split, " "), "64", "a disc build: each sign with a PUSH! is made ready once (675: above)")
	HudData.split_prompt = real
	S.me.nw.kh2sora_boss = nil; S.tick(); check.eq(paint(), "", "out of the fight")
	HudSeq.frame = frame
end)

-- FOOTAGE (Data Axel on PS4, press to the row's going, three times each): Burst Frontier 1.23 s, Overtaker 1.03, Clear Light 3.2: to the end of the white
check.run("a used command stays in the slot as long as KH2's: Axel's own times, else 1.03 s", function()
	for cmd, t in pairs({ [675] = 1.03, [444] = 1.23, [490] = 1.03, [443] = 3.2 }) do
		local S = rig()
		S.me.nw.kh2sora_boss = bossEnt(100, 100)
		S.offer(cmd, 0, 0, 0, 0); S.tick()
		S.K.BossCmdPress(cmd, 0, "pad"); S.offer(0, 0, 0, 0, 0)
		local t0, last = S.now, nil
		for _ = 1, 500 do
			S.now = S.now + 0.01; S.tick()
			if S.entries.boss_rc then last = S.now - t0 end
		end
		check.near(last or 0, t, 0.021, "command " .. cmd)
	end
end)

-- user, 2026-12-23: both bosses' bars are there the whole fight. KH2's comes and goes with the target (EXE); ours keeps only the wall of
-- FOOTAGE (Data Axel, 35.4 .. 37.0 s: in the wall, no lock: no bar; 53.5 s: locked on in there: bar)
check.run("the bar is there near or far, locked or not, for 1, 4 and 8 fighters; in the wall of fire only for one who has him as a target", function()
	local Actor = require("kh2sora.core.actor")
	for _, name in ipairs({ "axel", "roxas" }) do
		for _, n in ipairs({ 1, 4, 8 }) do
			local b, bits = bossEnt(100, 100), 0
			b.GetBossName, b.GetBodyBits = function() return name end, function() return bits end
			for id = 1, n do -- each one's own screen; fighter 1 locks on, 2 has him as the auto target, the others nothing
				local S = rig()
				S.me.nw.kh2sora_boss = b
				S.me.GetLockTarget = function() return id == 1 and b or id == 3 and { other = true } or nil end
				S.me.GetAutoTarget = function() return id == 2 and b or nil end
				for _, v in ipairs({ 0, Actor.NOLOCK + Actor.NOBODY, Actor.NOBODY, Actor.ATTACHED + Actor.FIXED }) do
					bits = v; check.eq(S.K.BossBar(), b, name .. " bits " .. v .. " fighter " .. id)
				end
				check.eq(S.paint() > 0, true)
				bits = Actor.GONE + Actor.NOBODY
				check.eq(S.K.BossBar(), id <= 2 and b or nil, "in the wall, fighter " .. id)
				bits = 0; check.eq(S.K.BossBar(), b, "out again")
			end
		end
	end
end)

check.run("COMBO! belongs to the command: Flags bit 3 in this PC's own table; never on a menu row", function()
	local S = rig()
	local b = bossEnt(100, 100)
	S.me.nw.kh2sora_boss = b
	S.K.BossCmdRow = function(e, c) check.eq(e, b); return ({ [443] = { flags = 45401 }, [444] = { flags = 45331 }, [490] = { flags = 45843 }, [675] = { flags = 47381 } })[c] end
	for c, want in pairs({ [443] = true, [444] = false, [490] = false, [675] = false, [672] = false }) do
		S.offer(c, 0, 0, 0, 0); S.tick()
		check.eq(S.entries.boss_rc.combo or false, want, "command " .. c)
	end
	S.offer(443, 0, 0, 0, 0); S.tick(); S.K.BossCmdPress(443, 0, "pad"); S.offer(0, 0, 0, 0, 0); S.tick()
	check.eq(S.entries.boss_rc.combo, true, "used: the same row goes on")
end)

check.run("the hint: one line with the button of his own device, in the chat and above the menu; not with the switch off, not for a watcher", function()
	local S = rig()
	local said, own, was, inp = {}, {}, _G.chat, _G.input
	_G.chat = { AddText = function(...) said[#said + 1] = (select(4, ...)) end }
	_G.input = { LookupBinding = function() return "f" end }
	S.K.OwnLine = function(l) own[#own + 1] = l end
	local b = bossEnt(1, 100); b.GetBossName = function() return "axel" end
	local function hint(k) S.msg = { k }; S.nets.kh2sora_boss_hint() end
	hint(1); check.eq(#said, 0, "a watcher")
	S.me.nw.kh2sora_boss = b
	hint(1); check.eq(#said .. #own, "11"); check.eq(said[1], own[1]); check.eq(said[1]:find("press F for", 1, true) ~= nil, true, said[1])
	S.K.InputDevice, S.K.PadName = "pad", function() return "DualSense" end
	hint(1); check.eq(said[2]:find("press Triangle for", 1, true) ~= nil, true, said[2])
	hint(2); check.eq(said[3]:find("Axel", 1, true) ~= nil, true)
	S.cv.kh2sora_boss_hints = "0"; hint(1); check.eq(#said, 3, "off")
	_G.chat, _G.input = was, inp
end)
