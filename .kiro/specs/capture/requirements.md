# Capture: requirements

DRAFT, waiting for Quentin's review. Nothing is built from this until it is approved (the spike, task 1, may start
first only if Quentin says so).

Goal: record synchronised 240 fps video and racket IMU data, then turn each session into ground-truth labels for
ball speed, ball spin and impact location, and use them to fit and validate the physics in `core/`. The labels
replace the estimates listed at the top of `core/include/rk/shot.h` (swing radius 1.15 m, ball speed
`(1 + e) v`, spin gain, along-racket gain).

Setup: two iPhone 16 (USB-C, iOS 18), one per player, each paired to one racket over BLE. No radar gun. Balls: new pressurised can per session (can id logged), marked with paint
marker in one fixed asymmetric pattern; one chalk-coated ball for string prints. No GoPro (dropped by Quentin).
Session data stays on the phone; Quentin moves it to the laptop or cloud afterwards (CAP-35).

Words used here: **video label** = a value measured from video by the offline tools. It is agreement with video,
never "truth". **Frame** = one video frame, 4.17 ms at 240 fps.

## What this spec cannot promise (read first)
- Ball speed from one camera is the speed across the image plane. A ball moving toward or away from the camera is
  under-measured. The camera must look side-on to the shot line; the tools report the angle error they can see.
- At 1/2000 s the ball moves 2 cm during the exposure at 40 m/s (about a third of a ball diameter). Speed
  tracking copes; reading painted marks for spin needs bright light and a close camera.
- Spin can only be read when the ball turns less than half a turn between frames: below about 750 rad/s
  (about 7200 rpm) at 240 fps. Faster spin is reported as ambiguous, not as a number.
- The 1 kHz IMU stream is 18 kB/s of payload, which BLE can carry in principle. The 17% delivery in ADR 0003 was
  measured on the OLD firmware and protocol, not on this racket. The new firmware has no raw stream yet
  (`SetMode raw_debug` is refused). Capture adds one and measures what really arrives (CAP-37 to CAP-39). Until
  that is measured, no gap-free claim is made. Shot windows (384 ms before impact, 64 ms after) stay acked and
  complete, so every hit is whole even if the continuous stream has gaps.
- The racket microphone audio is not sent to the phone. Audio alignment uses the phone's microphone, so sound
  travel time (about 2.9 ms per metre) must be corrected.

## Capture mode (iPhone and Mac app)

**CAP-1 Capture entry**
THE APP SHALL provide a Capture mode, reached from the Racket tab, that works with the real racket link and with
the simulated racket link (APP-3).

**CAP-2 Video format**
WHEN Capture starts a recording, THE APP SHALL record 1920x1080 at 240 fps. IF the device or storage cannot do
this, THEN THE APP SHALL refuse to start and say why. It SHALL NOT fall back to another format silently.

**CAP-3 Manual exposure and locks**
WHEN recording, THE APP SHALL use a fixed shutter of 1/2000 s or faster, locked focus and locked white balance.
THE APP SHALL show the three locks and the resulting ISO live. IF the ISO needed for a usable image exceeds the
limit in `core/include/rk/config.h` (assumed until the pilot sets it), THEN THE APP SHALL warn that the scene is
too dark. THE APP SHALL NOT change shutter, focus or white balance during a recording.

**CAP-4 Audio**
WHEN recording, THE APP SHALL record phone audio on the same timeline as the video, uncompressed or at the
highest quality the device offers, with automatic gain and noise suppression off.

**CAP-5 Racket data beside the video**
WHILE a racket is connected and a recording runs, THE APP SHALL save every received racket packet (pose,
shot summary, window chunk, tap, status, and raw block when the debug mode is on) with the phone clock time at
which it arrived, in a file beside the video. Bytes are stored exactly as received.

**CAP-6 No new BLE code**
THE APP SHALL get racket data only through `RacketKit` and the generated protocol. The only change to `RacketKit`
is stamping each received packet with the phone's monotonic clock at the moment CoreBluetooth delivers it
(CAP-16).

**CAP-7 Storage target**
THE APP SHALL let the user pick an external USB-C drive folder (security-scoped URL) or internal storage as the
destination, and SHALL show which one is in use.

**CAP-8 Drive removal and sleep**
WHEN the external drive is removed, the screen locks, the app is interrupted or the phone sleeps during a
recording, THE APP SHALL keep every sample written before that moment readable, SHALL tell the user, and SHALL NOT
crash. Video SHALL be written in segments (default one minute) so at most one segment is at risk.

**CAP-9 Fallback storage**
IF the spike (task 1) shows that external-drive writing is not reliable, THEN THE APP SHALL record to internal
storage and offer to copy finished sessions to the drive between sets. The result and decision are recorded in an
ADR before this requirement is finalised.

**CAP-10 Live health**
WHILE recording, THE APP SHALL show thermal state, free space with minutes remaining at the measured write rate,
and BLE health (link state, pose packets per second, time since last packet, pose sequence gaps, racket backlog
and sample-gap counters from Status).

**CAP-11 Warn before throttling**
WHEN the thermal state reaches fair, or free space falls below 10 minutes of recording, or BLE health is bad for
5 s, THE APP SHALL show a warning before the system reduces frame rate or the link drops. WHEN the thermal state
reaches serious, THE APP SHALL close the current segment cleanly and tell the user to stop and cool the phone.

**CAP-12 Per-shot log**
THE APP SHALL keep a log with one entry per racket shot: shot id, player, stroke type, intended spin, ball id, can
id, notes, and whether the ball was the chalk ball. Before a set the user fills defaults (player, stroke, spin,
ball id); each arriving shot takes them, and any field can be edited afterwards. Shots the racket did not report
can be added by hand with a video time.

**CAP-13 Session manifest**
THE APP SHALL write a manifest per session (principle 6): app version, device model and OS, firmware version,
protocol version, sensor scales and sensor-to-racket matrix (from Status), IMU sample rate, video format
(resolution, fps, shutter, ISO, focus, white balance gains), clock offset and drift with their fit quality (written
when the clock fit is run), can ids, ball ids, ball pattern id, court and camera set-up notes, camera-to-racket
distance, air temperature (typed in), storage target, list of files with SHA-256, and gaps.

**CAP-14 Session lifecycle**
THE APP SHALL support start session, start/stop set, stop session. Stopping always closes the video, flushes the
packet file and writes the manifest. A session left open by a crash SHALL be repaired on next launch (close files,
mark the manifest `incomplete`).

**CAP-15 Layering**
Views SHALL NOT touch BLE, camera or disk. Stores SHALL be small and single-purpose (camera, storage target,
packet writer, shot log, health). No file over about 300 lines without a reason at its top.

## Clock alignment (`core/`, bound to Swift and Python)

**CAP-16 Receive stamps**
THE RACKETKIT SHALL attach to each decoded packet the phone's monotonic time (the clock that video and audio
timestamps use) taken in the CoreBluetooth delivery callback.

**CAP-17 Offset and drift**
THE CORE SHALL estimate the racket-to-phone offset and drift by regression of packet receive time on racket
uptime, using a fastest-packet filter (packets with the least delivery delay), and SHALL return offset, drift,
number of points used, and fit residual. IF the data is too short or too scattered, THEN THE CORE SHALL return a
status and no offset.

**CAP-18 Per-shot refinement**
WHEN a shot's phone-audio snippet and contact-frame time are available, THE CORE SHALL refine that shot's
racket-to-phone time by matching the IMU impact spike to the audio onset (after sound-travel correction, CAP-19) and
checking it against the contact frame, so that the aligned IMU impact time is within one frame (about 4.17 ms) of the
contact frame.

**CAP-19 Sound travel**
THE CORE SHALL correct the audio onset for distance from the contact point to the phone microphone, using the
distance in the manifest and a speed of sound from the typed air temperature.

**CAP-20 Residual per shot**
THE CORE SHALL report for every shot: final offset, the method used (regression only, audio, audio and frame), the
residual between methods, and a status (ok, weak, failed). A shot whose methods disagree by more than one frame
SHALL NOT be reported ok.

**CAP-21 One implementation**
Clock alignment SHALL exist once in `core/`. The Swift and Python bindings SHALL return the same numbers for the
same input (golden test).

## Offline labelling (`ml/capture/`, Python, uses `core/` bindings)

**CAP-22 Ball track and speed**
THE TOOL SHALL find the ball in the frames after contact, track it, and compute ball speed in m/s with scale from
court lines or a marked distance recorded in the manifest. Every label SHALL carry a confidence (0 to 1) and, when
it fails, a reason from a fixed list (no ball found, ball lost, scale missing, ball too fast between frames, motion
out of plane, bad clock, other).

**CAP-23 Spin rate and axis**
THE TOOL SHALL estimate spin rate (rad/s) and axis by fitting the known ball pattern to the marks seen over
consecutive frames. IT SHALL report ambiguous when rotation per frame could exceed half a turn, and fail with a
reason when marks cannot be read.

**CAP-24 Impact location from prints**
THE TOOL SHALL turn each string-print photo into an impact position along and across the face, in metres from the
sweet spot in the racket frame, using the string bed corners as reference. Every label has a confidence and a
failure reason.

**CAP-25 Label file**
Labels SHALL be written per session to a versioned JSON file listing, per shot: values, units, confidence, method
version, failure reason, the clock status (CAP-20), and the source files. A failed label has no number in it.

**CAP-26 No guesses**
THE TOOLS SHALL NOT fill a missing label with a default or an estimate from the racket. Labelling code SHALL NOT read
the racket's own ball speed, spin or location (no label may be derived from the thing it checks).

## Fit and validate (`ml/capture/`)

**CAP-27 Fixed splits**
BEFORE any fitting, THE TOOL SHALL write a split file that assigns every session and player to train, validation
or test, and store its SHA-256. The test set SHALL contain a session and a player that train and validation never
saw. THE TOOL SHALL refuse to fit if the hash does not match.

**CAP-28 Collision model fit**
THE TOOL SHALL fit, on the train labels, the collision-model parameters used by `core/`: effective swing radius,
effective mass at the impact point (as a function of impact location), restitution, and friction. It SHALL report each
parameter with an uncertainty and provenance `fitted`. No neural network.

**CAP-29 Held-out report**
THE TOOL SHALL report, on the test split, error for ball speed, spin rate and impact location as agreement with the
video labels (median and 90th percentile absolute error, bias), with the label noise noted, per player. It SHALL
also report the same numbers for the old assumed constants, so improvement is visible.

**CAP-30 Test set used once**
THE TOOL SHALL run the test split once per release tag and record it in the split file. A second run for the
same tag SHALL be refused.

**CAP-31 Result goes into `core/`**
WHEN a fit is accepted, THE CORE SHALL take the fitted constants from `config.h` with provenance `fitted` (value,
uncertainty, date, dataset hash in the comment) and SHALL report ball speed, spin and impact location with an
uncertainty, given by a core function next to `rk_shot_analyze` (the protocol and the racket's `ShotSummary` stay
unchanged; Quentin's decision, see design). No constant that was fitted SHALL remain `assumed`.

## Acceptance (measured on real sessions, not unit tests)

**CAP-32 Pilot (30 to 50 shots)**
Clock residual under one frame on at least 90% of shots, and no recording lost (every started segment playable,
every racket packet file complete up to the last write, every shot the racket reported has a complete window).

**CAP-33 Data target**
About 600 recorded hits over 3 sessions with 2 to 3 players, giving at least 300 usable ball-speed labels, 150
usable spin labels and 100 string prints spread across the face (the spread is checked by the tool: at least 4 of
6 face zones hold 10 or more prints).

**CAP-35 Move off the phone**
THE APP SHALL keep sessions on the phone (or the chosen drive) as folders that can be copied with Files, AirDrop or
a cable. THE MANIFEST SHALL list every file with its SHA-256, and `ml/capture/verify.py` SHALL check a copied
session against it and name any missing or changed file. THE APP SHALL NOT delete a session.

**CAP-36 Shot completeness**
WHILE recording, THE APP SHALL count, per session, shots reported by the racket, shots whose window arrived
complete, shots re-requested, and shots missing. IF a shot is incomplete, THEN THE APP SHALL keep re-requesting it
(RacketKit delivery) and SHALL show it in the live health. THE MANIFEST SHALL record these counts. WHEN a set ends
with a shot still missing, THE APP SHALL say so before the user closes the session.

**CAP-34 Reporting rule**
Reported accuracy SHALL be measured only on the held-out session and player and worded as agreement with video
labels.

## Locally computed data comes first

**CAP-41 Racket results are never lost**
THE RACKET SHALL deliver, for every detected shot, the result it computed itself (`ShotSummary` with its analysis:
stroke, spin type, swing speed, ball speed and spin estimates, face angle, swing path, impact location, saturation
flags, time) together with the 448-sample window, acked, resent until acked, kept in the RAM and flash backlog across
disconnects and reboots. THE RACKET SHALL send nothing of the raw stream that could delay, reorder or drop these. THE
APP SHALL save each result exactly as received, once per shot id, in `racket.rkstamp` and in the shot log, before it
sends the ack. THE APP SHALL show the racket's own estimate next to the video label later, never replace it.
This holds in production and in raw_debug, and is proven before any raw-stream code is merged (task 2a).

## Raw stream, middle out (firmware, protocol and app)

Idea (Quentin): after each shot, send the samples nearest to the impact first and move outward, before and after,
for as long as there is time. When the next shot is detected, stop and start again from that shot's impact. The
acked 448-sample window stays the guaranteed core; this adds more around it.

**CAP-37 Middle-out extension**
WHEN the racket is in raw_debug mode and has detected a shot, THE RACKET SHALL, after the shot's summary and window
are queued, send further IMU samples (all 9 channels, in `RawBlock` notifications) in order of distance from the
impact sample, alternating one block before the window and one block after it, outward. Blocks after the impact
SHALL only contain samples that already exist. The extension SHALL start only after the shot's own summary and window
have been stored for delivery (CAP-41). WHEN the next shot is detected, THE RACKET SHALL stop the old
extension, count the unsent samples as abandoned, and start a new one around the new impact. After the last
shot the extension SHALL end when it reaches the store limit before and the present time after, or at the time
limit in `config.h` (assumed 10 s). Between a shot's extension and the next shot, no other samples are sent.

**CAP-38 Priority and no harm**
Shot summaries, window chunks, acks, resends and the pose stream SHALL always go before extension blocks. A full
link SHALL pause the extension (the cursors wait), never delay or lose a shot. Extension blocks are best effort: not
acked, never resent. Samples are counted in `gaps_total` when they are abandoned (a new shot starts) or overwritten
in the store before they could be sent (`gaps_total` counts such samples since boot). THE RACKET SHALL keep a
bounded sample store of at least the depth in `config.h` (1024 samples, 1 s, the most the racket's RAM allows next to BLE and the mic; design). raw_debug SHALL still be left on reboot (FW-17).

**CAP-39 Use the link fully**
THE LINK SHALL ask for the fastest settings the phone allows (largest MTU, data length extension, 2M PHY, shortest
connection interval iOS accepts). `RawBlock` SHALL carry as many samples as fit one notification (12 at MTU 247).
The settings really granted SHALL be logged in the manifest.

**CAP-40 Merge and coverage**
THE TOOLS SHALL merge, per session, the window of each shot and all extension blocks by sample index into one
timeline with exact gaps (a sample in any source is present). For every shot THE TOOLS SHALL report the contiguous
span around the impact, `[-before ms, +after ms]`, and the session manifest SHALL hold the distribution of these
spans and the abandoned-sample total. The numbers are measurements, never promises. IF the median span is below
the target in design (assumed: 1 s before, 1 s after), THEN a new decision is made from the options in design.
