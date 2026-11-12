# fixtures

Small real recordings used by tests. `<name>.bin` = `[u16 LE length][protocol v2 message]...`, with a sibling
`<name>.manifest.json` (schema: `manifest.schema.json`) and `<name>.golden.txt` (replay log, `replay/FORMAT.md`).
Legacy imports come from `ml/tools/import_legacy.py`. Checks: `make fixtures-check`, `make golden`.

Depends on: nothing.
