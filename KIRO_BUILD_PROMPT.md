

--
## Your role and how to work

You are the lead engineer building **Tennis Buddee**, a smart tennis racket system, from an empty repository
for a hackathon. Your job is to build** every feature** with a clean architecture, **except the cloud AI models**, which are replaced by small local models (Liquid AI **LFM2.5** family as the default).

Work **spec-first, using Kiro's own workflow**. Do not write implementation code until the steering files and
the first spec are reviewed by me.

1. Create steering files in `.kiro/steering/`:
   - `product.md`: what the product is, who it is for, the feature list below, and what is out of scope.
   - `tech.md`: languages, frameworks, versions, the local-model runtime, build and test commands.
   - `structure.md`: the repository layout and the dependency rules in this prompt (what may import what).
   - `principles.md`: the engineering rules in the "Non-negotiable rules" section, written so they apply to
     every future spec and task.
2. Create one spec per subsystem in `.kiro/specs/<name>/` with `requirements.md` (EARS-style acceptance
   criteria: "WHEN … THE SYSTEM SHALL …"), `design.md` (interfaces, data shapes, sequence diagrams) and
   `tasks.md` (small, ordered, each task testable on its own and linked to the requirements it satisfies).
   Order the specs in the phases below. Stop after the Phase 0 and Phase 1 (firmware) specs and ask me to review.
3. Add Kiro **hooks** that keep quality from drifting:
   - On save of anything in `core/` or `protocol/`: run that package's tests.
   - On change of the protocol schema: regenerate the C, Swift and Python bindings and fail if the
     generated files differ from the committed ones.
   - On a new source file: check it against the dependency rules in `structure.md`.
4. Before starting each task, restate which requirement it satisfies and what test will prove it. A task is done
   when its test passes, not when the code compiles.
5. If something in this prompt is ambiguous or seems wrong, ask. Do not guess and build on the guess.

---

## Non-negotiable rules (the anti-spaghetti contract)

1. **One implementation per algorithm.** Shot analysis, the ball/racket physics simulator, the sweet-spot
   model's feature extraction and the orientation filter each exist **once**, in a portable C library
   (`core/`, C11, no heap allocation in hot paths, no platform headers). It is compiled into the firmware,
   wrapped for Swift (SwiftPM C target), Python (cffi or ctypes, for training and evaluation) and the browser
   (WebAssembly, for the emulator). No "Python mirror", no "Swift port", no JS copy. Parity tests between
   languages should become unnecessary because there is only one copy.
2. **One source of truth for the wire protocol.** Define the BLE protocol once in a schema file
   (`protocol/racket.proto.yaml` or similar). Generate the C header, Swift types and Python decoder from it.
   Hand-written packet structs anywhere else are a bug.
3. **SI units everywhere past the driver.** The firmware converts raw sensor counts to physical units
   (m/s², rad/s, g for high-g if you must) at one place, and every packet states its scale explicitly. Never
   encode data in the units of a sensor that is not on the board. Never let a flag change how a field is decoded
   unless that flag is checked by generated code.
4. **No god objects.** The app's state is split into small, single-purpose stores (connection, live session,
   history, calibration, players, match, agent). Views talk to stores, stores talk to services, services talk to
   hardware or disk. No view touches BLE or the database directly. No file over ~300 lines without a reason
   written at its top.
5. **Persistence has one home per kind of data:** SwiftData (synced through CloudKit) for sessions and shots;
   one typed settings store for preferences. No ad-hoc `UserDefaults` keys scattered across classes, no JSON
   blobs saved from `didSet`.
6. **Every recording is self-describing.** Every saved session, raw capture and training sample carries a
   manifest: firmware version, protocol version, sensor scales, sensor-to-racket axis matrix, sample rate,
   gaps detected, device and app version. No future code should ever need to guess a scale factor from data.
7. **Magic numbers live in one typed config** (`core/config.h` plus its generated Swift and Python views), each
   with a comment saying where it came from (measured, fitted, assumed) and its unit.
8. **No legacy modes.** Protocol v2 has one production mode (acked shot summaries with windows and backlog) and
   one debug mode (raw stream). No compatibility with the old firmware.
9. **The language model never produces a number.** See "Local AI agent" below. This must be enforced in code,
   not in the prompt.
10. **Validation data stays clean.** Training, validation and test splits are fixed by session and player
    before any tuning, stored with their hashes, and the test split is evaluated once per release, never used
    for tuning.
11. **Tests come with the code**, in the same task. Every core algorithm has golden-file tests built from real
    recordings in `fixtures/` (each with its manifest).
12. **No dead code and no "historical" docs in the main tree.** Decisions go in `docs/adr/NNNN-title.md`
    (short architecture decision records). Experiment output goes in a gitignored `runs/` folder, not in git.

---

## Repository layout (proposed; refine it in `structure.md`)

```
protocol/        schema + generator (C / Swift / Python / TS bindings)
core/            portable C library: filters, impact detection, shot analysis, physics sim, sweet-spot features
firmware/        ESP32-C3 PlatformIO project; depends on core/ and generated protocol only
apple/
  RacketKit/     Swift package: BLE client, decoding (generated), Swift wrapper over core/, recording, replay
  AgentKit/      Swift package: local model runtime interface, tool registry, grounded answer renderer
  App/           SwiftUI app (iPhone + Mac), feature folders: Live, History, Insights, Racket, Match, Coach, Social
  Watch/         watchOS app
  Glasses/       Meta Ray-Ban Display HUD integration (isolated, optional at build time)
web/             browser emulator (three.js + core.wasm) and a tiny local agent proxy
agent/           tool schemas (single source), dataset generator, eval harness, fine-tune + GGUF export scripts
ml/              sweet-spot audio model, shot-type models, training scripts (Python, calls core/ via bindings)
rig/             optional: camera + robot-arm ground-truth rig (TennisRobot) and its tools
backend/         Supabase schema and tests for social sharing
fixtures/        small real recordings with manifests, used by tests
docs/adr/        decision records
```

Dependency rule: arrows only go downward. `core/` depends on nothing. `firmware/`, `RacketKit`, `ml/`, `web/`
depend on `core/` and `protocol/`. `App/` depends on `RacketKit` and `AgentKit`. Nothing depends on `App/`.

---

## Hardware (keep exactly this; it works)

| Part | Role | Notes |
|---|---|---|
| Seeed XIAO ESP32-C3 | MCU + BLE | External U.FL antenna at the butt flange (without it, range is a few cm) |
| ST LSM6DSV320X (STEVAL-MKI251A), I2C 0x6A | Gyro + ±16 g accel + ±320 g high-g accel | SDA = D4, SCL = D5, SDO to GND, CS to 3V3 |
| INMP441 I2S mic | Impact sound for sweet-spot model and soft-hit detection | SCK D6, WS D7, SD D10 |
| 1S LiPo + power button | Button cuts battery, so it only charges while switched on | Optional battery sense on A0 via 220k/220k divider |

Measured facts to carry over (put them in `core/config.h` with their sources):

- Sample and stream at **1 kHz**. Raw BLE streaming on court only delivered about **17%** of samples, which is why
  shots must be computed on the racket.
- Gyro: pin **±2000 dps**. On this chip FS_G code 0x05 does **not** select ±4000; codes 0x05–0x07 repeat ±2000.
  Old firmware flagged ±4000 while the chip stayed at ±2000, so old data reads 2× high. Read back the range
  register after setting it and refuse to stream if it does not match. Change ranges only while the sensor is
  stopped.
- Low-g ±16 g saturates on hard hits: use high-g for impact timing.
- Racket frame: x toward the tip, y across the face, z = face normal. Default sensor-to-racket matrix
  rows `(0,-1,0), (-1,0,0), (0,0,-1)` (board mounted rotated 180° about the face normal), confirmed by a robot
  fit and by gravity. Make the matrix part of calibration and of every recording's manifest.
- Sweet spot is about 0.48 m from the IMU; racket length 0.686 m. The swing "effective radius" (1.15 m) was
  **assumed, never fitted**: mark it so, and design a calibration step that fits it.
- Impact window: 384 ms before and 64 ms after the hit (448 samples).
- The INMP441 clips on most impacts; design the audio features to tolerate clipping.

---

## Features to rebuild (all of them)

### Firmware (`firmware/`): a full rewrite, not a cleanup

The racket firmware is rebuilt from an empty `firmware/` folder like everything else. Write its own steering
section and its own spec (`.kiro/specs/firmware/`), split into the modules below. The old firmware is reference
for behaviour and measured register values only.

**What was wrong with the old firmware (do not repeat):**
- `main.cpp` was 774 lines holding the register map, sensor setup, tap detection, the sampler task, BLE setup and
  callbacks, status building, backlog flash glue and about 40 `static volatile` globals shared between tasks.
- Tap detection existed twice: a `tapStep` inside `main.cpp` and a separate `tap.cpp` / `tap_classify.cpp`.
- It converted the LSM6DSV320X's readings into the units of the old MPU6050 and H3LIS331 chips before sending.
  The build file header still named those old chips.
- OTA was excluded from the build (`-<ota.cpp>`, "legacy, old protocol") while the app still had a firmware-update
  screen, so a feature looked present but was dead.
- The build filter had to exclude file-sync conflict copies that contained duplicate `setup()`/`loop()`.
- Status reported battery voltage although no battery divider was fitted (`PIN_VBAT = -1`).
- Six probe programs (i2cscan, micprobe, micscan, tapprobe, taptest, gyrofs) each had a copy-pasted PlatformIO env.
- A gyro range change while the sensor ran never took effect, and a flag claimed ±4000 dps when the chip was at
  ±2000. A fast-spin reboot found on the robot arm was never explained.

**Architecture to build:**
- **Framework:** ESP-IDF (via PlatformIO or `idf.py`), or Arduino only if you justify it in an ADR. Pin every
  dependency version.
- **Modules, each a folder with a header that is its whole public interface, no globals shared across modules:**
  - `drivers/lsm6dsv320x`: register map, init, range set *with readback*, FIFO read, self-test. Refuses to stream
    if the readback does not match.
  - `drivers/inmp441`: I2S DMA capture, clipping counter, byte-order check at boot.
  - `drivers/battery`: real voltage when a divider is fitted, an explicit "not fitted" when not. Never invent data.
  - `sampling`: one high-priority task that drains the IMU FIFO at 1 kHz into a lock-free ring buffer with sample
    timestamps and a gap counter. It does nothing else.
  - `pipeline`: consumes the ring buffer, runs `core/` (orientation, impact detection, shot summary, tap gestures)
    and emits typed events. All algorithms come from `core/`; firmware has no maths of its own.
  - `audio`: mic trigger and the int8 sweet-spot model (features from `core/`).
  - `link`: BLE GATT built from the generated protocol, connection state, acked delivery, resend, pose stream,
    status, commands. The only module that knows BLE exists.
  - `backlog`: RAM slots, then flash in a dedicated partition with a defined record format and version, erase only
    when idle, page-at-a-time writes, survives reboot. Behind a storage interface so it runs on a fake flash on the host.
  - `config`: shot config and calibration received from the app, persisted in NVS with a version and CRC.
  - `ota`: dual-partition OTA over the protocol v2 transfer messages, image signature or at least SHA-256 check,
    rollback if the new image does not confirm itself after boot. It ships working or not at all.
  - `diag`: a serial console with commands (status, raw dump, i2c scan, mic level, gyro range sweep, tap probe).
    This replaces the six separate probe programs with one firmware image.
- **Concurrency:** tasks talk through FreeRTOS queues or a single event bus with typed messages. No `volatile`
  flags as a messaging system. Document each task's priority, core, stack size and worst-case timing.
- **Robustness:** task watchdog, brown-out handling, IMU "lost its settings" detection and re-init counter,
  a reset-reason field in status, and a crash log in RTC memory or NVS that the app can read. Reproduce and fix the
  fast-spin reboot before calling the firmware done.
- **Power:** sleep when idle and still, wake on motion (IMU wake-up interrupt) or button. Measure current in each
  state and record it in an ADR.
- **Partition table:** checked into the repo: two OTA app slots, NVS, backlog data partition, with sizes justified.
- **Timing budget:** the sampler never misses a FIFO read; shot computation time per hit and BLE queue depth are
  reported in status, with limits asserted in a hardware-in-the-loop test.

**Firmware testing:**
- Every module except the drivers builds and runs on the host (`pio test -e native` or CMake) with sanitizers.
- The pipeline is tested by replaying fixture recordings and comparing events with golden files.
- The link is tested against a host BLE client script (Python, `bleak`) that runs on the bench: connect, receive
  hits, drop the link mid-window, reboot the racket, confirm every window arrives exactly once.
- CI builds the firmware image, runs the host tests and fails on any compiler warning.

**Firmware features to keep:**
- 1 kHz IMU sampling with DMA/FIFO, gap detection and a health counter.
- On-racket hit detection: high-g jump during a fast swing, plus mic-triggered detection confirmed by a smaller
  high-g jump (blocks, soft volleys). Report which detector fired.
- On-racket shot summary via `core/`: stroke type (forehand, backhand, serve, volley), spin type (topspin, flat,
  slice), swing speed, ball speed and spin estimates, face angle, swing path, impact location, saturation flags.
- Sweet-spot audio model (tiny int8 network): sweet / off-centre and % toward the frame, plus impact loudness.
- Handle tap gestures (single, double, triple) with swings and ball impacts filtered out.
- ~30 Hz orientation stream for live 3D views.
- Acked delivery: summary first, then the 448-sample window in chunks; app acks; missing chunks re-requested;
  unacked windows resent after a timeout.
- Backlog: windows kept in RAM, then spilled to flash when the link is slow or absent (about 117 windows),
  sent oldest first later, surviving reboots. Flash erase only while idle; page-at-a-time writes.
- Set-time command so backlog shots carry wall-clock time.
- Shot config command (calibration + racket profile + player handedness) applied on the racket.
- Status: battery, firmware and protocol version, sensor health, backlog counters, timing of the shot computation.
- OTA firmware update from the app.
- Raw stream debug mode.
- Host-side tests for the backlog against a fake flash (bits only clear between erases), run with sanitizers.

### Apple apps (`apple/`), iPhone and Mac from one SwiftUI codebase, plus watchOS
- **Live:** start/stop session, live 3D racket (GLB model), a shot card per hit with green/red flash, running strip
  (shot count, sweet-spot %, average speed). Mac presenter (full-screen) mode.
- **History:** session list → session summary (shot mix, averages per stroke, impact heat map filtered by stroke)
  → shot detail with swing animation ("swing film").
- **Insights:** trends across sessions, fatigue chart, consistency.
- **Racket:** connection, battery, sensor health, firmware update, calibration (hold still, tip up, lay flat,
  ball-drop grid with tap-to-label), tap-gesture calibration, "teach my forehand" sign learning, swing-radius fit,
  raw recorder with replay and CSV export, simulated racket so everything works without hardware, racket skin.
- **Players:** multiple player profiles (name, handedness, height), active-player switching.
- **Match:** tennis scoring with configurable rules, point logging (won/lost), spoken score announcer, tap gestures
  on the handle to award points.
- **Coach (local AI agent):** session summary, "ask your stats" chat, drill picker, practice plan, opponent scout
  notes, post-session review queue, long-term player memory (remember/recall notes), what-if simulator screen.
- **Social:** Sign in with Apple, friends, share selected session totals through Supabase. Sign-in is never
  required for local use.
- **Sync:** SwiftData + private CloudKit between iPhone and Mac.
- **Watch:** start a tennis workout (heart rate and calories to HealthKit) that starts the phone session, haptic per
  shot (crisp tap = sweet spot, double buzz = mishit), last-shot glance, point logging, drill countdown,
  live score.
- **Glasses:** Meta Ray-Ban Display HUD mirroring the live session (latest shot, sweet-spot rate, score, drill).
  Keep it behind a build flag and a single adapter so it cannot leak into the rest of the app.

### Web (`web/`)
- Browser emulator: 3D racket (three.js, GLB), replay of recorded sessions, the same agent UI talking to a local
  model server. Runs the real `core/` via WebAssembly.
- A small local proxy that forwards agent requests to a local OpenAI-compatible server (Lemonade or
  llama.cpp's `llama-server`). No hosted GPU, no cloud worker.

### Agent tooling (`agent/`)
- Tool schemas defined **once** (JSON Schema with a fixed, canonical key order) and generated into Swift, Python
  and TS. Tools to keep: `get_live_state`, `read_live_sensors`, `get_racket_status`, `get_session_digest`,
  `list_shots`, `query_shots`, `compare_sessions`, `simulate_change`, `recall_notes`, `remember_note`.
- Synthetic conversation generator (what-if dataset) driven by the real simulator via `core/` bindings.
- Evaluation harness: strict all-pass, tool-first behaviour, number grounding, estimate labelling, per-kind scores,
  JSON reports. Same harness for every model and runtime.
- Fine-tuning pipeline (LoRA/QLoRA) for the chosen LFM2.5 model, merge, GGUF export, and a check that the
  served model sees tool schemas with the same key order it was trained on.

### ML and data (`ml/`, `rig/`)
- Sweet-spot audio model training and export to the firmware's int8 format, with a parity test that runs the
  exported model through `core/`.
- Shot-type and speed models evaluated leave-one-player-out, split by session, never by window.
- Data collection tools: session capture, labelled impact clips, tap capture, video labelling pipeline
  (ball/racket tracking on 240 fps video), wall-speed test protocol for ball-speed ground truth.
- Optional rig: camera that tracks the ball and an Epson robot arm that swings the racket for repeatable ground
  truth. Build it last and keep it isolated in `rig/`; it must not be needed to build or test anything else.

### Out of scope
- All cloud model hosting and cloud inference: Baseten, Modal, any hosted GPU, Cloudflare agent worker, cloud
  proxy transports, "Muse" or any hosted assistant. Do not build a "cloud fallback".
- Marketing video tooling (Remotion) unless I ask for it later.

---

## Local AI agent design (replaces every cloud model)

**Default model:** Liquid AI **LFM2.5** (start with the ~1.2B instruct variant; evaluate the smallest variant that
passes). Before committing, verify the current model names, sizes, tool-calling chat template and licence terms
from Liquid AI's official model cards, and write the findings into an ADR. If a larger or smaller LFM2.5 is a
better fit, propose it with numbers.

**Runtimes, behind one interface** (`AgentKit.LocalModelRuntime`):
- On iPhone/Mac: an embedded runtime (llama.cpp with GGUF, or Liquid's own on-device SDK if it fits better;
  compare them in an ADR). Model weights are downloaded on first use with a checksum, progress, and a delete
  button; they are never in git.
- On a laptop or LAN: any OpenAI-compatible server (AMD Lemonade or `llama-server`), selected by URL.
- The app works fully, minus the coach, when no model is available.

**Grounding is enforced by code, not by asking nicely:**
1. The model's job is to choose tools, fill tool arguments and write short prose. Use constrained decoding
   (JSON schema or GBNF grammar) for tool calls so malformed calls are impossible.
2. The final answer may only reference numbers through placeholders that point at tool results
   (for example `{{simulate_change.spin_rpm}}`). A renderer substitutes the real, formatted values with units.
   Any digit the model writes outside a placeholder is rejected and the turn is retried or falls back to a
   template answer.
3. Every simulator-derived number is labelled as an estimate by the renderer, not by the model.
4. Common requests (session summary, drill pick, compare two sessions) get a deterministic tool plan in code;
   the model only writes the prose. Reserve free tool selection for open questions.
5. Cap tool rounds; time out cleanly; surface a clear message on failure.

**Evaluation gate:** the coach feature ships only when the chosen model passes the eval harness's strict
all-pass threshold I set (start at ≥ 85% on validation, then one run on test). The previous system reached about
81% with a fine-tuned 1.5B model served locally and 87.7% with a hosted model; beat or match that with the
code-enforced grounding above.

---

## Inefficiencies in the old build that you must not repeat

| Old problem | What to do instead |
|---|---|
| Shot analyzer written in Swift, ported to C++ for firmware, mirrored in Python and JS, held together by parity tests | One C library in `core/`, bound everywhere |
| Physics simulator duplicated in Swift and Python | Same: one copy in `core/` |
| BLE protocol hand-maintained in a C header and a Swift file "kept in sync" by comment | Schema + generated bindings, checked by a hook |
| Three stream modes (raw, impacts, impacts-acked), a reserved unused characteristic, ignored range commands | One production mode, one debug mode, protocol v2 |
| Packets in the units of the old MPU6050/H3LIS331 chips; a flag that silently changed gyro scale and produced 2×-high data | SI units or explicit per-packet scales; generated decoders; range readback |
| Recordings that need a hand-written table to know their gyro scale and axis convention | Self-describing manifests (rule 6) |
| Sensor-to-racket axis matrix changed in code, silently inverting a learned forehand sign | Matrix is versioned calibration data stored with every session; learned values store the matrix they were learned under |
| 678-line `AppModel` holding BLE, calibration, players, match, recording, drills, watch callbacks and persistence | Small stores + services + dependency injection |
| `UserDefaults` writes in `didSet` across many properties | One typed settings store, SwiftData for records |
| Five model paths (on-device MLX, hosted Llama, Baseten, Modal/vLLM, cloud proxy, Lemonade) | One `LocalModelRuntime` interface, two implementations |
| Number grounding requested in the prompt but not enforced | Placeholder rendering + rejection of free digits |
| Tool-schema key order differed between training and serving and cost accuracy | Canonical key order defined once and asserted at serve time |
| Eight tuning rounds against the same validation set | Fixed splits, hashed, test evaluated once per release |
| Magic thresholds (10 g jump, 290 °/s gate) inline in detection code | Typed config with provenance |
| Experiment outputs, eval JSONs and model run folders committed to git | Gitignored `runs/`, summarised in an ADR when they matter |
| Planning docs left in the tree as "historical archive" | ADRs only; delete what no longer describes the system |
| Hardware-dependent features that could not be tested without the racket | Simulated racket + fixture replay at every layer |

---

## Phases (each phase ends with a demo I can run)

- **Phase 0: Foundations.** Steering files, repo skeleton, protocol schema + generator, `core/` with the config,
  orientation filter and impact detection, golden tests from fixtures, CI that builds firmware, Swift packages,
  Python bindings and WASM. *Demo:* a fixture replayed through `core/` from Python and Swift gives identical shots.
- **Phase 1: Racket firmware (rewrite).** Drivers with readback, sampler, pipeline on `core/`, link, backlog,
  config, status, set time, diag console, watchdog and crash log. OTA and power management may finish in Phase 4
  but their partition layout is fixed here. *Demo:* hits on the bench arrive in a Python CLI client, including
  after a reboot with no phone, and the host tests pass in CI.
- **Phase 2: App core.** RacketKit client, simulated racket, Live, History, Racket tab with calibration and
  recorder, players, SwiftData + CloudKit. *Demo:* full session on iPhone with the real racket and with the simulator.
- **Phase 3: Local coach.** AgentKit, tool registry, grounded renderer, LFM2.5 runtime, eval harness, dataset
  generator, fine-tune if needed. *Demo:* eval report meets the gate; coach answers on the phone offline.
- **Phase 4: Everything else.** Insights, match scoring + announcer + tap gestures, Watch, what-if screen, drills,
  practice plan, scout, review queue, memory, swing film, social sharing, glasses HUD, OTA, sweet-spot audio model,
  web emulator. *Demo:* each feature behind its own acceptance test.
- **Phase 5: Ground-truth tooling.** Video labelling pipeline, wall-speed test, swing-radius fit, optional robot rig.
