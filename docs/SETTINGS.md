# GMODHearts console settings

Most players never need these: every option is in the game, in the GMODHearts settings.

Server (host / admin; replicated):

| ConVar | Default | What it does |
|---|---|---|
| `kh2sora_feature_roll` | 1 | Dodge Roll |
| `kh2sora_roll_level` | 4 | Dodge Roll level 0-4 (0 = a fresh KH2 Sora: no roll) |
| `kh2sora_feature_combat` | 1 | KH2 attacks with the Keyblade |
| `kh2sora_feature_guard` | 1 | Guard / Reflect |
| `kh2sora_feature_guardface` | 1 | A Guard turns Sora to his target (locked, else the nearest the game picks) |
| `kh2sora_feature_lockon` | 1 | Lock-on |
| `kh2sora_feature_hurt` | 1 | Garry's Mod damage becomes KH2 hit reactions |
| `kh2sora_feature_aircombo`, `kh2sora_feature_airfinish` | 1, 1 | KH2 air combo and the air ability swings |
| `kh2sora_feature_aerialrecovery` | 1 | Aerial Recovery |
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
| `kh2sora_drive_max` | 9 | Drive gauge size in bars, 3-9 |
| `kh2sora_drive_always` | 0 | 1 = the Drive gauge is always full |
| `kh2sora_valor_level` | 7 | Valor Form level 1-7 |
| `kh2sora_wisdom_level`, `_limit_level`, `_master_level`, `_final_level` | 7 | Level 1-7 of the other forms |
| `kh2sora_valor_keyblade` | 30 | Second Keyblade in Valor Form (the GMODHearts menu picks it) |
| `kh2sora_master_keyblade`, `kh2sora_final_keyblade` | 10, 30 | Second Keyblade in Master and Final Form |
| `kh2sora_feature_magic` | 1 | Fire, Blizzard, Thunder, Cure and MP |
| `kh2sora_feature_magic2` | 1 | Magnet and Reflect |
| `kh2sora_feature_reflectrepel` | 1 | A melee attacker that hits Reflect's barrier is thrown back, as by a Guard |
| `kh2sora_feature_mpabil` | 1 | The MP and spell abilities (MP Rage, MP Haste, Boosts and more) |
| `kh2sora_magic_level` | 3 | Level of every spell, 1-3 |
| `kh2sora_mp_max` | 300 | MP of every Sora, 10-999 |
| `kh2sora_feature_keyblades` | 1 | Each player picks one of the 24 Keyblades |
| `kh2sora_keyblade`, `kh2sora_keyblade_lock` | 00, 0 | The Keyblade to start with; 1 = the same one for everybody |
| `kh2sora_feature_items` | 1 | Items |
| `kh2sora_item_uses` | 1 | How often a slot can be used per life, 1-9 |
| `kh2sora_feature_duel` | 1 | Soras can duel each other (both have to agree) |
| `kh2sora_feature_bosses` | 1 | Players can spawn Data Roxas and fight him, one fight per server |
| `kh2sora_boss_admins` | -1 | Who can call a boss: -1 = everyone, but only admins on a dedicated server; 0 = everyone; 1 = only admins |
| `kh2sora_sora_level_data` | 99 | Sora's KH2 level in that fight, 1-99 |
| `kh2sora_boss_ring`, `kh2sora_boss_max` | 500, 8 | Radius of the ring in units, 200-3000; most fighters in it, 1-8 |
| `kh2sora_feature_weapons` | 0 | Sora holds Garry's Mod weapons (in testing) |
| `kh2sora_pvp` | 0 | Soras can target and hit other players |
| `kh2sora_hp_max` | 100 | Health of every Sora, 10-999 |
| `kh2sora_feature_music` | 1 | Players may turn KH2's music on for themselves |
| `kh2sora_hp_scale` | 5 | KH2 HP / damage x this = Garry's Mod HP (tuning, not a KH2 value) |
| `kh2sora_ability_aerialrecovery` | 1 | Aerial Recovery equipped. This row and the ability rows below are what a new player starts with; the ability screen changes it per player |
| `kh2sora_ability_combomaster` | 1 | Combo Master equipped |
| `kh2sora_ability_comboplus`, `_aircomboplus`, `_finishingplus`, `_negativecombo` | 1, 1, 1, 0 | Copies equipped, 0-3 |
| `kh2sora_ability_slapshot`, `_dodgeslash`, `_slidedash`, `_guardbreak`, `_flashstep` | 1 | Ground abilities equipped |
| `kh2sora_ability_aerialsweep`, `_aerialspiral`, `_aerialdive`, `_aerialfinish` | 1 | Air abilities equipped |
| `kh2sora_ability_upperslash`, `_horizontalslash`, `_finishingleap`, `_retaliatingslash`, `_counterguard`, `_magnetburst`, `_explosion`, `_vicinitybreak` | 1 | More attack abilities equipped |
| `kh2sora_feature_standin` | 1 | Stock model for Soras on clients without a build |

Your own (client; saved):

| ConVar | Default | What it does |
|---|---|---|
| `kh2sora_character` | sora | `sora` or `roxas` (needs a build with Roxas) |
| `kh2sora_layout` | jp | `jp` = Circle attacks, Cross jumps; `west` = the other way round |
| `kh2sora_camera_auto` | 1 | The KH2 camera swings behind Sora by itself |
| `kh2sora_boss_arena` | 1 | 1 = you see boss fights on the glass platform, 0 = on the normal map |
| `kh2sora_boss_intro` | 1 | A short camera shot of the boss when a fight starts |
| `kh2sora_snd_gain` | 1 | Volume of Sora's sounds, 0-1 |
| `kh2sora_snd_voice` | 1 | Sora's voice lines |
| `kh2sora_music` | 0 | 1 = KH2's music for you (the host's `kh2sora_feature_music` must be 1 too) |
| `kh2sora_music_range` | 12 | How near an enemy must be for the battle music, 3-50 metres (12 = KH2) |
| `kh2sora_gmod_effects` | 0 | 1 = Garry's Mod's own screen effects (red damage flash, bloom and so on) stay on while you are Sora |
| `kh2sora_crown` | 0 | 1 = Sora wears the crown |
| `kh2sora_face` | 1 | Sora's face moves |
| `kh2sora_standin_model` | models/player/kleiner.mdl | Model for Sora players when this PC has no build |
| `kh2sora_cmd_style` | tt0 | Look of the command menu (pick it in the GMODHearts menu) |
| `kh2sora_my_keyblade` | - | Your Keyblade (pick it in the GMODHearts menu) |
| `kh2sora_magic_shortcuts` | fire,blizzard,thunder,cure | The spells on L1 + Triangle, Square, Cross, Circle |

The other `kh2sora_feature_*` switches (drawing and timing details) are for testing; leave them at their defaults.
`kh2sora_debug_*` / `kh2sora_test_*` are developer tools.
