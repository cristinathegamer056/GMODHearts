// kh2pad core: one game controller read through SDL2's GameController API (DualSense via HIDAPI).
// No window, no video subsystem: only SDL_INIT_GAMECONTROLLER. Shared by the GMod module and the probe exe.
#pragma once
#include <cstdint>

namespace kh2pad {

// Button bits. Face buttons first, in the order docs/KH2_CONTROLLER_REFERENCE.md names them
// (Cross, Circle, Square, Triangle); SDL maps them by position (A = bottom = Cross, B = right = Circle,
// X = left = Square, Y = top = Triangle). Mirrored in addon/kh2sora/lua/kh2sora/cl_pad.lua (KH2Sora.Pad.BTN).
enum : uint32_t {
    BTN_CROSS    = 1u << 0,
    BTN_CIRCLE   = 1u << 1,
    BTN_SQUARE   = 1u << 2,
    BTN_TRIANGLE = 1u << 3,
    BTN_L1       = 1u << 4,
    BTN_R1       = 1u << 5,
    BTN_L3       = 1u << 6,
    BTN_R3       = 1u << 7,
    BTN_OPTIONS  = 1u << 8,   // SDL start
    BTN_CREATE   = 1u << 9,   // SDL back (Share / Create)
    BTN_PS       = 1u << 10,  // SDL guide
    BTN_TOUCHPAD = 1u << 11,  // touchpad click
    BTN_UP       = 1u << 12,
    BTN_DOWN     = 1u << 13,
    BTN_LEFT     = 1u << 14,
    BTN_RIGHT    = 1u << 15,
};

struct State {
    // Sticks in -1..1. Up/forward is +1 on ly and ry (SDL's Y axes are down-positive; we flip them).
    float lx, ly, rx, ry;
    // Analog triggers in 0..1.
    float l2, r2;
    uint32_t buttons;
    bool connected;
};

bool Init();                 // false = SDL_Init failed (see LastError()); safe to call Poll() anyway
void Shutdown();
State Poll();                // updates SDL, (re)opens the first game controller, reads it
bool Connected();            // a controller is open and attached (as of the last Poll)
const char* Name();          // controller name or ""
const char* LastError();     // init error or ""
const char* SdlVersion();    // linked SDL version, e.g. "2.32.10"

float AxisToUnit(int16_t v); // -32768..32767 -> -1..1 (clamped)
float TriggerToUnit(int16_t v); // 0..32767 -> 0..1 (clamped)

} // namespace kh2pad
