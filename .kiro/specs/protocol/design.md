# Protocol v2: design

## Schema file shape (YAML)
```yaml
protocol: { major: 2, minor: 0 }
enums:
  StrokeType: { type: u8, values: { forehand: 0, backhand: 1, serve: 2, volley: 3 } }
  SpinType:   { type: u8, values: { topspin: 0, flat: 1, slice: 2 } }
  Detector:   { type: u8, values: { highg_jump: 0, mic_confirmed: 1 } }
  Mode:       { type: u8, values: { production: 0, raw_debug: 1 } }
messages:
  ShotSummary:
    id: 0x01
    fields:
      shot_id:        { type: u32 }
      timestamp_ms:   { type: u64, unit: ms, note: "wall clock after set_time; else boot-relative flag via variant" }
      stroke:         { type: StrokeType }
      spin_type:      { type: SpinType }
      detector:       { type: Detector }
      swing_speed:    { type: i16, unit: m/s,  scale: 0.01 }
      ball_speed:     { type: i16, unit: m/s,  scale: 0.01, estimate: true }
      ball_spin:      { type: i16, unit: rad/s, scale: 0.1, estimate: true }
      face_angle:     { type: i16, unit: rad,  scale: 0.0001 }
      swing_path:     { type: i16, unit: rad,  scale: 0.0001 }
      impact_offset:  { type: [i16, i16], unit: m, scale: 0.0001 }
      sweet:          { type: variant, tag: audio_available, cases: { yes: {sweet: bool, toward_frame_pct: u8, loudness: u16}, no: {} } }
      saturation:     { type: bitfield }
      window_chunks:  { type: u8 }
  WindowChunk:
    id: 0x02
    fields:
      shot_id: u32
      index: u8
      scales: { accel_mps2_per_count: f32, gyro_rads_per_count: f32, highg_mps2_per_count: f32 }  # in chunk 0 only, enforced by variant
      samples: { type: array, element: Sample9i16 }
```
`scale` is applied by the generated decoder; the summary exposes physical `double` values in every language.

## Window encoding decision (Q-P1)
448 samples x 9 channels x int16 = 8064 bytes. Scales per window are stored as float32 SI in chunk 0, derived from the sensor range registers read back at boot. Float32 would double the size (16 KB) and the flash backlog capacity. Proposal: int16 + explicit scales.

## GATT layout
One service, four characteristics:
| Char | Dir | Content |
|---|---|---|
| `shots` | notify | ShotSummary, WindowChunk |
| `control` | write | Commands |
| `status` | read/notify | Status, command responses |
| `pose` | notify | Orientation quaternion ~30 Hz (int16 x4, scale 1/32767) |

No other characteristics. Raw debug stream uses `shots` with a `RawBlock` message while mode = raw_debug.

## Generator
`protocol/gen/` Python. Input YAML -> internal model -> Jinja templates per target. Validator runs first (P-12). Output paths: `protocol/generated/{c,swift,python,ts}`. Header includes schema SHA-256.

## Sequence: acked shot
```
Racket                         App
  | ShotSummary(id=7)  --------> |
  | WindowChunk(7,0..N) -------> |
  | <------------- request_chunks(7,[3]) (if missing)
  | WindowChunk(7,3) ----------> |
  | <------------------------ ack_shot(7)
  | (mark delivered; free slot)
  | ...no ack within timeout: resend summary + chunks
```
Dedup: app ignores a shot_id it already acked; this gives exactly-once delivery to the user.

## Golden vectors
`protocol/tests/vectors.json` holds each vector's bytes and decoded value (u64 as strings, enums and variant
cases by schema name, floats as float32 values). `protocol/tests/make_vectors.py` builds it; `make protocol-check`
fails if it is stale. `protocol/tests/conformance.py` turns it into C, Swift and TS test programs.
`protocol/tests` is its own package in `structure.md` because it needs both the generator model and the bindings.

## Correctness properties
The rest of the protocol (P-1, P-2, P-6, P-8, P-9, P-11) is checked by the generator, the drift check and examples.

### Property 1: encode then decode is the identity
*For any* message value in range, decode(encode(m)) equals m within half a count of each scaled field, and decoded
values are fixed points of a second round trip.
**Validates: Requirements P-3, P-10**
Test: `protocol/gen/tests/test_gen_py.py::test_shot_roundtrip`, `::test_chunk_roundtrip_by_bytes`

### Property 2: junk never crashes the decoder
*For any* byte string, the decoder either raises its typed error or returns a message that re-encodes to the same
bytes.
**Validates: Requirements P-4, P-10**
Test: `protocol/gen/tests/test_gen_py.py::test_decode_never_crashes_on_junk`

### Property 3: invalid schemas are refused
*For any* schema with a duplicate id, a physical field without a unit, overlapping offsets or a message over the MTU
payload, loading fails with that reason.
**Validates: Requirements P-12**
Test: not yet a property test (example-based in `protocol/gen/tests`).
