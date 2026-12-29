# GMODHearts Setup for the Steam Deck: third-party programs and their licences

The folder `kit` holds the programs that the Setup runs on your Steam Deck to build Sora from **your own** copy of Kingdom
Hearts II Final Mix. It holds no game files. Each program keeps its own licence; the full texts are in `kit/licenses/`.
GMODHearts' own MIT licence covers only the rows marked GMODHearts.

| Part (folder in the kit) | Licence | Text | Where it comes from / source code |
|---|---|---|---|
| OpenKH 26.08.26 (`tools/*/OpenKh.*.dll`, `openkh/`), file name lists (`tools/kh2pick/resources/`) | Apache-2.0 | licenses/OpenKH-Apache-2.0.txt + licenses/OpenKH-NOTICE.txt | https://github.com/OpenKH/OpenKh/tree/7a3b945c538d32c6a285128c98aefba093f52ceb |
| Xe.BinaryMapper 1.5.2, Xe (OpenKH's helpers) | MIT | licenses/Xe.BinaryMapper-MIT.txt | https://github.com/Xeeynamo/Xe.BinaryMapper |
| YamlDotNet 16.3.0 | MIT | licenses/YamlDotNet-MIT.txt | https://github.com/aaubry/YamlDotNet/tree/v16.3.0 |
| Crc32.NET 1.2.0 | MIT | licenses/Crc32.NET-MIT.txt | https://github.com/force-net/Crc32.NET |
| Iconic.Zlib.Netstandard 1.0.0 (a port of DotNetZip's zlib) | MIT, on code under Ms-PL and zlib | licenses/Iconic.Zlib-MIT.txt + licenses/MS-PL.txt + licenses/Iconic.Zlib-zlib.txt | https://github.com/HelloKitty/Iconic.Zlib.Netstandard |
| .NET 8 runtime 8.0.32 for Linux (`dotnet/`) | MIT | licenses/dotnet-linux-LICENSE.txt + licenses/dotnet-linux-ThirdPartyNotices.txt | https://github.com/dotnet/runtime/tree/v8.0.32 |
| System.Drawing.Common 8.0.4, Microsoft.Win32.SystemEvents 8.0.0 (`tools/`), where a tool brings them along | MIT | licenses/dotnet-linux-LICENSE.txt | https://github.com/dotnet/winforms + https://github.com/dotnet/runtime |
| Python 3.12.10 (`python/`), the build of python-build-standalone 20250529 | PSF-2.0 and the licences it lists | licenses/Python-LICENSE.txt | https://github.com/astral-sh/python-build-standalone/releases/tag/20250529 |
| Libraries inside that Python: OpenSSL 3, SQLite, Tcl/Tk 8.6, libX11, libxcb, libXau, Berkeley DB, bzip2, liblzma, zlib, expat, libffi, libuuid, mpdecimal, ncurses, libedit | their own, all free to pass on | licenses/python-bdb.txt + licenses/python-bzip2.txt + licenses/python-expat.txt + licenses/python-libX11.txt + licenses/python-libXau.txt + licenses/python-libedit.txt + licenses/python-libffi.txt + licenses/python-liblzma.txt + licenses/python-libuuid.txt + licenses/python-libxcb.txt + licenses/python-mpdecimal.txt + licenses/python-ncurses.txt + licenses/python-openssl-3.txt + licenses/python-sqlite.txt + licenses/python-tcl.txt + licenses/python-zlib.txt | the versions and sources: https://github.com/astral-sh/python-build-standalone/blob/20250529/pythonbuild/downloads.py |
| NumPy 2.5.3 with OpenBLAS (`python/lib/python3.12/site-packages/`) | BSD-3-Clause and the licences it lists (its compiler runtime is GPL-3.0 with the GCC runtime exception) | licenses/numpy-LICENSE.txt | https://github.com/numpy/numpy/tree/v2.5.3 |
| Pillow 12.3.0 (`python/lib/python3.12/site-packages/`) | MIT-CMU (HPND) and the licences it lists | licenses/pillow-LICENSE.txt | https://github.com/python-pillow/Pillow/tree/12.3.0 |
| vgmstream r2117 (`vgmstream/vgmstream-cli`), built by us from its source with the Vorbis decoder alone: `tools/deck/mkvgmstream.sh` | ISC-style | licenses/vgmstream-COPYING.txt | https://github.com/vgmstream/vgmstream/archive/refs/tags/r2117.tar.gz |
| libvorbis 1.3.7 and libogg 1.3.5, inside vgmstream-cli | BSD-3-Clause | licenses/libvorbis-1.3.7-BSD.txt + licenses/libogg-1.3.5-BSD.txt | https://xiph.org/downloads/ |
| musl 1.2.4, inside vgmstream-cli | MIT | licenses/musl-COPYRIGHT.txt | https://musl.libc.org/ |
| Controller module gmcl_kh2pad_win64 (`gmod/gmcl_kh2pad_win64.dll`) | MIT, GMODHearts | licenses/GMODHearts-LICENSE.txt | `native/kh2pad` |
| SDL2 2.32.10 with HIDAPI, linked into the controller module | zlib (SDL2); BSD-3-Clause (HIDAPI, by Alan Ott, Signal 11 Software) | licenses/SDL2-zlib.txt + licenses/HIDAPI-BSD.txt | https://github.com/libsdl-org/SDL/releases/download/release-2.32.10/SDL2-2.32.10.tar.gz |
| MinGW-w64 runtime and the GCC runtime, linked into `fxrec_boot.exe` and `kh2mot.exe` | MinGW-w64: permissive; GCC runtime: GPL-3.0 with the GCC runtime exception (no source duty for programs built with it) | licenses/mingw-w64-runtime.txt + licenses/numpy-LICENSE.txt (GPL-3.0 and the exception) | https://www.mingw-w64.org/ + https://gcc.gnu.org/ |
| sorabake, partybake, trigjson, kh2pick, fxrec_boot, kh2mot (`tools/`) | MIT: GMODHearts' tools, from Dusklight Hearts (the author's) and Legend of Kairi (tvllerr and contributors) | licenses/GMODHearts-LICENSE.txt + licenses/LegendOfKairi-MIT.txt | C# sources in `builder/sorabuild/cs` and `builder/sorabuild/fx/trigjson` |

Proton (or GE-Proton) is not in here: the Setup uses the one that is on your Deck already. The two Windows programs `fxrec_boot.exe` and
`kh2mot.exe` and Garry's Mod's own model tool run with it.

Thanks to all of these projects, and to PHH by YG123, a Borderlands 2 mod where you play as Sora from KH2: many ideas came from it.
