# core: portable C11 library (spec .kiro/specs/core). Host build with tests and sanitizers.
cmake_minimum_required(VERSION 3.25)
project(tb_core LANGUAGES C)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_EXTENSIONS OFF)

option(TB_SANITIZE "Build with AddressSanitizer + UndefinedBehaviorSanitizer (F-4)" ON)
option(TB_BUILD_TESTS "Build core tests" ON)

# Warnings are errors everywhere in our code (F-3). -Wdouble-promotion matters on the ESP32-C3 (no double FPU).
set(TB_WARN_FLAGS -Wall -Wextra -Wpedantic -Werror -Wshadow -Wdouble-promotion -Wstrict-prototypes
                  -ffp-contract=off) # ADR 0006: no FMA contraction, so results do not depend on -O level
set(TB_SAN_FLAGS -fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer)

function(tb_apply_flags target)
  target_compile_options(${target} PRIVATE ${TB_WARN_FLAGS})
  if(TB_SANITIZE)
    target_compile_options(${target} PRIVATE ${TB_SAN_FLAGS})
    target_link_options(${target} PRIVATE ${TB_SAN_FLAGS})
  endif()
endfunction()

set(TB_CORE_SOURCES
  src/version.c
  src/units.c
  src/frame.c
  src/orient.c
  src/impact.c
  src/window.c
  src/pipeline.c
  src/shot.c
  src/tap.c
  src/fmath.c
  src/crc32.c
  src/clock.c
)
add_library(tb_core STATIC ${TB_CORE_SOURCES})
target_include_directories(tb_core PUBLIC include)
tb_apply_flags(tb_core)

# Same sources without sanitizers (which add their own globals), only for the C-1 symbol check.
add_library(tb_core_plain STATIC ${TB_CORE_SOURCES})
target_include_directories(tb_core_plain PUBLIC include)
target_compile_options(tb_core_plain PRIVATE ${TB_WARN_FLAGS} -O2)

if(TB_BUILD_TESTS)
  enable_testing()
  include(FetchContent)
  # Unity test framework, pinned by tag and SHA-256 (see docs/adr/0002-tool-versions.md).
  FetchContent_Declare(unity
    URL https://github.com/ThrowTheSwitch/Unity/archive/refs/tags/v2.6.1.tar.gz
    URL_HASH SHA256=b41a66d45a6b99758fb3202ace6178177014d52fc524bf1f72687d93e9867292
    DOWNLOAD_EXTRACT_TIMESTAMP TRUE)
  FetchContent_MakeAvailable(unity)

  function(tb_core_test name)
    add_executable(${name} tests/${name}.c)
    target_link_libraries(${name} PRIVATE tb_core unity)
    tb_apply_flags(${name})
    add_test(NAME ${name} COMMAND ${name})
  endfunction()

  tb_core_test(test_version)
  tb_core_test(test_config)
  tb_core_test(test_units)
  tb_core_test(test_frame)
  tb_core_test(test_orient)
  tb_core_test(test_impact)
  tb_core_test(test_window)
  tb_core_test(test_pipeline)
  tb_core_test(test_fmath)
  tb_core_test(test_shot)
  tb_core_test(test_tap)
  tb_core_test(test_tap_side)
  tb_core_test(test_crc32)
  tb_core_test(test_clock)

  # C-1: no heap and no mutable globals in the compiled library.
  find_package(Python3 REQUIRED COMPONENTS Interpreter)
  add_test(NAME core_symbols
    COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_SOURCE_DIR}/tools/check_symbols.py $<TARGET_FILE:tb_core_plain>)

  # --- canaries: each MUST fail, proving the guard is live ---
  if(TB_SANITIZE)
    foreach(canary asan_canary ubsan_canary)
      add_executable(${canary} tests/canary/${canary}.c)
      target_compile_options(${canary} PRIVATE ${TB_SAN_FLAGS})
      target_link_options(${canary} PRIVATE ${TB_SAN_FLAGS})
      add_test(NAME ${canary} COMMAND ${canary})
      # Exit with an error code instead of abort(): CTest's WILL_FAIL ignores tests killed by a signal.
      set_tests_properties(${canary} PROPERTIES WILL_FAIL TRUE
        ENVIRONMENT "ASAN_OPTIONS=abort_on_error=0;UBSAN_OPTIONS=halt_on_error=1:abort_on_error=0")
    endforeach()
  endif()

  add_test(NAME warning_canary
    COMMAND ${CMAKE_C_COMPILER} -std=c11 ${TB_WARN_FLAGS} -c
            ${CMAKE_CURRENT_SOURCE_DIR}/tests/canary/warning_canary.c -o warning_canary.o)
  set_tests_properties(warning_canary PROPERTIES WILL_FAIL TRUE)
endif()
