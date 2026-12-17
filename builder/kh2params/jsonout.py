"""The params JSON writer (docs/formats/kh2params-outputs.md "JSON layout")."""
import decimal
import struct

# rounding to 1..9 significant digits; 9 always identify a 32-bit float
_DIGITS = [decimal.Context(prec=n, rounding=decimal.ROUND_HALF_EVEN) for n in range(1, 10)]


def f32(x):
    """x rounded to a 32-bit float (as a Python float)."""
    return struct.unpack("<f", struct.pack("<f", x))[0]


def fmt_f32(x):
    """Shortest decimal that reads back as the same 32-bit float, in Python float repr style."""
    x = f32(x)
    if x != x or x in (float("inf"), float("-inf")):
        raise ValueError("non-finite float in a params table")
    exact = decimal.Decimal(x)
    return repr(next(d for d in (float(c.create_decimal(exact)) for c in _DIGITS) if _same_f32(d, x)))


def _same_f32(d, x):
    try:
        return f32(d) == x
    except OverflowError:   # rounded up past the largest 32-bit float
        return False


def _scalar(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if v is None:
        return "null"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        return fmt_f32(v)
    if isinstance(v, str):
        return _str(v)
    raise TypeError("unsupported value %r" % (v,))


def _str(s):
    out = ['"']
    for ch in s:
        o = ord(ch)
        if ch == '"':
            out.append('\\"')
        elif ch == "\\":
            out.append("\\\\")
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\r":
            out.append("\\r")
        elif ch == "\t":
            out.append("\\t")
        elif o < 0x20 or o > 0x7E:
            if o > 0xFFFF:
                o -= 0x10000
                out.append("\\u%04x\\u%04x" % (0xD800 | (o >> 10), 0xDC00 | (o & 0x3FF)))
            else:
                out.append("\\u%04x" % o)
        else:
            out.append(ch)
    out.append('"')
    return "".join(out)


def _inline(v):
    if isinstance(v, list):
        return "[" + ", ".join(_inline(x) for x in v) + "]"
    if isinstance(v, dict):
        return "{" + ", ".join(_str(k) + ": " + _inline(v[k]) for k in sorted(v)) + "}"
    return _scalar(v)


def _broken(v):
    """A list is written one element per line when it is non-empty and every element is a list."""
    return isinstance(v, list) and len(v) > 0 and all(isinstance(x, list) for x in v)


def _write(v, depth, out):
    pad = " " * (depth + 1)
    if isinstance(v, dict):
        if not v:
            out.append("{}")
            return
        out.append("{\n")
        keys = sorted(v)
        for i, k in enumerate(keys):
            out.append(pad + _str(k) + ": ")
            _write(v[k], depth + 1, out)
            out.append(",\n" if i < len(keys) - 1 else "\n")
        out.append(" " * depth + "}")
    elif _broken(v):
        out.append("[\n")
        for i, x in enumerate(v):
            out.append(pad)
            _write(x, depth + 1, out)
            out.append(",\n" if i < len(v) - 1 else "\n")
        out.append(" " * depth + "]")
    else:
        out.append(_inline(v))


def dumps(obj):
    out = []
    _write(obj, 0, out)
    out.append("\n")
    return "".join(out)
