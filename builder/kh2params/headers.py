"""body_<name>: a body's numbers from the kit's sorabake header (docs/formats/kh2params-outputs.md "body_<name>")."""
import math
import os
import re

from .jsonout import f32

_DEFINE = re.compile(r"^\s*#define\s+([A-Za-z_]\w*)[ \t]+(\S.*)$")
_COMBO_SRC = re.compile(r"^\s*//\s*combo limits\b.*?\bin\s+(.+?)\s+Items:", re.M)
_COMMENT = re.compile(r"/\*.*?\*/|//[^\n]*", re.S)


class HeaderMissing(Exception):
    pass


class HeaderError(ValueError):
    """The header is there but a table or a number in it is not usable."""


def bake_dir(body):
    """Body name -> its sorabake folder under <work>/bakes."""
    return "sora_base" if body == "sora" else "form_" + body


def header_rel(body):
    return "bakes/%s/params.h" % bake_dir(body)


def _num(text):
    lit = text.strip()
    digits = lit[:-1] if lit.endswith("f") else lit
    if not digits.isascii() or set(digits) - set("0123456789+-.eE"):
        raise HeaderError("not a number: %r" % lit)
    try:
        if digits == lit and not set(lit) & set(".eE"):
            return int(lit)
        value = float(digits)
    except ValueError:
        raise HeaderError("not a number: %r" % lit)
    try:
        ok = math.isfinite(f32(value))
    except OverflowError:
        ok = False
    if not ok:
        raise HeaderError("not a finite 32-bit float: %r" % lit)
    return value


def _blocks(text):
    """The top-level { } blocks of a C header -> [(words before it, text inside, words after it up to the ;)]."""
    code = _COMMENT.sub(" ", text)
    out, depth, before, inside = [], 0, "", ""
    for piece in re.split(r"([{};]|^[ \t]*#[^\n]*)", code, flags=re.M):
        if depth == 0 and piece.lstrip().startswith("#"):
            continue   # preprocessor line between declarations
        if piece == "}" and depth:
            depth -= 1
            if depth == 0:
                out.append([before.split(), inside, []])
                before = inside = ""
                continue
        if depth:
            inside += piece
            depth += piece == "{"
        elif piece == "{":
            depth = 1
        elif piece == ";":
            before = ""
        else:
            if out and not before and not out[-1][2]:
                out[-1][2] = piece.split()
            before += piece
    return out


def typedefs(text):
    """Struct name -> its field names, for every `typedef struct { .. } Name;`."""
    out = {}
    for before, inside, after in _blocks(text):
        if before[-2:] == ["typedef", "struct"] and len(after) == 1:
            # "unsigned int a, b": the last word of each comma part is the field, what stands before it is the type
            decls = [d.split(",") for d in inside.split(";") if d.strip()]
            out[after[0]] = [name.split()[-1] for d in decls for name in d if name.strip()]
    return out


def table(text, typ, cols):
    """Rows of the header's first constant array of struct `typ`; HeaderError unless every row fits cols."""
    body = None
    for before, inside, _after in _blocks(text):
        if before[-1:] == ["="] and ["const", typ] in [before[i:i + 2] for i in range(len(before))]:
            body = inside
            break
    if body is None:
        raise HeaderError("no %s table" % typ)
    if not cols:
        raise HeaderError("no %s field names (typedef)" % typ)
    rows = []
    *chunks, rest = body.split("}")
    for i, chunk in enumerate(chunks):
        gap, brace, values = chunk.partition("{")
        if gap.strip(" \t\r\n,") or not brace:
            raise HeaderError("%s table: text that is not a row" % typ)
        try:
            row = [_num(v) for v in values.split(",")]
        except HeaderError as e:
            raise HeaderError("%s row %d: %s" % (typ, i, e))
        if len(row) != len(cols):
            raise HeaderError("%s row %d has %d values, not %d" % (typ, i, len(row), len(cols)))
        rows.append(row)
    if rest.strip(" \t\r\n,"):
        raise HeaderError("%s table: text that is not a row" % typ)
    if not rows:
        raise HeaderError("%s table has no rows" % typ)
    return rows


def defines(text, body):
    """Every numeric #define, its prefix cut. A value in parentheses is a C expression (RB_*, PTYA_AIR): left out."""
    prefixes = ("KH_", body.upper() + "_")
    out = {}
    for line in text.splitlines():
        m = _DEFINE.match(line)
        if not m:
            continue
        name, value = m.group(1), m.group(2).split("//", 1)[0].strip()
        if not value or value.startswith("("):
            continue
        try:
            num = _num(value)
        except HeaderError as e:
            raise HeaderError("#define %s: %s" % (name, e))
        for p in prefixes:
            if name.startswith(p):
                name = name[len(p):]
                break
        out[name] = num
    return out


def read(work, body):
    """-> the body_<body> table dict (without _meta). HeaderMissing when the bake header is not there,
    HeaderError when it is not usable."""
    rel = header_rel(body)
    path = os.path.join(work, *rel.split("/"))
    if not os.path.isfile(path):
        raise HeaderMissing("body %s: no header at %s; the %s bake has to finish first" % (body, rel, bake_dir(body)))
    with open(path, encoding="utf-8") as f:
        text = f.read()
    types = typedefs(text)
    if "KhPtya" not in types or "KhTurnLock" not in types:
        base = os.path.join(work, *header_rel("sora").split("/"))
        if os.path.isfile(base):
            with open(base, encoding="utf-8") as f:
                for k, v in typedefs(f.read()).items():
                    types.setdefault(k, v)
    out = {"body": body, "defines": defines(text, body), "header": rel}
    for key, typ in (("ptya", "KhPtya"), ("turn_lock", "KhTurnLock")):
        cols = types.get(typ, [])
        out[key] = {"cols": cols, "rows": table(text, typ, cols)}
    m = _COMBO_SRC.search(text)
    if m:
        out["combo_src"] = m.group(1)
    elif body != "sora":
        raise HeaderError("no plrp row behind the combo limits (sorabake guessed them)")
    return out


def meta(body):
    return {"src": "work/" + header_rel(body),
            "what": "%s's numbers (prty / ptya / turn_lock / combo limits) from the kit's bake of the player's KH2" % body}
