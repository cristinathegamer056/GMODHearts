-- Trinity Limit alone on the server: its MP, not hurt, its end whatever happens. The moves are predicted (core/trinmove.lua, sh_trinity.lua), its ten hits are sv_combat.lua's own
-- (gen/blade.lua a870; a target once per window and swing, every Break a new swing). Off (kh2sora_feature_trinity 0): nothing runs.
--   All MP at the start, MP Charge begins and stands still for the whole Limit, gaps included (KH2Sora.MPPause: EXE, as Limit Form's)
--   KH2Sora.TrinityHolds(ply) -> bool     he is in it: nobody hurts him (EXE sets +0x126 bit 0, EXE clear it) ; false once it is longer on the
--     server's clock than it can be: his client stands still or runs slow (sv_limit.lua STALE_GRACE)
--     KH2Sora.TrinityStale(ply) -> bool: that ; sv_limit.lua LimitStale asks it for his invulnerable frames
--   KH2Sora.TrinityStep(ply, s)           sh_move.lua, after each server step of it
-- Logs: kh2sora: TRINITY start ply=%d target=%s mp=%d | TRINITY break ply=%d pass=%d time=%.1f | TRINITY stop ply=%d | TRINITY refused ply=%d why=%s |
--   TRINITY end ply=%d why=done|stop|off|weapon|duel|form|reset|death|become passes=%d
if not SERVER then return end
KH2Sora = KH2Sora or {}
local Trinity = include("kh2sora/core/trinity.lua")
local Pack = include("kh2sora/core/loco_pack.lua")
local Clock = include("kh2sora/core/clock.lua")
assert(Trinity and Pack and Clock, "kh2sora: a core file of sv_trinity.lua did not load")

local MODE, GRACE = Pack.mode_id("trinity"), 0.1 -- s (ours: sv_limit.lua STALE_GRACE)
local running = {} -- ply -> { passes, till = when its motion, or the gap after it, must be over }
local function serverTime() return engine.TickCount() * engine.TickInterval() end -- (CurTime is the client's inside a Move)
local function idx(ply) return ply:EntIndex() end

function KH2Sora.TrinityHolds(ply)
	local r = running[ply]
	return r ~= nil and ply.GetMode ~= nil and ply:GetMode() == MODE and serverTime() <= r.till + GRACE
end
function KH2Sora.TrinityStale(ply)
	local r = running[ply]
	return r ~= nil and ply:GetMode() == MODE and serverTime() > r.till + GRACE
end

local function ended(ply, why)
	local r = running[ply]
	if not r then return end
	running[ply] = nil
	KH2Sora.MPPause(ply, false)
	KH2Sora.Log("TRINITY end ply=%d why=%s passes=%d", idx(ply), tostring(why), r.passes)
end

function KH2Sora.TrinityStep(ply, s)
	local ev, st = s.ev, s.trin
	if ev.trin_refused then KH2Sora.Log("TRINITY refused ply=%d why=%s", idx(ply), tostring(ev.trin_refused)) end
	if ev.trin_start then
		ended(ply, "reset") -- (one that is still written here: his state was made new meanwhile)
		KH2Sora.MPSpend(ply, Trinity.COST, "trinity")
		KH2Sora.MPPause(ply, true)
		running[ply] = { passes = 1 }
		local m = KH2Sora.MPOf(ply)
		KH2Sora.Log("TRINITY start ply=%d target=%s mp=%d", idx(ply), tostring(ev.trin_start.id or "spot"), m and m.mp or 0)
	end
	local r = running[ply]
	if not r then return end
	if ev.trin_brk then
		r.passes = r.passes + 1
		KH2Sora.Log("TRINITY break ply=%d pass=%d time=%.1f", idx(ply), r.passes, st and st.time or 0)
	end
	if ev.trin_start or ev.trin_brk then r.till = serverTime() + Trinity.FRAMES / Clock.GFR_PER_SECOND end
	if ev.trin_gap and st then r.till = serverTime() + st.time / st.rate / Clock.GFR_PER_SECOND end
	if ev.trin_stop then KH2Sora.Log("TRINITY stop ply=%d", idx(ply)) end
	if ev.trin_end then ended(ply, ev.trin_end) end
end

hook.Add("Tick", "kh2sora_trinity", function()
	for ply in pairs(running) do -- ended outside a step
		if not IsValid(ply) then
			running[ply] = nil
		elseif not ply:Alive() then
			ended(ply, "death")
		elseif not KH2Sora.IsSora(ply) then
			ended(ply, "become")
		elseif ply:GetMode() ~= MODE then -- held by a boss, beaten, in water, a vehicle
			ended(ply, "reset")
		end
	end
end)
hook.Add("PlayerDisconnected", "kh2sora_trinity", function(ply) running[ply] = nil end)
