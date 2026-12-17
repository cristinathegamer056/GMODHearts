-- The Kingdom Key as a GMod weapon (phase 3 task 8). Holding it is what lets Sora attack (spec 7: with any other weapon
-- he keeps KH2 movement but has no KH2 attack). It does nothing itself: sh_move.lua reads IN_ATTACK (attack) and
-- IN_ALT1 (lock-on) in the predicted Move, the server's hit test is sv_combat.lua (Task 9), and the blade is drawn on
-- the KH2 model (cl_parts.lua), so the weapon draws no view model (a hidden stock one) and has no world model.
-- Given and selected on kh2sora_become 1 / a respawn as Sora while kh2sora_feature_combat is 1 (sh_player_class.lua).
AddCSLuaFile()

SWEP.PrintName = "Kingdom Key"
SWEP.Author = "GMODHearts"
SWEP.Purpose = "KH2 Sora's Keyblade: attack (mouse 1 / Circle or Cross by layout), lock-on (mouse 2 / R1)"
SWEP.Category = "GMODHearts"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.ViewModel = "models/weapons/c_arms.mdl" -- a stock model, never drawn (PreDrawViewModel); an empty one logs "Bad pstudiohdr"
SWEP.WorldModel = ""
SWEP.UseHands = false
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = false
SWEP.Slot = 0
SWEP.SlotPos = 5
SWEP.Weight = 5
SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false

SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic = false
SWEP.Primary.Ammo = "none"
SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = false
SWEP.Secondary.Ammo = "none"

function SWEP:Initialize()
	self:SetHoldType("normal")
end

-- Move reads IN_ATTACK / IN_ALT1: the weapon's own attacks do nothing
function SWEP:PrimaryAttack() end
function SWEP:SecondaryAttack() end
function SWEP:Reload() end

function SWEP:Deploy()
	return true
end

function SWEP:Holster()
	return true
end

if CLIENT then
	-- the kill feed's icon (a Keyblade kill logged "Warning: killicon not found" in the Task 9 smoke): the crowbar's
	killicon.AddAlias("weapon_kh2_keyblade", "weapon_crowbar")
	function SWEP:ShouldDrawViewModel() return false end
	function SWEP:PreDrawViewModel() return true end
	function SWEP:DrawWorldModel() end
	function SWEP:DrawWorldModelTranslucent() end
end
