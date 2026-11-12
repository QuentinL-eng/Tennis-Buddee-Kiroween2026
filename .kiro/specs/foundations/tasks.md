# Foundations: tasks

Each task: requirement(s) -> test that proves it.

- [x] 1. Create folder skeleton with READMEs, `.gitignore` (runs/, build, weights), `docs/adr/0001-record-decisions.md`. _F-1, F-7, F-9._ Test: `make skeleton-check` lists every folder from `structure.md`.
- [x] 2. Top-level Makefile with the targets in `tech.md`; each target prints "not implemented" and exits 1 until its spec lands. _F-2._ Test: `make ci` fails and names the first missing target.
- [x] 3. Fixture manifest JSON schema + `tools/fixtures_check.py`. _F-5, F-6._ Test: pytest with a good fixture, a missing-manifest case, a bad-hash case, a missing-field case.
- [x] 4. `tools/deps_rules.yaml` + `tools/deps_check.py`. _F-10._ Test: pytest with one allowed and one forbidden import per package pair; edges are parsed from `structure.md` itself (one copy).
- [x] 5. CMake core skeleton with sanitizer and `-Werror` flags and one trivial Unity test. _F-3, F-4._ Test: canaries (warning, ASan heap overflow, UBSan signed overflow) are expected-fail CTests. ASan leak detection is unavailable with Apple clang on macOS, so the ASan canary uses a heap overflow.
- [ ] 6. CI workflow running `make ci` on Linux and macOS. _F-2, F-8._ Test: CI run on a PR; a warning injected on a scratch branch turns it red. Blocked: needs a GitHub remote, and a decision on exact compiler pins vs runner images.
- [x] 7. ADR 0002: tool versions pinned. _F-7._ Test: `make versions-check` compares installed versions to the ADR table. ESP-IDF, PlatformIO and Emscripten are pinned by the tasks that install them.
