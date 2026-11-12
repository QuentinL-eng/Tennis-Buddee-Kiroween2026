# Protocol v2: tasks

- [x] 1. Schema grammar + validator (Python checks only, one copy of the grammar). _P-1, P-12._ Test: pytest with valid schema and one invalid per rule (dup id, missing unit, explicit offset, flag key, too large, duplicate YAML key). Fields are packed in order and `offset` is rejected, so overlap cannot occur.
- [x] 2. Internal model + C generator (header + encode/decode, no heap). _P-2, P-3._ Test: compile generated C with project flags (`-Werror`, ASan, UBSan); round-trip, golden bytes and every error code.
- [x] 3. Python generator output. _P-2, P-10._ Test: round-trip property tests (hypothesis), C golden bytes, bit-equal float32 decode, junk input never crashes.
- [x] 4. Swift generator output. _P-2, P-10._ Test: `swiftc -warnings-as-errors` + round-trip program (golden bytes, bit-equal float32, every error code).
- [x] 5. TypeScript generator output. _P-2, P-10._ Test: `tsc --strict --noEmit` + `node --test` round-trip (Node runs TS natively; no vitest dependency).
- [x] 6. Golden byte vectors shared by all four. _P-10._ Test: `protocol/tests/vectors.json` (21 vectors, every message and variant case, min/max values); C, Swift and TS decode each to bit-identical values and re-encode the same bytes; a one-ULP change fails all three.
- [x] 7. Variant support (typed tag-dependent fields) + validator rule rejecting flag-dependent decoding. _P-4._ Test: schema using a bare flag is rejected; variant decodes correctly in all languages (covered by tasks 1-5 tests).
- [x] 8. Write `racket.proto.yaml` v2.0 (messages above, commands, status). _P-6, P-7, P-9, P-11._ Test: validator passes; required messages exist; window = 56 chunks; committed bindings compile in C/Swift/TS and round-trip in Python. Per-message vectors come with task 6.
- [x] 9. `make protocol` / `make protocol-check`. _P-5._ Test: edit schema without regenerating -> check fails; hand edits and extra files are reported; regenerate -> passes.
- [x] 10. Version handshake in generated client helpers. _P-8._ Test: in Python, C, Swift and TS a major mismatch returns/raises ERR_VERSION; same major with a newer minor is accepted.
