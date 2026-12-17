"""The stat row of each of Sora's Keyblades -> lua/kh2sora/gen/keyblades.lua (keyblades task 3; gitignored: KH2-derived).

{ {set, item, name, str, mag, abil_item, bank}, ... } in forms.KEYBLADES order. str / mag / abil_item = the item's stat row
(Attack / Magic / Ability, DATA 03system item + stat via <bake>/params/item.json; research R1). bank = the blade's own sound
bank se<bank> (DATA obj/W_EX010[_<SET>].a.us type-31 entry, the rule of builder/sorabuild/fx/kbhitse.py set_banks; R6); the Kingdom
Key = 500. A blade whose item or stat row is missing is left out (the addon then uses the Kingdom Key's numbers for it)."""
import importlib.util
import json
import os
import re
import struct

from . import combatdata, forms, kbreach

KK_BANK = 500   # DATA obj/W_EX010.a.us "se/obj/se500"


def rows(item_json, sets, banks, log=print):
    """the rows of `sets` (banks = {set: bank}); a blade whose item / stat row is missing or damaged is left out (one WARNING)"""
    ic, sc = item_json["item_cols"], item_json["stat_cols"]
    stats = {r[sc.index("Id")]: r for r in item_json["stats"]}
    entry = {r[ic.index("Id")]: r[ic.index("StatEntry")] for r in item_json["items"]}
    want, out, gone = set(sets), [], []
    for st, item, name in forms.KEYBLADES:
        if st not in want:
            continue
        s = stats.get(entry.get(item))
        try:
            v = [int(s[sc.index(c)]) for c in ("Attack", "Magic", "Ability")]
        except (TypeError, IndexError, ValueError):
            gone.append(name)
            continue
        out.append({"set": st, "item": item, "name": name, "str": v[0], "mag": v[1], "abil_item": v[2],
                    "bank": banks.get(st, KK_BANK)})
    if gone:
        log(f"WARNING keyblades: no usable item / stat row for {gone}: left out (the Kingdom Key's numbers)")
    return out


def bank_of(d, ps2_bank):
    """the sound bank of a .a.us (its type-31 entry), as kbhitse.set_banks reads it: PC "se/obj/se<bank>" with the number again at
    +12; PS2 the whole SeBlock (ps2_bank = ps2snd.seb_bank_of)"""
    if d[:4] != b"BAR\x01":
        raise ValueError("not a BAR file")
    bank = None
    for i in range(struct.unpack_from("<I", d, 4)[0]):
        t, _, _, off, sz = struct.unpack_from("<HH4sII", d, 16 + 16 * i)
        if t != 31:
            continue
        bank = ps2_bank(d[off:off + sz])
        if bank is None:
            m = re.match(rb"se/obj/se(\d{3})\0", d[off + 16:off + sz])
            if not m or struct.unpack_from("<H", d, off + 12)[0] != int(m.group(1)):
                raise ValueError("its type-31 entry names no se/obj/seNNN bank")
            bank = int(m.group(1))
    if bank is None:
        raise ValueError("no type-31 (sound bank) entry")
    return bank


def set_banks(kh2, sets, log=print):
    """{set: bank} from the KH2 extract; a Keyblade whose file is missing or damaged gets the Kingdom Key's bank (one WARNING)"""
    p = os.path.join(forms.SORABUILD, "sounds", "mine", "ps2snd.py")
    spec = importlib.util.spec_from_file_location("ps2snd", p)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    out = {"00": KK_BANK}
    for st in sets:
        if st == "00":
            continue
        name = kbreach.mdlx_of(st).replace(".mdlx", ".a.us")
        try:
            q = kbreach.kh2_obj(kh2, name)
            if not q:
                raise ValueError("not in the KH2 extract")
            with open(q, "rb") as f:
                out[st] = bank_of(f.read(), m.seb_bank_of)
        except (Exception, SystemExit) as e:
            log(f"WARNING keyblades: {name}: {e or type(e).__name__}: {st} gets the Kingdom Key's sounds")
            out[st] = KK_BANK
    return out


def load(bake, kh2, sets, log=print):
    """rows() from a bake; None without (or with a damaged) params/item.json. No extract = every bank the Kingdom Key's (one line)"""
    p = os.path.join(bake, "params", "item.json")
    if not os.path.isfile(p):
        return None
    banks = {}
    if os.path.isdir(kh2):
        banks = set_banks(kh2, sets, log)
    else:
        log(f"keyblades: no KH2 extract {kh2}: every Keyblade gets the Kingdom Key's sound bank")
    try:
        with open(p, encoding="utf-8") as f:
            return rows(json.load(f), sets, banks, log)
    except (Exception, SystemExit) as e:
        log(f"WARNING keyblades: {p}: {e or type(e).__name__}: damaged")
        return None


def write_lua(tbl, path):
    combatdata.write_lua({i + 1: r for i, r in enumerate(tbl)}, path, "keyblades (builder/gmod/keyblades.py): set, item, name, str (Attack), mag (Magic), abil_item (ability "
                                    "item id), bank (se<bank>). DATA 03system item / stat, obj/W_EX010[_<SET>].a.us type 31")
