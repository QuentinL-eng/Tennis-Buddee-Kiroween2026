# replay

Golden replay of `fixtures/*.bin` through `rk_pipeline`, from C (`c/`), Python (`python/`) and Swift (`swift/`).
All three print the same event log; `make golden` fails unless every log equals `fixtures/<name>.golden.txt`.

Depends on: `core`, `protocol/generated`. Nothing depends on `replay`.
