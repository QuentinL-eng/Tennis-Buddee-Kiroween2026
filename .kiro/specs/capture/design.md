# Capture: design

DRAFT. Requirements are CAP-n in `requirements.md`.

## Where things live
| Part | Place | Depends on |
|---|---|---|
| Middle-out sample store and scheduler | `firmware/components/extension`, `link` | `core`, `protocol/generated` |
| Phone-time stamp on packets | `apple/RacketKit` (`StampedPacket`) | CoreBluetooth callback only |
| Clock alignment | `core/include/rk/clock.h`, `core/src/clock.c`, bindings | libc only |
| Collision model (parameters in, speed/spin/location out) | `core/include/rk/collision.h` | `core` |
| Capture feature | `apple/App/Sources/Capture/` (new feature folder; `structure.md` gets the name) | RacketKit |
| Labelling and fit | `ml/capture/` (not `tools/`: it needs the `core` bindings) | `core`, `protocol/generated` |
| Session data | on the phone or its drive; laptop copy in `capture-data/` (gitignored); small samples into `fixtures/` with manifests | |
| Experiment output | `runs/` (gitignored) | |
| Decisions | `docs/adr/0011-capture-storage.md` (spike), `0012-clock-alignment.md`, `0013-ball-labels.md` | |

New Python dependency: OpenCV (video and image work). Pin it and record it in ADR 0002 (`make versions-check`).
SciPy for least squares is also proposed; if refused, the fit uses a small Gauss-Newton routine in `ml/capture/`.

## Session on disk
```
capture-data/<session_id>/
  session.manifest.json         CAP-13, schema ml/tb_ml/capture/schema/session.manifest.schema.json
  <player>/
    video_0001.mov ...          one-minute segments, video + audio on one timeline
    frames_0001.csv             per frame: index, presentation time (phone clock), dropped flag
    racket.rkstamp              CAP-5 stamped packet file
  shots.jsonl                   CAP-12 shot log, one JSON object per line
  prints/<shot_id>.heic         string-print photos
  labels/labels.json            CAP-25, written by the tools
```
`racket.rkstamp` extends the replay format (`replay/FORMAT.md`, section Stamped variant): the magic `RKSTAMP1`, then
per record `u16 length`, `u64 phone time (ns, monotonic)`, the packet bytes exactly as received. `formats.strip` gives
the plain replay file, so `rk_pipeline` replay and the Python decoders keep working. Labels:
`ml/tb_ml/capture/schema/labels.schema.json`; a failed or ambiguous label holds `null` instead of a number.

## Camera and storage (App)
Services, all behind protocols so tests inject fakes (views -> stores -> services -> hardware):
- `CameraService`: `AVCaptureSession`, picks the 1080p 240 fps format, sets custom exposure (1/2000 s), locks focus
  and white balance, reports the ISO, delivers video and audio sample buffers with host-clock timestamps.
- `SegmentWriter`: `AVAssetWriter` fed by the sample buffers, new file every 60 s, fragmented movie output so a cut
  file is still playable. Chosen over `AVCaptureMovieFileOutput` because it gives the timestamp of every frame, so
  dropped frames are known and the frame CSV is exact. The spike also tries `AVCaptureMovieFileOutput`; if the
  writer fails on the drive and the file output works, the decision is recorded in the ADR and this section changes.
- `StorageTarget`: holds the security-scoped bookmark, starts and stops access, reports free space and write speed,
  observes removal.
- `PacketWriter`: appends stamped packets, flushes about once a second, fsync on segment close.
- `ShotLogStore`: shots and defaults; matches `ShotSummary` ids from the link; JSON lines.
- `HealthMonitor`: `ProcessInfo.thermalState`, free space, BLE counters; pure function from inputs to a
  `HealthLevel` (ok, warn, stop). Thresholds in the Capture config file with provenance.
- `CaptureSession`: state machine (idle, ready, recording, closing, incomplete). Only this talks to the services.
- Views read stores only. The idle timer is disabled while recording. Interruptions and drive removal go through
  `CaptureSession.close(reason:)`, which finalises the open segment first.

Frame-rate honesty: iOS may lower frame rate under heat. `frames_*.csv` carries the real timestamps, and the
manifest records the measured mean frame period. The labelling tools use these, never the nominal 240.

## Raw stream, middle out (CAP-37 to CAP-40)
Why this shape: the link may carry less than 1 kHz when it is busy, and the samples nearest the impact matter most
(swing, contact, ring-down). Ordering by distance from the impact gives the best data first and degrades from the
far end. If the link can carry the full 1 kHz, nothing is abandoned and the timeline is gap free.

Budget: one `Sample9` is 18 bytes, so 1 kHz is 18 kB/s. `RawBlock` already carries 8 samples (170 bytes), which is
what fits an iPhone's usual 182-byte notification payload, and the schema generator refuses a longer message. So a block
is 8 samples and the full rate is 125 blocks per second: about 1.9 notifications per 15 ms connection interval, plus pose
at 30 Hz. The earlier idea of 12 samples per block (MTU 247) is dropped: it would not fit an iPhone. Not measured on this
racket yet. What can still break it: a longer interval granted by the phone, the small NimBLE buffer pool (12 buffers),
flash erase stalls (ADR 0010), 2.4 GHz traffic on court.

Built (firmware, host-tested):
- `firmware/components/extension`: `ext_store_t` (ring of raw int16 samples, 24 B each, one writer and any reader,
  seqlock from C11 atomics, ThreadSanitizer test) and `ext_sched_t` (cursor pair, peek then commit).
- The sampling task writes every complete sample's exact raw counts into the store (`sampling_set_extension`).
- `link_ext` (in the link component) turns blocks into `RawBlock` notifications. It runs after the shot delivery and
  only if `link_sm_drained` (nothing left to send, queue not full, no chunk re-requested). A refused block stays pending.
- Shared-pool guard: `tx_raw` in `link_task.c` sends only while more than `RK_EXT_RESERVED_BUFFERS` (6) of the 12 BLE
  buffers are free. A host test with one shared pool shows why: without the reserve a shot packet was delayed up to 8
  steps (80 ms); with it, 0.
- `SetMode raw_debug` is accepted; the mode is production at every boot.
- The impact event ends the running extension; the shot's window event (summary and window stored) starts the next.

Protocol: no wire change. Only the `RawBlock` doc text and the meaning of `gaps_total` (samples wanted but never sent)
changed; the schema hash and `vectors.json` were regenerated. No minor-version bump.

Store depth (measured on the racket, 2026-11-17): 2048 samples (48 KB) did not work. Free heap before BLE was 68 KB,
BLE init failed with `Malloc failed`, the mic failed, and 1.6 KB was left. 1024 samples (24 KB) works: 93 KB free before
BLE, 26 KB after BLE starts, mic ok. BLE itself takes about 66 KB.
Consequence: the store holds the last 1.0 s. When a shot's window is stored the store reaches back to about 0.96 s before
the impact, so the extension adds at most about 0.58 s before the acked window (which already gives 0.38 s). The target of
1 s before is out of reach with this RAM split. After the impact there is no such limit. Ways to get more, each its own
decision: shrink the 4 RAM backlog slots (about 33 KB), drop the high-g channels from the store (12 B per sample instead of
18), store 18 B per sample without the per-slot index (a seqlock on one global counter), or shorten the 512-sample
pipeline ring.

Measure, in order: (1) Mac with `bleak` and the racket on the bench: 10 minutes of simulated shots (taps and palm
hits, interval 3 s), report span before and after for each shot, abandoned total, longest block gap, and shot loss
(must stay 0); (2) the iPhone through `RacketKit`, which is what counts; (3) court, phone at real distance.

If the median span is under target: (a) leave high-g out of extension blocks (12 B per sample), since it only matters
near the impact and the window has it; (b) 16-bit high-g only above 2 g; (c) faster PHY or shorter interval if the
phone allows; (d) deeper store if RAM allows. One decision per change, in `docs/adr/0014-raw-stream.md`.

## Clock alignment (`core/`)
Model: phone receive time `t_rx = a + b * u + d`, with `u` the racket uptime in seconds (pose and tap packets carry
`uptime_ms`), `b` close to 1 (drift), `d >= 0` the delivery delay (BLE connection interval and queueing, several ms).
The racket crystal drifts tens of ppm, which is 10 to 30 ms over ten minutes, so drift must be fitted, not ignored.

**Coarse fit (CAP-17).** `rk_clock_fit(points, n, &fit)`. Points are `(u, t_rx)` from pose packets (30 Hz).
1. Bin by 2 s; in each bin keep the point with the smallest `t_rx - b0*u` (b0 from the first and last bins). These
   are the fastest packets, whose `d` is nearest the minimum.
2. Least squares on the kept points for `a` and `b`; drop points with residual over 3 sigma; refit once.
3. Return `a`, `b`, `n_used`, residual RMS, status. Needs at least 60 s span and 20 kept points.
Remaining error: `d_min` (the shortest real delivery delay) is common to all packets and unknown here. Step 4 sets it.

**Per-shot refinement (CAP-18, CAP-19).** `rk_clock_refine_shot(fit, shot_inputs, &out)`.
Inputs: IMU impact time in racket uptime (summary uptime and `impact_index`), the phone-audio snippet (mono float32,
sample rate, start time in phone clock, about 200 ms around the predicted impact), contact-frame time from the video
tool, camera-to-contact distance, air temperature.
1. Predicted impact on phone clock `t_pred = a + b * u_impact`.
2. Audio onset: in a window of +-60 ms around `t_pred`, high-pass, take the energy envelope, onset = first sample
   above a threshold relative to the local noise floor, then refine to the steepest rise. Result `t_audio_raw`.
3. Sound travel: `t_audio = t_audio_raw - distance / c`, `c = 331.3 + 0.606 * T_celsius` (m/s). Distance error of
   0.5 m costs 1.5 ms.
4. Residual `r_audio = t_audio - t_pred`. The session offset correction `d_min` is the median of `r_audio` over
   shots with a clean audio onset (at least 8 shots); each shot's residual is measured against it.
5. Frame check: `r_frame = t_frame - t_audio`; ok if `|r_frame| <= 1 frame + exposure/2` (the contact lasts about
   4 to 5 ms and the first visible frame can be up to one frame late, so this is the limit the video can show).
6. Result: final shot offset `a + d_min_corr`, method (`regression`, `audio`, `audio_frame`), `r_audio`, `r_frame`,
   status ok / weak / failed, with these rules: ok needs audio and frame agreeing within one frame; weak is a single
   source; failed is two sources disagreeing by more than one frame, or no onset found. The IMU impact sample has
   1 ms resolution, which is inside the budget.
Why audio is the anchor: its time resolution is microseconds and it shares the phone clock with the video. The
IMU impact spike gives the racket side, and the contact frame is the cross-check, not the anchor.

All times use `double` seconds in the API (a 10-minute session at 1 ms needs more than float32 holds). The core has
no libm transcendentals (ADR 0006); this module needs only `sqrt`, sums and sorts. No heap: callers pass fixed
arrays; capacity constants in `config.h`.

Constants for `config.h` (all start as `assumed` unless noted): fastest-packet bin 2 s, outlier limit 3 sigma, minimum
span 60 s, audio search window 60 ms, onset threshold ratio, frame period 1/240 s (`defined`), speed of sound
formula (`defined`).

## Collision model (`core/`, step 6 and CAP-31)
Today `rk_shot_analyze` uses the constants `RK_SWING_RADIUS_M`, `RK_SHOT_ACOR_CENTER`, `RK_SHOT_SPIN_GAIN`,
`RK_SHOT_LONGITUDINAL_GAIN_CM`. The change: put them into one parameter struct `rk_collision_params_t` (radius,
effective mass at the impact point as a function of along and across offset, restitution, friction, ball mass and
radius) that `rk_shot_profile_t` carries. The defaults are the config constants. The fit calls `rk_shot_analyze`
through the Python binding with candidate parameters, so the fit and the racket run the same code (principle 1).

Model, in plain terms: ball speed after contact `v_b = (1 + e) * m_eff / (m_eff + m_ball) * v_r`, where `v_r` is the
racket point speed along the face normal at the impact point, `v_r = omega * r`, with `r` the effective radius and
`m_eff` falling as the hit moves away from the sweet spot. Spin follows from the tangential speed and friction
`mu` limited by sliding. The fit estimates `r`, `m_eff(location)`, `e`, `mu`.

Fit: nonlinear least squares with a robust loss on train shots that have a speed label (and, for friction, a spin
label), using the video's own confidence as weight. Uncertainty from the Jacobian and by resampling shots
(bootstrap by session). Spin and location labels are fitted jointly only if both exist for a shot.
Per-racket parameters: radius and effective mass belong to a racket and player together. With one racket per player
the fit reports them per player and a pooled value; the held-out test uses the pooled value (stated in the report).

## Labelling tools (`ml/capture/`)
Classical computer vision, no neural network. Every function is pure from files to a label dict.

**Ball track and speed.**
1. Read the contact frame from the clock result (`t_frame` search window, the frame where the ball first moves
   or deforms), then the next N frames (default 8, about 33 ms).
2. Find the ball: background subtraction plus colour and size gate (ball radius in pixels from the manifest scale).
3. Scale: homography from court lines clicked once per camera placement, or a marked distance (two cones). The
   scene is a plane; the ball is not on it. Per-frame cross-check from the ball's apparent diameter (known 6.7 cm)
   gives its distance and so corrects the plane error to first order. The residual is reported.
4. Speed: straight-line fit of position against frame time over the first 4 to 6 frames after contact (before drag
   and gravity bend the path; both are small over 20 ms and corrected with the model). The reported speed is the
   in-plane speed plus an out-of-plane estimate from diameter change, with the angle to the image plane.
5. Confidence from track length, fit residual, diameter consistency and clock status. Fail reasons are an enum.

**Spin.** The ball pattern is defined once in `ml/capture/ball_pattern.yaml` (marks as unit vectors on the sphere,
colours). For each frame pair, search the 3D rotation that maps the pattern seen in frame k to frame k+1 (minimise
reprojection error of detected marks, which need at least 3 visible, non-collinear). Spin vector = rotation per
frame time, fitted over the frames. Rotation per frame above 180 degrees cannot be told from a smaller one, so
`rad/s >= pi * fps` is `ambiguous`. Axis is given in the camera frame and then in the court frame (needs the
homography). Expect few usable frames when the ball is under 25 px wide; the tool reports the pixel diameter.

**String prints.** Photo of the string bed with the chalk print. Steps: find the string bed (rectangle) by corners
clicked once per photo, or detected on a printed fiducial held on the frame; map to racket frame; the print's centroid
(the centre of the dust ellipse) gives `(along, across)` from the sweet spot, in metres. The ellipse size and how
sharp the edge is give the confidence. The chalk ball is a different ball (its mass and surface differ by a few
percent); its speed and spin labels are tagged `chalk` and are kept out of the speed and spin fit unless Quentin
decides otherwise (Q-CAP5). The print label feeds the location part of the model and the check of
`impact_along/across`.

## Splits and honest evaluation
`ml/capture/split.py` writes `capture-data/splits.json` before labelling is looked at: lists sessions and players,
assigns train, validation, test by session and player (rule in CAP-27), stores its SHA-256 and each release
evaluation. Every fit and report script loads it and checks the hash first.

## Correctness properties
### Property 1: clock fit recovers a known line
*For any* offset, drift up to 100 ppm and delivery delay noise (any distribution with `d >= 0`), the fit returns
`a` within the minimum delay and `b` within 5 ppm.
**Validates: Requirements CAP-17**
Test: `ml/tests/test_clock_property.py::test_the_planted_line_is_recovered` (hypothesis), `core/tests/test_clock.c`

### Property 2: refinement never reports ok when sources disagree
*For any* audio onset and contact-frame time more than one frame apart, status is not ok.
**Validates: Requirements CAP-18, CAP-20**
Test: not yet written (task 5): `core/tests/test_clock.c::test_disagreement_is_not_ok`.

### Property 3: failed labels hold no number
*For any* label with a failure reason, its value fields are null.
**Validates: Requirements CAP-25, CAP-26**
Test: `ml/tests/test_capture_formats.py::test_a_failed_label_that_still_holds_a_number_is_refused` (the format; the tools are task 12)

### Property 4: test split evaluated once
Running the evaluation twice for one tag fails the second time.
**Validates: Requirements CAP-30**
Test: not yet written (task 15): ml/tests/test_split.py.

### Property 5: stamped file replays like the unstamped file
Stripping stamps gives bytes the existing replay runners accept with identical logs.
**Validates: Requirements CAP-5**
Test: `ml/tests/test_capture_formats.py::test_a_stamped_copy_strips_back_to_the_exact_fixture_and_replays_to_its_golden_log`

### Property 6: the raw extension never changes how shots are delivered
*For any* link capacity pattern, the ShotSummary and WindowChunk packets sent with the extension running are the same
bytes in the same order as without it, and none is delayed beyond the shared-pool bound.
**Validates: Requirements CAP-38, CAP-41**
Test: `firmware/host/tests/test_link_ext.c::test_shots_are_delivered_exactly_as_without_the_extension_over_many_link_patterns`,
`::test_with_a_shared_buffer_pool_the_reserve_keeps_shot_delay_small`

### Property 7: a reader never sees a torn sample
*For any* interleaving of the sampling task writing and the link task reading, a sample the store returns equals what was
written for that index.
**Validates: Requirements CAP-37**
Test: `firmware/host/tests/test_extension_threads.c` (ThreadSanitizer)

## Test without hardware
`SimulatedRacketLink` plus a `FakeCameraService` that emits synthetic frames with a known impact time lets the
whole app path run in the simulator (the iPhone simulator has no 240 fps camera). Synthetic video for the
labelling tools: `ml/capture/synth.py` renders a ball with the pattern on a plane with known speed, spin and
camera, giving ground truth for the tools' own tests. Real 240 fps behaviour (camera, drive, heat) is only checked
on the phone, by the spike and the pilot.

## Risks
| Risk | Effect | Mitigation |
|---|---|---|
| iOS refuses 240 fps writing to an external drive | no external storage | spike first; internal fallback (CAP-9) |
| Phone heats at 240 fps outdoors | throttle, fewer frames | live warning, segments, shade, frame CSV |
| Ball under 25 px wide | spin unreadable | camera 2 to 3 m from contact; report pixel size |
| Racket delivery delay larger than assumed | sync residual high | audio is the anchor; residual reported per shot |
| Racket shot not detected | lost label | manual add by video time (CAP-12) |
| Few sessions for held-out session and player | weak test | plan the roster before session 1 (Q-CAP2) |
| Chalk ball behaves differently | biased labels | tag chalk shots, exclude from speed and spin fit |

## Decisions (Quentin's answers to Q-CAP1 to Q-CAP8)
- **Q-CAP1 As much data as possible.** Quentin: use the full BLE bandwidth. Plan: add a continuous raw stream to
  the firmware, middle out around each shot (CAP-37 to CAP-40), measure the spans, then decide. Shot windows stay
  acked and complete, so every hit is whole whatever the stream does (CAP-36). Adds a firmware task and a small
  protocol change (see design).
- **Q-CAP2 Roster.** Accepted: players A and B in sessions 1 and 2, player C only in session 3 as the test.
- **Q-CAP3 RacketKit stamp.** Allowed (CAP-16).
- **Q-CAP4 Uncertainty.** My choice: no protocol change. `core/` gets `rk_shot_uncertainty(shot, params, &out)` that
  returns a one-sigma for ball speed, spin and location from the fitted residual constants (provenance `fitted`).
  The app and Python call it. The racket's `ShotSummary` keeps its estimate flags. Reason: a protocol change
  touches firmware, three bindings and goldens for a number the phone can compute. Revisit if the racket must
  show it itself.
- **Q-CAP5 Chalk ball.** Chalk shots stay out of the speed and spin fit.
- **Q-CAP6 Dependencies.** OpenCV and SciPy, exact pins, recorded in ADR 0002.
- **Q-CAP7 Data location.** On the phone (or its drive); Quentin moves it. Repo `capture-data/` is only the place a
  copied session is put on the laptop (gitignored). Copies are checked with `verify.py` (CAP-35).
- **Q-CAP8 GoPro.** Dropped. No second video source anywhere in the spec.
