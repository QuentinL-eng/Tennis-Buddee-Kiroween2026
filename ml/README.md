# ml

Sweet-spot audio model, shot-type and speed models, training scripts (Python, calls `core/` via bindings).
Splits are fixed by session and player and hashed before tuning.

Depends on: `core/` Python bindings, `protocol/generated/python`.

## capture (`ml/tb_ml/capture`)
Capture sessions (spec `.kiro/specs/capture/`): file formats and schemas (`formats.py`, `schema/`, `examples/`), later clock
alignment calls, labelling tools and the physics fit. Tests: `ml/tests`.
