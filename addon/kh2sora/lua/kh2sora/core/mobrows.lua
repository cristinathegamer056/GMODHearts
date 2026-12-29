-- Heartless and Nobodies: what each kind is (our notes). Data only, includes nothing: core/actor.lua (bodies,
-- lock-on) and core/mobgen.lua read it. Under GMod: include("kh2sora/core/mobrows.lua"); LuaJIT: require.
--   MobRows.LIST   the kinds in the menu's order
--   MobRows.ROWS[name] = { label, side = "heartless" | "nobody", sheet = its enmp row, cost = its share of the limit, cmds = { [command] = name },
--     ph, r, h, w, target = { up, r, h, bone, x }, hurt = { r, { bone, x[, r] } .. } }     body, lock-on part and where it is hit as core/actor.lua's rows (KH cm)
-- DATA: sheet and cost 00objentry (cost = its spawn limiter), push and target the collision rows of obj/M_EX020, M_EX990, M_EX010, M_EX420.mdlx,
-- w 00objentry +0x50 (10 the light ones, 100, 500 the Large Body), cmds the reaction rows of the same files with 03system cmd's names. The eight from Large Body on (plan
-- 2026-12-28 more-enemies): the same places of obj/M_EX050, 520, 780, 660, 760, 880, 910, 930.mdlx.
--   fly = true: it lives in the air (no fall, no ground under its feet) ; wall = { r, up }: its ball against the ground and walls, KH cm (DATA its row of type 0), up = the ball's
--   middle over its place; the flyers' is KH2's own, 90 at 115 up; without it: core/mobworld.lua's own
--   size, narrower than KH2's 90 for Garry's Mod's doors ; waits = true: range 21 holds its act (D-MOB-229) ; free_aim = true: with friends about, its script may mean another than
--   the one it holds (as released; the later kinds mean him alone, as KH2's one player: core/bossrun.lua)
-- cmds of theirs that KH2 shows as no name of a blow: 35 (the player's guard that the Large Body's charge runs into), 104 the Samurai's "?". Creeper, Dancer: none (the Creeper's file
-- has a row for 397, which no script of his asks for). Aerial Knocker: KH2 has its command (370 and 372, Rapid Blow) for Sora as a lion only (builder/boss/mobs.py CAPTURES): none here
-- up (the lock-on part's height over its place): KH2 aims at the collision row of type 3 on its bone as the motion has it now (EXE), so its height moves; ours is
-- one number, the mean of it while the kind stands. DATA all twelve: the mean of y in the gen's motions[0].aim (measured on the builds of 2026-12-28, PC and PS2 the same;
-- tests/test_mobbody.lua checks it with KH2SORA_MOB_GEN). The flyers and the Knight swing most: Knocker 78 to 133, Thruster 54 to 81, Hook Bat 83 to 138, Knight 117 to 127
-- hurt: DATA the type 2 rows of those files, in their order = the gen's `hurt`, by which the server decides. Only for what a client draws (cl_boss.lua): it takes one r for all;
-- a row's own r (Dusk, Soldier) and the ellipsoids' height are not used there yet (D-MOB-23); y = the way beside the bone (Large Body, Knocker, Knight, Creeper)
-- pushbone: DATA, the bone Dusk's push body hangs on. Ours stands it at the target's height over its place (D-MOB-4)
local MobRows = {}

MobRows.LIST = { "shadow", "dusk", "soldier", "neoshadow", "largebody", "hookbat", "knocker", "thruster", "knight", "creeper", "samurai", "dancer" }
MobRows.ROWS = {
	shadow = { label = "Shadow", side = "heartless", sheet = 34, cost = 8, cmds = {},
		ph = 40, r = 40, h = 40, w = 100, target = { up = 57, r = 45, h = 45, bone = "b024", x = 10 },
		hurt = { r = 50, { bone = "b002", x = 4 }, { bone = "b027", x = 25 } } },
	dusk = { label = "Dusk", side = "nobody", sheet = 41, cost = 13, cmds = { [69] = "Reversal", [24] = "Reversal" },
		ph = 113, r = 40, h = 60, w = 100, free_aim = true, pushbone = 24, target = { up = 113, r = 45, h = 80, bone = "b024", x = 0 },
		hurt = { r = 25, { bone = "b043", x = 13, r = 28 }, { bone = "b005", x = 28, r = 20 }, { bone = "b014", x = 28, r = 20 }, { bone = "b005", x = 4, r = 20 },
			{ bone = "b014", x = 4, r = 20 }, { bone = "b024", x = 12, r = 35 }, { bone = "b030", x = 35 }, { bone = "b051", x = 35 } } },
	soldier = { label = "Soldier", side = "heartless", sheet = 33, cost = 12, cmds = { [34] = "Cyclone" },
		ph = 70, r = 45, h = 55, w = 100, free_aim = true, target = { up = 73, r = 45, h = 60, bone = "b028", x = 4 },
		hurt = { r = 40, { bone = "b002", x = 22 }, { bone = "b028", x = 11, r = 45 }, { bone = "b031", x = 26 } } },
	neoshadow = { label = "Neoshadow", side = "heartless", sheet = 9, cost = 10, cmds = { [331] = "Wind Dance" },
		ph = 70, r = 40, h = 50, w = 100, free_aim = true, target = { up = 57, r = 40, h = 55, bone = "b023", x = 4 },
		hurt = { r = 40, { bone = "b002", x = 18 }, { bone = "b024", x = 26 } } },
	largebody = { label = "Large Body", side = "heartless", sheet = 35, cost = 15, cmds = { [35] = "Guard", [36] = "Kickback", [37] = "Full Swing", [480] = "Full Swing" },
		ph = 120, r = 95, h = 95, w = 500, wall = { 130, 150 }, target = { up = 124, r = 90, h = 90, bone = "b034", x = -17 },
		hurt = { r = 30, { bone = "b028", x = -11, r = 90 }, { bone = "b005", x = 15, y = 13, r = 90 }, { bone = "b005", x = -6, y = 19, r = 90 }, { bone = "b040", x = 27, r = 25 },
			{ bone = "b041", x = 19 }, { bone = "b041", x = 55 }, { bone = "b095", x = 27, r = 25 }, { bone = "b096", x = 19 }, { bone = "b096", x = 55 }, { bone = "b073", x = 20, r = 20 } } },
	hookbat = { label = "Hook Bat", side = "heartless", sheet = 56, cost = 8, cmds = { [105] = "Bat Cry" },
		ph = 90, r = 50, h = 70, w = 100, fly = true, wall = { 90, 115 }, target = { up = 107, r = 35, h = 50, bone = "b002", x = 7 },
		hurt = { r = 60, { bone = "b009", x = 3 }, { bone = "b006", x = 23, r = 35 } } },
	knocker = { label = "Aerial Knocker", side = "heartless", sheet = 81, cost = 7, cmds = {},
		ph = 100, r = 75, h = 80, w = 100, fly = true, wall = { 90, 115 }, target = { up = 104, r = 60, h = 100, bone = "b039", x = 6 },
		hurt = { r = 75, { bone = "b039", x = 31 }, { bone = "b007", x = 46, y = 22, r = 65 } } },
	thruster = { label = "Rapid Thruster", side = "heartless", sheet = 38, cost = 7, cmds = { [269] = "Speed Trap", [285] = "Aero Blade" },
		ph = 70, r = 50, h = 50, w = 10, fly = true, wall = { 90, 115 }, target = { up = 68, r = 60, h = 60, bone = "b003", x = 21 },
		hurt = { r = 60, { bone = "b006", x = 25 }, { bone = "b003", x = -11 } } },
	knight = { label = "Armored Knight", side = "heartless", sheet = 36, cost = 7, cmds = { [300] = "Rising Sun", [427] = "Rising Sun" },
		ph = 110, r = 50, h = 60, w = 10, waits = true, target = { up = 121, r = 70, h = 65, bone = "b002", x = 12 },
		hurt = { r = 80, { bone = "b002", x = 6, y = 15 } } },
	creeper = { label = "Creeper", side = "nobody", sheet = 52, cost = 9, cmds = {},
		ph = 30, r = 50, h = 40, w = 10, waits = true, target = { up = 31, r = 60, h = 60, bone = "b023", x = 11 },
		hurt = { r = 30, { bone = "b043", x = 8, y = 3 }, { bone = "b005", x = 25 }, { bone = "b014", x = 25 }, { bone = "b024", x = 2, r = 55 }, { bone = "b035", x = -1, r = 25 },
			{ bone = "b052", x = -1, r = 25 } } },
	samurai = { label = "Samurai", side = "nobody", sheet = 46, cost = 20, cmds = { [301] = "Duel Stance", [302] = "The End" },
		ph = 90, r = 60, h = 65, w = 100, target = { up = 103, r = 60, h = 75, bone = "b002", x = 0 },
		hurt = { r = 40, { bone = "b040", x = 8, r = 20 }, { bone = "b073", x = 22 }, { bone = "b003", x = 0 } } },
	dancer = { label = "Dancer", side = "nobody", sheet = 48, cost = 15, cmds = {},
		ph = 100, r = 40, h = 60, w = 100, target = { up = 120, r = 40, h = 80, bone = "b023", x = 9 },
		hurt = { r = 30, { bone = "b042", x = 15 }, { bone = "b005", x = 31 }, { bone = "b014", x = 31 }, { bone = "b025", x = 0, r = 40 } } },
}

return MobRows
