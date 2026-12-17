# kh2pad: GMod client module gmcl_kh2pad_win64.dll (x64) + kh2pad_probe.exe. Build with tools\Build-Pad.ps1.
# SDL2 is built from source here and linked STATICALLY (no SDL2.dll to ship); the CRT is static too (/MT),
# so the DLL has no dependency beyond Windows system DLLs.
cmake_minimum_required(VERSION 3.16)
project(kh2pad LANGUAGES C CXX)

set(KH2PAD_THIRD_PARTY "${CMAKE_CURRENT_SOURCE_DIR}/../third_party" CACHE PATH "folder with SDL2-2.32.10 and gmod-module-base")
set(SDL2_SRC "${KH2PAD_THIRD_PARTY}/SDL2-2.32.10")
set(GMB_INC "${KH2PAD_THIRD_PARTY}/gmod-module-base/include")
if(NOT EXISTS "${SDL2_SRC}/CMakeLists.txt" OR NOT EXISTS "${GMB_INC}/GarrysMod/Lua/Interface.h")
  message(FATAL_ERROR "third-party sources missing in ${KH2PAD_THIRD_PARTY}: run tools/Get-PadDeps.ps1")
endif()

set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# SDL2: static library, only what a game controller needs.
set(SDL_SHARED OFF CACHE BOOL "" FORCE)
set(SDL_STATIC ON CACHE BOOL "" FORCE)
set(SDL_STATIC_PIC ON CACHE BOOL "" FORCE)
set(SDL_TEST OFF CACHE BOOL "" FORCE)
set(SDL2_DISABLE_SDL2MAIN ON CACHE BOOL "" FORCE)
set(SDL_FORCE_STATIC_VCRT ON CACHE BOOL "" FORCE)
set(SDL_LIBC ON CACHE BOOL "" FORCE)
foreach(sub AUDIO VIDEO RENDER POWER FILESYSTEM SENSOR LOCALE MISC)
  set(SDL_${sub} OFF CACHE BOOL "" FORCE)
endforeach()
set(SDL_JOYSTICK ON CACHE BOOL "" FORCE)
set(SDL_HAPTIC ON CACHE BOOL "" FORCE)
set(SDL_HIDAPI ON CACHE BOOL "" FORCE)
add_subdirectory("${SDL2_SRC}" sdl2 EXCLUDE_FROM_ALL)

add_library(kh2pad_core STATIC kh2pad_core.cpp)
target_link_libraries(kh2pad_core PUBLIC SDL2::SDL2-static)

add_library(kh2pad MODULE kh2pad.cpp)
target_include_directories(kh2pad PRIVATE "${GMB_INC}")
target_link_libraries(kh2pad PRIVATE kh2pad_core)
set_target_properties(kh2pad PROPERTIES PREFIX "" OUTPUT_NAME "gmcl_kh2pad_win64")

add_executable(kh2pad_probe probe.cpp)
target_link_libraries(kh2pad_probe PRIVATE kh2pad_core)
set_target_properties(kh2pad_probe PROPERTIES WIN32_EXECUTABLE OFF)
