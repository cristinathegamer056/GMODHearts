<p align="center"><img src="branding/png/gmodhearts-logo-readme.png" alt="GMODHearts" width="800"></p>

# GMODHearts

Play as Sora from Kingdom Hearts II Final Mix in Garry's Mod. It aims to play exactly like the original: speeds,
timings, combos, reach and reactions are read from the game's own data or measured in the game.

**No game files come with this project.** Setup builds the models, textures, animations, sounds and data tables on
your PC from **your own** copy of Kingdom Hearts II Final Mix. Nothing in this repository or its releases is taken
from the game.

> Fan project, not affiliated with or endorsed by Square Enix or Disney. Kingdom Hearts II Final Mix (c) Disney,
> developed by Square Enix. Kingdom Hearts is a trademark of Square Enix / Disney. No game files are included.


## What it adds
- **Sora** as the player: KH2's walk / run, jump, Dodge Roll, hurt reactions (flinch, blow-away), Aerial Recovery
  and death, with KH2's own animations.
- **KH2 combat** with the Keyblade: ground and air combos and finishers picked like KH2 (distance, combo counter,
  equipped abilities), Guard and Reflect.
- **Combat abilities**: on the ground Slapshot, Dodge Slash, Slide Dash, Guard Break, Flash Step, Upper Slash, Finishing Leap
  and Counterguard; in the air Aerial Sweep, Aerial Spiral, Aerial Dive, Aerial Finish, Horizontal Slash, Retaliating Slash and Magnet Burst; and Combo Plus, Air Combo Plus, Finishing Plus, Negative
  Combo and Combo Master. With magic also MP Rage, MP Haste, Leaf Bracer, Berserk Charge and the Fire, Blizzard and Thunder
  Boosts.
- **Support abilities**: Second Chance, Once More, Damage Control, Combo Boost, Air Combo Boost, Defender
  and Item Boost.
- **Finishers** Explosion and Vicinity Break.
- **KH2's ability screen**: all players turn their own abilities on and off, within a number of Ability Points.
- **KH2's command menu and gauges** (health, MP, Drive) on the screen. The menu has **28 looks** to choose from: the
  worlds and places of KH2, and the Kingdom Hearts 1 style.
  A build from the PS2 disc has them too, with the disc's own smaller pictures. If you also have the PC release on this PC,
  Sora's portrait is taken from there in HD.
- **Drive Forms**, with the Drive gauge, Drive orbs and each form's own Keyblades and moves:
  - **Valor Form**: two Keyblades and a higher jump.
  - **Wisdom Form**: shoots magic and glides over the ground with Quick Run.
  - **Limit Form**: the Kingdom Hearts 1 style, with Sonic Blade, Ars Arcanum, Strike Raid and Ragnarok.
  - **Master Form**: two Keyblades, long air combos and Aerial Dodge.
  - **Final Form**: two floating Keyblades and Glide.
  - **Anti Form**: as in KH2 you cannot choose it. Sometimes it comes instead of the form you picked.
- **Roxas** as a second look: his own model, face, portrait and voice on Sora's moves. Each player picks Sora or Roxas in the
  settings, and he stays Roxas in every Drive Form.
- **A boss fight against Data Roxas**, alone or with up to eight Soras in one ring: his moves, The End, Reversal, his two
  Keyblades that fight for you afterwards, and his song if you turned KH2's music on. The fighters see KH2's own stained-glass
  floor in the dark, on any map with enough flat ground, or the normal map if they choose it (setting **Boss arena**).
  Call him from the spawn menu (Q) > **Utilities > GMODHearts > Bosses**. On a dedicated server only admins can, unless the owner allows everyone.
- **A settings screen** in the look of KH2's pause menu, with every option, a search and help, for mouse, keyboard and controller.
- **Magic**: Fire, Blizzard, Thunder and Cure, Magnet and Reflect, each in three levels, with MP and MP Charge.
- **All 24 Keyblades** of KH2, each with its own model, reach, strength, ability and sounds. All players pick their own.
- **Ledge grab**: Sora catches an edge and climbs up. **L3** puts the Keyblade away and takes it out again.
- **Duels**: two Soras agree to a fight, also one built from the PC release against one built from the PS2 disc.
- **Items**: Potion, Hi-Potion, Ether, Elixir, Mega-Potion, Mega-Ether and Megalixir in eight slots.
- **Lock-on** and **KH2's field camera**.
- **KH2's sounds and voices**, the **Keyblade trail, hit sparks and Guard spark**.
- **KH2's music**: field, battle and boss songs, a pair for each world or any song you pick. It is off until you turn it on for yourself. Videos with this music can be claimed.
- **Controllers**: PS5 (DualSense) and PS4 pads through the controller module Setup installs, or keyboard and mouse.
  Xbox pads: **not tested**.
- **Multiplayer**: several Soras on one server, in a game you host or on a dedicated server.

## Requirements
- **Windows**, 64-bit.
- **Garry's Mod** (Steam). The controller module needs the **64-bit** Garry's Mod (`gmod_win64.exe` in its
  folder). If Setup says yours has none, choose the **x86-64** branch (Steam > Garry's Mod >
  Properties > Betas); the addon itself runs on the default branch too. Setup uses Garry's Mod's own model tools
  (`GarrysMod\bin\win64\studiomdl.exe`, `vtex.exe`, installed with the game).
- **Your own Kingdom Hearts II Final Mix**, one of:
  - the PC release, **KINGDOM HEARTS -HD 1.5+2.5 ReMIX-** from the Epic Games Store or Steam (Setup checks the game
    exe and refuses other or modified versions), or
  - the Japanese PS2 disc **KINGDOM HEARTS II FINAL MIX (Japan), SLPM-66675 v1.01**, as an `.iso` image.
- **Free disk space while Setup runs: 13.2 GB with the PC release, 4.9 GB with the PS2 disc.** Setup checks this first. (If Garry's Mod is on another
  drive: 0.6 GB there, the rest where GMODHearts is.) An older `build` folder that is still there counts: Setup uses its room again.
  Afterwards Setup's `build` folder keeps about 8 GB (PC) or 3.5 GB (disc); you may delete it (it never holds files of yours: those are in
  `your-files-kept`, see below; the next Setup then starts from the beginning). The finished addon takes about 500 MB from the PC release
  (185 MB of it music) and about 390 MB from the PS2 disc (126 MB of it music). `Setup.cmd -NoMusic` leaves the music out; adding or
  removing it later builds Sora's data again, which takes a few minutes.
- Nothing else to install: the kit brings its own Python and .NET.

## Install
1. Download the GMODHearts release and the player kit from this repository's Releases page and unpack both into one
   folder of your own with a short path, best `C:\Games\GMODHearts`, so that `Setup.cmd` and the folder `kit` are side by side. Use
   "Extract All...": Setup does not work from inside a zip. GMODHearts already has a small `kit` folder with the licence
   texts: let Windows merge the two. If the kit ends up one folder too deep, Setup finds it there. Do not use `Documents` or the desktop when they belong to
   OneDrive: it would upload up to 13 GB of build files and can lock them (Setup asks first if you do).
2. Close Garry's Mod and double-click **`Setup.cmd`**. (Windows may warn about a file from the internet: "More info" >
   "Run anyway".) It
   - finds Kingdom Hearts II Final Mix in your Epic or Steam libraries or the usual game folders,
   - finds Garry's Mod in your Steam libraries (if it cannot find a game, it asks you to drag the folder into its window),
   - builds Sora's data from your game,
   - makes Garry's Mod's models, textures, sounds and effects from it (both steps together took 22 to 26 minutes on our PC),
   - copies the finished addon into `GarrysMod\garrysmod\addons\kh2sora`, and
   - ends with `Setup done: GMODHearts built into <folder>`. Every path it wrote is listed in `build\setup.log`.
3. Options, if Setup cannot find something or you want another source:

       Setup.cmd -KH2 "<KINGDOM HEARTS -HD 1.5+2.5 ReMIX- folder>"
       Setup.cmd -PS2Iso "<path to>\KH2FM.iso"
       Setup.cmd -GMod "<...\steamapps\common\GarrysMod>"
       Setup.cmd -NoMusic         (leave KH2's music out)
       Setup.cmd -WhatIf          (print what it would do, write nothing)

   Exit code 0 = done, 1 = a step failed, 2 = something is missing; the message says what to do.
   Setup also installs the controller module, `GarrysMod\garrysmod\lua\bin\gmcl_kh2pad_win64.dll`. It never overwrites
   a file of that name that is not from GMODHearts, and says so if your Garry's Mod has no 64-bit version.
4. Start Garry's Mod, open the spawn menu (Q) > **Utilities > GMODHearts** and press **Become Sora**.

What Setup touches: it only **reads** your Kingdom Hearts install or disc image. It writes the build folder next to
Setup, the `kh2sora` folder in your Garry's Mod `addons` and the controller module in `lua\bin`. Nothing is uploaded anywhere.
- It never writes through a link (junction), and it never deletes or replaces a file that is not its own.
  `addons\kh2sora\gmodhearts-setup.txt` lists every file it installed. Your own files in `addons\kh2sora` stay; if you
  changed one of Setup's files, the next Setup puts its own back and keeps a copy of yours in the folder
  `your-files-kept` next to `Setup.cmd`.
- Garry's Mod's model tool can only write into `garrysmod\models`, so Setup makes a folder `garrysmod\models\kh2sora` for
  a few minutes. It also collects the new files in `garrysmod\gmodhearts-new` before it swaps them in. Both are removed
  at the end. If Setup was stopped just then, the next Setup removes them, or you may delete them. If you have a folder
  of one of these names of your own, Setup stops and asks you to move it.
- With `-Work "<folder>"` the build files go somewhere else. Setup stops if that folder already holds a `kh2` folder (an
  OpenKH extract, for example) that it did not make.

**Update**: unpack the new release over the old one and run `Setup.cmd` again (it rebuilds what changed).
**Uninstall**: delete `GarrysMod\garrysmod\addons\kh2sora` and
`GarrysMod\garrysmod\lua\bin\gmcl_kh2pad_win64.dll` (other files in `lua\bin` belong to other mods), then the
folder you unpacked (look into `your-files-kept` first). If there is a `garrysmod\models\kh2sora` with a file
`gmodhearts-build.txt` in it, delete that too.

## Controls
The PS5 buttons follow KH2's Japanese layout: Circle attacks, Cross jumps. For the Western way type `kh2sora_layout west`
in the console: it swaps Circle and Cross everywhere in these tables. The keyboard column is Garry's Mod's normal keys.

**Moving and fighting**

| Action | PS5 pad | Keyboard + mouse |
|---|---|---|
| Move | Left stick | W A S D (hold Alt to walk) |
| Look around | Right stick | Mouse |
| Camera behind Sora | R3 | - |
| Jump (hold for higher) | Cross | Space |
| Attack | Circle (Attack chosen in the command menu) | Left mouse button |
| Dodge Roll while moving, Guard while standing | Square | Shift |
| Recover in the air after a big hit | Cross | Space |
| Lock on / let go | R1 | Right mouse button |
| Next target | Hold R2, flick the right stick | Hold the right mouse button, flick the mouse |

**Command menu, forms, magic, items**

| Action | PS5 pad | Keyboard + mouse |
|---|---|---|
| Move in the command menu | D-pad Up / Down | Mouse wheel |
| Choose | Circle | Left mouse button |
| Open a page (Magic, Items, Drive) / go back | D-pad Right / D-pad Left or Cross | Left mouse button / Space |
| Drive into a form, or Revert | Drive in the command menu | the same, or a key for `kh2sora_drive_menu` |
| Cast a spell at once | Hold L1 + Triangle (Fire), Square (Blizzard), Cross (Thunder), Circle (Cure) | Hold a key for `+kh2sora_shortcut` + 1, 2, 3, 4 |
| Quick Run | Square (hold) | Shift (hold) |
| Glide | Square in the air (hold) | Shift in the air (hold) |
| Aerial Dodge | Cross again in the air | Space again in the air |
| Upper Slash, Horizontal Slash, Finishing Leap, Retaliating Slash | Square during the combo, or while sent flying | Shift |
| Climb up from a ledge / let go | Left stick forward / Cross | W / Space |
| Keyblade away / out | L3 | a key for `kh2sora_sheath` |
| Ask for a duel or accept / decline | Triangle / D-pad Down | E / R |
| Limit follow-up attacks | Triangle | E |
| Ability screen | OPTIONS | `kh2sora_abilities`, or the button in the GMODHearts menu |
| Choose your items and your Keyblade | Create (L1 / R1 changes the page) | `kh2sora_items_menu`, or the button in the GMODHearts menu |

Some commands have no key of their own. Give them one in the console, for example:

    bind g kh2sora_drive_menu
    bind v +kh2sora_shortcut

**Xbox pads are not tested**: nobody has tried one yet. They should work with the buttons in the same places (A for Cross,
B for Circle, X for Square, Y for Triangle, LB / RB / RT for L1 / R1 / R2, View for Create, Menu for OPTIONS). If you try
one, please tell us how it goes.

With a pad through Garry's Mod / Steam Input, set `joystick 0` while you play Sora (the addon reads the pad itself and
says so once in the console: `JOY warning: joystick=1 while Sora (set joystick 0)`).

## The GMODHearts menu
Open the spawn menu (Q) > **Utilities > GMODHearts**. Here you become Sora and choose your Keyblade, your abilities, your items and
the music. The button **Open GMODHearts settings** there (or OPTIONS held for half a second) opens a screen with every option and a
search: the look of the command menu, your spell shortcuts, sound, controls and more. The host or an admin also sets the health, the
Dodge Roll level, the Drive gauge, the level of each form, the spell level, the most MP, the Ability Points and how often an item can be
used there, and switches features on and off.

How it works in short:
- **Drive**: hit enemies and pick up Drive orbs to fill the gauge. Valor and Wisdom cost 3 bars, Limit and Master 4, Final 5.
  A form ends when its own gauge is empty, or when you pick Revert. Higher form levels also give normal Sora the form's
  ability, one step weaker: High Jump (Valor), Quick Run (Wisdom), Aerial Dodge (Master), Glide (Final).
- **Magic**: a spell costs MP. When the MP is gone, MP Charge fills it up again and you cannot cast until it is full.
- **Items**: you start with three Potions. Each slot can be used once per life and is filled again when you respawn.

## Multiplayer
- **All players build Sora from their own Kingdom Hearts II**, with Setup on their own PCs. Builds are never sent over the
  network: each player's game reads the models, sounds and tables of its own build. Use the same GMODHearts version.
- A player whose build differs from the server's can play. Builds from
  the PC release and from the PS2 disc were tested together, both ways round. If a build does not match (another GMODHearts version, for example), that
  player's own swings show a little late, and a line in the chat says so (once per map).
- Hosts: set `sv_allowdownload 0` (`cfg\listenserver.cfg` for your own game, `server.cfg` on a dedicated server). The addon never
  sends built files, but a modified client may be able to ask the engine for files (not tested). It also stops direct downloads
  of custom maps and other content, and may stop FastDL (`sv_downloadurl`): Valve's instructions pair that with 1 (not tested).
- A player **without** a build can join too, but sees Sora players as a normal Garry's Mod character (Kleiner;
  `kh2sora_standin_model` picks another).
- **Duels**: two Soras with the Keyblade out stand close together; one asks, the other accepts (see Controls; in chat `!accept`,
  `!decline` and `!surrender`). `kh2sora_pvp 1` lets Soras always hit other players (default 0).
- **Please do not share built files or upload them anywhere** (Workshop, FastDL, file hosts). They are made from the
  game's data.

**Dedicated server**
1. The server needs a complete build too. Without one, Sora works there for nobody, also not for players who have a build;
   the server's console and the chat say so.
2. Run Setup on your own PC with your own Kingdom Hearts II. Then copy your finished `garrysmod\addons\kh2sora` folder into the
   server's `garrysmod\addons` folder and restart the server. This is for your own server only: do not put the folder on
   FastDL or the Workshop.
3. Put the server settings below into `server.cfg`, for example `kh2sora_pvp 1`.

The server does not need the controller module. Tested with a Windows server and three players; Linux servers are not tested.

## Settings (console variables)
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

## Troubleshooting
Garry's Mod's console (`~`) shows every GMODHearts line with the prefix `kh2sora:`. The full table of messages,
their causes and fixes is in [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md). The common ones:

- Sora is an ERROR model or Kleiner (`BECOME 1 model=kleiner fallback=1`): this PC has no build. Run `Setup.cmd`.
- No attacks (`combat: no combo data (gen/combat.lua missing): no attacks`), no effects (`FX no data (run Setup)`),
  silent (`SOUND off (no gen/sounds.lua; run Build-KH2 + Convert-Sora)`): the build is missing or incomplete. Run
  `Setup.cmd` again.
- Setup stops with `KH2 not found:`: pass your install folder with `-KH2`. `unsupported KH2 exe` / `unsupported PS2
  disc:`: that game version is not supported (modded exe, another region or disc version).

## Known issues
- A few minor frame-pacing differences between Sora's drawn pose and his position at high frame rates (under one
  KH2 frame).
- Sora's mover does not know moving platforms, conveyors or wind; crouching under low openings is not supported.
- Guard: being pushed while guarding and guarding on stairs are not yet checked against KH2.
- Garry's Mod weapons in Sora's hands are still in testing (off by default).
- Not in this release: summons, the story fight against Roxas, KH2's other bosses and its enemies.
- Xbox pads and Linux servers are not tested.

## Credits
- Made by **cristinathegamer056**.
- Kingdom Hearts II Final Mix (c) Disney, developed by Square Enix. Kingdom Hearts is a trademark of Square Enix /
  Disney. Fan project, not affiliated with or endorsed by Square Enix or Disney. No game files included.
- **tvllerr** (*Tears of the Keyblade*): the KH2 params bake and workflow GMODHearts was modelled on. Our
  `builder/kh2params` is a rewrite of tvllerr's `params_bake`, which was the reference we ran and checked our output
  against (its `--help` text and one docstring line were seen).
- **tvllerr**'s **Legend of Kairi** (MIT; our builder goes back to it) and **Dusklight Hearts**, the author's earlier KH2
  Sora mod (the builder came by way of it), and **PHH by YG123** (Borderlands 2), where many ideas came from.
- **OpenKH** and the builder kit's programs, each under its own licence: see [CREDITS.md](CREDITS.md) and
  `kit/LICENSES.md`. **SDL2** (zlib) in the controller module. **Garry's Mod** by Facepunch Studios (studiomdl / vtex
  come from your own install, not included).

Full list: [CREDITS.md](CREDITS.md).

## Made with AI
This project was written with **Claude** (Anthropic), working as a coding agent in Claude Code (Opus and Sonnet
models), directed, tested and reviewed in game by the author. The research (measuring Kingdom Hearts II's behaviour),
the builder, the Lua addon, the controller module and these docs were produced that way. No AI-generated art is used.

## License
**MIT**, Copyright (c) 2026 cristinathegamer056 (see `LICENSE`). The license covers this project's own code and docs
only. It grants no rights to Kingdom Hearts, Disney or Square Enix, to the builder kit's programs (they keep their
own licences) or to anything the builder makes from your game.
