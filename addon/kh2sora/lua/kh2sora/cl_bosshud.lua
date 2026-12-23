-- A boss fight on the HUD, client (plan 3 Task 5; spec our notes 4.4,
-- rule 8). Off with kh2sora_feature_bosses 0: every function below answers nil / false, no entry, no hook work.
-- The pure part is core/bosscmd.lua (who gets what is the server's: core/bossrun.lua + sv_boss.lua).
--
-- What the server says:
--   NW2Entity "kh2sora_boss" on a player = the boss he fights; NULL = not a fighter, or out (rule 5: dead, left, ring,
--     model). A watcher has none: no bar, no command, no menu override (spec 4.4: the boss's HP bar is for fighters only).
--   the boss entity's NetworkVars BossHp / BossHpMax (entities/kh2sora_boss.lua): his group HP (rule 6).
--   net "kh2sora_boss_offer" (only to that fighter, when it changed): 5 x UInt(16) = the reaction command (0 = none) and
--     the four command-menu rows of his override (all 0 = none) (core/bosscmd.lua BossCmd.view).
-- What this file gives:
--   KH2Sora.BossBar() -> ent, hp, max | nil   cl_ehud.lua draws KH2's enemy bar for him (BossCmd.hud_shows)
--   KH2Sora.BossGrip() -> bool   he hangs on the local player now: cl_ehud.lua and cl_lockmark.lua draw nothing
--   KH2Sora.BossTop() -> { id1..id4 }, { text1..text4 } | nil   cl_cmenu.lua: the top rows are his (core/cmenu.lua st.boss_top)
--   the Reaction slot entry "boss_rc" (cl_reaction.lua, priority over the others): his reaction command (Reversal, ...),
--     action "boss"; cl_input.lua presses it with Triangle / E. Without KH2's command menu (kh2sora_feature_hud 0 or no
--     menu art: KH2Sora.CMenuActive false) an override's usable row (not 104 "?") shows there too, with its row number
--     (ours: the menu it belongs in is not drawn; KH2 has no such fallback).
--   KH2Sora.BossCmdPress(cmd, slot, src) -> bool   net "kh2sora_boss_cmd" (UInt(16) cmd, UInt(3) slot: 0 = the reaction
--     slot, 1..4 = the row); the server checks it (BossCmd.take). The same one at most once per RESEND (the server takes only an offered
--     command, so a repeat is refused there anyway).
-- Log: "kh2sora: BOSS press cmd=<id> slot=<n> (<src>)" (always: a press is rare); "kh2sora: BOSS offer <rc> <t1..t4>"
--   (kh2sora_debug_boss 1).
-- Texts: BossCmd.NAME (KH2's English names, PUBLIC; DATA sys.bar ids in core/bosscmd.lua); the bake has no label for them.
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local NetEnd = include("kh2sora/core/netend.lua") -- how a net message ends and goes
local BossCmd = include("kh2sora/core/bosscmd.lua")
local Actor = include("kh2sora/core/actor.lua")

local cvOn = GetConVar("kh2sora_feature_bosses")
local cvDebug = GetConVar("kh2sora_debug_boss")
local NW = "kh2sora_boss"
local RESEND = 0.2 -- s between two presses (ours)
local RC = "boss_rc"

local off = { rc = 0, t = { 0, 0, 0, 0 } }
local names = { "", "", "", "" }
local sent, sentCmd, sentSlot = -1, 0, 0
local shownCmd, shownSlot, shownUsed = 0, 0, false
local lit = { cmd = 0, t = -1 } -- the command used last: in the slot until t (RealTime)

local function boss()
	if not (cvOn and cvOn:GetBool()) then return nil end
	local me = LocalPlayer()
	if not IsValid(me) or not me.GetNW2Entity then return nil end
	local b = me:GetNW2Entity(NW, NULL)
	if not IsValid(b) then return nil end
	return b
end

-- he is attached to this player (clash, The End, the take-back until the press): nobody is a target then (EXE), so KH2 shows no
-- gauge and no lock-on mark (cl_lockmark.lua)
function KH2Sora.BossGrip()
	local b, me = boss(), LocalPlayer()
	return b ~= nil and me.GetNW2Int ~= nil and me:GetNW2Int("kh2sora_cap", 0) > 0 and Actor.attached(b)
end

function KH2Sora.BossBar()
	local b = boss()
	if not BossCmd.hud_shows({ feature = true, fighter = b ~= nil, in_fight = b ~= nil, state = b and "on" or nil }) then
		return nil
	end
	local max = b.GetBossHpMax and b:GetBossHpMax() or 0
	if max <= 0 then return nil end
	return b, math.max(0, KH2Sora.BossHpDrawn and KH2Sora.BossHpDrawn(b) or b:GetBossHp()), max -- (falls with the hit he is drawn in)
end

function KH2Sora.BossTop()
	if off.t[1] == 0 or not boss() then return nil end
	for i = 1, 4 do names[i] = BossCmd.NAME[off.t[i]] or tostring(off.t[i]) end
	return off.t, names
end

function KH2Sora.BossCmdPress(cmd, slot, src)
	if not cmd or cmd <= 0 or not boss() then return false end
	slot = slot or 0
	if cmd == sentCmd and slot == sentSlot and RealTime() - sent < RESEND and RealTime() >= sent then return false end
	sent, sentCmd, sentSlot = RealTime(), cmd, slot
	net.Start("kh2sora_boss_cmd")
	net.WriteUInt(cmd, 16)
	net.WriteUInt(slot, 3)
	NetEnd.server()
	if slot == 0 and KH2Sora.CMenuRcUsed then KH2Sora.CMenuRcUsed() end -- KH2's slot flashes
	if slot == 0 then lit.cmd, lit.t = cmd, RealTime() + BossCmd.LIT end
	KH2Sora.Log("BOSS press cmd=%d slot=%d (%s)", cmd, slot, tostring(src))
	return true
end

net.Receive("kh2sora_boss_offer", function()
	off.rc = net.ReadUInt(16)
	for i = 1, 4 do off.t[i] = net.ReadUInt(16) end
	if cvDebug and cvDebug:GetBool() then
		KH2Sora.Log("BOSS offer %d %d,%d,%d,%d", off.rc, off.t[1], off.t[2], off.t[3], off.t[4])
	end
end)

-- the Reaction slot entry, every frame (cheap: no new table unless it changed)
local function slotEntry()
	local RS = KH2Sora.ReactionSlot
	if not RS then return end
	local cmd, slot = 0, 0
	if boss() then
		if off.rc ~= 0 then
			cmd = off.rc
		elseif off.t[1] ~= 0 and not (KH2Sora.CMenuActive and KH2Sora.CMenuActive()) then
			for i = 1, 4 do
				if not BossCmd.NOTHING[off.t[i]] then cmd, slot = off.t[i], i end
			end
		end
	else
		off.rc, off.t[1], off.t[2], off.t[3], off.t[4] = 0, 0, 0, 0, 0 -- out / the fight is over: nothing stays
	end
	local used = cmd == 0 and lit.cmd ~= 0 and boss() ~= nil
	if used and RealTime() < lit.t then cmd = lit.cmd elseif used then lit.cmd, used = 0, false end
	if cmd == shownCmd and slot == shownSlot and used == shownUsed then return end
	shownCmd, shownSlot, shownUsed = cmd, slot, used
	if cmd == 0 then RS.clear(RC); return end
	RS.set(RC, { text = BossCmd.NAME[cmd] or tostring(cmd), action = not used and "boss" or nil, cmd = cmd, slot = slot, keys = { use = true },
		glyph = slot == 0 })
end
KH2Sora.BossSlotEntry = slotEntry -- tests
hook.Add("Think", "kh2sora_bosshud", slotEntry)

-- KH2's prompt on him while a reaction command is offered (BossCmd.MARK), as the lock-on marks are drawn (cl_lockmark.lua): the player's own art,
-- one size whatever the distance (D-HUD-56). A HUD without the marks: none
local HudLayout, HudSeq = include("kh2sora/core/hudlayout.lua"), include("kh2sora/core/hudseq.lua")
local HALF = include("kh2sora/core/lockmark.lua").SCALE -- the marks' size; "PUSH!" and the button are in the HUD's (FOOTAGE)
local HudData = include("kh2sora/core/huddata.lua")
local mark = { mode = nil, seq = HudSeq.new(0), art = nil } -- mode "on" | "off"; art = the build's HUD data it was made ready for
hook.Add("HUDPaint", "kh2sora_boss_rcmark", function()
	local b, D = boss(), BossCmd.MARK[off.rc]
	if not b or not (KH2Sora.HudOn and KH2Sora.HudOn() and KH2Sora.Hud.mark) or KH2Sora.AbilMenuOpen and KH2Sora.AbilMenuOpen() then
		mark.mode = nil
		return
	end
	if D and mark.art ~= KH2Sora.Hud.data then -- (a PS2-disc build's burst has a button and "PUSH!" of its own: D-HUD-56)
		mark.art = KH2Sora.Hud.data
		HudData.split_prompt(mark.art, "mark", D, HALF)
	end
	if D and mark.mode ~= "on" then
		mark.mode, mark.def = "on", D
		HudSeq.restart(mark.seq, D.on)
	elseif not D and mark.mode == "on" then
		mark.mode = "off"
		HudSeq.restart(mark.seq, mark.def.off)
	elseif mark.mode then
		HudSeq.advance(mark.seq, FrameTime())
	end
	if not mark.mode then return end
	local d = KH2Sora.Hud.data
	local f = HudSeq.frame(d, "mark", mark.seq)
	if mark.mode == "off" and mark.seq.done then mark.mode = nil; return end
	local pos = KH2Sora.BossMarkPos and KH2Sora.BossMarkPos(b)
	local sc = pos and pos:ToScreen()
	if not (sc and sc.visible) then return end
	local L = HudLayout.frame(ScrW(), ScrH())
	local unit = L.unit
	KH2Sora.HudDraw.ux = L.ux * HALF
	KH2Sora.HudDraw.part("mark", mark.seq.ag, f, sc.x, sc.y, unit * HALF)
	KH2Sora.HudDraw.ux = L.ux
	if mark.mode == "on" then
		if KH2Sora.CMenuRcGlyph then KH2Sora.CMenuRcGlyph(sc.x, sc.y, mark.def.button) end
		KH2Sora.HudDraw.part("mark", mark.def.push, f, sc.x, sc.y, unit) -- (as long as the first: one clock)
	end
	KH2Sora.HudDraw.ux = nil
end)
