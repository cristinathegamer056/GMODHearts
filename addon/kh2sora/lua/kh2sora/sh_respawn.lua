-- The press that brings a dead Sora back is no move of his new life (decided, 2026-12-28: "when you die and respawn ... sora jumps"). Any controller button is GMod's
-- respawn key (cl_comfort.lua: +jump, in every second command until this client sees him live), and a click or the space bar goes on being held. So from his spawn after a
-- death those keys are taken out of his commands until none of them has been down for a few in a row (core/respawn.lua quiet). On both sides: the server knows of
-- his life first, the client foresees his moves. The pad's own buttons: cl_comfort.lua. Beaten by a boss (sv_soradown.lua): this too, the spawn is the same
KH2Sora = KH2Sora or {}
local Respawn = include("kh2sora/core/respawn.lua")
assert(Respawn, "kh2sora: respawn.lua did not load")

local KEYS = bit.bor(IN_ATTACK, IN_ATTACK2, IN_JUMP, IN_SPEED, IN_BULLRUSH) -- swing, magic, jump, roll and guard, a weapon's own attack
local weak = { __mode = "k" }
local died, quiet = setmetatable({}, weak), setmetatable({}, weak)
local wasSora = false -- client: in the last command in which he lived (his new life starts without the class, it comes a few commands later)

if SERVER then
	hook.Add("PostPlayerDeath", "kh2sora_respawn", function(p) died[p] = true end)
	hook.Add("PlayerSpawn", "kh2sora_respawn", function(p)
		quiet[p] = died[p] and p.kh2sora_want and Respawn.hush() or nil
		died[p] = nil
	end)
end

hook.Add("StartCommand", "kh2sora_respawn", function(p, cmd)
	if CLIENT then
		if p ~= LocalPlayer() or cmd:CommandNumber() == 0 then return end
		if not p:Alive() then died[p] = true return end
		if died[p] then died[p], quiet[p] = nil, wasSora and Respawn.hush() or nil end
		if not quiet[p] then wasSora = KH2Sora.IsSora(p) end
	end
	local st = quiet[p]
	if not st then return end
	local b = cmd:GetButtons()
	local drop = bit.band(b, KEYS)
	if Respawn.quiet(st, drop ~= 0) then quiet[p] = nil end
	if drop ~= 0 then cmd:SetButtons(bit.band(b, bit.bnot(drop))) end
end)
-- The engine lets the dead think, and spawns him, inside the very command that has the press: behind its StartCommand, before its move. That move is his new life's first and has the
-- press still (seen live 2026-12-28: "RESET reason=spawn", then the same command's move, then the jump)
hook.Add("SetupMove", "kh2sora_respawn", function(p, mv)
	if quiet[p] then mv:SetButtons(bit.band(mv:GetButtons(), bit.bnot(KEYS))) end
end)
