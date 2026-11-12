#!/usr/bin/env bash
# Phase 0 demo (core task 13, requirement C-14): one fixture replayed through core/ from Python and Swift (and C)
# gives identical shots. Run from the repo root: tools/demo_phase0.sh [fixture]
set -euo pipefail
cd "$(dirname "$0")/.."
FIXTURE="${1:-fixtures/indoor_fh_8.bin}"
OUT="${KIROCREW_SCRATCH:-${TMPDIR:-/tmp}}/tb-demo-phase0"
mkdir -p "$OUT"

make -s py-core replay-c replay-swift >/dev/null
SWIFT_BIN="$(swift build --disable-sandbox --build-path build/swift --show-bin-path)/tb-replay"

PYTHONPATH=core/bindings/python:protocol/generated/python \
  uv run --frozen python replay/python/tb_replay.py "$FIXTURE" > "$OUT/python.txt"
"$SWIFT_BIN" "$FIXTURE" > "$OUT/swift.txt"
build/replay/replay "$FIXTURE" > "$OUT/c.txt"

echo "Fixture: $FIXTURE"
echo
printf "%-8s %-14s %-14s %-14s\n" "shot" "python" "swift" "c"
paste <(grep -E "^(window|impact)" "$OUT/python.txt") <(grep -E "^(window|impact)" "$OUT/swift.txt") \
      <(grep -E "^(window|impact)" "$OUT/c.txt") |
  awk -F'\t' '
    /^window/ { split($1, w, " "); shot = w[2]; next }
    { split($1, a, " "); split($2, b, " "); split($3, c, " ");
      printf "%-8s %-14s %-14s %-14s\n", shot, "sample " a[2], "sample " b[2], "sample " c[2] }'
echo
if cmp -s "$OUT/python.txt" "$OUT/swift.txt" && cmp -s "$OUT/python.txt" "$OUT/c.txt"; then
  echo "IDENTICAL: $(wc -l < "$OUT/python.txt" | tr -d ' ') log lines (impacts, windows, orientation bits) match in all three."
else
  echo "DIFFERENT: see $OUT" >&2
  exit 1
fi
