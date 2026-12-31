"""Static scan of a KH2 AI script (.bdx): which literal numbers its engine calls name (plan 3 Task 1, step boss_roxas).

Pure standard Python (the kit's embeddable Python). Reads only bytes the caller passes (the player's own build).

  prog = load(bdx_bytes)            header + trigger table
  code = reach(prog, calls)         every instruction reached from the triggers and from the code entries the script hands
                                    to its thread / act calls (ENTRY_ARGS), to a fixed point
  lits = call_args(prog, code, calls, set, id, arg)   [(entry of the call, literal value or None), ...]
  deep = call_args_deep(...)        the same, following an argument a helper got from its callers (helpers' literals)

Encoding: PUBLIC, OpenKh.Command.Bdxio (MIT): 16-bit little-endian words; opcode = bits 0-3, sub = 4-5, ssub = 6-15;
Imm16 = 1 word (signed), Imm32 / Float32 = 2 words (low first); relative targets = entry + size + imm; code entry E is at
file byte 16 + 2E; header: name[16], work, stack, temp (int32), trigger records {key, entry} up to {0, 0}. The same
table as addon/kh2sora/lua/kh2sora/core/bdxvm.lua (DESCS), kept in step with it by builder/tests/test_boss_roxas.py.
Stack effects (what an argument is): GUESS, read from how scripts use the instructions (the bdxvm.lua header); a call
argument is "literal" only when a plain `push <imm>` (or a `dup` of one) makes it in straight-line code with no branch
target in between, else None.
The engine-call list (set, id, name, inputs, outputs) is read from addon/kh2sora/lua/kh2sora/core/bdxcalls.lua (PUBLIC,
OpenKH BdxTraps.cs).
"""
import os
import re
import struct

HERE = os.path.dirname(os.path.abspath(__file__))
CALLS_LUA = os.path.normpath(os.path.join(HERE, "..", "..", "addon", "kh2sora", "lua", "kh2sora", "core", "bdxcalls.lua"))

# {code, mask, name, size, args}: PUBLIC, OpenKh BdxInstructionDescs.cs (first match wins), as core/bdxvm.lua DESCS
DESCS = [
    (0x0000, 0x003F, "push", 3, "I"), (0x0010, 0x003F, "push.s", 3, "F"),
    (0x0020, 0xFFFF, "push.sp", 2, "i"), (0x0060, 0xFFFF, "push.wp", 2, "W"),
    (0x00A0, 0xFFFF, "push.sp.d", 2, "i"), (0x00E0, 0xFFFF, "push.bd", 2, "A"),
    (0x0030, 0xFFFF, "push.d.sp", 2, "i"), (0x0070, 0xFFFF, "push.d.wp", 2, "W"),
    (0x00B0, 0xFFFF, "push.d.sp.d", 2, "i"), (0x00F0, 0xFFFF, "push.d.bd", 2, "A"),
    (0x0001, 0xFFCF, "pop.sp", 2, "i"), (0x0041, 0xFFCF, "pop.wp", 2, "W"),
    (0x0081, 0xFFCF, "pop.sp.d", 2, "i"), (0x00C1, 0xFFCF, "pop.bd", 2, "A"),
    (0x0002, 0xFFCF, "memcpy.sp", 3, "ii"), (0x0042, 0xFFCF, "memcpy.wp", 3, "iW"),
    (0x0082, 0xFFCF, "memcpy.sp.d", 3, "ii"), (0x00C2, 0xFFCF, "memcpy.bd", 3, "iA"),
    (0x0003, 0x000F, "push.d.pop", 2, "i"), (0x0004, 0x000F, "memcpy", 1, "s"),
    (0x0005, 0xFFFF, "cvt.w.s", 1, ""), (0x0085, 0xFFFF, "neg", 1, ""), (0x00C5, 0xFFFF, "not", 1, ""),
    (0x0105, 0xFFFF, "seqz", 1, ""), (0x0145, 0xFFFF, "abs", 1, ""), (0x0185, 0xFFFF, "sltz", 1, ""),
    (0x01C5, 0xFFFF, "slez", 1, ""), (0x0205, 0xFFFF, "seqz", 1, ""), (0x0245, 0xFFFF, "snez", 1, ""),
    (0x0285, 0xFFFF, "sgez", 1, ""), (0x02C5, 0xFFFF, "sgtz", 1, ""),
    (0x0055, 0xFFFF, "cvt.s.w", 1, ""), (0x0095, 0xFFFF, "neg.s", 1, ""), (0x0155, 0xFFFF, "abs.s", 1, ""),
    (0x0195, 0xFFFF, "sltz.s", 1, ""), (0x01D5, 0xFFFF, "slez.s", 1, ""), (0x0215, 0xFFFF, "seqz.s", 1, ""),
    (0x0255, 0xFFFF, "snez.s", 1, ""), (0x0295, 0xFFFF, "sgez.s", 1, ""), (0x02D5, 0xFFFF, "sgtz.s", 1, ""),
    (0x0006, 0xFFFF, "add", 1, ""), (0x0046, 0xFFFF, "sub", 1, ""), (0x0086, 0xFFFF, "mul", 1, ""),
    (0x00C6, 0xFFFF, "div", 1, ""), (0x0106, 0xFFFF, "mod", 1, ""), (0x0146, 0xFFFF, "and", 1, ""),
    (0x0186, 0xFFFF, "or", 1, ""), (0x01C6, 0xFFFF, "xor", 1, ""), (0x0206, 0xFFFF, "sll", 1, ""),
    (0x0246, 0xFFFF, "sra", 1, ""), (0x0286, 0xFFFF, "land", 1, ""), (0x02C6, 0xFFFF, "lor", 1, ""),
    (0x0016, 0xFFFF, "add.s", 1, ""), (0x0056, 0xFFFF, "sub.s", 1, ""), (0x0096, 0xFFFF, "mul.s", 1, ""),
    (0x00D6, 0xFFFF, "div.s", 1, ""), (0x0116, 0xFFFF, "mod.s", 1, ""),
    (0x0007, 0xFFCF, "b", 2, "R"), (0x0047, 0xFFCF, "beqz", 2, "R"), (0x0087, 0xFFCF, "bnez", 2, "R"),
    (0x0008, 0x000F, "jal", 2, "sR"),
    (0x0009, 0xFFCF, "halt", 1, ""), (0x0049, 0xFFCF, "exit", 1, ""), (0x0089, 0xFFCF, "ret", 1, ""),
    (0x00C9, 0xFFCF, "drop", 1, ""), (0x0149, 0xFFCF, "dup", 1, ""), (0x0189, 0xFFCF, "sin", 1, ""),
    (0x01C9, 0xFFCF, "cos", 1, ""), (0x0209, 0xFFCF, "degr", 1, ""), (0x0249, 0xFFCF, "radd", 1, ""),
    (0x000A, 0x000F, "syscall", 2, "si"), (0x000B, 0x000F, "jal32", 3, "sX"),
]
STOPS = {"b", "exit", "ret"}          # Bdxio stops a linear walk after these
UNARY = {"cvt.w.s", "neg", "not", "seqz", "abs", "sltz", "slez", "snez", "sgez", "sgtz", "cvt.s.w", "neg.s", "abs.s",
         "sltz.s", "slez.s", "seqz.s", "snez.s", "sgez.s", "sgtz.s", "sin", "cos", "degr", "radd", "push.d.pop"}
BINARY = {"add", "sub", "mul", "div", "mod", "and", "or", "xor", "sll", "sra", "land", "lor",
          "add.s", "sub.s", "mul.s", "div.s", "mod.s"}
# calls whose argument is a code entry: (set, id) -> argument indexes (0-based). act_table_add: entry, on_end, on_start
# (EXE, research section 5); thread_start: argument 2, magic_start_thread / limit_start_thread: argument 1
# (GUESS from the values, tools/bdx_dryrun.lua); obj_hook (obj, entry, arg) (EXE)
ENTRY_ARGS = {(1, 6): (3, 4, 10), (0, 9): (1,), (2, 20): (0,), (2, 54): (0,), (1, 112): (1,)}


class Prog:
    def __init__(self, data):
        if len(data) < 28:
            raise ValueError("bdx: %d bytes, no header" % len(data))
        self.code = data
        self.name = data[:16].split(b"\0", 1)[0].decode("latin-1")
        self.work_size, self.stack_size, self.temp_size = struct.unpack_from("<3i", data, 16)
        self.triggers = {}
        off = 28
        while off + 8 <= len(data):
            key, addr = struct.unpack_from("<ii", data, off)
            off += 8
            if key == 0 and addr == 0:
                break
            self.triggers[key] = addr
        self.words = (len(data) - 16) // 2
        self._dec = {}

    def decode(self, e):
        """(e, name, size, args) of the instruction at code entry e; None when no description matches / past the end"""
        if e in self._dec:
            return self._dec[e]
        off = 16 + 2 * e
        r = None
        if 0 <= e and off + 2 <= len(self.code):
            w = struct.unpack_from("<H", self.code, off)[0]
            d = next((x for x in DESCS if w & x[1] == x[0]), None)
            if d and off + 2 * d[3] <= len(self.code):
                args, pos = [], off + 2
                for k in d[4]:
                    if k == "s":
                        args.append(w >> 6)
                    elif k in "IF":
                        args.append(struct.unpack_from("<i", self.code, pos)[0])
                        pos += 4
                    elif k == "X":
                        args.append(e + d[3] + struct.unpack_from("<i", self.code, pos)[0])
                        pos += 4
                    elif k == "R":
                        args.append(e + d[3] + struct.unpack_from("<h", self.code, pos)[0])
                        pos += 2
                    elif k in "WA":
                        args.append(struct.unpack_from("<H", self.code, pos)[0])
                        pos += 2
                    else:
                        args.append(struct.unpack_from("<h", self.code, pos)[0])
                        pos += 2
                r = (e, d[2], d[3], args)
        self._dec[e] = r
        return r


def load(data):
    return Prog(data)


def read_calls(path=CALLS_LUA):
    """{(set, id): (name, n_in, n_out)} from bdxcalls.lua's LIST"""
    with open(path, encoding="utf-8") as f:
        src = f.read()
    m = re.search(r"local LIST = \[\[(.*?)\]\]", src, re.S)
    if not m:
        raise ValueError("%s: no LIST" % path)
    out = {}
    for s, i, name, a, b in re.findall(r"^(\d+),(\d+),(\w+),(\d+),(\d+)\s*$", m.group(1), re.M):
        out[(int(s), int(i))] = (name, int(a), int(b))
    return out


def by_name(calls, name):
    """(set, id) of a call name; KeyError when the list has none"""
    for k, v in calls.items():
        if v[0] == name:
            return k
    raise KeyError(name)


def _walk(prog, starts, seen):
    work = list(starts)
    while work:
        e = work.pop()
        while e is not None and e not in seen:
            ins = prog.decode(e)
            if ins is None:
                break
            seen[e] = ins
            n = ins[1]
            if n in ("b", "beqz", "bnez"):
                work.append(ins[3][0])
            elif n in ("jal", "jal32"):
                work.append(ins[3][1])
            if n in STOPS:
                break
            e = e + ins[2]


def _targets(code):
    t = set()
    for e, ins in code.items():
        if ins[1] in ("b", "beqz", "bnez"):
            t.add(ins[3][0])
        elif ins[1] in ("jal", "jal32"):
            t.add(ins[3][1])
    return t


def _starts_function(prog, v):
    """may the number v be the address of a function: it stores an argument first and stands straight behind the end of another one. DATA the scripts of Roxas, Axel,
    Sephiroth, the twelve enemies, Saix and his claymore, Xaldin, Xigbar, Larxene: so does every act, hook and thread entry and every helper but the script's first
    one. Its first `pop.sp` is 0, or 4 (B_EX130_LV99's Jump hook, 2988). Of all other numbers they push, five read as a `pop.sp` too (B_EX140_LV99's 16385, a bone,
    inside an instruction not reached before), none of them behind an end"""
    d = prog.decode(v)
    ends = (prog.decode(v - k) for k in (1, 2))
    return bool(d and d[1] == "pop.sp" and any(x and x[1] in STOPS and x[0] + x[2] == v for x in ends))


class Code(dict):
    """{entry: instruction} reached, plus .targets (branch / call targets) and .entries (code entries found in calls)"""


def reach(prog, calls, extra=()):
    """every instruction reached from the triggers, `extra` and the code entries passed to ENTRY_ARGS calls. A script's code starts at its lowest
    trigger entry: a value below it is a number, not code (DATA B_EX110_LV99: motion 26, read as an entry, lies in the trigger table)"""
    code = Code()
    entries = set()
    starts = set(prog.triggers.values()) | set(extra)
    first = max(1, min(prog.triggers.values(), default=1))
    while True:
        _walk(prog, starts, code)
        code.targets = _targets(code)
        new = set()
        for (s, i), idxs in ENTRY_ARGS.items():
            for idx in idxs:
                for _, v in call_args(prog, code, calls, s, i, idx):
                    if v and first <= v < prog.words and v not in code and prog.decode(v):
                        new.add(v)
        # a code address handed on through the script's own helpers (`push L139; ...; jal32` -> a helper that calls
        # obj_hook / thread_start with it): a plain `push v` whose v starts a function (_starts_function)
        covered = {e + k for e, ins in code.items() for k in range(ins[2])}   # never the inside of a reached instruction
        for ins in list(code.values()):
            v = ins[3][0] if ins[1] == "push" else None
            if v and first <= v < prog.words and v not in covered and _starts_function(prog, v):
                new.add(v)
        entries |= new
        if not new:
            break
        starts = new
    code.entries = entries
    code.overlaps = sorted(e for e, ins in code.items() for k in range(1, ins[2]) if e + k in code)
    return code


def _prev(code, e):
    """the instruction that runs just before e in straight-line code, None when e is a branch target or has none"""
    if e in code.targets:
        return None
    for size in (1, 2, 3):
        p = code.get(e - size)
        if p is not None and p[2] == size and p[1] not in STOPS and p[1] not in ("halt",):
            return p
    return None


def _effect(ins, calls):
    """(pops, pushes) of an instruction, None when unknown here (calls, jumps)"""
    n = ins[1]
    if n.startswith("push.") or n == "push":
        return (1, 1) if n == "push.d.pop" else (0, 1)
    if n.startswith("pop."):
        return (1, 0)
    if n.startswith("memcpy."):
        return (1, 0)
    if n == "memcpy":
        return (2, 0)
    if n in UNARY:
        return (1, 1)
    if n in BINARY:
        return (2, 1)
    if n in ("beqz", "bnez", "drop"):
        return (1, 0)
    if n == "syscall":
        c = calls.get((ins[3][0], ins[3][1]))
        return (c[1], c[2]) if c else None
    return None


def value_at(code, calls, e, t, depth=0):
    """the literal (int) at stack position t (0 = top) just before the instruction at e; None when not a plain literal
    (a `push <imm>`, a `dup` of one, or a frame slot that straight code before stored one into: slot_value)"""
    cur = _prev(code, e)
    while cur is not None:
        if cur[1] == "dup":
            if t < 2:
                t = 0
            else:
                t -= 1
            cur = _prev(code, cur[0])
            continue
        eff = _effect(cur, calls)
        if eff is None:
            return None
        pops, pushes = eff
        if t < pushes:
            if cur[1] == "push":
                return cur[3][0]
            if cur[1] == "push.d.sp" and depth < 4:
                return slot_value(code, calls, cur[0], cur[3][0], depth + 1)
            return None
        t = t - pushes + pops
        cur = _prev(code, cur[0])
    return None


def slot_value(code, calls, e, n, depth=0):
    """the literal last stored into frame slot n (`pop.sp n`) in the straight code before e; None when the slot's
    address is taken (`push.sp n`), a copy may write it, a call or jump comes between, or the store is no literal"""
    cur = _prev(code, e)
    while cur is not None:
        name, a = cur[1], cur[3]
        if name == "pop.sp" and a[0] == n:
            return value_at(code, calls, cur[0], 0, depth)
        if name == "push.sp" and a[0] <= n < a[0] + 64:
            return None
        if name in ("memcpy.sp", "memcpy.sp.d", "memcpy", "pop.sp.d") or _effect(cur, calls) is None:
            return None
        cur = _prev(code, cur[0])
    return None


def call_args(prog, code, calls, s, i, idx):
    """[(entry of each reached `syscall s, i`, literal value of argument idx (0-based) or None)]"""
    c = calls.get((s, i))
    if c is None:
        raise KeyError((s, i))
    n_in = c[1]
    out = []
    for e in sorted(code):
        ins = code[e]
        if ins[1] == "syscall" and ins[3][0] == s and ins[3][1] == i:
            out.append((e, value_at(code, calls, e, n_in - 1 - idx)))
    return out


def _producer(code, calls, e, t):
    """the instruction that pushed stack position t (0 = top) just before e, in straight-line code; None when unknown"""
    cur = _prev(code, e)
    while cur is not None:
        if cur[1] == "dup":
            t = 0 if t < 2 else t - 1
            cur = _prev(code, cur[0])
            continue
        eff = _effect(cur, calls)
        if eff is None:
            return None
        pops, pushes = eff
        if t < pushes:
            return cur
        t = t - pushes + pops
        cur = _prev(code, cur[0])
    return None


def _fn_arg(code, e, n, entries):
    """(function entry, k) when frame slot n read at e still holds the function's argument k (0 = the top of the stack
    at the call: its prologue's first `pop.sp`); None when slot n is written or its address taken after the prologue,
    or the straight code back from e does not start at a called function. GUESS-light: a call (jal) between the
    prologue and e is taken to leave the caller's slot alone"""
    seq, cur = [], code.get(e)
    while cur is not None:
        seq.append(cur)
        cur = _prev(code, cur[0])
    seq.reverse()
    if not seq or seq[0][0] not in entries:
        return None
    pro = []
    for ins in seq:
        if ins[1] != "pop.sp":
            break
        pro.append(ins[3][0])
    for ins in seq[len(pro):]:
        name, a = ins[1], ins[3]
        if name == "pop.sp" and a[0] == n:
            return None
        if name == "push.sp" and a[0] <= n < a[0] + 64:
            return None
        if name in ("memcpy.sp", "memcpy.sp.d", "pop.sp.d") and a and a[-1] <= n < a[-1] + 64:
            return None
    if n not in pro or pro.count(n) != 1:
        return None
    return seq[0][0], pro.index(n)


def _through(code, calls, e, t, depth, entries):
    """[(call site, literal or None)] for stack position t before e when it is a helper's own argument (a
    `push.d.sp n` of a slot its prologue filled): the value each call of the helper passes, followed up to depth helpers
    deep; None when t is not such an argument"""
    if depth <= 0:
        return None
    p = _producer(code, calls, e, t)
    if p is None or p[1] != "push.d.sp":
        return None
    fk = _fn_arg(code, p[0], p[3][0], entries)
    if fk is None:
        return None
    entry, k = fk
    out = []
    for c in sorted(c for c, ins in code.items() if ins[1] in ("jal", "jal32") and ins[3][1] == entry):
        v = value_at(code, calls, c, k)
        if v is not None:
            out.append((c, v))
        else:
            out.extend(_through(code, calls, c, k, depth - 1, entries) or [(c, None)])
    return out or None


def call_args_deep(prog, code, calls, s, i, idx, depth=3):
    """call_args, plus the literals a helper's callers pass when the argument is the helper's own (final fix wave item
    7: B_EX390's L13433 calls attack_new with its third argument; DATA: called with 1918, 1851 and a computed id):
    [(entry of the call or of the helper's call site, literal value or None)]"""
    n_in = calls[(s, i)][1]
    entries = {ins[3][1] for ins in code.values() if ins[1] in ("jal", "jal32")}
    out = []
    for e, v in call_args(prog, code, calls, s, i, idx):
        if v is not None:
            out.append((e, v))
        else:
            out.extend(_through(code, calls, e, n_in - 1 - idx, depth, entries) or [(e, None)])
    return out


def switch_values(prog, code, entry):
    """the constants N of every `push N; sub; beqz` in the straight code of the function at entry (its own body only:
    not into jal targets): a switch on one value, e.g. trigger 11 (OpenKH REACTION_CALLBACK) on a command id"""
    body = {}
    _walk_fn(prog, entry, body)
    out = []
    for e in sorted(body):
        a = body[e]
        b = body.get(e + a[2])
        c = body.get(e + a[2] + (b[2] if b else 0)) if b else None
        if a[1] == "push" and b and b[1] == "sub" and c and c[1] == "beqz":
            out.append(a[3][0])
    return out


def _walk_fn(prog, entry, seen):
    work = [entry]
    while work:
        e = work.pop()
        while e is not None and e not in seen:
            ins = prog.decode(e)
            if ins is None:
                break
            seen[e] = ins
            if ins[1] in ("b", "beqz", "bnez"):
                work.append(ins[3][0])
            if ins[1] in STOPS:
                break
            e = e + ins[2]
