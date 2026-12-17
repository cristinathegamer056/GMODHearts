# Third-party code for native modules

The sources live in this folder but are NOT in git (`.gitignore`). `tools\Get-PadDeps.ps1` fetches exactly these
versions (it checks the SDL2 archive's SHA-256 and the gmod-module-base commit). Download approved by the user on
2026-12-08, into `this folder` only.

| what | version | from | license | used for |
|---|---|---|---|---|
| SDL2 | 2.32.10 (`release-2.32.10`), source archive `SDL2-2.32.10.tar.gz`, SHA-256 `5f5993c530f084535c65a6879e9b26ad441169b3e25d789d83287040a9ca5165` | https://github.com/libsdl-org/SDL/releases/download/release-2.32.10/SDL2-2.32.10.tar.gz | zlib (`SDL2-2.32.10/LICENSE.txt`) | GameController API (DualSense via HIDAPI). Linked **statically** into `gmcl_kh2pad_win64.dll`; no SDL2.dll is shipped. |
| gmod-module-base | branch `development`, commit `e0156e5f96cd0bad8eed738f0d20e2c9a14b2a0d` (2023-10-27) | https://github.com/Facepunch/gmod-module-base | no license file in the repo; Facepunch's official headers for binary module authors. Used at compile time only, never redistributed. | `include/GarrysMod/Lua/*.h` (ILuaBase interface) |

zlib license note for releases: SDL2's license does not require attribution in a binary, but a release should still
credit "SDL2 (zlib license)" in its README.
