// GENERATED, DO NOT EDIT. Source: core/include/rk/config.h (sha256 9308ff12da1985fbbcc46a064d40d9c1b6523b97777d6952d44d9bf4ce5228ae).
// Regenerate with `make core-config`.

public enum CoreConfig {
    /// m/s2, defined. standard gravity (CGPM 1901)
    public static let standardGravity: Float = 9.806650161743164
    /// rad/deg, defined. pi / 180
    public static let degToRad: Float = 0.01745329238474369
    /// Hz, measured. IMU output rate used on court; raw BLE got ~17% of it (ADR 0003)
    public static let sampleRateHz: Int = 1000
    /// code, datasheet. FS_XL = 11 selects +-16 g
    public static let accelFsCode: Int = 3
    /// code, datasheet. FS_G = 100 selects +-2000 dps; pinned (ADR 0004)
    public static let gyroFsCode: Int = 4
    /// code, datasheet. FS_XL_HG = 100 selects +-320 g
    public static let highgFsCode: Int = 4
    /// mg/LSB, datasheet. FS_XL 00..11 = +-2..16 g
    public static let accelSensMgByCode: [Float] = [0.061000000685453415, 0.12200000137090683, 0.24400000274181366, 0.4880000054836273]
    /// mg/LSB, datasheet. FS_XL_HG 000..100 = +-32..320 g
    public static let highgSensMgByCode: [Float] = [0.9760000109672546, 1.9520000219345093, 3.9040000438690186, 7.808000087738037, 10.416999816894531]
    /// mdps/LSB, datasheet. FS_G 001..100; 000 reserved; 101 (4000 dps per datasheet) refused until bench-verified, ADR 0004
    public static let gyroSensMdpsByCode: [Float] = [0.0, 8.75, 17.5, 35.0, 70.0]
    /// g, datasheet. nominal low-g range; saturates on hard hits, so impacts use high-g
    public static let accelRangeG: Int = 16
    /// g, datasheet. nominal high-g range
    public static let highgRangeG: Int = 320
    /// dps, measured. nominal range in use; codes 0x05-0x07 read back as +-2000 on the old firmware (ADR 0004)
    public static let gyroRangeDps: Int = 2000
    /// code, datasheet. HAODR_CFG = 01 with ODR code 1001 gives exactly 1000 Hz (high-performance mode gives 960)
    public static let imuHaodrSel: Int = 1
    /// code, datasheet. ODR_XL / ODR_G = 1001
    public static let imuOdrCode: Int = 9
    /// code, datasheet. ODR_XL_HG = 100 (960 Hz; HAODR applies to the high-g channel too)
    public static let imuHighgOdrCode: Int = 4
    /// samples, assumed. carried over from the old firmware (384 ms); not optimised
    public static let windowPreSamples: Int = 384
    /// samples, assumed. carried over from the old firmware (64 ms); not optimised
    public static let windowPostSamples: Int = 64
    /// samples, derived. 448
    public static let windowSamples: Int = 448
    /// m, measured. butt to tip
    public static let racketLengthM: Float = 0.6859999895095825
    /// m, measured. IMU to sweet spot along racket +x
    public static let sweetSpotDistanceM: Float = 0.47999998927116394
    /// m, assumed. swing effective radius; never fitted, the swing-radius calibration replaces it
    public static let swingRadiusM: Float = 1.149999976158142
    /// ratio, fitted. robot-arm fit, confirmed by gravity
    public static let defaultSensorToRacket: [Float] = [0.0, -1.0, 0.0, -1.0, 0.0, 0.0, 0.0, 0.0, -1.0]
    /// 1/s, assumed. gravity correction gain, ~0.5 s time constant; to be tuned on fixtures
    public static let orientKp: Float = 2.0
    /// m/s2, assumed. use accel only when its magnitude is within 0.1 g of 1 g
    public static let orientAccelGateMps2: Float = 0.9800000190734863
    /// s, assumed. a longer step is a gap: the filter restarts from gravity
    public static let orientMaxDtS: Float = 0.05000000074505806
    /// m/s2, assumed. 10 g high-g step between samples; old firmware's inline value, never fitted
    public static let impactJumpMps2: Float = 98.06649780273438
    /// rad/s, assumed. 290 dps swing gate; old firmware's inline value, never fitted
    public static let impactGyroGateRads: Float = 5.061454772949219
    /// samples, assumed. 100 ms: one ball contact plus string ring-down
    public static let impactRefractorySamples: Int = 100
    /// m/s2, assumed. smaller high-g step that confirms a mic trigger (blocks, soft volleys)
    public static let micConfirmJumpMps2: Float = 29.419950485229492
    /// samples, assumed. mic trigger and confirming jump within 20 ms of each other
    public static let micConfirmSamples: Int = 20
    /// samples, assumed. ring size: the 448-sample window plus 64 samples of pipeline latency
    public static let historySamples: Int = 512
    /// ratio, assumed. a channel counts as saturated at 98% of its real clip point
    public static let saturationFraction: Float = 0.9800000190734863
    /// bytes, datasheet. ESP32-C3 SPI flash erase unit
    public static let flashSectorBytes: Int = 4096
    /// bytes, datasheet. SPI flash program page
    public static let flashPageBytes: Int = 256
    /// bytes, derived. one record: 32 B header + summary + packed window
    public static let backlogSlotBytes: Int = 8192
    /// records, assumed. ~33 KB of RAM: covers a short link stall without touching flash
    public static let backlogRamSlots: Int = 4
    /// records, assumed. while connected, spill once more than this many wait; with no link every record spills. Up to this many in-delivery shots can be lost on a sudden power cut
    public static let backlogSpillAbove: Int = 2
    /// GPIO, datasheet. XIAO pin D4
    public static let pinI2cSda: Int = 6
    /// GPIO, datasheet. XIAO pin D5
    public static let pinI2cScl: Int = 7
    /// addr, datasheet. 0x6A: LSM6DSV320X with SDO tied to GND
    public static let imuI2cAddr: Int = 106
    /// Hz, assumed. I2C fast mode; FIFO words are 7 B, so 1 kHz x 3 words is ~170 kbit/s plus overhead
    public static let i2cHz: Int = 400000
    /// ms, assumed. FIFO drain period: 4 samples per read keeps the status-read overhead small; FIFO holds ~70 ms
    public static let samplingDrainMs: Int = 4
    /// words, assumed. most FIFO words read per drain (32 samples); the rest wait for the next drain
    public static let samplingMaxWords: Int = 96
    /// GPIO, measured. XIAO pin D1 (INMP441 SCK); from the old firmware's i2s_set_pin, not the D6 the build prompt says
    public static let pinMicSck: Int = 3
    /// GPIO, measured. XIAO pin D2 (INMP441 WS); from the old firmware's i2s_set_pin
    public static let pinMicWs: Int = 4
    /// GPIO, measured. XIAO pin D3 (INMP441 SD); from the old firmware's i2s_set_pin
    public static let pinMicSd: Int = 5
    /// Hz, assumed. audio sample rate; the sweet-spot model may need another
    public static let micRateHz: Int = 16000
    /// samples, assumed. one DMA frame, 5 ms: the trigger's time resolution
    public static let micFrameSamples: Int = 80
    /// counts, datasheet. 24-bit two's complement maximum
    public static let micFullScale: Int = 8388607
    /// counts, assumed. a sample this close to full scale counts as clipped
    public static let micClipCounts: Int = 8380000
    /// counts, assumed. boot check: the mic's own noise (-87 dBFS EIN, ~370 counts rms) keeps most samples above this
    public static let micNoiseMinCounts: Int = 16
    /// counts, assumed. boot check: a quiet room stays below -18 dBFS; byte-swapped data does not
    public static let micQuietMaxCounts: Int = 1048576
    /// counts, assumed. frame peak above -12 dBFS can be a hit; never fitted
    public static let micTriggerCounts: Int = 2097152
    /// ratio, assumed. and at least 8x the running noise floor (court noise, voices)
    public static let micTriggerFloorRatio: Int = 8
    /// ms, assumed. one trigger per hit, like RK_IMPACT_REFRACTORY_SAMPLES
    public static let micRefractoryMs: Int = 100
    /// flag, measured. the current board has no divider on A0 (old firmware: PIN_VBAT = -1)
    public static let batteryDividerFitted: Int = 0
    /// ohm, assumed. planned divider, battery side (not fitted yet)
    public static let batteryRTopOhm: Float = 220000.0
    /// ohm, assumed. planned divider, ground side (not fitted yet)
    public static let batteryRBottomOhm: Float = 220000.0
    /// ratio, derived. V_batt = ratio x V_A0
    public static let batteryDividerRatio: Float = 2.0
    /// ms, assumed. no AckShot this long after the last packet of a shot: send it again
    public static let linkResendMs: Int = 2000
    /// ratio, assumed. max error of R R^T vs identity and of det vs 1; protocol sends entries at 1/32767 (~1e-4)
    public static let rotationTolerance: Float = 0.0010000000474974513
}
