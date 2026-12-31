-- Data Xaldin's own numbers (core/bossown.lua says what goes where)
local mod
local function own() -- (server only: asked for when a fight begins)
	if not mod then
		if include then mod = include("kh2sora/core/xaldin.lua") else mod = require("kh2sora.core.xaldin") end
	end
	return mod
end
return {
	gen = {
		ENTRY = 2507, PART = 4003,                 -- DATA 00objentry B_EX130_LV99: its number, its part number (word at +0x4C)
		-- his room (what each is: core/bossgen.lua). DATA map/bb15.map: the farthest corner of its walls (type 6) 2682.8 from the middle, the nearest wall 769.9 less Sora's 90 (D-BOSS-421);
		-- the camera's mesh (type 11) 2909.0, less 5 (EXE). The bodies: DATA P_EX100.mdlx row 0, B_EX130_LV99.mdlx 130. The start: DATA ard/us bb15 b_80, he (0, -400), Sora (0, -50)
		RING = 2685, EDGE = { fighter = 90, self = 130 }, STOP = 679, STOP_SELF = true, CAMERA = 2904, START = { 400, -50 },
		BG_ROWS = { [1981] = true },               -- DATA 00battle atkp 1981, Flags bit 0: the ball of wind ends at the map (EXE)
		-- DATA his script: W4460 = the Jumps of "the player": here of each one (core/xaldin.lua). Learn (649) is for everybody near a lance (spec; D-BOSS-422); Jump is not a word about whom he
		-- goes for either
		OWN_WORDS = { 4460 }, RC_ALL = { [649] = true, [647] = true },
		MAX_CTX = 160,                             -- (ours, as Axel's: his own 40, and up to four for each fighter who jumps)
		FEATURE = "kh2sora_feature_xaldin", MODES = { data = true }, LABELS = "Xaldin",
		TIP = "The wind around Xaldin stops almost all of your damage. To break it, stand close to one of his lances, press Learn, then use Jump in the menu.",
		SONGS = "185",                             -- DATA ard/bb15.ard: The 13th Dilemma
		BAR_GOES = true, HUD_ANEW = true,                           -- FOOTAGE xl_ps_4140 4356.2 s: it comes in as after the others' (core/bossgen.lua)
		AIM_UP = 70,                               -- as Sephiroth's (core/bossgen.lua AIM_UP)
		LANDS = true, FIGHTER_HP = true,
	},
	-- DATA B_EX130_LV99.mdlx collision (push: ph 120, r 50, h 100; target: bone 96, 5 along it, r 45, h 100); 00objentry 2507 +0x50 = 1000. up: GUESS-light, as the older bosses': where that bone is
	-- when he stands (he hovers), 187 to 205 (gen motions[0].aim)
	actor = { xaldin = { swept = true, ph = 120, r = 50, h = 100, w = 1000, target = { up = 196, r = 45, h = 100, bone = "b096", x = 5 } } },
	def = function(def)
		def.watches = { [252] = true, [253] = true, [254] = true } -- (DATA 03system cmd 647: CmdCamera 3, the camera looks at the target; FOOTAGE Data Xaldin 4680.9 to 4681.4 s; D-BOSS-433)
		def.leaps, def.follows, def.throws, def.lock = true, true, true, true -- (Jump: core/bossobj.lua o.leap; the wave of its landing hangs on an effect and is the player's; 1,191)
		def.bg_shows = true -- (the ball of wind, atkp 1981: core/bossrun.lua attack_map)
		def.ring_less = true -- (his room is the largest of all: D-BOSS-420)
		def.wired = function(run, o, lib) own().wire(run, o, lib) end
		def.proxied = function(run, p, id) own().proxied(run, p, id) end
		def.refuse = function(run, id, cmd) return own().refuse(run, id, cmd) end
		-- his half of Jump has three more balls beside the blow's (atkp 162, Power 0, DATA): no hit
		for _, c in pairs(def.captures or {}) do
			for i = #(c.blade or {}), 1, -1 do
				local r = def.tables.atkp[c.blade[i].atkp]
				if r and (r.power or 0) == 0 then table.remove(c.blade, i) end
			end
		end
	end,
}
