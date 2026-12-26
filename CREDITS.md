# GMODHearts credits

## Made by
**cristinathegamer056**.

## Kingdom Hearts
Kingdom Hearts II Final Mix (c) Disney, developed by Square Enix. Kingdom Hearts is a trademark of Square Enix /
Disney. Fan project, not affiliated with or endorsed by Square Enix or Disney. No game files included: every model,
texture, animation, sound and data table is built on the player's PC from the player's own copy of the game.

## Thanks
- **tvllerr**, *Tears of the Keyblade* (Sora in Tears of the Kingdom): the KH2 params bake (`params_bake`) and the
  workflow GMODHearts was modelled on. `builder/kh2params` is our own rewrite of that params bake: tvllerr's tool was
  the reference we ran and checked our output against, and its `--help` text and one line of its docstrings were seen
  while ours was written. The output layout is tvllerr's design.
- **tvllerr**, *Legend of Kairi* (KH2 Sora in Breath of the Wild, https://github.com/tvllerr/legend-of-kairi, MIT, with
  contributions by the author of GMODHearts): `builder/sorabuild` and the kit's own KH2 tools go back to its builder,
  by way of Dusklight Hearts. Its licence: [kit/licenses/LegendOfKairi-MIT.txt](kit/licenses/LegendOfKairi-MIT.txt).
- **Dusklight Hearts** (KH2 Sora in Dusklight), the author's earlier mod: `builder/sorabuild` is a trimmed copy of its
  builder. Both mods served as references for KH2's behaviour.
- **PHH by YG123**, a Borderlands 2 mod where you play as Sora from KH2: many ideas came from it.
- **nocash** (Martin Korth), *PSX Specifications* (psx-spx): the PlayStation sound chip's rules and its interpolation
  table, from which the voice model `builder/ps2/psvoice.py` was written.
- **OpenKH** (Apache-2.0): KH2 file formats and tools, used by the builder kit.
- The builder kit's other programs, each under its own licence (texts and source links in
  [kit/LICENSES.md](kit/LICENSES.md)): vgmstream and its libraries (FFmpeg, mpg123, libvorbis, Speex, CELT and others), BusyBox-w32
  (Ron Yorston), Python, NumPy, Pillow, the .NET runtime.
- **Cinzel** by Natanael Gama and the Cinzel Project Authors (SIL Open Font License 1.1), the letters of the name look **Stained glass**: `gmodhearts_cinzel.ttf`,
  cut at one weight and renamed. Its licence: [addon/kh2sora/resource/fonts/gmodhearts_cinzel_OFL.txt](addon/kh2sora/resource/fonts/gmodhearts_cinzel_OFL.txt).
- **Zen Antique** by the Zen Antique Project Authors (https://github.com/googlefonts/zen-antique, SIL Open Font License 1.1): the letters in our
  Japanese pictures of the places' names in Twilight Town. Only the pictures are included, not the font.
- **SDL2** 2.32.10 (zlib licence), with HIDAPI by Alan Ott, Signal 11 Software (BSD), linked into the
  controller module `gmcl_kh2pad_win64.dll` (source: `native/kh2pad`).
- **Garry's Mod** by Facepunch Studios. The model and texture compilers (studiomdl, vtex) are Valve's and come with
  the player's own Garry's Mod install; they are not included here. Facepunch's `gmod-module-base` headers are used
  to compile the controller module (not included).
- Research and test tools (not shipped): LuaJIT (offline Lua tests), PCSX2 (PS2 sound reference), Ghidra.

## Made with AI
This project was written with **Claude** (Anthropic), working as a coding agent in Claude Code (Opus and Sonnet
models), directed, tested and reviewed in game by the author. The research (measuring Kingdom Hearts II's behaviour),
the builder, the Lua addon, the controller module and these docs were produced that way. No AI-generated art is
used: everything Sora looks and sounds like is built from the player's own game.
