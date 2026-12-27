cmake_minimum_required(VERSION 3.20)
cmake_policy(SET CMP0091 NEW)

set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

project(TortoiseCamera VERSION 1.0.0 LANGUAGES C CXX)

if(NOT WIN32 OR NOT CMAKE_SIZEOF_VOID_P EQUAL 4)
  message(FATAL_ERROR "TortoiseCamera.dll must be built as a 32-bit Win32 (x86) target (-A Win32).")
endif()

# Vendored MinHook 1.3.4 (BSD-2-Clause)
add_library(minhook STATIC
  third_party/minhook/src/buffer.c
  third_party/minhook/src/hook.c
  third_party/minhook/src/trampoline.c
  third_party/minhook/src/hde/hde32.c
)
target_include_directories(minhook PUBLIC third_party/minhook/include)
target_compile_definitions(minhook PRIVATE _CRT_SECURE_NO_WARNINGS)

add_library(TortoiseCamera SHARED
  src/tc_config.cpp
  src/tc_dllmain.cpp
  src/tc_exports.def
)

set_target_properties(TortoiseCamera PROPERTIES
  CXX_STANDARD 17
  CXX_STANDARD_REQUIRED ON
  OUTPUT_NAME "TortoiseCamera"
  PREFIX ""
)

target_include_directories(TortoiseCamera PRIVATE src)
target_compile_definitions(TortoiseCamera PRIVATE
  WIN32_LEAN_AND_MEAN
  NOMINMAX
  _CRT_SECURE_NO_WARNINGS
)

if(MSVC)
  target_compile_options(TortoiseCamera PRIVATE /W3 /permissive- /EHsc)
endif()

target_link_libraries(TortoiseCamera PRIVATE minhook bcrypt)
