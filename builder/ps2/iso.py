"""Minimal read-only ISO9660 (ECMA-119) reader."""
import io
import struct

SEC = 2048


class IsoError(Exception):
    pass


class _Extent(io.RawIOBase):
    def __init__(self, f, start, size):
        self._f, self._start, self._size, self._pos = f, start, size, 0

    def readable(self):
        return True

    def seekable(self):
        return True

    def tell(self):
        return self._pos

    def seek(self, off, whence=0):
        base = (0, self._pos, self._size)[whence]
        self._pos = max(0, base + off)
        return self._pos

    def readinto(self, b):
        n = max(0, min(len(b), self._size - self._pos))
        if n == 0:
            return 0
        self._f.seek(self._start + self._pos)
        d = self._f.read(n)
        b[:len(d)] = d
        self._pos += len(d)
        return len(d)


class Iso:
    def __init__(self, path):
        self._f = open(path, "rb")
        try:
            self._f.seek(0, 2)
            self._len = self._f.tell()
            pvd = self._rd(16 * SEC, SEC)
            if len(pvd) < SEC or pvd[0] != 1 or pvd[1:6] != b"CD001":
                raise IsoError("no ISO9660 primary volume descriptor")
            self._root = self._parse(pvd[156:156 + 34])
            if not self._root[2]:
                raise IsoError("bad root directory record")
            self._cache = {}
        except BaseException:
            self._f.close()
            raise

    def __enter__(self):
        return self

    def __exit__(self, *a):
        self.close()

    def close(self):
        self._f.close()

    def _rd(self, off, n):
        self._f.seek(off)
        return self._f.read(n)

    @staticmethod
    def _parse(r):
        if len(r) < 34 or r[0] < 34:
            return None
        lba, size = struct.unpack_from("<I", r, 2)[0], struct.unpack_from("<I", r, 10)[0]
        return lba, size, bool(r[25] & 2)

    def _read_dir(self, lba, size):
        if (lba, size) in self._cache:
            return self._cache[(lba, size)]
        if size > 64 * 1024 * 1024 or lba * SEC + size > self._len:
            raise IsoError("directory extent out of range")
        data = self._rd(lba * SEC, size)
        out, pos = {}, 0
        while pos < len(data):
            ln = data[pos]
            if ln == 0:
                pos = (pos // SEC + 1) * SEC
                continue
            if ln < 34 or pos + ln > len(data):
                raise IsoError("corrupt directory record")
            nl = data[pos + 32]
            if 33 + nl > ln:
                raise IsoError("corrupt directory record")
            name = data[pos + 33:pos + 33 + nl]
            if name not in (b"\0", b"\1"):
                nm = name.decode("latin-1")
                if nm.endswith(";1"):
                    nm = nm[:-2]
                p = self._parse(data[pos:pos + ln])
                out[nm.upper()] = (nm, p)
            pos += ln
        self._cache[(lba, size)] = out
        return out

    def _walk(self, path):
        cur = self._root
        for part in [x for x in path.replace("\\", "/").split("/") if x]:
            if not cur[2]:
                raise IsoError("not a directory: " + path)
            ent = self._read_dir(cur[0], cur[1]).get(part.upper().split(";")[0])
            if ent is None:
                raise IsoError("not found: " + path)
            cur = ent[1]
        return cur

    def listdir(self, dirpath):
        d = self._walk(dirpath)
        if not d[2]:
            raise IsoError("not a directory: " + dirpath)
        return [v[0] for v in self._read_dir(d[0], d[1]).values()]

    def entry(self, path):
        lba, size, _ = self._walk(path)
        if lba * SEC + size > self._len:
            raise IsoError("extent beyond end of image: " + path)
        return lba, size

    def open(self, path):
        lba, size = self.entry(path)
        return _Extent(self._f, lba * SEC, size)

    def read(self, path, off=0, n=-1):
        f = self.open(path)
        f.seek(off)
        return f.read(n) if n >= 0 else f.read()
