# GMODHearts player kit: third-party programs and their licences

The player kit (the `kit` folder of a GMODHearts release) holds the programs `Setup.cmd` runs on your PC to build Sora
from **your own** copy of Kingdom Hearts II Final Mix. It holds no game files. Each program keeps its own licence; the
full texts are in `kit/licenses/`. GMODHearts' own MIT licence covers only the rows marked GMODHearts.

| Part (folder in the kit) | Licence | Text | Where it comes from / source code |
|---|---|---|---|
| OpenKH 26.08.26 (`tools/*/OpenKh.*.dll`, `openkh/`), file name lists (`tools/kh2pick/resources/`) | Apache-2.0 | licenses/OpenKH-Apache-2.0.txt + licenses/OpenKH-NOTICE.txt | https://github.com/OpenKH/OpenKh/tree/7a3b945c538d32c6a285128c98aefba093f52ceb |
| Xe.BinaryMapper 1.5.2, Xe (OpenKH's helpers) | MIT | licenses/Xe.BinaryMapper-MIT.txt | https://github.com/Xeeynamo/Xe.BinaryMapper |
| YamlDotNet 16.3.0 | MIT | licenses/YamlDotNet-MIT.txt | https://github.com/aaubry/YamlDotNet/tree/v16.3.0 |
| Crc32.NET 1.2.0 | MIT | licenses/Crc32.NET-MIT.txt | https://github.com/force-net/Crc32.NET |
| Iconic.Zlib.Netstandard 1.0.0 (a port of DotNetZip's zlib) | MIT, on code under Ms-PL and zlib | licenses/Iconic.Zlib-MIT.txt + licenses/MS-PL.txt + licenses/Iconic.Zlib-zlib.txt | https://github.com/HelloKitty/Iconic.Zlib.Netstandard |
| .NET 8 runtime 8.0.32, System.Drawing.Common 8.0.4, Microsoft.Win32.SystemEvents 8.0.0 (`dotnet/`, `tools/`), Microsoft's official Windows files | Microsoft .NET Library licence (the files); MIT (their source code) | licenses/dotnet-LICENSE.txt + licenses/dotnet-ThirdPartyNotices.txt | https://github.com/dotnet/runtime/tree/v8.0.32 |
| Python 3.12.10, embeddable package (`python/`) | PSF-2.0 and the licences it lists | licenses/Python-LICENSE.txt | https://www.python.org/downloads/release/python-31210/ |
| NumPy 2.5.3 with OpenBLAS (`python/Lib/site-packages/`) | BSD-3-Clause and the licences it lists (its compiler runtime is GPL-3.0 with the GCC runtime exception) | licenses/numpy-LICENSE.txt | https://github.com/numpy/numpy/tree/v2.5.3 |
| Pillow 12.3.0 (`python/Lib/site-packages/`) | MIT-CMU (HPND) and the licences it lists | licenses/pillow-LICENSE.txt | https://github.com/python-pillow/Pillow/tree/12.3.0 |
| BusyBox-w32 1.39.0, FRP-6354-g5f09fb446, by Ron Yorston (`busybox/sh.exe`) | GPL-2.0 | licenses/GPL-2.0.txt | https://github.com/rmyorston/busybox-w32/archive/5f09fb446adf81d005f0aad9dc47eca19ac3b74c.tar.gz |
| vgmstream r2117 (`vgmstream/vgmstream-cli.exe`) | ISC-style | licenses/vgmstream-COPYING.txt | https://github.com/vgmstream/vgmstream/archive/refs/tags/r2117.tar.gz |
| FFmpeg 5.1.2 libraries of vgmstream (`avcodec`, `avformat`, `avutil`, `swresample`; with Opus 1.3.1) | LGPL-2.1-or-later (Opus: BSD-3-Clause) | licenses/LGPL-2.1.txt + licenses/opus-1.3.1-BSD.txt | https://ffmpeg.org/releases/ffmpeg-5.1.2.tar.xz + Opus https://archive.mozilla.org/pub/opus/opus-1.3.1.tar.gz (how they were built: https://github.com/vgmstream/vgmstream/blob/r2117/doc/BUILD-LIB.md) |
| mpg123 1.31.1 (`libmpg123-0.dll`) | LGPL-2.1 | licenses/mpg123-1.31.1-LGPL-2.1.txt | https://sourceforge.net/projects/mpg123/files/mpg123/1.31.1/mpg123-1.31.1.tar.bz2 (how it was built: the same BUILD-LIB.md) |
| libvorbis 1.3.7 and libogg 1.3.5 (`libvorbis.dll`) | BSD-3-Clause | licenses/libvorbis-1.3.7-BSD.txt + licenses/libogg-1.3.5-BSD.txt | https://xiph.org/downloads/ |
| Speex 1.2.1 (`libspeex-1.dll`) | BSD-3-Clause | licenses/speex-1.2.1-BSD.txt | https://xiph.org/downloads/ |
| CELT 0.6.1 and 0.11.0 (`libcelt-0061.dll`, `libcelt-0110.dll`) | BSD-2-Clause | licenses/celt-0.6.1-BSD.txt + licenses/celt-0.11.0-BSD.txt | https://github.com/vgmstream/vgmstream/blob/r2117/doc/BUILD-LIB.md |
| LibAtrac9 (`libatrac9.dll`) | MIT | licenses/LibAtrac9-MIT.txt | https://github.com/Thealexbarney/LibAtrac9/tree/6a9e00f6c7abd74d037fd210b6670d3cdb313049 |
| libg719_decode (`vgmstream/libg719_decode.dll`): **not the original**, an empty stand-in of ours that decodes nothing (vgmstream-cli does not start without a file of this name; the original has no published licence) | MIT, GMODHearts | licenses/GMODHearts-LICENSE.txt | `native/g719stub` |
| Controller module gmcl_kh2pad_win64 (`gmod/gmcl_kh2pad_win64.dll`) | MIT, GMODHearts | licenses/GMODHearts-LICENSE.txt | `native/kh2pad` |
| SDL2 2.32.10 with HIDAPI, linked into the controller module | zlib (SDL2); BSD-3-Clause (HIDAPI, by Alan Ott, Signal 11 Software) | licenses/SDL2-zlib.txt + licenses/HIDAPI-BSD.txt | https://github.com/libsdl-org/SDL/releases/download/release-2.32.10/SDL2-2.32.10.tar.gz |
| MinGW-w64 runtime and the GCC runtime, linked into BusyBox, `fxrec_boot.exe`, `kh2mot.exe`, OpenBLAS and the mpg123, Vorbis, Speex and CELT DLLs | MinGW-w64: permissive; GCC runtime: GPL-3.0 with the GCC runtime exception (no source duty for programs built with it) | licenses/mingw-w64-runtime.txt + licenses/numpy-LICENSE.txt (GPL-3.0 and the exception) | https://www.mingw-w64.org/ + https://gcc.gnu.org/ |
| sorabake, partybake, trigjson, kh2pick, fxrec_boot, kh2mot (`tools/`) | MIT: GMODHearts' tools, from Dusklight Hearts (the author's) and Legend of Kairi (tvllerr and contributors) | licenses/GMODHearts-LICENSE.txt + licenses/LegendOfKairi-MIT.txt | C# sources in `builder/sorabuild/cs` and `builder/sorabuild/fx/trigjson` |
| The sine and cosine formula in sorabake and partybake (used on Linux only), from AMD win-libm | MIT | licenses/AMD-win-libm-MIT.txt | https://github.com/amd/win-libm |

Each GPL / LGPL program above is the unmodified build its authors publish, and runs as a separate program; its exact
source code is behind the link in its row, and a copy of it is attached to the GMODHearts release this kit came with. The
libraries are separate DLL files, so you can replace them with your own
builds.

Thanks to all of these projects, and to PHH by YG123, a Borderlands 2 mod where you play as Sora from KH2: many ideas
came from it.
