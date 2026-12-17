// kh2pad_probe.exe: reads the pad with the same core as the GMod module, outside the game.
//   kh2pad_probe [seconds=3]   prints one line per 0.5 s: PAD lx=.. ly=.. rx=.. ry=.. l2=.. r2=.. btn=..
// Exit 0 = ran (pad or not), 1 = SDL init failed, 2 = self-test failed.
#include "kh2pad_core.h"
#define SDL_MAIN_HANDLED
#include <SDL.h>
#include <cmath>
#include <cstdio>
#include <cstdlib>

static int SelfTest() {
    int bad = 0;
    auto eq = [&](float a, float b, const char* what) {
        if (std::fabs(a - b) > 1e-4f) { std::printf("SELFTEST FAIL %s: %f != %f\n", what, a, b); ++bad; }
    };
    eq(kh2pad::AxisToUnit(0), 0.0f, "axis 0");
    eq(kh2pad::AxisToUnit(32767), 1.0f, "axis max");
    eq(kh2pad::AxisToUnit(-32768), -1.0f, "axis min clamps");
    eq(kh2pad::TriggerToUnit(0), 0.0f, "trigger 0");
    eq(kh2pad::TriggerToUnit(32767), 1.0f, "trigger max");
    eq(kh2pad::TriggerToUnit(-5), 0.0f, "trigger negative clamps");
    if (kh2pad::BTN_CROSS != 1u || kh2pad::BTN_CIRCLE != 2u || kh2pad::BTN_SQUARE != 4u || kh2pad::BTN_TRIANGLE != 8u) {
        std::printf("SELFTEST FAIL face button bits\n"); ++bad;
    }
    std::printf("selftest %s\n", bad ? "FAIL" : "PASS");
    return bad;
}

int main(int argc, char** argv) {
    if (SelfTest()) return 2;
    double secs = argc > 1 ? std::atof(argv[1]) : 3.0;
    if (!kh2pad::Init()) { std::printf("init failed: %s\n", kh2pad::LastError()); return 1; }
    std::printf("SDL %s\n", kh2pad::SdlVersion());
    Uint64 start = SDL_GetTicks64(), next = start;
    bool printedName = false;
    while (SDL_GetTicks64() - start < (Uint64)(secs * 1000)) {
        kh2pad::State s = kh2pad::Poll();
        if (SDL_GetTicks64() >= next) {
            next += 500;
            if (!s.connected) std::printf("PAD none\n");
            else {
                if (!printedName) { std::printf("pad: %s\n", kh2pad::Name()); printedName = true; }
                std::printf("PAD lx=%.3f ly=%.3f rx=%.3f ry=%.3f l2=%.3f r2=%.3f btn=%x\n",
                            s.lx, s.ly, s.rx, s.ry, s.l2, s.r2, s.buttons);
            }
            std::fflush(stdout);
        }
        SDL_Delay(16);
    }
    kh2pad::Shutdown();
    return 0;
}
