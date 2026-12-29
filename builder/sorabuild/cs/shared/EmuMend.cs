// EmuMend: OpenKH's Kh2AnimEmu (the disc game's own motion code, recompiled to C#: Mobrc1.cs) with the two holes of its arc tangent closed.
// KH2's __ieee754_atan2f (EXE in the program OpenKH took it from; in SLPM_666.75, Final Mix, EXE) goes its own way when x is
// exactly 0: the answer is -pi/2 for y < 0, else +pi/2 (EXE SLPM_666.75 EXE .. EXE: LUI / ORI t7 = 0xBFC90FDA, CTC2 t7 -> Q,
// BLTZ y -> done, LUI / ORI t7 = 0x3FC90FDA, CTC2 t7 -> Q). Of that way OpenKH has:
//   EXE, the +pi/2 half: not at all (nobody had come by there when the code was recorded): "RecfnnotFound: Recfn not found: rc1
//             003004BC", the whole bake of the Samurai (M_EX910, slots 16 and 20) ended with it;
//   EXE, the -pi/2 half: without its CTC2 (a comment only, the one instruction of all of Mobrc1 that lost its code). The answer is then
//             whatever the last division or root left in Q. No pose of the twelve enemies, the bosses or Sora came out otherwise by it (measured
//             2026-12-28, 50 pose files, each byte the same), but it is the game's own value.
// Used by sorabake for every pose. The provider below is OpenKH's EmuBasedAnimMatricesProvider (Apache-2.0, Copyright 2019-2022 OpenKH Team
// and Contributors) around an emulator whose table is mended; its fields are private there, so by reflection.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Numerics;
using System.Reflection;
using OpenKh.Common;
using OpenKh.Kh2;
using OpenKh.Kh2Anim.Mset;
using OpenKh.Kh2Anim.Mset.EmuRunner;
using OpenKh.Kh2Anim.Mset.Interfaces;

static class EmuMend {
    const uint MinusHalfPi = 0x3004A4, PlusHalfPi = 0x3004BC, Done = 0x3004C8;

    static T Field<T>(object o, string name) =>
        (T)(o.GetType().GetField(name, BindingFlags.NonPublic | BindingFlags.Instance) ?? throw new Exception($"OpenKH's {o.GetType().Name} has no field {name}")).GetValue(o);

    // t3 = y as its bits (sign-extended by MFC1), t7 = the answer's bits, VI[22] = Q; EXE hands Q back as the result
    static void Table(Mlink emu) {
        var code = Field<Mobrc1>(emu, "o1");
        var ee = Field<CustEE>(emu, "ee");
        var fns = Field<SortedDictionary<uint, MobUt.Tx8>>(code, "dicti2a");
        fns[PlusHalfPi] = () => {
            ee.t7.SD0 = 0x3FC90FDA;
            MobUt.CTC2(ee.t7, ee.VI[22]);
            ee.pc = Done;
        };
        fns[MinusHalfPi] = () => {
            ee.t7.SD0 = unchecked((int)0xBFC90FDA);
            MobUt.CTC2(ee.t7, ee.VI[22]);
            ee.pc = ee.t3.SD0 < 0 ? Done : PlusHalfPi;
            ee.t7.SD0 = 0x3FC90000;
        };
    }

    /// <summary>the emulator's own arc tangent, all of EXE, on its own (`sorabake atan2`, builder/tests/test_emu_mend.py): needs no KH2 file</summary>
    public static float Atan2(float y, float x, float q) {
        var emu = new Mlink();
        var code = Field<Mobrc1>(emu, "o1");
        var ee = Field<CustEE>(emu, "ee");
        typeof(Mobrc1).GetMethod("Init0", BindingFlags.NonPublic | BindingFlags.Instance).Invoke(code, null);
        typeof(Mobrc1).GetMethod("Init1", BindingFlags.NonPublic | BindingFlags.Instance).Invoke(code, new object[] { ee });
        Table(emu);
        var fns = Field<SortedDictionary<uint, MobUt.Tx8>>(code, "dicti2a");
        ee.fpr[12].f = y; ee.fpr[13].f = x; ee.VI[22].f = q;   // q = what an earlier division left there
        ee.sp.UD0 = 0x1000000; ee.ra.UD0 = 0xFFFFFFFF;
        for (ee.pc = 0x3003F0; ee.pc != 0xFFFFFFFF;) fns[ee.pc]();
        return ee.fpr[0].f;
    }

    /// <summary>AnbIndir.GetAnimProvider with the mended emulator</summary>
    public static IAnimMatricesProvider Provider(this AnbIndir anb, Stream mdlx) {
        var anim = Field<IEnumerable<Bar.Entry>>(anb, "entries").First(e => e.Type == Bar.EntryType.Motion).Stream;
        return new Mended(new AnimReader(anim), mdlx, anim);
    }

    sealed class Mended : IAnimMatricesProvider {
        readonly Mlink emu = new Mlink();
        readonly AnimReader anim;
        double at;

        public Mended(AnimReader anim, Stream mdlx, Stream mset) {
            this.anim = anim;
            mdlx.Position = mset.Position = 0;
            Table(emu);   // (the first run poses frame 0 already)
            Run(mdlx, mset);
            Table(emu);   // (it filled OpenKH's own table in, over ours)
        }

        MemoryStream Run(Stream mdlx, Stream mset) {
            var o = new MemoryStream();
            emu.Permit(mdlx, anim.cntb1, mset, anim.cntb2, 0, (float)at, o);
            o.Position = 0;
            return o;
        }

        public float FrameLoop => anim.FrameLoop;
        public float FrameEnd => anim.FrameEnd;
        public float FramePerSecond => anim.FramePerSecond;
        public float FrameCount => anim.FrameCount;
        public int MatrixCount => anim.cntb2;
        public void ResetGameTimeDelta() => at = 0;

        public Matrix4x4[] ProvideMatrices(double delta) => ProvideMatrices2(delta).Fk;

        public (Matrix4x4[] Fk, Matrix4x4[] Ik) ProvideMatrices2(double delta) {
            at += delta;
            var o = Run(null, null);
            var fk = new Matrix4x4[anim.cntb1];
            for (int i = 0; i < fk.Length; i++) fk[i] = o.ReadMatrix4x4();
            var ik = new Matrix4x4[anim.cntb2 - anim.cntb1];
            for (int i = 0; i < ik.Length; i++) ik[i] = o.ReadMatrix4x4();
            return (fk, ik);
        }
    }
}
