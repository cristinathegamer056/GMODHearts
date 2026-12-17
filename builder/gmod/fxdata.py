"""KH2 Keyblade effects for the Lua side (fx plan Task 2): the fxrec recording -> gen/fx.lua + VTF sources.

Input  <bake>/fx/kh2_fx.bin (+ .json)   PHF2 v4 as fxrec/phf2write.py writes it (Setup records it, steps/fxrec.py): KH2's own
                                        effect runtime, one 60 Hz frame per entry, textured triangle batches. Format and the
                                        reader are Dusklight's builder/sorabuild/fx/fxbake.py (the DDS decoder is a copy).
       <kh2>/<pkg>/original/obj/W_EX010.a.us   the user's own effect set (read only), for element 10's samples / colour keys
Output <out>/lua/kh2sora/gen/fx.lua     return { frameHz = 60, elements = { hit, hit_finish, hit_guard, kiseki, sys11, sys12, sys13, aerialrec, sys0..sys4 } }
                                        (unchanged by the formfx job: byte-identical for the same recording)
       <out>/materials/kh2sora/fx/fx<N>.vtf   (sources: <work>/materialsrc/kh2sora/fx/fx<N>.tga + .txt, vtex by the caller;
                                        fx<N>_<s><t> = a pack texture used with other clamps (s, t 0 / 1) than the Keyblade elements' fx<N>,
                                        or with more than one clamp setting in the packs)
       <out>/data_static/kh2sora/fx/<pack>.dat   (formfx) the Drive form effects, packs drive / valor / wisdom / final / master / limit / anti / ground / air,
                                        format builder/gmod/fxpack.py, read by core/fxpack.lua
       <out>/lua/kh2sora/gen/fxdrive.lua  (formfx) the index of those packs, I below

  Drive form effects (formfx job; the recording = builder/sorabuild/steps/fxrec.py KEEP). Element names are the recording's
  own "<prefix>.<KH2 element id>" (sora = P_EX100.a.us, valor = P_EX100_BTLF, wisdom = P_EX100_MAGF, final = P_EX100_ULTF,
  master = P_EX100_TRIF, limit = P_EX100_KH1F, anti = P_EX100_HTLF).
  A decoded element (core/fxpack.lua) has gen/fx.lua's element shape plus
      bone      the recording's bone word (the words: DATA PAX entry +6; what each one means: below): < 0x4000 = a KH2 body bone index
                (P_EX100 skeleton), but a hit spark's 0 = no bone (PAX flags 0): it goes at the hit point;
                0x4000 (16384) = the actor root;
                0x4003 (16387) = the Keyblade tip (EXE: the weapon's collision row type 15): sora.33 (Finishing Leap), sora.44
                (Explosion), limit.20 .21 .22 .36 .38 .55 .56, wisdom.25-43, each spell's cast glow .0~<f> and .1;
                0x4005 / 0x4006 = the right / left Keyblade hand (178 / 86: Kairi sora_form.h, GUESS);
                0x4009 (16393) = Sora's collision row type 9, 105 cm over his root (EXE): cure .3 / .4; 0x4004 (16388) = the left Keyblade's tip (EXE): blizzard .7.
                core/fxdrive.lua bone_name gives each its place (0x4004: his origin)
      loop      true when KH2 plays it as a loop (kh2_fx.json "loops" > 0): KH2's code ends it (entry loops end with A121: Kairi GUESS)
      recorded  the recorded frame count, only when the frames were cut at FORM_FRAME_CAP (a 600-frame loop recording)
  I = { frameHz = 60,
        change = {"sora.1", ...}   drive-in set: A120 (slot 210) frame 0 effect triggers sora.1..13 (DATA recipe actor 0)
        revert = {"sora.15", ...}  revert set sora.15..27 (no motion starts them; Kairi sora_form.h FX_REVERT, GUESS-light)
        quickrun = {"sora.110", "sora.111"}   base Quick Run LV2 / LV3 (EXE)
        packs = { drive = { file = "data_static/kh2sora/fx/drive.dat", elements = n, bytes = n }, valor = ..., wisdom, final }
        pack_of = { ["sora.1"] = "drive", ["valor.13"] = "valor", ... }   every packed element -> its pack
        triggers = { [seq] = { {gfr, elem}, ... } }   base Sora's own effect_caster rows for the drive elements (A120 = "drivein": slots.json names slot 210 since the drive merge)
        ground = { a314 = {"sora.30", ...}, a315 = ..., a316, a318, a319, a320, a321 = ... }   (formfx2 / formfx3) base Sora's
                  ground abilities (stages A / B / C, Retaliating Slash a321 too), pack "ground"
        air = { a343 = {"sora.35", ...}, a346 = {"sora.51", "sora.52"} }   (formfx3) Aerial Finish / Magnet Burst, pack "air"
        bodyhit = { [atkp EffectOnHit] = elem }   (formfx3) the hit spark of an ability's BODY volume (gen/bodyvol.lua), not a Keyblade hit
        forms = { valor = { elements = {...}, entry = {...}, aerialrec = "valor.0", triggers = { [seq] = { {gfr, elem}, ... } } },
                  wisdom = ..., final = ..., master, limit, anti = ... } }
                  (formfx2) anti / limit .hit = { [atkp EffectOnHit] = elem } their own hit sparks (DATA PAX key words);
                  limit .code = { charge, shot, trail, catch, arcanum = { .. } } started by KH2's code (Kairi GUESS-light)
      Only the recorded elements are listed. entry = the A121 (slot 215) frame-0 set .1..12 + .100..102 (DATA recipe, every form);
      aerialrec = the form's Aerial Recovery element (valor / wisdom .0 at slot 162, final .64 at slot 160: DATA recipe).
      triggers = the recipe's effect_caster rows (frame trigger 1, DATA P_EX100*.mset via sounds_recipe.json) of that form's
      actor, keyed by the slots.json sequence name of the slot ("a304" = slot 620) or "s<slot>" for a slot slots.json lacks
      (215 entry, 210 drive-in, 160 Final's E212); gfr = the motion frame (GFR). No <bake>/sounds/sounds_recipe.json = no triggers.
      No drive / form element in the recording = no fxdrive.lua and no packs (one log line).

  E = { frames = { { batches = { { tex = "fx3", blend = 0|1, flags = int, verts = { x,y,z, ox,oy, u,v, r,g,b,a, ... } } } } } }
      x,y,z   KH2 cm in the Sora frame (+x left, +y up, +z forward, as gen/blade.lua): an unbound element's recorded point p
              (KH2 effect space, y DOWN) becomes (-p.x, -p.y, p.z); a bound one (PAX flag bit 0 set, bit 2 clear; `bound = true`
              on the element) (p.x, -p.y, -p.z). Dusklight core/kh2fx.cpp place(). DATA fxrec + PUBLIC (kh2fx.hpp)
      ox, oy  the camera-space offset of a billboard (batch flags bit 0), camera right and UP in KH2 cm (the recording's y is
              DOWN: oy = -off.y). The offset's forward part is not written (0 for 92% of the offset vertices; GUESS: a depth push)
      u, v    texture coordinates as recorded; r,g,b,a 0..255: KH2's colour x 1.992188, clamped (fxbake)
      blend   0 additive (dest ONE), 1 alpha (dest INVSRCALPHA); a batch with any other blend is dropped (fxbake: blend 2)
      flags   PHF2 batch flags: 1 offsets (billboard), 2 sorted, 4 upright, 8 ribbon
  T = kiseki = { tex, blend, color = {r,g,b}, samples = 8, segs = M, keys = {...} }
      element 10 is a ribbon KH2 builds from the blade's motion at run time: the recording has no shape, so only its first frame
      (texture, blend, vertex colour) is read, as fxbake does. segs = M = the ribbon mesh's segment count (recording: 6 vertices per
      segment; cross-checked with the DPX header word 0 = 2M+2 of W_EX010.a.us; GUESS-light, not traced in the exe); samples = the PPP command byte +0xE of
      pppRyjDrawShipolyBone (8; DATA W_EX010.a.us); keys = the raw parameter words and key lists of element 10's pppColAccele / pppColMove / pppColor
      commands (`colAccele` / `colMove` / `color`: params = u32 words, lists = { { {time, w1, w2}, ... } }; time 0x1000 = 1.0,
      a value word = two s16 (GUESS); our notes section 1.2). Without W_EX010.a.us: samples / keys are left out.
  frameHz = 60: fxrec records with frame time 1.0, so a KH2 30 Hz step is already held for two recorded frames (research B, EXE
      EXE); every recorded frame is kept and played at 60 per second (see the task report for the check on `hit`).
"""
import json
import os
import shutil
import struct
import zlib

from . import combatdata, fxpack, textures

FRAME_HZ = 60
# element name in the PHF2 file -> key in fx.lua (research B / plan: hit = W_EX010 1, hit_finish = 2, hit_guard = 3, kiseki = 10,
# sys11 / 12 / 13 = 00effect.bar system 11 / 12 / 13)
ELEMENTS = {"kbappear": "w_ex010.0",   # the Keyblade appears (EXE), bound to the weapon's bone 2
            "hit": "w_ex010.1", "hit_finish": "w_ex010.2", "hit_guard": "w_ex010.3", "kiseki": "w_ex010.10",
            "sys11": "system.11", "sys12": "system.12", "sys13": "system.13", "aerialrec": "sora.0",
            # items task 1: element 0 = any item used (EXE), 1..4 = Potion / Hi-Potion / Ether / Elixir (DATA 03system item +6)
            "sys0": "system.0", "sys1": "system.1", "sys2": "system.2", "sys3": "system.3", "sys4": "system.4"}
KISEKI = "kiseki"
# formfx job: the Drive form effects. Ids and tags: builder/sorabuild/steps/fxrec.py KEEP (the recording's keep list)
DRIVE_SETS = {"change": list(range(1, 14)), "revert": list(range(15, 28)), "quickrun": [110, 111]}   # sora.<id>
# formfx2 / formfx3 jobs: base Sora's abilities that start effects ({slots.json name of the move: sora.<id>}; the names not in
# slots.json yet = core/combo.lua motion_name of the KH2 motion id, as the abilities B / C plans name them). Their frames are in
# index.triggers, keyed "s<slot>" until slots.json names the slot. Start none (DATA recipe actor 0): A310 Upper Slash, A311 Slapshot,
# A312 Dodge Slash, A313 Slide Dash, A340 / A341 / A345 Aerial Sweep / Spiral / Dive, A342 Horizontal Slash.
# Two packs: Aerial Finish is on by default (kh2sora_feature_airfinish) and the ground abilities are not, so a Sora without them
# reads only the small air pack.
GROUND_SETS = {"a314": [30, 31, 32],          # Guard Break, slot 660
               "a315": [44, 45, 46, 47, 48],  # Explosion, slot 664
               "a316": [33, 34],              # Finishing Leap, slot 668
               "a318": [53, 54, 55, 56],      # Flash Step, slot 676
               "a319": [49, 50],              # Vicinity Break, slot 680
               "a320": [40, 41],              # Counterguard, slot 684 (KH2's own name A317)
               "a321": [39]}                  # Retaliating Slash, slot 688 (KH2's own name A344)
AIR_SETS = {"a343": [35, 36, 37, 38],         # Aerial Finish, slot 776
            "a346": [51, 52]}                 # Magnet Burst, slot 788
# atkp EffectOnHit n -> Sora's own hit spark (PAX key word 1 + mask 1 << (n - 1), DATA P_EX100.a.us; EXE takes the attack
# OWNER's set). Used by (DATA atkp): 2 = Explosion 911 / 912, Counterguard 1581, Vicinity Break 1869, Magnet Burst 1901; 3 = Finishing
# Leap 854; 1 = Magnet Burst 1903. That a body volume's owner is Sora's own set, not the Keyblade's = GUESS-light (they are
# P_EX100.mdlx collision rows). The sparks go in the pack of the abilities that use them: .42 / .43 ground, .14 air
BODY_HIT = {1: 14, 2: 42, 3: 43}
GROUND_HITS, AIR_HITS = (42, 43), (14,)
FORM_PREFIXES = ("valor", "wisdom", "final", "master", "limit", "anti")
FORM_ACTORS = {"valor": "10", "wisdom": "11", "final": "14", "master": "13", "limit": "12", "anti": "15"}   # sounds_recipe.json actor ids (DATA recipe "name")
SORA_ACTOR_ID = "0"
FORM_ENTRY = list(range(1, 13)) + [100, 101, 102]   # A121 slot 215 @0 (DATA recipe actors 10 / 11 / 14)
# slot 162 @0; Final's E212 and Anti's F212 slot 160 @0 (DATA recipe)
FORM_AERIALREC = {"valor": 0, "wisdom": 0, "final": 64, "master": 0, "limit": 0, "anti": 0}
# a form's own hit sparks: atkp EffectOnHit n -> element. KH2 takes the attack owner's set's record with key word 1 and mask
# 1 << (n - 1) (EXE, fx research 1.2; key words +8 / +0xC of the PAX entry: DATA P_EX100_HTLF / _KH1F.a.us). Anti has no
# Keyblade: every hit uses these. limit.25 = a Limit shot on a wall or an invulnerable target (core/fxpick.lua hit_spark). Limit: hits whose owner is Sora's body, not the Keyblade (which rows those are: GUESS).
FORM_HIT = {"anti": {1: 13, 2: 16, 3: 14, 4: 15}, "limit": {1: 24, 2: 37, 3: 46}}
# started by KH2's code, no motion trigger: what each one is = Kairi sora_limfx.h:15-17 (GUESS-light)
# arcanum = Ars Arcanum's blade glows, right hand .35 and Keyblade tip .36 (one key, a list)
FORM_CODE = {"limit": {"charge": 20, "shot": 23, "trail": 32, "catch": 34, "arcanum": [35, 36]}}
# wisdom task 9: his bullet, its ends by SubId / 256 (core/shots.lua burst: GUESS-light), the Quick Run effect by ability level (EXE
# EXE: id = level + 0x6C; LV1 has none, base Sora's are `quickrun` above). cl_shots.lua asks for them: KH2Sora.FX.code
FORM_CODE["wisdom"] = {"shot": 20, "end0": 21, "end3": 22, "end5": 24, "qrun2": 110, "qrun3": 111, "qrun4": 112}
# frames kept of one drive / form element: the 600-frame loop recordings (fxrec --frames 600) would make the files huge.
# 160 = A120 CHANGEFORM's length (DATA sora_motion.bin slot 210, driveforms research 3): the drive-in loops (sora.2..13) cannot
# outlive the motion that starts them (Kairi: gone at the body swap). The form entry loops (A121, 6 GFR) get the same cap = GUESS
# (KH2's code ends them; Kairi fades them 15 frames after A121, sora_form.h:331). A one-shot (kh2_fx.json loops 0) is never cut:
# Master's D334 spin (master.20) is longer (formfx2).
FORM_FRAME_CAP = 160
# magic task 3: the spell effects (recording: builder/sorabuild/steps/fxrec.py MAG_*; names "<spell>_<tier>.<id>", the cast-glow
# loop-end tails "<spell>_<tier>.0~<cast frame>"). Fire / Blizzard / Thunder / Cure = stage 1 (magic design
# decision 1 A), Magnet / Reflect = stage 2.
MAGIC_SPELLS = ("fire", "blizzard", "thunder", "cure", "magnet", "reflect")
# the spell's cast motions (KH2 motion id = magc slot / 4) -> cast frame (trigger 17): DATA 00battle magc + P_EX100.mset (magic
# research M3). Cure has no finisher motion (slot 264 absent, DATA magc). The glow tail recorded at that frame plays on that motion.
MAGIC_MOTIONS = {"fire": {56: 22, 57: 28, 58: 28}, "blizzard": {59: 16, 60: 40, 61: 36}, "thunder": {62: 18, 63: 34, 64: 30},
                 "cure": {65: 18, 67: 30}, "magnet": {68: 34, 70: 30}, "reflect": {71: 0, 72: 0, 73: 0}}
# Fire 6..12, Blizzard 7 and Reflect 12..16 = the casting forms' (formmagic; DATA the scripts)
# not shipped: Reflect 7..11 = no drawing the script starts (DATA reflect script: the forms' are 12 / 13 for 0 / 1, the bursts + 10)
# Magnet 5 / 6 are started by no line of its script either (DATA magnet script)
MAGIC_SKIP = {"magnet": {5, 6}, "reflect": set(range(7, 12))}
MAGIC_NO_GLOW = ("reflect",)   # its MAGIC_START starts no element (-1) and element 0 is the barrier (DATA reflect script)
MAGIC_LIFE = {"magnet": {3: {1: 302, 2: 340, 3: 378}}}   # frames kept of a loop the script ends: grow + hold + shrink (DATA magi m[17..19]), the longest form's (Master; base 167 / 190 / 213)
MAGIC_GLOW = 0   # element 0 = the cast glow loop (GUESS-light, Dusklight fxbake): only its tails ship, the raw 600-frame loop does not
RECIPE_REL = os.path.join("sounds", "sounds_recipe.json")
SLOTS_JSON = os.path.join(os.path.dirname(os.path.abspath(__file__)), "slots.json")
SRC_NAME = "kh2_fx.bin"
PKG_ORDER = ["kh2_first", "kh2_second", "kh2_third", "kh2_fourth", "kh2_fifth", "kh2_sixth"]   # later packages override (phf2write.kh2_path)
SORA_WEAPON_SET = "obj/W_EX010.a.us"
PPP_SHIPOLY_BONE = 0xC8   # command id (table index + 1) of pppRyjDrawShipolyBone in element 10's table (DATA W_EX010.a.us + EXE name table, fx-research-B 1.2)
SHIPOLY_BONE_PARAMS = 0x14   # its parameter block size in bytes (DATA W_EX010.a.us, fx-research-B 1.2: "20-byte parameter block")
KEY_COMMANDS = {0x1F: "colAccele", 0x27: "colMove", 0x2B: "color"}   # ids (index + 1) of pppColAccele, pppColMove, pppColor: DATA W_EX010.a.us dpd 4 command table + EXE names (fx-research-B 1.2)
KEY_END = 0xFFFFF000     # key-list terminator word: DATA W_EX010.a.us (every list ends with it, fx-research-B 1.2)
COLOR_SCALE = 1.992188   # KH2 vertex colour x 1.992188, clamped: the factor Dusklight fxbake.py / Kairi use (PUBLIC); no exe address traced here, GUESS-light
# D3D destination blend of a recorded batch: 2 = ONE (additive), 6 = INVSRCALPHA (alpha), others dropped: DATA PHF2 recording (fxbake.py)
BLEND_ONE, BLEND_INVSRCALPHA = 2, 6

HEAD = struct.Struct("<4sIIIII")
TEXENT = struct.Struct("<II")
EFFENT = struct.Struct("<32sIIIIIhHI")
BATCH = struct.Struct("<HBB4B4B4Bf4f4f3f3f3f9fII")
VERT = struct.Struct("<3f3f2fHH4H")


class Phf2:
    """PHF2 v4 reader (fxbake.Phf2; the kh2_fx.bin is small here, so it is read whole)"""

    def __init__(self, path):
        with open(path, "rb") as f:
            self.raw = f.read()
        try:
            magic, ver, nt, ne, tt, et = HEAD.unpack_from(self.raw, 0)
            if magic != b"PHF2" or ver != 4:
                raise ValueError("not a PHF2 v4 file")
            self.textures = [TEXENT.unpack_from(self.raw, tt + 8 * i) for i in range(nt)]
            self.effects = {}
            for i in range(ne):
                nm, off, _ps, _us, nf, _fl, bone, pf, _r = EFFENT.unpack_from(self.raw, et + EFFENT.size * i)
                self.effects[nm.split(b"\0", 1)[0].decode()] = (off, nf, bone, pf)
        except (struct.error, ValueError) as e:
            raise ValueError(f"{path}: {e}")

    def texture(self, i):
        off, size = self.textures[i]
        return self.raw[off:off + size]

    def frames(self, name, count=0):
        """[[(batch tuple, [vertex tuple])]] per frame; count > 0 = only the first `count` frames"""
        off, nf, _bone, _pf = self.effects[name]
        table = struct.unpack_from(f"<{nf + 1}I", self.raw, off)
        base = off + 4 * (nf + 1)
        out = []
        for i in range(min(nf, count) if count else nf):
            d = zlib.decompress(self.raw[base + table[i]:base + table[i + 1]])
            (nb,) = struct.unpack_from("<I", d, 0)
            q, fr = 4, []
            for _ in range(nb):
                b = BATCH.unpack_from(d, q)
                q += BATCH.size
                nv = b[43]
                fr.append((b, [VERT.unpack_from(d, q + k * VERT.size) for k in range(nv)]))
                q += VERT.size * nv
            out.append(fr)
        return out


# ---- DDS -> BGRA8 (fxbake.decode_dxt5 / dds_bgra; DXT5 and uncompressed 32-bit, the textures are small)
def _c565(c):
    return ((c >> 11) & 31) * 255 // 31, ((c >> 5) & 63) * 255 // 63, (c & 31) * 255 // 31


def decode_dxt5(data, w, h):
    out = bytearray(w * h * 4)
    q = 0
    for by in range(0, h, 4):
        for bx in range(0, w, 4):
            a0, a1 = data[q], data[q + 1]
            abits = int.from_bytes(data[q + 2:q + 8], "little")
            c0, c1 = struct.unpack_from("<HH", data, q + 8)
            cbits = struct.unpack_from("<I", data, q + 12)[0]
            q += 16
            p0, p1 = _c565(c0), _c565(c1)
            if c0 > c1:
                pal = [p0, p1, tuple((2 * p0[i] + p1[i]) // 3 for i in range(3)), tuple((p0[i] + 2 * p1[i]) // 3 for i in range(3))]
            else:
                pal = [p0, p1, tuple((p0[i] + p1[i]) // 2 for i in range(3)), (0, 0, 0)]
            if a0 > a1:
                apal = [a0, a1] + [((7 - i) * a0 + i * a1) // 7 for i in range(1, 7)]
            else:
                apal = [a0, a1] + [((5 - i) * a0 + i * a1) // 5 for i in range(1, 5)] + [0, 255]
            for py in range(4):
                for px in range(4):
                    x, y = bx + px, by + py
                    if x >= w or y >= h:
                        continue
                    i = py * 4 + px
                    c = pal[(cbits >> (2 * i)) & 3]
                    o = (y * w + x) * 4
                    out[o], out[o + 1], out[o + 2], out[o + 3] = c[2], c[1], c[0], apal[(abits >> (3 * i)) & 7]   # BGRA
    return bytes(out)


def dds_bgra(blob):
    if blob[:4] != b"DDS ":
        raise ValueError("not a DDS")
    hgt, wid = struct.unpack_from("<II", blob, 12)
    fourcc = blob[84:88]
    bpp = struct.unpack_from("<I", blob, 88)[0]
    body = blob[128:]
    if fourcc == b"DXT5":
        return wid, hgt, decode_dxt5(body, wid, hgt)
    if fourcc == b"\0\0\0\0" and bpp == 32:
        rm, gm, bm, am = struct.unpack_from("<IIII", blob, 92)
        out = bytearray(wid * hgt * 4)

        def shift(m):
            return (m & -m).bit_length() - 1 if m else 0

        sr, sg, sb, sa = shift(rm), shift(gm), shift(bm), shift(am)
        for i in range(wid * hgt):
            px = struct.unpack_from("<I", body, i * 4)[0]
            out[i * 4] = (px & bm) >> sb & 255
            out[i * 4 + 1] = (px & gm) >> sg & 255
            out[i * 4 + 2] = (px & rm) >> sr & 255
            out[i * 4 + 3] = (px & am) >> sa & 255 if am else 255
        return wid, hgt, bytes(out)
    raise ValueError(f"unsupported DDS {fourcc!r} {bpp} bpp")


# ---- W_EX010.a.us: element 10's samples and colour keys (DATA; layout from our notes 1.2, checked on the file)
def kh2_effect_file(kh2):
    """<kh2>/<pkg>/original/obj/W_EX010.a.us, the last package that has it (phf2write.kh2_path); None when absent"""
    hit = None
    for p in PKG_ORDER:
        c = os.path.join(kh2, p, "original", *SORA_WEAPON_SET.split("/"))
        if os.path.isfile(c):
            hit = c
    return hit


def pax_of(raw):
    """offset of the PAX in a file (a BAR with a type 0x12 entry, or the PAX itself); None when there is none"""
    base = 0
    if raw[:4] == b"BAR\x01":
        found = [struct.unpack_from("<I", raw, 0x18 + 0x10 * i)[0] for i in range(struct.unpack_from("<I", raw, 4)[0])
                 if struct.unpack_from("<H", raw, 0x10 + 0x10 * i)[0] == 0x12]
        if not found:
            return None
        base = found[0]
    return base if raw[base:base + 4] == b"PAX_" else None


def command_table(dpx):
    """the command table whose entry list holds pppRyjDrawShipolyBone (id 0xC8, parameter size 0x14; DATA): (offset, [(id, size, a, b)]).
    Table = u32 size, u16 0, u16 n, then n x (u32 id, u16 size, u16 flags, u32 a, u32 b); a / b are offsets from a block base that
    puts the first entry's data right behind the entries. None unless exactly one table matches"""
    found = []
    for o in range(0, len(dpx) - 8, 4):
        _x, z, n = struct.unpack_from("<IHH", dpx, o)
        if z != 0 or not 1 <= n <= 40 or o + 8 + 16 * n > len(dpx):
            continue
        ents, ok = [], True
        for i in range(n):
            cid, sz, _fl, a, b = struct.unpack_from("<IHHII", dpx, o + 8 + 16 * i)
            if not (cid < 0x100 and sz < 0x400 and a < b < 0x10000):
                ok = False
                break
            ents.append((cid, sz, a, b))
        if ok and any(e[0] == PPP_SHIPOLY_BONE and e[1] == SHIPOLY_BONE_PARAMS for e in ents):
            found.append((o, ents))
    return found[0] if len(found) == 1 else None


def kiseki_pax(raw):
    """{"segs_word": DPX word 0 (= 2M+2: GUESS-light, fits the recording), "samples": int, "keys": {...}} from W_EX010.a.us bytes; None when its layout is not as read"""
    base = pax_of(raw)
    if base is None:
        return None
    n = struct.unpack_from("<I", raw, base + 8)[0]
    dpx_at = base + struct.unpack_from("<I", raw, base + 12)[0]
    if not any(struct.unpack_from("<H", raw, base + 0x10 + 0x50 * i + 2)[0] == 10 for i in range(n)):
        return None   # no element id 10
    dpx = raw[dpx_at:]
    t = command_table(dpx)
    if t is None:
        return None
    o, ents = t
    data0 = o + 8 + 16 * len(ents) - ents[0][2]   # offsets are relative to a base where entry 0's data follows the entries
    out = {"segs_word": struct.unpack_from("<I", dpx, 0)[0], "keys": {}}
    for cid, sz, a, b in ents:
        p0, p1 = data0 + a, data0 + b
        if cid == PPP_SHIPOLY_BONE:
            out["samples"] = dpx[p0 + 0xE]   # parameter block byte +0xE (samples)
        elif cid in KEY_COMMANDS:
            words = list(struct.unpack_from(f"<{(p1 - p0 - sz) // 4}I", dpx, p0 + sz))
            lists, cur = [], []
            for w in words + [KEY_END]:
                if w == KEY_END:
                    if cur:
                        lists.append([cur[i:i + 3] for i in range(0, len(cur), 3)])
                    cur = []
                else:
                    cur.append(w)
            out["keys"][KEY_COMMANDS[cid]] = {"params": list(struct.unpack_from(f"<{sz // 4}I", dpx, p0)), "lists": lists}
    return out if len(out["keys"]) == len(KEY_COMMANDS) and "samples" in out else None


# ---- the Lua tables
def num(x, nd):
    s = f"{x:.{nd}f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def colour(c):
    return min(255, int(round(c / 32767.5 * COLOR_SCALE * 255)))


def convert_batch(b, vs, bound, tex_name):
    """(blend, flags, flat vertex Raw) of one PHF2 batch; None when its blend is not additive / alpha (dropped, as fxbake)"""
    en, dst = b[3], b[6]
    blend = 0 if dst == BLEND_ONE else (1 if dst == BLEND_INVSRCALPHA else 2)   # D3D: 2 ONE, 6 INVSRCALPHA, 1 ZERO
    if not en or blend == 2:
        return None
    flat = []
    for p in vs:
        x, y, z = (p[0], -p[1], -p[2]) if bound else (-p[0], -p[1], p[2])
        flat += [num(x, 3), num(y, 3), num(z, 3), num(p[3], 3), num(-p[4], 3), num(p[6], 5), num(p[7], 5),
                 *[str(colour(c)) for c in p[10:14]]]
    return blend, b[2], combatdata.Raw("{" + ",".join(flat) + "}")


def element_table(frames, bound, tex_name):
    out = []
    for fr in frames:
        bs = []
        for b, vs in fr:
            c = convert_batch(b, vs, bound, tex_name)
            if c is None:
                continue
            t = {"blend": c[0], "flags": c[1], "verts": c[2]}
            if b[0] < 0xFFFE:
                t["tex"] = tex_name(b[0])
            bs.append(t)
        out.append({"batches": bs})
    return {"frames": out}


def kiseki_table(src, name, tex_name, pax, log):
    fr = src.frames(name, 2)
    first = next((b for f in fr for b in f if b[1]), None)
    if first is None:
        log("fx: kiseki (%s) has no vertices in its first frames: left out" % name)
        return None
    b, vs = first
    blend = 0 if b[6] == BLEND_ONE else (1 if b[6] == BLEND_INVSRCALPHA else 2)
    t = {"blend": blend if b[3] and blend != 2 else 0, "color": [colour(c) for c in vs[0][10:13]]}
    if b[0] < 0xFFFE:
        t["tex"] = tex_name(b[0])
    segs = len(vs) // 6 if len(vs) % 6 == 0 else None
    if pax is not None:
        t["samples"] = pax["samples"]
        t["keys"] = pax["keys"]
        w = pax["segs_word"]
        if w >= 2 and w % 2 == 0 and segs is not None and (w - 2) // 2 != segs:
            log("WARNING fx: kiseki segs %d (recording: 6 vertices per segment) != DPX header %d = 2M+2 (M %d): keeping the recording's"
                % (segs, w, (w - 2) // 2))
        if segs is None and w >= 2 and w % 2 == 0:
            segs = (w - 2) // 2
    if segs is not None:
        t["segs"] = segs
    return t


def clamp_flags(frames_of):
    """texture index -> {(clamp u, clamp v)} over every batch that uses it (frames_of = [frames per element]). More than one setting:
    the Keyblade elements (gen/fx.lua) get one clamped VTF and a log line (write_textures), the packs one VTF per setting
    (build_drive tex_name)"""
    use = {}
    for frames in frames_of:
        for fr in frames:
            for b, vs in fr:
                if b[0] < 0xFFFE and vs:
                    use.setdefault(b[0], set()).add((bool(b[12]), bool(b[13])))
    return use


def write_textures(src, used, clamps, work, log, extra=None):
    """fx<N>.tga + .txt per used texture; extra = {name: (texture index, clamps set)} more files (formfx: the Drive form
    textures, fx<N>_<s><t> when the Keyblade elements use fx<N> with other clamps)"""
    d = os.path.join(work, "materialsrc", "kh2sora", "fx")
    if os.path.isdir(d):
        shutil.rmtree(d)
    os.makedirs(d)
    names = []
    for nm, (i, cl) in sorted((extra or {}).items()):
        w, h, bgra = dds_bgra(src.texture(i))
        cs, ct = any(c[0] for c in cl), any(c[1] for c in cl)
        if len(cl) > 1:
            log("fx: texture %s is used with %s: written with clamps=%d clampt=%d" % (nm, sorted(cl), cs, ct))
        with open(os.path.join(d, nm + ".tga"), "wb") as f:
            f.write(textures.tga(w, h, bgra))
        with open(os.path.join(d, nm + ".txt"), "w", encoding="ascii", newline="\n") as f:
            f.write(textures.vtex_txt(cs, ct))
        names.append(os.path.join(d, nm + ".txt"))
    for i in sorted(used):
        w, h, bgra = dds_bgra(src.texture(i))
        cs = any(c[0] for c in clamps.get(i, ()))
        ct = any(c[1] for c in clamps.get(i, ()))
        if len(clamps.get(i, ())) > 1:
            log("fx: texture fx%d is used with %s: written with clamps=%d clampt=%d" % (i, sorted(clamps[i]), cs, ct))
        with open(os.path.join(d, f"fx{i}.tga"), "wb") as f:
            f.write(textures.tga(w, h, bgra))
        with open(os.path.join(d, f"fx{i}.txt"), "w", encoding="ascii", newline="\n") as f:
            f.write(textures.vtex_txt(cs, ct))
        names.append(os.path.join(d, f"fx{i}.txt"))
    return names


def clear_output(out):
    gen = os.path.join(out, "lua", "kh2sora", "gen")
    for n in ("fx.lua", "fxdrive.lua"):
        if os.path.isfile(os.path.join(gen, n)):
            os.remove(os.path.join(gen, n))
    shutil.rmtree(os.path.join(gen, "fx"), ignore_errors=True)   # formfx: an older layout's per-element files
    shutil.rmtree(os.path.join(out, "data_static", "kh2sora", "fx"), ignore_errors=True)   # formfx: the Drive form packs
    shutil.rmtree(os.path.join(out, "materials", "kh2sora", "fx"), ignore_errors=True)


# ---- formfx job: the Drive form effects
def drive_names(effects):
    """{set: [names]} of DRIVE_SETS that the recording holds, in id order"""
    return {k: ["sora.%d" % i for i in ids if "sora.%d" % i in effects] for k, ids in DRIVE_SETS.items()}


def ability_names(effects, sets):
    """{move: [names]} of `sets` (GROUND_SETS / AIR_SETS) that the recording holds"""
    out = {k: ["sora.%d" % i for i in ids if "sora.%d" % i in effects] for k, ids in sets.items()}
    return {k: v for k, v in out.items() if v}


def form_names(effects, form):
    """the recording's elements of one form, in id order"""
    pre = form + "."
    return sorted((n for n in effects if n.startswith(pre) and n[len(pre):].isdigit()), key=lambda n: int(n[len(pre):]))


def json_loops(bake):
    """{name: loops} from <bake>/fx/kh2_fx.json (phf2write); {} when missing / unreadable"""
    try:
        with open(os.path.join(bake, "fx", "kh2_fx.json"), encoding="utf-8") as f:
            return {k: int(v.get("loops") or 0) for k, v in json.load(f).get("effects", {}).items()}
    except (OSError, ValueError, AttributeError):
        return {}


def seq_names():
    """slot -> slots.json sequence name (the first name of a slot, file order)"""
    with open(SLOTS_JSON, encoding="utf-8") as f:
        names = json.load(f)
    out = {}
    for n, sl in names.items():
        out.setdefault(int(sl), n)
    return out


def recipe_triggers(recipe, actor, keep, log):
    """{seq: [[gfr, elem], ...]} of one recipe actor's effect_caster rows whose element is in `keep` (a row for an element the
    recording lacks is logged once and left out); None when the actor is not in the recipe"""
    a = (recipe.get("actors") or {}).get(actor)
    if not isinstance(a, dict):
        return None
    names, out, miss = seq_names(), {}, set()
    for sl in sorted(a.get("slots", {}), key=int):
        for t in a["slots"][sl].get("triggers", []):
            if t.get("type") != "effect_caster" or "fx" not in t:
                continue
            e = t["fx"]
            if e not in keep:
                miss.add(e)
                continue
            out.setdefault(names.get(int(sl), "s%d" % int(sl)), []).append([int(t.get("frame", 0)), e])
    if miss:
        log("fx: recipe actor %s starts %s, not in the recording: left out" % (actor, " ".join(sorted(miss))))
    return out


def read_recipe(bake, log):
    p = os.path.join(bake, RECIPE_REL)
    if not os.path.isfile(p):
        log("fx: no %s: the Drive form effects get no motion triggers" % p)
        return None
    try:
        with open(p, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError) as e:
        log("WARNING fx: %s unreadable (%s): no motion triggers" % (p, e))
        return None


def drive_frames(src, name, cap):
    """(raw PHF2 frames, cut at `cap`; bound flag; bone; recorded frame count or 0) of one drive / form element"""
    _off, nf, bone, pf = src.effects[name]
    return src.frames(name, cap if cap and nf > cap else 0), bool(pf & 1) and not pf & 4, bone, (nf if cap and nf > cap else 0)


def pack_frames(frames, bound, tex_name):
    """raw PHF2 frames -> fxpack.encode_element's frames: [[(tex name, blend, flags, [11 floats])]], the values gen/fx.lua would
    hold (convert_batch's transform and colours, unrounded)"""
    out = []
    for fr in frames:
        bs = []
        for b, vs in fr:
            en, dst = b[3], b[6]
            blend = 0 if dst == BLEND_ONE else (1 if dst == BLEND_INVSRCALPHA else 2)
            if not en or blend == 2:
                continue
            rows = []
            for q in vs:
                x, y, z = (q[0], -q[1], -q[2]) if bound else (-q[0], -q[1], q[2])
                rows.append((x, y, z, q[3], -q[4], q[6], q[7], *[colour(c) for c in q[10:14]]))
            bs.append((tex_name(b[0], bool(b[12]), bool(b[13])) if b[0] < 0xFFFE else None, blend, b[2], rows))
        out.append(bs)
    return out


def pack_path(out, pack):
    return os.path.join(out, "data_static", "kh2sora", "fx", "%s.dat" % pack)


def magic_names(effects):
    """{spell: {tier: [recorded names]}} of MAGIC_SPELLS, id order (tails after their base id); the cast-glow loop itself and
    MAGIC_SKIP ids left out"""
    out = {}
    for sp in MAGIC_SPELLS:
        for lv in (1, 2, 3):
            pre = "%s_%d." % (sp, lv)
            got = []
            for n in effects:
                if not n.startswith(pre):
                    continue
                rest = n[len(pre):]
                base, _, tail = rest.partition("~")
                if not base.isdigit() or (tail and not tail.isdigit()):
                    continue
                i = int(base)
                if i in MAGIC_SKIP.get(sp, ()) or (i == MAGIC_GLOW and not tail and sp not in MAGIC_NO_GLOW):
                    continue
                got.append(((i, int(tail) if tail else -1), n))
            if got:
                out.setdefault(sp, {})[lv] = [n for _k, n in sorted(got)]
    return out


def magic_life(n):
    """the frames kept of a looping spell element (MAGIC_LIFE), None = no rule of its own"""
    sp, _, rest = n.partition("_")
    lv, _, i = rest.partition(".")
    return MAGIC_LIFE.get(sp, {}).get(int(i) if i.isdigit() else -1, {}).get(int(lv) if lv.isdigit() else 0)


def magic_index(names, packed):
    """gen/fxdrive.lua `magic`: {spell: {tier: {elements = [...], glow = {[motion id] = tail name}}}} over the packed names"""
    out = {}
    for sp, tiers in names.items():
        for lv, ns in tiers.items():
            ns = [n for n in ns if n in packed]
            el = [n for n in ns if "~" not in n]
            glow = {}
            for mid, f in sorted(MAGIC_MOTIONS[sp].items()):
                t = "%s_%d.%d~%d" % (sp, lv, MAGIC_GLOW, f)
                if t in ns:
                    glow[mid] = t
            if not el and not glow:
                continue
            d = {"elements": el}
            if glow:
                d["glow"] = glow
            out.setdefault(sp, {})[lv] = d
    return out


def build_drive(src, bake, out, base_clamps, log):
    """the Drive form packs + the gen/fxdrive.lua index. base_clamps = {texture index: (clamp s, clamp t)} the Keyblade elements
    already decided (their VTFs stay as they were); a drive batch using one with other clamps gets its own VTF fx<N>_<s><t>.
    Returns (index table or None, {VTF name: (texture index, clamps set)} of the textures the packs use)"""
    loops = json_loops(bake)
    sets = drive_names(src.effects)
    forms = {f: form_names(src.effects, f) for f in FORM_PREFIXES}
    mnames = magic_names(src.effects)
    ground, air = ability_names(src.effects, GROUND_SETS), ability_names(src.effects, AIR_SETS)
    hits = {n: "sora.%d" % i for n, i in BODY_HIT.items() if "sora.%d" % i in src.effects}
    if not any(sets.values()) and not any(forms.values()) and not ground and not air and not hits:
        log("fx: no Drive form effects in the recording (sora.1.., %s) and no ability effects (sora.14, .30-.56): none drawn" % " / ".join(FORM_PREFIXES))
        if not mnames:
            return None, {}
    if not mnames:
        log("fx: no spell effects in the recording (fire_1.. / blizzard / thunder / cure): magic draws none")
    recipe = read_recipe(bake, log)
    packs = {}
    if any(sets.values()):
        packs["drive"] = sorted({n for v in sets.values() for n in v}, key=lambda n: int(n.split(".")[1]))
    for f in FORM_PREFIXES:
        if forms[f]:
            packs[f] = forms[f]
    for pk, moves, ids in (("ground", ground, GROUND_HITS), ("air", air, AIR_HITS)):
        names = [n for k in sorted(moves) for n in moves[k]] + ["sora.%d" % i for i in ids if "sora.%d" % i in src.effects]
        if names:
            packs[pk] = names
    if mnames:
        packs["magic"] = [n for sp in MAGIC_SPELLS for lv in (1, 2, 3) for n in mnames.get(sp, {}).get(lv, [])]
    raw = {n: drive_frames(src, n, (magic_life(n) or FORM_FRAME_CAP) if loops.get(n, 1) else 0) for names in packs.values() for n in names}
    dclamps = clamp_flags([r[0] for r in raw.values()])
    used = {}

    def tex_name(i, cs, ct):
        """fx<N> when texture N has one use: the Keyblade elements' with these clamps, or (not theirs) the same clamps in every pack
        batch; else fx<N>_<s><t>, its own VTF with this batch's clamps (the Keyblade VTFs stay as they were; formfx2: a pack
        texture used wrapped and clamped gets both, a wrapped batch's u / v run to about 2: DATA recording)"""
        if base_clamps[i] != (cs, ct) if i in base_clamps else len(dclamps.get(i, ())) > 1:
            nm = "fx%d_%d%d" % (i, cs, ct)
            used[nm] = (i, {(cs, ct)})
        else:
            nm = "fx%d" % i
            used[nm] = (i, dclamps.get(i, set()) if i not in base_clamps else {base_clamps[i]})
        return nm

    d = os.path.join(out, "data_static", "kh2sora", "fx")
    os.makedirs(d, exist_ok=True)
    index = {k: v for k, v in sets.items()}
    for k, v in (("ground", ground), ("air", air), ("bodyhit", hits)):
        if v:
            index[k] = v
    index["packs"] = {}
    index["pack_of"] = {}
    err = {"err_pos": 0.0, "err_off": 0.0, "err_uv": 0.0}
    total = 0
    for pk, names in packs.items():
        payloads, nv = [], 0
        for n in names:
            frames, bound, bone, rec = raw[n]
            p, st = fxpack.encode_element(pack_frames(frames, bound, tex_name), bound, bone, bool(loops.get(n)), rec, None)
            if pk == "magic" and not st["verts"]:
                log("fx: magic %s draws nothing (every triangle alpha 0 / additive black): left out" % n)
                continue
            payloads.append((n, p))
            nv += st["verts"]
            for k in err:
                err[k] = max(err[k], st[k])
            index["pack_of"][n] = pk
        size = fxpack.write_pack(pack_path(out, pk), payloads)
        total += size
        index["packs"][pk] = {"file": "data_static/kh2sora/fx/%s.dat" % pk, "elements": len(payloads), "bytes": size}
        log("fxpack: %s %d elements, %d vertices, %d bytes -> %s" % (pk, len(payloads), nv, size, pack_path(out, pk)))
    log("fxpack: %d bytes in all; max err pos %.4f cm, off %.4f cm, uv %.6f" % (total, err["err_pos"], err["err_off"], err["err_uv"]))
    if recipe is not None:
        tr = recipe_triggers(recipe, SORA_ACTOR_ID, set(index["pack_of"]), log)
        if tr:
            index["triggers"] = tr
    fdesc = {}
    for f in FORM_PREFIXES:
        el = forms[f]
        if not el:
            continue
        fd = {"elements": list(el), "entry": ["%s.%d" % (f, i) for i in FORM_ENTRY if "%s.%d" % (f, i) in el]}
        ar = "%s.%d" % (f, FORM_AERIALREC[f])
        if ar in el:
            fd["aerialrec"] = ar
        for k, ids in (("hit", FORM_HIT.get(f)), ("code", FORM_CODE.get(f))):
            got = {}
            for n, i in (ids or {}).items():
                names = ["%s.%d" % (f, j) for j in (i if isinstance(i, list) else [i]) if "%s.%d" % (f, j) in el]
                if names:
                    got[n] = names if isinstance(i, list) else names[0]
            if got:
                fd[k] = got
        if recipe is not None:
            tr = recipe_triggers(recipe, FORM_ACTORS[f], set(el), log)
            if tr is not None:
                fd["triggers"] = tr
        fdesc[f] = fd
    if fdesc:
        index["forms"] = fdesc
    if mnames:
        packed = {n for n, pk in index["pack_of"].items() if pk == "magic"}
        index["magic"] = magic_index(mnames, packed)
        index["magic_motions"] = {sp: sorted(MAGIC_MOTIONS[sp]) for sp in MAGIC_SPELLS}
        log("kh2sora: FX magic %s, %d bytes" % (" ".join("%s:%d" % (sp, sum(len(t["elements"]) + len(set(t.get("glow", {}).values()))
                                                                          for t in index["magic"].get(sp, {}).values()))
                                                         for sp in MAGIC_SPELLS), index["packs"]["magic"]["bytes"]))
    index["frameHz"] = FRAME_HZ
    return index, used


def build(bake, out, work, kh2=None, vtex=None, log=print):
    """<bake>/fx/kh2_fx.bin -> <out>/lua/kh2sora/gen/fx.lua, <work>/materialsrc/kh2sora/fx/fx<N>.tga|txt and, when `vtex` is given,
    <out>/materials/kh2sora/fx/fx<N>.vtf (vtex(txt paths, outdir) makes them). `kh2` = the KH2 extract (<bake>.work/kh2), for
    W_EX010.a.us. Drive form effects (formfx): <out>/data_static/kh2sora/fx/<pack>.dat + <out>/lua/kh2sora/gen/fxdrive.lua.
    Returns "ok", or "no fx" (nothing written, an earlier fx.lua / VTFs removed) when there is no usable recording.
    Effects are optional: this never raises for a missing / unreadable recording"""
    clear_output(out)
    path = os.path.join(bake, "fx", SRC_NAME)
    if not os.path.isfile(path):
        log(f"kh2sora build: fx: no {path}: no Keyblade effects (Setup records them from the KH2 PC install)")
        return "no fx"
    try:
        src = Phf2(path)
    except (ValueError, struct.error, zlib.error, OSError) as e:
        log(f"WARNING kh2sora build: fx: cannot read {path} ({e}): no Keyblade effects")
        return "no fx"
    present = {k: n for k, n in ELEMENTS.items() if n in src.effects}
    for k, n in ELEMENTS.items():
        if k not in present:
            log(f"fx: {k} ({n}) is not in the recording: left out")
    if not present:
        log("WARNING kh2sora build: fx: the recording holds none of the Keyblade elements: no Keyblade effects")
        return "no fx"
    pax = None
    pfile = kh2_effect_file(kh2) if kh2 else None
    if pfile:
        with open(pfile, "rb") as f:
            pax = kiseki_pax(f.read())
        if pax is None:
            log(f"WARNING fx: {pfile}: element 10's command table is not as read (fx-research-B 1.2): kiseki gets no samples / keys")
    else:
        log("fx: no W_EX010.a.us in the KH2 extract: kiseki gets no samples / keys (only what the recording shows)")
    used = set()

    def tex_name(i):
        used.add(i)
        return f"fx{i}"

    elements, all_frames = {}, []
    for k, n in present.items():
        if k == KISEKI:
            t = kiseki_table(src, n, tex_name, pax, log)
            if t is not None:
                elements[k] = t
                all_frames.append(src.frames(n, 2))
            continue
        _off, _nf, _bone, pf = src.effects[n]
        frames = src.frames(n)
        all_frames.append(frames)
        elements[k] = element_table(frames, bool(pf & 1) and not pf & 4, tex_name)
        if pf & 1 and not pf & 4:
            elements[k]["bound"] = True
    if not elements:
        return "no fx"
    # textures of the kept batches only (tex_name ran for every written batch)
    clamps = clamp_flags(all_frames)
    for i in used:
        clamps.setdefault(i, set())
    base_clamps = {i: (any(c[0] for c in clamps[i]), any(c[1] for c in clamps[i])) for i in used}
    index, dtex = build_drive(src, bake, out, base_clamps, log)
    extra = {nm: v for nm, v in dtex.items() if not (nm == "fx%d" % v[0] and v[0] in used)}
    vtfs = write_textures(src, used, clamps, work, log, extra)
    gen = os.path.join(out, "lua", "kh2sora", "gen")
    os.makedirs(gen, exist_ok=True)
    combatdata.write_lua({"frameHz": FRAME_HZ, "elements": elements}, os.path.join(gen, "fx.lua"),
                         "KH2 Keyblade effects (fxrec recording): elements[name].frames[i].batches[j] {tex, blend, flags, verts "
                         "x,y,z,ox,oy,u,v,r,g,b,a ...} KH cm, Sora frame; kiseki {tex, blend, color, samples, segs, keys}; "
                         "frameHz 60. DATA kh2_fx.bin + W_EX010.a.us; builder/gmod/fxdata.py")
    nv = sum(len(b["verts"].split(",")) // 11 for e in elements.values() for f in e.get("frames", ()) for b in f["batches"])
    log("fx: %d elements (%s), %d vertices, %d textures -> %s" % (len(elements), " ".join(sorted(elements)), nv, len(used), os.path.join(gen, "fx.lua")))
    if index is not None:
        combatdata.write_lua(index, os.path.join(gen, "fxdrive.lua"),
                             "KH2 Drive form effects index (formfx): the elements are in data_static packs (core/fxpack.lua reads them). "
                             "DATA kh2_fx.bin + sounds_recipe.json; builder/gmod/fxdata.py")
        log("kh2sora: FX drive change=%d revert=%d quickrun=%d packs=%s" % (
            len(index["change"]), len(index["revert"]), len(index["quickrun"]),
            ",".join("%s:%d" % (k, v["elements"]) for k, v in sorted(index["packs"].items()))))
    if vtex is not None and vtfs:
        outdir = os.path.join(out, "materials", "kh2sora", "fx")
        os.makedirs(outdir, exist_ok=True)
        vtex(vtfs, outdir)
        for t in vtfs:
            v = os.path.join(outdir, os.path.splitext(os.path.basename(t))[0] + ".vtf")
            if not os.path.isfile(v):
                raise SystemExit(f"convert: vtex made no {os.path.basename(v)}")
    return "ok"
