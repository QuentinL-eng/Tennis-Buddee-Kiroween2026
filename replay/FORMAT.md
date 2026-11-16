# Replay log format (shared by the C, Python and Swift runners)

Input: a fixture `.bin` = repeated `[u16 little-endian length][protocol v2 message]`.

- `WindowChunk`: a new `shot_id` starts a fresh pipeline and prints `window <shot_id>`. Sample `i` of a chunk has index
  `first_sample + i`.
- `RawBlock`: one pipeline for the whole file. Sample `i` has index `first_sample + i`.
- Every chunk/block must carry the scales the pipeline was created with.

Each sample is converted to SI by the generated decoder and fed to `rk_pipeline_feed` with the default
sensor-to-racket matrix. Lines, in this order per sample:

```
restart <index>                                   orientation (re)started from gravity
impact <index> <highg_jump|mic_confirmed> <jump>  impact detected
ready <first_index> <missing> <saturation>        impact window complete
dropped <index>                                   pending window lost to a gap
tap <last_tap_index> <count>                      tap gesture completed (1 single, 2 double, 3 triple)
q <index> <w> <x> <y> <z>                         orientation, when index % 64 == 0
```

Floats are printed as 8 lowercase hex digits of their float32 bit pattern, so logs compare exactly.
