"""The window of GMODHearts Setup on the Steam Deck (setup.sh opens it). It installs nothing itself: it runs setup.py beside it, first as a look (--check), then for real
(--run --ui), and shows what that says in its lines "@@<JSON>". The look and the words are those of the Windows window (tools\\SetupWindow.ps1, tools\\window\\look.xaml).
  window.py [--top DIR] [--kh2 DIR | --iso FILE] [--gmod DIR]      --shots DIR = every page as a picture, without a window (tests)
Everything is drawn as one picture (Pillow) in a 960 x 640 layout, because the Tk of our Python has no smooth letters of its own. Arrow keys, Enter and Escape work everywhere:
on the Deck those are the D-pad, A and B in Desktop Mode.
Never set a mouse pointer (cursor=..) and use no other Tk parts (they set one): our Python has the X library built in, a pointer loads libXcursor of the system with a second X library,
and the program is aborted by xcb ("Extra reply data still left in queue", 6 of 6 times; without it never).
setup.py stops when it gets SIGTERM or when this window is gone (its stdin closes). Once files go into Garry's Mod neither the Stop command nor the window's close button does anything.
Exit 0; 1 = the window could not open (setup.sh then goes on as text)."""
import argparse, functools, io, json, math, os, queue, shutil, signal, subprocess, sys, threading, time
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
W, H = 960, 640
FOOT = "Your game is only read. Nothing is uploaded."
SOFT, YELLOW, LINE = "#C4D0FF", "#FFE27A", "#7FB0FF"
STAY = "What is in your Garry's Mod now stays as it is."


# ---------------------------------------------------------------- drawing
def font_file(bold):
    """A plain font of the system (the Deck has Noto Sans); '' = the one inside Pillow."""
    try:
        style = "bold" if bold else "regular"
        f = subprocess.run(["fc-match", "-f", "%{file}", f"Noto Sans:style={style}:lang=en"], capture_output=True, text=True, timeout=10).stdout.strip()
        if f.lower().endswith((".ttf", ".otf", ".ttc")) and os.path.isfile(f):
            return f
    except (OSError, subprocess.SubprocessError):
        pass
    return ""


class Pen:
    """Draws in the 960 x 640 layout, k times as large."""
    def __init__(self, k):
        self.k, self.files = k, {b: font_file(b) for b in (False, True)}
        art = REPO / "tools" / "window"
        self.back = Image.open(art / "back.jpg").convert("RGB").resize((round(W * k), round(H * k)), Image.LANCZOS)
        self.pic = {n: Image.open(p).convert("RGBA") for n, p in (("key", art / "key.png"), ("heart", art / "heart.png"), ("logo", REPO / "branding" / "png" / "gmodhearts-logo-readme.png"))}
        self.font = functools.lru_cache(None)(self._font)
        self.shape = functools.lru_cache(64)(self._shape)
        self.art = functools.lru_cache(None)(self._art)

    def _font(self, size, bold):
        px = max(6, round(size * self.k))
        return ImageFont.truetype(self.files[bold], px) if self.files[bold] else ImageFont.load_default(px)

    def _art(self, name, w, h):      # as WPF's ImageBrush: fills the box
        return self.pic[name].resize((round(w * self.k), round(h * self.k)), Image.LANCZOS)

    def _shape(self, w, h, radii, top, bottom, edge, edge_w):
        """A box with its own radius for each corner (left top, right top, right bottom, left bottom), a gradient and an edge; four times as large, then made small."""
        z = 4 * self.k
        pw, ph = max(4, round(w * z)), max(4, round(h * z))

        def mask(inset):
            m = Image.new("L", (pw, ph), 0)
            d = ImageDraw.Draw(m)
            x0, y0, x1, y1 = inset, inset, pw - 1 - inset, ph - 1 - inset
            r = [max(0, min(q * z - inset, (y1 - y0) / 2, (x1 - x0) / 2)) for q in radii]
            pts = []
            for (cx, cy, a), q in zip(((x0 + r[0], y0 + r[0], 180), (x1 - r[1], y0 + r[1], 270), (x1 - r[2], y1 - r[2], 0), (x0 + r[3], y1 - r[3], 90)), r):
                pts += [(cx + q * math.cos(math.radians(a + t)), cy + q * math.sin(math.radians(a + t))) for t in range(0, 91, 5)]
            d.polygon(pts, fill=255)
            return m

        def rgba(c):
            c = c.lstrip("#")
            a = int(c[:2], 16) if len(c) == 8 else 255
            c = c[-6:]
            return tuple(int(c[i:i + 2], 16) for i in (0, 2, 4)) + (a,)
        t, b = rgba(top), rgba(bottom)
        fill = Image.new("RGBA", (1, 256))
        fill.putdata([tuple(round(t[i] + (b[i] - t[i]) * y / 255) for i in range(4)) for y in range(256)])
        fill = fill.resize((pw, ph))
        out = Image.new("RGBA", (pw, ph), rgba(edge)[:3] + (0,)) if edge else Image.new("RGBA", (pw, ph), t[:3] + (0,))
        if edge:
            out.paste(Image.new("RGBA", (pw, ph), rgba(edge)), (0, 0), mask(0))
            inner = mask(round(edge_w * z))
        else:
            inner = mask(0)
        out.paste(fill, (0, 0), inner)
        return out.resize((max(1, round(w * self.k)), max(1, round(h * self.k))), Image.LANCZOS)

    def begin(self):
        self.im = self.back.copy()
        self.d = ImageDraw.Draw(self.im, "RGBA")

    def paste(self, im, x, y):
        self.im.paste(im, (round(x * self.k), round(y * self.k)), im)

    def box(self, x, y, w, h, r, top, bottom=None, edge=None, edge_w=1.5):
        self.paste(self.shape(w, h, r if isinstance(r, tuple) else (r,) * 4, top, bottom or top, edge, edge_w), x, y)

    def width(self, s, size, bold=False):
        return self.font(size, bold).getlength(s) / self.k

    def text(self, x, y, s, size, color="#FFFFFF", bold=False, anchor="la"):
        self.d.text((round(x * self.k), round(y * self.k)), s, font=self.font(size, bold), fill=color, anchor=anchor)

    def wrap(self, s, size, width, bold=False):
        """The lines of one paragraph; a word too long for the line (a path) is broken, best behind a slash."""
        lines, cur = [], ""
        for word in s.split(" "):
            t = f"{cur} {word}" if cur else word
            if self.width(t, size, bold) <= width:
                cur = t
                continue
            if cur:
                lines.append(cur)
            while self.width(word, size, bold) > width:
                n = len(word)
                while n > 1 and self.width(word[:n], size, bold) > width:
                    n -= 1
                cut = word.rfind("/", 1, n) + 1
                n = cut if cut > 1 else n
                lines.append(word[:n])
                word = word[n:]
            cur = word
        return lines + [cur]

    def paragraph(self, x, y, s, size, width, lead, color="#FFFFFF", bold=False):
        for line in self.wrap(s, size, width, bold):
            self.text(x, y, line, size, color, bold)
            y += lead
        return y

    def rich(self, x, y, parts, size, width, lead):
        """Words, some of them bold: [(text, bold), ..]"""
        cx = x
        for s, bold in parts:
            for i, word in enumerate(s.split(" ")):
                gap = self.width(" ", size) if i and cx > x else 0
                n = self.width(word, size, bold)
                if cx > x and cx + gap + n > x + width:
                    cx, y, gap = x, y + lead, 0
                self.text(cx + gap, y, word, size, bold=bold)
                cx += gap + n
        return y + lead

    def fit(self, paras, size, width, height):
        """The largest size (down to 11) at which the paragraphs have room."""
        while True:
            lead = size * 1.45
            if size <= 11 or sum(len(self.wrap(p, size, width)) * lead if p else lead * 0.6 for p in paras) <= height:
                return size, lead
            size -= 0.5

    def mark(self, x, y, kind, dim=False):
        """In front of a part: done, being made, not yet."""
        k, c = self.k, (255, 255, 255, 190 if dim else 255)
        w = max(1, round(1.8 * k))
        p = [(round((x + a) * k), round((y + b) * k)) for a, b in {"done": ((1, 8), (5, 13), (12, 2)), "now": ((2, 2), (12, 8), (2, 14)), "found": ((1, 8), (5, 13), (12, 2))}.get(kind, ())]
        if kind == "now":
            self.d.polygon(p, fill=c)
        elif p:
            self.d.line(p, fill=(140, 245, 140, 255) if kind == "found" else c, width=max(2, round(2.4 * k)), joint="curve")
        else:
            self.d.ellipse([round((x + 2) * k), round((y + 3) * k), round((x + 12) * k), round((y + 13) * k)], outline=c, width=w)


# ---------------------------------------------------------------- what the window knows and shows
class State:
    """Pages, choices and what setup.py said. No Tk in here, so that tests can go through all of it."""
    def __init__(self, top, kh2="", iso="", gmod=""):
        self.top, self.kh2, self.iso, self.gmod = top, kh2, iso, gmod
        self.log = top / "setup.log"
        self.music, self.music_set, self.found = True, False, {}
        self.page, self.name, self.cmds, self.sel, self.foot = "look", "Setup", [], 0, FOOT
        self.head, self.say, self.done = "", [], {}
        self.reset()
        self.show_look()

    def reset(self):
        self.parts, self.part, self.now, self.bar, self.t0 = [], 0, "", 0.0, time.monotonic()
        self.running = self.locked = self.stopping = self.close_after = self.said = False
        self.wait, self.notes = None, []

    def choice(self):
        a = ["--iso", self.iso] if self.iso else ["--kh2", self.kh2] if self.kh2 else []
        return a + (["--gmod", self.gmod] if self.gmod else []) + ([] if self.music else ["--no-music"])

    def show(self, page, name, cmds, foot=FOOT):
        self.page, self.name, self.cmds, self.sel, self.foot = page, name, cmds, 0, foot

    def show_look(self):
        self.show("look", "Setup", [("Close", "close")])

    def message(self, name, head, say, cmds):
        self.head, self.say = head, say
        self.show("say", name, cmds)

    def show_ready(self):
        self.show("ready", "Setup", [("Update my Sora!" if self.found.get("update") else "Make my Sora!", "run"), ("Another KH2 folder...", "kh2"), ("My PS2 disc image...", "iso"),
                                     ("Another Garry's Mod...", "gmod")])

    def show_build(self):
        if self.locked:
            self.show("build", "Building", [("Show details", "log")], "Please wait a moment and leave the Deck on: the files are going into Garry's Mod.")
        else:
            self.show("build", "Building", [("Show details", "log"), ("Stop", "ask-stop")])

    def show_page(self, p, name="Setup"):
        """A page setup.py tells: what is missing, or why it ended."""
        words = {"retry": "Try again" if name == "Stopped" else "Look again", "kh2": "Choose the KH2 folder...", "iso": "My PS2 disc image...", "gmod": "Choose Garry's Mod...", "log": "Open setup.log", "close": "Close"}
        if p.get("page") == "which-game":
            words["retry"] = "Use the PC game now"      # (setup.py takes it when it is asked again)
        cmds = [(words[c], "run" if c == "retry" and name == "Stopped" else c) for c in p.get("commands") or ["retry", "close"] if c in words]
        if not any(c[1] == "close" for c in cmds):
            cmds.append(("Close", "close"))
        self.message(name, p.get("head") or "Setup had to stop", p.get("say") or [], cmds)

    def heard_check(self, o):
        """The answer of --check; None = it ended without one."""
        if o is None:
            self.message("Setup", "Setup cannot start", ["It ended without a word. The file setup.log can say more."], [("Look again", "check"), ("Open setup.log", "log"), ("Close", "close")])
            return
        self.found = o
        k, g = o.get("kh2") or {}, o.get("gmod") or {}
        if k.get("ok"):
            self.iso, self.kh2 = (k["path"], "") if k.get("kind") == "disc" else ("", k["path"])
        if g.get("ok"):
            self.gmod = g["path"]
        if not self.music_set and o.get("music") is not None:
            self.music = bool(o["music"])
        if o.get("ready"):
            self.show_ready()
        else:
            self.show_page(o.get("page") or {})

    def started(self):
        self.reset()
        self.running = True
        self.show_build()

    def heard(self, o):
        """One line of --run --ui."""
        t = o.get("t")
        if t == "parts":
            self.parts = list(o["names"])
        elif t == "now":
            self.part, self.now = max(self.part, int(o["part"])), o.get("say", "")
        elif t == "bar":
            self.bar = max(self.bar, min(1.0, float(o["frac"])))
        elif t == "note":
            self.notes.append(o["say"])
        elif t == "wait":
            self.wait, self.close_after = o, False
            if not self.stopping:
                self.show_build()
        elif t == "go":
            self.wait = None
            if self.page == "build":
                self.show_build()
        elif t == "copy":
            self.locked, self.stopping, self.close_after = True, False, False
            self.show_build()
        elif t == "page":
            if not self.stopping:
                self.close_after = False   # (it failed by itself while "Stop for now?" was there: the player must see why)
            self.said, self.running = True, False
            self.show_page(o, "Stopped")
        elif t == "done":
            self.said, self.running, self.done = True, False, o
            self.show("done", "Finished", [("Start Garry's Mod", "play"), ("Show the work folder", "work"), ("Close", "close")])

    def ended(self):
        """setup.py is gone. True = the window may close now."""
        was_said, self.running = self.said, False
        if self.close_after:
            return True
        if was_said:
            return False
        if self.stopping:
            self.message("Stopped", "Stopped", ["Finished parts are kept: next time Setup goes on from there.", "", "What is in your Garry's Mod now was not changed."], [("Go on", "run"), ("Close", "close")])
        else:
            self.message("Stopped", "Setup ended before it was done", ["Something closed it, for example a restart or another program.", "",
                         "The files in your Garry's Mod may be partly old and partly new. Press Try again: that repairs it." if self.locked else
                         "What is in your Garry's Mod now was not changed. Press Try again: finished parts are kept."], [("Try again", "run"), ("Open setup.log", "log"), ("Close", "close")])
        return False

    def ask_stop(self):
        if self.locked:
            self.show_build()
        elif self.running and not self.stopping:
            self.message("Building", "Stop for now?", ["Finished parts are kept: next time Setup goes on from there.", "", STAY], [("Keep going", "keep"), ("Stop", "stop")])

    # -------- the picture
    def items(self):
        """How many things the arrow keys reach (the music box is the last one of the start page)."""
        return len(self.cmds) + (self.page == "ready")

    def draw(self, p):
        """-> the picture and the places that take a click: [(x0, y0, x1, y1, index)]"""
        p.begin()
        hot = []
        p.box(0, 0, W, 86, 0, "#E6000034")
        p.box(0, 82, W, 4, 0, "#2F4FF0")
        p.box(0, H - 58, W, 58, 0, "#E6000034")
        p.box(0, H - 58, W, 4, 0, "#2F4FF0")
        p.paste(p.art("logo", 222, 80), 16, 1)
        n = p.width(self.name, 19, True) + 47
        p.box(262, 24, n, 34, 17, "#820000", edge="#E08080")
        p.text(262 + n / 2, 41, self.name, 19, bold=True, anchor="mm")
        p.text(28, H - 27, self.foot, 15, "#D5DEFF", anchor="lm")
        y = H - 84 - 48 * len(self.cmds)
        if self.cmds:
            p.box(84, y - 31, 150, 28, (6, 16, 0, 0), "#0A1A66", edge="#8FB4FF")
            p.text(159, y - 17, "COMMANDS", 13.5, YELLOW, True, "mm")
        for i, (label, _) in enumerate(self.cmds):
            on = i == self.sel
            x = 92 if on else 84
            p.box(x, y, 284, 43, (6, 21, 21, 6), *(("#4F86FF", "#2458E0", "#FFFFFF") if on else ("#2B4BC4", "#101F78", "#8FB4FF")))
            size = 19
            while p.width(label, size, True) > 252:
                size -= 0.5
            p.text(x + 21, y + 21, label, size, bold=True, anchor="lm")
            if on:
                p.paste(p.art("key", 80, 42), 10, y)
            hot.append((84, y, 376, y + 45, i))
            y += 48
        p.box(402, 108, 528, 452, 22, "#C0061050", edge=LINE)
        getattr(self, "_" + self.page)(p, 432, 128, 476, 412, hot)
        return p.im, hot

    def _look(self, p, x, y, w, h, hot):
        p.text(x, y, "Welcome to GMODHearts", 25, bold=True)
        p.text(x, y + 47, "Looking for your games...", 17)
        p.text(x, y + 81, "The first time this can take half a minute.", 15, SOFT)

    def _ready(self, p, x, y, w, h, hot):
        o = self.found
        p.text(x, y, "Update GMODHearts" if o.get("update") else "Welcome to GMODHearts", 25, bold=True)
        y0, y = y, y + 47
        for title, what in (("Your Kingdom Hearts II", (o.get("kh2") or {}).get("path", "")), ("Your Garry's Mod", (o.get("gmod") or {}).get("path", ""))):
            p.text(x, y, title, 15, SOFT, True)
            p.mark(x, y + 26, "found")
            size, lead = p.fit([what], 17, w - 22, 50)
            y = p.paragraph(x + 22, y + 23, what, size, w - 22, lead) + 14
        on = self.sel == len(self.cmds)
        p.box(x, y + 2, 18, 18, 3, "#FFFFFF" if not on else "#CFE0FF", edge="#2458E0" if on else "#8FB4FF", edge_w=2 if on else 1.5)
        if self.music:
            k = p.k
            p.d.line([(round((x + a) * k), round((y + b) * k)) for a, b in ((4, 11), (8, 15), (14, 6))], fill="#101F78", width=max(2, round(2.4 * k)), joint="curve")
        p.text(x + 27, y, "With KH2's music", 16, bold=on)
        hot.append((x - 4, y - 4, x + 190, y + 26, len(self.cmds)))
        fine = [f"Takes about {o.get('minutes')} minutes.", f"Needs {o.get('need_gb')} GB of free space while it works."] + list(o.get("fine") or [])
        size, lead = p.fit(fine, 15, w, y0 + h - y - 40)
        yy = y0 + h - lead * sum(len(p.wrap(f, size, w)) for f in fine)
        for f in fine:
            yy = p.paragraph(x, yy, f, size, w, lead, SOFT)

    def _say(self, p, x, y, w, h, hot):
        yy = y
        for line in p.wrap(self.head, 25, w, True):
            p.text(x, yy, line, 25, bold=True)
            yy += 33
        yy += 12
        size, lead = p.fit(self.say, 17, w, y + h - yy)
        for s in self.say:
            yy = p.paragraph(x, yy, s, size, w, lead) if s else yy + lead * 0.6

    def _build(self, p, x, y, w, h, hot):
        p.text(x, y, self.wait.get("head", "One more thing") if self.wait else "Making your Sora", 25, bold=True)
        s = self.wait.get("say", "") if self.wait else f"Now: {self.now}" if self.now else "Getting ready..."
        size, lead = p.fit([s], 17, w, 50)
        p.paragraph(x, y + 36, s, size, w, lead)
        p.box(x, y + 90, w, 22, 11, "#90000018")
        p.box(x, y + 90, max(22, round(w * self.bar)), 22, 11, "#C9FF7A", "#37C837")
        m = int((time.monotonic() - self.t0) / 60)
        usual = f", usually {self.found['minutes']}" if self.found.get("minutes") else ""
        p.text(x, y + 120, f"About {int(100 * self.bar)} % done. {m} minute{'' if m == 1 else 's'} so far{usual}.", 15, SOFT)
        yy = y + 156
        for i, name in enumerate(self.parts):
            k = "done" if i < self.part else "now" if i == self.part else "later"
            p.mark(x, yy + 2, k, k == "later")
            p.text(x + 25, yy, name, 15.5, "#C5CBE4" if k == "later" else "#FFFFFF", k == "now")
            yy += 26

    def _done(self, p, x, y, w, h, hot):
        p.paste(p.art("heart", 96, 96), x + w - 96, y)
        p.text(x, y + 4, "Sora is ready!", 33, bold=True)
        yy = p.rich(x, y + 62, [("Start a game, hold", False), (" Q", True), (", open", False), (" Utilities > GMODHearts", True), (" and press", False), (" Become Sora", True), (".", False)], 18, w - 104, 28)
        tidy = f"The work folder ({self.done.get('work_gb')} GB) is not needed to play. Without it the next update takes longer."
        ty = y + h - 22 * len(p.wrap(tidy, 15, w))
        p.paragraph(x, ty, tidy, 15, w, 22, SOFT)
        if self.notes or self.done.get("notes"):
            notes = []
            for n in list(self.done.get("notes") or []) + self.notes:
                if n not in notes:
                    notes += ([""] if notes else []) + [n]
            p.text(x, yy + 10, "Good to know", 16, YELLOW, True)
            size, lead = p.fit(notes, 15, w, ty - yy - 44)
            yy += 36
            for n in notes:
                yy = p.paragraph(x, yy, n, size, w, lead) if n else yy + lead * 0.6


# ---------------------------------------------------------------- the real window
def picture(im, kind):
    b = io.BytesIO()
    im.save(b, kind)
    return b.getvalue()


class Window:
    def __init__(self, args):
        import tkinter
        self.photo_of = lambda im, kind: tkinter.PhotoImage(master=self.root, format=kind, data=picture(im, kind))      # (Pillow's ImageTk does not find the Tk built into our Python)
        self.args = args
        self.s = State(args.top, args.kh2, args.iso, args.gmod)
        self.q, self.proc, self.kind, self.child_id = queue.Queue(), None, "", 0
        self.gone = self.choosing = False
        r = self.root = tkinter.Tk(className="GMODHearts Setup")
        r.title("GMODHearts Setup")
        sw, sh = r.winfo_screenwidth(), r.winfo_screenheight()
        self.k = min((sw - 24) / W, (sh - 90) / H, max(1.0, sh / 1080))      # smaller on a small screen, larger on a 4K one
        self.pen = Pen(self.k)
        w, h = round(W * self.k), round(H * self.k)
        r.geometry(f"{w}x{h}+{max(0, (sw - w) // 2)}+{max(0, (sh - h) // 3)}")
        r.resizable(False, False)
        self.icon = self.photo_of(self.pen.pic["heart"].resize((64, 64), Image.LANCZOS), "PNG")
        r.iconphoto(True, self.icon)
        self.c = tkinter.Canvas(r, width=w, height=h, highlightthickness=0, borderwidth=0, background="#030832")
        self.c.pack()
        self.item = self.c.create_image(0, 0, anchor="nw")
        self.hot, self.old, self.pressed = [], None, None
        self.c.bind("<Motion>", self.move)
        self.c.bind("<ButtonPress-1>", lambda e: setattr(self, "pressed", self.at(e)))
        self.c.bind("<ButtonRelease-1>", self.click)
        for key, step in (("<Up>", -1), ("<Down>", 1), ("<Tab>", 1), ("<ISO_Left_Tab>", -1)):
            try:
                r.bind(key, lambda e, step=step: self.step(step))
            except tkinter.TclError:      # (a key name this system does not have)
                pass
        for key in ("<Return>", "<KP_Enter>", "<space>"):
            r.bind(key, lambda e: self.do(self.s.sel))
        r.bind("<Escape>", lambda e: self.escape())
        r.protocol("WM_DELETE_WINDOW", self.close)
        r.report_callback_exception = lambda t, v, tb: sys.__excepthook__(t, v, tb)      # a mistake in here must not take a running Setup with it
        r.focus_force()
        self.check()
        self.tick()

    # -------- mouse and keys
    def at(self, e):
        x, y = e.x / self.k, e.y / self.k
        return next((i for x0, y0, x1, y1, i in self.hot if x0 <= x < x1 and y0 <= y < y1), None)

    def move(self, e):
        i = self.at(e)
        if i is not None and i != self.s.sel:
            self.s.sel = i
            self.paint()

    def click(self, e):
        i = self.at(e)
        if i is not None and i == self.pressed:
            self.do(i)

    def step(self, n):
        if self.s.items():
            self.s.sel = (self.s.sel + n) % self.s.items()
            self.paint()
        return "break"

    def escape(self):
        s = self.s
        if s.page == "build":
            s.ask_stop()
        elif any(c[1] == "keep" for c in s.cmds):
            self.do_keep()   # (also takes back "close when it has stopped")
        self.paint()

    def do(self, i):
        s = self.s
        if self.choosing:
            return
        if i < len(s.cmds):
            getattr(self, "do_" + s.cmds[i][1].replace("-", "_"))()
        elif s.page == "ready":
            s.music, s.music_set = not s.music, True
        self.paint()

    # -------- commands
    def do_close(self): self.close()
    def do_run(self): self.start("run", ["--run", "--ui"] + self.s.choice()); self.s.started()
    def do_check(self): self.check()
    def do_retry(self): self.check()
    def do_keep(self): self.s.close_after = False; self.s.show_build()
    def do_ask_stop(self): self.s.ask_stop()
    def do_log(self): self.open(self.s.log)
    def do_work(self): self.open(self.s.done.get("work") or self.s.top)
    def do_play(self): self.open("steam://rungameid/4000")

    def do_stop(self):
        s = self.s
        if s.locked or not s.running:
            return
        s.stopping = True
        s.message("Building", "Stopping...", ["One moment."], [])
        try:
            self.proc.send_signal(signal.SIGTERM)
        except OSError:
            pass

    def do_kh2(self):
        d = self.ask("folder", "Choose your Kingdom Hearts II folder (with KINGDOM HEARTS II FINAL MIX.exe in it)")
        if d:
            self.s.kh2, self.s.iso = d, ""
            self.check()

    def do_iso(self):
        f = self.ask("file", "Choose the image of your own Japanese PS2 disc, Kingdom Hearts II Final Mix")
        if f:
            self.s.iso, self.s.kh2 = f, ""
            self.check()

    def do_gmod(self):
        d = self.ask("folder", "Choose your Garry's Mod folder")
        if d:
            self.s.gmod = d
            self.check()

    def ask(self, what, title):
        """The system's own window for choosing: kdialog (every Deck has it), else zenity. (Not Tk's: see the top of this file)"""
        home = str(Path.home())
        if shutil.which("kdialog"):
            a = ["kdialog", "--title", title] + (["--getexistingdirectory", home] if what == "folder" else ["--getopenfilename", home, "Disc image (*.iso *.ISO)"])
        elif shutil.which("zenity"):
            a = ["zenity", "--file-selection", "--title", title, "--filename", home + "/"] + (["--directory"] if what == "folder" else ["--file-filter", "Disc image | *.iso *.ISO"])
        else:
            word = {"folder": "--gmod or --kh2 and the folder", "file": "--iso and the file"}[what]
            self.s.foot = f"No window for choosing here. In a console: bash setup.sh {word}"
            return ""
        p = subprocess.Popen(a, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL)
        self.choosing = True      # our window goes on being drawn meanwhile, but does nothing else
        while p.poll() is None:
            self.root.update()
            time.sleep(0.03)
        self.choosing = False
        return p.stdout.read().decode("utf-8", "surrogateescape").rstrip("\n") if p.returncode == 0 else ""

    def open(self, what):
        try:
            subprocess.Popen(["xdg-open", str(what)], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        except OSError:
            self.s.foot = f"It could not be opened: {what}"

    # -------- setup.py: started, heard, stopped
    def start(self, kind, words):
        self.child_id += 1
        me, self.kind = self.child_id, kind
        if self.proc and self.proc.poll() is None:      # an earlier look
            self.proc.terminate()
        a = [sys.executable, "-I", "-B", str(self.args.setup or HERE / "setup.py")] + words + self.args.more
        self.proc = p = subprocess.Popen(a, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=None, start_new_session=True)

        def read():
            for line in p.stdout:
                self.q.put((me, kind, line.decode("utf-8", "replace").rstrip("\r\n")))
            p.wait()
            self.q.put((me, kind, None))
        threading.Thread(target=read, daemon=True).start()

    def check(self):
        self.s.show_look()
        self.answer = None
        self.start("check", ["--check"] + self.s.choice())

    def tick(self):
        try:
            changed = False
            while True:
                try:
                    me, kind, line = self.q.get_nowait()
                except queue.Empty:
                    break
                if me != self.child_id:
                    continue
                changed = True
                if line is None:
                    if kind == "check":
                        self.s.heard_check(self.answer)
                    elif self.s.ended():
                        self.leave()
                        return
                elif kind == "check":
                    if line.startswith("{"):
                        self.answer = json.loads(line)
                elif line.startswith("@@"):
                    self.s.heard(json.loads(line[2:]))
        except Exception as e:      # one bad line must not end the window
            print(f"window: {type(e).__name__}: {e}", file=sys.stderr, flush=True)
        now = int(time.monotonic())
        if changed or self.old is None or (self.s.page == "build" and now != self.old):
            self.old = now
            self.paint()
        self.root.after(60, self.tick)

    def paint(self):
        if self.gone:
            return
        im, self.hot = self.s.draw(self.pen)
        self.photo = self.photo_of(im, "PPM")
        self.c.itemconfigure(self.item, image=self.photo)

    def close(self):
        s = self.s
        if self.choosing:
            return
        if s.running:
            if not s.stopping:
                s.close_after = not s.locked
                s.ask_stop()
                self.paint()
            return
        if self.proc and self.proc.poll() is None:
            self.proc.terminate()
        self.leave()

    def leave(self):
        self.gone = True
        self.root.destroy()


# ---------------------------------------------------------------- every page as a picture
def shots(out, k=1.0):
    out.mkdir(parents=True, exist_ok=True)
    pen, top = Pen(k), Path("/home/deck/Downloads/GMODHearts")
    good = {"ready": True, "kh2": {"kind": "pc", "path": "/home/deck/.local/share/Steam/steamapps/common/KINGDOM HEARTS -HD 1.5+2.5 ReMIX-", "ok": True},
            "gmod": {"path": "/run/media/deck/SD card/steamapps/common/GarrysMod", "ok": True}, "music": True, "minutes": "50 to 65", "need_gb": 18.2, "fine": ["Plug your Deck in: this takes a lot of power."]}
    s = State(top)

    def shot(n):
        s.draw(pen)[0].save(out / f"{n}.png")
    shot("1-look")
    s.heard_check(good); shot("2-ready")
    s.sel = 4; s.music = False; shot("2b-ready-music")
    s.heard_check({"ready": False, "page": {"page": "linux-gmod", "head": "Garry's Mod needs one change first", "commands": ["retry", "gmod", "close"],
                   "say": ["It is here as the Linux version. Setup needs the files of the Windows one.", "", "In Steam: Garry's Mod > gear wheel > Properties > Compatibility. Tick the box, choose a Proton version, and let Steam load the files.", "", "Then press Look again."]}}); shot("3-linux-gmod")
    s.started(); s.heard({"t": "parts", "names": ["Sora, forms and Keyblades", "Animations and sparks", "Light effects", "Faces and sounds", "Models", "Into Garry's Mod"]})
    s.heard({"t": "now", "part": 2, "say": "the light effects"}); s.heard({"t": "bar", "frac": 0.67}); s.t0 -= 1900; shot("4-build")
    s.ask_stop(); shot("5-stop")
    s.show_build(); s.heard({"t": "now", "part": 4, "say": "the models"}); s.heard({"t": "bar", "frac": 0.95}); s.heard({"t": "wait", "head": "One more thing", "say": "Please close Garry's Mod. Setup then goes on by itself."}); shot("6-wait")
    s.heard({"t": "go"}); s.heard({"t": "copy"}); s.heard({"t": "now", "part": 5, "say": "into Garry's Mod"}); shot("7-copy")
    s.heard({"t": "done", "notes": ["KH2's skateboard could not be made; everything else works. To try again, delete the folder /home/deck/Downloads/GMODHearts/build and run Setup again."], "work_gb": 12.1}); shot("8-done")
    s.heard({"t": "page", "head": "The drive is full", "say": ["The drive is full. Free some space, then press Try again: finished parts are kept.", "", "What is in your Garry's Mod now was not changed."], "commands": ["retry", "log", "close"]}); shot("9-full")


def main():
    a = argparse.ArgumentParser()
    a.add_argument("--top", type=Path, default=HERE.parents[3])
    for n in ("--kh2", "--iso", "--gmod"):
        a.add_argument(n, default="")
    a.add_argument("--setup", help="another setup.py (tests)")
    a.add_argument("--shots", type=Path)
    a.add_argument("--scale", type=float, default=1.0)
    args, args.more = a.parse_known_args()
    if args.shots:
        shots(args.shots, args.scale)
        return 0
    try:
        w = Window(args)
    except Exception as e:      # no screen, no Tk: setup.sh goes on as text
        print(f"window: could not open: {type(e).__name__}: {e}", file=sys.stderr)
        return 1
    if os.environ.get("GMODHEARTS_OPENED"):
        Path(os.environ["GMODHEARTS_OPENED"]).write_text("open")
    w.root.mainloop()
    return 0


if __name__ == "__main__":
    sys.exit(main())
