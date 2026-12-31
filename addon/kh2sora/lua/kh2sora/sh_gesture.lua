-- KH2's gestures, both realms: who may, what the Move hook gives to and takes from core/gesture.lua (the rules), what sh_anim.lua draws. The server's half: sv_gesture.lua.
-- Switch kh2sora_feature_gestures (0): off, nobody starts one and who is in one stands again at once.
--   KH2Sora.GestureOf(ply) -> id, out | nil     the gesture he is in (out: he is getting up), from the networked state, for every player ; also a late joiner's
--   KH2Sora.GestureHostLacks() -> bool          the server's build has none: nobody can, whatever this PC has
--   KH2Sora.GestureState(ply) -> s              for core/gesture.lua Gesture.can: may he now? The server asks the same in his step, and its word counts
--   KH2Sora.GestureAsk(id)                      client: he wants it ; the one he is in: he ends it. Goes out as a press in his commands (core/presshold.lua), so his own PC
--                                               starts and ends it in the same command as the server, whatever the ping
--   KH2Sora.TakeGesture() -> press | 0          client: once, cl_input.lua's sender
--   KH2Sora.GesturePick(anim, t) -> pick parts  sh_anim.lua: what plays then ; anim = KH2Sora.GestureAnim(ply)
-- For sh_move.lua: GestureLatch (the press, kept until a step takes it), GestureInput (before a step), GestureAfter (after it)
-- No NetworkVar of its own: mode "idle", KS_atk below 0 = which (Gesture.pack), ModeGFR = since when. NW2Float kh2sora_gest_hit = when he was hit last (sv_gesture.lua)
-- Log (kh2sora_debug_move 1): "GESTURE on|out|off|refused ply= id=|why= cmd="
KH2Sora = KH2Sora or {}
local Gesture = include("kh2sora/core/gesture.lua")
local Pack = include("kh2sora/core/loco_pack.lua")
assert(Gesture and Pack, "kh2sora: a core file of sh_gesture.lua did not load")
local cvOn, cvDebug = GetConVar("kh2sora_feature_gestures"), nil -- (kh2sora_debug_move: made by sh_move.lua, which loads after this file)
local IDLE, HIT, WAIT = Pack.mode_id("idle"), "kh2sora_gest_hit", 16384
local LACKS = "kh2sora_gest_nobuild"
local gen, some = {}, false -- (this realm's own build: the sequences are its own too)
KH2Sora.GenLoad:when("kh2sora/gen/gestures.lua", { mine = CLIENT }, function(t) -- (`mine` is a client's word: a server reads its own anyway)
	gen = Gesture.check(t)
	some = next(gen) ~= nil
	if SERVER then SetGlobalBool(LACKS, not some) end
	if SERVER and not some then KH2Sora.Log("GESTURES not in this build: nobody can start one (run Setup again)") end
end)

function KH2Sora.GestureHostLacks() return GetGlobalBool(LACKS, false) end
function KH2Sora.GesturesOn() return cvOn ~= nil and cvOn:GetBool() end
local function number(ply)
	if not ply.GetKS_atk then return nil end
	local v = ply:GetKS_atk()
	if v >= 0 or ply:GetMode() ~= IDLE or not KH2Sora.IsSora(ply) then return nil end
	return Gesture.unpack(v)
end
function KH2Sora.GestureOf(ply)
	local n, out = number(ply)
	if n then return Gesture.LIST[n].id, out end
end

local F = {} -- (one table, used again each time)
local function facts(ply, form)
	local s = F
	for k in pairs(s) do s[k] = nil end
	s.on, s.build, s.sora = KH2Sora.GesturesOn(), some, KH2Sora.IsSora(ply) and ply.GetKS_y ~= nil
	if not s.on or not s.sora then return s end
	s.alive = ply:Alive() and not (KH2Sora.DownT0 and KH2Sora.DownT0(ply) > 0)
	s.seat = ply:InVehicle()
	s.held = KH2Sora.BossHeld ~= nil and KH2Sora.BossHeld(ply) > 0
	s.form = form ~= 0
	s.duel = KH2Sora.DuelOpp ~= nil and KH2Sora.DuelOpp(ply) ~= nil
	s.fight = KH2Sora.InBossFight ~= nil and KH2Sora.InBossFight(ply)
	local on = ply:GetGroundEntity()
	s.tram = IsValid(on) and on.kh2sora_towntram ~= nil and on.kh2sora_towntram ~= false
	local t = ply:GetNW2Float(HIT, 0)
	s.hit = t > 0 and CurTime() - t < Gesture.HIT
	s.busy = KH2Sora.TownPassing ~= nil and KH2Sora.TownPassing(ply) and true or false
	return s
end
local HURT = { flinch = true, airflinch = true, blow = true, blowland = true }
function KH2Sora.GestureState(ply)
	local s = facts(ply, ply.GetKS_form and (ply:GetKS_form() ~= 0 and ply:GetKS_form() or ply:GetKS_drive_to()) or 0)
	if not s.on or not s.sora then return s end
	local way = KH2Sora.EngineWay and KH2Sora.EngineWay(ply)
	s.board = KH2Sora.BoardMode ~= nil and KH2Sora.BoardMode(ply) ~= nil
	s.water = way == "water" or KH2Sora.EngineWet ~= nil and KH2Sora.EngineWet(ply)
	s.ladder = way ~= nil and way ~= "water"
	s.fly = ply:GetMoveType() ~= MOVETYPE_WALK
	local st = KH2Sora.DriveState and KH2Sora.DriveState(ply)
	if st then
		s.air, s.hit = not st.grounded, s.hit or HURT[Pack.mode_name(ply:GetMode())] == true
		local m = Pack.mode_name(ply:GetMode()) -- (st.free takes walking, running and landing too; Gesture.step does not)
		s.move = m == "walk" or m == "run"
		s.busy = s.busy or not st.free or m ~= "idle"
	else s.busy = true end
	return s
end

-- ---------------------------------------------------------------- the Move hook's
-- press = this command's (0: none, or counted before), kept = what waits since the last step, n = the steps of this tick -> what KS_cast_latch keeps of it ; cl.gest = for the first step
local ATTACKS -- another weapon's attack: that one never comes to a step (the Keyblade's does)
function KH2Sora.GestureLatch(ply, cl, press, kept, n, mv)
	if not KH2Sora.GesturesOn() then return 0 end
	local ask = Gesture.of_press(press) or kept
	ATTACKS = ATTACKS or bit.bor(IN_ATTACK, IN_ATTACK2, IN_BULLRUSH)
	if ply:GetKS_atk() < 0 and mv:KeyDown(ATTACKS) and number(ply) and not KH2Sora.HasKeyblade(ply) then ask = Gesture.CUT end
	if n > 0 then
		cl.gest = ask > 0 and ask or nil
		return 0
	end
	return ask * WAIT
end
function KH2Sora.GestureInput(ply, input, s, cl)
	if not s.gest and not cl.gest then return end
	local _, why = Gesture.can(facts(ply, (s.form or 0) ~= 0 and s.form or s.drive_to or 0))
	input.gesture = { ask = cl.gest, why = why, gen = gen }
	cl.gest = nil
end
function KH2Sora.GestureAfter(ply, s)
	local ev = s.ev
	cvDebug = cvDebug or GetConVar("kh2sora_debug_move")
	if not (ev.gesture_on or ev.gesture_out or ev.gesture_off or ev.gesture_refused) or not (cvDebug and cvDebug:GetBool()) or CLIENT and not IsFirstTimePredicted() then return end
	local cmd, tag = ply:GetCurrentCommand(), SERVER and "GESTURE" or "GESTURE pred"
	local n, id = cmd and cmd:CommandNumber() or -1, ply:EntIndex()
	if ev.gesture_off then KH2Sora.Log("%s off ply=%d why=%s cmd=%d", tag, id, ev.gesture_off, n) end
	if ev.gesture_out then KH2Sora.Log("%s out ply=%d id=%s cmd=%d", tag, id, ev.gesture_out, n) end
	if ev.gesture_on then KH2Sora.Log("%s on ply=%d id=%s cmd=%d", tag, id, ev.gesture_on, n) end
	if ev.gesture_refused then KH2Sora.Log("%s refused ply=%d why=%s cmd=%d", tag, id, ev.gesture_refused, n) end
end

-- ---------------------------------------------------------------- what is drawn
function KH2Sora.GestureAnim(ply) -- -> KS_atk below 0 | nil: the name of the motion for sh_anim.lua's clocks, so a new one is a cut there
	return number(ply) and ply:GetKS_atk() or nil
end
local g = { t = 0 }
function KH2Sora.GesturePick(anim, t) -- -> seq, base, cycle, frame, blend, blend_out | nil: this build has it not
	local n, out = Gesture.unpack(type(anim) == "number" and anim or 0)
	if not n then return nil end
	g.id, g.out = Gesture.LIST[n].id, out
	local seq, frame, _, part, blend = Gesture.at(g, t, gen)
	if not seq then return nil end
	return Gesture.variant(seq, blend), seq, frame / part.len, frame, blend, gen[g.id].blend_out
end

KH2Sora.GestureVariant = Gesture.variant

if SERVER then return end
local want = 0
function KH2Sora.GestureAsk(id)
	local n = Gesture.number(id)
	if not n then return end
	local now, out = KH2Sora.GestureOf(LocalPlayer())
	want = Gesture.press(now == id and not out and "stop" or n)
end
function KH2Sora.TakeGesture()
	local w = want
	want = 0
	return KH2Sora.GesturesOn() and w or 0
end
