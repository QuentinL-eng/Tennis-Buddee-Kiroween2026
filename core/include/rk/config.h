/* core configuration: every tunable constant, with its unit and provenance (principle 7, requirement C-2).
 *
 * One constant per line, parsed by core/tools/gen_config.py, which writes the Swift and Python views:
 *     #define RK_NAME value   followed by a C comment holding   unit | provenance | source
 * provenance is one of: measured, fitted, assumed, datasheet, derived, defined.
 *   assumed  = nobody measured or fitted it yet; a calibration or experiment must replace it.
 *   derived  = computed from the constants above it.
 * Do not hard-code any of these numbers elsewhere.
 */
#ifndef RK_CONFIG_H
#define RK_CONFIG_H

/* --- physical constants ------------------------------------------------------------------------------- */
#define RK_STANDARD_GRAVITY 9.80665f /* m/s2 | defined | standard gravity (CGPM 1901) */
#define RK_DEG_TO_RAD 0.017453292519943295f /* rad/deg | defined | pi / 180 */

/* --- sampling ------------------------------------------------------------------------------------------ */
#define RK_SAMPLE_RATE_HZ 1000 /* Hz | measured | IMU output rate used on court; raw BLE got ~17% of it (ADR 0003) */

/* --- sensor ranges and sensitivities (LSM6DSV320X, DS14623 Rev 3, Table 3 and CTRL6/CTRL8/CTRL1_XL_HG) -------
 * Sensitivity tables are indexed by the register full-scale code; 0 marks a code core refuses (rk_units). */
#define RK_ACCEL_FS_CODE 3 /* code | datasheet | FS_XL = 11 selects +-16 g */
#define RK_GYRO_FS_CODE 4 /* code | datasheet | FS_G = 100 selects +-2000 dps; pinned (ADR 0004) */
#define RK_HIGHG_FS_CODE 4 /* code | datasheet | FS_XL_HG = 100 selects +-320 g */
#define RK_ACCEL_SENS_MG_BY_CODE { 0.061f, 0.122f, 0.244f, 0.488f } /* mg/LSB | datasheet | FS_XL 00..11 = +-2..16 g */
#define RK_HIGHG_SENS_MG_BY_CODE { 0.976f, 1.952f, 3.904f, 7.808f, 10.417f } /* mg/LSB | datasheet | FS_XL_HG 000..100 = +-32..320 g */
#define RK_GYRO_SENS_MDPS_BY_CODE { 0, 8.75f, 17.5f, 35.0f, 70.0f } /* mdps/LSB | datasheet | FS_G 001..100; 000 reserved; 101 (4000 dps per datasheet) refused until bench-verified, ADR 0004 */
#define RK_ACCEL_RANGE_G 16 /* g | datasheet | nominal low-g range; saturates on hard hits, so impacts use high-g */
#define RK_HIGHG_RANGE_G 320 /* g | datasheet | nominal high-g range */
#define RK_GYRO_RANGE_DPS 2000 /* dps | measured | nominal range in use; codes 0x05-0x07 read back as +-2000 on the old firmware (ADR 0004) */
#define RK_IMU_HAODR_SEL 1 /* code | datasheet | HAODR_CFG = 01 with ODR code 1001 gives exactly 1000 Hz (high-performance mode gives 960) */
#define RK_IMU_ODR_CODE 9 /* code | datasheet | ODR_XL / ODR_G = 1001 */
#define RK_IMU_HIGHG_ODR_CODE 4 /* code | datasheet | ODR_XL_HG = 100 (960 Hz; HAODR applies to the high-g channel too) */
/* SI scales (and the real clip points, e.g. ~2294 dps at +-2000) are computed only by rk_scales_from_codes()
 * from the tables above; they are deliberately not repeated here. */

/* --- impact window -------------------------------------------------------------------------------------- */
#define RK_WINDOW_PRE_SAMPLES 384 /* samples | assumed | carried over from the old firmware (384 ms); not optimised */
#define RK_WINDOW_POST_SAMPLES 64 /* samples | assumed | carried over from the old firmware (64 ms); not optimised */
#define RK_WINDOW_SAMPLES (RK_WINDOW_PRE_SAMPLES + RK_WINDOW_POST_SAMPLES) /* samples | derived | 448 */

/* --- racket geometry ------------------------------------------------------------------------------------ */
#define RK_RACKET_LENGTH_M 0.686f /* m | measured | butt to tip */
#define RK_SWEET_SPOT_DISTANCE_M 0.48f /* m | measured | IMU to sweet spot along racket +x */
#define RK_SWING_RADIUS_M 1.15f /* m | assumed | swing effective radius; never fitted, the swing-radius calibration replaces it */

/* Default sensor-to-racket rotation, row-major. Racket frame: x to the tip, y across the face, z face normal.
 * This is a 180 deg turn about the in-plane axis (x - y)/sqrt(2), i.e. the board is mounted flipped over.
 * (The build prompt calls it "180 deg about the face normal"; that would be diag(-1,-1,1). The matrix is what
 * the robot fit and the gravity check confirmed, so the matrix is kept.) Calibration replaces it per racket. */
#define RK_DEFAULT_SENSOR_TO_RACKET { 0, -1, 0, -1, 0, 0, 0, 0, -1 } /* ratio | fitted | robot-arm fit, confirmed by gravity */
/* --- orientation filter (rk_orient, ADR 0005) ------------------------------------------------------------- */
#define RK_ORIENT_KP 2.0f /* 1/s | assumed | gravity correction gain, ~0.5 s time constant; to be tuned on fixtures */
#define RK_ORIENT_ACCEL_GATE_MPS2 0.98f /* m/s2 | assumed | use accel only when its magnitude is within 0.1 g of 1 g */
#define RK_ORIENT_MAX_DT_S 0.05f /* s | assumed | a longer step is a gap: the filter restarts from gravity */

/* --- impact detection (rk_impact) ------------------------------------------------------------------------ */
#define RK_IMPACT_JUMP_MPS2 (10 * RK_STANDARD_GRAVITY) /* m/s2 | assumed | 10 g high-g step between samples; old firmware's inline value, never fitted */
#define RK_IMPACT_GYRO_GATE_RADS (290 * RK_DEG_TO_RAD) /* rad/s | assumed | 290 dps swing gate; old firmware's inline value, never fitted */
#define RK_IMPACT_REFRACTORY_SAMPLES 100 /* samples | assumed | 100 ms: one ball contact plus string ring-down */
#define RK_MIC_CONFIRM_JUMP_MPS2 (3 * RK_STANDARD_GRAVITY) /* m/s2 | assumed | smaller high-g step that confirms a mic trigger (blocks, soft volleys) */
#define RK_MIC_CONFIRM_SAMPLES 20 /* samples | assumed | mic trigger and confirming jump within 20 ms of each other */
#define RK_MIC_SWING_GATE_RADS 2.0f /* rad/s | assumed | a mic hit needs some racket movement, so a tap on a still racket is not a hit (old firmware impact.cpp MIC_SWING_RADS) */
#define RK_MIC_SWING_LOOKBACK_SAMPLES 300 /* samples | assumed | that movement within the 300 ms before the jump (old firmware impact.cpp MIC_SWING_LOOKBACK) */

/* --- shot analysis (rk_shot) ---------------------------------------------------------------------------------
 * Ported once from the old project's ShotAnalyzer.swift (old-repo HEAD fa3f063, read as reference, no code copied).
 * Every value below is the old app's tuning, never re-measured here: the stroke rules were fitted on ONE labelled
 * indoor session (22 light hits, so any score on it is in-sample); the ball speed has no ground truth at all
 * (the wall-speed test was never recorded); the swing radius was never fitted. They stay "assumed" until a
 * calibration or a held-out session replaces them. */
#define RK_SHOT_VOLLEY_MAX_SWING_DEG 45.0f /* deg | assumed | volley = racket turned less than this in the 350 ms before contact (old ShotAnalyzer.volleyMaxSwingDeg; fitted on the room session) */
#define RK_SHOT_SWING_SPAN_SAMPLES 350 /* samples | assumed | span of that turn, 350 ms at 1 kHz (old ShotAnalyzer.swingSpan); must fit the window's 384 pre-impact samples */
#define RK_SHOT_SERVE_MIN_TIP_UP 0.6f /* ratio | assumed | serve = racket long axis within this of vertical at contact (old serveMinTipUp) */
#define RK_SHOT_SERVE_MIN_OMEGA_RADS 4.0f /* rad/s | assumed | and turning at least this fast (old analyze(): omega greater than 4) */
#define RK_SHOT_SERVE_MAX_VERTICAL -0.1f /* ratio | assumed | with a taught forehand sign, a forehand-face hit that turns the backhand way past this is a serve (old serveMaxVertical) */
#define RK_SHOT_LATERAL_GAIN_CM 1.65f /* cm | assumed | across-face offset per unit roll ratio (old ImpactModel.lateralGain) */
#define RK_SHOT_LONGITUDINAL_GAIN_CM 10.0f /* cm | assumed | tip/throat offset per unit normalised frame ringing (old ImpactModel.longitudinalGain) */
#define RK_SHOT_JOLT_DEADBAND 0.02f /* ratio | assumed | handle kick below this counts as centred, no tip/throat sign (old joltDeadband) */
#define RK_SHOT_ACOR_CENTER 0.42f /* ratio | assumed | apparent coefficient of restitution at the sweet spot (old acorCenter) */
#define RK_SHOT_SPIN_GAIN 0.7f /* ratio | assumed | share of the brushing speed that becomes ball surface speed (old spinGain) */
#define RK_SHOT_BALL_RADIUS_M 0.0335f /* m | assumed | tennis ball radius for the spin estimate (old analyze(): 0.0335) */
#define RK_SHOT_FLAT_SPIN_RADS 62.83185f /* rad/s | assumed | below this (600 rpm) the spin is called flat (old analyze(): spinRPM less than 600) */

/* --- handle taps (rk_tap) ------------------------------------------------------------------------------------
 * Ported once from the old firmware's tapStep (main.cpp) and single-jolt detector (tap.cpp), reference only. Tap
 * LOCATION (wide/narrow side, along the handle) is a separate, later feature and is not part of this. All values are
 * the old tuning, never fitted on labelled gesture recordings (none exist): "assumed" until a labelled session does. */
#define RK_TAP_TRIGGER_MG 200 /* mg | measured | jolt of the low-g vector from its resting baseline that opens a tap. Racket 2026-11-22, light taps by hand: face 400-930 mg, edge 230-390 mg (the edge moves less), so the old 400 (TAP_TRIG_MG) missed light edge taps. A flat 300 counted the shake after each tap; RK_TAP_SHADOW_RATIO handles that */
#define RK_TAP_SHADOW_RATIO 0.55f /* ratio | measured | within the gesture gap, the next jolt must exceed this share of the last one. Racket 2026-11-22: the shake after a tap reached 0.45 of it, the second tap of a light double 0.72-0.9 */
#define RK_TAP_QUIET_MG 133 /* mg | assumed | an open jolt ends when the deviation falls under this (old firmware: a third of its 400 mg trigger, kept when the trigger dropped) */
#define RK_TAP_MAX_LEN_SAMPLES 25 /* samples | assumed | a tap's jolt may last this long, 25 ms at 1 kHz (old TAP_MAX_LEN) */
#define RK_TAP_REFRACTORY_MS 100 /* ms | assumed | ignore a new tap this soon after one ended (old TAP_REFRACTORY_MS) */
#define RK_TAP_BASELINE_SHIFT 7 /* shift | assumed | running resting baseline follows the vector with weight 1/128 (old cfg_base_shift) */
#define RK_TAP_GAP_MS 450 /* ms | assumed | a tap this soon after the previous one joins its gesture (old TAP_GAP_MS) */
#define RK_TAP_MAX_JOLT_MG 12000 /* mg | assumed | a jolt this big, near the 16 g rail, is a ball impact not a tap (old TAP_MAX_JOLT_MG) */
#define RK_TAP_MAX_GYRO_RADS 2.618f /* rad/s | assumed | rotation this fast on any axis, 150 dps, means a swing is under way (old TAP_MAX_GYRO_DPS) */
#define RK_TAP_SWING_HOLD_MS 300 /* ms | assumed | taps are ignored until it has been calm this long after a swing (old TAP_SWING_HOLD_MS) */
#define RK_TAP_RALLY_HOLD_MS 2500 /* ms | assumed | no taps this soon after a ball hit: a rally is still going (old TAP_RALLY_HOLD_MS) */
#define RK_TAP_MAX_GESTURE 3 /* taps | defined | single, double, triple are the protocol gestures; more taps are refused, not truncated (old firmware allowed 5) */
#define RK_TAP_SIDE_RATIO 1.5f /* ratio | assumed | a tap's jolt is on the face (z) or edge (y) when that axis is this much bigger than the other; no labelled side taps yet */

/* --- window history (rk_window) --------------------------------------------------------------------------- */
#define RK_HISTORY_SAMPLES 512 /* samples | assumed | ring size: the 448-sample window plus 64 samples of pipeline latency */
#define RK_SATURATION_FRACTION 0.98f /* ratio | assumed | a channel counts as saturated at 98% of its real clip point */

/* --- racket backlog (firmware/components/backlog) -------------------------------------------------------- */
#define RK_FLASH_SECTOR_BYTES 4096 /* bytes | datasheet | ESP32-C3 SPI flash erase unit */
#define RK_FLASH_PAGE_BYTES 256 /* bytes | datasheet | SPI flash program page */
#define RK_BACKLOG_SLOT_BYTES (2 * RK_FLASH_SECTOR_BYTES) /* bytes | derived | one record: 32 B header + summary + packed window */
#define RK_BACKLOG_RAM_SLOTS 4 /* records | assumed | ~33 KB of RAM: covers a short link stall without touching flash */
#define RK_BACKLOG_SPILL_ABOVE 2 /* records | assumed | while connected, spill once more than this many wait; with no link every record spills. Up to this many in-delivery shots can be lost on a sudden power cut */

/* --- board wiring (Seeed XIAO ESP32-C3) ---------------------------------------------------------------------- */
#define RK_PIN_I2C_SDA 6 /* GPIO | datasheet | XIAO pin D4 */
#define RK_PIN_I2C_SCL 7 /* GPIO | datasheet | XIAO pin D5 */
#define RK_IMU_I2C_ADDR 106 /* addr | datasheet | 0x6A: LSM6DSV320X with SDO tied to GND */
#define RK_I2C_HZ 400000 /* Hz | assumed | I2C fast mode; FIFO words are 7 B, so 1 kHz x 3 words is ~170 kbit/s plus overhead */
#define RK_SAMPLING_DRAIN_MS 4 /* ms | assumed | FIFO drain period: 4 samples per read keeps the status-read overhead small; FIFO holds ~70 ms */
#define RK_SAMPLING_MAX_WORDS 96 /* words | assumed | most FIFO words read per drain (32 samples); the rest wait for the next drain */
#define RK_PIN_MIC_SCK 3 /* GPIO | measured | XIAO pin D1 (INMP441 SCK); from the old firmware's i2s_set_pin, not the D6 the build prompt says */
#define RK_PIN_MIC_WS 4 /* GPIO | measured | XIAO pin D2 (INMP441 WS); from the old firmware's i2s_set_pin */
#define RK_PIN_MIC_SD 5 /* GPIO | measured | XIAO pin D3 (INMP441 SD); from the old firmware's i2s_set_pin */

/* --- microphone (INMP441, firmware/components/drivers_inmp441 and audio) ----------------------------------- */
#define RK_MIC_RATE_HZ 16000 /* Hz | assumed | audio sample rate; the sweet-spot model may need another */
#define RK_MIC_FRAME_SAMPLES 80 /* samples | assumed | one DMA frame, 5 ms: the trigger's time resolution */
#define RK_MIC_FULL_SCALE 8388607 /* counts | datasheet | 24-bit two's complement maximum */
#define RK_MIC_CLIP_COUNTS 8380000 /* counts | assumed | a sample this close to full scale counts as clipped */
#define RK_MIC_NOISE_MIN_COUNTS 16 /* counts | assumed | boot check: the mic's own noise (-87 dBFS EIN, ~370 counts rms) keeps most samples above this */
#define RK_MIC_QUIET_MAX_COUNTS 1048576 /* counts | assumed | boot check: a quiet room stays below -18 dBFS; byte-swapped data does not */
#define RK_MIC_TRIGGER_COUNTS 2097152 /* counts | assumed | frame peak above -12 dBFS can be a hit; never fitted */
#define RK_MIC_TRIGGER_FLOOR_RATIO 8 /* ratio | assumed | and at least 8x the running noise floor (court noise, voices) */
#define RK_MIC_REFRACTORY_MS 100 /* ms | assumed | one trigger per hit, like RK_IMPACT_REFRACTORY_SAMPLES */

/* --- battery sense (firmware/components/drivers_battery) --------------------------------------------------- */
#define RK_BATTERY_DIVIDER_FITTED 0 /* flag | measured | the current board has no divider on A0 (old firmware: PIN_VBAT = -1) */
#define RK_BATTERY_R_TOP_OHM 220000.0f /* ohm | assumed | planned divider, battery side (not fitted yet) */
#define RK_BATTERY_R_BOTTOM_OHM 220000.0f /* ohm | assumed | planned divider, ground side (not fitted yet) */
#define RK_BATTERY_DIVIDER_RATIO ((RK_BATTERY_R_TOP_OHM + RK_BATTERY_R_BOTTOM_OHM) / RK_BATTERY_R_BOTTOM_OHM) /* ratio | derived | V_batt = ratio x V_A0 */

/* --- BLE link (firmware/components/link) ------------------------------------------------------------------ */
#define RK_LINK_RESEND_MS 2000 /* ms | assumed | no AckShot this long after the last packet of a shot: send it again */
#define RK_EXT_STORE_SAMPLES 1024 /* samples | measured | middle-out store depth (24 KB), a power of two. Racket 2026-11-17 with BLE and the mic: 2048 (48 KB) left 68 KB before BLE, BLE init failed (Malloc failed) and the mic failed; 1024 leaves 93 KB before BLE and 26 KB after it, both start */
#define RK_EXT_RESERVED_BUFFERS 6 /* buffers | assumed | of the 12 NimBLE message buffers, these stay free for shots, acks, pose and status: the extension sends only while more than this many are free (CONFIG_BT_NIMBLE_MSYS_1_BLOCK_COUNT) */
#define RK_LINK_ATT_RESERVED_BUFFERS 3 /* buffers | assumed | shot packets send only while more than this many NimBLE buffers are free, so the app's Status read and subscriptions always get an answer (bench 2026-11-22: a 91-shot backlog took them all, rc=6) */
#define RK_LINK_PACKETS_PER_STEP 2 /* packets | assumed | shot packets sent per 5 ms link step (400/s, a shot in ~65 ms); a whole-shot burst starved the app's ATT requests while a 91-shot backlog drained (bench 2026-11-22) */
#define RK_EXT_TIME_LIMIT_SAMPLES 10000 /* samples | assumed | the extension after a shot stops this long after the impact (10 s) if no new shot came */

/* --- clock alignment (rk/clock.h, capture spec CAP-17) -------------------------------------------------------- */
#define RK_VIDEO_FPS 240 /* frames/s | defined | capture video frame rate (CAP-2); the real rate is measured from frame timestamps and stored in the session manifest */
#define RK_CLOCK_BIN_S 2.0f /* s | assumed | racket-to-phone fit keeps the fastest packet of every bin this long (about 60 pose packets) */
#define RK_CLOCK_MIN_SPAN_S 60.0f /* s | assumed | shorter data cannot separate drift from offset */
#define RK_CLOCK_MIN_POINTS 20 /* bins | assumed | fewer fastest packets than this: no fit */
#define RK_CLOCK_OUTLIER_SIGMA 3.0f /* sigma | assumed | a fastest packet further than this from the first fit is dropped and the line fitted again */
#define RK_CLOCK_OK_RMS_S 0.001f /* s | assumed | fit residual RMS at or below this: status ok */
#define RK_CLOCK_WEAK_RMS_S 0.004f /* s | assumed | at or below this (about one video frame, 1/240 s): status weak; above: no fit */

#define RK_ROTATION_TOLERANCE 1e-3f /* ratio | assumed | max error of R R^T vs identity and of det vs 1; protocol sends entries at 1/32767 (~1e-4) */

#endif /* RK_CONFIG_H */
