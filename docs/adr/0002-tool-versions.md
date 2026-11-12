# 0002. Tool versions

Status: accepted (2026-11-11)

## Context
The old build pinned nothing, so results changed with whoever's laptop built them. Compilers affect float
output (core determinism, C-15), so they are pinned exactly. Build drivers only need a floor.

## Decision
The table below is the single source; `make versions-check` (`tools/versions_check.py`) reads it and fails on
any mismatch. `==` means exact, `>=` a minimum. Python libraries are pinned exactly in `uv.lock`; C test
dependencies by tag and SHA-256 in CMake.

| Tool | Rule | Version | Pinned where |
|---|---|---|---|
| python | == | 3.12.13 | `.python-version`, `pyproject.toml` |
| uv | >= | 0.11.26 | this table |
| cmake | >= | 3.25 | `core/CMakeLists.txt` |
| clang | == | 21.0.0 | this table (Apple clang, host tests) |
| swift | == | 6.4.2 | this table |
| node | >= | 26.4.0 | this table |
| emcc | == | 7.0.0 | this table (Homebrew `emscripten`; core task 14) |
| pio | == | 6.2.0 | this table (`uv tool install`; ESP-IDF and toolchain pins in ADR 0007 and `firmware/platformio.ini`) |
| typescript | == | 7.0.2 | `package.json` + `package-lock.json` |
| unity | == | 2.6.1 | `core/CMakeLists.txt` (URL + SHA-256) |

ESP-IDF 6.1.0 and the RISC-V toolchain are pinned through the PlatformIO platform version (ADR 0007).

## Consequences
A tool upgrade is a one-line ADR change plus a green `make ci`. A machine with other compilers fails fast
instead of producing subtly different golden outputs.
