# GMODHearts troubleshooting

Every GMODHearts message in Garry's Mod's console starts with `kh2sora:`. To keep a copy of the console, start
Garry's Mod with the launch option `-condebug`: it writes `garrysmod\console.log`. Setup's own messages are in its
window and in `build\setup.log`.

## In Garry's Mod

| Console line | Cause | Fix |
|---|---|---|
| `BECOME 1 model=kleiner fallback=1` (Sora shows as Kleiner or an ERROR model) | This PC has no GMODHearts build (no `models\kh2sora\sora_body.mdl` in the addon). | Run `Setup.cmd`, restart Garry's Mod. |
| `GMODHearts is not built on this server yet, ...` or `The GMODHearts build on this server is incomplete ...` (players read `This server has no GMODHearts build ...` in the chat) | The server has no complete build: Sora does not work there for anyone. | Run `Setup.cmd` on the server, or copy the `addons\kh2sora` folder you built on your own PC to it; restart the server. |
| `combat: no combo data (gen/combat.lua missing): no attacks` | The build has no combo table. | Run `Setup.cmd` again. |
| `FX no data (run Setup)` | No effects table (`gen/fx.lua`) in your build: no trail, sparks or Guard spark. | Run `Setup.cmd` again. |
| `FX no gen/blade.lua: no trail, no hit spark (run Setup)` | The build lacks the Keyblade's blade table. | Run `Setup.cmd` again. |
| `SOUND off (no gen/sounds.lua; run Build-KH2 + Convert-Sora)` | The build has no sound table: Sora is silent. | Run `Setup.cmd` again. |
| `SOUND off (files missing in sound/kh2sora)` | The sound table is there but its sound files are not. | Run `Setup.cmd` again; do not move files out of the addon. |
| `PARTS no kh2sora/gen/scalekeys.lua: KH2 bone scale off (run tools\Convert-Sora.ps1)` | The build lacks KH2's animated bone scale: Sora's pose is slightly off. | Run `Setup.cmd` again. |
| `JOY warning: joystick=1 while Sora (set joystick 0)` | Garry's Mod's own joystick layer reads the pad a second time. | Type `joystick 0` in the console. |
| `GEN differ rel=... here=... server=...` | Your build's table differs from the server's (another game version, a PS2 build, or another GMODHearts version). That table is not predicted on your side; play goes on. | Nothing needed; for the smoothest play build from the same game version and the same GMODHearts version as the server. |
| Chat: `Your GMODHearts build is not the same as this server's ...` (console `BUILD own=differ`) | You and the server built from different versions. Your own swings show a little late; the rest works. | Ask the server's owner which version he uses, then run `Setup.cmd` again with that one. |
| Chat: `Your GMODHearts build has no Sora model ...` (console `BUILD own=nomodel`) | `models\kh2sora\sora_body.mdl` is missing on this PC: Sora players are drawn as a stock model. | Run `Setup.cmd` again, restart Garry's Mod. |
| Chat: `Your PC has no GMODHearts build ...` / `Your GMODHearts build is incomplete ...` (console `BUILD own=missing` / `half`) | Setup was not run on this PC, or files are missing. | Run `Setup.cmd`, restart Garry's Mod. |
| `GEN missing rel=...` | Your PC has no build: no prediction for that table. | Run `Setup.cmd`. |
| `no local build: stand-in model for Sora players (...)` | Your PC has no build: Sora players are drawn as a stock model. | Run `Setup.cmd` to see Sora. |

## Setup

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
| `... did not work. The last messages were:` | A step failed; the lines under it say why, with what to do. | Start Setup again: finished parts are kept. Every detail is in `build\setup.log`. |

## Still stuck
Open an issue with the console lines starting `kh2sora:` (and `build\setup.log` for Setup problems). Please do not
attach built files (models, sounds, `gen\*.lua`): they are made from the game's data.
