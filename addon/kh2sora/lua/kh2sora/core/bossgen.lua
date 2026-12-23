-- A boss's gen table -> the def sv_boss.lua registers (plan 3 Task 3). Pure: no GMod globals (tests/test_bossgen.lua).
-- Under GMod: include("kh2sora/core/bossgen.lua"); LuaJIT: require("kh2sora.core.bossgen").
-- The gen table is builder/gmod/bossdata.py's lua/kh2sora/gen/boss_<name>.lua (KH2-derived, git-ignored; its fields
-- and their DATA tags are listed there). The def has core/bosstest.lua's shape:
--   BossGen.def(name, t) -> def | nil, why   def = { name, label, model, bdx, tables = { enmp = {[row id] = sheet}, lv,
--     atkp, cmd }, motions, motion_sets, missing_slots, motions_exact = true, scaleparts, captures, reactions }
--   Plan 5 Task 1: fx = the gen's fx as it is (fx.el[element id] = {loop, total, tail, bone, off, se, ..}: fields in
--   builder/boss/paxlife.py). His script waits on effects by these lifetimes, so a gen without fx.el is refused.
--   Story / Data pick their enmp row in the script (set_sheet, rows 213 / 242 for Roxas: DATA 00battle).
--   Plan 4 Task 1: btl_bits (his battle bits obj+0x6C8: 2 for Roxas, EXE via EXE; an old gen 0) and
--   patn = { [bit] = { [kind + 1] = new kind } } (DATA 00battle patn; 255 = keep is left out) with patn_order = the bits
--   in file order (EXE walks the rows in that order; core/bossobj.lua BossObj.patn_rewrite).
local Actor
if include then Actor = include("kh2sora/core/actor.lua") else Actor = require("kh2sora.core.actor") end
local BossGen = {}

BossGen.LABELS = { roxas = "Roxas" } -- the spawn menu's names (ours)
-- his song (plan 3 Task 6, spec rule 11): the track number his fight's room plays, field and battle the same (a fight
-- changes nothing). Roxas: DATA ard/eh21.ard spawn script "btl", programs 0x41 (Story, spawn b_40) and 0x63 (Data,
-- b_80, BattleLevel 99): "Bgm 66 66" (both spawn B_EX390, objentry 0x951) = 066 The Other Promise. No other area file
-- spawns objentry 0x951 (fix wave A2 scan of every ard/us/*.ard). eh21 = his stained glass platform (D-BOSS-11)
BossGen.SONGS = { roxas = "066" }
-- the clash motion whose player hits skip the reaction (final fix wave item 4): EXE tests obj+0x180 == 0xF1
-- (241) after EXE, which is true only for the object named 'B_EX390' (string at EXE) = Roxas
BossGen.CLASH_SLOTS = { roxas = 241 }
-- the blows only the one he held gets (decided, 2026-12-22; D-BOSS-95), attack rows: 1836 ends the lost clash (motion 241 from GFR 200), 1910 the
-- missed Reversal (246, GFR 118 to 126) (DATA B_EX390.mset range 10)
BossGen.CLASH_ROWS = { roxas = { [1836] = true, [1910] = true } }
-- what his attack row does to him when it is stopped, the two columns the gen does not carry (D-BOSS-37): push = atkp
-- ReflectHitBack (+0x16; below 0 = 50, EXE), act = ReflectAction (+0x18, an act's name). DATA 00battle atkp
-- 1820 / 1821 (every SubId): the charge that ends atk_tate. ReflectedMotion and RefactSelf come from the gen's rows
BossGen.REFLECT = { roxas = { [1820] = { push = -1, act = "mode_revenge" }, [1821] = { push = -1, act = "mode_revenge" } } }

-- his weapons that fight for the player who won his reaction command (core/bossally.lua; gen `ally`). DATA B_EX390.bdx (the same bytes on PC and
-- disc): entry = the thread that leads them (L35823), off = "give them back" (L30901), word = where it keeps their record (W16400; +64 =
-- on); part = the object number he looks himself up by (4014, DATA 00objentry B_EX390)
BossGen.ALLY = { roxas = { entry = 35823, off = 30901, word = 16400 } }
BossGen.PART = { roxas = 4014 }

local function ally(name, t)
	local c, hands = BossGen.ALLY[name], nil
	for h, r in pairs(c and type(t.ally) == "table" and t.ally or {}) do
		if type(r) == "table" and type(r.ai) == "string" and r.ai ~= "" and type(r.motions) == "table" then hands = hands or {}; hands[h] = r end
	end
	return hands and { hands = hands, entry = c.entry, off = c.off, word = c.word } or nil
end

function BossGen.def(name, t)
	if type(t) ~= "table" then return nil, "no table" end
	if t.v ~= 1 then return nil, "version " .. tostring(t.v) end
	if type(t.ai) ~= "string" or t.ai == "" then return nil, "no ai script" end
	if type(t.motions) ~= "table" then return nil, "no motions" end
	if type(t.fx) ~= "table" or type(t.fx.el) ~= "table" then
		return nil, "no effect table (run Build-KH2 + Convert-Sora)"
	end
	local enmp = {}
	for _, s in pairs(t.sheets or {}) do
		if type(s) == "table" and s.id then enmp[s.id] = s end
	end
	local patn, order = {}, {}
	for _, r in ipairs(type(t.patn) == "table" and t.patn or {}) do
		local b, map = r[1], r[2]
		if type(b) == "number" and type(map) == "table" then
			local m = {}
			for i, v in ipairs(map) do if v ~= 255 then m[i] = v end end
			patn[b] = m
			order[#order + 1] = b
		end
	end
	local sp = t.scaleparts
	local first = type(sp) == "table" and type(sp.models) == "table" and sp.models[1] or ("boss/" .. name)
	return {
		name = name, label = BossGen.LABELS[name] or name, model = "models/kh2sora/" .. first .. ".mdl", bdx = t.ai,
		tables = { enmp = enmp, lv = t.lv or {}, atkp = t.atkp or {}, cmd = t.cmd or {} },
		motions = t.motions, motion_sets = t.motion_sets or {}, missing_slots = t.missing_slots or {},
		motions_exact = true, scaleparts = sp,
		target_height = Actor.target_up(name), -- where he is aimed at (KH cm over his place)
		captures = t.captures or {}, reactions = t.reactions or {}, -- plan 3 Task 5 (core/bossrun.lua reaction commands)
		btl_bits = #order > 0 and tonumber(t.btl_bits) or 0, patn = patn, patn_order = order, -- plan 4 Task 1
		hurt = type(t.hurt) == "table" and t.hurt or {}, -- the balls he is hit on (core/bossbody.lua); none in an old gen: the hull
		fx = t.fx, -- plan 5 Task 1
		reflect = BossGen.REFLECT[name],
		ally = ally(name, t), part = BossGen.PART[name], -- D-BOSS-55; nil in a build from before
		clash_rows = BossGen.CLASH_ROWS[name],
		clash_slot = BossGen.CLASH_SLOTS[name], -- final fix wave item 4 (EXE)
	}
end

return BossGen
