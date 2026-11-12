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

#define RK_ROTATION_TOLERANCE 1e-3f /* ratio | assumed | max error of R R^T vs identity and of det vs 1; protocol sends entries at 1/32767 (~1e-4) */

#endif /* RK_CONFIG_H */
