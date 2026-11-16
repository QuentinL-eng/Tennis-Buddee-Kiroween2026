---
inclusion: fileMatch
fileMatchPattern: ["protocol/**", ".kiro/specs/protocol/**"]
---

# Wire protocol (loaded only when working on `protocol/`)

Spec: `.kiro/specs/protocol/`. Requirement IDs are P-n.

- `protocol/racket.proto.yaml` is the only source. C, Swift, Python and TS under `protocol/generated/` are
  generator output marked `GENERATED, DO NOT EDIT`; change the schema or the generator (`protocol/gen/`), never the
  output.
- `make protocol` regenerates; `make protocol-check` regenerates and fails on any diff. Generated output is committed.
- Every packet states its scales. A flag never changes how a field decodes unless generated code checks it.
- Version rules (major/minor, compatibility check) and the GATT layout come from the schema; the design:
  #[[file:.kiro/specs/protocol/design.md]]
- Cross-language conformance tests and golden vectors live in `protocol/tests`.
