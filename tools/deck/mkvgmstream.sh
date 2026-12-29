#!/bin/bash
# vgmstream-cli for the Linux kit, from its own source with the Vorbis decoder alone (KH2's PC sounds are SCD: Vorbis and MS-ADPCM; the disc needs no more).
# The ready-made Linux program is not used: it has G.719 inside (no published licence) and a GPL build of FFmpeg.
#   bash mkvgmstream.sh <work folder> <new program>        needs: cmake make musl-tools curl. Linked whole with musl (MIT): it runs on every Linux. Prints the sha256 for pins.txt
set -e
W=$1 OUT=$2; mkdir -p "$W"; cd "$W"
take() { [ -f "$1" ] || curl -sSfL --max-time 60 -o "$1" "$2"; echo "$3  $1" | sha256sum -c --quiet - || { echo "$1 is not the pinned file"; exit 1; }; }
take vgmstream-r2117.tar.gz https://github.com/vgmstream/vgmstream/archive/refs/tags/r2117.tar.gz b9ad0ffabb5919e1c9ec2912416e3ce37916417a8c410196822ce6c610dcde66
take libogg-1.3.5.tar.gz https://downloads.xiph.org/releases/ogg/libogg-1.3.5.tar.gz 0eb4b4b9420a0f51db142ba3f9c64b333f826532dc0f48c6410ae51f4799b664
take libvorbis-1.3.7.tar.gz https://downloads.xiph.org/releases/vorbis/libvorbis-1.3.7.tar.gz 0e982409a9c3fc82ee06e08205b1355e5c6aa4c36bca58146ef399621b0ce5ab
rm -rf src; mkdir src; for f in vgmstream-r2117 libogg-1.3.5 libvorbis-1.3.7; do mkdir src/$f; tar -C src/$f --strip-components=1 -xzf $f.tar.gz; done
F="-O2 -ffile-prefix-map=$PWD=."; C="cmake -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DBUILD_SHARED_LIBS=OFF"
export CC=musl-gcc
for l in libogg-1.3.5 libvorbis-1.3.7; do CFLAGS="$F" $C -S src/$l -B src/$l/b -DCMAKE_INSTALL_PREFIX="$PWD/src/in" -DCMAKE_PREFIX_PATH="$PWD/src/in" > src/$l.log 2>&1; make -C src/$l/b -j4 install >> src/$l.log 2>&1; done
# (straight from the .c files: its CMake insists on git copies of every library)
cd src/vgmstream-r2117; echo '#define VGMSTREAM_VERSION "r2117"' > version_auto.h
musl-gcc $F -w -s -static -DVGMSTREAM_VERSION_AUTO -DVGM_USE_VORBIS -D_GNU_SOURCE -I. -Isrc -Iext_includes -I../in/include -o "$W/vgmstream-cli" \
    $(find src -name '*.c' | sort) cli/vgmstream_cli.c cli/vgmstream_cli_utils.c cli/wav_utils.c cli/windows_utils.c -L../in/lib -lvorbisfile -lvorbis -logg -lm
cp "$W/vgmstream-cli" "$OUT"; sha256sum "$OUT"
