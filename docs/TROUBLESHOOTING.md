# GMODHearts troubleshooting

Every GMODHearts message in Garry's Mod's console starts with `kh2sora:`. To keep a copy of the console, start
Garry's Mod with the launch option `-condebug`: it writes `garrysmod\console.log`. Setup's own messages are in its
window and in `build\setup.log`.

"Message" below = what GMODHearts tells a player in the game: in a box above the command menu, or in the chat when that box
cannot be shown (`kh2sora_chat_up 0` = always in the chat). The console has it too, as `kh2sora: MESSAGE ...`.

## In Garry's Mod

| Console line | Cause | Fix |
|---|---|---|
| `BECOME 1 model=kleiner fallback=1` (Sora shows as Kleiner or an ERROR model) | This PC has no GMODHearts build (no `models\kh2sora\sora_body.mdl` in the addon). | Run `Setup.cmd`, restart Garry's Mod. |
| `GMODHearts is not built on this server yet, ...` or `The GMODHearts build on this server is incomplete ...` (players get the message `This server has no GMODHearts build ...`) | The server has no complete build: Sora does not work there for anyone. | Run `Setup.cmd` on the server, or copy the `addons\kh2sora` folder you built on your own PC to it; restart the server. |
| `BOSS axel none (no gen/boss_axel.lua in this server's build: run Setup.cmd again)` | The build of this game or server has no Data Axel (`BOSS sephiroth none`: no Sephiroth): he is not on the page **Boss battles**. Everything else, Data Roxas too, works without him. | Run `Setup.cmd` again. If Setup says at its end that he could not be made, follow that line. |
| `COSTUME no wi in this PC's build: drawn as normal Sora (run Setup again)` (or `nm`, `xm`, `tr`) | Your build is from before the costumes, or this one could not be made; a player who wears it is drawn in Sora's normal clothes. Everything else works. | Get the newest GMODHearts, run `Setup.cmd` and restart Garry's Mod. If Setup itself says that a costume is missing, one of its files in your Kingdom Hearts II is changed (by a mod, for example) or incomplete: let the Epic Games Launcher (**Manage > Verify**) or Steam (**Properties > Installed Files > Verify**) repair the game first, then delete the `build` folder and run `Setup.cmd` again. Which file it is: look before you delete `build`, in `build\kh2.work\logs\_kh2costumes.log`, at the lines that start with `DIFF` or `NOT FOUND` (from a PS2 disc: in `build\kh2-ps2.work\logs\build-kh2.log`, the line `not on this disc or not the original files`). |
| `HUD costume portraits wi: ...: Sora's are shown for it` | This costume's pictures for the health bar are missing. | Run `Setup.cmd` again. |
| `combat: no combo data (gen/combat.lua missing): no attacks` | The build has no combo table. | Run `Setup.cmd` again. |
| `FX no data (run Setup)` | No effects table (`gen/fx.lua`) in your build: no trail, sparks or Guard spark. | Run `Setup.cmd` again. |
| `FX no gen/blade.lua: no trail, no hit spark (run Setup)` | The build lacks the Keyblade's blade table. | Run `Setup.cmd` again. |
| `SOUND off (no gen/sounds.lua; run Build-KH2 + Convert-Sora)` | The build has no sound table: Sora is silent. | Run `Setup.cmd` again. |
| A Drive Form works, but Sora keeps his normal clothes; `PARTS form ... body=1` | Another addon stops GMODHearts from drawing the form. 1.3.0 steps in where it can; a line `DRAWHOOK ...` names the hook and its file. | Update to 1.3.0. If it still happens, switch your other addons off, restart, then switch them on again a few at a time to find the one. Please tell us its name. |
| The same, with `PARTS form ... body=0` | The form's model is not in your build. | Run `Setup.cmd` again. |
| `SOUND off (files missing in sound/kh2sora)` | The sound table is there but its sound files are not. | Run `Setup.cmd` again; do not move files out of the addon. |
| `PARTS no kh2sora/gen/scalekeys.lua: KH2 bone scale off (run tools\Convert-Sora.ps1)` | The build lacks KH2's animated bone scale: Sora's pose is slightly off. | Run `Setup.cmd` again. |
| The buttons of a PlayStation controller are mixed up, or the controller acts like a keyboard and mouse (Windows) | Steam Input is on for it: Steam turns it into keys and mouse, so our controller module does not get the buttons as they are. | Switch **Steam Input** off for PlayStation controllers in **Steam > Settings > Controller**, then start Garry's Mod again. Not on a Steam Deck: see **Steam Deck and Linux** below. |
| `JOY warning: joystick=1 while Sora (set joystick 0)` | Garry's Mod's own joystick layer reads the pad a second time. | Type `joystick 0` in the console. |
| Message: `If your controller does nothing, type  joystick 1  in the console.` (Linux only) | `joystick` is 0; Garry's Mod may not read your pad then. | If your controller works, nothing. Else type `joystick 1`. |
| `PAD hint: keys or the mouse come in, but no controller. ...` | Steam turns your controller into keys and a mouse. | In Steam's controller settings for Garry's Mod choose a **Gamepad** layout. On a real keyboard ignore it. |
| `PAD way=engine ...`, `PAD found: read through Garry's Mod ...` | The controller module is not there (Steam Deck, Linux, 32-bit Garry's Mod), so GMODHearts reads the pad through Garry's Mod itself. | Nothing needed. If buttons or sticks are wrong, see **Steam Deck and Linux** below. |
| `GEN differ rel=... here=... server=...` | Your build's table differs from the server's (another game version, a PS2 build, or another GMODHearts version). That table is not predicted on your side; play goes on. | Nothing needed; for the smoothest play build from the same game version and the same GMODHearts version as the server. |
| Message: `Your GMODHearts build is not the same as this server's ...` (console `BUILD own=differ`) | You and the server built from different versions. Your own swings show a little late, and what is new in the server's version may be missing on your PC. | Ask the server's owner which version he uses, then run `Setup.cmd` again with that one. |
| Message: `Your GMODHearts build has no Sora model ...` (console `BUILD own=nomodel`) | `models\kh2sora\sora_body.mdl` is missing on this PC: Sora players are drawn as a stock model. | Run `Setup.cmd` again, restart Garry's Mod. |
| Message: `Your GMODHearts build has no Data Axel, so you see a stand-in ...` (console `BUILD own=noboss boss=axel`; the same for any other boss) | Your build is from before this boss, or he could not be made. You see a stand-in figure, and you cannot see or hear the attacks that hurt you. | Get the newest GMODHearts, run `Setup.cmd`, restart Garry's Mod. If Setup says at its end that the boss could not be made, follow that line. |
| `gm_twilight_town` is not in Garry's Mod's list of maps | Your GMODHearts is older than the map. | Get the newest GMODHearts, run `Setup.cmd`, restart Garry's Mod. |
| A sign and a message: `Run Setup to see Twilight Town. ...` | Your build has no Twilight Town, or not the same one as the server. You stand on a plain floor; you can still play. | Run `Setup.cmd` again and restart Garry's Mod. If the message says that yours is not the same as the server's, ask the owner which version he uses. |
| `The GMODHearts build on this server has no Twilight Town ...` (on your own PC: `... on this PC ...`) | The build of the server or host is older than the map, or was not finished: everyone stands on the plain floor. | Run Setup again, for a server copy the finished `addons\kh2sora` folder to it again, then restart it. |
| On the screen or in a message: `... Run Setup to see the rest of the town.` | Your build does not have the place behind this way, or not the same one as the server. The way is closed for you; the rest of the town works. | Run `Setup.cmd` again and restart Garry's Mod. |
| On the screen: `This way is closed right now.` | A boss fight is going on close by, or the place behind this way is missing in the server's or host's build. | Wait until the fight is over. If there is none, the owner runs Setup again; for a server copy the finished `addons\kh2sora` folder to it again, then restart it. |
| Message: `There is no room at the other side of this door just now. ...` | Other players or props stand where you would arrive. | Wait a moment, or ask them to step aside. |
| `TOWN no pictures ...`: Twilight Town is there, but in plain colours | The pictures could not be made or are missing. | Run `Setup.cmd` again and follow the line about Twilight Town at its end, if there is one. |
| Message: `The game may run slower this time. ...` (console `JIT client place for fast code: none, ...`) | Garry's Mod found no room for its fast code at this start. That is bad luck, not a broken build. GMODHearts looks for room again every 30 seconds. | If it lags, close Garry's Mod and start it again: that can help. |
| Message: `Dodge Roll is off in your saved abilities. ...` | Older versions could switch it off by themselves. | Put it on again on the ability screen (press OPTIONS shortly, or **Abilities** in the GMODHearts settings). |
| Message: `Not enough Ability Points for all you had on ...` | This server allows fewer Ability Points than your abilities need. | Choose the ones you want on the ability screen. The host can raise **Ability Points** (settings, page **Gameplay**). |
| Message: `Your PC has no GMODHearts build ...` / `Your GMODHearts build is incomplete ...` (console `BUILD own=missing` / `half`) | Setup was not run on this PC, or files are missing. | Run `Setup.cmd`, restart Garry's Mod. |
| `GEN missing rel=...` | Your PC has no build: no prediction for that table. | Run `Setup.cmd`. |
| `no local build: stand-in model for Sora players (...)` | Your PC has no build: Sora players are drawn as a stock model. | Run `Setup.cmd` to see Sora. |

## It lags
Try these in this order, one at a time:
1. **Switch your other addons off to test** (Garry's Mod's main menu > **Addons**; move folders you put into `garrysmod\addons` yourself out of it
   for the test). If it runs well then, switch them on again a few at a time until you find the one.
2. **Use the 64-bit Garry's Mod**: Steam > Garry's Mod > Properties > Betas > `x86-64`.
3. Check that **More room for fast code** is on (GMODHearts settings > **Screen and controls**).
4. In boss fights, switch off **Shadows in the boss arena** (same page). It helps most with many players.
5. **Close Garry's Mod and start it again.** Now and then one start is slower than the next.

**On the map gm_twilight_town:** switch off **Shadows in Twilight Town**, then **Soft glow in Twilight Town**, then **Sun and smoke in Twilight Town** (same page). Each works
at once.

**Steam Deck and Linux:** we have not tested them. One player told us that GMODHearts runs on a Steam Deck, sometimes well and sometimes slowly, from one start to
the next. **The Deck has its own Setup:** `GMODHearts-...-SteamDeck.tar.gz` on the release page makes Sora on the Deck itself (extract it in Desktop Mode, then double-click **GMODHearts Setup**). If it stops, send us `setup.log` from its folder. **To take your Sora from a Windows PC to your own Deck instead:** after Setup, press **Copy for my Steam Deck** in its window (or type `Setup.cmd -Deck "E:\"`) and choose a USB stick or SD card. In the
Deck's Desktop Mode open the folder on it and double-click **Copy GMODHearts to this Deck**. If a double-click does nothing, see `READ-ME-FIRST.txt` beside it, way 2. The copy is made from your own game: please do not share it.
**Its controls:** GMODHearts reads the Deck's buttons through Garry's Mod and gives them Kingdom Hearts II's places. We could not try it on a Deck. In Steam's
controller settings for Garry's Mod choose a **Gamepad** layout: with **Keyboard and Mouse** the Deck sends keys, and this cannot work. If the controller still does nothing, type `joystick 1`. Connect a controller before you start Garry's Mod: it may not look for one later. A attacks and B jumps; for the other way
round set **Control scheme** to **Japanese** in the GMODHearts settings, or type `kh2sora_layout_gmod jp`. While you are Sora, Garry's Mod's own controller buttons (weapon switch, spawn menu) rest: put those keys on the Deck's back buttons in
Steam. The Menu button always opens Garry's Mod's menu. For the GMODHearts settings hold **L1** and press **View**; **Abilities** is in there too. View alone is the item menu.
**With Proton:** the copy for your Deck brings our controller file along (`garrysmod/lua/bin/gmcl_kh2pad_win64.dll`) if your PC has it. It is only used when you choose, in Steam for Garry's Mod, a Proton version (**Properties > Compatibility**)
and **x86-64** (**Properties > Betas**), with a **Gamepad** layout. We have not tested it on a Deck; one player told us that the controls feel better. Without Proton everything works as described above. If it goes wrong, untick the box under **Compatibility**.
If something is wrong, type `kh2sora_debug_pad 1`, hold the button or stick for a second, and send us the console lines with `PAD raw`. `kh2sora_debug_nopad 1` gives you Garry's
Mod's own controls back until you restart the game.

## Setup
Setup's window says the same as the lines below in a few plain words, with a button for what to do. **Show details** and **Open setup.log** show every line.

| In the window | Cause | Fix |
|---|---|---|
| No window opens, only text | Windows could not open it (a PC with strict rules, for example). | Nothing to do: Setup works the same as text. `Setup.cmd -Console` starts it that way. |
| `Setup ended before it was done` | Something closed Setup: a restart, a log-off, an antivirus or another program. | **Try again**: finished parts are kept. If it happens again, look into the quarantine of your antivirus. |
| `Your Sora was made from your PS2 disc` | An update found the PC game, but not the disc image of last time. | Choose the image again, or **Use the PC game now**. |
| `This folder is in OneDrive` | OneDrive would upload the build files and can lock them. | Move the GMODHearts folder to `C:\Games\GMODHearts`. |
| `Another program holds a file` | A virus scanner, a backup or Explorer's preview has a file of the installed addon open. | Close it or wait a moment, then **Try again**. |
| It is silent | The sounds are taken from your game in the first seconds; they are off, or could not be taken. | **Sound on / off** at the top right. Setup works without them. |

| Message | Cause | Fix |
|---|---|---|
| `KH2 not found: ...` | Setup found no Kingdom Hearts HD 1.5+2.5 install, or the folder you gave is not one. | Pass the install folder: `Setup.cmd -KH2 "<folder>"` (the folder that holds `KINGDOM HEARTS II FINAL MIX.exe`), or a disc image with `-PS2Iso`. |
| `unsupported KH2 exe: ...` | The exe is not the Steam or Epic release Setup knows (modded, patched or another version). | Restore the original exe (Steam: verify the game files; Epic: verify). |
| `unsupported PS2 disc: ...` | The image is not KINGDOM HEARTS II FINAL MIX (Japan) SLPM-66675 v1.01, or it is damaged. | Use that disc's image (`.iso`, 2048-byte sectors). |
| `The disc image was not found: ...` | The `-PS2Iso` path does not exist. | Check the path. |
| `Give -KH2 (the PC game) or -PS2Iso (your disc image), not both` | Both sources were given. | Give one. |
| `Garry's Mod not found: ...` | Setup found no Garry's Mod in your Steam libraries, or the folder you gave is not one. | `Setup.cmd -GMod "<...\steamapps\common\GarrysMod>"` (Steam: right-click Garry's Mod > Manage > Browse local files). |
| `Setup cannot find its other files` | `Setup.cmd` was started inside the zip. | Unzip everything first ("Extract All..."), then start it in the new folder. |
| `... holds files that GMODHearts did not make` | Setup needs a folder name that something else already uses (an OpenKH extract named `kh2`, for example). Nothing was changed. | Start Setup from a folder of its own, for example `C:\Games\GMODHearts`, or give another one with `-Work`. For `garrysmod\models\kh2sora`: move that folder away. |
| `... is a link to somewhere else` | A folder Setup writes into is a junction or symbolic link. | Remove the link (not the folder behind it), then start Setup again. |
| `The folder's path is too long` | Windows' 260 letter limit. | Move the folder to `C:\Games\GMODHearts`. |
| `The builder kit is missing or not complete` | The kit is not next to `Setup.cmd`, or an antivirus removed a file. | Unzip the kit again so that the folder `kit` is next to `Setup.cmd`; check the antivirus' quarantine. |
| `The builder kit is in the wrong place: ...` | The kit was unzipped beside the GMODHearts folder, not into it. | Move what is in the folder Setup names into the `kit` folder it names. |
| `Garry's Mod is running` | Files in use cannot be replaced. | Close Garry's Mod, start Setup again. |
| `(Twilight Town could not be made: ...` or `(Twilight Town: ... could not be made ...`, at the end | A file of the town is missing or changed in your game (by a mod, for example), the drive was full, or an antivirus held a file. All the rest is installed and works. | Does the line say that the drive was full? Free some space. Otherwise check your game's files (Steam: verify; Epic: verify) or your disc image. Then delete the `build` folder and start Setup again. |
| `... did not work. The last messages were:` | A step failed; the lines under it say why, with what to do. | Start Setup again: finished parts are kept. Every detail is in `build\setup.log`. |

## Still stuck
Open an issue with the console lines starting `kh2sora:` (and `build\setup.log` for Setup problems). Please do not
attach built files (models, sounds, `gen\*.lua`): they are made from the game's data.
