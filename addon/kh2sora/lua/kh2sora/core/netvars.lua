-- Every NetworkVar of the Sora player class (sh_player_class.lua declares exactly this list), in one pure place so a
-- test can count the slots (GMod allows 32 per type: PUBLIC, wiki Entity:NetworkVar). No GMod globals.
-- Under GMod: local NetVars = include("kh2sora/core/netvars.lua"). Under LuaJIT tests: require("kh2sora.core.netvars").
--   NetVars.MOVE_VARS = { {field, type}, ... }   the "KS_<field>" vars sh_move.lua loads / saves: core/loco_pack.lua's
--     Pack.FIELDS minus the ones the fixed vars hold (mode, gfr, yaw, vx / vy / vz), then the move glue's own: the last
--     move's world result, the jump / roll press latches, and (phase 3 task 8) the attack / lock press latches and the
--     switch latch (sw_latch: -1 / 0 / +1 and the lock presses counted last, core/presshold.lua pack); s7 the battle mode (bmode / btimer / bgrace, core/bstance.lua). Pack's `connected` is KS_connected (Bool): the server's hit bit (Task 9).
--   NetVars.list() -> { {type, slot, name}, ... }   in declaration order
--   NetVars.count() -> { [type] = n }
--   NetVars.direct(ply, Entity) : Get<name> / Set<name> of every var go straight to the engine's GetDT<type> / SetDT<type> (Entity = FindMetaTable("Entity")).
--     GMod's own accessors look the name up twice, read the old value and ask a list of notify functions (NetworkVarNotify: we use none) for every write:
--     measured 0.20 / 0.79 us against 0.05 / 0.06 (mover speed, 2026-12-24); the Move hook does some 150 for each player and tick. Every value is still
--     written each time: nothing is remembered here, so a full update, a respawn or a late joiner needs nothing.
--     NOTE: a function hung on one of OUR vars with ply:NetworkVarNotify (another addon) is no longer called by our Set<name>.
--   NetVars.accessors(Entity) -> { ["Get<name>"] = function(ply), ["Set<name>"] = function(ply, value) }   the same as functions (tests without GetDT: by the player's own)
--   NetVars.move_access(Entity) -> read, write | nil      for MOVE_VARS, in one go: read(ply, t) fills t[field]; write(ply, t). nil = the engine has no GetDT (tests)
--   NetVars.MAX_PER_TYPE = 32
--   NetVars.reset_values() -> { {name, value}, ... }   (phase 3 task 12) the fresh value of every Int / Float / Bool var
--     the move glue owns: Mode / ModeGFR / ClockFrac 0, AutoHold 0, every KS_ var 0 / false (KS_land_age -1, as
--     Loco.new; KS_guard_inv 0 ends the 80 KH frames; KS_block_done 0 here, then the caller sets it = BlockSeq). Death / respawn / become write it (sh_player_class.lua zeroVars): nothing stays in attack mode, the
--     combo counters (d74 / d75), cmd_lock, the swing id and the press latches are cleared. Not in it: the hit queue
--     (the caller sets HitDone = HitSeq), the block queue BlockSeq / BlockDir, Yaw, the Vector and Entity vars (the caller sets them).
local Pack
if include then
	Pack = include("kh2sora/core/loco_pack.lua")
	assert(Pack, "kh2sora: core/loco_pack.lua did not load")
else
	Pack = require("kh2sora.core.loco_pack")
end

local NetVars = {}
NetVars.MAX_PER_TYPE = 32

local FIXED_FIELDS = { mode = true, gfr = true, yaw = true, vx = true, vy = true, vz = true }
local GLUE = {
	{ "w_on_ground", "Bool" }, { "w_got", "Float" }, { "w_req", "Float" }, { "jump_latch", "Bool" }, { "roll_latch", "Bool" },
	{ "atk_latch", "Bool" }, { "lock_latch", "Bool" }, { "sw_latch", "Int" },
	-- combofix C4 (kh2sora_feature_chaintime): the latched attack press's frame after the last Loco step (1 = the frame
	-- between the steps, 2 = the next step's own frame; 0 = none)
	{ "atk_f", "Int" },
	-- s7 KH2 battle mode (core/bstance.lua): mode 0 field / 1 battle, its timer and grace (GFR)
	{ "bmode", "Int" }, { "btimer", "Int" }, { "bgrace", "Int" },
	-- magic task 7: the waiting spell press 1..10 + 16 x the press counted last, spells and items (core/presshold.lua; 0 = none); a Float slot holding a small id, as drive_to: the Int
	-- budget keeps its last free slot
	{ "cast_latch", "Float" },
	{ "rc_latch", "Bool" }, -- limit task 7: the latched follow-up press (Triangle / E as IN_GRENADE1) of a running Limit
}

local MOVE_VARS = {}
for _, f in ipairs(Pack.FIELDS) do
	if not FIXED_FIELDS[f[1]] then MOVE_VARS[#MOVE_VARS + 1] = { f[1], f[2] } end
end
for _, f in ipairs(GLUE) do MOVE_VARS[#MOVE_VARS + 1] = f end
NetVars.MOVE_VARS = MOVE_VARS

local LIST = nil
function NetVars.list()
	if LIST then return LIST end
	local out = {}
	local next = {}
	local function add(ty, name, slot)
		slot = slot or next[ty] or 0
		next[ty] = math.max(next[ty] or 0, slot + 1)
		out[#out + 1] = { ty, slot, name }
	end
	-- phase 1 Task 11 / s3 (fixed slots)
	add("Int", "Mode", 0); add("Int", "ModeGFR", 1)
	add("Float", "ClockFrac", 0); add("Float", "Yaw", 1)
	add("Vector", "Vel", 0); add("Vector", "StepPos", 1); add("Vector", "StepPrev", 2); add("Vector", "DrawPos", 3)
	-- the packed Loco state + glue (Float / Int from slot 2, Bool from 0)
	for _, f in ipairs(MOVE_VARS) do add(f[2], "KS_" .. f[1]) end
	-- phase 2 Task 5 hit queue
	add("Int", "HitReact"); add("Int", "HitKs1"); add("Int", "HitKs2"); add("Int", "HitSeq"); add("Int", "HitDone")
	add("Vector", "HitDir", 4)
	-- phase 3 task 8 targets (sh_target.lua): the auto target, the R1 lock, the auto target's hold (GFR left)
	add("Entity", "AutoTarget"); add("Entity", "LockTarget")
	add("Int", "AutoHold")
	-- guard task 3: the block queue (core/loco.lua input.block): the server's damage hook (guard task 4) writes BlockDir
	-- (GMod world dir the blocked attack pushes toward, z 0, unit, as HitDir) and bumps BlockSeq; the move step takes a
	-- seq once (KS_block_done, packed Loco state), so prediction replays nothing
	add("Int", "BlockSeq")
	add("Vector", "BlockDir")
	-- guesses2-ghidra 10: a deflect that is the spark only (atkp 162, Guard Break / Flash Step): sv_hurt.lua writes SparkDir (as
	-- BlockDir) and bumps SparkSeq, cl_fx.lua shows system.13. Nothing in the move step reads them. A counter in a Float
	-- slot: only one Int slot is left
	add("Float", "SparkSeq")
	add("Vector", "SparkDir")
	-- Data Axel plan Task 10: x = the health the burning floor has taken from him, 0 .. 4095 and round again (sv_boss.lua burn). It comes with his health, in the same
	-- snapshot, so his HUD knows what of a loss was no hit (cl_hud.lua). A counter in a Vector slot: Int and Float have one slot left each
	add("Vector", "Burnt")
	-- s7 (kh2sora_feature_drawsmooth): the yaw (GMod degrees) before the last Loco step, drawn between it and Yaw
	add("Float", "YawPrev")
	-- drive task 7 (sv_drive.lua writes them; not reset with the Loco state): the Drive queue head (DriveSeq bumped per
	-- queued Drive / Revert, DriveReq = its form, 0 = Revert; Move takes a seq once: KS_drive_done, R4), the gauge points
	-- (DrivePts, 100 a bar) and the form gauge (FormLeft / FormTotal, GFR) for the HUD
	add("Int", "DriveSeq"); add("Int", "DriveReq"); add("Int", "DrivePts")
	add("Float", "FormLeft"); add("Float", "FormTotal")
	-- items task 3 (sh_items.lua): the item slot asked for (0..8 in binary) until a tick runs a Loco step. Bools: Int and Float are full
	for i = 1, 4 do add("Bool", "ItemL" .. i) end
	-- sh_engmove.lua: the engine moves him for a ladder or for deep water; .. and he is in water
	add("Bool", "Engine"); add("Bool", "EngineWet")
	-- the skateboard (core/board.lua Board.pack, sh_board.lua). BoardQ = the server's request: its number, Board.REQ, the deck's skin ; BoardA = the step's: the request taken last, flags, free ;
	-- BoardB = the rail, cm along it, +1 / -1 ; BoardC = where he left for it (KH2 cm, the mover's axes). Vectors: Int and Float have one slot left each
	for _, n in ipairs({ "BoardQ", "BoardA", "BoardB", "BoardC" }) do add("Vector", n) end
	LIST = out
	return out
end

function NetVars.count()
	local c = {}
	for _, v in ipairs(NetVars.list()) do c[v[1]] = (c[v[1]] or 0) + 1 end
	return c
end

local TYPES = { "Int", "Float", "Bool", "Vector", "Entity" }
local function whole(E)
	for _, ty in ipairs(TYPES) do
		if type(E) ~= "table" or type(E["GetDT" .. ty]) ~= "function" or type(E["SetDT" .. ty]) ~= "function" then return false end
	end
	return true
end
function NetVars.accessors(E)
	local out = {}
	if not whole(E) then
		return setmetatable(out, { __index = function(t, k)
			local f = function(p, x) return p[k](p, x) end
			t[k] = f
			return f
		end })
	end
	for _, v in ipairs(NetVars.list()) do
		local get, set, slot, name = E["GetDT" .. v[1]], E["SetDT" .. v[1]], v[2], v[3]
		out["Get" .. name] = function(p) return get(p, slot) end
		out["Set" .. name] = function(p, x) set(p, slot, x) end
	end
	return out
end
function NetVars.direct(ply, E)
	for k, f in pairs(NetVars.accessors(E)) do ply[k] = f end
end

function NetVars.move_access(E)
	if not whole(E) then return nil end
	local slot = {}
	for _, v in ipairs(NetVars.list()) do slot[v[3]] = v[2] end
	local names, slots, gets, sets = {}, {}, {}, {}
	for i, f in ipairs(MOVE_VARS) do
		names[i], slots[i], gets[i], sets[i] = f[1], slot["KS_" .. f[1]], E["GetDT" .. f[2]], E["SetDT" .. f[2]]
	end
	local n = #names
	return function(ply, t)
		for i = 1, n do t[names[i]] = gets[i](ply, slots[i]) end
	end, function(ply, t)
		for i = 1, n do sets[i](ply, slots[i], t[names[i]]) end
	end
end

-- Loco.new: land_age -1 = no touchdown yet; s7: the battle mode starts as after an area load (BStance.new: grace 30,
-- EXE; a become / respawn standing in for the area load is GUESS-light)
local RESET_SPECIAL = { KS_land_age = -1, KS_bgrace = 30 }
local RESET = nil
function NetVars.reset_values()
	if RESET then return RESET end
	local out = { { "Mode", 0 }, { "ModeGFR", 0 }, { "ClockFrac", 0 }, { "AutoHold", 0 },
		{ "ItemL1", false }, { "ItemL2", false }, { "ItemL3", false }, { "ItemL4", false }, { "Engine", false }, { "EngineWet", false } }
	for _, f in ipairs(MOVE_VARS) do
		local n = "KS_" .. f[1]
		local v = RESET_SPECIAL[n]
		if v == nil then
			if f[2] == "Bool" then v = false else v = 0 end
		end
		out[#out + 1] = { n, v }
	end
	RESET = out
	return out
end

return NetVars
