-- An ordinary enemy's reaction command on this screen (plan 2026-12-26 heartless-nobodies, T8). Nothing of its own: cl_bosshud.lua shows it in KH2's slot and sends
-- the press, as a boss's, with the names of core/mobrows.lua (core/bosscmd.lua NAME); the hold is cl_boss.lua's. Both find the enemy by NW2Entity "kh2sora_mob",
-- which sv_mobrc.lua keeps. KH2's sign over the enemy too (core/bosscmd.lua MARK, D-MOB-76)
if not CLIENT then return end
KH2Sora = KH2Sora or {}
