-- Sora player class, the on/off toggle and the state reset. Shared (server + client).
--   player class "player_kh2sora", derived from "player_sandbox". NetworkVars (predicted with the player): the whole
--     list, names, types and slots, lives in core/netvars.lua (Mode / ModeGFR / ClockFrac / Yaw / Vel, the KS_<field>
--     copies of core/loco.lua's state, StepPos / StepPrev / DrawPos, AutoTarget / LockTarget / AutoHold). They exist only
--     while the player's class is player_kh2sora. Meanings: sh_move.lua (Mode = core/loco_pack.lua's mode id, 0 = none;
--     KH2 units, core/units.lua; "Drawn origin") and sh_target.lua. On become (and a respawn as Sora) with kh2sora_feature_combat 1 he gets the
--     Keyblade (weapon_kh2_keyblade) and holds it: logs "kh2sora: KEYBLADE given=0|1 active=<class>". Switching
--     kh2sora_feature_combat while Sora: 1 = the Keyblade + Sora's HP now; 0 = HP back to 100 and the Keyblade stripped
--     (another weapon selected first). kh2sora_hp_scale changed with combat 1: Sora's HP re-applied (full). Become 0
--     strips the Keyblade too. Logs "kh2sora: KEYBLADE stripped active=<class>".
--   KH2Sora.IsSora(ply) -> bool       (from the networked class id, works on both realms)
--   kh2sora_become 0|1                console command (server). Typed by a player: that player. From the server
--                                     console / live `console` on a dedicated server: every player.
--   1 for somebody who is Sora already changes nothing. Off and on again gives no health: he keeps his share of it (sv_combat.lua).
--   0 gives back what the server had given him: class, speeds, jump, maximum health (plain Sandbox's when nothing was kept).
--   The toggle does NOT kill the player: it swaps the class, re-applies the class's speeds/jump (no health reset),
--   runs the class Spawn and SetModel, and keeps weapons, position and velocity.
--   Sora stays Sora across death/respawn (sandbox's PlayerSpawn sets player_sandbox; the PlayerSetModel hook below
--   puts player_kh2sora back in the same spawn).
--   Reset (NetworkVars zeroed, Yaw = eye yaw): on become 1 (reason=on), become 0 (reason=off, before the class goes),
--   spawn (reason=spawn), death (reason=death), and a class change by someone else (reason=class; Sora is then off).
--   Logs: "kh2sora: BECOME 1 model=<name>" / "kh2sora: BECOME 0" / "kh2sora: RESET reason=<r> gnd=<0|1>" (gnd = on the
--   ground when it happened: 0 = mid-air).
--   Model: models/kh2sora/sora_body.mdl (Task 7) when util.IsValidModel says it exists, else the stock Kleiner model
--   (logged as model=kleiner fallback=1).
--   kh2sora_debug_speed 1 (server): logs "kh2sora: SPEED h=%.1f v=%.1f sora=%d gnd=%d" every 0.5 s for the first
--   player, horizontal / vertical speed in units/s from position deltas (not GetVelocity).
KH2Sora = KH2Sora or {}

local CLASS = "player_kh2sora"
local SORA_MODEL = "models/kh2sora/sora_body.mdl"
local FALLBACK_MODEL = "models/player/kleiner.mdl"

function KH2Sora.IsSora(ply)
	return IsValid(ply) and ply:IsPlayer() and player_manager.GetPlayerClass(ply) == CLASS
end

-- Name logged after "model=": the .mdl file name without folder and extension.
local function modelName(path)
	return string.StripExtension(string.GetFileFromFilename(path))
end

-- Every NetworkVar (fixed ones, the packed Loco state "KS_<field>", the glue's latches, the hit queue, phase 3's targets)
-- comes from core/netvars.lua, so tests/test_netvar_budget.lua counts exactly what is declared here.
local NetVars = include("kh2sora/core/netvars.lua")
assert(NetVars, "kh2sora: core/netvars.lua did not load")
KH2Sora.MOVE_VARS = NetVars.MOVE_VARS

local PLAYER = {}
PLAYER.DisplayName = "KH2 Sora"
-- GMod's own "swerve around other players" rewrites the stick of a player on the ground who touches another one. Next to KH2's
-- push-out (sh_move.lua actorPush) it left about 4% of it: two Soras in contact stood frozen until one jumped (meet_mp.live).
PLAYER.AvoidPlayers = false

function PLAYER:SetupDataTables()
	self.BaseClass.SetupDataTables(self)
	-- Task 5 hit queue: the server writes HitReact / HitKs1 / HitKs2 / HitDir (GMod world dir the hit pushes toward,
	-- z 0, unit) and bumps HitSeq (sv_hurt.lua); sh_move.lua applies a hit once when HitSeq ~= HitDone and sets
	-- HitDone (predicted, so client and server agree). Iframes is KS_iframes (packed Loco state), not a second var.
	-- Phase 3 task 8: AutoTarget / LockTarget (Entity) and AutoHold (Int, GFR left) are written in Move (sh_target.lua).
	-- Guard task 3: BlockSeq (Int) / BlockDir (Vector) = the block queue (written by the damage hook, guard task 4);
	-- sh_move.lua gives a new seq to Loco once (KS_block_done in the packed state).
	for _, v in ipairs(NetVars.list()) do
		self.Player:NetworkVar(v[1], v[2], v[3])
	end
	NetVars.direct(self.Player, FindMetaTable("Entity"))
end

local function chooseModel()
	if util.IsValidModel(SORA_MODEL) then return SORA_MODEL end
	return FALLBACK_MODEL
end

function PLAYER:SetModel()
	local path = chooseModel()
	util.PrecacheModel(path)
	self.Player:SetModel(path)
end

-- Zero the Sora NetworkVars (only call while this class's data table is still installed).
local function zeroVars(ply)
	if not ply.SetMode then return end
	-- Mode / ModeGFR / ClockFrac / AutoHold and every KS_ var (phase 3 task 12: the swing, d74 / d75, cmd_lock, the
	-- latches) back to Loco.new's values, so nothing is left in attack mode after a death / respawn / become
	for _, v in ipairs(NetVars.reset_values()) do
		local set = ply["Set" .. v[1]]
		if set then set(ply, v[2]) end
	end
	ply:SetVel(Vector(0, 0, 0))
	ply:SetYaw(ply:EyeAngles().y)
	if ply.GetHitSeq then ply:SetHitDone(ply:GetHitSeq()) end -- drop a hit still queued
	-- guard task 3: drop a block still queued (KS_guard_inv, the 80 KH frames, is 0 from reset_values); BlockDir zeroed
	if ply.GetBlockSeq then
		ply:SetKS_block_done(ply:GetBlockSeq())
		ply:SetBlockDir(Vector(0, 0, 0))
	end
	-- drive task 7 (R4): drop a Drive / Revert still queued (KS_drive_done = DriveSeq; KS_form 0 from reset_values)
	if ply.GetDriveSeq then ply:SetKS_drive_done(ply:GetDriveSeq()) end
	if ply.GetBoardQ then ply:SetBoardA(Vector(ply:GetBoardQ().x, 0, 0)) end -- the skateboard (sh_board.lua): what is asked for is dropped
	if ply.SetLockTarget then
		ply:SetLockTarget(NULL)
		ply:SetAutoTarget(NULL)
		ply:SetAutoHold(0)
	end
end

-- KH2 has no blood. The engine sprays it on every hit with DMG_SLASH (Roxas' swings, sv_boss.lua; CBasePlayer::DamageEffect)
-- and on bullets, in the player's blood colour: Sora has none, and gets his own colour back when he stops being Sora.
function KH2Sora.NoBlood(ply, on)
	if on then
		if ply.kh2sora_blood == nil then ply.kh2sora_blood = ply:GetBloodColor() end
		ply:SetBloodColor(DONT_BLEED)
	elseif ply.kh2sora_blood ~= nil then
		ply:SetBloodColor(ply.kh2sora_blood)
		ply.kh2sora_blood = nil
	end
end

-- Called (lazily, by player_manager) when the class id changed away from this class, before the new class installs
-- its data table: our NetworkVars still exist here.
function PLAYER:ClassChanged()
	local ply = self.Player
	if SERVER and IsValid(ply) and not ply.kh2sora_switching and not ply.kh2sora_spawning then
		ply.kh2sora_want = false
		KH2Sora.NoBlood(ply, false)
		if KH2Sora.DriveReset then KH2Sora.DriveReset(ply, "class") end -- drive task 7 (sv_drive.lua)
		if KH2Sora.MPReset then KH2Sora.MPReset(ply, "class") end -- magic task 1 (sv_mp.lua)
		if KH2Sora.ApplySoraHp then KH2Sora.ApplySoraHp(ply, false) end -- before the other one sets his: Sora's maximum goes
		if not ply.kh2sora_bosshp then ply.kh2sora_plainmax = nil end -- (in a fight sv_boss.lua gives it back a moment later)
		ply.kh2sora_own = nil -- nothing kept for him outlives this
		zeroVars(ply)
		KH2Sora.Log("RESET reason=class gnd=%d", ply:OnGround() and 1 or 0)
	end
end

local made = false
function KH2Sora.CanBeSora() return made end -- false: a game mode not made from Sandbox (Trouble in Terrorist Town): there is no Sora there
local function register()
	local classes = player_manager.GetPlayerClasses()
	if not classes.player_sandbox then
		KH2Sora.Log("ERROR player_sandbox missing: %s not registered (not a sandbox-derived gamemode?)", CLASS)
		return
	end
	player_manager.RegisterClass(CLASS, PLAYER, "player_sandbox")
	PLAYER.BaseClass = classes.player_sandbox
	made = true
end

-- player_manager.RegisterClass needs the base class registered first (it does not check), and lua/autorun runs
-- before the gamemode. On a Lua refresh the gamemode is already there.
if player_manager.GetPlayerClasses().player_sandbox then
	register()
else
	hook.Add("PostGamemodeLoaded", "kh2sora_player_class", register)
end

if CLIENT then return end

-- ---------------------------------------------------------------- server

-- Zero the Sora state. Only while the class is ours (the NetworkVars do not exist otherwise).
function KH2Sora.Reset(ply, reason)
	if not KH2Sora.IsSora(ply) or not ply.SetMode then return end
	if KH2Sora.DriveReset then KH2Sora.DriveReset(ply, reason) end -- drive task 7: the form ends, the queue is dropped
	if KH2Sora.ItemsReset then KH2Sora.ItemsReset(ply, reason) end -- items task 4 (sv_items.lua): one fill a life
	if KH2Sora.MPReset then KH2Sora.MPReset(ply, reason) end -- magic task 1: the MP pool goes at become 0
	zeroVars(ply)
	KH2Sora.Log("RESET reason=%s gnd=%d", reason, ply:OnGround() and 1 or 0)
end

-- The Keyblade (lua/weapons/weapon_kh2_keyblade.lua): given and held on become / a respawn as Sora, only while
-- kh2sora_feature_combat is 1 (spec 7: with another weapon out he moves as Sora but has no KH2 attack).
local KEYBLADE = "weapon_kh2_keyblade"
local cvCombat = GetConVar("kh2sora_feature_combat")
local function giveKeyblade(ply)
	if not (cvCombat and cvCombat:GetBool()) or not ply:Alive() then return end
	if not ply:HasWeapon(KEYBLADE) then ply:Give(KEYBLADE) end
	ply:SelectWeapon(KEYBLADE)
	local w = ply:GetActiveWeapon()
	KH2Sora.Log("KEYBLADE given=%d active=%s", ply:HasWeapon(KEYBLADE) and 1 or 0, IsValid(w) and w:GetClass() or "none")
end

-- Take the Keyblade away (combat switched off, become 0): another weapon first when it is out, so the player is never
-- left holding a removed weapon
local function stripKeyblade(ply)
	if not ply:HasWeapon(KEYBLADE) then return end
	local w = ply:GetActiveWeapon()
	if IsValid(w) and w:GetClass() == KEYBLADE then
		for _, o in ipairs(ply:GetWeapons()) do
			if IsValid(o) and o:GetClass() ~= KEYBLADE then
				ply:SelectWeapon(o:GetClass())
				break
			end
		end
	end
	ply:StripWeapon(KEYBLADE)
	w = ply:GetActiveWeapon()
	KH2Sora.Log("KEYBLADE stripped active=%s", IsValid(w) and w:GetClass() or "none")
end

-- kh2sora_feature_combat switched while someone is Sora: Keyblade and HP follow it now, not at the next become / spawn
cvars.AddChangeCallback("kh2sora_feature_combat", function(_, _, new)
	local onNow = tonumber(new) == 1
	for _, p in ipairs(player.GetAll()) do
		if KH2Sora.IsSora(p) then
			if onNow then
				giveKeyblade(p)
				if KH2Sora.ApplySoraHp and p:Alive() then KH2Sora.ApplySoraHp(p, true, p.kh2sora_bosshp) end -- (a fight's maximum stays)
			else
				if KH2Sora.ApplySoraHp then KH2Sora.ApplySoraHp(p, false) end
				stripKeyblade(p)
			end
		end
	end
end, "kh2sora_player_class")

-- kh2sora_hp_scale changed with combat 1: Sora's HP re-applied (max = HP = soraHp x the new scale)
cvars.AddChangeCallback("kh2sora_hp_scale", function()
	if not (cvCombat and cvCombat:GetBool()) or not KH2Sora.ApplySoraHp then return end
	for _, p in ipairs(player.GetAll()) do
		-- a boss fighter keeps his level's max until the fight puts it back (sv_boss.lua, boss fix wave A1)
		if KH2Sora.IsSora(p) and p:Alive() and not p.kh2sora_bosshp then KH2Sora.ApplySoraHp(p, true) end
	end
end, "kh2sora_player_class")

-- What the server had given him: his class and the values a class sets (his maximum health: sv_combat.lua kh2sora_plainmax). Kept when he becomes
-- Sora and anew at each spawn, given back at become 0: a server with classes and speeds of its own (DarkRP and others) had plain Sandbox's then
local VALUES = { "SlowWalkSpeed", "WalkSpeed", "RunSpeed", "CrouchedWalkSpeed", "DuckSpeed", "UnDuckSpeed", "JumpPower", "AvoidPlayers" }
local function valuesOf(ply)
	local t = {}
	for _, n in ipairs(VALUES) do t[n] = ply["Get" .. n](ply) end
	return t
end
local function toOurs(ply) -- his class and its values become Sora's
	local own = { class = player_manager.GetPlayerClass(ply), was = valuesOf(ply) }
	ply.kh2sora_switching = true
	player_manager.SetPlayerClass(ply, CLASS)
	ply.kh2sora_switching = nil
	player_manager.OnPlayerSpawn(ply, true)
	own.ours = valuesOf(ply)
	ply.kh2sora_own = own.class ~= CLASS and own or nil -- (another addon had set ours itself: nothing of the server's to keep)
end
local function toHis(ply) -- .. and the server's again
	local own, now = ply.kh2sora_own, valuesOf(ply)
	local class = own and own.class
	if not (class and player_manager.GetPlayerClasses()[class]) then class = "player_sandbox" end
	ply.kh2sora_switching = true
	player_manager.SetPlayerClass(ply, class)
	ply.kh2sora_switching = nil
	player_manager.OnPlayerSpawn(ply, true)
	ply.kh2sora_own = nil
	if not own then return end
	for _, n in ipairs(VALUES) do
		local v = own.was[n]
		if now[n] ~= own.ours[n] then v = now[n] end -- (the server changed it while he was Sora)
		ply["Set" .. n](ply, v)
	end
end

-- Swap the class without a respawn: speeds/jump (health kept), class Spawn, model, hands.
local function applyClass(ply, to)
	to(ply)
	player_manager.RunClass(ply, "Spawn")
	hook.Call("PlayerSetModel", GAMEMODE, ply)
	ply:SetupHands()
end

local NO_SORA = "Sora works only in Sandbox and in game modes made from it."
function KH2Sora.Become(ply, on)
	if not IsValid(ply) then return end
	if on and not made then -- (half of what follows would work: health, blood, the Keyblade, and the game mode's own model code stopped at each spawn)
		KH2Sora.Log("BECOME refused: no player_sandbox in this game mode")
		KH2Sora.Say(ply, NO_SORA) -- (sv_ownlines.lua)
		return
	end
	if on then
		if ply.kh2sora_want and KH2Sora.IsSora(ply) then -- (else the command, on a key, was full health and a fresh start in the middle of a duel)
			KH2Sora.Log("BECOME 1 he is Sora already: nothing changed")
			return
		end
		if KH2Sora.NoBuildTell then KH2Sora.NoBuildTell(ply) end -- sv_nobuild.lua: this server has no build
		ply.kh2sora_want = true
		if ply:Alive() then
			applyClass(ply, toOurs)
			KH2Sora.NoBlood(ply, true)
		end -- dead: the next spawn makes him Sora
		local m = chooseModel()
		KH2Sora.Log("BECOME 1 model=%s%s", modelName(m), m == SORA_MODEL and "" or " fallback=1")
		KH2Sora.Reset(ply, "on")
		if KH2Sora.KbOn and KH2Sora.KbOn() then KH2Sora.KbApply(ply, "become") end -- keyblades task 7: his own Keyblade
		giveKeyblade(ply)
		if KH2Sora.ApplySoraHp and ply:Alive() then KH2Sora.ApplySoraHp(ply, true, true) end -- sv_combat.lua (Task 9): his share of health kept
	else
		ply.kh2sora_want = false
		KH2Sora.NoBlood(ply, false)
		if KH2Sora.DuelLeave then KH2Sora.DuelLeave(ply, "unsora") end -- sv_duel.lua (duel plan task 3): ends at once
		KH2Sora.Reset(ply, "off")
		if KH2Sora.ApplySoraHp then KH2Sora.ApplySoraHp(ply, false) end
		stripKeyblade(ply) -- not Sora any more: no invisible Keyblade left in his weapons
		if KH2Sora.IsSora(ply) then
			applyClass(ply, toHis)
		end
		KH2Sora.Log("BECOME 0")
	end
end

-- the line of a command that did nothing: from a player at most one a second, so that nobody fills the server's log with them
function KH2Sora.AskLog(ply, ...)
	if IsValid(ply) then
		local now = CurTime()
		if now < (ply.kh2sora_asklog or 0) then return end
		ply.kh2sora_asklog = now + 1
	end
	KH2Sora.Log(...)
end

concommand.Add("kh2sora_become", function(ply, _, args)
	local v = tonumber(args[1] or "")
	if v ~= 0 and v ~= 1 then
		KH2Sora.AskLog(ply, "ERROR usage: kh2sora_become 0|1")
		return
	end
	local targets = IsValid(ply) and { ply } or player.GetHumans()
	for _, p in ipairs(targets) do KH2Sora.Become(p, v == 1) end
end, nil, "1 = make yourself KH2 Sora, 0 = back to the normal player")

-- GMODHearts menu slider: the Dodge Roll level (0..4). Server side, so only the host / an admin (or the server console)
-- changes the replicated ConVar kh2sora_roll_level (GMod's usual rule for server settings).
concommand.Add("kh2sora_set_roll_level", function(ply, _, args)
	local v = tonumber(args[1] or "")
	if not v or v ~= v then
		KH2Sora.AskLog(ply, "ERROR usage: kh2sora_set_roll_level 0..4")
		return
	end
	if IsValid(ply) and not (ply:IsAdmin() or ply:IsListenServerHost()) then
		KH2Sora.AskLog(ply, "roll level: refused for %s (admin only)", ply:Nick())
		return
	end
	v = math.Clamp(math.floor(v), 0, 4)
	RunConsoleCommand("kh2sora_roll_level", tostring(v))
	KH2Sora.HostKeep(ply, "kh2sora_roll_level", v) -- sv_hostset.lua: remembers the host's own
	KH2Sora.Log("roll level set %d", v)
end, nil, "Host / admin: set the Dodge Roll level 0..4 (0 = no roll)")

-- drive task 7: the GMODHearts menu's Drive settings (Task 10 sliders / Keyblade choice), host / admin as the roll level
local function hostOrAdmin(ply, what)
	if IsValid(ply) and not (ply:IsAdmin() or ply:IsListenServerHost()) then
		KH2Sora.AskLog(ply, "%s: refused for %s (admin only)", what, ply:Nick())
		return false
	end
	return true
end
KH2Sora.HostOrAdmin = hostOrAdmin -- sv_drive.lua: kh2sora_fill_drive
local function setInt(cmd, cvar, lo, hi, what)
	concommand.Add(cmd, function(ply, _, args)
		local v = tonumber(args[1] or "")
		if not v or v ~= v then
			KH2Sora.AskLog(ply, "ERROR usage: %s %d..%d", cmd, lo, hi)
			return
		end
		if not hostOrAdmin(ply, what) then return end
		v = math.Clamp(math.floor(v), lo, hi)
		RunConsoleCommand(cvar, tostring(v))
		KH2Sora.HostKeep(ply, cvar, v)
		KH2Sora.Log("%s set %d", what, v)
	end, nil, "Host / admin: set " .. what .. " " .. lo .. ".." .. hi)
end
setInt("kh2sora_set_valor_level", "kh2sora_valor_level", 1, 7, "valor level") -- stage 1 alias of set_form_level valor
setInt("kh2sora_set_drive_max", "kh2sora_drive_max", 3, 9, "drive max")
setInt("kh2sora_set_drive_always", "kh2sora_drive_always", 0, 1, "drive always full") -- player feedback s10
setInt("kh2sora_set_stance_range", "kh2sora_stance_range", 3, 50, "stance range") -- metres
setInt("kh2sora_set_mp_max", "kh2sora_mp_max", 10, 999, "mp max") -- magic task 1
setInt("kh2sora_set_magic_level", "kh2sora_magic_level", 1, 3, "magic level") -- magic task 8
setInt("kh2sora_set_curaga_full", "kh2sora_curaga_full", 0, 1, "curaga full")
setInt("kh2sora_set_hp_max", "kh2sora_hp_max", 10, 999, "hp max")
setInt("kh2sora_set_ap_max", "kh2sora_ap_max", 0, 999, "ap max") -- HUD H4
setInt("kh2sora_set_item_uses", "kh2sora_item_uses", 1, 9, "item uses") -- items task 4
-- plan 2 Task 7: the bosses' host settings (sv_boss.lua reads them at each spawn; core/hostset.lua SETTINGS)
setInt("kh2sora_set_boss_admins", "kh2sora_boss_admins", -1, 1, "boss admins only") -- (-1: BossSpawn.admins)
setInt("kh2sora_set_boss_difficulty", "kh2sora_boss_difficulty", 0, 3, "boss difficulty")
setInt("kh2sora_set_boss_level", "kh2sora_boss_level", 1, 99, "boss level")
setInt("kh2sora_set_sora_level", "kh2sora_sora_level", 1, 99, "sora level")
setInt("kh2sora_set_sora_level_data", "kh2sora_sora_level_data", 1, 99, "data sora level")
setInt("kh2sora_set_power_boosts", "kh2sora_power_boosts", 0, 100, "power boosts")
setInt("kh2sora_set_boss_ring", "kh2sora_boss_ring", 200, 3000, "boss ring")
setInt("kh2sora_set_boss_max", "kh2sora_boss_max", 1, 8, "boss max")
local FormsK = include("kh2sora/core/forms.lua")
-- master task 1: per form row (Forms.DEFS lvCvar / kbCvar); logs "<key> level set %d" / "<key> keyblade set %s"
local function formRow(key, field)
	local id = FormsK and FormsK.id_of(string.lower(key or ""))
	local d = id and FormsK.DEFS[id]
	return d and d[field] and d or nil
end
local function setFormKeyblade(ply, key, setArg, usage)
	local d = formRow(key, "kbCvar")
	local set = string.lower(setArg or "")
	if not d or not FormsK.kb_ok(set, KH2Sora.KbOn and KH2Sora.KbOn()) then -- keyblades task 7: the Kingdom Key too with the feature
		KH2Sora.AskLog(ply, "ERROR usage: %s", usage)
		return
	end
	if not hostOrAdmin(ply, d.key .. " keyblade") then return end
	RunConsoleCommand(d.kbCvar, set)
	KH2Sora.HostKeep(ply, d.kbCvar, set)
	KH2Sora.Log("%s keyblade set %s", d.key, set)
end
concommand.Add("kh2sora_set_valor_keyblade", function(ply, _, args)
	setFormKeyblade(ply, "valor", args[1], "kh2sora_set_valor_keyblade <set code: 10, 20, 30 .. r0; not 00>")
end, nil, "Host / admin: set Valor's form-slot Keyblade (set code, R9 lower case; alias of kh2sora_set_form_keyblade valor)")
concommand.Add("kh2sora_set_form_keyblade", function(ply, _, args)
	setFormKeyblade(ply, args[1], args[2], "kh2sora_set_form_keyblade <form key> <set code: 10, 20, 30 .. r0; not 00>")
end, nil, "Host / admin: set a form's form-slot Keyblade (form key, set code, R9 lower case)")
-- keyblades task 7: the server's Keyblade and its lock (sh_keyblade.lua's ConVar callbacks apply them)
concommand.Add("kh2sora_set_keyblade", function(ply, _, args)
	local set = string.lower(args[1] or "")
	if not FormsK or not FormsK.kb_ok(set, true) then
		KH2Sora.AskLog(ply, "ERROR usage: kh2sora_set_keyblade <set code: 00, 10, 20 .. r0>")
		return
	end
	if not hostOrAdmin(ply, "keyblade") then return end
	RunConsoleCommand("kh2sora_keyblade", set)
	KH2Sora.HostKeep(ply, "kh2sora_keyblade", set)
	KH2Sora.Log("keyblade set %s", set)
end, nil, "Host / admin: the Keyblade new Soras start with (set code, R1 lower case)")
setInt("kh2sora_set_keyblade_lock", "kh2sora_keyblade_lock", 0, 1, "keyblade lock")
concommand.Add("kh2sora_set_form_level", function(ply, _, args)
	local d = formRow(args[1], "lvCvar")
	local v = tonumber(args[2] or "")
	if not d or not v or v ~= v then
		KH2Sora.AskLog(ply, "ERROR usage: kh2sora_set_form_level <form key> 1..7")
		return
	end
	if not hostOrAdmin(ply, d.key .. " level") then return end
	v = math.Clamp(math.floor(v), 1, 7)
	RunConsoleCommand(d.lvCvar, tostring(v))
	KH2Sora.HostKeep(ply, d.lvCvar, v)
	KH2Sora.Log("%s level set %d", d.key, v)
end, nil, "Host / admin: set a form's level 1..7 (form key, level)")

-- Respawn: sandbox's GM:PlayerSpawn sets player_sandbox; put Sora back before the model is set.
hook.Add("PlayerSpawn", "kh2sora_spawn", function(ply)
	if not ply.kh2sora_want then return end
	ply.kh2sora_spawning = true
	if KH2Sora.SoraHpEnd then KH2Sora.SoraHpEnd(ply) end -- the spawn gives him the server's maximum, Sora's comes after it
end)

hook.Add("PlayerSetModel", "kh2sora_spawn", function(ply)
	if not ply.kh2sora_want then return end
	if not KH2Sora.IsSora(ply) then
		toOurs(ply) -- class speeds; health was already set by this spawn
		player_manager.RunClass(ply, "Spawn")
	end
	player_manager.RunClass(ply, "SetModel")
	KH2Sora.NoBlood(ply, true)
	if ply.kh2sora_spawning then
		ply.kh2sora_spawning = nil
		KH2Sora.Reset(ply, "spawn")
		-- sandbox's loadout runs after PlayerSetModel in the same spawn: give the Keyblade on the next tick
		timer.Simple(0, function()
			if not (IsValid(ply) and KH2Sora.IsSora(ply)) then return end
			giveKeyblade(ply)
			if KH2Sora.ApplySoraHp then KH2Sora.ApplySoraHp(ply, true) end -- sv_combat.lua (Task 9): soraHp x hp scale
		end)
	end
	return true -- model set: skip the gamemode's (sandbox) model (and later PlayerSetModel hooks, for Sora only)
end)

hook.Add("PostPlayerDeath", "kh2sora_death", function(ply)
	KH2Sora.Reset(ply, "death")
end)

-- Speed probe for tests (position deltas, so it measures what really happened).
local cvSpeed = CreateConVar("kh2sora_debug_speed", "0", FCVAR_NONE, "1 = log the first player's speed every 0.5 s", 0, 1)
local lastPos, lastT
timer.Create("kh2sora_debug_speed", 0.5, 0, function()
	if not cvSpeed:GetBool() then lastPos = nil return end
	local ply = player.GetHumans()[1]
	if not IsValid(ply) then return end
	local pos, t = ply:GetPos(), CurTime()
	if lastPos and t > lastT then
		local d = pos - lastPos
		local dt = t - lastT
		KH2Sora.Log("SPEED h=%.1f v=%.1f sora=%d gnd=%d alive=%d", d:Length2D() / dt, d.z / dt,
			KH2Sora.IsSora(ply) and 1 or 0, ply:OnGround() and 1 or 0, ply:Alive() and 1 or 0)
	end
	lastPos, lastT = pos, t
end)
