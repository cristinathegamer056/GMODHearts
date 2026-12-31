-- kh2sora loader. Shared: runs on server and client (Task 4 minimal loader, extended in Task 11 / 13).
KH2Sora = KH2Sora or {}

-- Feature switches and debug flags (replicated: the server's value reaches the client). autoexec.cfg runs before Lua
-- and drops these ("Unknown command", seen in Task 14), single player runs no server.cfg: set them with the console,
-- or for a test with the live file (Start-Copy -Live, then Send-Live 'set kh2sora_...').
CreateConVar("kh2sora_feature_camera", "1", FCVAR_REPLICATED, "1 = KH2 field camera (Task 14)", 0, 1)
CreateConVar("kh2sora_feature_roll", "1", FCVAR_REPLICATED, "1 = Dodge Roll (Square / Shift) reaches Sora's locomotion", 0, 1)
CreateConVar("kh2sora_feature_hurt", "1", FCVAR_REPLICATED, "1 = GMod damage becomes KH2 hit reactions (flinch / blow), no fall damage", 0, 1)
CreateConVar("kh2sora_roll_level", "4", FCVAR_REPLICATED, "Dodge Roll level 0..4 (default 4; 0 = vanilla fresh Sora: no roll)", 0, 4)
-- side job c (s8): Spike for GMod's Stun Club freeze on Sora -> the KH2 club hit reaction (core/spikestun.lua); default 1 since s8 (approved after the real-bot test)
CreateConVar("kh2sora_feature_spikestun", "1", FCVAR_REPLICATED, "1 = Spike's Stun Club (Spike for GMod) makes Sora play his KH2 hit reaction instead of freezing in place", 0, 1)
-- guard plan task 3: KH2 Guard (Square / Shift with the stick at rest; with the stick active it stays the Dodge Roll)
CreateConVar("kh2sora_feature_guard", "1", FCVAR_REPLICATED, "1 = KH2 Guard: Square / Shift standing still guards; a block from the front plays Reflect", 0, 1)
-- fbguard (a player's wishes, 2026-12-19; both are KH2's own behaviour, our notes D-FB-1 / D-FB-2); default 0 until it is tried
CreateConVar("kh2sora_feature_guardface", "1", FCVAR_REPLICATED, "1 = (with kh2sora_feature_guard and _lockon 1) a Guard turns Sora to his locked target, else to the auto target, at once, as in KH2", 0, 1)
-- easyguard (decided, 2026-12-29: Sephiroth's last blow at the end of a Guard; ours, not KH2's: default 0, our notes D-FB-3)
CreateConVar("kh2sora_feature_easyguard", "0", FCVAR_REPLICATED, "1 = (with kh2sora_feature_guard 1) a Guard blocks until its move is over; 0 = as KH2, only its first part blocks", 0, 1)
-- aerialrec plan task 1: KH2 Aerial Recovery (default 1); the ability = KH2's equip state
CreateConVar("kh2sora_feature_aerialrecovery", "1", FCVAR_REPLICATED, "1 = KH2 Aerial Recovery: jump 16+ frames into a blow flips Sora upright", 0, 1)
CreateConVar("kh2sora_ability_aerialrecovery", "1", FCVAR_REPLICATED, "1 = Sora has Aerial Recovery equipped (a fresh KH2 Sora does; the ability menu replaces this)", 0, 1)
-- aircombo1 task 1: the air combo feature (0 = exactly main) and the combo abilities (copies equipped, 0..3; the ability menu replaces these)
CreateConVar("kh2sora_feature_aircombo", "1", FCVAR_REPLICATED, "1 = KH2 air combo stage 1: A332 faces the lock, the A332 / A333 / Guard root spin, and the combo abilities (kh2sora_ability_*)", 0, 1)
CreateConVar("kh2sora_ability_aircomboplus", "1", FCVAR_REPLICATED, "N = copies of Air Combo Plus equipped (KH2 item 0xA3: air combo +1 each; the ability menu replaces this)", 0, 3)
CreateConVar("kh2sora_ability_finishingplus", "1", FCVAR_REPLICATED, "N = copies of Finishing Plus equipped (KH2 item 0x189: finishers +1 each; the ability menu replaces this)", 0, 3)
CreateConVar("kh2sora_ability_negativecombo", "0", FCVAR_REPLICATED, "N = copies of Negative Combo equipped (KH2 item 0x18A: ground and air combo -1 each; the ability menu replaces this)", 0, 3)
CreateConVar("kh2sora_ability_combomaster", "1", FCVAR_REPLICATED, "1 = Combo Master equipped (combos continue without hits)", 0, 1)
-- aircombo2 task 1: air combo stage 2 feature (0 = exactly main) and the four air abilities
CreateConVar("kh2sora_feature_airfinish", "1", FCVAR_REPLICATED, "1 = KH2 air combo stage 2: the air ability swings (kh2sora_ability_aerial*), range 3 holds, the air-end command lock, KH2 repeat hits", 0, 1)
CreateConVar("kh2sora_ability_aerialsweep", "1", FCVAR_REPLICATED, "1 = Aerial Sweep equipped (KH2 item 269, stat 97; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_aerialspiral", "1", FCVAR_REPLICATED, "1 = Aerial Spiral equipped (KH2 item 270, stat 98; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_aerialfinish", "1", FCVAR_REPLICATED, "1 = Aerial Finish equipped (KH2 item 272, stat 100; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_aerialdive", "1", FCVAR_REPLICATED, "1 = Aerial Dive equipped (KH2 item 560, stat 178; the ability menu replaces this)", 0, 1)
-- abilities_a task 1: KH2 ground abilities stage A (0 = exactly main) and its six abilities (item / stat: Kairi sora.c
-- PTYA_AB, DATA 03system item +4; AP Kairi sora_abil.h AB_TAB; Combo Plus 0xA2 EXE, cap 3 GUESS)
CreateConVar("kh2sora_feature_abilities_a", "1", FCVAR_REPLICATED, "1 = KH2 ground abilities stage A: Slapshot / Dodge Slash / Slide Dash / Guard Break / Flash Step (kh2sora_ability_*), Combo Plus, their deflect windows", 0, 1)
CreateConVar("kh2sora_ability_slapshot", "1", FCVAR_REPLICATED, "1 = Slapshot equipped (KH2 item 262, stat 90; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_dodgeslash", "1", FCVAR_REPLICATED, "1 = Dodge Slash equipped (KH2 item 263, stat 91; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_slidedash", "1", FCVAR_REPLICATED, "1 = Slide Dash equipped (KH2 item 264, stat 92; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_guardbreak", "1", FCVAR_REPLICATED, "1 = Guard Break equipped (KH2 item 265, stat 93; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_flashstep", "1", FCVAR_REPLICATED, "1 = Flash Step equipped (KH2 item 559, stat 177; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_comboplus", "1", FCVAR_REPLICATED, "N = copies of Combo Plus equipped (KH2 item 0xA2: ground combo +1 each; the ability menu replaces this)", 0, 3)
-- abilities_b task 1: KH2 ground abilities stage B (0 = exactly as before) and its two abilities (tags as stage A)
CreateConVar("kh2sora_feature_abilities_b", "1", FCVAR_REPLICATED, "1 = KH2 ground abilities stage B: Explosion / Vicinity Break (kh2sora_ability_*), body attack volumes, range-27 i-frames, Vicinity Break's deflect window", 0, 1)
CreateConVar("kh2sora_ability_explosion", "1", FCVAR_REPLICATED, "1 = Explosion equipped (KH2 item 266, stat 94; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_vicinitybreak", "1", FCVAR_REPLICATED, "1 = Vicinity Break equipped (KH2 item 562, stat 180; the ability menu replaces this)", 0, 1)
-- abilities_c task 1: KH2's condition moves (0 = exactly as before) and their six abilities (tags as stage A)
CreateConVar("kh2sora_feature_abilities_c", "1", FCVAR_REPLICATED, "1 = KH2 ground abilities stage C: Upper Slash / Finishing Leap / Horizontal Slash (Square in a combo), Counterguard (Attack in Reflect), Retaliating Slash (Square in a blow), Magnet Burst (air finisher) (kh2sora_ability_*)", 0, 1)
CreateConVar("kh2sora_ability_upperslash", "1", FCVAR_REPLICATED, "1 = Upper Slash equipped (KH2 item 137, stat 18; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_finishingleap", "1", FCVAR_REPLICATED, "1 = Finishing Leap equipped (KH2 item 267, stat 95; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_horizontalslash", "1", FCVAR_REPLICATED, "1 = Horizontal Slash equipped (KH2 item 271, stat 99; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_counterguard", "1", FCVAR_REPLICATED, "1 = Counterguard equipped (KH2 item 268, stat 96; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_retaliatingslash", "1", FCVAR_REPLICATED, "1 = Retaliating Slash equipped (KH2 item 273, stat 101; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_magnetburst", "1", FCVAR_REPLICATED, "1 = Magnet Burst equipped (KH2 item 561, stat 179; the ability menu replaces this)", 0, 1)
-- support_a task 3: KH2's damage support abilities (0 = exactly as before) and its six abilities (item / stat DATA 03system;
-- rules core/support.lua). The help starts with KH2's own words for the two Boosts. Copies: caps of 3 are GUESS (as the others).
CreateConVar("kh2sora_feature_support", "1", FCVAR_REPLICATED, "1 = KH2 support abilities stage A: Second Chance, Once More, Damage Control, Combo Boost, Air Combo Boost, Defender (kh2sora_ability_*)", 0, 1)
CreateConVar("kh2sora_ability_secondchance", "1", FCVAR_REPLICATED, "1 = Second Chance equipped: a deadly hit leaves 1 HP, if he had more than 1 (KH2 item 415, stat 127; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_oncemore", "1", FCVAR_REPLICATED, "1 = Once More equipped: a deadly hit while he is still reeling from an earlier one leaves 1 HP (KH2 item 416, stat 128; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_damagecontrol", "1", FCVAR_REPLICATED, "N = copies of Damage Control equipped: half damage at 1/4 HP or less, 2 copies at 1/2 (KH2 item 542, stat 176; the ability menu replaces this)", 0, 2)
CreateConVar("kh2sora_ability_comboboost", "1", FCVAR_REPLICATED, "N = copies of Combo Boost equipped: increases the damage of the finishing move on the ground relative to the number of hits in the combo, +10% per hit each (KH2 item 390, stat 102; the ability menu replaces this)", 0, 3)
CreateConVar("kh2sora_ability_aircomboboost", "1", FCVAR_REPLICATED, "N = copies of Air Combo Boost equipped: increases the damage of the finishing move in the air relative to the number of hits in the combo, +10% per hit each (KH2 item 391, stat 103; the ability menu replaces this)", 0, 3)
CreateConVar("kh2sora_ability_defender", "1", FCVAR_REPLICATED, "N = copies of Defender equipped: Defense +3 each at 1/4 HP or less, against another Sora's Keyblade only (KH2 item 414, stat 126; the ability menu replaces this)", 0, 3)
-- phase 3 (combat; default 1 since s7, approved): attack reaches Sora only with kh2sora_feature_combat 1 AND the Keyblade (weapon_kh2_keyblade) out
-- (spec 7); the R1 / mouse 2 lock-on with kh2sora_feature_lockon 1 (Keyblade out too; weapons task 10: with
-- kh2sora_feature_weapons 1 any weapon, R1 / mouse 3 toggle).
CreateConVar("kh2sora_feature_combat", "1", FCVAR_REPLICATED, "1 = KH2 attacks (Keyblade out: Circle / Cross by layout, mouse 1) and the auto target", 0, 1)
CreateConVar("kh2sora_feature_lockon", "1", FCVAR_REPLICATED, "1 = KH2 lock-on (R1 / mouse 2 toggle; R2 + right-stick flick or mouse-2 sweep switches with the Keyblade; with kh2sora_feature_weapons 1 any weapon: R1 / mouse 3 toggle, R2 + flick switches)", 0, 1)
CreateConVar("kh2sora_pvp", "0", FCVAR_REPLICATED, "1 = other players can be targeted and hit by Sora", 0, 1)
-- duel plan task 2: consented Sora-vs-Sora Keyblade duels (sh_duel.lua); independent of kh2sora_pvp
CreateConVar("kh2sora_feature_duel", "1", FCVAR_REPLICATED, "1 = Sora players can duel each other with the Keyblade (needs kh2sora_feature_combat 1)", 0, 1)
CreateConVar("kh2sora_debug_duel", "0", FCVAR_REPLICATED, "1 = log the duel prompt / reaction slot state on change (kh2sora: duel: prompt ..., duel: slot ...)", 0, 1)
-- weapons plan task 3: other GMod weapons in Sora's hand (melee through the KH2 combo, gun poses, shoulder camera)
CreateConVar("kh2sora_feature_weapons", "0", FCVAR_REPLICATED, "1 = Sora holds GMod weapons: melee via the KH2 combo, gun poses and steering (weapons plan)", 0, 1)
-- T11 follow-up (wish "Draw them in his hand"): an addon weapon whose world model has no R_Hand bone is drawn by cl_weapons.lua in his hand
CreateConVar("kh2sora_feature_wephand", "0", FCVAR_REPLICATED, "1 = (with kh2sora_feature_weapons 1) a weapon whose world model has no R_Hand bone is drawn in Sora's right hand, gripped from its bounding box", 0, 1)
CreateConVar("kh2sora_debug_weapons", "0", FCVAR_REPLICATED, "1 = log weapon kind changes and the world-model hide / show (kh2sora: WPN ..., WEAPON ...)", 0, 1)
CreateConVar("kh2sora_hp_scale", "5", FCVAR_REPLICATED, "KH2 damage / HP x this = GMod HP (tuning, not a KH2 value)", 0.01, 1000)
-- D-BOSS-89: a dead Sora floats in KH2's Game Over motion instead of lying there as a ragdoll (sv_float.lua); each player chooses with kh2sora_float
CreateConVar("kh2sora_feature_float", "1", FCVAR_REPLICATED, "1 = a beaten Sora floats where he died, as on KH2's Game Over screen (each player's own kh2sora_float 0 = the ragdoll); 0 = the ragdoll for everybody", 0, 1)
-- costumes plan task 3 (sh_costume.lua): Sora's world costumes; each player chooses with kh2sora_costume. A look only
CreateConVar("kh2sora_feature_nametags", "1", FCVAR_REPLICATED, "1 = players see each other's names and health over their heads (multiplayer; each player's own kh2sora_nametags); 0 = nobody does, for example for hide and seek", 0, 1)
CreateConVar("kh2sora_feature_costumes", "1", FCVAR_REPLICATED, "1 = Sora can wear his world costumes (each player's own kh2sora_costume; needs a build with them); 0 = everybody sees his normal clothes", 0, 1)
-- Roxas's own clothes in the Drive Forms (sh_formclothes.lua); each player chooses with kh2sora_form_clothes. A look only
CreateConVar("kh2sora_feature_formclothes", "1", FCVAR_REPLICATED, "1 = Roxas has clothes of his own in each Drive Form (each player's own kh2sora_form_clothes; needs a build with them); 0 = everybody sees his normal clothes", 0, 1)
CreateConVar("kh2sora_debug_camera", "0", FCVAR_REPLICATED, "1 = log the KH2 camera (kh2sora: CAM ...)", 0, 1)
-- s7 combo-smooth: KH2's battle mode (an enemy within 1200 cm: battle idle / walk / run, the pose every ground swing starts
-- and ends on; core/bstance.lua) and the drawn facing / motion time between physics steps and ticks (core/drawsmooth.lua). Both default 1 since s7 (combo_smooth.live passed, approved)
CreateConVar("kh2sora_feature_battlestance", "1", FCVAR_REPLICATED, "1 = KH2 battle mode: battle idle / walk / run while an enemy is within 12 m", 0, 1)
CreateConVar("kh2sora_stance_range", "12", FCVAR_REPLICATED, "How near an enemy must be for Sora's battle idle / walk / run, 3..50 metres (12 = KH2's 1200 cm; above it the lock-on reaches as much farther; the Drive rules keep KH2's; the GMODHearts menu slider sets it, host / admin)", 3, 50)
CreateConVar("kh2sora_feature_drawsmooth", "1", FCVAR_REPLICATED, "1 = Sora's facing and pose drawn between physics steps and server ticks", 0, 1)
-- combofix D1: with drawsmooth 1, the local Sora's drawn motion time / facing = the mode clock read at the origin's render
-- time (core/drawsmooth.lua DS.draw: 60 GFR/s of real time on every frame); 0 = the s7 per-frame clock (DS.sample)
CreateConVar("kh2sora_feature_drawclock", "1", FCVAR_REPLICATED, "1 = (with kh2sora_feature_drawsmooth 1) the local Sora's pose runs on the engine's tick clock, exactly 60 KH2 frames per second", 0, 1)
-- combofix D4 / C4 (chain timing): KH2's motion clock (a new motion shows GFR 0, then 2, 3 ...: EXE) and an
-- attack press read on the frame it comes (between the 2-GFR Loco steps), so a chain lands on KH2's frame
CreateConVar("kh2sora_feature_chaintime", "1", FCVAR_REPLICATED, "1 = KH2's motion clock (0 then 2) and attack presses read on their own frame (combo chain timing)", 0, 1)
-- Reflect fix (our notes, extended): Sora's mover ignores a free physics prop his hull already starts inside, as
-- it does an actor (a blocked thrown crate overlapping him cut the Reflect into a fall). Default 1 (project decision).
-- P2 (landing blow): KH2's actor push-out (EXE) instead of the mover's wall-stop against NPCs / players
CreateConVar("kh2sora_feature_actorpush", "1", FCVAR_REPLICATED, "1 = NPCs / players never stop Sora's movement: overlapping bodies are pushed apart, shared by weight (KH2's actor push-out)", 0, 1)
-- combofix drawn-origin fix (b) / (c) (landing-drawnorigin.md): the local Sora drawn at our own origin, between the
-- last two ticks at the drawn clock (as his pose), never past the newest tick; his facing from the same two ticks.
-- Default 0 until it is tried
-- draworigin job: with actorpush 1, Sora is also put back on his mover's origin after the server's physics step (the shadow
-- pushes him there, after the Tick-hook put-back): no dented origin reaches a snapshot. Default 0 until it is tried
CreateConVar("kh2sora_feature_pushpost", "1", FCVAR_REPLICATED, "1 = (with kh2sora_feature_actorpush 1) Sora is put back on his own origin after the physics step too, so the physics shadow's push never reaches a snapshot", 0, 1)
-- pushfix: the physics shadow's pull back along his own way (a lunge through an actor) is put back as well (core/shadowpull.lua)
CreateConVar("kh2sora_feature_pushpull", "1", FCVAR_REPLICATED, "1 = (with kh2sora_feature_actorpush / pushpost 1) a swing that passes through an enemy keeps its whole KH2 distance: the physics shadow's pull back is undone, not taken as a teleport", 0, 1)
-- shadowlag work: the same for a move faster than the physics shadow, with no actor near (core/shadowpull.lua SP.lag)
CreateConVar("kh2sora_feature_shadowlag", "1", FCVAR_REPLICATED, "1 = (with kh2sora_feature_actorpush / pushpost 1) a fast move keeps its whole KH2 distance: an origin left behind on his own way by the physics shadow is put back, not taken as a teleport", 0, 1)
CreateConVar("kh2sora_feature_draworigin", "1", FCVAR_REPLICATED, "1 = (with kh2sora_feature_drawsmooth / drawclock 1) the local Sora is drawn at his own tick origins on the pose's clock, never past the newest tick (no extrapolation overshoot)", 0, 1)
CreateConVar("kh2sora_feature_propoverlap", "1", FCVAR_REPLICATED, "1 = Sora's movement ignores a free physics prop (prop_physics / func_physbox) or a turning door he is already inside, as an NPC / player (one under his feet lifts him onto it), so it cannot cut a Reflect into a fall", 0, 1)
-- recovery work (landing-blow P3, our notes): KH2's A010 (EXE): when idle is asked and the playing motion's
-- variant class (battle / field) differs from the idle's, Sora first plays A010 (slot 27 lowering the Keyblade after a
-- swing / Guard in field mode, slot 24 raising it after a land / roll / hurt in battle mode or when battle mode starts while
-- he stands). core/animpick.lua; needs a Convert-Sora build with the a010_24 / a010_27 sequences
CreateConVar("kh2sora_feature_recovery", "1", FCVAR_REPLICATED, "1 = KH2's stance-switch motion A010 before the idle when the battle / field variant changes (after a swing out of battle, a landing in battle, a battle-mode flip while standing)", 0, 1)
CreateConVar("kh2sora_debug_drawclock", "0", FCVAR_REPLICATED, "1 = every client logs its Soras' drawn motion clock every frame (kh2sora: DCLK ...)", 0, 1)
-- sound plan task 5: KH2 sound playback (cl_sound.lua; client ConVars kh2sora_snd_voice / kh2sora_snd_gain live there)
CreateConVar("kh2sora_feature_sound", "1", FCVAR_REPLICATED, "1 = Sora plays his KH2 sounds and voices (each client plays the keys its own build has clips for; the server sends keys only)", 0, 1)
CreateConVar("kh2sora_debug_sound", "0", FCVAR_REPLICATED, "1 = log every fired sound trigger (kh2sora: SND fire / stop / lock ...)", 0, 1)
-- sndfix2: the Guard clang (sys11) from cl_sound.lua when cl_fx.lua will not play it (fx off or no gen/fx.lua); core/guardclang.lua
CreateConVar("kh2sora_feature_guardclang", "1", FCVAR_REPLICATED, "1 = the Guard spark's clang plays even without the effects (kh2sora_feature_fx 0 or no gen/fx.lua); never twice", 0, 1)
-- fx plan task 5: KH2's Keyblade trail, hit sparks and Guard spark (cl_fx.lua; data gen/fx.lua from Setup)
CreateConVar("kh2sora_feature_fx", "1", FCVAR_REPLICATED, "1 = KH2 Keyblade effects: the swing trail, hit sparks and the Guard spark (+ its sound)", 0, 1)
CreateConVar("kh2sora_debug_fx", "0", FCVAR_REPLICATED, "1 = log the effects (kh2sora: FX spawn / trail on|off / guard / hit ...)", 0, 1)
-- drive task 7: KH2 Drive Forms stage 1 (sv_drive.lua; 0 = exactly main) and its three settings (spec decisions
-- 4 / 7 / 11; the GMODHearts menu sets them, host / admin: kh2sora_set_form_level / _form_keyblade (stage 1 aliases
-- kh2sora_set_valor_level / _valor_keyblade) / _drive_max; master task 1: each Forms.DEFS row names its lvCvar / kbCvar)
CreateConVar("kh2sora_feature_drive", "1", FCVAR_REPLICATED, "1 = KH2 Drive Forms stage 1: the Drive gauge, Valor Form (picker: kh2sora_drive_menu / pad D-pad Up) and High Jump", 0, 1)
CreateConVar("kh2sora_valor_level", "7", FCVAR_REPLICATED, "Valor Form level 1..7 (KH2 form LV: form gauge bars, High Jump; the GMODHearts menu slider sets it)", 1, 7)
CreateConVar("kh2sora_valor_keyblade", "30", FCVAR_REPLICATED, "Keyblade set code in Valor's form slot (KH2 W_EX010_<code>; the GMODHearts menu picks it)")
-- wisdom task 8: Drive Forms stage 2 (Wisdom Form, needs kh2sora_feature_drive 1; base Sora's Quick Run comes with it); 0 = main
CreateConVar("kh2sora_feature_wisdom", "1", FCVAR_REPLICATED, "1 = KH2 Wisdom Form (Drive Forms stage 2; needs kh2sora_feature_drive 1): picker row, Wisdom's model, momentum, the Attack shots, and Quick Run (base Sora too)", 0, 1)
CreateConVar("kh2sora_wisdom_level", "7", FCVAR_REPLICATED, "Wisdom Form level 1..7 (KH2 form LV: form gauge bars, Quick Run; the GMODHearts menu slider sets it)", 1, 7)
-- master task 7: Drive Forms stage 4 (Master Form, needs kh2sora_feature_drive 1) and base Sora's Aerial Dodge; defaults 0 = main
CreateConVar("kh2sora_feature_master", "1", FCVAR_REPLICATED, "1 = KH2 Master Form (Drive Forms stage 4; needs kh2sora_feature_drive 1): picker row, Master's model, combos, D334 and its Aerial Dodge", 0, 1)
-- formroot: Valor and Master play their own motion data (root tracks, turn and finisher windows, D334's walk) instead of base Sora's
CreateConVar("kh2sora_feature_formroot", "1", FCVAR_REPLICATED, "1 = the Drive forms (Valor, Master; Wisdom and Final always do) move, turn and hit walls by their own KH2 data, the drive-in hits; 0 = with base Sora's, as before", 0, 1)
CreateConVar("kh2sora_feature_aerialdodge", "1", FCVAR_REPLICATED, "1 = base Sora's Aerial Dodge (KH2 growth: Master Form level - 1; jump again in mid-air)", 0, 1)
-- limit task 9: KH2 FM's Limit Form (needs kh2sora_feature_drive 1; 0 = main: no row in the picker, no MP pool of its own)
CreateConVar("kh2sora_feature_ledge", "1", FCVAR_REPLICATED, "1 = KH2 ledge grab: falling past an edge Sora catches it; stick up climbs, jump lets go", 0, 1)
CreateConVar("kh2sora_feature_limit", "1", FCVAR_REPLICATED, "1 = KH2 Limit Form (needs kh2sora_feature_drive 1): Sonic Blade, Ars Arcanum, Strike Raid, Ragnarok on MP, its Guard and Dodge Roll", 0, 1)
CreateConVar("kh2sora_limit_level", "7", FCVAR_REPLICATED, "Limit Form level 1..7 (KH2 form LV: form gauge bars, Dodge Roll; the GMODHearts menu slider sets it)", 1, 7)
CreateConVar("kh2sora_master_level", "7", FCVAR_REPLICATED, "Master Form level 1..7 (KH2 form LV: form gauge bars, Aerial Dodge; the GMODHearts menu slider sets it)", 1, 7)
CreateConVar("kh2sora_master_keyblade", "10", FCVAR_REPLICATED, "Keyblade set code in Master's form slot (KH2 W_EX010_<code>; never 00; the GMODHearts menu picks it)")
-- anti task 5: Drive Forms stage 6 (Anti Form, needs kh2sora_feature_drive 1; no other ConVar: project decision); 0 = main
CreateConVar("kh2sora_feature_anti", "1", FCVAR_REPLICATED, "1 = KH2 Anti Form (Drive Forms stage 6; needs kh2sora_feature_drive 1): KH2's form roll on every Drive, Anti's body, hits and rules", 0, 1)
-- Anti Form in the Drive list (decided, 2026-12-26; ours, D-AF-17): the host's switch lets it, each player's own setting asks for it
CreateConVar("kh2sora_feature_antipick", "1", FCVAR_REPLICATED, "1 = players may put Anti Form into their own Drive list (kh2sora_anti_pick 1; needs kh2sora_feature_anti 1): 3 bars, Revert at any time. 0 = it only comes by surprise, as in KH2", 0, 1)
if CLIENT then
	CreateClientConVar("kh2sora_anti_pick", "0", true, true, "1 = Anti Form stands last in your Drive list, for 3 bars; 0 = as in KH2: it only comes by surprise", 0, 1)
end
-- final task 7: Final Form and Glide (our notes); 0 = no row, no glide, exactly as before
CreateConVar("kh2sora_feature_final", "1", FCVAR_REPLICATED, "1 = KH2 Final Form (Drive Forms stage 5) and the Glide (in Final, and on base Sora from Final level 3); both need kh2sora_feature_drive 1. A glide is fast: Final level 7 = 756 units/s, sinks at most 24 units/s, never climbs", 0, 1)
CreateConVar("kh2sora_final_level", "7", FCVAR_REPLICATED, "Final Form level 1..7 (KH2 form LV: form gauge bars, Glide: 378 units/s at 1, 756 at 7; the GMODHearts menu slider sets it)", 1, 7)
CreateConVar("kh2sora_final_keyblade", "30", FCVAR_REPLICATED, "Keyblade set code in Final's form slot (KH2 W_EX010_<code>; never 00; the GMODHearts menu picks it)")
-- keyblades task 7 (kh2sora/sh_keyblade.lua, core/keyblades.lua): each Sora's own Keyblade; 0 = main (the Kingdom Key)
CreateConVar("kh2sora_feature_keyblades", "1", FCVAR_REPLICATED, "1 = each Sora holds his own KH2 Keyblade (GMODHearts menu / kh2sora_keyblade_pick): model, reach, trail, sounds, Strength and built-in ability", 0, 1)
CreateConVar("kh2sora_keyblade", "00", FCVAR_REPLICATED, "Keyblade set code new Soras start with (KH2 W_EX010_<code>; host / admin: kh2sora_set_keyblade)")
CreateConVar("kh2sora_keyblade_lock", "0", FCVAR_REPLICATED, "1 = every Sora holds the server's kh2sora_keyblade (host / admin: kh2sora_set_keyblade_lock)", 0, 1)
if CLIENT then
	CreateClientConVar("kh2sora_my_keyblade", "", true, true, "your Keyblade set code, sent when you become Sora (empty = the server's)")
end
-- release plan Task 1 (project decision): the server stops sending the KH2-built gen tables; each client reads its own
-- build (core/genload.lua, sh_gen.lua). Default 1 since the dedicated server test (docs/DEDI_LIVE.md). Read at map start
-- (the AddCSLuaFile list). Not ARCHIVED any more: older versions were, and GMod kept their 0 in cfg/server.vdf.
-- sv_ownbuild.lua puts the value right before anything is sent: always 1, unless the git-ignored dev marker file
-- kh2sora_dev_sendtables.txt lies in the addon folder (tests only). A "+kh2sora_feature_ownbuild .." on the command line
-- does NOT work (measured: "Unknown command", it runs before Lua makes the ConVar).
CreateConVar("kh2sora_feature_ownbuild", "1", FCVAR_REPLICATED, "1 = each player uses the gen tables of his OWN build, the server sends none (a player with no or another build gets no client prediction for that table). 0 is ignored (developers' test trees only)", 0, 1)
KH2Sora.DevSendTables = nil -- set by sv_ownbuild.lua, true only with the dev marker
if SERVER then include("kh2sora/sv_ownbuild.lua") end
-- release plan Task 2 (project decision): Sora players drawn as a stock model on a PC without the build (cl_standin.lua)
CreateConVar("kh2sora_feature_standin", "1", FCVAR_REPLICATED, "1 = players whose own PC lacks the GMODHearts build see Sora players as a stock model instead of ERROR models", 0, 1)
if CLIENT then
	CreateClientConVar("kh2sora_standin_model", "models/player/kleiner.mdl", true, false, "model for Sora players when this PC has no GMODHearts build")
end
CreateConVar("kh2sora_drive_max", "9", FCVAR_REPLICATED, "Drive gauge size in bars 3..9 (KH2: 3 at a new game, 9 at most; the GMODHearts menu slider sets it)", 3, 9)
CreateConVar("kh2sora_drive_always", "0", FCVAR_REPLICATED, "1 = every Sora's Drive gauge is always full (the form gauge still runs out; the GMODHearts menu sets it, host / admin)", 0, 1)
-- magic plan: KH2 magic stage 1 (0 = exactly main). Tasks 8 / 9 (the server's spells, the L1 shortcuts) read the
-- first two; kh2sora_mp_max is shared with the Limit Form (sv_mp.lua)
CreateConVar("kh2sora_feature_magic", "1", FCVAR_REPLICATED, "1 = KH2 magic stage 1: Fire / Blizzard / Thunder / Cure from the L1 shortcuts, MP and MP Charge", 0, 1)
CreateConVar("kh2sora_magic_level", "3", FCVAR_REPLICATED, "Spell level for every spell: 1 = Fire / Blizzard / Thunder / Cure, 2 = -ra, 3 = -ga (the GMODHearts menu slider sets it)", 1, 3)
CreateConVar("kh2sora_curaga_full", "1", FCVAR_REPLICATED, "1 = Curaga (kh2sora_magic_level 3) fills the health up. 0 = KH2's own amounts: friends then get half of the caster's (all levels of Cure)", 0, 1)
CreateConVar("kh2sora_feature_curefriends", "1", FCVAR_REPLICATED, "1 = Cure, Cura and Curaga heal friends near the caster too, as in KH2 (needs kh2sora_feature_magic 1)", 0, 1)
if CLIENT then -- magic task 7: this player's L1 shortcuts (the server reads them as user info: core/magic.lua Magic.shortcuts)
	CreateClientConVar("kh2sora_magic_shortcuts", "fire,blizzard,thunder,cure", true, true, "The four spell shortcuts: fire, blizzard, thunder, cure or none, separated by commas")
end
-- magic 2 (0 = exactly stage 1)
CreateConVar("kh2sora_feature_magic2", "1", FCVAR_REPLICATED, "1 = Magnet and Reflect too (needs kh2sora_feature_magic 1)", 0, 1)
CreateConVar("kh2sora_feature_reflectrepel", "1", FCVAR_REPLICATED, "1 = (with kh2sora_feature_magic2 1) a melee attacker that hits Reflect's barrier is thrown back as by a Guard, as in KH2", 0, 1)
CreateConVar("kh2sora_feature_formmagic", "1", FCVAR_REPLICATED, "1 = Wisdom, Master and Final Form cast spells, each its own way (needs kh2sora_feature_magic 1 and kh2sora_feature_drive 1). 0 = no spells in a form", 0, 1)
CreateConVar("kh2sora_feature_mpabil", "1", FCVAR_REPLICATED, "1 = KH2's magic support abilities: MP Rage, MP Haste / Hastera / Hastega, Leaf Bracer, Berserk Charge, Fire / Blizzard / Thunder Boost (kh2sora_ability_*)", 0, 1)
CreateConVar("kh2sora_ability_mprage", "1", FCVAR_REPLICATED, "N = copies of MP Rage equipped: a hit he takes gives MP (KH2 item 412; needs kh2sora_feature_mpabil 1; the ability menu replaces this)", 0, 3)
CreateConVar("kh2sora_ability_mphaste", "1", FCVAR_REPLICATED, "N = copies of MP Haste equipped: MP Charge 25 % faster each (KH2 item 413; needs kh2sora_feature_mpabil 1; the ability menu replaces this)", 0, 3)
CreateConVar("kh2sora_ability_mphastera", "1", FCVAR_REPLICATED, "N = copies of MP Hastera equipped: MP Charge 50 % faster each (KH2 item 421; needs kh2sora_feature_mpabil 1; the ability menu replaces this)", 0, 3)
CreateConVar("kh2sora_ability_mphastega", "1", FCVAR_REPLICATED, "N = copies of MP Hastega equipped: MP Charge 75 % faster each (KH2 item 422; needs kh2sora_feature_mpabil 1; the ability menu replaces this)", 0, 3)
CreateConVar("kh2sora_ability_leafbracer", "1", FCVAR_REPLICATED, "1 = Leaf Bracer equipped: no harm for 60 GFR from Cure on (KH2 item 402; needs kh2sora_feature_mpabil 1; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_berserkcharge", "0", FCVAR_REPLICATED, "1 = Berserk Charge equipped: Str + 2 and no finishers while MP Charge runs (KH2 item 395; needs kh2sora_feature_mpabil 1; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_fireboost", "1", FCVAR_REPLICATED, "N = copies of Fire Boost equipped: fire attacks + 20 % each (KH2 item 408; needs kh2sora_feature_mpabil 1; the ability menu replaces this)", 0, 3)
CreateConVar("kh2sora_ability_blizzardboost", "1", FCVAR_REPLICATED, "N = copies of Blizzard Boost equipped: blizzard attacks + 20 % each (KH2 item 409; needs kh2sora_feature_mpabil 1; the ability menu replaces this)", 0, 3)
CreateConVar("kh2sora_ability_thunderboost", "1", FCVAR_REPLICATED, "N = copies of Thunder Boost equipped: thunder attacks + 20 % each (KH2 item 410; needs kh2sora_feature_mpabil 1; the ability menu replaces this)", 0, 3)
CreateConVar("kh2sora_mp_max", "300", FCVAR_REPLICATED, "Sora's max MP, 10..999 (KH2: 100 at a new game; the GMODHearts menu slider sets it)", 10, 999)
-- HUD plan H1 task 1: KH2's field HUD from the HUD bake (cl_hud.lua; gen/hud.lua + materials/kh2sora/hud from Convert-Sora).
-- Default 0 = exactly main (GMod's HUD, stage 1's Drive gauge piece); no bake = the same + one "HUD fallback" line
CreateConVar("kh2sora_feature_hud", "1", FCVAR_REPLICATED, "1 = KH2's field HUD (HP gauge, Drive gauge, command menu, enemy bar, ability screen) from the HUD bake; GMod's health / ammo / crosshair hidden while it draws", 0, 1)
CreateConVar("kh2sora_hp_max", "100", FCVAR_REPLICATED, "Every Sora's full health, 10..999 (100 = KH2's new game, 20 HP at kh2sora_hp_scale 5; in a boss fight a percentage of his KH2 HP there, 100 / 120; the GMODHearts menu slider sets it, host / admin)", 10, 999)
CreateConVar("kh2sora_ap_max", "68", FCVAR_REPLICATED, "Ability AP max for every Sora (68 = KH2's level 99 without AP Boosts: 2, DATA plrp, + 66, DATA lvup; the GMODHearts menu slider sets it, host / admin)", 0, 999)
CreateConVar("kh2sora_debug_hud", "0", FCVAR_REPLICATED, "1 = log the KH2 HUD's state changes (kh2sora: HUD ..., CMENU ..., EHUD ..., ABIL ...)", 0, 1)
-- items plan: KH2's items (sh_items.lua, sv_items.lua, cl_items.lua); 0 = exactly main
CreateConVar("kh2sora_feature_items", "1", FCVAR_REPLICATED, "1 = KH2 items: fill item slots, use them from the command menu (refill on respawn)", 0, 1)
CreateConVar("kh2sora_item_uses", "1", FCVAR_REPLICATED, "How often a filled item slot can be used in one life, 1..9 (the GMODHearts menu slider sets it; counts from the next respawn)", 1, 9)
CreateConVar("kh2sora_ability_itemboost", "1", FCVAR_REPLICATED, "N = copies of Item Boost equipped (KH2 item 411: healing items + 50% each; the ability menu replaces this)", 0, 3)
CreateConVar("kh2sora_debug_items", "0", FCVAR_REPLICATED, "1 = log every item use, heal and refusal (kh2sora: ITEM ...)", 0, 1)
-- music plan task 4: KH2's field / battle music (cl_music.lua). Needs this AND the player's own kh2sora_music: a new player hears a boss's song in a
-- boss fight and nothing else (decided, 2026-12-23), as recordings and streams with this music can be claimed.
-- GMod saves every archived ConVar when it closes, also one nobody touched (cfg/client.vdf), and what is saved goes before the default here: who has played
-- a version up to 1.2.0 (0 or 1, default 0) keeps his 0 or 1. -1, not 2: a server that still runs one of those makes it 0 (off), not 1 (everywhere)
CreateConVar("kh2sora_feature_music", "1", FCVAR_REPLICATED, "1 = Sora players can hear KH2's field and battle music from their own build (each player's own setting: kh2sora_music)", 0, 1)
if CLIENT then
	CreateClientConVar("kh2sora_music", "-1", true, false, "KH2's music while you are Sora: -1 = only a boss's song in his fight, 1 = always, 0 = off (videos and streams with it can be claimed)", -1, 1)
	CreateClientConVar("kh2sora_town_music", "1", true, false, "1 = the Twilight Town map plays its own music while you are Sora, also with kh2sora_music -1 (videos and streams with it can be claimed)", 0, 1)
	CreateClientConVar("kh2sora_music_volume", "1", true, false, "KH2 music volume 0..1 (1 = KH2's own level)", 0, 1)
	-- user info: the server measures it for him (sh_move.lua musicStep)
	CreateClientConVar("kh2sora_music_range", "12", true, true, "KH2 music: how near an enemy must be for the battle music, 3..50 metres (12 = KH2's 1200 cm)", 3, 50)
	CreateClientConVar("kh2sora_music_set", "", true, false, "KH2 music: the world (tt, hb ...; empty = the first one in your build)")
	CreateClientConVar("kh2sora_music_field", "", true, false, "KH2 music: your own field song (052, 152 ...; empty = the world's)")
	CreateClientConVar("kh2sora_enemy_effects", "24", true, false, "Effects of how many Heartless and Nobodies are drawn at once, the nearest first (this client only)", 0, 60)
	CreateClientConVar("kh2sora_music_battle", "", true, false, "KH2 music: your own battle song (053, 153 ...; empty = the world's)")
end

-- Twilight Town (plan 2026-12-24, sv_town.lua): only on the map gm_twilight_town does it do anything
CreateConVar("kh2sora_feature_feet", "1", FCVAR_REPLICATED, "1 = Sora stands on slopes and stairs with bent knees (each player's own kh2sora_feet; a picture only), 0 = nobody", 0, 1)
CreateConVar("kh2sora_feature_board", "1", FCVAR_REPLICATED, "1 = players can ride KH2's skateboard", 0, 1)
CreateConVar("kh2sora_feature_gestures", "1", FCVAR_REPLICATED, "1 = players can use KH2's gestures (wave, sit down ..)", 0, 1)
CreateConVar("kh2sora_feature_trinity", "1", FCVAR_REPLICATED, "1 = Trinity Limit, for Sora alone: the command menu's second page (D-pad Left), Limit; all MP, only in battle, not in duels or Drive Forms", 0, 1)
CreateConVar("kh2sora_ability_trinitylimit", "1", FCVAR_REPLICATED, "1 = Trinity Limit equipped (KH2 item 198; needs kh2sora_feature_trinity 1; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_ability_combinationboost", "1", FCVAR_REPLICATED, "1 = Combination Boost equipped: Trinity Limit's gauge lasts longer, a second Break (KH2 item 400; the ability menu replaces this)", 0, 1)
CreateConVar("kh2sora_feature_town", "1", FCVAR_REPLICATED, "1 = on the map gm_twilight_town KH2's Twilight Town stands, made on each PC from the player's own KH2; other maps do not change", 0, 1)
CreateConVar("kh2sora_feature_townareas", "1", FCVAR_REPLICATED, "1 = the other areas of Twilight Town stand too, on the map gm_twilight_town, with KH2's fade between them; 0 = only the Sandlot", 0, 1)
CreateConVar("kh2sora_town_day", "0", FCVAR_REPLICATED, "On the map gm_twilight_town: 0 = the Sandlot on a normal day, 1 = on the day of the Struggle, with the stage (the GMODHearts settings set it, host / admin)", 0, 1)

-- plan 2 Task 7: Organization XIII bosses, the shared base (sv_boss.lua, entities/kh2sora_boss.lua; spec
-- our notes). 0 = nothing of it runs (one "BOSS off" line), no spawn-menu list
CreateConVar("kh2sora_feature_bosses", "1", FCVAR_REPLICATED, "1 = Organization XIII bosses: spawn one from the GMODHearts spawn-menu page and fight him in a ring (one fight per server)", 0, 1)
CreateConVar("kh2sora_feature_axel", "1", FCVAR_REPLICATED, "1 = Data Axel can be called too (needs kh2sora_feature_bosses 1 and a build with him); 0 = nobody can call him", 0, 1)
CreateConVar("kh2sora_feature_sephiroth", "1", FCVAR_REPLICATED, "1 = Sephiroth can be called too (needs kh2sora_feature_bosses 1 and a build with him); 0 = nobody can call him", 0, 1)
CreateConVar("kh2sora_feature_saix", "1", FCVAR_REPLICATED, "1 = Data Saix can be called too (needs kh2sora_feature_bosses 1 and a build with him); 0 = nobody can call him", 0, 1)
CreateConVar("kh2sora_feature_xaldin", "1", FCVAR_REPLICATED, "1 = Data Xaldin can be called too (needs kh2sora_feature_bosses 1 and a build with him); 0 = nobody can call him", 0, 1)
CreateConVar("kh2sora_feature_xigbar", "1", FCVAR_REPLICATED, "1 = Data Xigbar can be called too (needs kh2sora_feature_bosses 1 and a build with him); 0 = nobody can call him", 0, 1)
CreateConVar("kh2sora_feature_larxene", "1", FCVAR_REPLICATED, "1 = Data Larxene can be called too (needs kh2sora_feature_bosses 1 and a build with her); 0 = nobody can call her", 0, 1)
CreateConVar("kh2sora_boss_scenes", "1", FCVAR_REPLICATED, "1 = the bosses whose Kingdom Hearts II event files are in the build arrive before the fight and leave after it as there (any button ends either scene), 0 = the fight begins and ends at once", 0, 1)
CreateConVar("kh2sora_boss_visit", "0", FCVAR_REPLICATED, "1 = in a fight with two or more fighters Sephiroth visits whoever stays more than 12 m away from him for 10 s (ours, not KH2); 0 = as KH2", 0, 1)
CreateConVar("kh2sora_boss_admins", "-1", FCVAR_REPLICATED, "Who can call a boss: -1 = everyone, but on a dedicated server only admins; 0 = everyone; 1 = only admins (the GMODHearts settings set it, host / admin)", -1, 1)
CreateConVar("kh2sora_boss_difficulty", "1", FCVAR_REPLICATED, "KH2's difficulty for every boss: 0 = Beginner, 1 = Standard, 2 = Proud, 3 = Critical; a change counts from the next fight on (not for Heartless and Nobodies: kh2sora_enemy_difficulty)", 0, 3)
CreateConVar("kh2sora_boss_level", "49", FCVAR_REPLICATED, "DEVELOPER (the story fight comes in a later update): level of a Story boss, 1..99 (49 = Roxas' own world level in KH2; Data bosses stay 99)", 1, 99)
CreateConVar("kh2sora_sora_level_data", "99", FCVAR_REPLICATED, "Sora's KH2 level in DATA boss fights, 1..99 (default 99; a lower one has less health and Defense; his own hits on a Data boss hardly change)", 1, 99)
CreateConVar("kh2sora_power_boosts", "0", FCVAR_REPLICATED, "Power Boosts Sora has used, 0..100: +1 Strength each in every boss fight (KH2's item, 100 at the most; 0 = a Sora without items)", 0, 100)
CreateConVar("kh2sora_sora_level", "50", FCVAR_REPLICATED, "DEVELOPER (the story fight comes in a later update): Sora's KH2 level in Story boss fights, 1..99: KH2's own Strength / Defense / max HP for that level from the build (50 is a guess matched to Story Roxas)", 1, 99)
CreateConVar("kh2sora_boss_ring", "500", FCVAR_REPLICATED, "Boss ring radius in GMod units, 200..3000 (500 = KH2's own room: the 12.7 m circle of his stained glass platform)", 200, 3000)
CreateConVar("kh2sora_boss_max", "8", FCVAR_REPLICATED, "Most fighters in one boss ring, 1..8 (the caller and the Sora / Roxas players nearest the boss when the ring forms)", 1, 8)
CreateConVar("kh2sora_fast_code_server", "1", FCVAR_REPLICATED, "1 = more room for LuaJIT's compiled code on the server (sh_fastcode.lua): boss fights cost it less; counts for all the server's addons. 0 = as LuaJIT has it", 0, 1)
-- Heartless and Nobodies (sv_mob.lua, entities/kh2sora_mob.lua; our notes). 0 = nothing of them runs
CreateConVar("kh2sora_feature_enemies", "1", FCVAR_REPLICATED, "1 = Heartless and Nobodies can be called (needs a build with them); 0 = nobody can call them", 0, 1)
CreateConVar("kh2sora_enemy_level", "1", FCVAR_REPLICATED, "KH2 level of the Heartless and Nobodies that come from now on, 1..99", 1, 99)
CreateConVar("kh2sora_enemy_difficulty", "1", FCVAR_REPLICATED, "KH2's difficulty for Heartless and Nobodies: 0 = Beginner, 1 = Standard, 2 = Proud, 3 = Critical (not for bosses)", 0, 3)
CreateConVar("kh2sora_enemy_limit", "50", FCVAR_REPLICATED, "How many of them at once, in KH2's costs (a Shadow 8, a Dusk 13; 50 = KH2's room; never more than 60 heads)", 1, 500)
CreateConVar("kh2sora_enemy_admins", "-1", FCVAR_REPLICATED, "Who can call them: -1 = everyone, but on a dedicated server only admins; 0 = everyone; 1 = only admins", -1, 1)
CreateConVar("kh2sora_town_enemies", "0", FCVAR_REPLICATED, "1 = KH2's own groups of them stand in Twilight Town (needs kh2sora_feature_enemies 1)", 0, 1)
CreateConVar("kh2sora_debug_boss", "0", FCVAR_REPLICATED, "1 = log the boss fight in detail (kh2sora: BOSS ..., BDX say ...)", 0, 1)

if SERVER then
	AddCSLuaFile("kh2sora/sh_log.lua")
	AddCSLuaFile("kh2sora/core/board.lua")
	AddCSLuaFile("kh2sora/sh_board.lua")
	AddCSLuaFile("kh2sora/core/gesture.lua")
	AddCSLuaFile("kh2sora/sh_gesture.lua")
	AddCSLuaFile("kh2sora/core/trinity.lua") -- Trinity Limit: its rules, its move state (loco.lua includes it on clients too)
	AddCSLuaFile("kh2sora/core/trinmove.lua")
	AddCSLuaFile("kh2sora/core/tringauge.lua")
	AddCSLuaFile("kh2sora/sh_trinity.lua")
	AddCSLuaFile("kh2sora/cl_trinity.lua")
	AddCSLuaFile("kh2sora/cl_board.lua")
	AddCSLuaFile("kh2sora/core/genload.lua") -- release task 1: every gen table is read through it
	AddCSLuaFile("kh2sora/sh_fastcode.lua")
	AddCSLuaFile("kh2sora/core/fastcode.lua")
	AddCSLuaFile("kh2sora/core/fastroom.lua")
	AddCSLuaFile("kh2sora/sh_gen.lua")
	AddCSLuaFile("kh2sora/core/mapask.lua") -- "the map" for our own traces
	AddCSLuaFile("kh2sora/sh_mapask.lua")
	AddCSLuaFile("kh2sora/core/standin.lua") -- release task 2: the stand-in model (cl_standin.lua)
	AddCSLuaFile("kh2sora/cl_standin.lua")
	-- plan 3 Task 3: drawing a boss (cl_boss.lua: entities/kh2sora_boss.lua's Draw) and its pure cores
	AddCSLuaFile("kh2sora/core/actorclock.lua")
	AddCSLuaFile("kh2sora/core/bossdraw.lua")
	AddCSLuaFile("kh2sora/core/bossclock.lua")
	AddCSLuaFile("kh2sora/core/bossintro.lua") -- D-BOSS-32: the fight's intro camera (cl_boss.lua)
	AddCSLuaFile("kh2sora/core/bossending.lua") -- D-BOSS-604: a boss's arrival and farewell (cl_boss.lua, sh_anim.lua)
	AddCSLuaFile("kh2sora/core/evcam.lua") -- bossodd work: a boss's own camera motions (cl_boss.lua)
	AddCSLuaFile("kh2sora/core/whitefade.lua") -- D-BOSS-73: the white over a player's own screen (cl_white.lua)
	AddCSLuaFile("kh2sora/cl_white.lua")
	AddCSLuaFile("kh2sora/cl_bonemover.lua") -- GMod's left-over bone objects
	AddCSLuaFile("kh2sora/cl_boss.lua")
	AddCSLuaFile("kh2sora/core/evtrail.lua") -- D-BOSS-162: the trail at the end of a start scene (cl_bosstrail.lua)
	AddCSLuaFile("kh2sora/cl_bosstrail.lua")
	AddCSLuaFile("kh2sora/core/netend.lua") -- how every net message ends and goes
	AddCSLuaFile("kh2sora/core/bossfxnet.lua") -- plan 5 Task 4 (entities/kh2sora_boss.lua sends it too)
	AddCSLuaFile("kh2sora/core/bossfxplay.lua") -- plan 5 Task 5: a boss's effects (cl_bossfx.lua)
	AddCSLuaFile("kh2sora/core/bossribbon.lua")
	AddCSLuaFile("kh2sora/core/bossfxload.lua")
	AddCSLuaFile("kh2sora/cl_bossfx.lua")
	AddCSLuaFile("kh2sora/sh_gcstep.lua")
	AddCSLuaFile("kh2sora/core/gcstep.lua")
	AddCSLuaFile("kh2sora/sh_bosswarm.lua")
	AddCSLuaFile("kh2sora/core/bosswarm.lua")
	AddCSLuaFile("kh2sora/core/bosssnd.lua") -- plan 5 Task 7: a boss's sounds (cl_bosssnd.lua)
	AddCSLuaFile("kh2sora/core/ring.lua")
	AddCSLuaFile("kh2sora/core/ringedge.lua")
	AddCSLuaFile("kh2sora/cl_bosssnd.lua")
	AddCSLuaFile("kh2sora/cl_bossdim.lua") -- Data Axel plan Task 19
	AddCSLuaFile("kh2sora/core/bossmood.lua") -- Sephiroth plan Task 19: the feeling extras
	AddCSLuaFile("kh2sora/cl_bossmood.lua")
	AddCSLuaFile("kh2sora/core/bosscmd.lua") -- plan 3 Task 5: a boss's reaction commands, menu override, HP bar (cl_bosshud.lua)
	AddCSLuaFile("kh2sora/cl_bosshud.lua")
	AddCSLuaFile("kh2sora/cl_bosswarn.lua") -- Sephiroth plan Task 14
	AddCSLuaFile("kh2sora/core/bossfinish.lua") -- plan 3 Task 6: finish A (cl_boss.lua)
	AddCSLuaFile("kh2sora/core/bossfade.lua") -- org4 X: Xaldin's lances (cl_boss_xaldin.lua)
	AddCSLuaFile("kh2sora/core/xaldin.lua")
	AddCSLuaFile("kh2sora/core/bossown.lua") -- four members plan: the bosses with files of their own
	AddCSLuaFile("kh2sora/core/boss_saix.lua")
	AddCSLuaFile("kh2sora/cl_boss_saix.lua")
	AddCSLuaFile("kh2sora/core/boss_xaldin.lua")
	AddCSLuaFile("kh2sora/cl_boss_xaldin.lua")
	AddCSLuaFile("kh2sora/core/boss_xigbar.lua")
	AddCSLuaFile("kh2sora/core/xigbar_link.lua")
	AddCSLuaFile("kh2sora/core/xigbar_view.lua")
	AddCSLuaFile("kh2sora/cl_boss_xigbar.lua")
	AddCSLuaFile("kh2sora/core/boss_larxene.lua")
	AddCSLuaFile("kh2sora/cl_boss_larxene.lua")
	AddCSLuaFile("kh2sora/core/bossgen.lua") -- plan 3 Task 6: his song (BossGen.SONGS, cl_boss.lua / cl_music.lua)
	AddCSLuaFile("kh2sora/core/pull.lua") -- the pull of Sephiroth's pillars (sh_move.lua)
	AddCSLuaFile("kh2sora/core/nobuild.lua") -- a player is told when his own build is missing or different
	AddCSLuaFile("kh2sora/cl_buildtell.lua")
	AddCSLuaFile("kh2sora/core/drawhook.lua") -- other addons' hooks on the drawing of a player (cl_parts, cl_drawhook)
	AddCSLuaFile("kh2sora/cl_drawhook.lua")
	AddCSLuaFile("kh2sora/sh_player_class.lua")
	AddCSLuaFile("kh2sora/sh_anim.lua")
	AddCSLuaFile("kh2sora/core/costumeglow.lua") -- Space Paranoids' glowing lines
	AddCSLuaFile("kh2sora/cl_costumeglow.lua")
	AddCSLuaFile("kh2sora/cl_kbdress.lua") -- a costume's Keyblade colours
	AddCSLuaFile("kh2sora/cl_parts.lua")
	AddCSLuaFile("kh2sora/core/bodyshadow.lua") -- D-FX-60: whose shadow GMod lays on the map
	AddCSLuaFile("kh2sora/cl_bodyshadow.lua")
	AddCSLuaFile("kh2sora/cl_swim.lua")
	AddCSLuaFile("kh2sora/core/feet.lua")
	AddCSLuaFile("kh2sora/cl_feet.lua")
	AddCSLuaFile("kh2sora/core/swim.lua")
	AddCSLuaFile("kh2sora/cl_live.lua")
	AddCSLuaFile("kh2sora/cl_pad.lua")
	AddCSLuaFile("kh2sora/core/soradown.lua") -- D-BOSS-80: Sora beaten by a boss
	AddCSLuaFile("kh2sora/sh_soradown.lua")
	AddCSLuaFile("kh2sora/sh_respawn.lua")
	AddCSLuaFile("kh2sora/cl_soradown.lua")
	AddCSLuaFile("kh2sora/core/floating.lua") -- D-BOSS-89: he floats where he died
	AddCSLuaFile("kh2sora/cl_float.lua")
	AddCSLuaFile("kh2sora/core/follow.lua") -- D-BOSS-689: beaten, he watches his friends fight on
	AddCSLuaFile("kh2sora/cl_follow.lua")
	AddCSLuaFile("kh2sora/sh_move.lua")
	AddCSLuaFile("kh2sora/sh_engmove.lua") -- (sh_move.lua includes it)
	AddCSLuaFile("kh2sora/core/engmove.lua")
	AddCSLuaFile("kh2sora/sh_ladders.lua")
	AddCSLuaFile("kh2sora/core/abil.lua") -- aircombo1 task 1
	AddCSLuaFile("kh2sora/core/enginepad.lua") -- cl_pad.lua: the pad without our module
	AddCSLuaFile("kh2sora/core/padgate.lua") -- HUD H4: cl_pad / cl_live read it
	AddCSLuaFile("kh2sora/core/abilmenu.lua") -- HUD H4: the ability screen's rules
	AddCSLuaFile("kh2sora/core/drive.lua") -- drive task 4
	AddCSLuaFile("kh2sora/core/setmenu.lua") -- the settings screen
	AddCSLuaFile("kh2sora/core/bosspage.lua") -- calling a boss: the settings' page and the spawn menu's buttons
	AddCSLuaFile("kh2sora/core/bossspawn.lua") -- (its words)
	AddCSLuaFile("kh2sora/cl_setmenu.lua")
	AddCSLuaFile("kh2sora/core/welcome.lua") -- the three cards for new players
	AddCSLuaFile("kh2sora/cl_welcome.lua")
	AddCSLuaFile("kh2sora/core/hostset.lua") -- the page's host switches (cl_menu.lua)
	AddCSLuaFile("kh2sora/core/forms.lua") -- drive task 5
	AddCSLuaFile("kh2sora/core/orbs.lua") -- drive task 8 (entities/kh2sora_driveorb.lua includes it on clients)
	AddCSLuaFile("kh2sora/sh_abil.lua")
	AddCSLuaFile("kh2sora/core/keyblades.lua") -- keyblades task 7 (sh_keyblade / cl_parts / cl_fx / cl_sound / cl_menu include it)
	AddCSLuaFile("kh2sora/sh_keyblade.lua")
	AddCSLuaFile("kh2sora/sh_debug.lua")
	AddCSLuaFile("kh2sora/cl_input.lua")
	AddCSLuaFile("kh2sora/cl_framelog.lua")
	AddCSLuaFile("kh2sora/sh_target.lua") -- phase 3 task 8
	AddCSLuaFile("kh2sora/sh_duel.lua") -- duel plan task 2
	-- pure cores the client includes
	AddCSLuaFile("kh2sora/core/clock.lua")
	AddCSLuaFile("kh2sora/core/units.lua")
	AddCSLuaFile("kh2sora/core/params.lua")
	AddCSLuaFile("kh2sora/core/stick.lua")
	AddCSLuaFile("kh2sora/core/buttons.lua")
	AddCSLuaFile("kh2sora/core/presshold.lua") -- cl_input / sh_move include it
	AddCSLuaFile("kh2sora/core/loco.lua")
	AddCSLuaFile("kh2sora/core/loco_pack.lua")
	AddCSLuaFile("kh2sora/core/netvars.lua") -- phase 3 task 8 (sh_player_class)
	AddCSLuaFile("kh2sora/core/attack.lua") -- loco.lua includes attack.lua and combo.lua (phase 3 task 4)
	AddCSLuaFile("kh2sora/core/combo.lua")
	AddCSLuaFile("kh2sora/core/blade.lua") -- phase 3 task 5
	AddCSLuaFile("kh2sora/core/wallhit.lua") -- fx plan task 6 (sh_move.lua; final review fix: was never sent)
	AddCSLuaFile("kh2sora/core/target.lua") -- phase 3 task 7 (the lock camera / marker include it)
	AddCSLuaFile("kh2sora/core/actor.lua") -- who is an actor, a boss too (sh_move / sh_target / the cameras include it)
	AddCSLuaFile("kh2sora/core/mobrows.lua") -- Heartless and Nobodies: what each kind is (core/actor.lua)
	AddCSLuaFile("kh2sora/core/mobgen.lua")
	AddCSLuaFile("kh2sora/core/difficulty.lua")
	AddCSLuaFile("kh2sora/core/mobview.lua")
	AddCSLuaFile("kh2sora/core/mobpage.lua")
	AddCSLuaFile("kh2sora/core/mobcap.lua") -- (mobpage and the settings screen include it)
	AddCSLuaFile("kh2sora/core/mobrc.lua")
	AddCSLuaFile("kh2sora/core/mobtown.lua")
	AddCSLuaFile("kh2sora/core/mobstat.lua")
	AddCSLuaFile("kh2sora/cl_mob.lua")
	AddCSLuaFile("kh2sora/cl_mobrc.lua")
	AddCSLuaFile("kh2sora/core/friend.lua") -- s6 (sh_target includes it)
	AddCSLuaFile("kh2sora/core/duel.lua") -- duel plan task 2 (sh_duel includes it)
	AddCSLuaFile("kh2sora/core/duelprompt.lua") -- duel plan task 4 (cl_reaction includes it)
	AddCSLuaFile("kh2sora/cl_reaction.lua") -- duel plan task 4: reaction slot (Duel! / Accept)
	AddCSLuaFile("kh2sora/core/drivemenu.lua") -- drive task 10: the Drive picker's rows (cl_drive includes it)
	AddCSLuaFile("kh2sora/cl_drive.lua") -- drive task 10: the Drive picker + gauge piece (off: kh2sora_feature_drive 0)
	AddCSLuaFile("kh2sora/core/magic.lua") -- magic task 5: the Magic command (shared mover, client list)
	AddCSLuaFile("kh2sora/core/spells.lua") -- magic task 6: the spell objects (the clients draw their own)
	AddCSLuaFile("kh2sora/core/mp.lua") -- magic task 1
	AddCSLuaFile("kh2sora/core/mpabil.lua") -- magic 2 (sh_move.lua: Berserk Charge)
	AddCSLuaFile("kh2sora/core/shortcut.lua") -- magic task 9: L1 + a face button (cl_input.lua)
	AddCSLuaFile("kh2sora/core/spelldraw.lua") -- magic task 9: which elements a spell shows (cl_magic.lua)
	AddCSLuaFile("kh2sora/cl_magic.lua") -- magic task 9: presses, shortcut list, spell drawing
	AddCSLuaFile("kh2sora/cl_limit.lua") -- limit task 10: thrown Keyblade, shots, follow-up prompt
	AddCSLuaFile("kh2sora/cl_mp.lua") -- magic task 1: the MP bar placeholder (drawn only while sv_mp.lua has a pool)
	AddCSLuaFile("kh2sora/core/limit.lua") -- limit task 7: loco.lua includes it on clients too
	AddCSLuaFile("kh2sora/core/smear.lua") -- KH2's smeared picture
	AddCSLuaFile("kh2sora/cl_smear.lua")
	AddCSLuaFile("kh2sora/core/limitdim.lua") -- the map is darker while a Limit runs
	AddCSLuaFile("kh2sora/sh_limit.lua") -- limit task 9
	AddCSLuaFile("kh2sora/core/limitshot.lua") -- limit task 8: the clients draw their own
	AddCSLuaFile("kh2sora/core/roll.lua")
	AddCSLuaFile("kh2sora/core/qrun.lua") -- wisdom task 6
	AddCSLuaFile("kh2sora/core/shots.lua") -- wisdom task 7
	AddCSLuaFile("kh2sora/core/hurt.lua")
	AddCSLuaFile("kh2sora/core/hitat.lua") -- sh_debug.lua (test tools; only its server part includes it)
	AddCSLuaFile("kh2sora/core/guard.lua") -- loco.lua includes it on clients too (guard merge 89e022d left it out: MP clients failed to load loco.lua)
	AddCSLuaFile("kh2sora/core/aerialrec.lua") -- aerial recovery plan task 2: loco.lua includes it on clients too
	AddCSLuaFile("kh2sora/core/damage.lua") -- phase 3 task 6 (server use; shared load is harmless)
	AddCSLuaFile("kh2sora/core/support.lua") -- support_a task 3 (server use; shared load is harmless)
	AddCSLuaFile("kh2sora/core/rehit.lua") -- aircombo2 task 4 (server use; shared load is harmless)
	AddCSLuaFile("kh2sora/core/react.lua")
	AddCSLuaFile("kh2sora/core/movemath.lua")
	AddCSLuaFile("kh2sora/core/shadowpull.lua") -- pushfix (sh_move includes it)
	AddCSLuaFile("kh2sora/core/hitmap.lua")
	AddCSLuaFile("kh2sora/core/animpick.lua")
	AddCSLuaFile("kh2sora/core/bstance.lua") -- s7 (animpick / sh_move include it)
	AddCSLuaFile("kh2sora/core/drawsmooth.lua") -- s7 (sh_anim / sh_move include it)
	AddCSLuaFile("kh2sora/core/draworigin.lua") -- combofix drawn-origin fix (b) (sh_anim includes it)
	AddCSLuaFile("kh2sora/core/weaponkind.lua") -- weapons task 3 (sh_weapons includes it)
	AddCSLuaFile("kh2sora/core/shouldercam.lua") -- weapons task 9 (sh_weapons / cl_camera include it)
	AddCSLuaFile("kh2sora/sh_weapons.lua") -- weapons task 3
	AddCSLuaFile("kh2sora/sh_shoulderaim.lua") -- weapons task 9: aim at the crosshair (every weapon)
	AddCSLuaFile("kh2sora/core/wephide.lua") -- s6: sh_anim re-hides the world model per weapon
	AddCSLuaFile("kh2sora/core/mat3.lua") -- weapons task 2 (gunpose / hold / wepdraw include it)
	AddCSLuaFile("kh2sora/core/gunpose.lua") -- weapons task 2 (task 7's cl_gunpose)
	AddCSLuaFile("kh2sora/core/hold.lua") -- weapons task 5 (cl_weapons includes it)
	AddCSLuaFile("kh2sora/core/wepdraw.lua") -- weapons task 6 (sh_anim / cl_weapons include it)
	AddCSLuaFile("kh2sora/cl_weapons.lua") -- weapons task 6: GMod's weapon in Sora's hand
	AddCSLuaFile("kh2sora/cl_gunpose.lua") -- weapons task 7: the gun pose (cl_weapons calls KH2Sora.GunPoseFrame)
	AddCSLuaFile("kh2sora/core/live_cmd.lua")
	AddCSLuaFile("kh2sora/core/live_policy.lua")
	AddCSLuaFile("kh2sora/core/fieldcam.lua")
	AddCSLuaFile("kh2sora/core/lockcam.lua") -- phase 3 task 11: the lock camera (cl_camera.lua)
	AddCSLuaFile("kh2sora/cl_camera.lua")
	AddCSLuaFile("kh2sora/cl_menu.lua") -- spawn-menu page (Become Sora)
	AddCSLuaFile("kh2sora/core/lockmark.lua") -- s9: when KH2's target marks come, stay and go
	AddCSLuaFile("kh2sora/cl_lockmark.lua") -- phase 3 task 11: the target marker (placeholder)
	-- GENLOAD_MAIN_BEGIN: kh2sora_feature_ownbuild 0 only (main's path): the KH2-built gen tables go to every client.
	-- With 1 nothing under kh2sora/gen is sent; each client reads its own build (sh_gen.lua). gen/fx.lua is never sent.
	if KH2Sora.DevSendTables == true and not GetConVar("kh2sora_feature_ownbuild"):GetBool() then
		-- built by tools\Convert-Sora.ps1 (KH2-derived, gitignored): KH2's animated bone scale for cl_parts
		if file.Exists("kh2sora/gen/scalekeys.lua", "LUA") then AddCSLuaFile("kh2sora/gen/scalekeys.lua") end
		-- same for the Dodge Roll root motion (sh_move.lua loads it defensively)
		if file.Exists("kh2sora/gen/rootmotion.lua", "LUA") then AddCSLuaFile("kh2sora/gen/rootmotion.lua") end
		-- the combo data (ptya / motion ranges) for the predicted attack pick (sh_move.lua: Combo.set_data)
		if file.Exists("kh2sora/gen/combat.lua", "LUA") then AddCSLuaFile("kh2sora/gen/combat.lua") end
		-- drive task 7: the form data (KH2-derived, git-ignored) sh_move.lua loads once in both realms (Combo / AnimPick /
		-- Loco), and the client-side form pieces (Task 9: scale keys, sounds, per-hand blade / trail); kbreach rows are small
		-- master task 1: gen/<key>_{combat,blade,scalekeys,sounds}.lua for every Forms.DEFS row (<key>_rootmotion: no reader)
		-- keyblades task 7: the 24 Keyblades' rows, trails and sound tables (read only with kh2sora_feature_keyblades 1)
		local genFiles = { "forms", "kbreach", "keyblades", "kbtrail", "kbsounds", "magic" } -- magic task 4: the cast motions / spells, as combat.lua (shared mover)
		for _, d in pairs(include("kh2sora/core/forms.lua").DEFS) do
			for _, part in ipairs({ "combat", "blade", "scalekeys", "sounds" }) do
				genFiles[#genFiles + 1] = d.key .. "_" .. part
			end
			if d.ownRoot then genFiles[#genFiles + 1] = d.key .. "_rootmotion" end -- limit task 9
		end
		for _, f in ipairs(genFiles) do
			local rel = "kh2sora/gen/" .. f .. ".lua"
			if file.Exists(rel, "LUA") then AddCSLuaFile(rel) end
		end
		if file.Exists("kh2sora/gen/sounds.lua", "LUA") then AddCSLuaFile("kh2sora/gen/sounds.lua") end
		-- fx plan task 5: the effects (client) and their cores. gen/fx.lua (3-4 MB) is not sent: each client draws from its own
		-- Setup build (cl_fx.lua reads it from its GAME path). fx final review I3: gen/blade.lua (~52 KB) IS sent, like
		-- gen/combat.lua: the shared mover predicts the wall rebound from the server's blade lines (sh_move.lua wallData)
		if file.Exists("kh2sora/gen/blade.lua", "LUA") then AddCSLuaFile("kh2sora/gen/blade.lua") end
	end
	-- GENLOAD_MAIN_END
	-- sound plan task 5: client playback, its cores, and the sound triggers / voice rows (KH2-derived, git-ignored)
	AddCSLuaFile("kh2sora/core/sndtrig.lua")
	AddCSLuaFile("kh2sora/core/sndvoice.lua")
	AddCSLuaFile("kh2sora/core/sndvariant.lua")
	AddCSLuaFile("kh2sora/core/sndevent.lua") -- sound plan task 6: the server events (cl_sound.lua receiver)
	AddCSLuaFile("kh2sora/core/sndcheck.lua") -- fix wave I1: the per-key clip check (cl_sound.lua)
	AddCSLuaFile("kh2sora/core/guardclang.lua") -- sndfix2: the Guard clang fallback (cl_sound.lua)
	AddCSLuaFile("kh2sora/cl_sound.lua")
	AddCSLuaFile("kh2sora/core/fxplay.lua")
	AddCSLuaFile("kh2sora/core/glide.lua") -- final task 4
	AddCSLuaFile("kh2sora/core/fxgrey.lua")
	AddCSLuaFile("kh2sora/core/fxlean.lua") -- the effects' corners: fewer for the same picture
	AddCSLuaFile("kh2sora/core/fxshare.lua") -- many copies of one effect from the same meshes
	AddCSLuaFile("kh2sora/core/fxjit.lua") -- the effects' hot loops stay compiled
	AddCSLuaFile("kh2sora/core/fxflow.lua") -- fxsmooth: the effects drawn between KH2's steps
	AddCSLuaFile("kh2sora/core/trail.lua")
	AddCSLuaFile("kh2sora/core/fxpick.lua")
	AddCSLuaFile("kh2sora/core/fxpack.lua") -- formfx: the Drive form effect packs (data_static/kh2sora/fx/*.dat) reader
	AddCSLuaFile("kh2sora/core/fxdrive.lua") -- fxhook: the Drive form effects in game, pure part (cl_fx.lua)
	AddCSLuaFile("kh2sora/core/fxready.lua") -- what is decoded ahead of a boss fight (cl_fxready.lua, cl_magic.lua)
	AddCSLuaFile("kh2sora/cl_fxready.lua")
	AddCSLuaFile("kh2sora/core/fxstore.lua") -- the effects' smoothing, kept on the player's PC (cl_fxstore.lua)
	AddCSLuaFile("kh2sora/cl_fxstore.lua")
	AddCSLuaFile("kh2sora/core/fxbind.lua") -- s9: which effects stay where they started (cl_fx.lua, cl_magic.lua)
	AddCSLuaFile("kh2sora/cl_fx.lua")
	AddCSLuaFile("kh2sora/cl_orbs.lua") -- the Drive orbs as KH2 draws them
	AddCSLuaFile("kh2sora/cl_shots.lua") -- wisdom task 9
	-- HUD plan H1: the KH2 HUD (client) and its pure cores. gen/hud.lua (~0.5 MB, KH2-derived) is NOT sent: each client
	-- draws from its own build (its materials are local too), as cl_fx.lua / cl_sound.lua read their gen files
	AddCSLuaFile("kh2sora/core/huddata.lua")
	AddCSLuaFile("kh2sora/core/hudlayout.lua")
	AddCSLuaFile("kh2sora/core/hudseq.lua")
	AddCSLuaFile("kh2sora/core/ownface.lua") -- the player's own portraits
	AddCSLuaFile("kh2sora/cl_ownface.lua")
	AddCSLuaFile("kh2sora/core/hpgauge.lua")
	AddCSLuaFile("kh2sora/core/drivegauge.lua")
	AddCSLuaFile("kh2sora/core/hudclip.lua")
	AddCSLuaFile("kh2sora/core/hudhide.lua")
	AddCSLuaFile("kh2sora/core/hudbatch.lua") -- HUD cost: polygons as meshes (cl_hud.lua includes both)
	AddCSLuaFile("kh2sora/cl_hudmesh.lua")
	AddCSLuaFile("kh2sora/cl_hud.lua")
	AddCSLuaFile("kh2sora/cl_hudcmp.lua")
	AddCSLuaFile("kh2sora/cl_fxcolor.lua")
	AddCSLuaFile("kh2sora/core/ledge.lua")
	AddCSLuaFile("kh2sora/sh_ledge.lua")
	AddCSLuaFile("kh2sora/core/sheath.lua") -- L3: the Keyblade away / out; the crown on / off
	AddCSLuaFile("kh2sora/sh_sheath.lua")
	AddCSLuaFile("kh2sora/sh_crown.lua")
	AddCSLuaFile("kh2sora/core/character.lua") -- Sora or Roxas
	AddCSLuaFile("kh2sora/core/hem.lua") -- the hem of Roxas' jacket
	AddCSLuaFile("kh2sora/sh_character.lua")
	AddCSLuaFile("kh2sora/core/costume.lua") -- what Sora wears
	AddCSLuaFile("kh2sora/sh_costume.lua")
	AddCSLuaFile("kh2sora/sh_formclothes.lua") -- Roxas's own clothes in the Drive Forms
	AddCSLuaFile("kh2sora/core/respawn.lua") -- comforts: respawn with any button, Sora remembered
	AddCSLuaFile("kh2sora/core/remember.lua")
	AddCSLuaFile("kh2sora/cl_comfort.lua")
	AddCSLuaFile("kh2sora/core/screenfx.lua") -- GMod's screen effects off while Sora
	AddCSLuaFile("kh2sora/cl_screenfx.lua")
	AddCSLuaFile("kh2sora/core/face.lua") -- the moving face (gen/face.lua stays on each PC)
	AddCSLuaFile("kh2sora/core/arena.lua") -- the glass platform of a boss fight
	AddCSLuaFile("kh2sora/cl_arena.lua")
	AddCSLuaFile("kh2sora/core/townobj.lua") -- Twilight Town: the trains, the cloths
	AddCSLuaFile("kh2sora/cl_townobj.lua")
	AddCSLuaFile("kh2sora/cl_arenashadow.lua")
	AddCSLuaFile("kh2sora/cl_arenaclean.lua")
	AddCSLuaFile("kh2sora/core/arenashadow.lua")
	AddCSLuaFile("kh2sora/cl_bossdark.lua") -- and the dark behind it on a normal map
	AddCSLuaFile("kh2sora/cl_bosswall.lua") -- the wall of fire round Data Axel's ring (gen/bosswall.lua stays on each PC)
	AddCSLuaFile("kh2sora/cl_town.lua") -- Twilight Town's picture (gen/town_<key>_pic.lua stays on each PC)
	AddCSLuaFile("kh2sora/core/townpack.lua") -- its numbers, packed (data_static/kh2sora/town stays on each PC)
	AddCSLuaFile("kh2sora/core/towncull.lua") -- and what of it cannot be on the screen
	AddCSLuaFile("kh2sora/core/townsky.lua") -- Twilight Town's sky, haze and the colours on the figures
	AddCSLuaFile("kh2sora/cl_townsky.lua")
	AddCSLuaFile("kh2sora/core/townshadow.lua") -- and the figures' shadows on its ground
	AddCSLuaFile("kh2sora/cl_townshadow.lua")
	AddCSLuaFile("kh2sora/core/townglow.lua") -- and KH2's glow of its sky and lamps
	AddCSLuaFile("kh2sora/cl_townglow.lua")
	AddCSLuaFile("kh2sora/core/townfx.lua") -- and its sun, smoke and water
	AddCSLuaFile("kh2sora/cl_townfx.lua")
	AddCSLuaFile("kh2sora/cl_townorder.lua") -- and what is drawn over what
	AddCSLuaFile("kh2sora/core/arenadata.lua") -- the glass platform's table (gen/arena.lua stays on each PC)
	-- Twilight Town (the tables of its ground and picture stay on each PC)
	AddCSLuaFile("kh2sora/core/town.lua")
	AddCSLuaFile("kh2sora/core/townpass.lua") -- a passage one walks through between two of its areas (TRIAL)
	AddCSLuaFile("kh2sora/core/townload.lua") -- many areas
	AddCSLuaFile("kh2sora/core/towntram.lua") -- the tram of Tram Common
	AddCSLuaFile("kh2sora/core/leap.lua") -- how Sora gets onto it
	AddCSLuaFile("kh2sora/sh_towntram.lua")
	AddCSLuaFile("kh2sora/cl_towntram.lua")
	AddCSLuaFile("kh2sora/cl_townload.lua")
	AddCSLuaFile("kh2sora/core/townarena.lua") -- the hidden arena of a boss fight without room
	AddCSLuaFile("kh2sora/sh_townarena.lua") -- (sh_town.lua includes it)
	AddCSLuaFile("kh2sora/cl_townarena.lua")
	AddCSLuaFile("kh2sora/sh_town.lua")
	AddCSLuaFile("kh2sora/cl_rtback.lua") -- our painted pictures after a reset of the graphics
	AddCSLuaFile("kh2sora/cl_facesize.lua")
	AddCSLuaFile("kh2sora/cl_face.lua")
	AddCSLuaFile("kh2sora/core/bossface.lua") -- a boss's (cl_bossface.lua)
	AddCSLuaFile("kh2sora/cl_bossface.lua")
	AddCSLuaFile("kh2sora/core/mpgauge.lua") -- MP bar plan: KH2's MP bar
	AddCSLuaFile("kh2sora/cl_hudmp.lua")
	AddCSLuaFile("kh2sora/core/ownlines.lua") -- the mod's own messages: a box above the command menu
	AddCSLuaFile("kh2sora/cl_ownlines.lua")
	AddCSLuaFile("kh2sora/core/music.lua") -- music plan (gen/music.lua and the tracks are never sent)
	AddCSLuaFile("kh2sora/cl_music.lua")
	AddCSLuaFile("kh2sora/core/ownsong.lua")
	AddCSLuaFile("kh2sora/cl_ownsong.lua")
	AddCSLuaFile("kh2sora/core/townexit.lua") -- the Twilight Town map: the line at a closed way out (town plan Task 11)
	AddCSLuaFile("kh2sora/cl_townexit.lua")
	AddCSLuaFile("kh2sora/core/townname.lua") -- and the name of a place on arriving there
	AddCSLuaFile("kh2sora/core/townart.lua")
	AddCSLuaFile("kh2sora/cl_townname.lua")
	AddCSLuaFile("kh2sora/cl_towndoor.lua") -- and the word on a door of ours
	AddCSLuaFile("kh2sora/core/kh2text.lua") -- HUD plan H2: the command menu and its pure cores
	AddCSLuaFile("kh2sora/core/glyph.lua")
	AddCSLuaFile("kh2sora/core/cmenu.lua")
	AddCSLuaFile("kh2sora/core/cmenuinput.lua")
	AddCSLuaFile("kh2sora/core/menustyle.lua") -- menu looks: their names (gen/looks/*.lua is never sent: each PC's own build)
	AddCSLuaFile("kh2sora/cl_cmenu.lua")
	AddCSLuaFile("kh2sora/core/gesturemenu.lua") -- choosing a gesture
	AddCSLuaFile("kh2sora/cl_gesture.lua")
	AddCSLuaFile("kh2sora/core/trinmenu.lua") -- the Limit list
	AddCSLuaFile("kh2sora/cl_trinmenu.lua")
	AddCSLuaFile("kh2sora/core/nametag.lua") -- names over other players
	AddCSLuaFile("kh2sora/cl_nametaglooks.lua")
	AddCSLuaFile("kh2sora/cl_nametag.lua")
	AddCSLuaFile("kh2sora/core/camp.lua") -- HUD H4: the ability screen
	AddCSLuaFile("kh2sora/core/abilpage.lua")
	AddCSLuaFile("kh2sora/cl_abilmenu.lua")
	AddCSLuaFile("kh2sora/core/items.lua") -- items plan
	AddCSLuaFile("kh2sora/core/itemmenu.lua")
	AddCSLuaFile("kh2sora/sh_items.lua")
	AddCSLuaFile("kh2sora/cl_items.lua")
	AddCSLuaFile("kh2sora/cl_itempalm.lua")
	AddCSLuaFile("kh2sora/core/ehud.lua") -- HUD plan H3: the enemy HP bar
	AddCSLuaFile("kh2sora/cl_ehud.lua")
end

include("kh2sora/sh_log.lua")
include("kh2sora/sh_fastcode.lua") -- more room for LuaJIT's compiled code (before all that is to be compiled)
include("kh2sora/sh_gen.lua")     -- release task 1: KH2Sora.GenLoad (before every gen reader)
include("kh2sora/sh_mapask.lua")  -- KH2Sora.MapLine / MapHull (before all who ask for the map)
include("kh2sora/sh_player_class.lua")
include("kh2sora/sh_duel.lua")   -- duel plan task 2: duel opponent / may-hit (before sh_target: its kindOf asks it)
include("kh2sora/sh_soradown.lua") -- D-BOSS-80: Sora beaten by a boss (before all who ask KH2Sora.DownT0)
include("kh2sora/sh_respawn.lua") -- the press that brings him back is no jump of his new life
include("kh2sora/sh_target.lua")  -- phase 3 task 8: target candidates, lock / auto target, edge probe (Move helpers)
include("kh2sora/sh_weapons.lua") -- weapons task 3: weapon kind of Sora's active weapon (before sh_move / sh_anim)
include("kh2sora/sh_shoulderaim.lua") -- weapons task 9: the shoulder eye and the crosshair aim
include("kh2sora/sh_abil.lua")     -- aircombo1 task 1: ability set reader (before sh_move)
include("kh2sora/sh_limit.lua")   -- limit task 9: the projectiles' rules for both realms
include("kh2sora/sh_keyblade.lua") -- keyblades task 7: the held Keyblade (off: kh2sora_feature_keyblades 0)
include("kh2sora/sh_ledge.lua")   -- the ledge grab: finds the edge (before sh_move)
include("kh2sora/sh_sheath.lua")  -- L3: the Keyblade away / out
include("kh2sora/sh_crown.lua")   -- the crown on / off
include("kh2sora/sh_character.lua") -- Sora or Roxas
include("kh2sora/sh_costume.lua") -- his world costumes (after sh_character.lua; off: kh2sora_feature_costumes 0)
include("kh2sora/sh_formclothes.lua") -- Roxas's own clothes in the Drive Forms (off: kh2sora_feature_formclothes 0)
include("kh2sora/sh_ladders.lua") -- the map's ladders (before the map's things are made)
include("kh2sora/sh_board.lua")   -- KH2's skateboard (before sh_move, which calls it; off: kh2sora_feature_board 0)
include("kh2sora/sh_gesture.lua") -- KH2's gestures (before sh_move, which calls it; off: kh2sora_feature_gestures 0)
include("kh2sora/sh_trinity.lua") -- Trinity Limit (before sh_move, which calls it; off: kh2sora_feature_trinity 0)
include("kh2sora/sh_move.lua")    -- Task 12 move glue (shared, predicted)
include("kh2sora/sh_items.lua")   -- items task 3: gate and latch of an item use (the Move hook calls it)
include("kh2sora/sh_anim.lua")    -- Task 13 KH2 animation (shared)
include("kh2sora/sh_town.lua")    -- Twilight Town: which area stands, its ground (off: kh2sora_feature_town 0, any other map)
include("kh2sora/sh_towntram.lua") -- the tram of an area that has one: carries players, on both sides (after sh_town; asleep without one)
include("kh2sora/sh_debug.lua")   -- test tools, off unless kh2sora_debug_tools 1

if SERVER then
	include("kh2sora/sv_live.lua")
	include("kh2sora/sv_hurt.lua")    -- Task 5: GMod damage -> KH2 hit (off unless kh2sora_feature_hurt 1)
	include("kh2sora/sv_spikestun.lua") -- side job c: Spike's Stun Club -> KH2 hit (off: kh2sora_feature_spikestun 0)
	include("kh2sora/sv_sound.lua")   -- sound plan task 6: hit SE / KO voice net events (off: kh2sora_feature_sound 0)
	include("kh2sora/sv_mp.lua")      -- magic task 1: the MP pool (off: kh2sora_feature_magic 0 and no Limit Form)
	include("kh2sora/sv_mpabil.lua")  -- magic 2 task 6: MP Rage, Haste, Leaf Bracer, Berserk Charge, the Boosts (off: kh2sora_feature_mpabil 0)
	include("kh2sora/sv_hostset.lua") -- kh2sora_set_feature: the page's host switches, checked here
	include("kh2sora/sv_drive.lua")   -- drive task 7: the Drive gauge, queue and form gauge (off: kh2sora_feature_drive 0)
	include("kh2sora/sv_magic.lua")   -- magic task 8: the spells: pay, objects, heal (off: kh2sora_feature_magic 0)
	include("kh2sora/sv_magnet.lua")  -- magic 2 task 4: what Magnet holds (off: no Magnet, kh2sora_feature_magic2 0)
	include("kh2sora/sv_anti.lua")    -- anti task 5: the Anti Form roll and rules, server only (off: kh2sora_feature_anti 0)
	include("kh2sora/sv_abil.lua")    -- HUD H4: each player's ability loadout (off: kh2sora_feature_hud 0)
	include("kh2sora/sv_items.lua")   -- items task 4: item slots, KH2's item task, heals (off: kh2sora_feature_items 0)
	include("kh2sora/sv_limit.lua")   -- limit task 9: Limit commands: MP, projectiles (off: nobody is in Limit Form)
	include("kh2sora/sv_trinity.lua") -- Trinity Limit: its MP, not hurt meanwhile (off: kh2sora_feature_trinity 0)
	include("kh2sora/sv_setpos.lua")  -- a server SetPos of a Sora with late commands is not lost (no switch)
	include("kh2sora/sv_combat.lua")  -- phase 3 task 9: Keyblade hits, damage, Sora HP (off unless kh2sora_feature_combat 1)
	include("kh2sora/sv_shots.lua")    -- wisdom task 8: Wisdom Form's bullets (after sv_combat: its hit path; off: kh2sora_feature_wisdom 0)
	include("kh2sora/sv_ownlines.lua") -- the mod's own messages (Say)
	include("kh2sora/sv_nobuild.lua") -- a server without a (complete) build says so, once
	include("kh2sora/sv_friend.lua")   -- s6: NW2 friendly flags on NPCs near Sora
	include("kh2sora/sv_react.lua")   -- phase 3 task 9: push / blow on what the Keyblade hits
	include("kh2sora/sh_gcstep.lua") -- TEST ONLY switch, off
	include("kh2sora/sv_boss.lua")    -- plan 2 Task 7: Organization XIII bosses (off: kh2sora_feature_bosses 0, one "BOSS off" line)
	include("kh2sora/sv_mob.lua")     -- Heartless and Nobodies, on the bosses' ground (off: kh2sora_feature_enemies 0)
	include("kh2sora/sv_mobhit.lua")  -- (these after it) every hit on and by one
	include("kh2sora/sv_mobcall.lua") -- the commands that call them and send them away
	include("kh2sora/sv_mobrc.lua")   -- their reaction commands and holds
	include("kh2sora/sv_prize.lua")   -- the orbs they leave
	include("kh2sora/sh_bosswarm.lua") -- a boss's modules and models are read before his first spawn
	include("kh2sora/sv_soradown.lua") -- D-BOSS-80 (after sv_boss)
	include("kh2sora/sv_float.lua") -- D-BOSS-89 (off: kh2sora_feature_float 0, or a player's own kh2sora_float 0)
	include("kh2sora/sv_duel.lua")     -- duel plan task 3: duel requests, NW2 mirror, end hooks (off: kh2sora_feature_duel 0)
	include("kh2sora/sv_ehud.lua")     -- HUD plan H3: the locked target's health to its locker (off: kh2sora_feature_hud 0)
	include("kh2sora/sv_death.lua")    -- phase 3 task 12: death cleanup + ragdoll log (GMod's ragdoll and respawn)
	include("kh2sora/sv_townnav.lua")  -- Twilight Town: areas for NextBots (before sv_town, which asks for them)
	include("kh2sora/sv_townarena.lua") -- Twilight Town: a boss fight without room goes to a hidden arena (before sv_town, which wakes it)
	include("kh2sora/sv_townload.lua") -- Twilight Town: its other areas (before sv_town, which asks for them; off: kh2sora_feature_townareas 0)
	include("kh2sora/sv_towntram.lua") -- Twilight Town: its tram stops, goes, carries things (before sv_town, which asks for it)
	include("kh2sora/sv_town.lua")     -- Twilight Town: puts the ground up, players on it (after sh_town)
	include("kh2sora/sv_mobtown.lua") -- KH2's own groups in Twilight Town (after sv_mob, sv_town; off: kh2sora_town_enemies 0)
	include("kh2sora/sv_gesture.lua")  -- the gestures: a hit ends one
	include("kh2sora/sv_board.lua")    -- the skateboard: getting on and off, the boards that lie about (off: kh2sora_feature_board 0)
	include("kh2sora/sv_camspots.lua") -- Task 14 test spots (off: kh2sora_test_camspots 0)
end

if CLIENT then
	include("kh2sora/cl_pad.lua")
	include("kh2sora/cl_menu.lua")    -- spawn-menu page: Become Sora checkbox
	include("kh2sora/cl_live.lua")
	include("kh2sora/cl_camera.lua")
	include("kh2sora/cl_lockmark.lua") -- phase 3 task 11: the target marker (placeholder, GUESS)
	include("kh2sora/cl_reaction.lua") -- duel plan task 4: reaction slot (placeholder HUD) before cl_input reads it
	include("kh2sora/cl_hudcmp.lua") -- TEST ONLY commands: the HUD's meshes against single polygons
	include("kh2sora/cl_fxcolor.lua") -- TEST ONLY command: colours over full brightness, three ways
	include("kh2sora/cl_hud.lua")    -- HUD plan H1: KH2 HP / Drive gauges, GMod HUD hide (off: kh2sora_feature_hud 0)
	include("kh2sora/cl_items.lua")  -- items task 5: the Items page's rows, the slot editor, item effects (off: kh2sora_feature_items 0)
	include("kh2sora/cl_ownlines.lua") -- the mod's own messages (OwnLine)
	include("kh2sora/cl_smear.lua")
	include("kh2sora/cl_ownface.lua")
	include("kh2sora/cl_hudmp.lua")  -- MP bar plan: KH2's MP bar (off: kh2sora_feature_hud 0; else cl_mp.lua's stand-in)
	include("kh2sora/cl_nametaglooks.lua")
	include("kh2sora/cl_nametag.lua") -- names over other players (off: kh2sora_feature_nametags 0)
	include("kh2sora/cl_cmenu.lua")  -- HUD plan H2: KH2 command menu, Drive page, Reaction slot art (off: kh2sora_feature_hud 0)
	include("kh2sora/cl_gesture.lua") -- the gestures: their rows, commands (off: kh2sora_feature_gestures 0)
	include("kh2sora/cl_trinmenu.lua") -- the menu's Limit list: Trinity (off: kh2sora_feature_trinity 0)
	include("kh2sora/cl_abilmenu.lua") -- HUD H4: KH2 ability screen (off: kh2sora_feature_hud 0)
	include("kh2sora/cl_setmenu.lua") -- the GMODHearts settings screen (after cl_abilmenu: it reads the pad for both)
	include("kh2sora/cl_welcome.lua") -- the three cards for new players (after cl_setmenu: its drawing; before cl_comfort: it looks at was_sora.txt first)
	include("kh2sora/cl_ehud.lua")   -- HUD plan H3: the locked target's HP bar (off: kh2sora_feature_hud 0)
	include("kh2sora/cl_bosshud.lua") -- plan 3 Task 5: a boss fight's bar, reaction commands, menu override (off: kh2sora_feature_bosses 0)
	include("kh2sora/cl_drive.lua")   -- drive task 10: Drive picker + gauge piece (off: kh2sora_feature_drive 0)
	include("kh2sora/cl_mp.lua")      -- magic task 1: the MP bar
	include("kh2sora/cl_magic.lua")   -- magic task 9: presses, shortcut list, spells drawn (off: kh2sora_feature_magic 0)
	include("kh2sora/cl_input.lua")
	include("kh2sora/cl_facesize.lua") -- how big a face is on the screen: before the two that paint them
	include("kh2sora/cl_face.lua")    -- Sora blinks and makes KH2's faces
	include("kh2sora/cl_comfort.lua") -- any controller button respawns; "Become Sora" remembered
	include("kh2sora/cl_screenfx.lua") -- GMod's screen effects off while Sora
	include("kh2sora/cl_buildtell.lua") -- one chat line: the player's own build is missing or not the server's
	include("kh2sora/cl_standin.lua") -- release task 2: KH2Sora.StandIn (before cl_parts / cl_sound / cl_fx skip by it)
	include("kh2sora/cl_white.lua") -- D-BOSS-73: KH2Sora.WhiteAdd (before its users)
	include("kh2sora/cl_bonemover.lua") -- before all that move bones: KH2Sora.BoneMoved
	include("kh2sora/cl_boss.lua") -- plan 3 Task 3: KH2Sora.BossDraw (the boss's pose, parts, soft scale, stand-in)
	include("kh2sora/cl_soradown.lua") -- D-BOSS-81 / 82 (after cl_white, cl_boss)
	include("kh2sora/cl_bosswarn.lua") -- one line about bright light at the first fight against a boss who has it (after cl_ownlines, cl_boss)
	include("kh2sora/cl_arena.lua") -- the glass platform (after cl_boss)
	include("kh2sora/cl_bosstrail.lua") -- the trail at the end of a boss's start scene (after cl_boss, cl_arena)
	include("kh2sora/cl_board.lua")   -- the skateboard on this screen: under its rider, parked, its sounds, its two prompts (after cl_reaction)
	include("kh2sora/cl_towntram.lua") -- Twilight Town: its tram's clock, colour, sound (before cl_townobj, which draws it)
	include("kh2sora/cl_townobj.lua") -- Twilight Town: the trains, the cloths (before cl_town, which draws them)
	include("kh2sora/cl_float.lua") -- D-BOSS-89 (before cl_parts: FloatOf)
	include("kh2sora/cl_follow.lua")
	include("kh2sora/cl_costumeglow.lua")
	include("kh2sora/cl_kbdress.lua")
	include("kh2sora/cl_swim.lua") -- our own swimming, on his bones (before cl_parts)
	include("kh2sora/cl_feet.lua") -- his feet on stairs and slopes (before cl_parts)
	include("kh2sora/cl_parts.lua")
	include("kh2sora/cl_bodyshadow.lua") -- after cl_parts (ShadowLook)
	include("kh2sora/cl_weapons.lua") -- weapons task 6 (after cl_parts: KH2Sora.PartEnt)
	include("kh2sora/cl_gunpose.lua") -- weapons task 7 (gun pose; after cl_weapons: WeaponModelData / Section)
	include("kh2sora/cl_drawhook.lua") -- after every file with a PrePlayerDraw hook of ours: another addon's cannot stop them
	include("kh2sora/cl_framelog.lua") -- s3 frame probe, off unless kh2sora_debug_frame 1
	include("kh2sora/cl_sound.lua") -- sound plan task 5: KH2 sounds (off unless kh2sora_feature_sound 1)
	include("kh2sora/cl_limit.lua") -- limit task 10 (nothing runs without a Sora in Limit Form)
	include("kh2sora/cl_shots.lua") -- wisdom task 9: Wisdom Form's bullets and Quick Run effect (off: kh2sora_feature_wisdom 0)
	include("kh2sora/cl_fx.lua") -- fx plan task 5: Keyblade trail / hit / Guard sparks (off unless kh2sora_feature_fx 1)
	include("kh2sora/cl_orbs.lua") -- the Drive orbs: KH2's look, their flight into him, their sounds (entities/kh2sora_driveorb.lua)
	include("kh2sora/cl_bossfx.lua") -- plan 5 Task 5: a boss's effects (after cl_boss, cl_fx; off: kh2sora_feature_bosses 0 / _fx 0)
	include("kh2sora/cl_bossdark.lua") -- the dark behind that wall on a normal map: only cl_bosswall.lua wakes it
	include("kh2sora/cl_bosswall.lua") -- the wall of fire round Data Axel's ring (after cl_boss, cl_arena, cl_fx; off: kh2sora_feature_bosses 0 / _fx 0)
	include("kh2sora/cl_bossface.lua") -- Data Axel plan Task 18: a boss's moving face (after cl_face, cl_boss, cl_bossfx)
	include("kh2sora/cl_fxstore.lua") -- the effects' smoothing is read instead of worked out from the second time on (off: kh2sora_fx_store 0)
	include("kh2sora/cl_fxready.lua") -- in a boss fight spells and forms are decoded before they are used (after cl_boss, cl_magic, cl_fx)
	include("kh2sora/sh_gcstep.lua") -- TEST ONLY switch, off
	include("kh2sora/sh_bosswarm.lua") -- a boss's table and models are read before his first spawn
	include("kh2sora/cl_mob.lua")   -- many Heartless and Nobodies on one screen (after cl_bossfx)
	include("kh2sora/cl_mobrc.lua") -- (after cl_bosshud)
	include("kh2sora/cl_bosssnd.lua") -- plan 5 Task 7: a boss's sounds and voice (after cl_boss, cl_sound; off: kh2sora_feature_bosses 0 / _sound 0)
	include("kh2sora/cl_trinity.lua") -- Trinity Limit on his own screen: Break, the gauge (after cl_limit, cl_bosshud)
	include("kh2sora/cl_bossdim.lua") -- the map's darkness in a boss's storm (after cl_boss; cl_limit paints it)
	include("kh2sora/cl_bossmood.lua") -- the feeling extras of Sephiroth's fight, each off until chosen (cl_boss, cl_bossfx, cl_limit and cl_music ask it)
	include("kh2sora/cl_town.lua") -- Twilight Town's picture: only the entity kh2sora_town wakes it (after sh_gen, sh_town)
	include("kh2sora/cl_townsky.lua") -- its sky, its haze and the colours on the figures: only cl_town.lua wakes it
	include("kh2sora/cl_townshadow.lua") -- the figures' shadows on its ground (on cl_arenashadow.lua's page): only cl_town.lua wakes it
	include("kh2sora/cl_townglow.lua") -- the glow of its sky and lamps: only cl_town.lua wakes it
	include("kh2sora/cl_townfx.lua") -- its sun, smoke and water: only cl_town.lua wakes them
	include("kh2sora/cl_townorder.lua") -- what is drawn over what, there: only its entity wakes it
	include("kh2sora/cl_townarena.lua") -- the hidden arena's floor: only its entity wakes it
	include("kh2sora/cl_townload.lua") -- which area's picture, what is hidden, KH2's fade: asleep while one area stands (after cl_town, cl_townsky, cl_townshadow, cl_townglow)
	include("kh2sora/cl_ownsong.lua") -- a player's own song in a boss's fight: files on his own PC, asleep until he picks one
	include("kh2sora/cl_music.lua") -- music plan task 4: KH2's music (off: kh2sora_feature_music 0 / kh2sora_music 0)
	include("kh2sora/cl_towndoor.lua") -- a door of ours: does nothing until KH2Sora.TownDoors(true)
	include("kh2sora/cl_townexit.lua") -- town plan Task 11: does nothing until KH2Sora.TownExits(true)
	include("kh2sora/cl_townname.lua") -- the name of a place on arriving there: does nothing until KH2Sora.TownNames(true)
end
