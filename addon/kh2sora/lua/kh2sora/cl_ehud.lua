-- KH2's enemy HP bar for the target the local Sora locked, top right (HUD plan H3 task 20; pure part core/ehud.lua, the
-- health comes from sv_ehud.lua). Only while KH2Sora.HudOn() (kh2sora_feature_hud 1, the bake, alive Sora).
-- Drawn when the last message is about the entity LockTarget names right now and Ehud.shows still says yes (asked every
-- frame: PvP switched off or a duel over takes it away at once). Everything hangs on ag 38's anchor (498, 31; side
-- "right"), in KH2's order (EXE): the right end and label (ag 38), the faint strip of the bars behind (42, only on
-- the top bar), the dark back as long as the bar (39), its left cap (40), the red ghost (41), the green (43), then the pips
-- right to left (EXE): an empty one per bar behind the top one (45), green while full (44), red when just lost (46).
-- The ghost's and the lost pips' whole timing (bright, steady, fade) is in the art: HudSeq plays it.
-- A bake without these groups: no bar, "HUD enemy bar off: no art in the hud bake (ag <n>)" once.
-- KH2Sora.EhudTarget() -> entity index | 0, hp, max of the last message.
-- Log (kh2sora_debug_hud 1, on a change): "EHUD target=%s hp=%d max=%d bars=%d len=%d" / "EHUD none".
-- No garbage per frame: the state and view tables are reused, the quads memoised (cl_hud.lua HudDraw.part).
if not CLIENT then return end
KH2Sora = KH2Sora or {}

local Ehud = include("kh2sora/core/ehud.lua")
local HudData = include("kh2sora/core/huddata.lua")
local HudLayout = include("kh2sora/core/hudlayout.lua")
local HudSeq = include("kh2sora/core/hudseq.lua")
local Params = include("kh2sora/core/params.lua")
assert(Ehud and HudData and HudLayout and HudSeq and Params, "kh2sora: a HUD core file did not load")

local cvPvp = GetConVar("kh2sora_pvp")
local cvDebug = GetConVar("kh2sora_debug_hud")
local AG = Params.hudEnemyAg.value[1]
local SEQ = "gauge"
local ART = { AG.frame, AG.back, AG.cap, AG.ghost, AG.second, AG.fill, AG.pip, AG.pip_off, AG.pip_lost }
local TEXT_X = 11 -- the animation group row's text_x (huddata.py cols.agroup)

local got = { id = 0, hp = 0, max = 0 } -- the last message
local st, view = {}, {}
local ghostSt = HudSeq.new(AG.ghost)
local artOf, artOk = nil, false -- the bake the art was looked up in
local shown = false

function KH2Sora.EhudTarget() return got.id, got.hp, got.max end

net.Receive("kh2sora_ehud", function()
	got.id = net.ReadUInt(13)
	got.hp = net.ReadInt(32)
	got.max = net.ReadInt(32)
end)

local function dbg(...)
	if cvDebug and cvDebug:GetBool() then KH2Sora.Log(...) end
end

local function hasArt(d)
	if d ~= artOf then
		local why
		artOf = d
		artOk, why = HudData.has(d, SEQ, ART)
		if not artOk then KH2Sora.Log("HUD enemy bar off: no art in the hud bake (%s)", why) end
	end
	return artOk
end

-- the entity to show and its record ({ id, hp, max }), or nil
local boss = { id = 0, hp = 0, max = 0 }
local function target()
	if not KH2Sora.HudOn() or not hasArt(KH2Sora.Hud.data) then return nil end
	if KH2Sora.AbilMenuOpen and KH2Sora.AbilMenuOpen() then return nil end -- H4: the Abilities page is over it
	-- plan 3 Task 5: a boss fight's bar (cl_bosshud.lua KH2Sora.BossBar: his fighters only, spec 4.4), whatever is locked.
	-- GUESS: the same bar as an enemy's (ag 38..46), KH2's boss bar not looked at side by side yet
	if KH2Sora.BossGrip and KH2Sora.BossGrip() then return nil end
	if KH2Sora.BossBar then
		local b, hp, max = KH2Sora.BossBar()
		if b then
			boss.id, boss.hp, boss.max = b:EntIndex(), hp, max
			return b, boss
		end
	end
	if got.id == 0 then return nil end
	local me = LocalPlayer()
	local ent = me.GetLockTarget and me:GetLockTarget() or NULL
	if not IsValid(ent) or ent:EntIndex() ~= got.id then return nil end
	local kind = Ehud.kind(ent)
	if not Ehud.shows(kind, cvPvp and cvPvp:GetBool() and not (KH2Sora.BossFriends and KH2Sora.BossFriends(me, ent)), kind == "player" and KH2Sora.DuelCanHit(me, ent)) then return nil end
	return ent, got
end

local layoutW, layoutH, layout = nil, nil, nil
local pipRow = {}
local function drawPips(ox, oy, u, _, pips, on)
	local part = KH2Sora.HudDraw.part
	local step = HudData.agroup(KH2Sora.Hud.data, SEQ, AG.pip_off)[TEXT_X]
	for i = 0, pips - 1 do -- in KH2's order: neighbours overlap by 2 units
		part(SEQ, AG.pip_off, 0, ox, oy, u, 1, -step * i)
		if i < on then part(SEQ, AG.pip, 0, ox, oy, u, 1, -step * i) end
	end
end

hook.Add("HUDPaint", "kh2sora_ehud", function()
	local ent, rec = target()
	if not ent then
		if shown then
			shown = false
			Ehud.reset(st)
			dbg("EHUD none")
		end
		return
	end
	shown = true
	local ev = Ehud.track(st, rec.id, rec.hp, rec.max)
	if ev == "hit" then HudSeq.restart(ghostSt, AG.ghost) end
	local d = KH2Sora.Hud.data
	local gf = 0
	if st.ghost then
		gf = HudSeq.frame(d, SEQ, ghostSt)
		if not HudSeq.quads(d, SEQ, AG.ghost, gf)[1] then Ehud.ghost_end(st) end -- past its last frame (90; it waits at 100)
		HudSeq.advance(ghostSt, FrameTime())
	end
	local v = Ehud.view(st, view, rec == boss)
	if ev and cvDebug and cvDebug:GetBool() then
		dbg("EHUD target=%s hp=%d max=%d bars=%d len=%d", tostring(ent), st.hp, st.max, v.bars, v.len)
	end
	local w, h = ScrW(), ScrH()
	if w ~= layoutW or h ~= layoutH then layoutW, layoutH, layout = w, h, HudLayout.frame(w, h) end
	local HudDraw = KH2Sora.HudDraw
	local u, part = layout.unit, HudDraw.part
	local ox, oy = HudLayout.px(layout, 0, KH2Sora.TrinityBarDrop and KH2Sora.TrinityBarDrop() or 0, "right") -- (lower while Trinity's gauge is over it)
	HudDraw.ux = layout.ux
	local an = part(SEQ, AG.frame, 0, ox, oy, u)
	if not an then HudDraw.ux = nil return end
	ox, oy = ox + an.x * layout.ux, oy + an.y * u
	if v.second then part(SEQ, AG.second, 0, ox, oy, u) end
	-- the back, ghost and green are 100 units long in the art, their right ends at the anchor less their length
	part(SEQ, AG.back, 0, ox, oy, u, v.len / 100, -v.len)
	part(SEQ, AG.cap, 0, ox, oy, u, 1, -v.len)
	if v.ghost then part(SEQ, AG.ghost, gf, ox, oy, u, v.ghost / 100, -v.ghost) end
	if v.fill > 0 then part(SEQ, AG.fill, 0, ox, oy, u, v.fill / 100, -v.fill) end
	if v.pips > 0 then
		local step = HudData.agroup(d, SEQ, AG.pip_off)[TEXT_X]
		HudDraw.keep(pipRow, v.pips, v.pips_on, ox, oy, u, drawPips) -- the row as one: up to 16 of them, the same until one goes
		for i = v.pips_on, math.min(v.pips, v.pips_lost) - 1 do part(SEQ, AG.pip_lost, gf, ox, oy, u, 1, -step * i) end
	end
	HudDraw.ux = nil
end)
