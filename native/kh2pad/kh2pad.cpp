// gmcl_kh2pad_win64.dll: GMod client binary module. require("kh2pad") -> global table kh2pad:
//   kh2pad.Poll()      -> lx, ly, rx, ry, l2, r2, buttons   (sticks -1..1, up = +1; triggers 0..1; bits in kh2pad_core.h)
//   kh2pad.Connected() -> bool
//   kh2pad.Name()      -> string (controller name, "" if none)
//   kh2pad.Error()     -> string (SDL init error, "" if fine)
//   kh2pad.Version     -> string, e.g. "kh2pad 1 SDL 2.32.10"
#include "GarrysMod/Lua/Interface.h"
#include "kh2pad_core.h"
#include <string>

using namespace GarrysMod::Lua;

LUA_FUNCTION(Pad_Poll) {
    kh2pad::State s = kh2pad::Poll();
    LUA->PushNumber(s.lx);
    LUA->PushNumber(s.ly);
    LUA->PushNumber(s.rx);
    LUA->PushNumber(s.ry);
    LUA->PushNumber(s.l2);
    LUA->PushNumber(s.r2);
    LUA->PushNumber((double)s.buttons);
    return 7;
}

LUA_FUNCTION(Pad_Connected) {
    LUA->PushBool(kh2pad::Connected());
    return 1;
}

LUA_FUNCTION(Pad_Name) {
    LUA->PushString(kh2pad::Name());
    return 1;
}

LUA_FUNCTION(Pad_Error) {
    LUA->PushString(kh2pad::LastError());
    return 1;
}

GMOD_MODULE_OPEN() {
    kh2pad::Init();
    std::string ver = std::string("kh2pad 1 SDL ") + kh2pad::SdlVersion();
    LUA->PushSpecial(SPECIAL_GLOB);
    LUA->CreateTable();
    LUA->PushCFunction(Pad_Poll);      LUA->SetField(-2, "Poll");
    LUA->PushCFunction(Pad_Connected); LUA->SetField(-2, "Connected");
    LUA->PushCFunction(Pad_Name);      LUA->SetField(-2, "Name");
    LUA->PushCFunction(Pad_Error);     LUA->SetField(-2, "Error");
    LUA->PushString(ver.c_str());      LUA->SetField(-2, "Version");
    LUA->SetField(-2, "kh2pad");
    LUA->Pop();
    return 0;
}

GMOD_MODULE_CLOSE() {
    kh2pad::Shutdown();
    return 0;
}
