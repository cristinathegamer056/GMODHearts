-- Heartless and Nobodies: what each kind is (our notes). Data only, includes nothing: core/actor.lua (bodies,
-- lock-on) and core/mobgen.lua read it. Under GMod: include("kh2sora/core/mobrows.lua"); LuaJIT: require.
--   MobRows.LIST   the kinds in the menu's order
--   MobRows.ROWS[name] = { label, side = "heartless" | "nobody", sheet = its enmp row, cost = its share of the limit, cmds = { [command] = name },
--     ph, r, h, w, target = { up, r, h, bone, x }, hurt = { r, { bone, x[, r] } .. } }     body, lock-on part and where it is hit as core/actor.lua's rows (KH cm)
-- DATA: sheet and cost 00objentry (cost = its spawn limiter), push and target the collision rows of obj/M_EX020, M_EX990, M_EX010, M_EX420.mdlx,
-- w 00objentry +0x50, cmds the reaction rows of the same files with 03system cmd's names.
-- up (the target bone's height over its place): DATA pose.bin standing for Shadow (53 to 62) and Dusk (107 to 118), motion 0 of Soldier (73)
-- and Neoshadow (57: it stands crouched): the mean of y in the gen's motions[0].aim (tests/test_mobbody.lua checks it with KH2SORA_MOB_GEN)
-- hurt: DATA the type 2 rows of those files, in their order = the gen's `hurt`, by which the server decides. Only for what a client draws (cl_boss.lua): it takes one r for all;
-- a row's own r (Dusk, Soldier) and the ellipsoids' height are not used there yet (D-MOB-23)
-- pushbone: DATA, the bone Dusk's push body hangs on. Ours stands it at the target's height over its place (D-MOB-4)
local MobRows = {}

MobRows.LIST = { "shadow", "dusk", "soldier", "neoshadow" }
MobRows.ROWS = {
	shadow = { label = "Shadow", side = "heartless", sheet = 34, cost = 8, cmds = {},
		ph = 40, r = 40, h = 40, w = 100, target = { up = 57, r = 45, h = 45, bone = "b024", x = 10 },
		hurt = { r = 50, { bone = "b002", x = 4 }, { bone = "b027", x = 25 } } },
	dusk = { label = "Dusk", side = "nobody", sheet = 41, cost = 13, cmds = { [69] = "Reversal", [24] = "Reversal" },
		ph = 113, r = 40, h = 60, w = 100, pushbone = 24, target = { up = 113, r = 45, h = 80, bone = "b024", x = 0 },
		hurt = { r = 25, { bone = "b043", x = 13, r = 28 }, { bone = "b005", x = 28, r = 20 }, { bone = "b014", x = 28, r = 20 }, { bone = "b005", x = 4, r = 20 },
			{ bone = "b014", x = 4, r = 20 }, { bone = "b024", x = 12, r = 35 }, { bone = "b030", x = 35 }, { bone = "b051", x = 35 } } },
	soldier = { label = "Soldier", side = "heartless", sheet = 33, cost = 12, cmds = { [34] = "Cyclone" },
		ph = 70, r = 45, h = 55, w = 100, target = { up = 73, r = 45, h = 60, bone = "b028", x = 4 },
		hurt = { r = 40, { bone = "b002", x = 22 }, { bone = "b028", x = 11, r = 45 }, { bone = "b031", x = 26 } } },
	neoshadow = { label = "Neoshadow", side = "heartless", sheet = 9, cost = 10, cmds = { [331] = "Wind Dance" },
		ph = 70, r = 40, h = 50, w = 100, target = { up = 57, r = 40, h = 55, bone = "b023", x = 4 },
		hurt = { r = 40, { bone = "b002", x = 18 }, { bone = "b024", x = 26 } } },
}

return MobRows
