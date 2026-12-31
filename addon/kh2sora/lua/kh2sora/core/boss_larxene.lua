-- Data Larxene's own numbers (core/bossown.lua says what goes where)
-- Raigou's turn: her script turns her by so much in each of its frames, made for 30 a second; the PC exe steps scripts 60 times a second and halves this one number at this one place of
-- a script (EXE: 0.08 at code word 16904, x 0.5). DATA B_EX400.bdx L16904: push.s 0.08, the same on the disc
local TURN_AT, TURN, HALF = 16 + 2 * 16904 + 2, "\10\215\163\61", "\10\215\35\61" -- the number's place in the file; 0.08 and 0.04 as it holds them
local MERGE, COPY = 682, 10 -- DATA her script: the command (REACTION_CALLBACK), unit argument 1 of the body she makes in it
-- Before a five-body dash and the join she vanishes and waits until the other one has come to it too, and that one comes only while she stands, steps or runs: no limit (DATA her script L13096,
-- L13273). One player cannot strike her without a pause; several can, and the one who waits was not seen again for minutes (tools/boss_larxene_sim.lua). So after PATIENCE
-- frames no hit moves the other one until she comes; its HP counts as ever
local WAITS, PATIENCE, TWIN = { atk_fdash_a_start = true, atk_fdash_b_start = true, atk_jinrai_start = true }, { 900, 180 }, { [20] = true, [30] = true } -- PATIENCE: GUESS; { one player: 15 s, more: 3 s }. One: before the join and in Raigou nothing takes HP from her (DATA L15310), so blows without a finisher could go on for ever
-- A helper copy is made one frame before its first act. When Merge is pressed in just that frame, it has not begun and does not hear that all have to go (as KH2: core/bosskin.lua); it stood
-- about as a third body until Raigou, which then lacked one of its five. Several players press more often in such a frame: one who has had nothing to do for IDLE frames goes, in Merge at once
local HELPER, IDLE = { [21] = true, [31] = true }, 120 -- IDLE: ours (they have an act from their second frame to their last)
local function kin_frame(K)
	local n, late, idle, merging = 0, nil, {}, false
	for _, V in ipairs(K.bodies) do merging = merging or V.boss.unit_args[1] == COPY end
	for _, id in ipairs(K.run.fight.ids) do if K.run.fight.f[id].in_fight then n = n + 1 end end
	for _, V in ipairs(K.bodies) do
		local o = V.boss
		if WAITS[o.act] and TWIN[o.unit_args[1]] and not o.left then
			if o.waits_th ~= o.act_th then o.waits_th, o.waits = o.act_th, 0 end
			o.waits = o.waits + 1
			late = o.waits > PATIENCE[math.min(n, 2)] and o or late
		else o.waits_th = nil end
		o.idles = HELPER[o.unit_args[1]] and V.begun and not o.act and not o.act_queue[1] and (o.idles or 0) + 1 or nil
		if o.idles and o.idles > (merging and 2 or IDLE) and #K.bodies > 1 then idle[#idle + 1] = V.h end
	end
	for _, V in ipairs(K.bodies) do
		local o = V.boss
		o.steady = late ~= nil and late ~= o and TWIN[o.unit_args[1]] and o.act ~= "combination_start" or nil
	end
	return idle
end
return {
	-- DATA B_EX400.mdlx collision: type 1 (ph 90, r 40, h 60), type 3 (bone 2, 15 along it, r 40, h 100); 00objentry 2402 +0x50 = 50, half of Sora's 100: she gives way to him. up: GUESS-light,
	-- as the others' (core/actor.lua): where that point is when she stands, 102 to 107 (gen motions[0].aim; D-BOSS-387). All her bodies are this object
	actor = { larxene = { swept = true, ph = 90, r = 40, h = 60, w = 50, target = { up = 104, r = 40, h = 100, bone = "b002", x = 15 } } },
	def = function(def)
		def.ring_less = true -- (a map without room for all of RING: the host's ring where that is smaller, D-BOSS-386)
		local ai = def.bdx
		if ai:sub(TURN_AT + 1, TURN_AT + 4) == TURN then def.bdx = ai:sub(1, TURN_AT) .. HALF .. ai:sub(TURN_AT + 5) end
		def.kin_frame = kin_frame
		-- one Merge at a time (ours: KH2 has one player). Both twins struck by a finisher at once, each offers it to the one she is after: the second press would end with two bodies that are
		-- each "alone", for the rest of the fight
		def.refuse = function(run, _, cmd)
			if cmd ~= MERGE then return nil end
			for _, p in pairs(run.proxies) do if p.capture then return "merge" end end
			for _, V in ipairs(run.kin and run.kin.bodies or {}) do if not V.boss.left and V.boss.unit_args[1] == COPY then return "merge" end end
		end
	end,
	gen = {
		ENTRY = 2402, PART = 4013,                 -- DATA 00objentry B_EX400: its number, and the part number (word at +0x4C) her script looks her bodies up by
		KIN = { [2402] = { name = "larxene", sheet = "shared", max = 5, with = true } }, -- her script makes herself again (sysobj_appear 2402): every one is she, one HP for all (EXE btlobj_dup_sheet); max: ours
		-- with: her other bodies are about the one she is after, while an act she called them to runs (core/bosskin.lua)
		-- the thread of one bolt of Raigou, six of them: it waits, then a bolt falls where "the target" stands (DATA her script L17212, L17227). One for each fighter; it strikes whoever stands there
		EACH = { [17212] = { size = 68, target = true } },
		-- her room (DATA map/hb33.map; what each is: core/bossgen.lua): walls 842 to 849.4 cm out, all round; a ball r 90 for the fighters and for her (P_EX100.mdlx row 0, B_EX400.mdlx's row of
		-- type 0); the camera's wall 1260.1 less 5 (EXE); she 195 before the middle, Sora 156 behind it (DATA ard hb33 b_81: (-138, -138), (110, 110))
		RING = 850, EDGE = { fighter = 90, self = 90 }, STOP = 752, STOP_SELF = true, CAMERA = 1255, START = { 195, 156 },
		FEATURE = "kh2sora_feature_larxene", MODES = { data = true }, LABELS = "Larxene",
		TIP = "Two Larxenes share one health bar, so hit either one. When the last blow of a combo throws one of them, press Merge and only one is left.",
		MAX_CTX = 128, -- the live threads of one body (ours): Raigou has six bolts for each fighter, 48 for eight
		SONGS = "063",                             -- DATA ard/hb33.ard: field and battle, Story and Data
		BAR_GOES = true, HUD_ANEW = true,                           -- FOOTAGE lx_ap 169.3 s: it comes in as after the others' (core/bossgen.lua)
		AIM_UP = 70,                               -- as Sephiroth's (core/bossgen.lua AIM_UP)
		LANDS = true, FIGHTER_HP = true,
	},
}
