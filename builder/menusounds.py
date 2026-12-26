"""KH2's own menu sounds for Setup's window, from the player's own game: cursor, decide, cancel (DATA se000 sounds 1, 2, 4; the addon's menus play the same).

  python -I -B menusounds.py --kh2 <PC install> | --iso <PS2 disc image>  --kit <kit> --out <folder of ours>
Prints "menu sounds: ready" and exits 0; 1 = not made (the window then stays silent). The game is only read. The sounds stay on this PC, in the build folder.
Only the one bank is read, not the whole game, so it takes a second or two. The same game is not read again: <out>/from.txt says which one the sounds are from.
"""
import argparse
import array
import hashlib
import json
import os
import shutil
import subprocess
import sys
import wave

HERE = os.path.dirname(os.path.abspath(__file__))
SOUNDS = {"cursor": 1, "decide": 2, "cancel": 4}
VOLUME = 0.45   # GUESS: at KH2's own level they are loud for a window on the desktop
SAMPLE = 2      # bytes: 16 bit


def _rows(name):
    with open(os.path.join(HERE, "sorabuild", "kit", name), encoding="utf-8") as f:
        return json.load(f)


def _paths(*more):
    for p in (HERE,) + tuple(os.path.join(HERE, "sorabuild", *m) for m in more):
        if p not in sys.path:
            sys.path.insert(0, p)


def from_pc(kh2, kit, tmp):
    """{sound id: (channels, rate, 16-bit PCM)}; the kit's kh2pick takes the bank out of the game's package and checks its sha256"""
    _paths(("fx",), ("sounds", "mine"))
    import kh2snd
    import mkextra
    img = next((d for d in (os.path.join(kh2, "Image", x) for x in ("en", "dt")) if os.path.isfile(os.path.join(d, "kh2_first.hed"))), None)
    if not img:
        raise OSError("no kh2_first.hed in " + kh2)
    lst = _rows("kh2_files.json")
    lst["files"] = [r for r in lst["files"] if r[0].endswith("/original/se/se000.win32.scd")]
    one, dst = os.path.join(tmp, "one.json"), os.path.join(tmp, "pick")
    try:
        with open(one, "w", encoding="utf-8") as f:
            json.dump(lst, f)
        subprocess.run([os.path.join(kit, "tools", "kh2pick", "kh2pick.exe"), img, one, dst], check=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, env=dict(os.environ, DOTNET_ROOT=os.path.join(kit, "dotnet")), timeout=120)
        scd = kh2snd.Scd(os.path.join(dst, *lst["files"][0][0].split("/")))
        out = {}
        for i in SOUNDS.values():
            stream = scd.playable(i)[1]   # (a sound's number is not its stream's)
            ch, rate, ba, coefs, data = mkextra.scd_stream(scd.path, stream, scd.d)
            pcm = mkextra.decode_msadpcm(ch, ba, coefs, data)
            out[i] = ch, rate, pcm if isinstance(pcm, bytes) else bytes(pcm)
        return out
    finally:
        shutil.rmtree(dst, True)
        if os.path.exists(one):
            os.remove(one)


def from_disc(iso_path):
    """the same from a PS2 disc image: the bank and its two waves, played as the PS2 does (builder/ps2/render.py)"""
    _paths()
    from ps2 import idximg, iso, render, seb, wd
    lst = _rows("kh2_files_ps2.json")
    sha = {r[1]: r[3] for r in lst["files"] + lst["sources"]}
    got = {}
    with iso.Iso(iso_path) as f:
        img = idximg.Kh2Img(f)
        for n in ("se000.seb", "wave0000.wd", "wave0001.wd"):
            got[n] = img.read("KH2/se/" + n)
            if hashlib.sha256(got[n]).hexdigest() != sha["KH2/se/" + n]:
                raise OSError(n + " is not the original one")
    bank = seb.SebBank(got["se000.seb"])
    slots = {"se/" + n: wd.Wd(got[n]) for n in ("wave0000.wd", "wave0001.wd")}
    by_id = {w.bank_id: w for w in slots.values()}
    return {i: (2, render.OUT_HZ, render.render_sound(bank, dict(slots, own=by_id[bank.sound_wd(i)]), i, "se000#%d" % i).pcm.astype("<i2").tobytes()) for i in SOUNDS.values()}


def quiet(pcm):
    return array.array("h", [round(v * VOLUME) for v in array.array("h", pcm)]).tobytes()


def _which(kh2, iso_path):
    p = iso_path or os.path.join(kh2, "KINGDOM HEARTS II FINAL MIX.exe")
    s = os.stat(p)
    return "%s %d %d %s" % (os.path.abspath(p), s.st_size, s.st_mtime_ns, VOLUME)


def take(kh2, iso_path, kit, out):
    """cursor.wav, decide.wav, cancel.wav in `out` (which is there already); True"""
    mark, files = os.path.join(out, "from.txt"), {n: os.path.join(out, n + ".wav") for n in SOUNDS}
    which = _which(kh2, iso_path)
    try:
        with open(mark, encoding="utf-8") as f:
            if f.read() == which and all(os.path.isfile(p) for p in files.values()):
                return True
    except OSError:
        pass
    for p in [mark] + list(files.values()):   # never the sounds of another game beside new ones
        if os.path.exists(p):
            os.remove(p)
    got = from_disc(iso_path) if iso_path else from_pc(kh2, kit, out)
    for n, i in SOUNDS.items():
        ch, rate, pcm = got[i]
        with wave.open(files[n], "wb") as w:
            w.setnchannels(ch)
            w.setsampwidth(SAMPLE)
            w.setframerate(rate)
            w.writeframes(quiet(pcm))
    with open(mark, "w", encoding="utf-8") as f:
        f.write(which)
    return True


def main(argv):
    ap = argparse.ArgumentParser()
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--kh2")
    g.add_argument("--iso")
    ap.add_argument("--kit", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args(argv)
    try:
        take(a.kh2, a.iso, a.kit, a.out)
    except Exception as e:   # whatever it is: only the sounds are missing
        print("menu sounds: not made: %s: %s" % (type(e).__name__, e), file=sys.stderr)
        return 1
    print("menu sounds: ready")
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="replace")
    sys.stderr.reconfigure(errors="replace")
    sys.exit(main(sys.argv[1:]))
