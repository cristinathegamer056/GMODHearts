# GMODHearts console settings

Most players never need these: nearly every option is in the game, in the GMODHearts settings.

Server (host / admin; replicated):

| ConVar | Default | What it does |
|---|---|---|
| `kh2sora_feature_roll` | 1 | Dodge Roll |
| `kh2sora_roll_level` | 4 | Dodge Roll level 0-4 (0 = a fresh KH2 Sora: no roll) |
| `kh2sora_feature_combat` | 1 | KH2 attacks with the Keyblade |
| `kh2sora_feature_guard` | 1 | Guard / Reflect |
| `kh2sora_feature_guardface` | 1 | A Guard turns Sora to his target (locked, else the nearest the game picks) |
| `kh2sora_feature_easyguard` | 0 | "Easier guard": a Guard blocks until its move is over (0 = as KH2, only its first part) |
| `kh2sora_feature_lockon` | 1 | Lock-on |
| `kh2sora_feature_hurt` | 1 | Garry's Mod damage becomes KH2 hit reactions |
| `kh2sora_feature_aircombo`, `kh2sora_feature_airfinish` | 1, 1 | KH2 air combo and the air ability swings |
| `kh2sora_feature_aerialrecovery` | 1 | Aerial Recovery |
| `kh2sora_feature_aerialdodge` | 1 | Aerial Dodge without a form: jump again in the air |
| `kh2sora_feature_sound` | 1 | Sora's KH2 sounds and voices |
| `kh2sora_feature_fx` | 1 | Keyblade trail, hit sparks, Guard spark |
| `kh2sora_feature_camera` | 1 | KH2 field camera |
| `kh2sora_feature_battlestance` | 1 | Battle idle / walk / run near enemies |
| `kh2sora_stance_range` | 12 | How near an enemy must be for the battle stance, 3-50 metres (12 = KH2). Above 12 the lock-on reaches that far too |
| `kh2sora_feature_actorpush` | 1 | NPCs and players never stop Sora: bodies are pushed apart |
| `kh2sora_feature_spikestun` | 1 | Spike for GMod's Stun Club makes Sora flinch like KH2's club |
| `kh2sora_feature_hud` | 1 | KH2's command menu and gauges |
| `kh2sora_feature_abilities_a` | 1 | The ground abilities Slapshot, Dodge Slash, Slide Dash, Guard Break, Flash Step, Combo Plus |
| `kh2sora_ap_max` | 68 | Ability Points each player can use |
| `kh2sora_feature_abilities_b`, `kh2sora_feature_support` | 1, 1 | The finishers Explosion and Vicinity Break; the support abilities |
| `kh2sora_feature_abilities_c` | 1 | Upper Slash, Horizontal Slash, Finishing Leap, Retaliating Slash, Counterguard, Magnet Burst |
| `kh2sora_feature_ledge` | 1 | Sora grabs ledges and climbs up |
| `kh2sora_feature_drive` | 1 | Drive Forms: the gauge, the orbs and Valor Form |
| `kh2sora_feature_wisdom`, `_limit`, `_master`, `_final`, `_anti` | 1 | The other forms, each with its own switch |
| `kh2sora_feature_antipick` | 1 | Players may put Anti Form into their own Drive list (`kh2sora_anti_pick`). 0 = it only comes by surprise, as in Kingdom Hearts II |
| `kh2sora_feature_formroot` | 1 | The Drive Forms move, turn and hit by their own KH2 data, and the change into a form hits too. 0 = Valor and Master move like normal Sora |
| `kh2sora_drive_max` | 9 | Drive gauge size in bars, 3-9 |
| `kh2sora_drive_always` | 0 | 1 = the Drive gauge is always full |
| `kh2sora_valor_level` | 7 | Valor Form level 1-7 |
| `kh2sora_wisdom_level`, `_limit_level`, `_master_level`, `_final_level` | 7 | Level 1-7 of the other forms |
| `kh2sora_valor_keyblade` | 30 | Second Keyblade in Valor Form (the GMODHearts menu picks it) |
| `kh2sora_master_keyblade`, `kh2sora_final_keyblade` | 10, 30 | Second Keyblade in Master and Final Form |
| `kh2sora_feature_magic` | 1 | Fire, Blizzard, Thunder, Cure and MP |
| `kh2sora_feature_magic2` | 1 | Magnet and Reflect |
| `kh2sora_feature_formmagic` | 1 | Spells in Wisdom, Master and Final Form. 0 = no spells in a form |
| `kh2sora_feature_reflectrepel` | 1 | A melee attacker that hits Reflect's barrier is thrown back, as by a Guard |
| `kh2sora_feature_mpabil` | 1 | The MP and spell abilities (MP Rage, MP Haste, Boosts and more) |
| `kh2sora_magic_level` | 3 | Level of every spell, 1-3 |
| `kh2sora_curaga_full` | 1 | 1 = Curaga (spell level 3) fills up the health. 0 = KH2's own amounts, and friends get half of the caster's from Cure, Cura and Curaga |
| `kh2sora_feature_curefriends` | 1 | Cure, Cura and Curaga heal friends near the caster too, as in KH2: other players and friendly NPCs. 0 = only the caster |
| `kh2sora_mp_max` | 300 | MP of every Sora, 10-999 |
| `kh2sora_feature_keyblades` | 1 | Each player picks one of the 24 Keyblades |
| `kh2sora_keyblade`, `kh2sora_keyblade_lock` | 00, 0 | The Keyblade to start with; 1 = the same one for everybody |
| `kh2sora_feature_items` | 1 | Items |
| `kh2sora_item_uses` | 1 | How often a slot can be used per life, 1-9 |
| `kh2sora_feature_duel` | 1 | Soras can duel each other (both have to agree) |
| `kh2sora_feature_costumes` | 1 | Each player can choose one of Sora's four world costumes, or a Drive Form's clothes as a look (Roxas too). 0 = everybody sees his normal clothes |
| `kh2sora_feature_formclothes` | 1 | Roxas has clothes of his own in each Drive Form. 0 = everybody sees his normal clothes |
| `kh2sora_feature_nametags` | 1 | Players see each other's names and health over their heads. 0 = nobody does |
| `kh2sora_feature_bosses` | 1 | Players can call a boss (settings page **Boss battles**, or the spawn menu) and fight him, one fight per server |
| `kh2sora_feature_axel` | 1 | Data Axel can be called too. 0 = nobody can call him |
| `kh2sora_feature_sephiroth` | 1 | 1 = Sephiroth can be called too (the server's build must have him). His fight has bright, flashing light. 0 = nobody can call him |
| `kh2sora_feature_saix` | 1 | 1 = Data Saix can be called too (the server's build must have him). His fight has bright, flashing light. 0 = nobody can call him, and no menu names him |
| `kh2sora_feature_xaldin` | 1 | 1 = Data Xaldin can be called too (the server's build must have him). His fight has bright, flashing light. 0 = nobody can call him, and no menu names him |
| `kh2sora_feature_xigbar` | 1 | 1 = Data Xigbar can be called too (the server's build must have him). His fight has bright, flashing light. 0 = nobody can call him, and no menu names him |
| `kh2sora_feature_larxene` | 1 | 1 = Data Larxene can be called too (the server's build must have her). Her fight has bright, flashing light. 0 = nobody can call her, and no menu names her |
| `kh2sora_boss_scenes` | 1 | 1 = Saix, Xaldin, Xigbar and Larxene arrive before the fight and leave after it as in Kingdom Hearts II (any button ends either scene; not again when you call a boss you have just lost to), 0 = the fight begins and ends at once |
| `kh2sora_boss_visit` | 0 | 1 = with two or more fighters Sephiroth visits whoever stays more than 12 m away from him for 10 seconds: his next move is his launcher, beside that player. Our own idea, KH2 does not have it. It works at once, also in a running fight |
| `kh2sora_boss_admins` | -1 | Who can call a boss: -1 = everyone, but only admins on a dedicated server; 0 = everyone; 1 = only admins |
| `kh2sora_boss_difficulty` | 1 | How hard every boss hits a player, and how hard a player hits him: 0 = Beginner (his 50 %, yours 150 %), 1 = Standard (100 %, 100 %), 2 = Proud (200 %, 100 %), 3 = Critical (400 %, 125 %). A change counts from the next fight on. His health stays the same. Not for Heartless and Nobodies |
| `kh2sora_sora_level_data` | 99 | Sora's KH2 level in a boss fight, 1-99 |
| `kh2sora_power_boosts` | 0 | Power Boosts every Sora has used, 0-100: +1 Strength each, only in boss fights |
| `kh2sora_fast_code_server` | 1 | More room for fast code on the server: boss fights cost it less. It counts for all the server's addons; 0 if another addon has trouble |
| `kh2sora_boss_ring`, `kh2sora_boss_max` | 500, 8 | Radius of the ring in units, 200-3000 (Data Axel's and Sephiroth's rings always have KH2's size; so have those of Data Saix, Xaldin, Xigbar and Larxene where the map has room); most fighters in it, 1-8 |
| `kh2sora_feature_town` | 1 | 1 = on the map gm_twilight_town KH2's Twilight Town stands, made on each PC from the player's own KH2. 0 = only a plain floor there. Other maps do not change |
| `kh2sora_feature_townareas` | 1 | 1 = the whole town stands on the map gm_twilight_town, all 32 places as far as the server's build has them: the streets, the stations, the mansion, the Tower and Roxas's Room. 0 = only the Sandlot, with its ways out closed |
| `kh2sora_town_day` | 0 | On the map gm_twilight_town: 0 = the Sandlot on a normal day, 1 = on the day of the Struggle, with the stage in the middle; the rest of the town does not change. The screens go dark for a moment while it changes. Not during a boss fight or a duel. The console command `kh2sora_set_town_day 0` or `1` (host / admin) does the same and is remembered |
| `kh2sora_feature_enemies` | 1 | 1 = players can call Heartless and Nobodies from the spawn menu or the settings (page **Boss battles**), on any map (the server's build must have them). 0 = nobody can, and those that are there go away |
| `kh2sora_enemy_level` | 1 | KH2 level of the Heartless and Nobodies who come from now on, 1-99: their health, strength and defense |
| `kh2sora_enemy_difficulty` | 1 | How hard Heartless and Nobodies hit a player, and how hard a player hits them: 0 = Beginner (theirs 50 %, yours 150 %), 1 = Standard (100 %, 100 %), 2 = Proud (200 %, 100 %), 3 = Critical (400 %, 125 %). It counts at once. Not for bosses, not between players, not for guns and explosions |
| `kh2sora_enemy_limit` | 50 | How many of them at once, 1-500. Each kind takes up as much of it as in KH2; 50 is KH2's own and room for 2 to 7 of them: 2 Samurai, or 7 Armored Knights (the player guide has a table). Never more than 60 enemies |
| `kh2sora_enemy_admins` | -1 | Who can call them: -1 = everyone, but only admins on a dedicated server; 0 = everyone; 1 = only admins |
| `kh2sora_town_enemies` | 0 | 1 = on the map gm_twilight_town KH2's own groups of Heartless and Nobodies stand where they are in the game (needs `kh2sora_feature_enemies 1`). 0 = the town is quiet |
| `kh2sora_feature_board` | 1 | 1 = players can ride Kingdom Hearts II's skateboard: from their settings on any map, and from the parked boards on the map gm_twilight_town. 0 = nobody can, and whoever rides gets off |
| `kh2sora_feature_gestures` | 1 | 1 = players can play gestures (wave, cheer, sit down and nine more): D-pad Left in the command menu, then Gestures, their settings (page **Sora**), or `kh2sora_gesture <name>`. The build must have them. 0 = nobody can |
| `kh2sora_feature_trinity` | 1 | 1 = Sora has Trinity Limit, the Limit he has when he is alone: D-pad Left in the command menu, then Limit, or `kh2sora_limit`. The build must have it. 0 = nobody can |
| `kh2sora_feature_weapons` | 0 | Sora holds Garry's Mod weapons (in testing) |
| `kh2sora_pvp` | 0 | Soras can target and hit other players |
| `kh2sora_hp_max` | 100 | Health of every Sora, 10-999 |
| `kh2sora_feature_music` | 1 | Players can hear KH2's music (each player's own `kh2sora_music` says when) |
| `kh2sora_hp_scale` | 5 | KH2 HP / damage x this = Garry's Mod HP (tuning, not a KH2 value) |
| `kh2sora_ability_aerialrecovery` | 1 | Aerial Recovery equipped. This row and the ability rows below are what a new player starts with, as far as `kh2sora_ap_max` allows (what does not fit is off; Dodge Roll goes last); the ability screen changes it per player |
| `kh2sora_ability_combomaster` | 1 | Combo Master equipped |
| `kh2sora_ability_comboplus`, `_aircomboplus`, `_finishingplus`, `_negativecombo` | 1, 1, 1, 0 | Copies equipped, 0-3 |
| `kh2sora_ability_slapshot`, `_dodgeslash`, `_slidedash`, `_guardbreak`, `_flashstep` | 1 | Ground abilities equipped |
| `kh2sora_ability_aerialsweep`, `_aerialspiral`, `_aerialdive`, `_aerialfinish` | 1 | Air abilities equipped |
| `kh2sora_ability_upperslash`, `_horizontalslash`, `_finishingleap`, `_retaliatingslash`, `_counterguard`, `_magnetburst`, `_explosion`, `_vicinitybreak` | 1 | More attack abilities equipped |
| `kh2sora_ability_trinitylimit`, `_combinationboost` | 1 | Trinity Limit, and the ability that makes its gauge last longer (a second Break), equipped. They count only with `kh2sora_feature_trinity 1` |
| `kh2sora_feature_standin` | 1 | Stock model for Soras on clients without a build |

Your own (client; saved, where nothing else is said):

| ConVar | Default | What it does |
|---|---|---|
| `kh2sora_character` | sora | `sora` or `roxas` (needs a build with Roxas) |
| `kh2sora_costume` | none | What Sora wears: `none` = his normal clothes, `nm` = Halloween Town, `xm` = Christmas Town, `tr` = Space Paranoids, `wi` = Timeless River. Or a Drive Form's clothes, only as a look, for Roxas too: `valor`, `wisdom`, `limit`, `master`, `final`, `anti` (needs a build with them) |
| `kh2sora_form_clothes` | 1 | 1 = your Roxas has clothes of his own in each Drive Form, and in Anti Form he is all dark; 0 = his normal clothes in all of them. Everybody sees it (needs a build with them) |
| `kh2sora_anti_pick` | 0 | 1 = Anti Form stands last in your Drive list, for 3 bars, and when you chose it yourself you can go back at any time, in a fight too. It still comes by surprise as well. 0 = as in Kingdom Hearts II: you cannot choose it |
| `kh2sora_board_deck` | auto | Your skateboard's look, everybody sees it: `auto` = by your clothes, `sora` or `roxas` = Twilight Town's two, `he` = Olympus Coliseum, `al` = Agrabah, `ca` = Port Royal, `nm` = Halloween Town, `wi` = Timeless River, `tr` = Space Paranoids |
| `kh2sora_feet` | 1 | How every Sora stands on stairs and slopes on your screen; the higher foot is raised and the knee bends. 1 = our softer way (gentler, and the whole shoe lies on the step or slope), 2 = exactly as in Kingdom Hearts II (the shoe stays level, its tip may go into the ground), 3 = as 1, and both feet on the ground when he stands still (console only), 0 = off |
| `kh2sora_board_tilt` | 1 | 1 = on a hill you see riders and their skateboards lie along the ground, 0 = always level, as in Kingdom Hearts II |
| `kh2sora_nametags` | 1 | The names over other players on your screen |
| `kh2sora_nametag_look` | plate | Their look: `letters`, `plate`, `ring` or `glass` |
| `kh2sora_fx_bright` | 100 | Brightness of KH2's light effects on your screen, 40-100: lower it if flashes and fire are too bright |
| `kh2sora_enemy_effects` | 24 | Of how many Heartless and Nobodies you see the effects at once, the nearest first, 0-60. Lower it if many of them make your PC slow |
| `kh2sora_fx_smooth` | 0 | 1 = KH2's effects are drawn smoother than KH2's own 30 steps a second |
| `kh2sora_screen_smear` | 1 | The picture smears for a moment as in KH2, for example at a Drive. 0 if it makes you dizzy |
| `kh2sora_limit_dim` | 1 | The map gets darker during a Limit and while you change into a form, as in KH2 |
| `kh2sora_draw_guard` | 1 | Other addons cannot keep Sora's Drive Forms from being drawn, as far as that is possible. 0 if another addon has trouble |
| `kh2sora_fast_code` | 1 | More room for fast code in your own game (64-bit only): KH2's effects run much faster. It counts for all your addons; 0 if another addon has trouble |
| `kh2sora_layout` | jp | Control scheme: `jp` = Japanese, Circle attacks, Cross jumps; `west` = American, the other way round |
| `kh2sora_layout_gmod` | west | The same without our controller module (Steam Deck, Linux), where it takes the place of `kh2sora_layout`: `west` = A attacks, B jumps; `jp` = the other way round |
| `kh2sora_camera_auto` | 1 | The KH2 camera swings behind Sora by itself |
| `kh2sora_boss_arena` | 1 | 1 = you see a boss fight in the boss's own arena (Roxas: the glass platform, Axel: his room, Sephiroth: The Dark Depths, and the own places of Saix, Xaldin, Xigbar and Larxene), 0 = on the normal map (in Twilight Town's hidden arena always the boss's own) |
| `kh2sora_boss_dark` | 1 | 1 = when you fight Data Axel on the normal map (`kh2sora_boss_arena 0`), what lies behind his wall of fire is dark, 0 = the map stays as bright as it is |
| `kh2sora_boss_shadows` | 1 | 1 = the fighters have shadows in the boss's own arena, 0 = none: boss fights run faster on a slow PC, most with many players |
| `kh2sora_body_shadow` | 1 | 1 = the shadow on a map's ground shows whom each one plays (Roxas, a costume, a Drive Form, the Keyblade), 0 = Garry's Mod's own, always that of normal Sora's body: a little faster with many players |
| `kh2sora_boss_intro` | 1 | KH2's camera shots when a boss fight starts |
| `kh2sora_boss_entrance` | kh2 | Sephiroth's start scene: `kh2` = KH2's own camera, `own` = ours, along his sword up to his face (needs `kh2sora_boss_intro 1`) |
| `kh2sora_boss_feathers` | 0 | 1 = black feathers also fall when Sephiroth's fight starts and when he is beaten (not from KH2) |
| `kh2sora_boss_mood` | 0 | When Sephiroth has little health left (from 15 %): 1 = his song gets a little louder and the room a little darker, 2 = only the song, 3 = only the room, 0 = neither (not from KH2). With 1 and 2 the song is a little softer before, so it is never louder than `kh2sora_music_volume` |
| `kh2sora_boss_scope` | 1 | When Data Xigbar aims at you from far away: 1 = you look through his scope, as in KH2 (only with the KH2 camera), 0 = your own camera stays. Break is offered either way |
| `kh2sora_boss_hints` | 1 | A message in a boss fight says what to do when your hits no longer beat him |
| `kh2sora_snd_gain` | 1 | Volume of Sora's sounds, 0-1 |
| `kh2sora_snd_voice` | 1 | Sora's voice lines |
| `kh2sora_music` | -1 | KH2's music for you: -1 = only the boss's song in a boss fight, 1 = always, 0 = off. Whoever played version 1.2.0 or older keeps the 0 or 1 saved there (the host's `kh2sora_feature_music` must be 1 too) |
| `kh2sora_town_shadows` | 1 | 1 = players, characters, bosses, ragdolls and props have shadows on the streets of the map gm_twilight_town, 0 = none: the map runs faster on a slow PC, most with many players |
| `kh2sora_town_glow` | 1 | 1 = on the map gm_twilight_town the sky and the street lamps shine softly over their edges, as in Kingdom Hearts II, 0 = the sky is only made brighter: faster on a slow PC |
| `kh2sora_town_effects` | 1 | 1 = on the map gm_twilight_town one sees its sun, the smoke of its chimneys, its splashing water and the sparks in the mansion's cellar, as in Kingdom Hearts II, 0 = without them: faster on a slow PC |
| `kh2sora_town_names` | 1 | On the map gm_twilight_town the name of a place shows for about 2 seconds when you come into it: 1 = Kingdom Hearts II's own picture (English from the PC game, Japanese with English below from the PS2 disc), 2 = our own picture, Japanese with English below, 3 = plain English text, 0 = no names |
| `kh2sora_town_music` | 1 | 1 = the map gm_twilight_town plays Twilight Town's own music (in the Mysterious Tower that one's) while you are Sora and `kh2sora_music` is -1. 0 = only the boss's song there too |
| `kh2sora_town_has` | - | Not for you to set, and not saved: GMODHearts tells the server here which of Twilight Town's grounds your build has |
| `kh2sora_music_volume` | 1 | Volume of KH2's music, 0-1 |
| `kh2sora_music_set` | - | The world whose music you hear (pick it in the GMODHearts menu; empty = the first one in your build) |
| `kh2sora_music_field`, `kh2sora_music_battle` | - | Your own song for walking around and for fights (pick them in the GMODHearts menu; empty = the world's own) |
| `kh2sora_music_range` | 12 | How near an enemy must be for the battle music, 3-50 metres (12 = KH2) |
| `kh2sora_gmod_effects` | 0 | 1 = Garry's Mod's own screen effects (red damage flash, bloom and so on) stay on while you are Sora |
| `kh2sora_chat_up` | 1 | GMODHearts' own messages are shown in a box above the command menu, not in the chat; 0 = in the chat. Where the box cannot be shown they come in the chat. Always also in the console (`kh2sora: MESSAGE ...`) |
| `kh2sora_own_portraits` | 1 | Your own pictures of Sora and Roxas at the health bar, if there are any in the folder `data/kh2sora/portrait` |
| `kh2sora_song_sephiroth` | - | Your own song in Sephiroth's fight: the name of a file in `data/kh2sora/music` (pick it on the page Boss battles; empty = Kingdom Hearts II's own). `kh2sora_song_folder` makes the folder and says where it is, `kh2sora_song_test sephiroth` plays 15 seconds |
| `kh2sora_crown` | 0 | 1 = Sora wears the crown |
| `kh2sora_float` | 1 | You float in the air when you are beaten as Sora, as on KH2's Game Over screen, and everyone sees it. 0 = you fall as a ragdoll |
| `kh2sora_face` | 1 | Faces move: Sora, Roxas and Axel blink and speak |
| `kh2sora_standin_model` | models/player/kleiner.mdl | Model for Sora players when this PC has no build |
| `kh2sora_cmd_style` | tt0 | Look of the command menu (pick it in the GMODHearts menu) |
| `kh2sora_my_keyblade` | - | Your Keyblade (pick it in the GMODHearts menu) |
| `kh2sora_magic_shortcuts` | fire,blizzard,thunder,cure | The spells on L1 + Triangle, Square, Cross, Circle. Not in Limit Form: there they are its four attacks, always the same ones (D-LIM-23) |

Console commands for a boss fight (also in the GMODHearts settings, page **Boss battles**):

| Command | Who | What it does |
|---|---|---|
| `kh2sora_boss_spawn roxas`, `axel`, `sephiroth`, `saix`, `xaldin`, `xigbar` or `larxene` | everyone, or only admins (`kh2sora_boss_admins`) | Calls the boss where you are looking. |
| `kh2sora_boss_leave` | a fighter | You leave the fight, without winning or losing. Your friends fight on; if you were the last one, the fight is over |
| `kh2sora_boss_leave all` | the host, admins | Ends the fight for everyone |

Console commands for Heartless and Nobodies (the menus do the same; `kh2sora_feature_enemies` must be 1):

| Command | Who | What it does |
|---|---|---|
| `kh2sora_enemy <kind>`, for example `kh2sora_enemy shadow` | everyone, or only admins (`kh2sora_enemy_admins`) | Calls one where you are looking. The kinds: `shadow`, `soldier`, `neoshadow`, `largebody` (Large Body), `hookbat` (Hook Bat), `knocker` (Aerial Knocker), `thruster` (Rapid Thruster), `knight` (Armored Knight); `dusk`, `creeper`, `samurai`, `dancer` |
| `kh2sora_enemy_clear` | everyone | The host and admins send all of them away, everyone else those he called himself |

`kh2sora_welcome` shows the three cards for new players again, and closes them (also in the GMODHearts settings, page **Sora**: **Show the welcome**).

The other `kh2sora_feature_*` switches (drawing and timing details) are for testing; leave them at their defaults.
`kh2sora_debug_*` / `kh2sora_test_*` are developer tools.
