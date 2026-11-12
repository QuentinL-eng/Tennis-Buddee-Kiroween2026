"""GENERATED, DO NOT EDIT. Source: core/include/rk/config.h (sha256 9308ff12da1985fbbcc46a064d40d9c1b6523b97777d6952d44d9bf4ce5228ae).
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
    'ROTATION_TOLERANCE': Provenance('ratio', 'assumed', 'max error of R R^T vs identity and of det vs 1; protocol sends entries at 1/32767 (~1e-4)'),
}
