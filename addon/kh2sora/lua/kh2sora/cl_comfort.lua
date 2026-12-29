-- Two comforts of ours (user 2026-12-16), client:
--   * dead as Sora: any controller button is GMod's respawn press (core/respawn.lua)
--   * "Become Sora" is remembered on this PC: data/kh2sora/was_sora.txt, written at once (a crash does not lose it); the next game turns Sora on by itself (core/remember.lua).
--     Not in a test copy started with -Live (kh2sora_live_enable 1): its files say themselves who is Sora.
-- Logs: "kh2sora: REMEMBER become", "kh2sora: REMEMBER saved=0|1".
if not CLIENT then return end
local Respawn = include("kh2sora/core/respawn.lua")
local Remember = include("kh2sora/core/remember.lua")
local SoraDown = include("kh2sora/core/soradown.lua")
assert(Respawn and Remember and SoraDown, "kh2sora: a comfort core file did not load")

local TRIGGER = 0.5 -- L2 / R2 pressed this far = a button (as cl_input.lua's R2_HELD)
local dead, wasSora = Respawn.new(), false
local Gate = include("kh2sora/core/padgate.lua")
local lay = false -- he was dead in the last command

hook.Add("CreateMove", "kh2sora_respawn", function(cmd)
	if cmd:CommandNumber() == 0 then return end -- a scratch command, never sent
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local alive = ply:Alive()
	local back = alive and lay and wasSora -- (asked before IsSora: his new life starts without the class, it comes a few commands later)
	lay = not alive
	if alive then wasSora = KH2Sora.IsSora(ply) end
	if not wasSora and not back then return end
	local live = KH2Sora.GetLiveInput and KH2Sora.GetLiveInput()
	local nopad = GetConVar("kh2sora_debug_nopad")
	local pad = not live and not (nopad and nopad:GetBool()) and KH2Sora.Pad and KH2Sora.Pad.Read() or nil
	local held = live and live.buttons or pad and pad.buttons or 0
	if pad and held == 0 and ((pad.l2 or 0) >= TRIGGER or (pad.r2 or 0) >= TRIGGER) then held = 1 end
	-- alive again: the button that did it is not the game's until he lets go of it (sh_respawn.lua has the keys)
	if back and held ~= 0 and KH2Sora.PadGate and not KH2Sora.PadGate.on then Gate.close(KH2Sora.PadGate, held) end
	local down = KH2Sora.DownT0 ~= nil and KH2Sora.DownT0(ply) > 0 -- D-BOSS-80
	if Respawn.step(dead, not alive or down, held, RealTime(), down and SoraDown.WAIT / 60 or nil) then cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_JUMP)) end
end)

local FILE = "kh2sora/was_sora.txt"
local mem
timer.Create("kh2sora_remember", 0.5, 0, function()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local live = GetConVar("kh2sora_live_enable")
	if live and live:GetBool() then return end
	if KH2Sora.CanBeSora and not KH2Sora.CanBeSora() then return end -- a game mode without him (sh_player_class.lua): not asked, not forgotten
	mem = mem or Remember.new(string.Trim(file.Read(FILE, "DATA") or "") == "1")
	local what = Remember.step(mem, KH2Sora.IsSora(ply), ply:Alive(), RealTime())
	if what == "become" then
		KH2Sora.Log("REMEMBER become")
		RunConsoleCommand("kh2sora_become", "1")
	elseif what then
		file.CreateDir("kh2sora")
		file.Write(FILE, what == "save1" and "1" or "0")
		KH2Sora.Log("REMEMBER saved=%d", what == "save1" and 1 or 0)
	end
end)
