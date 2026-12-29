"""Is WinTrig's formula (builder/sorabuild/cs/shared/WinTrig.cs, for the bakes on a Steam Deck) still Windows' own sinf / cosf / atan2f? Run on Windows:
  python -I tools/deck/trigcheck.py      400,000 angles a range against ucrtbase.dll; exit 1 on any difference in sinf / cosf,
                                         or more than 4 in atan2f (rounded once from double: seen 1 in 1.6 million). About 15 s, no game files.
Formula: AMD win-libm (MIT, notice in WinTrig.cs), in plain doubles."""
import ctypes, math, random, struct, sys
f32=lambda x:struct.unpack('f',struct.pack('f',x))[0]
D=lambda h:struct.unpack('>d',bytes.fromhex(h))[0]
S=[D(x) for x in('bfc5555555555555','3f81111111111111','bf2a01a01a01a01a','3ec71de3a556c734')]
C=[D(x) for x in('bfe0000000000000','3fa5555555555555','bf56c16c16c16c16','3efa01a01a01a019','be927e4fb7789f5c')]
P1,T1,TW,P4=D('3ff921fb54400000'),D('3dd0b4611a626331'),D('3fe45f306dc9c883'),D('3fe921fb54442d18')
def ps(r):
    x2=r*r; return r+r*x2*((S[0]+x2*S[1])+x2*x2*(S[2]+x2*S[3]))
def pc(r):
    x2=r*r; return (1.0+C[0]*x2)+x2*x2*((C[1]+x2*C[2])+x2*x2*(C[3]+x2*C[4]))
def red(a):
    n=int(a*TW+.5); return n&3,(a-n*P1)-n*T1
def sinf(x):
    a=abs(x)
    if a<=P4: return x if a<2**-13 else f32(x-x*x*x*D('3fc5555555555555')) if a<2**-7 else f32(ps(x))
    q,r=red(a); v=pc(r) if q&1 else ps(r)
    return f32(-v if (q>1)!=(x<0) else v)
def cosf(x):
    a=abs(x)
    if a<=P4: return 1.0 if a<2**-13 else f32(1-.5*a*a) if a<2**-7 else f32(pc(a))
    q,r=red(a); v=ps(r) if q&1 else pc(r)
    return f32(-v if q in(1,2) else v)
def main():
    lib, r, wrong = ctypes.CDLL("ucrtbase"), random.Random(11), 0
    def own(n, k):
        fn = getattr(lib, n)
        fn.restype, fn.argtypes = ctypes.c_float, [ctypes.c_float] * k
        return fn
    for span in (math.pi, 1e-3, .05, 40):
        xs = [f32(r.uniform(-span, span)) for _ in range(400000)]
        for n, g in (("sinf", sinf), ("cosf", cosf)):
            fn = own(n, 1)
            bad = sum(fn(x) != g(x) for x in xs)
            wrong += bad
            print("+-%-8.4g %s   differs in %d of %d" % (span, n, bad, len(xs)))
        fn = own("atan2f", 2)
        bad = sum(fn(x, y) != f32(math.atan2(x, y)) for x, y in zip(xs, xs[1:]))
        wrong += bad > 4
        print("+-%-8.4g atan2f differs in %d of %d" % (span, bad, len(xs) - 1))
    return 1 if wrong else 0


if __name__ == "__main__":
    sys.exit(main())
