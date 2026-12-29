// WinTrig: turns (sin, cos, atan2) with the same last bit on Linux (Steam Deck) as on Windows. Linux' C library rounds about 1 angle in
// 80 the other way; a few points of the hit tables then fall on the other side of the third decimal, and the game takes such a build for a
// different one ("BUILD own=differ"). On Windows everything goes to .NET as before. On Linux: the formula of Windows' own sinf / cosf
// (AMD win-libm, sinf.asm / cosf.asm, plain double order): bit for bit ucrtbase.dll's in all of 3.2 million angles; and atan2 rounded once
// from double: 1 of 1.6 million differs (tools/deck/trigcheck.py).
// The sine and cosine formula and its numbers: MIT License, Copyright (c) 2002-2019 Advanced Micro Devices, Inc.
//   Permission is hereby granted, free of charge, to any person obtaining a copy of this Software and associated documentation files (the
//   "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish,
//   distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to
//   the following conditions: The above copyright notice and this permission notice shall be included in all copies or substantial portions
//   of the Software. THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE
//   WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS
//   BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
//   CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
using System;
using System.Numerics;

static class WinTrig {
    static readonly bool Win = OperatingSystem.IsWindows();
    static double D(long bits) => BitConverter.Int64BitsToDouble(bits);
    static readonly double S1 = D(unchecked((long)0xbfc5555555555555)), S2 = D(0x3f81111111111111), S3 = D(unchecked((long)0xbf2a01a01a01a01a)), S4 = D(0x3ec71de3a556c734);
    static readonly double C0 = -0.5, C1 = D(0x3fa5555555555555), C2 = D(unchecked((long)0xbf56c16c16c16c16)), C3 = D(0x3efa01a01a01a019), C4 = D(unchecked((long)0xbe927e4fb7789f5c));
    static readonly double TwoByPi = D(0x3fe45f306dc9c883), PiBy2 = D(0x3ff921fb54400000), PiBy2Tail = D(0x3dd0b4611a626331), PiBy4 = D(0x3fe921fb54442d18), Sixth = D(0x3fc5555555555555);

    static double PolySin(double r) { double x2 = r * r; return r + r * x2 * ((S1 + x2 * S2) + x2 * x2 * (S3 + x2 * S4)); }
    static double PolyCos(double r) { double x2 = r * r; return (1.0 + C0 * x2) + x2 * x2 * ((C1 + x2 * C2) + x2 * x2 * (C3 + x2 * C4)); }
    static int Reduce(double a, out double r) { int n = (int)(a * TwoByPi + 0.5); r = (a - n * PiBy2) - n * PiBy2Tail; return n & 3; }

    public static float Sin(float v) {
        double x = v, a = Math.Abs(x);
        if (Win || !(a < 5.0e6)) return MathF.Sin(v);   // no angle of a bake is that large (nor NaN)
        if (a <= PiBy4) return a < 1.0 / 8192 ? v : a < 1.0 / 128 ? (float)(x - x * x * x * Sixth) : (float)PolySin(x);
        int q = Reduce(a, out double r);
        double s = (q & 1) != 0 ? PolyCos(r) : PolySin(r);
        return (float)((q > 1) != (x < 0) ? -s : s);
    }
    public static float Cos(float v) {
        double a = Math.Abs((double)v);
        if (Win || !(a < 5.0e6)) return MathF.Cos(v);
        if (a <= PiBy4) return a < 1.0 / 8192 ? 1f : a < 1.0 / 128 ? (float)(1.0 - 0.5 * a * a) : (float)PolyCos(a);
        int q = Reduce(a, out double r);
        double c = (q & 1) != 0 ? PolySin(r) : PolyCos(r);
        return (float)(q == 1 || q == 2 ? -c : c);
    }
    public static float Atan2(float y, float x) => Win ? MathF.Atan2(y, x) : (float)Math.Atan2((double)y, (double)x);

    // Matrix4x4.CreateRotationX / Y / Z / CreateFromAxisAngle, .NET's own layout
    public static Matrix4x4 RotX(float t) {
        if (Win) return Matrix4x4.CreateRotationX(t);
        float s = Sin(t), c = Cos(t); var m = Matrix4x4.Identity; m.M22 = c; m.M23 = s; m.M32 = -s; m.M33 = c; return m;
    }
    public static Matrix4x4 RotY(float t) {
        if (Win) return Matrix4x4.CreateRotationY(t);
        float s = Sin(t), c = Cos(t); var m = Matrix4x4.Identity; m.M11 = c; m.M13 = -s; m.M31 = s; m.M33 = c; return m;
    }
    public static Matrix4x4 RotZ(float t) {
        if (Win) return Matrix4x4.CreateRotationZ(t);
        float s = Sin(t), c = Cos(t); var m = Matrix4x4.Identity; m.M11 = c; m.M12 = s; m.M21 = -s; m.M22 = c; return m;
    }
    public static Matrix4x4 AxisAngle(Vector3 n, float t) {
        if (Win) return Matrix4x4.CreateFromAxisAngle(n, t);
        float s = Sin(t), c = Cos(t), x = n.X, y = n.Y, z = n.Z, xx = x * x, yy = y * y, zz = z * z, xy = x * y, xz = x * z, yz = y * z;
        return new Matrix4x4(xx + c * (1f - xx), xy - c * xy + s * z, xz - c * xz - s * y, 0f,
                             xy - c * xy - s * z, yy + c * (1f - yy), yz - c * yz + s * x, 0f,
                             xz - c * xz + s * y, yz - c * yz - s * x, zz + c * (1f - zz), 0f, 0f, 0f, 0f, 1f);
    }
}
