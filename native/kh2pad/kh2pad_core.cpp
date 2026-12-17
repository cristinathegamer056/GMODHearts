#include "kh2pad_core.h"
#include <SDL.h>
#include <cstdio>
#include <cstring>

namespace kh2pad {

static bool g_inited = false;
static SDL_GameController* g_pad = nullptr;
static char g_error[256] = "";
static char g_version[32] = "";

float AxisToUnit(int16_t v) {
    float f = (float)v / 32767.0f;
    if (f < -1.0f) f = -1.0f;
    if (f > 1.0f) f = 1.0f;
    return f;
}

float TriggerToUnit(int16_t v) {
    float f = (float)v / 32767.0f;
    if (f < 0.0f) f = 0.0f;
    if (f > 1.0f) f = 1.0f;
    return f;
}

bool Init() {
    if (g_inited) return true;
    SDL_version v;
    SDL_GetVersion(&v);
    std::snprintf(g_version, sizeof g_version, "%d.%d.%d", v.major, v.minor, v.patch);
    // We live inside someone else's process: no signal handlers, input even when GMod is not focused
    // (there is no SDL window, so SDL's focus test does not apply; set anyway), no SDL threads for joysticks.
    SDL_SetHint(SDL_HINT_NO_SIGNAL_HANDLERS, "1");
    SDL_SetHint(SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS, "1");
    SDL_SetHint(SDL_HINT_JOYSTICK_HIDAPI_PS5, "1");
    if (SDL_Init(SDL_INIT_GAMECONTROLLER) != 0) {
        std::snprintf(g_error, sizeof g_error, "SDL_Init: %s", SDL_GetError());
        return false;
    }
    // We read state directly and never pump an event queue: keep events off so nothing piles up.
    SDL_GameControllerEventState(SDL_IGNORE);
    SDL_JoystickEventState(SDL_IGNORE);
    g_inited = true;
    g_error[0] = 0;
    return true;
}

void Shutdown() {
    if (g_pad) { SDL_GameControllerClose(g_pad); g_pad = nullptr; }
    if (g_inited) { SDL_QuitSubSystem(SDL_INIT_GAMECONTROLLER); SDL_Quit(); g_inited = false; }
}

static void Reopen() {
    if (g_pad && !SDL_GameControllerGetAttached(g_pad)) {
        SDL_GameControllerClose(g_pad);
        g_pad = nullptr;
    }
    if (g_pad) return;
    int n = SDL_NumJoysticks();
    for (int i = 0; i < n; ++i) {
        if (!SDL_IsGameController(i)) continue;
        g_pad = SDL_GameControllerOpen(i);
        if (g_pad) return;
    }
}

State Poll() {
    State s;
    std::memset(&s, 0, sizeof s);
    if (!g_inited) return s;
    // (0.0f - x, not -x: keeps a centred axis at +0, not -0.)
    // Events are ignored, so update joysticks ourselves (also runs hotplug detection).
    SDL_GameControllerUpdate();
    Reopen();
    if (!g_pad) return s;
    SDL_GameController* p = g_pad;
    s.lx = AxisToUnit(SDL_GameControllerGetAxis(p, SDL_CONTROLLER_AXIS_LEFTX));
    s.ly = 0.0f - AxisToUnit(SDL_GameControllerGetAxis(p, SDL_CONTROLLER_AXIS_LEFTY));
    s.rx = AxisToUnit(SDL_GameControllerGetAxis(p, SDL_CONTROLLER_AXIS_RIGHTX));
    s.ry = 0.0f - AxisToUnit(SDL_GameControllerGetAxis(p, SDL_CONTROLLER_AXIS_RIGHTY));
    s.l2 = TriggerToUnit(SDL_GameControllerGetAxis(p, SDL_CONTROLLER_AXIS_TRIGGERLEFT));
    s.r2 = TriggerToUnit(SDL_GameControllerGetAxis(p, SDL_CONTROLLER_AXIS_TRIGGERRIGHT));
    static const struct { SDL_GameControllerButton b; uint32_t bit; } map[] = {
        { SDL_CONTROLLER_BUTTON_A, BTN_CROSS },          { SDL_CONTROLLER_BUTTON_B, BTN_CIRCLE },
        { SDL_CONTROLLER_BUTTON_X, BTN_SQUARE },         { SDL_CONTROLLER_BUTTON_Y, BTN_TRIANGLE },
        { SDL_CONTROLLER_BUTTON_LEFTSHOULDER, BTN_L1 },  { SDL_CONTROLLER_BUTTON_RIGHTSHOULDER, BTN_R1 },
        { SDL_CONTROLLER_BUTTON_LEFTSTICK, BTN_L3 },     { SDL_CONTROLLER_BUTTON_RIGHTSTICK, BTN_R3 },
        { SDL_CONTROLLER_BUTTON_START, BTN_OPTIONS },    { SDL_CONTROLLER_BUTTON_BACK, BTN_CREATE },
        { SDL_CONTROLLER_BUTTON_GUIDE, BTN_PS },         { SDL_CONTROLLER_BUTTON_TOUCHPAD, BTN_TOUCHPAD },
        { SDL_CONTROLLER_BUTTON_DPAD_UP, BTN_UP },       { SDL_CONTROLLER_BUTTON_DPAD_DOWN, BTN_DOWN },
        { SDL_CONTROLLER_BUTTON_DPAD_LEFT, BTN_LEFT },   { SDL_CONTROLLER_BUTTON_DPAD_RIGHT, BTN_RIGHT },
    };
    for (const auto& m : map)
        if (SDL_GameControllerGetButton(p, m.b)) s.buttons |= m.bit;
    s.connected = true;
    return s;
}

bool Connected() { return g_pad != nullptr && SDL_GameControllerGetAttached(g_pad); }

const char* Name() {
    if (!g_pad) return "";
    const char* n = SDL_GameControllerName(g_pad);
    return n ? n : "";
}

const char* LastError() { return g_error; }
const char* SdlVersion() { return g_version; }

} // namespace kh2pad
