"""Plays setup.py for the window's test: says what it was asked, then runs through a short build. A folder named 'stay' in --gmod makes the build wait for a stop."""
import json, os, signal, sys, threading, time
a = sys.argv[1:]


def opt(n):
    return a[a.index(n) + 1] if n in a else ""


def tell(**o):
    print("@@" + json.dumps(o), flush=True)


signal.signal(signal.SIGTERM, lambda *_: (print("fake: stopped", file=sys.stderr, flush=True), sys.exit(3)))
print("fake: " + " ".join(a), file=sys.stderr, flush=True)
if "--check" in a:
    g = opt("--gmod") or "/games/GarrysMod"
    print(json.dumps({"ready": True, "kh2": {"kind": "disc" if opt("--iso") else "pc", "path": opt("--iso") or opt("--kh2") or "/games/KH2", "ok": True}, "gmod": {"path": g, "ok": True},
                      "proton": {"name": "Proton 10", "ok": True}, "music": True, "minutes": "50 to 65", "need_gb": 18.2, "update": False, "fine": [], "page": None}))
    sys.exit(0)


def gone():      # the window is gone
    while os.read(0, 4096):      # (not sys.stdin: a thread inside it breaks Python's end)
        pass
    print("fake: window gone", file=sys.stderr, flush=True)
    signal.raise_signal(signal.SIGTERM)


threading.Thread(target=gone, daemon=True).start()
tell(t="parts", names=["One", "Two", "Into Garry's Mod"])
print("some log text")
tell(t="now", part=0, say="the first part")
tell(t="bar", frac=0.3)
while "stay" in opt("--gmod"):
    time.sleep(0.05)
time.sleep(0.6)
tell(t="copy")
tell(t="now", part=2, say="into Garry's Mod")
time.sleep(1.2)
tell(t="done", notes=["a note"], work="/tmp", work_gb=1.5)
