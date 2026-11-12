# Protocol v2: requirements

Single schema `protocol/racket.proto.yaml` generates C, Swift, Python and TypeScript.

**P-1 Single source**
THE SYSTEM SHALL define every GATT service, characteristic, message, field, enum, unit and scale in `protocol/racket.proto.yaml` and nowhere else.

**P-2 Generated bindings**
WHEN `make protocol` runs, THE SYSTEM SHALL emit encoders and decoders for C, Swift, Python and TypeScript, each file starting with `GENERATED, DO NOT EDIT` and the schema hash.

**P-3 SI units with explicit scale**
THE SYSTEM SHALL give every physical field a unit from a fixed list in the schema (m/s², rad/s, m, s, rad, ms) and an explicit scale (units per count) carried in the message header or fixed by the schema version, never implied by a flag.

**P-4 No flag-dependent decoding**
WHEN a field's encoding depends on another field, THE SYSTEM SHALL express this in the schema as a typed variant so the generated decoder checks it; the schema validator SHALL reject any other form.

**P-5 Drift check**
WHEN the schema changes, THE SYSTEM SHALL regenerate all bindings; WHEN committed generated files differ from regenerated output, `make protocol-check` SHALL fail.

**P-6 Two modes only**
THE SYSTEM SHALL define one production mode (acked shot summaries with windows and backlog) and one debug mode (raw stream), selected by an explicit command, with no other stream modes and no reserved characteristic.

**P-7 Acked window delivery**
WHEN a shot is detected, THE SYSTEM SHALL send a shot summary message, then the 448-sample window in numbered chunks; WHEN the app acks the shot id, THE SYSTEM SHALL mark it delivered; WHEN chunks are missing, THE SYSTEM SHALL accept a chunk re-request by shot id and chunk index.

**P-8 Version handshake**
WHEN a client connects, THE SYSTEM SHALL expose protocol major/minor in status; a client with a different major SHALL refuse to proceed.

**P-9 Commands**
THE SYSTEM SHALL define commands: set_time, set_shot_config (calibration + racket profile + handedness), set_mode, request_chunks, ack_shot, read_crash_log, reboot. Each has a typed response or error code. OTA transfer commands (start/chunk/finish) are added in the same change that ships OTA (Phase 4, minor version bump), so no protocol feature exists without a working implementation (FW-32).

**P-10 Round trip**
FOR ALL messages, encoding then decoding in any language SHALL return the original value (property tests), and cross-language decode of golden byte vectors SHALL match.

**P-11 Status contents**
THE SYSTEM SHALL define a status message with: firmware version, protocol version, reset reason, battery (voltage or explicit NotFitted variant), sensor health, IMU re-init count, sample gap count, backlog counters, last shot compute time, BLE queue depth.

**P-12 Schema validation**
WHEN the schema is loaded, THE SYSTEM SHALL fail on duplicate ids, missing units, overlapping field offsets or messages exceeding the negotiated MTU payload.

## Open questions
Q-P1: Window sample encoding: int16 with per-window scale (proposed) vs float32. See design.
