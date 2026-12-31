-- A boss fight on the HUD, client (plan 3 Task 5; spec our notes 4.4,
-- rule 8). Off with kh2sora_feature_bosses 0: every function below answers nil / false, no entry, no hook work.
-- The pure part is core/bosscmd.lua (who gets what is the server's: core/bossrun.lua + sv_boss.lua).
--
-- What the server says:
--   NW2Entity "kh2sora_boss" on a player = the boss he fights; NULL = not a fighter, or out (rule 5: dead, left, ring,
--     model). A watcher has none: no bar, no command, no menu override (spec 4.4: the boss's HP bar is for fighters only).
--   the boss entity's NetworkVars BossHp / BossHpMax (entities/kh2sora_boss.lua): his group HP (rule 6).
--   net "kh2sora_boss_offer" (only to that fighter, when it changed): 5 x UInt(16) = the reaction command (0 = none) and
--     the four command-menu rows of his override (all 0 = none) (core/bosscmd.lua BossCmd.view),
--     bool dim, bool + UInt(16) cmd + UInt(8) count = a command in Attack's own row (BossCmd.attack), bool far = the sign's place comes by net
--     "kh2sora_boss_mark" (sv_boss.lua): it is on another body of his or on a ball. What it takes away stays until a command has been made
--     since the last picture (at most a tick longer): his press on that picture is read only then. What it brings is there at once.
-- What this file gives:
--   KH2Sora.BossBar() -> ent, hp, max | nil   cl_ehud.lua draws KH2's enemy bar for him (BossCmd.hud_shows)
--   KH2Sora.BossGrip() -> bool   he hangs on the local player now: cl_ehud.lua and cl_lockmark.lua draw nothing
--   KH2Sora.BossTop() -> { id1..id4 }, { text1..text4 } | nil   cl_cmenu.lua: the top rows are his (core/cmenu.lua st.boss_top)
--   KH2Sora.BossAttack() -> { cmd, count, text } (one table, read it at once) | nil   cl_cmenu.lua: Attack's row is this (core/cmenu.lua st.boss_attack)
--   the Reaction slot entry "boss_rc" (cl_reaction.lua, priority over the others): his reaction command (Reversal, ...),
--     action "boss"; cl_input.lua presses it with Triangle / E. Without KH2's command menu (kh2sora_feature_hud 0 or no
--     menu art: KH2Sora.CMenuActive false) an override's usable row (not 104 "?") shows there too, with its row number
--     (ours: the menu it belongs in is not drawn; KH2 has no such fallback).
--   KH2Sora.BossCmdPress(cmd, slot, src) -> bool   net "kh2sora_boss_cmd" (UInt(16) cmd, UInt(3) slot: 0 = the reaction
--     slot, 1..4 = the row, 5 = Attack's row); the server checks it (BossCmd.take). The same one at most once per RESEND (the server takes only an offered
--     command, so a repeat is refused there anyway).
-- Log: "kh2sora: BOSS press cmd=<id> slot=<n> (<src>)" (always: a press is rare); "kh2sora: BOSS offer <rc> <t1..t4>"
--   (kh2sora_debug_boss 1).
-- Texts: BossCmd.NAME (KH2's English names, PUBLIC; DATA sys.bar ids in core/bosscmd.lua); the bake has no label for them.
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local NetEnd = include("kh2sora/core/netend.lua") -- how a net message ends and goes
local BossCmd = include("kh2sora/core/bosscmd.lua")
local BossGen = include("kh2sora/core/bossgen.lua")
local Actor = include("kh2sora/core/actor.lua")
local Glyph = include("kh2sora/core/glyph.lua")
local Units = include("kh2sora/core/units.lua")

local cvOn, cvEnemies = GetConVar("kh2sora_feature_bosses"), GetConVar("kh2sora_feature_enemies")
local cvDebug = GetConVar("kh2sora_debug_boss")
local NW = "kh2sora_boss"
local RESEND = 0.2 -- s between two presses (ours)
local RC = "boss_rc"

local off = { rc = 0, t = { 0, 0, 0, 0 }, atk = 0, n = 0 }
local names = { "", "", "", "" }
local row = { 0, 0, "" } -- BossAttack's answer
local sent, sentCmd, sentSlot = -1, 0, 0
local shownCmd, shownSlot, shownUsed, shownDim = 0, 0, false, nil
local lit = { cmd = 0, t = -1 } -- the command used last: in the slot until t (RealTime); held: with the motion it put him in (BossCmd.LIT_HELD)

-- mob: the enemy whose command or hold he has too (NW2Entity "kh2sora_mob", sv_mob.lua), when no boss is his
local function boss(mob)
	local me = LocalPlayer()
	if not IsValid(me) or not me.GetNW2Entity then return nil end
	local b = cvOn and cvOn:GetBool() and me:GetNW2Entity(NW, NULL) or nil
	if not IsValid(b) and mob then b = cvEnemies and cvEnemies:GetBool() and me:GetNW2Entity("kh2sora_mob", NULL) or nil end
	if not IsValid(b) then return nil end
	return b
end

-- he is attached to this player (clash, The End, the take-back until the press): nobody is a target then (EXE), so KH2 shows no
-- gauge and no lock-on mark (cl_lockmark.lua)
-- Two bodies: the one that holds him may go before the hold is over, then the other is the boss (sv_bosskin.lua): still held (D-BOSS-527)
local holder, freed = nil, nil
local SHOT_ENDS = 0.5 -- s at most (ours)
local away = { b = nil, t = nil, hp = 0, shown = false } -- (isAway) t: when he was last away (RealTime) | nil
-- the hold takes the target as a vanish does, so his bar comes back in the same way (D-BOSS-584)
local function gripped(b)
	away.b, away.t = b, away.shown and RealTime() or nil
	away.hp = math.max(0, KH2Sora.BossHpDrawn and KH2Sora.BossHpDrawn(b) or b.GetBossHp and b:GetBossHp() or 0)
	return true
end
function KH2Sora.BossGrip()
	local b, me = boss(true), LocalPlayer()
	if not (b and me.GetNW2Int and me:GetNW2Int("kh2sora_cap", 0) > 0) then
		-- free on the server; his shot lies on the drawn time and is on the screen for some pictures more
		if b and holder and KH2Sora.BossHoldView and KH2Sora.BossHoldView() then
			freed = freed or RealTime()
			if RealTime() - freed < SHOT_ENDS then return gripped(b) end
		end
		holder, freed = nil, nil
		return false
	end
	freed = nil
	if Actor.attached(b) then holder = b return gripped(b) end
	return holder ~= nil and holder ~= b and gripped(b)
end

-- Is he away for this fighter's bar? KH2 drops the target, and with it the gauge, in the frame he cannot be locked on to any more: his script's flag 5, set while he has vanished or
-- is up in his Jump (EXE). It comes back with a target: this fighter has him as one again, or somebody's hit shows, else BACK s later, for ours
-- needs no target (decided, 2026-12-23; the bars of Roxas, Axel and Sephiroth stay through such moments, as decided then: BossGen.BAR_GOES). So short warps in a row are one absence and not a flicker (FOOTAGE Xigbar's storm ps_4080 55 to 63 s: none but when he is hit). Another
-- of his bodies that can be locked on to is target enough. Beaten (HP 0): his end scene has its own rule (D-BOSS-582)
local BACK = 1.2 -- s (ours: the longest between two warps of the storm is 1.16)
local function lockable(me, b)
	if Actor.lockable(b) then return true end
	if not (b.GetBodyNo and KH2Sora.Bodies and KH2Sora.BossBody) then return false end
	local _, others = KH2Sora.Bodies()
	for i = 1, #others do
		local e = others[i]
		if e ~= b and IsValid(e) and Actor.boss(e) and not e.kh2sora_mob and Actor.lockable(e) and KH2Sora.BossBody(me, e) then return true end
	end
	return false
end
local function isAway(me, b, hp)
	if away.b ~= b then -- (another of his bodies leads: the same absence)
		if not (IsValid(away.b) and KH2Sora.BossBody and KH2Sora.BossBody(me, away.b)) then away.t, away.shown = nil, false end
		away.b, away.hp = b, hp
	end
	if hp > 0 and not lockable(me, b) then
		away.hp = hp
		if away.shown then away.t = RealTime() end -- (before his bar was ever there: the fight begins, nothing to come back from)
		return true
	end
	if away.t and KH2Sora.BossNoControl and KH2Sora.BossNoControl() then return true end -- (no target is taken while the script has the controls: D-BOSS-673)
	if away.t and hp >= away.hp and RealTime() - away.t < BACK and RealTime() >= away.t then
		local lt, at = me.GetLockTarget and me:GetLockTarget(), me.GetAutoTarget and me:GetAutoTarget()
		if not (IsValid(lt) and Actor.boss(lt) or IsValid(at) and Actor.boss(at)) then return true end
	end
	away.t, away.shown, away.hp = nil, true, hp
	return false
end

function KH2Sora.BossBar()
	local b = boss()
	if not BossCmd.hud_shows({ feature = true, fighter = b ~= nil, in_fight = b ~= nil, state = b and "on" or nil }) then
		return nil
	end
	-- the whole fight, near or far, locked or not (decided, 2026-12-23; KH2's comes and goes with the target: EXE). Not while
	-- he is in the wall of fire, unless this fighter has him as a target in there (FOOTAGE); while he hangs on this one: KH2Sora.BossGrip
	local me = LocalPlayer()
	if KH2Sora.XigbarNoBar and KH2Sora.XigbarNoBar(b) then return nil end -- (through his scope: FOOTAGE)
	local max = b.GetBossHpMax and b:GetBossHpMax() or 0
	if max <= 0 then return nil end
	local hp = math.max(0, KH2Sora.BossHpDrawn and KH2Sora.BossHpDrawn(b) or b:GetBossHp())
	if BossGen.BAR_GOES[b.GetBossName and b:GetBossName() or ""] and isAway(me, b, hp) then return nil end
	if Actor.gone(b) and not (me.GetLockTarget and (me:GetLockTarget() == b or me:GetAutoTarget() == b)) then return nil end
	return b, hp, max -- (falls with the hit he is drawn in)
end

function KH2Sora.BossTop()
	if off.t[1] == 0 or not boss(true) then return nil end
	for i = 1, 4 do names[i] = BossCmd.NAME[off.t[i]] or tostring(off.t[i]) end
	return off.t, names
end

function KH2Sora.BossAttack()
	if off.atk == 0 or not boss(true) then return nil end
	row[1], row[2], row[3] = off.atk, off.n, BossCmd.NAME[off.atk] or tostring(off.atk)
	return row
end

function KH2Sora.BossCmdPress(cmd, slot, src)
	if not cmd or cmd <= 0 or not boss(true) then return false end
	slot = slot or 0
	if cmd == sentCmd and slot == sentSlot and RealTime() - sent < RESEND and RealTime() >= sent then return false end
	sent, sentCmd, sentSlot = RealTime(), cmd, slot
	net.Start("kh2sora_boss_cmd")
	net.WriteUInt(cmd, 16)
	net.WriteUInt(slot, 3)
	NetEnd.server()
	local free = slot == 0 and not off.dim -- (dark: sent, for he may be down by now on the server, but nothing says "used")
	if free and KH2Sora.CMenuRcUsed then KH2Sora.CMenuRcUsed() end -- KH2's slot flashes
	if free then lit.held, lit.cmd, lit.t = nil, cmd, RealTime() + (BossCmd.LIT_OF[cmd] or BossCmd.LIT) end
	KH2Sora.Log("BOSS press cmd=%d slot=%d (%s)", cmd, slot, tostring(src))
	return true
end

local waits, waitsAt, made = nil, 0, false -- the offer that takes something away, since when; was a command made since the last picture
local HANG = 0.05 -- s without a command: do not wait any longer (ours: three ticks of 66, one of 22; half of what the server allows on top of the ping, BossCmd.LATE_SLACK)
local function take(v)
	off.rc = v[1]
	for i = 1, 4 do off.t[i] = v[i + 1] end
	off.dim, off.atk, off.n, off.far = v.dim, v.atk, v.n, v.far
	waits = nil
end
local function loses(v)
	if off.rc ~= 0 and off.rc ~= v[1] or off.atk ~= 0 and off.atk ~= v.atk then return true end
	for i = 1, 4 do if off.t[i] ~= 0 and not BossCmd.NOTHING[off.t[i]] and off.t[i] ~= v[i + 1] then return true end end
	return false
end
hook.Add("CreateMove", "kh2sora_bosshud", function(cmd) if cmd:CommandNumber() ~= 0 then made = true end end)

net.Receive("kh2sora_boss_offer", function()
	local v = {}
	for i = 1, 5 do v[i] = net.ReadUInt(16) end
	v.dim = net.ReadBool() -- he cannot use it now (core/bossrun.lua barred): it stays, dark
	v.atk, v.n = 0, 0
	if net.ReadBool() then v.atk, v.n = net.ReadUInt(16), net.ReadUInt(8) end -- a command in Attack's row, how many
	v.far = net.ReadBool() or nil
	if loses(v) then waits, waitsAt = v, waits and waitsAt or RealTime() else take(v) end
	if cvDebug and cvDebug:GetBool() then
		KH2Sora.Log("BOSS offer %d %d,%d,%d,%d%s", v[1], v[2], v[3], v[4], v[5], v.atk ~= 0 and (" attack=%dx%d"):format(v.atk, v.n) or "")
	end
end)

local places = {} -- the sign's, as heard (BossCmd.mark_push)
net.Receive("kh2sora_boss_mark", function()
	local whose, t = net.ReadUInt(16), net.ReadFloat()
	BossCmd.mark_push(places, t, whose, net.ReadFloat(), net.ReadFloat(), net.ReadFloat())
end)

-- what to do when nothing seems to beat him (BossCmd.hint, D-BOSS-217): one message (cl_ownlines.lua), with the button of the player's own device
local cvHints = CreateClientConVar("kh2sora_boss_hints", "1", true, false, "1 = a message in a boss fight says what to do when hits no longer beat him (this client only)", 0, 1)
net.Receive("kh2sora_boss_hint", function()
	local kind, b = net.ReadUInt(2), boss()
	if not cvHints:GetBool() or not b then return end
	local dev = Glyph.device(KH2Sora.InputDevice, KH2Sora.PadName and KH2Sora.PadName())
	local line = BossCmd.hint_text(kind, b.GetBossName and BossGen.LABELS[b:GetBossName()] or "the boss", BossCmd.BUTTON[dev] or string.upper(input.LookupBinding("+use") or "E"))
	if not line then return end
	KH2Sora.OwnLine(line, "bosshint", 2) -- (2: to be done now, core/ownlines.lua SOON_MARK; gone at the last blow: cl_boss.lua)
	KH2Sora.Log("BOSS hint %d", kind)
end)

-- the Reaction slot entry, every frame (cheap: no new table unless it changed)
local function slotEntry()
	local RS = KH2Sora.ReactionSlot
	if not RS then return end
	local cmd, slot = 0, 0
	local slots = BossCmd.LIT_HELD[lit.cmd]
	if slots and KH2Sora.BossHold then
		local h = KH2Sora.BossHold(LocalPlayer())
		if h and slots[h.slot] then lit.held, lit.t = true, math.huge
		elseif lit.held then lit.held, lit.t = nil, RealTime() + (BossCmd.LIT_AFTER[lit.cmd] or 0) end
		if h and h.slot == 253 and lit.cmd == 301 then lit.held, lit.t = nil, 0 end -- (the won duel's last motion)
	end
	if waits and (made or RealTime() - waitsAt > HANG) then take(waits) end
	made = false
	if boss(true) then
		if off.rc ~= 0 then
			cmd = off.rc
		elseif off.t[1] ~= 0 and not (KH2Sora.CMenuActive and KH2Sora.CMenuActive()) then
			for i = 1, 4 do
				if not BossCmd.NOTHING[off.t[i]] then cmd, slot = off.t[i], i end
			end
		elseif off.atk ~= 0 and not (KH2Sora.CMenuActive and KH2Sora.CMenuActive()) then
			cmd, slot = off.atk, BossCmd.ATTACK
		end
	else
		off.rc, off.t[1], off.t[2], off.t[3], off.t[4], off.atk, waits = 0, 0, 0, 0, 0, 0, nil -- out / the fight is over: nothing stays
	end
	local used = cmd == 0 and lit.cmd ~= 0 and boss(true) ~= nil
	if used and RealTime() < lit.t then cmd = lit.cmd elseif used then lit.cmd, used = 0, false end
	local dim = off.dim and not used and slot == 0 or nil
	if cmd == shownCmd and slot == shownSlot and used == shownUsed and dim == shownDim then return end
	shownCmd, shownSlot, shownUsed, shownDim = cmd, slot, used, dim
	if cmd == 0 then RS.clear(RC); return end
	RS.set(RC, { text = BossCmd.NAME[cmd] or tostring(cmd), action = not used and "boss" or nil, cmd = cmd, slot = slot, keys = { use = true },
		glyph = slot == 0, dim = dim, combo = slot == 0 and KH2Sora.BossCmdRow and BossCmd.combo(KH2Sora.BossCmdRow(boss(true), cmd)) or nil })
end
KH2Sora.BossSlotEntry = slotEntry -- tests
hook.Add("Think", "kh2sora_bosshud", slotEntry)

-- KH2's prompt on him while a reaction command is offered (BossCmd.MARK), as the lock-on marks are drawn (cl_lockmark.lua): the player's own art,
-- one size whatever the distance (D-HUD-56). A HUD without the marks: none
local HudLayout, HudSeq = include("kh2sora/core/hudlayout.lua"), include("kh2sora/core/hudseq.lua")
local HALF = include("kh2sora/core/lockmark.lua").SCALE -- the marks' size; "PUSH!" and the button are in the HUD's (FOOTAGE)
local HudData = include("kh2sora/core/huddata.lua")
local mark = { mode = nil, seq = HudSeq.new(0), art = nil } -- mode "on" | "off"; art = the build's HUD data, ready = the signs made ready in it
hook.Add("HUDPaint", "kh2sora_boss_rcmark", function()
	local b, D = boss(true), BossCmd.MARK[off.rc]
	if b and off.rc == BossCmd.GOES_ON and b.GetBodyBits and bit.band(b:GetBodyBits(), Actor.NOLOCK) ~= 0 then D = nil end -- (the enemy the hold began with is dead: nothing there to show it on)
	if not b or not (KH2Sora.HudOn and KH2Sora.HudOn() and KH2Sora.Hud.mark) or KH2Sora.AbilMenuOpen and KH2Sora.AbilMenuOpen() then
		mark.mode = nil
		return
	end
	if mark.art ~= KH2Sora.Hud.data then mark.art, mark.ready = KH2Sora.Hud.data, {} end
	if D and mark.art and not mark.ready[D] then
		mark.ready[D] = true
		if D.push then HudData.split_prompt(mark.art, "mark", D, HALF) end -- (a PS2-disc build's burst has a button and "PUSH!" of its own: D-HUD-56)
		if D.curve then for _, k in ipairs({ "on", "off", "push" }) do if D[k] then HudSeq.exact(mark.art, "mark", D[k]) end end end
	end
	if D and (mark.mode ~= "on" or mark.def ~= D or mark.ent ~= b) then -- (another command's sign, or another enemy's: EXE ends the old one and starts the new one)
		mark.mode, mark.def, mark.ent = "on", D, b
		HudSeq.restart(mark.seq, D.on)
	elseif not D and mark.mode == "on" then
		mark.mode = "off"
		HudSeq.restart(mark.seq, mark.def.off)
	elseif mark.mode then
		HudSeq.advance(mark.seq, FrameTime())
	end
	if not mark.mode then return end
	if mark.mode == "on" then mark.far = off.far end
	if IsValid(mark.ent) then b = mark.ent end -- (it goes where it was)
	local d = KH2Sora.Hud.data
	local f = HudSeq.frame(d, "mark", mark.seq)
	if mark.mode == "off" and mark.seq.done then mark.mode = nil; return end
	local at, pos = mark.def.at, nil
	if mark.far then
		local x, y, z = BossCmd.mark_at(places, KH2Sora.BossDrawnTime and KH2Sora.BossDrawnTime() or CurTime())
		pos = x and Vector(x, y, z)
	elseif at and KH2Sora.BossPlace then
		local p, yaw = KH2Sora.BossPlace(b)
		local s, c = math.sin(math.rad(yaw)), math.cos(math.rad(yaw))
		pos = p + Vector(Units.khcm_to_u(at[3] * c - at[1] * s), Units.khcm_to_u(at[3] * s + at[1] * c), Units.khcm_to_u(at[2]))
	else pos = KH2Sora.BossMarkPos and KH2Sora.BossMarkPos(b) end
	local sc = pos and pos:ToScreen()
	if not (sc and sc.visible) then return end
	local L = HudLayout.frame(ScrW(), ScrH())
	local unit = L.unit
	KH2Sora.HudDraw.ux = L.ux * HALF
	KH2Sora.HudDraw.part("mark", mark.seq.ag, f, sc.x, sc.y, unit * HALF)
	KH2Sora.HudDraw.ux = L.ux
	if mark.mode == "on" and mark.def.push then
		if KH2Sora.CMenuRcGlyph then KH2Sora.CMenuRcGlyph(sc.x, sc.y, mark.def.button) end
		KH2Sora.HudDraw.part("mark", mark.def.push, f, sc.x, sc.y, unit) -- (as long as the first: one clock)
	end
	KH2Sora.HudDraw.ux = nil
end)
