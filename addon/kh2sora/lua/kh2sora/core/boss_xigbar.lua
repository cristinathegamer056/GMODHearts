-- Data Xigbar's own numbers (core/bossown.lua says what goes where), and:
--   own.sees(x, y, z, yaw, pitch, tx, ty, tz) -> bool     is he, at t, in the picture of one whose view is that (sv_boss_xigbar.lua)? x, y, z = where his camera looks (over Sora);
--       u, GMod's degrees (pitch down)
-- His script: DATA B_EX140_LV99.bdx, the same bytes on PC and disc; L = an address in it
--
-- THE INTERFACE of his rooms (lane R), his scope's rules (lane S) and its view (lane V). Functions and formats: core/xigbar_link.lua; made-up givers, so that each can be tested alone:
-- tests/lib/xigbar_fix.lua. A file belongs to one lane; whoever needs a change in this comment or in core/xigbar_link.lua makes it a small commit of its own and says so.
--   R: sv_xigbar_room.lua, core/xigbar_room.lua (new)    S: core/bdxcall/xigbar.lua, sv_xigbar_scope.lua, core/xigbar_snipe.lua (new)    V: cl_boss_xigbar.lua, core/xigbar_view.lua (new)
--   sv_boss_xigbar.lua calls the hooks of R's and then of S's server file (head of sv_boss.lua). In `def` below `shield_flag` and `places[1]` are R's, S's `cams`, `fighter_bones` and `hook_holds`.
--   our notes rows: R D-BOSS-447 to 453, S 454 to 461, V 462 to 469.
-- The state, one a fight, server only: st = Link.state(fight) = { shape, scope, pics }. Places in it: boss space (core/ring.lua), cm. Times: fight.now, KH2 frames.
--   st.shape = 0 plain | 1 holes | 2 beam | 3 strip | 4 square: the numbers of gen/arena_xigbar.lua `shapes[..].n` and of KH2Sora.RingRoom.
--     Changed by his script alone (bg_show; done), which says it once: event { "shape", n } in the hook event(f, e, t, h). Whether it was a change or the way back: n == 0.
--     R acts on that event (RingRoom, everybody along). Its text on his entity (RingEdge) brings walls and picture to every client: nothing else to send. No such shape in this build:
--     RingRoom gives nil, the old floor stays, st.shape is still what the script believes.
--   st.scope = nil | { who, t0, height, closeup, zoom, at = { x, y, z } }      made and ended by S alone (camera_begin_scope, camera_end_scope; and when who dies, leaves or is out)
--     who = id of the fighter whose screen it is, the same to its end; height = cm the eye is over his place; at = what the scope looks at, zoom 0 .. 1: both new in any frame
--     The eye is Link.eye for both: S judges by it whether Break opens, V draws from it. S never asks a client where it looked.
--   st.pics = { [handle] = { seq, t, x, y, who } }      his picture on a screen (obj_show_picture and what changes it; S). seq = its sequence: 0 aim, 1 aim after a shot, 2 Break is open,
--     3 the scope ends (L10733), 4 the room changes (L16281). who = nil: on every fighter's screen (4). t is new whenever seq is. S takes one out when it is over or its scope is
--   A shot with a command (attack_set_rc; S): attack.rc = { cmd, r, h } of core/bossrun.lua offer_ball, which offers it, moves its sign and hands the press to his script; and
--     attack.rc.owner = the handle set by attack_set_rc_owner, attack.rc.recv = the word attack_set_rc was given, which attack_rc_receiver gives back: his script's own record of the shot, not
--     who pressed (EXE).
-- To the clients, by sv_xigbar_scope.lua at the end of each KH2 frame (done; S goes on with it), on the fighter himself:
--   NW2String kh2sora_xigview = Link.text: scope (his screen is the scope's), t0, height, closeup, seq, t, x, y; t0 and t = server times. "" = nothing of it. Sent when it changes
--   NW2Vector kh2sora_xigaim (GMod's place), NW2Float kh2sora_xigzoom: st.scope.at and zoom, in every frame of his scope, only to that fighter
--   Break and Warp Snipe come as every reaction command (core/bosscmd.lua, cl_bosshud.lua), his camera cuts as camera_warp: V has no message of its own and sends none
local Own = {
	gen = {
		ENTRY = 2501, PART = 4004,                 -- DATA 00objentry B_EX140_LV99: its number, its part number (word at +0x4C)
		FEATURE = "kh2sora_feature_xigbar", MODES = { data = true }, LABELS = "Xigbar",
		TIP = "Guard or Reflect sends Xigbar's red shots back at him. When his room has changed, the last blow of a combo brings the whole floor back.",
		SONGS = "185",                             -- DATA ard/eh10.ard: The 13th Dilemma
		BAR_GOES = true, HUD_ANEW = true,                           -- FOOTAGE xi_ps 3883.0 s: it comes in as after the others' (core/bossgen.lua)
		AIM_UP = 70,                               -- as Sephiroth's (core/bossgen.lua AIM_UP)
		LANDS = true, FIGHTER_HP = true,
		-- his room, cm from its middle. DATA map/eh10.map type 6: the plain floor's farthest corner 1798, its nearest wall 780; less a fighter's r 90 = STOP
		RING = 1800, STOP = 690, STOP_SELF = true,
		EDGE = { fighter = 90, self = 130 },       -- DATA P_EX100.mdlx and B_EX140_LV99.mdlx, collision row 0
		CAMERA = 3094,                             -- DATA map/eh10.map type 11: 3099.9, less 5
		START = { 200, 150 },                      -- DATA ard/us/eh10.ard b_80: he (0, 200), Sora (0, -150)
		LEAP = 2000,                               -- his scope's ledge, 1900 out (DATA L19891), and room to spare (ours)
		-- atk_shot makes his object again (L14248 sysobj_appear 2501) with unit argument 1 = 1: only the arms, which shoot through a portal beside Sora. Its OBJ_INIT sets the sheet anew
		-- (btlobj_set_sheet 252), nothing can touch it (its flags 1, 3 and 5), so nothing of it is his HP. max 3: he and one pair, and one more on its way out (ours)
		KIN = { [2501] = { name = "xigbar", sheet = "own", max = 3 } },
		-- the attacks that the map ends (DATA 00battle atkp: bit 0 of their Flags): the blue bolt, the storm's two (attack_is_hit_bg, L7987, L5000), the red shots and what is sent back
		-- (attack_is_hit, which asks for the map as well: L1575, L2525, L9389; D-BOSS-544). The scope's two (L21875, L22807) begin on his ledge, on a player's map beyond its walls: a floor ends them
		BG_ROWS = { [1202] = true, [1203] = true, [1448] = true, [1200] = true, [1201] = true, [1319] = true, [1320] = true, [1204] = "floor", [1705] = "floor" },
	},
	-- DATA B_EX140_LV99.mdlx collision: type 1 (ph 100, y -20, r 60, h 90), type 3 (bone 96, -16 along it, r 40, h 100); 00objentry 2501 +0x50 = 500. up: GUESS-light, as the others'
	-- (core/actor.lua): where that point is when he stands, 127 to 129 (gen motions[0].aim; -44 to 197 in his other motions: D-BOSS-470). His arms' body has the same row
	actor = { xigbar = { swept = true, ph = 120, r = 60, h = 90, w = 500, target = { up = 128, r = 40, h = 100, bone = "b096", x = -16 } } },
	def = function(def, t)
		def.ring_less = 780 -- cm: a map without room for all of RING: up to the nearest wall of the plain floor (above)
		def.walls = 780 -- cm, where this build has not his room (gen/arena_xigbar.lua): he warps to no place behind the nearest wall
		def.shield_flag = true -- nothing hits him while his script has his flag 8 on (EXE; core/bossrun.lua shielded)
		def.bg_shows = true -- (core/bossrun.lua attack_map)
		def.returns = true -- what a fighter sends back (1319, 1320) is that fighter's hit on him (core/bossrun.lua thrown)
		def.cams = def.cams or t and t.cams -- (his cuts: the scope's first eye and their ends, core/xigbar_snipe.lua)
		-- cm over a fighter's feet: bone 140 (his head) in the pose of DATA P_EX100.mdlx; 0x4001 = his middle: EXE with DATA P_EX100.mdlx, collision row 1. As he stands (D-BOSS-459)
		def.fighter_bones = { [140] = 141.2, [0x4001] = 85 }
		-- .. and how far the head goes from there while Sora stands (D-BOSS-671): in KH2 it is never still, and his aim lives on that (a way of exactly 0 is no direction: it stays 0 for good,
		-- EXE). To his side, up, ahead: half of the way the head goes in one round of the battle stance (DATA P_EX100.mset 0, 300 GFR). Its course as sines: ours
		def.fighter_sways = { [140] = { 10, 2.9, 9.2, 300 } }
		def.hook_holds = true -- (core/bossobj.lua capture)
		def.lid = 1000 -- cm: .. and no higher than the lid of KH2's unseen box (DATA map/eh10.map type 6: 1000 up in all five shapes; core/ring.lua)
		def.bolt = 254 -- his capture motion on the blue bolt (DATA B_EX140_LV99.bdx L4562), whose place is inside the room; the scope's (255) is not (sv_boss.lua place)
		def.hangs = true -- Warp Snipe: he puts Sora in the air, at his shot's height (core/bossobj.lua o.hangs)
		def.own_cams = true -- his cuts name himself or nobody (L19997, L20173, L23629): core/xigbar_snipe.lua event says whose screen, not whom he holds
		-- where obj_set_pos means a place of his room (core/bossrun.lua placed): the marks of the changed rooms, which must come first (core/xigbar_room.lua keeps them on the floor that is there),
		-- and the ledge of the scope
		def.places = { { 16205, 17588 }, { 19891, 20173 }, { 23543, 23739 } }
	end,
}

local BACK = 165 -- u: KH2's camera behind Sora, 420 cm (core/params.lua camDistDef)
local UP = 0.75 * math.tan(0.75) -- half the picture's height: camFovH 1.5 rad across 640 of 640 x 480 (core/params.lua)
local WIDE = UP * 16 / 9 -- (ours: a wide screen)
local BODY = 40 -- u: his size, so that he is seen at the edge too (ours)
function Own.sees(x, y, z, yaw, pitch, tx, ty, tz)
	local a, b = math.rad(yaw), math.rad(pitch)
	local ca, sa, cb, sb = math.cos(a), math.sin(a), math.cos(b), math.sin(b)
	local dx, dy, dz = tx - x + ca * cb * BACK, ty - y + sa * cb * BACK, tz - z - sb * BACK
	local ahead = dx * ca * cb + dy * sa * cb - dz * sb
	local side = dy * ca - dx * sa
	local up = dx * ca * sb + dy * sa * sb + dz * cb
	return ahead > -BODY and math.abs(side) <= math.max(ahead, 0) * WIDE + BODY * math.sqrt(1 + WIDE * WIDE) and math.abs(up) <= math.max(ahead, 0) * UP + BODY * math.sqrt(1 + UP * UP)
end

return Own
