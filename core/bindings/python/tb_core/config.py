"""GENERATED, DO NOT EDIT. Source: core/include/rk/config.h (sha256 634289bdcb76b38df2679bb037b88745cba32689a64dd2a880bb163ab7a26c9d).
Regenerate with `make core-config`."""

from typing import NamedTuple


class Provenance(NamedTuple):
    unit: str
    provenance: str
    source: str

STANDARD_GRAVITY = 9.806650161743164  # m/s2, defined
DEG_TO_RAD = 0.01745329238474369  # rad/deg, defined
SAMPLE_RATE_HZ = 1000  # Hz, measured
ACCEL_FS_CODE = 3  # code, datasheet
GYRO_FS_CODE = 4  # code, datasheet
HIGHG_FS_CODE = 4  # code, datasheet
ACCEL_SENS_MG_BY_CODE = (0.061000000685453415, 0.12200000137090683, 0.24400000274181366, 0.4880000054836273,)  # mg/LSB, datasheet
HIGHG_SENS_MG_BY_CODE = (0.9760000109672546, 1.9520000219345093, 3.9040000438690186, 7.808000087738037, 10.416999816894531,)  # mg/LSB, datasheet
GYRO_SENS_MDPS_BY_CODE = (0, 8.75, 17.5, 35.0, 70.0,)  # mdps/LSB, datasheet
ACCEL_RANGE_G = 16  # g, datasheet
HIGHG_RANGE_G = 320  # g, datasheet
GYRO_RANGE_DPS = 2000  # dps, measured
IMU_HAODR_SEL = 1  # code, datasheet
IMU_ODR_CODE = 9  # code, datasheet
IMU_HIGHG_ODR_CODE = 4  # code, datasheet
WINDOW_PRE_SAMPLES = 384  # samples, assumed
WINDOW_POST_SAMPLES = 64  # samples, assumed
WINDOW_SAMPLES = 448  # samples, derived
RACKET_LENGTH_M = 0.6859999895095825  # m, measured
SWEET_SPOT_DISTANCE_M = 0.47999998927116394  # m, measured
SWING_RADIUS_M = 1.149999976158142  # m, assumed
DEFAULT_SENSOR_TO_RACKET = (0, -1, 0, -1, 0, 0, 0, 0, -1,)  # ratio, fitted
ORIENT_KP = 2.0  # 1/s, assumed
ORIENT_ACCEL_GATE_MPS2 = 0.9800000190734863  # m/s2, assumed
ORIENT_MAX_DT_S = 0.05000000074505806  # s, assumed
IMPACT_JUMP_MPS2 = 98.06649780273438  # m/s2, assumed
IMPACT_GYRO_GATE_RADS = 5.061454772949219  # rad/s, assumed
IMPACT_REFRACTORY_SAMPLES = 100  # samples, assumed
MIC_CONFIRM_JUMP_MPS2 = 29.419950485229492  # m/s2, assumed
MIC_CONFIRM_SAMPLES = 20  # samples, assumed
MIC_SWING_GATE_RADS = 2.0  # rad/s, assumed
MIC_SWING_LOOKBACK_SAMPLES = 300  # samples, assumed
SHOT_VOLLEY_MAX_SWING_DEG = 45.0  # deg, assumed
SHOT_SWING_SPAN_SAMPLES = 350  # samples, assumed
SHOT_SERVE_MIN_TIP_UP = 0.6000000238418579  # ratio, assumed
SHOT_SERVE_MIN_OMEGA_RADS = 4.0  # rad/s, assumed
SHOT_SERVE_MAX_VERTICAL = -0.10000000149011612  # ratio, assumed
SHOT_LATERAL_GAIN_CM = 1.649999976158142  # cm, assumed
SHOT_LONGITUDINAL_GAIN_CM = 10.0  # cm, assumed
SHOT_JOLT_DEADBAND = 0.019999999552965164  # ratio, assumed
SHOT_ACOR_CENTER = 0.41999998688697815  # ratio, assumed
SHOT_SPIN_GAIN = 0.699999988079071  # ratio, assumed
SHOT_BALL_RADIUS_M = 0.03350000083446503  # m, assumed
SHOT_FLAT_SPIN_RADS = 62.83184814453125  # rad/s, assumed
TAP_TRIGGER_MG = 200  # mg, measured
TAP_SHADOW_RATIO = 0.550000011920929  # ratio, measured
TAP_QUIET_MG = 133  # mg, assumed
TAP_MAX_LEN_SAMPLES = 25  # samples, assumed
TAP_REFRACTORY_MS = 100  # ms, assumed
TAP_BASELINE_SHIFT = 7  # shift, assumed
TAP_GAP_MS = 450  # ms, assumed
TAP_MAX_JOLT_MG = 12000  # mg, assumed
TAP_MAX_GYRO_RADS = 2.618000030517578  # rad/s, assumed
TAP_SWING_HOLD_MS = 300  # ms, assumed
TAP_RALLY_HOLD_MS = 2500  # ms, assumed
TAP_MAX_GESTURE = 3  # taps, defined
TAP_SIDE_RATIO = 1.5  # ratio, assumed
HISTORY_SAMPLES = 512  # samples, assumed
SATURATION_FRACTION = 0.9800000190734863  # ratio, assumed
FLASH_SECTOR_BYTES = 4096  # bytes, datasheet
FLASH_PAGE_BYTES = 256  # bytes, datasheet
BACKLOG_SLOT_BYTES = 8192  # bytes, derived
BACKLOG_RAM_SLOTS = 4  # records, assumed
BACKLOG_SPILL_ABOVE = 2  # records, assumed
PIN_I2C_SDA = 6  # GPIO, datasheet
PIN_I2C_SCL = 7  # GPIO, datasheet
IMU_I2C_ADDR = 106  # addr, datasheet
I2C_HZ = 400000  # Hz, assumed
SAMPLING_DRAIN_MS = 4  # ms, assumed
SAMPLING_MAX_WORDS = 96  # words, assumed
PIN_MIC_SCK = 3  # GPIO, measured
PIN_MIC_WS = 4  # GPIO, measured
PIN_MIC_SD = 5  # GPIO, measured
MIC_RATE_HZ = 16000  # Hz, assumed
MIC_FRAME_SAMPLES = 80  # samples, assumed
MIC_FULL_SCALE = 8388607  # counts, datasheet
MIC_CLIP_COUNTS = 8380000  # counts, assumed
MIC_NOISE_MIN_COUNTS = 16  # counts, assumed
MIC_QUIET_MAX_COUNTS = 1048576  # counts, assumed
MIC_TRIGGER_COUNTS = 2097152  # counts, assumed
MIC_TRIGGER_FLOOR_RATIO = 8  # ratio, assumed
MIC_REFRACTORY_MS = 100  # ms, assumed
BATTERY_DIVIDER_FITTED = 0  # flag, measured
BATTERY_R_TOP_OHM = 220000.0  # ohm, assumed
BATTERY_R_BOTTOM_OHM = 220000.0  # ohm, assumed
BATTERY_DIVIDER_RATIO = 2.0  # ratio, derived
LINK_RESEND_MS = 2000  # ms, assumed
EXT_STORE_SAMPLES = 1024  # samples, measured
EXT_RESERVED_BUFFERS = 6  # buffers, assumed
LINK_ATT_RESERVED_BUFFERS = 3  # buffers, assumed
LINK_PACKETS_PER_STEP = 2  # packets, assumed
EXT_TIME_LIMIT_SAMPLES = 10000  # samples, assumed
VIDEO_FPS = 240  # frames/s, defined
CLOCK_BIN_S = 2.0  # s, assumed
CLOCK_MIN_SPAN_S = 60.0  # s, assumed
CLOCK_MIN_POINTS = 20  # bins, assumed
CLOCK_OUTLIER_SIGMA = 3.0  # sigma, assumed
CLOCK_OK_RMS_S = 0.0010000000474974513  # s, assumed
CLOCK_WEAK_RMS_S = 0.004000000189989805  # s, assumed
ROTATION_TOLERANCE = 0.0010000000474974513  # ratio, assumed

PROVENANCE = {
    'STANDARD_GRAVITY': Provenance('m/s2', 'defined', 'standard gravity (CGPM 1901)'),
    'DEG_TO_RAD': Provenance('rad/deg', 'defined', 'pi / 180'),
    'SAMPLE_RATE_HZ': Provenance('Hz', 'measured', 'IMU output rate used on court; raw BLE got ~17% of it (ADR 0003)'),
    'ACCEL_FS_CODE': Provenance('code', 'datasheet', 'FS_XL = 11 selects +-16 g'),
    'GYRO_FS_CODE': Provenance('code', 'datasheet', 'FS_G = 100 selects +-2000 dps; pinned (ADR 0004)'),
    'HIGHG_FS_CODE': Provenance('code', 'datasheet', 'FS_XL_HG = 100 selects +-320 g'),
    'ACCEL_SENS_MG_BY_CODE': Provenance('mg/LSB', 'datasheet', 'FS_XL 00..11 = +-2..16 g'),
    'HIGHG_SENS_MG_BY_CODE': Provenance('mg/LSB', 'datasheet', 'FS_XL_HG 000..100 = +-32..320 g'),
    'GYRO_SENS_MDPS_BY_CODE': Provenance('mdps/LSB', 'datasheet', 'FS_G 001..100; 000 reserved; 101 (4000 dps per datasheet) refused until bench-verified, ADR 0004'),
    'ACCEL_RANGE_G': Provenance('g', 'datasheet', 'nominal low-g range; saturates on hard hits, so impacts use high-g'),
    'HIGHG_RANGE_G': Provenance('g', 'datasheet', 'nominal high-g range'),
    'GYRO_RANGE_DPS': Provenance('dps', 'measured', 'nominal range in use; codes 0x05-0x07 read back as +-2000 on the old firmware (ADR 0004)'),
    'IMU_HAODR_SEL': Provenance('code', 'datasheet', 'HAODR_CFG = 01 with ODR code 1001 gives exactly 1000 Hz (high-performance mode gives 960)'),
    'IMU_ODR_CODE': Provenance('code', 'datasheet', 'ODR_XL / ODR_G = 1001'),
    'IMU_HIGHG_ODR_CODE': Provenance('code', 'datasheet', 'ODR_XL_HG = 100 (960 Hz; HAODR applies to the high-g channel too)'),
    'WINDOW_PRE_SAMPLES': Provenance('samples', 'assumed', 'carried over from the old firmware (384 ms); not optimised'),
    'WINDOW_POST_SAMPLES': Provenance('samples', 'assumed', 'carried over from the old firmware (64 ms); not optimised'),
    'WINDOW_SAMPLES': Provenance('samples', 'derived', '448'),
    'RACKET_LENGTH_M': Provenance('m', 'measured', 'butt to tip'),
    'SWEET_SPOT_DISTANCE_M': Provenance('m', 'measured', 'IMU to sweet spot along racket +x'),
    'SWING_RADIUS_M': Provenance('m', 'assumed', 'swing effective radius; never fitted, the swing-radius calibration replaces it'),
    'DEFAULT_SENSOR_TO_RACKET': Provenance('ratio', 'fitted', 'robot-arm fit, confirmed by gravity'),
    'ORIENT_KP': Provenance('1/s', 'assumed', 'gravity correction gain, ~0.5 s time constant; to be tuned on fixtures'),
    'ORIENT_ACCEL_GATE_MPS2': Provenance('m/s2', 'assumed', 'use accel only when its magnitude is within 0.1 g of 1 g'),
    'ORIENT_MAX_DT_S': Provenance('s', 'assumed', 'a longer step is a gap: the filter restarts from gravity'),
    'IMPACT_JUMP_MPS2': Provenance('m/s2', 'assumed', "10 g high-g step between samples; old firmware's inline value, never fitted"),
    'IMPACT_GYRO_GATE_RADS': Provenance('rad/s', 'assumed', "290 dps swing gate; old firmware's inline value, never fitted"),
    'IMPACT_REFRACTORY_SAMPLES': Provenance('samples', 'assumed', '100 ms: one ball contact plus string ring-down'),
    'MIC_CONFIRM_JUMP_MPS2': Provenance('m/s2', 'assumed', 'smaller high-g step that confirms a mic trigger (blocks, soft volleys)'),
    'MIC_CONFIRM_SAMPLES': Provenance('samples', 'assumed', 'mic trigger and confirming jump within 20 ms of each other'),
    'MIC_SWING_GATE_RADS': Provenance('rad/s', 'assumed', 'a mic hit needs some racket movement, so a tap on a still racket is not a hit (old firmware impact.cpp MIC_SWING_RADS)'),
    'MIC_SWING_LOOKBACK_SAMPLES': Provenance('samples', 'assumed', 'that movement within the 300 ms before the jump (old firmware impact.cpp MIC_SWING_LOOKBACK)'),
    'SHOT_VOLLEY_MAX_SWING_DEG': Provenance('deg', 'assumed', 'volley = racket turned less than this in the 350 ms before contact (old ShotAnalyzer.volleyMaxSwingDeg; fitted on the room session)'),
    'SHOT_SWING_SPAN_SAMPLES': Provenance('samples', 'assumed', "span of that turn, 350 ms at 1 kHz (old ShotAnalyzer.swingSpan); must fit the window's 384 pre-impact samples"),
    'SHOT_SERVE_MIN_TIP_UP': Provenance('ratio', 'assumed', 'serve = racket long axis within this of vertical at contact (old serveMinTipUp)'),
    'SHOT_SERVE_MIN_OMEGA_RADS': Provenance('rad/s', 'assumed', 'and turning at least this fast (old analyze(): omega greater than 4)'),
    'SHOT_SERVE_MAX_VERTICAL': Provenance('ratio', 'assumed', 'with a taught forehand sign, a forehand-face hit that turns the backhand way past this is a serve (old serveMaxVertical)'),
    'SHOT_LATERAL_GAIN_CM': Provenance('cm', 'assumed', 'across-face offset per unit roll ratio (old ImpactModel.lateralGain)'),
    'SHOT_LONGITUDINAL_GAIN_CM': Provenance('cm', 'assumed', 'tip/throat offset per unit normalised frame ringing (old ImpactModel.longitudinalGain)'),
    'SHOT_JOLT_DEADBAND': Provenance('ratio', 'assumed', 'handle kick below this counts as centred, no tip/throat sign (old joltDeadband)'),
    'SHOT_ACOR_CENTER': Provenance('ratio', 'assumed', 'apparent coefficient of restitution at the sweet spot (old acorCenter)'),
    'SHOT_SPIN_GAIN': Provenance('ratio', 'assumed', 'share of the brushing speed that becomes ball surface speed (old spinGain)'),
    'SHOT_BALL_RADIUS_M': Provenance('m', 'assumed', 'tennis ball radius for the spin estimate (old analyze(): 0.0335)'),
    'SHOT_FLAT_SPIN_RADS': Provenance('rad/s', 'assumed', 'below this (600 rpm) the spin is called flat (old analyze(): spinRPM less than 600)'),
    'TAP_TRIGGER_MG': Provenance('mg', 'measured', 'jolt of the low-g vector from its resting baseline that opens a tap. Racket 2026-11-22, light taps by hand: face 400-930 mg, edge 230-390 mg (the edge moves less), so the old 400 (TAP_TRIG_MG) missed light edge taps. A flat 300 counted the shake after each tap; RK_TAP_SHADOW_RATIO handles that'),
    'TAP_SHADOW_RATIO': Provenance('ratio', 'measured', 'within the gesture gap, the next jolt must exceed this share of the last one. Racket 2026-11-22: the shake after a tap reached 0.45 of it, the second tap of a light double 0.72-0.9'),
    'TAP_QUIET_MG': Provenance('mg', 'assumed', 'an open jolt ends when the deviation falls under this (old firmware: a third of its 400 mg trigger, kept when the trigger dropped)'),
    'TAP_MAX_LEN_SAMPLES': Provenance('samples', 'assumed', "a tap's jolt may last this long, 25 ms at 1 kHz (old TAP_MAX_LEN)"),
    'TAP_REFRACTORY_MS': Provenance('ms', 'assumed', 'ignore a new tap this soon after one ended (old TAP_REFRACTORY_MS)'),
    'TAP_BASELINE_SHIFT': Provenance('shift', 'assumed', 'running resting baseline follows the vector with weight 1/128 (old cfg_base_shift)'),
    'TAP_GAP_MS': Provenance('ms', 'assumed', 'a tap this soon after the previous one joins its gesture (old TAP_GAP_MS)'),
    'TAP_MAX_JOLT_MG': Provenance('mg', 'assumed', 'a jolt this big, near the 16 g rail, is a ball impact not a tap (old TAP_MAX_JOLT_MG)'),
    'TAP_MAX_GYRO_RADS': Provenance('rad/s', 'assumed', 'rotation this fast on any axis, 150 dps, means a swing is under way (old TAP_MAX_GYRO_DPS)'),
    'TAP_SWING_HOLD_MS': Provenance('ms', 'assumed', 'taps are ignored until it has been calm this long after a swing (old TAP_SWING_HOLD_MS)'),
    'TAP_RALLY_HOLD_MS': Provenance('ms', 'assumed', 'no taps this soon after a ball hit: a rally is still going (old TAP_RALLY_HOLD_MS)'),
    'TAP_MAX_GESTURE': Provenance('taps', 'defined', 'single, double, triple are the protocol gestures; more taps are refused, not truncated (old firmware allowed 5)'),
    'TAP_SIDE_RATIO': Provenance('ratio', 'assumed', "a tap's jolt is on the face (z) or edge (y) when that axis is this much bigger than the other; no labelled side taps yet"),
    'HISTORY_SAMPLES': Provenance('samples', 'assumed', 'ring size: the 448-sample window plus 64 samples of pipeline latency'),
    'SATURATION_FRACTION': Provenance('ratio', 'assumed', 'a channel counts as saturated at 98% of its real clip point'),
    'FLASH_SECTOR_BYTES': Provenance('bytes', 'datasheet', 'ESP32-C3 SPI flash erase unit'),
    'FLASH_PAGE_BYTES': Provenance('bytes', 'datasheet', 'SPI flash program page'),
    'BACKLOG_SLOT_BYTES': Provenance('bytes', 'derived', 'one record: 32 B header + summary + packed window'),
    'BACKLOG_RAM_SLOTS': Provenance('records', 'assumed', '~33 KB of RAM: covers a short link stall without touching flash'),
    'BACKLOG_SPILL_ABOVE': Provenance('records', 'assumed', 'while connected, spill once more than this many wait; with no link every record spills. Up to this many in-delivery shots can be lost on a sudden power cut'),
    'PIN_I2C_SDA': Provenance('GPIO', 'datasheet', 'XIAO pin D4'),
    'PIN_I2C_SCL': Provenance('GPIO', 'datasheet', 'XIAO pin D5'),
    'IMU_I2C_ADDR': Provenance('addr', 'datasheet', '0x6A: LSM6DSV320X with SDO tied to GND'),
    'I2C_HZ': Provenance('Hz', 'assumed', 'I2C fast mode; FIFO words are 7 B, so 1 kHz x 3 words is ~170 kbit/s plus overhead'),
    'SAMPLING_DRAIN_MS': Provenance('ms', 'assumed', 'FIFO drain period: 4 samples per read keeps the status-read overhead small; FIFO holds ~70 ms'),
    'SAMPLING_MAX_WORDS': Provenance('words', 'assumed', 'most FIFO words read per drain (32 samples); the rest wait for the next drain'),
    'PIN_MIC_SCK': Provenance('GPIO', 'measured', "XIAO pin D1 (INMP441 SCK); from the old firmware's i2s_set_pin, not the D6 the build prompt says"),
    'PIN_MIC_WS': Provenance('GPIO', 'measured', "XIAO pin D2 (INMP441 WS); from the old firmware's i2s_set_pin"),
    'PIN_MIC_SD': Provenance('GPIO', 'measured', "XIAO pin D3 (INMP441 SD); from the old firmware's i2s_set_pin"),
    'MIC_RATE_HZ': Provenance('Hz', 'assumed', 'audio sample rate; the sweet-spot model may need another'),
    'MIC_FRAME_SAMPLES': Provenance('samples', 'assumed', "one DMA frame, 5 ms: the trigger's time resolution"),
    'MIC_FULL_SCALE': Provenance('counts', 'datasheet', "24-bit two's complement maximum"),
    'MIC_CLIP_COUNTS': Provenance('counts', 'assumed', 'a sample this close to full scale counts as clipped'),
    'MIC_NOISE_MIN_COUNTS': Provenance('counts', 'assumed', "boot check: the mic's own noise (-87 dBFS EIN, ~370 counts rms) keeps most samples above this"),
    'MIC_QUIET_MAX_COUNTS': Provenance('counts', 'assumed', 'boot check: a quiet room stays below -18 dBFS; byte-swapped data does not'),
    'MIC_TRIGGER_COUNTS': Provenance('counts', 'assumed', 'frame peak above -12 dBFS can be a hit; never fitted'),
    'MIC_TRIGGER_FLOOR_RATIO': Provenance('ratio', 'assumed', 'and at least 8x the running noise floor (court noise, voices)'),
    'MIC_REFRACTORY_MS': Provenance('ms', 'assumed', 'one trigger per hit, like RK_IMPACT_REFRACTORY_SAMPLES'),
    'BATTERY_DIVIDER_FITTED': Provenance('flag', 'measured', 'the current board has no divider on A0 (old firmware: PIN_VBAT = -1)'),
    'BATTERY_R_TOP_OHM': Provenance('ohm', 'assumed', 'planned divider, battery side (not fitted yet)'),
    'BATTERY_R_BOTTOM_OHM': Provenance('ohm', 'assumed', 'planned divider, ground side (not fitted yet)'),
    'BATTERY_DIVIDER_RATIO': Provenance('ratio', 'derived', 'V_batt = ratio x V_A0'),
    'LINK_RESEND_MS': Provenance('ms', 'assumed', 'no AckShot this long after the last packet of a shot: send it again'),
    'EXT_STORE_SAMPLES': Provenance('samples', 'measured', 'middle-out store depth (24 KB), a power of two. Racket 2026-11-17 with BLE and the mic: 2048 (48 KB) left 68 KB before BLE, BLE init failed (Malloc failed) and the mic failed; 1024 leaves 93 KB before BLE and 26 KB after it, both start'),
    'EXT_RESERVED_BUFFERS': Provenance('buffers', 'assumed', 'of the 12 NimBLE message buffers, these stay free for shots, acks, pose and status: the extension sends only while more than this many are free (CONFIG_BT_NIMBLE_MSYS_1_BLOCK_COUNT)'),
    'LINK_ATT_RESERVED_BUFFERS': Provenance('buffers', 'assumed', "shot packets send only while more than this many NimBLE buffers are free, so the app's Status read and subscriptions always get an answer (bench 2026-11-22: a 91-shot backlog took them all, rc=6)"),
    'LINK_PACKETS_PER_STEP': Provenance('packets', 'assumed', "shot packets sent per 5 ms link step (400/s, a shot in ~65 ms); a whole-shot burst starved the app's ATT requests while a 91-shot backlog drained (bench 2026-11-22)"),
    'EXT_TIME_LIMIT_SAMPLES': Provenance('samples', 'assumed', 'the extension after a shot stops this long after the impact (10 s) if no new shot came'),
    'VIDEO_FPS': Provenance('frames/s', 'defined', 'capture video frame rate (CAP-2); the real rate is measured from frame timestamps and stored in the session manifest'),
    'CLOCK_BIN_S': Provenance('s', 'assumed', 'racket-to-phone fit keeps the fastest packet of every bin this long (about 60 pose packets)'),
    'CLOCK_MIN_SPAN_S': Provenance('s', 'assumed', 'shorter data cannot separate drift from offset'),
    'CLOCK_MIN_POINTS': Provenance('bins', 'assumed', 'fewer fastest packets than this: no fit'),
    'CLOCK_OUTLIER_SIGMA': Provenance('sigma', 'assumed', 'a fastest packet further than this from the first fit is dropped and the line fitted again'),
    'CLOCK_OK_RMS_S': Provenance('s', 'assumed', 'fit residual RMS at or below this: status ok'),
    'CLOCK_WEAK_RMS_S': Provenance('s', 'assumed', 'at or below this (about one video frame, 1/240 s): status weak; above: no fit'),
    'ROTATION_TOLERANCE': Provenance('ratio', 'assumed', 'max error of R R^T vs identity and of det vs 1; protocol sends entries at 1/32767 (~1e-4)'),
}
