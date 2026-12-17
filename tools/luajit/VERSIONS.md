# LuaJIT for the offline Lua tests

Not in git: `tools/luajit/src` and `tools/luajit/bin` are git-ignored. `tools\Get-LuaJit.ps1` fetches and builds
exactly this. Download approved by the user on 2026-12-08, into `this folder` only.

| what | pinned | from | license |
|---|---|---|---|
| LuaJIT 2.1 (branch `v2.1`) | commit `b82d612fe6d4d9901e63cb9fb9d7ddd201b03180` (2026-11-28, "Reset buf->L after __tostring metamethod call.") | https://github.com/LuaJIT/LuaJIT.git | MIT |

Build: VS 2022 x64 dev shell, `src\msvcbuild.bat` (dynamic). Output `luajit.exe`, `lua51.dll`, `jit\` copied to
`tools/luajit/bin`. GMod runs LuaJIT 2.1 too, so Lua 5.1 semantics match. Used only to run tests; never shipped.
